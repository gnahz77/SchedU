import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:schedu/bloc/jw_import/jw_import_webview_bloc.dart';
import 'package:schedu/bloc/jw_import/jw_import_webview_event.dart';
import 'package:schedu/bloc/jw_import/jw_import_webview_state.dart';
import 'package:schedu/bloc/jw_import/jw_import_webview_side_effect.dart';
import 'package:schedu/repository/jw_import_settings.dart';
import 'package:schedu/service/js_script_service.dart';
import 'package:schedu/view/widget/flutter_webview.dart';

import '../../bloc/jw_import/jw_import_config_side_effect.dart';
import '../../gen/assets.gen.dart';

/// 教务导入WebView页面
class JwImportWebviewPage extends StatefulWidget {
  const JwImportWebviewPage({super.key});

  @override
  State<JwImportWebviewPage> createState() => _JwImportWebviewPageState();
}

class _JwImportWebviewPageState extends State<JwImportWebviewPage> {
  late final FlutterWebViewController _webViewController;
  StreamSubscription<JwImportWebviewSideEffect>? _sideEffectSubscription;
  bool _isInitialized = false;
  bool _isExecutingJs = false;
  bool _isCollectingFrames = false;

  @override
  void initState() {
    super.initState();
    _webViewController = FlutterWebViewController();

    // 监听副作用事件
    _sideEffectSubscription = context
        .read<JwImportWebviewBloc>()
        .sideEffects
        .listen(_handleSideEffect);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      _isInitialized = true;
      final args =
          ModalRoute.of(context)?.settings.arguments
              as JwImportWebviewArguments;
      context.read<JwImportWebviewBloc>().add(
        InitializeWebView(arguments: args),
      );
      _loadUrl(args.jwUrl);
      if (args.strongPrompt != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('提示'),
              content: Text(args.strongPrompt!),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('关闭'),
                ),
              ],
            ),
          );
        });
      }
    }
  }

  @override
  void dispose() {
    _sideEffectSubscription?.cancel();
    super.dispose();
  }

  /// 加载URL
  Future<void> _loadUrl(String url) async {
    if (url.isEmpty) {
      final savedUrl = await JwImportSettings.getJwUrl();
      if (savedUrl.isNotEmpty) {
        _webViewController.loadUrl(savedUrl);
      }
    } else {
      _webViewController.loadUrl(url);
    }
  }

  /// 处理副作用事件
  void _handleSideEffect(JwImportWebviewSideEffect effect) {
    if (!mounted) return;

    if (effect is ShowSnackBarMessage) {
      if (effect.isError) {
        // 失败信息可能发生在长时间解析之后，改用对话框避免用户错过
        _showErrorDialog(effect.message);
      } else {
        _showSnackBar(effect.message);
      }
    } else if (effect is ImportSuccessNavigateBack) {
      _showSnackBar('成功导入 ${effect.courseCount} 门课程');
      if (mounted) {
        Navigator.pop(context, true); // 返回true表示导入成功
      }
    } else if (effect is ShowImportConfirmDialog) {
      _showImportConfirmDialog(effect.courseCount);
    } else if (effect is HideImportConfirmDialog) {}
  }

  /// 显示导入确认对话框
  void _showImportConfirmDialog(int courseCount) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认导入'),
        content: Text('找到 $courseCount 门课程，确定要导入吗？\n\n注意：这将清空现有的所有课程数据！'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              context.read<JwImportWebviewBloc>().add(const CancelImport());
            },
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              context.read<JwImportWebviewBloc>().add(
                const ConfirmImportCourses(),
              );
            },
            child: const Text('确认导入'),
          ),
        ],
      ),
    );
  }

  /// 刷新页面
  Future<void> _refreshPage() async {
    await _webViewController.reload();
  }

  /// 手动清理缓存（登录状态、Cookie、本地存储与网页缓存）
  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清理缓存'),
        content: const Text('将清除登录状态、Cookie、本地存储与网页缓存，清理后需要重新登录教务系统。确定要清理吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await _webViewController.clearCache();
    if (!mounted) return;
    _showSnackBar('缓存已清理，请重新登录');
    await _refreshPage();
  }

  /// 当前页面是否包含子 frame
  Future<bool> _hasChildFrames() async {
    try {
      final raw = await _webViewController.runJavaScriptReturningResult(
        'window.frames.length',
      );
      if (raw == null || raw.isEmpty) return false;
      final value = jsonDecode(raw);
      return value is num && value > 0;
    } catch (_) {
      return false;
    }
  }

  /// 解析并导入课程数据
  Future<void> _parseAndImport() async {
    final args = context.read<JwImportWebviewBloc>().state.arguments;

    // JS 脚本模式：直接在当前页面执行脚本
    if (args is JsImportWebviewArguments) {
      await _executeJsImport(args);
      return;
    }

    setState(() => _isCollectingFrames = true);
    try {
      // 获取页面HTML内容
      final script = await rootBundle.loadString(Assets.scheduleParse);

      // 先收集所有 frame（含跨域 iframe）的 HTML，再分别提取课表
      FrameCollectionResult? frames;
      if (await _hasChildFrames()) {
        try {
          frames = await _webViewController.collectFrameHtml().timeout(
            const Duration(seconds: 5),
          );
        } catch (_) {
          frames = null;
        }
      }
      if (!mounted) return;

      final extractionScript = (frames?.hasFrames == true)
          ? JsScriptService.buildFrameAwareScheduleExtractionScript(
              requestId: frames!.requestId,
              scheduleParseScript: script,
            )
          : '(function() { \n $script \n return getSchedule(); \n})()';

      final result = await _webViewController.runJavaScriptReturningResult(
        extractionScript,
      );
      if (!mounted) return;
      if (result == null || result.isEmpty) {
        _showParseFailedDialog('未知错误，解析代码执行未返回结果');
        return;
      }
      dynamic resultJson = jsonDecode(result);
      if (resultJson is String) {
        resultJson = jsonDecode(resultJson);
      }
      if (resultJson is! Map) {
        _showParseFailedDialog('解析代码返回了无法识别的结果');
        return;
      }
      if (resultJson['success'] != true) {
        _showParseFailedDialog(
          resultJson['error'] ?? '解析失败，未能找到课程表部分\n请确认已登录并打开课程表页面',
        );
        return;
      }

      _showParseDialog(resultJson);
    } catch (e) {
      if (!mounted) return;
      _showErrorDialog('获取页面内容失败: $e');
    } finally {
      if (mounted) {
        setState(() => _isCollectingFrames = false);
      }
    }
  }

  /// 执行用户选择的 JS 脚本并解析课程
  Future<void> _executeJsImport(JsImportWebviewArguments args) async {
    if (_isExecutingJs) return;

    if (args.script.trim().isEmpty) {
      _showErrorDialog('脚本内容为空，请返回配置页面选择或填写脚本');
      return;
    }

    setState(() {
      _isExecutingJs = true;
      _isCollectingFrames = true;
    });
    try {
      // 收集所有 frame（含跨域 iframe）的 HTML，供脚本通过辅助函数读取
      FrameCollectionResult? frames;
      if (await _hasChildFrames()) {
        try {
          frames = await _webViewController.collectFrameHtml().timeout(
            const Duration(seconds: 5),
          );
        } catch (_) {
          frames = null;
        }
      }
      if (!mounted) return;
      setState(() => _isCollectingFrames = false);

      final setupScript = JsScriptService.buildFrameContextSetupScript(
        requestId: frames?.requestId,
      );
      try {
        await _webViewController
            .runJavaScriptReturningResult(setupScript)
            .timeout(const Duration(seconds: 10));
      } catch (e) {
        debugPrint('初始化 iframe 上下文失败: $e');
      }
      if (!mounted) return;

      final wrapped = JsScriptService.buildExecutionWrapper(
        args.script,
        args.entryFunction,
      );
      final rawResult = await _webViewController
          .runJavaScriptReturningResult(wrapped)
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      final decoded = JsScriptService.decodeExecutionResult(rawResult);
      if (decoded == null) {
        _showParseFailedDialog(
          '脚本未返回结果，请确认脚本语法正确、入口函数已定义，'
          '且当前页面包含可解析的课程数据',
        );
        return;
      }
      if (decoded is! Map) {
        _showParseFailedDialog('脚本返回值格式不正确，应为课程数组或 { success, courses } 对象');
        return;
      }
      if (decoded['success'] == false) {
        _showParseFailedDialog(
          (decoded['error'] ?? decoded['message'] ?? '脚本执行失败').toString(),
        );
        return;
      }
      if (decoded['courses'] is! List) {
        _showParseFailedDialog('脚本未返回 courses 课程数组');
        return;
      }

      context.read<JwImportWebviewBloc>().add(ParseAndImportCourses(decoded));
    } catch (e) {
      if (!mounted) return;
      if (e is TimeoutException) {
        _showParseFailedDialog('脚本执行超时，请确认脚本没有死循环或长时间阻塞页面');
      } else {
        _showParseFailedDialog('脚本执行失败: $e');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isExecutingJs = false;
          _isCollectingFrames = false;
        });
      }
    }
  }

  /// 显示解析对话框
  void _showParseDialog(dynamic resultJson) {
    final html = resultJson['html'] as String;
    final args = context.read<JwImportWebviewBloc>().state.arguments;
    final aiArgs = args is AiImportWebviewArguments ? args : null;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('解析课程数据'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('已获取到页面内容（${html.length}字符）'),
            const SizedBox(height: 16),
            Text(
              args!.importMode == 'ai' ? '使用AI解析课程表数据...' : '使用系统服务解析课程表数据...',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 16),
            if (aiArgs != null) ...[
              Text('服务商: ${aiArgs.providerName}'),
              Text('AI模型: ${aiArgs.aiModel}'),
              if (aiArgs.maxTextLength > 0)
                Text('最大发送文本长度: ${aiArgs.maxTextLength}'),
              Text('BaseUrl: ${aiArgs.baseUrl}'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
          if (html.isNotEmpty)
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                context.read<JwImportWebviewBloc>().add(
                  ParseAndImportCourses(resultJson),
                );
              },
              child: const Text('开始解析'),
            ),
        ],
      ),
    );
  }

  void _showParseFailedDialog(String errorMessage) {
    _showErrorDialog('解析课程数据失败: $errorMessage', title: '解析失败');
  }

  /// 显示失败对话框
  ///
  /// 解析导入可能耗时较长，用户可能错过自动消失的 SnackBar，
  /// 因此失败信息改为需要用户手动关闭的对话框。
  void _showErrorDialog(String message, {String title = '解析导入失败'}) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  /// 显示更多选项
  void _showMoreOptions() {
    final bloc = context.read<JwImportWebviewBloc>();
    showModalBottomSheet(
      context: context,
      builder: (context) =>
          BlocBuilder<JwImportWebviewBloc, JwImportWebviewState>(
            bloc: bloc,
            builder: (context, state) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.refresh),
                    title: const Text('刷新页面'),
                    onTap: () {
                      Navigator.pop(context);
                      _refreshPage();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.arrow_back),
                    title: const Text('后退'),
                    onTap: () async {
                      Navigator.pop(context);
                      if (await _webViewController.canGoBack()) {
                        _webViewController.goBack();
                      }
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.arrow_forward),
                    title: const Text('前进'),
                    onTap: () async {
                      Navigator.pop(context);
                      if (await _webViewController.canGoForward()) {
                        _webViewController.goForward();
                      }
                    },
                  ),
                  SwitchListTile(
                    value: state.isDesktopMode,
                    onChanged: (value) {
                      bloc.add(ToggleDesktopMode(value));
                      _webViewController.setDesktopMode(value);
                    },
                    title: const Text('桌面版网站'),
                    secondary: const Icon(Icons.desktop_windows),
                  ),
                  ListTile(
                    leading: const Icon(Icons.cleaning_services_outlined),
                    title: const Text('清理缓存'),
                    subtitle: const Text('清除登录状态、Cookie 与网页缓存'),
                    onTap: () {
                      Navigator.pop(context);
                      _clearCache();
                    },
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.settings),
                    title: const Text('返回配置'),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
            ),
          ),
    );
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<JwImportWebviewBloc, JwImportWebviewState>(
      builder: (context, state) {
        // 参数未提供时显示错误页面
        if (state.arguments == null && state.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('教务系统')),
            body: Center(
              child: Text(
                state.errorMessage.isNotEmpty
                    ? state.errorMessage
                    : '未提供必要的参数，请返回配置页面进行设置',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(state.pageTitle),
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0,
            actions: [
              IconButton(
                icon: const Icon(Icons.more_vert),
                onPressed: _showMoreOptions,
                tooltip: '更多选项',
              ),
            ],
          ),
          body: Stack(
            children: [
              // WebView
              if (!state.hasError)
                FlutterWebView(
                  controller: _webViewController,
                  onPageStarted: (url) {
                    context.read<JwImportWebviewBloc>().add(
                      PageStarted(url: url),
                    );
                  },
                  onProgress: (progress) {
                    context.read<JwImportWebviewBloc>().add(
                      PageProgressUpdated(progress),
                    );
                  },
                  onPageFinished: (url, title) {
                    context.read<JwImportWebviewBloc>().add(
                      PageFinished(url: url, title: title),
                    );
                  },
                  onWebResourceError: (description) {
                    context.read<JwImportWebviewBloc>().add(
                      PageLoadError(description),
                    );
                  },
                ),

              // 加载进度条
              if (state.isLoading)
                LinearProgressIndicator(
                  value: state.loadingProgress,
                  backgroundColor: Colors.transparent,
                ),

              // 解析中遮罩
              if (state.isParsing ||
                  state.isImporting ||
                  _isExecutingJs ||
                  _isCollectingFrames)
                Container(
                  color: Colors.black54,
                  child: Center(
                    child: Card(
                      margin: const EdgeInsets.all(32),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 16),
                            Text(
                              state.isImporting
                                  ? '正在导入课程...'
                                  : (_isCollectingFrames
                                        ? '正在收集页面内容...'
                                        : (_isExecutingJs
                                              ? '正在执行导入脚本...'
                                              : (state.parsingStatus ??
                                                    '正在解析...'))),
                              style: Theme.of(context).textTheme.bodyLarge,
                              textAlign: TextAlign.center,
                            ),
                            if (_isExecutingJs) ...[
                              const SizedBox(height: 12),
                              Text(
                                '脚本：${state.arguments is JsImportWebviewArguments ? (state.arguments as JsImportWebviewArguments).scriptName : ''}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                            // AI返回内容长度提示
                            if (state.isParsing &&
                                state.aiResponseLength > 0) ...[
                              const SizedBox(height: 12),
                              Text(
                                'AI已返回内容：${state.aiResponseLength} 字符',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                            if (state.isParsing &&
                                (state.parseProvider?.isNotEmpty == true ||
                                    state.parseModelName?.isNotEmpty ==
                                        true)) ...[
                              const SizedBox(height: 12),
                              if (state.parseProvider?.isNotEmpty == true)
                                Text(
                                  '服务提供商：${state.parseProvider}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                              if (state.parseModelName?.isNotEmpty == true)
                                Text(
                                  '解析模型：${state.parseModelName}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                      ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // 错误页面
              if (state.hasError)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 80,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          '加载失败',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          state.errorMessage,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 32),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.arrow_back),
                              label: const Text('返回配置'),
                            ),
                            const SizedBox(width: 16),
                            FilledButton.icon(
                              onPressed: _refreshPage,
                              icon: const Icon(Icons.refresh),
                              label: const Text('重试'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          floatingActionButton:
              (state.hasError ||
                  state.isParsing ||
                  state.isImporting ||
                  _isExecutingJs ||
                  _isCollectingFrames)
              ? null
              : FloatingActionButton.extended(
                  onPressed: _parseAndImport,
                  icon: const Icon(Icons.upload),
                  label: const Text('解析导入'),
                  tooltip: '解析当前页面并导入课程数据',
                ),
        );
      },
    );
  }
}

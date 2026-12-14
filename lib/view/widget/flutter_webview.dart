import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';

/// 页面加载完成回调
typedef WebViewPageFinishedCallback = void Function(String? url, String? title);

/// iframe HTML 收集结果
class FrameCollectionResult {
  /// 顶层页面中保存 frame 数据的请求 ID
  final String requestId;

  /// 收集到的 frame 数量（包含顶层页面）
  final int frameCount;

  /// 是否在页面中找到了收集结果
  final bool found;

  const FrameCollectionResult({
    required this.requestId,
    required this.frameCount,
    required this.found,
  });

  /// 是否收集到了可用的 frame 内容
  bool get hasFrames => found && frameCount > 0 && requestId.isNotEmpty;
}

/// 控制 FlutterWebView 的控制器
class FlutterWebViewController {
  final Completer<void> _readyCompleter = Completer<void>();
  MethodChannel? _channel;

  void _setChannel(MethodChannel channel) {
    _channel = channel;
    if (!_readyCompleter.isCompleted) {
      _readyCompleter.complete();
    }
  }

  Future<T?> _invoke<T>(String method, [dynamic arguments]) async {
    await _readyCompleter.future;
    final channel = _channel;
    if (channel == null) return null;
    return channel.invokeMethod<T>(method, arguments);
  }

  /// 加载指定 URL
  Future<void> loadUrl(String url) => _invoke('loadUrl', {'url': url});

  /// 刷新当前页面
  Future<void> reload() => _invoke('reload');

  /// 是否可以返回到上一个页面
  Future<bool> canGoBack() async => (await _invoke<bool>('canGoBack')) ?? false;

  /// 是否可以前进到下一个页面
  Future<bool> canGoForward() async =>
      (await _invoke<bool>('canGoForward')) ?? false;

  /// 返回到上一个页面
  Future<void> goBack() => _invoke('goBack');

  /// 前进到下一个页面
  Future<void> goForward() => _invoke('goForward');

  /// 执行 JavaScript 脚本
  Future<String?> runJavaScriptReturningResult(String script) =>
      _invoke<String>('runJavascript', {'script': script});

  /// 收集当前页面所有 frame（含跨域 iframe）的 HTML
  Future<FrameCollectionResult?> collectFrameHtml() async {
    final raw = await _invoke<String>('collectFrameHtml');
    if (raw == null || raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return null;
      final requestId = data['requestId']?.toString() ?? '';
      final frameCount = (data['frameCount'] as num?)?.toInt() ?? 0;
      final found = data['found'] == true;
      return FrameCollectionResult(
        requestId: requestId,
        frameCount: frameCount,
        found: found,
      );
    } catch (_) {
      return null;
    }
  }

  /// 获取当前页面标题
  Future<String?> getTitle() => _invoke<String>('getTitle');

  /// 清除本地存储数据
  Future<void> clearLocalStorage() => _invoke('clearLocalStorage');

  /// 清除 Cookie 数据
  Future<void> clearCookies() => _invoke('clearCookies');

  /// 清除全部缓存数据（Cookie、本地存储、网页缓存与历史记录）
  Future<void> clearCache() => _invoke('clearCache');

  /// 设置 User-Agent
  Future<void> setUserAgent(String? userAgent) =>
      _invoke('setUserAgent', {'userAgent': userAgent});

  /// 设置桌面模式
  Future<void> setDesktopMode(bool enable) =>
      _invoke('setDesktopMode', {'enable': enable});
}

/// WebView的平台抽象接口
/// 暂时只实现了 Android 平台，其他平台请自行实现并注册
abstract class FlutterWebViewPlatform {
  const FlutterWebViewPlatform();

  static FlutterWebViewPlatform _instance =
      const _AndroidFlutterWebViewPlatform();

  static FlutterWebViewPlatform get instance => _instance;

  static set instance(FlutterWebViewPlatform platform) {
    _instance = platform;
  }

  Widget buildPlatformView({
    Key? key,
    required PlatformViewCreatedCallback onPlatformViewCreated,
    Map<String, dynamic>? params,
  });
}

/// Android 平台的 FlutterWebView 实现
class _AndroidFlutterWebViewPlatform extends FlutterWebViewPlatform {
  const _AndroidFlutterWebViewPlatform();

  @override
  Widget buildPlatformView({
    Key? key,
    required PlatformViewCreatedCallback onPlatformViewCreated,
    Map<String, dynamic>? params,
  }) {
    assert(
      defaultTargetPlatform == TargetPlatform.android,
      'FlutterWebView 默认实现仅支持 Android，请注册自定义平台。',
    );
    return AndroidView(
      key: key,
      viewType: 'com.gnahz.schedu/flutter_webview',
      onPlatformViewCreated: onPlatformViewCreated,
      creationParams: params,
      creationParamsCodec: const StandardMessageCodec(),
    );
  }
}

/// Flutter WebView 组件
class FlutterWebView extends StatefulWidget {
  final FlutterWebViewController controller;
  final ValueChanged<String?>? onPageStarted;
  final ValueChanged<double>? onProgress;
  final WebViewPageFinishedCallback? onPageFinished;
  final ValueChanged<String>? onWebResourceError;

  const FlutterWebView({
    super.key,
    required this.controller,
    this.onPageStarted,
    this.onProgress,
    this.onPageFinished,
    this.onWebResourceError,
  });

  @override
  State<FlutterWebView> createState() => _FlutterWebViewState();
}

class _FlutterWebViewState extends State<FlutterWebView> {
  MethodChannel? _methodChannel;

  void _onPlatformViewCreated(int viewId) {
    final channel = MethodChannel('com.gnahz.schedu/flutter_webview_$viewId');
    widget.controller._setChannel(channel);
    _methodChannel = channel;
    channel.setMethodCallHandler(_handleNativeCall);
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    final args = call.arguments as Map<dynamic, dynamic>?;
    switch (call.method) {
      case 'onPageStarted':
        widget.onPageStarted?.call(args?['url'] as String?);
        break;
      case 'onProgress':
        final progress = args?['progress'] as double? ?? 0;
        widget.onProgress?.call(progress);
        break;
      case 'onPageFinished':
        widget.onPageFinished?.call(
          args?['url'] as String?,
          args?['title'] as String?,
        );
        break;
      case 'onWebResourceError':
        widget.onWebResourceError?.call(
          args?['description'] as String? ?? '加载失败',
        );
        break;
      default:
        break;
    }
  }

  @override
  void dispose() {
    _methodChannel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FlutterWebViewPlatform.instance.buildPlatformView(
      key: widget.key,
      onPlatformViewCreated: _onPlatformViewCreated,
    );
  }
}

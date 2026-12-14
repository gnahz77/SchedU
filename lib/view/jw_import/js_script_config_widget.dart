import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../bloc/jw_import/jw_import_config_bloc.dart';
import '../../bloc/jw_import/jw_import_config_event.dart';
import '../../bloc/jw_import/jw_import_config_state.dart';
import '../../model/js_import_script.dart';
import '../../service/js_script_service.dart';

/// 手动输入模式下可一键插入的脚本模板
const String jsScriptTemplate = r'''
/**
 * SchedU 教务导入脚本模板
 *
 * 约定：
 * 1. 必须定义入口函数 parseSchedule（函数名可自定义，但需在仓库元数据中声明 entry）。
 * 2. 必须同步返回课程数组，或 { success: true, courses: [...] } 对象。
 * 3. 课程字段：name、position、teacher、weeks、day、sections。
 * 4. 脚本在当前教务系统页面中执行，可以直接访问 document / window。
 * 5. 如果课表位于跨域 iframe 中，可使用 getAllDocuments() 获取顶层和所有 frame 的文档。
 */
function parseSchedule() {
  const courses = [];

  // 示例：遍历页面中的所有表格
  // 若课表在 iframe 中，改为遍历 getAllDocuments()，使用 item.document
  const tables = document.querySelectorAll('table');
  for (const table of tables) {
    // TODO: 根据你学校的教务系统页面结构读取课程
    // 建议步骤：
    // 1. 从表头确定星期与列的对应关系
    // 2. 从行标题确定节次
    // 3. 从单元格中解析课程名、教师、地点、周次
  }

  if (courses.length === 0) {
    return {
      success: false,
      error: '未找到课程，请确认已打开课表页面，或调整脚本中的选择器'
    };
  }

  return { success: true, courses: courses };
}
''';

/// JS 脚本配置组件
class JsScriptConfigWidget extends StatelessWidget {
  const JsScriptConfigWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<JwImportConfigBloc, JwImportConfigState>(
      builder: (context, state) {
        if (state is! JwImportConfigLoaded) {
          return const SizedBox.shrink();
        }
        return _JsScriptConfigContent(state: state);
      },
    );
  }
}

class _JsScriptConfigContent extends StatefulWidget {
  final JwImportConfigLoaded state;

  const _JsScriptConfigContent({required this.state});

  @override
  State<_JsScriptConfigContent> createState() => _JsScriptConfigContentState();
}

class _JsScriptConfigContentState extends State<_JsScriptConfigContent> {
  late final TextEditingController _scriptUrlController;
  late final TextEditingController _manualController;

  @override
  void initState() {
    super.initState();
    _scriptUrlController = TextEditingController(
      text: widget.state.jsScriptUrl,
    );
    _manualController = TextEditingController(
      text: widget.state.jsManualScriptContent,
    );

    if (widget.state.jsScriptSource == 'repo' &&
        widget.state.jsScripts.isEmpty &&
        !widget.state.isLoadingJsScripts) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<JwImportConfigBloc>().add(const LoadJsScriptsEvent());
      });
    }
  }

  @override
  void didUpdateWidget(covariant _JsScriptConfigContent oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.state.jsScriptUrl != widget.state.jsScriptUrl &&
        _scriptUrlController.text != widget.state.jsScriptUrl) {
      _scriptUrlController.text = widget.state.jsScriptUrl;
    }
    if (oldWidget.state.jsManualScriptContent !=
            widget.state.jsManualScriptContent &&
        _manualController.text != widget.state.jsManualScriptContent) {
      _manualController.text = widget.state.jsManualScriptContent;
    }
  }

  @override
  void dispose() {
    _scriptUrlController.dispose();
    _manualController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final bloc = context.read<JwImportConfigBloc>();

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'JS脚本解析',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),

            SegmentedButton<String>(
              segments: const [
                ButtonSegment<String>(
                  value: 'repo',
                  label: Text('脚本仓库'),
                  icon: Icon(Icons.cloud_download_outlined),
                ),
                ButtonSegment<String>(
                  value: 'url',
                  label: Text('URL下载'),
                  icon: Icon(Icons.link),
                ),
                ButtonSegment<String>(
                  value: 'manual',
                  label: Text('手动输入'),
                  icon: Icon(Icons.edit_note),
                ),
              ],
              selected: {state.jsScriptSource},
              showSelectedIcon: false,
              onSelectionChanged: (selection) {
                bloc.add(UpdateJsScriptSourceEvent(selection.first));
              },
            ),
            const SizedBox(height: 16),

            switch (state.jsScriptSourceType) {
              JsScriptSourceType.repository => _buildRepositorySection(
                context,
                state,
                bloc,
              ),
              JsScriptSourceType.url => _buildUrlSection(context, state, bloc),
              JsScriptSourceType.manual => _buildManualSection(
                context,
                state,
                bloc,
              ),
            },

            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () {
                  bloc.add(const SaveConfigEvent());
                },
                icon: const Icon(Icons.save, size: 18),
                label: const Text('保存配置'),
              ),
            ),

            // 仓库模式下，自定义仓库的提醒放在仓库区域；URL / 手动输入同样
            // 属于用户自带脚本，因此保留通用安全提示。
            if (state.jsScriptSourceType != JsScriptSourceType.repository) ...[
              const SizedBox(height: 12),
              _buildSecurityNote(context),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRepositorySection(
    BuildContext context,
    JwImportConfigLoaded state,
    JwImportConfigBloc bloc,
  ) {
    final selectedId =
        state.jsScripts.any((script) => script.id == state.selectedJsScriptId)
        ? state.selectedJsScriptId
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey(selectedId),
                initialValue: selectedId,
                isExpanded: true,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: '选择脚本',
                  hintText: '请选择适配你学校的脚本',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                items: state.jsScripts
                    .map(
                      (script) => DropdownMenuItem<String>(
                        value: script.id,
                        child: Text(
                          '${script.name} · ${script.school}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: state.isLoadingJsScripts || state.jsScripts.isEmpty
                    ? null
                    : (value) {
                        if (value != null) {
                          bloc.add(SelectJsScriptEvent(value));
                        }
                      },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              onPressed: state.isLoadingJsScripts
                  ? null
                  : () {
                      bloc.add(const LoadJsScriptsEvent(forceRefresh: true));
                    },
              icon: state.isLoadingJsScripts
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              tooltip: '刷新脚本列表',
            ),
          ],
        ),

        if (state.isCustomJsRepository) ...[
          const SizedBox(height: 12),
          const _UntrustedRepositoryNote(),
        ],

        if (state.isLoadingJsScripts) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Text('正在从脚本仓库加载列表...', style: Theme.of(context).textTheme.bodySmall),
        ],

        if (state.jsScriptsError != null) ...[
          const SizedBox(height: 12),
          _buildMessageBox(
            context,
            icon: Icons.error_outline,
            message: state.jsScriptsError!,
            isError: true,
          ),
        ],

        if (!state.isLoadingJsScripts &&
            state.jsScripts.isEmpty &&
            state.jsScriptsError == null) ...[
          const SizedBox(height: 12),
          Text(
            '仓库中暂无脚本，或脚本列表尚未加载。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],

        if (state.selectedJsScript != null) ...[
          const SizedBox(height: 12),
          _buildSelectedScriptInfo(context, state, state.selectedJsScript!),
        ],

        if (state.isLoadingJsScript) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Text('正在下载脚本内容...', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ],

        if (state.jsScriptError != null) ...[
          const SizedBox(height: 12),
          _buildMessageBox(
            context,
            icon: Icons.error_outline,
            message: state.jsScriptError!,
            isError: true,
          ),
        ],

        if (!state.isLoadingJsScript &&
            state.jsRepoScriptContent.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.check_circle_outline,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '脚本已准备好，可以开始导入',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ],

        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _openRepositorySettings(context, state, bloc),
            icon: const Icon(Icons.settings_outlined, size: 18),
            label: const Text('仓库设置'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectedScriptInfo(
    BuildContext context,
    JwImportConfigLoaded state,
    JsImportScript script,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final host = Uri.tryParse(state.jwUrl)?.host ?? '';
    final hostMatches = script.matchesHost(host);
    final meta = [
      if (script.school.isNotEmpty) script.school,
      if (script.author.isNotEmpty) '作者 ${script.author}',
    ].join(' · ');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colorScheme.secondary.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  script.name,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'v${script.version}',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: colorScheme.secondary),
              ),
            ],
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              meta,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (script.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              script.description,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (hostMatches) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.verified, size: 16, color: colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '当前教务系统地址与该脚本的适配域名匹配',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colorScheme.primary),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUrlSection(
    BuildContext context,
    JwImportConfigLoaded state,
    JwImportConfigBloc bloc,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _scriptUrlController,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: '脚本 URL',
            hintText: 'https://example.com/schedu/script.js',
            prefixIcon: Icon(Icons.link),
            helperText: '请填写直接指向 .js 文件内容的 URL（raw 地址）',
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          keyboardType: TextInputType.url,
          onChanged: (value) {
            bloc.add(UpdateJsScriptUrlEvent(value));
          },
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonalIcon(
            onPressed: state.isLoadingJsScript
                ? null
                : () {
                    bloc.add(const DownloadJsScriptFromUrlEvent());
                  },
            icon: state.isLoadingJsScript
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download, size: 18),
            label: Text(state.isLoadingJsScript ? '下载中...' : '下载脚本'),
          ),
        ),
        if (state.jsScriptError != null) ...[
          const SizedBox(height: 12),
          _buildMessageBox(
            context,
            icon: Icons.error_outline,
            message: state.jsScriptError!,
            isError: true,
          ),
        ],
        if (state.jsUrlScriptContent.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.check_circle_outline,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '脚本已下载，可以开始导入',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildManualSection(
    BuildContext context,
    JwImportConfigLoaded state,
    JwImportConfigBloc bloc,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _manualController,
          minLines: 8,
          maxLines: 16,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            labelText: '脚本内容',
            hintText: '在此粘贴或编写 JavaScript 脚本...',
            alignLabelWithHint: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          onChanged: (value) {
            bloc.add(UpdateManualJsScriptContentEvent(value));
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () {
                _manualController.text = jsScriptTemplate;
                _manualController.selection = TextSelection.collapsed(
                  offset: _manualController.text.length,
                );
                bloc.add(
                  const UpdateManualJsScriptContentEvent(jsScriptTemplate),
                );
              },
              icon: const Icon(Icons.code, size: 18),
              label: const Text('插入示例模板'),
            ),
            const Spacer(),
            Text(
              '${state.jsManualScriptContent.length} 字符',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '入口函数：parseSchedule()。脚本必须同步返回课程数组或 '
          '{ success, courses } 对象。跨域 iframe 可使用 getAllDocuments()。',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Future<void> _openRepositorySettings(
    BuildContext context,
    JwImportConfigLoaded state,
    JwImportConfigBloc bloc,
  ) async {
    final result = await showDialog<_RepositorySettingsResult>(
      context: context,
      builder: (dialogContext) => _RepositorySettingsDialog(
        initialSource: state.jsRepositorySourceType,
        initialUrl: state.jsScriptRepositoryUrl,
        onShowSpec: () => _showScriptSpecDialog(dialogContext),
        onOpenRepository: () =>
            _openUrl(dialogContext, JsScriptService.defaultRepositoryUrl),
      ),
    );
    if (result == null || !mounted) return;

    bloc.add(
      ApplyJsScriptRepositorySettingsEvent(
        source: result.source,
        url: result.customUrl,
      ),
    );
  }

  Widget _buildSecurityNote(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.security, size: 18, color: colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '脚本会在教务系统网页中执行，拥有与该网页相同的权限。'
              '请仅使用来源可信的脚本，不要在脚本中处理或上传账号密码。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBox(
    BuildContext context, {
    required IconData icon,
    required String message,
    required bool isError,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = isError ? colorScheme.error : colorScheme.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  void _showScriptSpecDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('JS 脚本编写规范'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '脚本会在教务系统页面中执行。请定义入口函数 '
                  'parseSchedule()，同步返回课程数组或 { success, courses } 对象。',
                ),
                const SizedBox(height: 12),
                const Text('课程字段：'),
                const SizedBox(height: 4),
                Text(
                  'name（课程名）、position（地点）、teacher（教师）、'
                  'weeks（周次数组）、day（1-7）、sections（节次数组）',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const SelectableText(
                    "function parseSchedule() {\n"
                    "  return {\n"
                    "    success: true,\n"
                    "    courses: [\n"
                    "      {\n"
                    "        name: '高等数学',\n"
                    "        position: '教学楼A101',\n"
                    "        teacher: '张老师',\n"
                    "        weeks: [1, 2, 3, 4, 5, 6, 7, 8],\n"
                    "        day: 1,\n"
                    "        sections: [1, 2]\n"
                    "      }\n"
                    "    ]\n"
                    "  };\n"
                    "}",
                    style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '注意事项：\n'
                  '• 入口函数必须是同步函数，不支持返回 Promise。\n'
                  '• 脚本只能访问当前网页中的数据，不要上传账号密码等敏感信息。\n'
                  '• 若解析失败，可返回 { success: false, error: "错误原因" }。\n'
                  '• 完整的仓库结构与贡献流程请查看 GitHub 仓库文档。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _openUrl(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法打开链接')));
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('打开链接失败: $e')));
    }
  }
}

/// 仓库设置弹窗返回结果
class _RepositorySettingsResult {
  final JsScriptRepositorySource source;
  final String customUrl;

  const _RepositorySettingsResult({
    required this.source,
    required this.customUrl,
  });
}

/// 脚本仓库设置弹窗
class _RepositorySettingsDialog extends StatefulWidget {
  final JsScriptRepositorySource initialSource;
  final String initialUrl;
  final VoidCallback onShowSpec;
  final VoidCallback onOpenRepository;

  const _RepositorySettingsDialog({
    required this.initialSource,
    required this.initialUrl,
    required this.onShowSpec,
    required this.onOpenRepository,
  });

  @override
  State<_RepositorySettingsDialog> createState() =>
      _RepositorySettingsDialogState();
}

class _RepositorySettingsDialogState extends State<_RepositorySettingsDialog> {
  late JsScriptRepositorySource _source;
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    _source = widget.initialSource;
    _urlController = TextEditingController(text: widget.initialUrl);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  bool get _isCustom => _source == JsScriptRepositorySource.custom;

  bool get _canApply => !_isCustom || _urlController.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('脚本仓库设置'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('选择脚本来源', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              _RepositorySourceTile(
                icon: Icons.cloud_outlined,
                title: '默认仓库',
                subtitle: '从官方仓库获取最新脚本列表',
                selected: _source == JsScriptRepositorySource.official,
                onTap: () {
                  setState(() => _source = JsScriptRepositorySource.official);
                },
              ),
              _RepositorySourceTile(
                icon: Icons.speed_outlined,
                title: '默认仓库（jsDelivr 镜像加速）',
                subtitle: '国内网络更稳定，推荐使用',
                recommended: true,
                selected: _source == JsScriptRepositorySource.officialMirror,
                onTap: () {
                  setState(
                    () => _source = JsScriptRepositorySource.officialMirror,
                  );
                },
              ),
              _RepositorySourceTile(
                icon: Icons.dns_outlined,
                title: '自定义仓库地址',
                subtitle: '使用其他开发者或学校维护的脚本仓库',
                selected: _isCustom,
                onTap: () {
                  setState(() => _source = JsScriptRepositorySource.custom);
                },
              ),
              if (_isCustom) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _urlController,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: '自定义仓库地址',
                    hintText: JsScriptService.defaultRepositoryUrl,
                    helperText: '支持 GitHub 仓库地址、raw 地址，或直接指向 index.json 的地址。',
                    helperMaxLines: 3,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  keyboardType: TextInputType.url,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                const _UntrustedRepositoryNote(detailed: true),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: widget.onShowSpec,
                    icon: const Icon(Icons.description_outlined, size: 18),
                    label: const Text('查看编写规范'),
                  ),
                  TextButton.icon(
                    onPressed: widget.onOpenRepository,
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('打开脚本仓库'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _canApply
              ? () {
                  Navigator.pop(
                    context,
                    _RepositorySettingsResult(
                      source: _source,
                      customUrl: _urlController.text.trim(),
                    ),
                  );
                }
              : null,
          child: const Text('保存并刷新'),
        ),
      ],
    );
  }
}

/// 仓库来源单选项
class _RepositorySourceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool recommended;
  final VoidCallback onTap;

  const _RepositorySourceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.recommended = false,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                : null,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? colorScheme.primary.withValues(alpha: 0.5)
                  : colorScheme.outlineVariant,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 20,
                color: selected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (recommended) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '推荐',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: colorScheme.primary),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                size: 20,
                color: selected
                    ? colorScheme.primary
                    : colorScheme.outlineVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 自定义仓库不可信提醒
class _UntrustedRepositoryNote extends StatelessWidget {
  final bool detailed;

  const _UntrustedRepositoryNote({this.detailed = false});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (detailed) ...[
                  Text(
                    '不可信仓库源提醒',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  detailed
                      ? '自定义仓库的脚本未经 SchedU 官方审核，可能读取或操作当前教务系统页面。'
                            '请仅使用你信任的仓库，不要导入来源不明的脚本。'
                      : '当前使用自定义仓库源，脚本未经 SchedU 官方审核，请确认来源可信。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

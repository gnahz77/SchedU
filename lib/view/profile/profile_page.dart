import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:schedu/bloc/settings/settings_bloc.dart';
import 'package:schedu/bloc/settings/settings_event.dart';
import 'package:schedu/bloc/settings/settings_state.dart';
import 'package:schedu/gen/assets.gen.dart';
import 'package:schedu/model/app_settings.dart';
import 'package:schedu/model/section_time.dart';
import 'package:schedu/service/course_import_service.dart';
import 'package:schedu/service/app_update_service.dart';
import 'package:schedu/service/class_reminder_service.dart';
import 'package:schedu/view/widget/app_update_dialog.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../bloc/settings/settings_side_effect.dart';
import '../route_names.dart';
import 'section_times_dialog.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

/// 个人设置页面
class _ProfilePageState extends State<ProfilePage> with WidgetsBindingObserver {
  static const MethodChannel _widgetChannel = MethodChannel(
    'com.gnahz.schedu/main',
  );

  final AppUpdateService _appUpdateService = AppUpdateService();
  StreamSubscription<SettingsSideEffectEvent>? _sideEffectSub;
  String _appVersion = '';
  bool _checkingUpdate = false;
  bool _enablingClassReminder = false;
  bool _waitingForExactAlarmPermission = false;
  ClassReminderPermissionStatus? _reminderPermissionStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sideEffectSub = context.read<SettingsBloc>().sideEffect.listen(
      _handleSideEffect,
    );
    _loadAppVersion();
    _refreshReminderPermissionStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sideEffectSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _refreshReminderPermissionStatus();
    if (_waitingForExactAlarmPermission) {
      _waitingForExactAlarmPermission = false;
      _completeClassReminderEnable();
    }
  }

  Future<void> _refreshReminderPermissionStatus() async {
    if (!Platform.isAndroid) return;
    final status = await ClassReminderService.getPermissionStatus();
    if (!mounted) return;
    setState(() {
      _reminderPermissionStatus = status;
    });
  }

  Future<void> _loadAppVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() {
      _appVersion = info.version;
    });
  }

  void _handleSideEffect(SettingsSideEffectEvent event) {
    if (!context.mounted) return;
    if (event is SettingsNormalMessage) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(event.message)));
    } else if (event is SettingsSuccessMessage) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(event.message), backgroundColor: Colors.green),
      );
    } else if (event is SettingsErrorMessage) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(event.error), backgroundColor: Colors.red),
      );
    }
  }

  /// 检查更新
  Future<void> _handleManualUpdateCheck() async {
    if (_checkingUpdate) return;
    _checkingUpdate = true;

    NavigatorState? loadingNavigator;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        loadingNavigator = Navigator.of(dialogContext);
        return const Center(child: CircularProgressIndicator());
      },
    );

    try {
      final prompt = await _appUpdateService.checkForUpdate(manual: true);

      if (loadingNavigator?.mounted ?? false) {
        loadingNavigator!.pop();
      }

      if (!mounted) return;

      if (prompt == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('当前已是最新版本')));
        return;
      }

      final action = await showDialog<AppUpdateDialogAction>(
        context: context,
        builder: (context) => AppUpdateDialog(
          currentVersion: prompt.currentVersion,
          latestVersion: prompt.latestVersion,
        ),
      );

      if (!mounted || action == null) return;

      if (action == AppUpdateDialogAction.snooze) {
        await _appUpdateService.skipVersion(prompt.latestVersion);
        return;
      }

      if (action == AppUpdateDialogAction.update) {
        final uri = Uri.tryParse(prompt.releaseUrl);
        if (uri == null) return;

        try {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {
          // 外部浏览器跳转失败时静默忽略，避免影响使用体验
        }
      }
    } catch (_) {
      if (loadingNavigator?.mounted ?? false) {
        loadingNavigator!.pop();
      }

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('检查更新失败，请稍后重试')));
    } finally {
      _checkingUpdate = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SettingsBloc, SettingsState>(
      builder: (context, settingsState) {
        if (settingsState.loading) {
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (context) =>
                const Center(child: CircularProgressIndicator()),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('我的'),
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0,
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // 用户信息卡片
              Card(
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: InkWell(
                  onTap: () {
                    showLicensePage(
                      context: context,
                      applicationName: 'SchedU',
                      applicationVersion: _appVersion,
                      applicationIcon: SvgPicture.asset(
                        Assets.images.scheduIcon,
                        width: 52,
                        height: 52,
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        SvgPicture.asset(
                          Assets.images.scheduIcon,
                          width: 52,
                          height: 52,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SchedU',
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'v$_appVersion',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // 课程设置分组
              Text(
                '课程设置',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),

              // 课程管理
              _buildSettingItem(
                context,
                icon: Icons.school_outlined,
                title: '课程管理',
                subtitle: '添加、编辑、删除课程',
                onTap: () {
                  Navigator.pushNamed(context, RouteNames.COURSE_MANAGEMENT);
                },
              ),
              // 考试日程
              _buildSettingItem(
                context,
                icon: Icons.assignment_outlined,
                title: '考试日程',
                subtitle: '管理考试安排与倒计时',
                onTap: () {
                  Navigator.pushNamed(context, RouteNames.EXAM_SCHEDULE);
                },
              ),
              // 开学时间设置
              _StartSemesterSettingItem(
                startDate: DateTime.fromMillisecondsSinceEpoch(
                  settingsState.appSettings.startSemester,
                ),
              ),
              // 学期总周数设置
              _buildSettingItem(
                context,
                icon: Icons.calendar_view_week_outlined,
                title: '学期总周数',
                subtitle: '当前设置: ${settingsState.appSettings.totalWeeks}周',
                onTap: () => _showTotalWeeksSettingDialog(
                  context,
                  settingsState.appSettings.totalWeeks,
                ),
              ),
              // 每日节数设置
              _buildSettingItem(
                context,
                icon: Icons.format_list_numbered_outlined,
                title: '每日节数',
                subtitle:
                    '当前设置: ${settingsState.appSettings.totalDailySections}节',
                onTap: () => _showTimePeriodSettingDialog(
                  context,
                  settingsState.appSettings.morningSections,
                  settingsState.appSettings.afternoonSections,
                  settingsState.appSettings.eveningSections,
                ),
              ),
              // 上课时间设置
              _buildSettingItem(
                context,
                icon: Icons.access_time_outlined,
                title: '上课时间',
                subtitle: '设置每节课的起止时间',
                onTap: () => _showSectionTimesSettingDialog(
                  context,
                  settingsState.appSettings.sectionTimes,
                  settingsState.appSettings.totalDailySections,
                ),
              ),
              // 显示周末开关
              _buildSwitchSettingItem(
                context,
                icon: Icons.weekend_outlined,
                title: '显示周末',
                subtitle: '在周视图中显示周六、周日',
                value: settingsState.appSettings.showWeekend,
                onChanged: (value) {
                  context.read<SettingsBloc>().add(
                    UpdateWeeklyScheduleDisplay(showWeekend: value),
                  );
                },
              ),
              // 显示非本周课程开关
              _buildSwitchSettingItem(
                context,
                icon: Icons.visibility_outlined,
                title: '显示非本周课程',
                subtitle: '在周视图中以灰色显示非本周的课程',
                value: settingsState.appSettings.showNonCurrentWeekCourses,
                onChanged: (value) {
                  context.read<SettingsBloc>().add(
                    UpdateShowNonCurrentWeekCourses(value),
                  );
                },
              ),
              // 上课提醒
              if (Platform.isAndroid) ...[
                _buildSwitchSettingItem(
                  context,
                  icon: Icons.notifications_active_outlined,
                  title: '上课提醒',
                  subtitle: _classReminderSubtitle(settingsState.appSettings),
                  value: settingsState.appSettings.classReminderEnabled,
                  onChanged: _enablingClassReminder
                      ? null
                      : _handleClassReminderToggle,
                ),
                if (settingsState.appSettings.classReminderEnabled)
                  _buildSettingItem(
                    context,
                    icon: Icons.timer_outlined,
                    title: '提前提醒时间',
                    subtitle:
                        '提前 ${settingsState.appSettings.classReminderAdvanceMinutes} 分钟提醒',
                    onTap: () => _showClassReminderAdvanceDialog(
                      settingsState.appSettings.classReminderAdvanceMinutes,
                    ),
                  ),
              ],
              const SizedBox(height: 24),

              // 数据管理分组
              Text(
                '数据管理',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),

              // 导入课程
              _buildSettingItem(
                context,
                icon: Icons.file_download_outlined,
                title: '导入课程',
                subtitle: '支持JSON文件导入（可含时间表配置）',
                onTap: () => _showJsonImportDialog(context),
              ),
              // 教务导入
              _buildSettingItem(
                context,
                icon: Icons.language_outlined,
                title: '教务导入',
                subtitle: '从教务系统导入课程',
                onTap: () => {
                  Navigator.pushNamed(context, RouteNames.JW_IMPORT_CONFIG),
                },
              ),
              // 导出课程
              _buildSettingItem(
                context,
                icon: Icons.file_upload_outlined,
                title: '导出课程',
                subtitle: '导出为JSON文件（含时间表配置）',
                onTap: () => _showExportDialog(context),
              ),

              const SizedBox(height: 24),

              // 其他设置分组
              Text(
                '其他',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),

              // 主题设置
              _buildSettingItem(
                context,
                icon: Icons.brightness_6_outlined,
                title: '主题设置',
                subtitle: _getThemeModeText(
                  settingsState.appSettings.themeMode,
                ),
                onTap: () => _showThemeSettingDialog(
                  context,
                  settingsState.appSettings.themeMode,
                ),
              ),
              // 添加小组件
              _buildSettingItem(
                context,
                icon: Icons.widgets_outlined,
                title: '添加小组件',
                subtitle: '将“今日课程”桌面小组件固定到桌面',
                onTap: () => _handleAddWidgetTap(context),
              ),
              // 检查新版本
              _buildSettingItem(
                context,
                icon: Icons.system_update_outlined,
                title: '检查新版本',
                subtitle: '手动检查应用更新',
                onTap: _handleManualUpdateCheck,
              ),
              const SizedBox(height: 32),
            ],
          ),
        );
      },
    );
  }

  String _classReminderSubtitle(AppSettings settings) {
    if (!settings.classReminderEnabled) {
      return '开启后在上课前通过通知提醒你';
    }
    final status = _reminderPermissionStatus;
    if (status != null && status.supported) {
      if (!status.exactAlarmGranted) {
        return '精确闹钟权限未开启，提醒可能无法生效';
      }
      if (!status.notificationGranted) {
        return '通知权限未开启，无法收到上课提醒';
      }
    }
    return '上课前 ${settings.classReminderAdvanceMinutes} 分钟通知提醒';
  }

  Future<void> _handleClassReminderToggle(bool enabled) async {
    if (!enabled) {
      context.read<SettingsBloc>().add(const UpdateClassReminderEnabled(false));
      await ClassReminderService.cancelSchedule();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('上课提醒已关闭')));
      return;
    }

    if (!Platform.isAndroid) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('上课提醒目前仅支持 Android')));
      return;
    }
    if (_enablingClassReminder) return;

    setState(() => _enablingClassReminder = true);
    final waiting = await _ensureClassReminderPermissions();
    if (!waiting && mounted) {
      setState(() => _enablingClassReminder = false);
    }
  }

  /// 检查权限并开启提醒
  ///
  /// 返回 true 表示正在等待用户从系统设置返回应用。
  Future<bool> _ensureClassReminderPermissions() async {
    var status = await ClassReminderService.getPermissionStatus();
    if (!mounted) return false;
    setState(() => _reminderPermissionStatus = status);

    if (!status.supported) {
      _showClassReminderMessage('当前系统不支持精确闹钟提醒');
      return false;
    }

    if (!status.exactAlarmGranted) {
      final goToSettings = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('需要精确闹钟权限'),
          content: const Text(
            '为了确保上课提醒能准时弹出，请允许 SchedU 使用精确闹钟。\n\n'
            '开启后返回应用，提醒会自动启用。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('暂不开启'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('去开启'),
            ),
          ],
        ),
      );
      if (!mounted || goToSettings != true) return false;

      _waitingForExactAlarmPermission = true;
      final launched = await ClassReminderService.requestExactAlarmPermission();
      if (!mounted) return false;
      if (!launched) {
        _waitingForExactAlarmPermission = false;
        _showClassReminderMessage('无法打开系统设置，请手动开启精确闹钟权限');
        return false;
      }

      // 极少数情况下权限在弹窗期间已经被授予，此时无需等待页面返回。
      final latest = await ClassReminderService.getPermissionStatus();
      if (!mounted) return false;
      setState(() => _reminderPermissionStatus = latest);
      if (!latest.exactAlarmGranted) {
        return true;
      }
      _waitingForExactAlarmPermission = false;
      status = latest;
    }

    if (!status.notificationGranted) {
      final granted =
          await ClassReminderService.requestNotificationPermission();
      await _refreshReminderPermissionStatus();
      if (!granted) {
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('通知权限未开启'),
              content: const Text('没有通知权限时无法收到上课提醒。请在系统设置中允许 SchedU 发送通知后重试。'),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('知道了'),
                ),
              ],
            ),
          );
        }
        return false;
      }
    }

    if (!mounted) return false;
    context.read<SettingsBloc>().add(const UpdateClassReminderEnabled(true));
    _showClassReminderMessage('上课提醒已开启');
    return false;
  }

  Future<void> _completeClassReminderEnable() async {
    if (!mounted) return;
    final status = await ClassReminderService.getPermissionStatus();
    if (!mounted) return;
    setState(() => _reminderPermissionStatus = status);

    if (!status.exactAlarmGranted) {
      setState(() => _enablingClassReminder = false);
      _showClassReminderMessage('未开启精确闹钟权限，上课提醒未启用');
      return;
    }

    setState(() => _enablingClassReminder = true);
    final waiting = await _ensureClassReminderPermissions();
    if (!waiting && mounted) {
      setState(() => _enablingClassReminder = false);
    }
  }

  void _showClassReminderMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showClassReminderAdvanceDialog(int currentMinutes) {
    var selected = currentMinutes;
    final settingsBloc = context.read<SettingsBloc>();
    final messenger = ScaffoldMessenger.of(context);

    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('提前提醒时间'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioGroup<int>(
                groupValue: selected,
                onChanged: (value) {
                  if (value == null) return;
                  setDialogState(() => selected = value);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: AppSettings.classReminderAdvanceOptions.map((
                    minutes,
                  ) {
                    return RadioListTile<int>(
                      title: Text('提前 $minutes 分钟'),
                      value: minutes,
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                settingsBloc.add(UpdateClassReminderAdvanceMinutes(selected));
                messenger.showSnackBar(
                  SnackBar(content: Text('已设置为提前 $selected 分钟提醒')),
                );
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建设置项
  Widget _buildSettingItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Icon(
          Icons.chevron_right,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        onTap: onTap,
      ),
    );
  }

  /// 构建开关设置项
  Widget _buildSwitchSettingItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: SwitchListTile(
        secondary: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        value: value,
        onChanged: onChanged,
        activeColor: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  /// 显示学期总周数设置对话框
  void _showTotalWeeksSettingDialog(
    BuildContext context,
    int currentTotalWeeks,
  ) {
    int totalWeeks = currentTotalWeeks;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('设置学期总周数'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('请选择本学期总共有多少周：'),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              value: totalWeeks,
              decoration: const InputDecoration(
                labelText: '学期总周数',
                border: OutlineInputBorder(),
              ),
              items:
                  List.generate(25, (index) => index + 10) // 10-34周的选择
                      .map(
                        (weeks) => DropdownMenuItem(
                          value: weeks,
                          child: Text('$weeks周'),
                        ),
                      )
                      .toList(),
              onChanged: (value) {
                if (value != null) {
                  totalWeeks = value;
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              context.read<SettingsBloc>().add(UpdateTotalWeeks(totalWeeks));
              Navigator.of(context).pop();
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('学期总周数已设置为$totalWeeks周')));
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  /// 显示时间段设置对话框
  void _showTimePeriodSettingDialog(
    BuildContext context,
    int currentMorning,
    int currentAfternoon,
    int currentEvening,
  ) {
    int morningSections = currentMorning;
    int afternoonSections = currentAfternoon;
    int eveningSections = currentEvening;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('课程时间段设置'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('设置上午、下午、晚上的课程节数：'),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              value: morningSections,
              decoration: const InputDecoration(
                labelText: '上午节数',
                border: OutlineInputBorder(),
              ),
              items: List.generate(9, (index) => index)
                  .map(
                    (sections) => DropdownMenuItem(
                      value: sections,
                      child: Text('$sections节'),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  morningSections = value;
                }
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: afternoonSections,
              decoration: const InputDecoration(
                labelText: '下午节数',
                border: OutlineInputBorder(),
              ),
              items: List.generate(9, (index) => index)
                  .map(
                    (sections) => DropdownMenuItem(
                      value: sections,
                      child: Text('$sections节'),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  afternoonSections = value;
                }
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: eveningSections,
              decoration: const InputDecoration(
                labelText: '晚上节数',
                border: OutlineInputBorder(),
              ),
              items: List.generate(7, (index) => index)
                  .map(
                    (sections) => DropdownMenuItem(
                      value: sections,
                      child: Text('$sections节'),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  eveningSections = value;
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              context.read<SettingsBloc>().add(
                UpdateSectionConfig(
                  morningSections,
                  afternoonSections,
                  eveningSections,
                ),
              );

              Navigator.of(context).pop();
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('课程时间段设置已更新')));
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  /// 显示节次时间设置对话框
  void _showSectionTimesSettingDialog(
    BuildContext context,
    List<SectionTime> currentSectionTimes,
    int maxSections,
  ) {
    final settingsState = context.read<SettingsBloc>().state;
    final editableSectionTimes = {
      for (final sectionTime in currentSectionTimes)
        sectionTime.section: sectionTime,
    };

    for (int i = 1; i <= maxSections; i++) {
      editableSectionTimes.putIfAbsent(
        i,
        () => SectionTime(section: i, startTime: '', endTime: ''),
      );
    }

    showDialog(
      context: context,
      builder: (context) => SectionTimesSettingDialog(
        editableSectionTimes: editableSectionTimes,
        maxSections: maxSections,
        morningSections: settingsState.appSettings.morningSections,
        afternoonSections: settingsState.appSettings.afternoonSections,
        eveningSections: settingsState.appSettings.eveningSections,
        onParseTimeOfDay: _parseTimeOfDay,
        onFormatTimeOfDay: _formatTimeOfDay,
      ),
    );
  }

  TimeOfDay? _parseTimeOfDay(String value) {
    if (value.isEmpty) return null;
    final parts = value.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  String _formatTimeOfDay(TimeOfDay value) {
    final hours = value.hour.toString().padLeft(2, '0');
    final minutes = value.minute.toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  /// 显示主题设置对话框
  void _showThemeSettingDialog(
    BuildContext context,
    ThemeMode currentThemeMode,
  ) {
    ThemeMode selectedTheme = currentThemeMode;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('主题设置'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<ThemeMode>(
                title: const Text('跟随系统'),
                value: ThemeMode.system,
                groupValue: selectedTheme,
                onChanged: (value) {
                  setState(() => selectedTheme = value!);
                },
              ),
              RadioListTile<ThemeMode>(
                title: const Text('浅色模式'),
                value: ThemeMode.light,
                groupValue: selectedTheme,
                onChanged: (value) {
                  setState(() => selectedTheme = value!);
                },
              ),
              RadioListTile<ThemeMode>(
                title: const Text('深色模式'),
                value: ThemeMode.dark,
                groupValue: selectedTheme,
                onChanged: (value) {
                  setState(() => selectedTheme = value!);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                context.read<SettingsBloc>().add(
                  UpdateThemeMode(selectedTheme),
                );
                Navigator.of(context).pop();
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }

  String _getThemeModeText(ThemeMode themeMode) {
    switch (themeMode) {
      case ThemeMode.system:
        return '跟随系统';
      case ThemeMode.light:
        return '浅色模式';
      case ThemeMode.dark:
        return '深色模式';
    }
  }

  Future<void> _handleAddWidgetTap(BuildContext context) async {
    if (!Platform.isAndroid) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('桌面小组件目前仅支持在Android上添加')));
      return;
    }

    try {
      final success = await _widgetChannel.invokeMethod<bool>('addDailyWidget');
      if (success == true && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已请求添加“今日课程”小组件')));
      }
    } on PlatformException catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('添加小组件失败：${e.message ?? '未知错误'}')));
    } catch (_) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('添加小组件失败，请稍后再试')));
    }
  }

  /// 显示JSON导入对话框（支持课程和时间表）
  void _showJsonImportDialog(BuildContext context) {
    final bloc = context.read<SettingsBloc>();
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导入课程'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('选择包含课程信息的JSON文件进行导入。'),
              const SizedBox(height: 16),
              const Text(
                '导入将更新课程与时间表配置；如文件中包含 exams 字段，也会更新考试日程。',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),
              const Text(
                '支持的JSON格式：',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              ...CourseImportService.getFieldDescriptions().entries.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• ${entry.key}: ${entry.value}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _showExampleDialog(dialogContext),
                      icon: const Icon(Icons.code, size: 16),
                      label: const Text('查看示例'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(
                          dialogContext,
                        ).colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                '注意：导入将清空现有课程数据！',
                style: TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              await importCoursesFromFile(context);
            },
            icon: const Icon(Icons.download, size: 16),
            label: const Text('选择文件'),
          ),
        ],
      ),
    );
  }

  /// 显示导出课程对话框
  void _showExportDialog(BuildContext context) {
    final bloc = context.read<SettingsBloc>();
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('导出课程'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('将当前的课程、考试日程和时间表配置导出为JSON文件。'),
            SizedBox(height: 16),
            Text('导出内容包括：', style: TextStyle(fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text('• 所有课程信息', style: TextStyle(fontSize: 12)),
            Text('• 所有考试日程（如已添加）', style: TextStyle(fontSize: 12)),
            Text('• 时间表配置（总周数、开学时间、节次时间等）', style: TextStyle(fontSize: 12)),
            SizedBox(height: 12),
            Text(
              '导出的文件可用于备份或导入到其他设备。',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.of(dialogContext).pop();
              bloc.add(ExportCourseTimes());
            },
            icon: const Icon(Icons.upload, size: 16),
            label: const Text('导出'),
          ),
        ],
      ),
    );
  }

  /// 显示示例JSON格式对话框
  void _showExampleDialog(BuildContext context) {
    final exampleJson = CourseImportService.getExampleJsonFormat();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('JSON格式示例'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '请按照以下格式准备JSON文件：',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.maxFinite,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: SelectableText(
                  exampleJson,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: exampleJson));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已复制到剪贴板')),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text('复制'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  /// 从文件导入课程（支持同时导入时间表配置）
  Future<void> importCoursesFromFile(BuildContext context) async {
    final bloc = context.read<SettingsBloc>();
    // 选择并读取文件
    final ImportData importData;
    try {
      final result = await CourseImportService.pickAndReadJsonFile();
      if (result == null) return; // 用户取消选择
      importData = result;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('导入失败：${e.toString()}')));
      }
      return;
    }
    if (!context.mounted) return;
    // 确认对话框
    final hasTimer = importData.scheduleConfig != null;
    final hasExams = importData.exams != null;
    final examCount = importData.exams?.length ?? 0;
    final extraParts = <String>[
      if (hasTimer) '时间表配置',
      if (hasExams) '$examCount 场考试',
    ];
    final replacedParts = <String>[
      '所有课程数据',
      if (hasTimer) '时间表配置',
      if (hasExams) '考试日程',
    ];
    final confirmMessage = extraParts.isEmpty
        ? '找到 ${importData.courses.length} 门课程，确定要导入吗？\n\n注意：这将清空现有的${replacedParts.join('和')}！'
        : '找到 ${importData.courses.length} 门课程${extraParts.map((part) => '、$part').join()}，确定要导入吗？\n\n注意：这将清空现有的${replacedParts.join('和')}！';
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认导入'),
        content: Text(confirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop(true);
              bloc.add(ImportCourseTimes(importData));
            },
            child: const Text('确定导入'),
          ),
        ],
      ),
    );
  }
}

/// 开学日期设置卡片
class _StartSemesterSettingItem extends StatelessWidget {
  final DateTime? startDate;

  const _StartSemesterSettingItem({this.startDate});

  Future<void> _pickStartDate(BuildContext context) async {
    final now = DateTime.now();

    DateTime initialDate = startDate ?? now;

    final firstDate = DateTime(now.year - 5);
    final lastDate = DateTime(now.year + 5, 12, 31);

    if (initialDate.isBefore(firstDate)) {
      initialDate = firstDate;
    } else if (initialDate.isAfter(lastDate)) {
      initialDate = lastDate;
    }

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );

    if (pickedDate == null) return;

    final normalized = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
    );

    if (context.mounted) {
      context.read<SettingsBloc>().add(UpdateStartSemesterDate(normalized));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('开学日期已更新')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = startDate == null
        ? '未设置开学日期，点击进行设置'
        : '当前：${_formatDate(startDate!)}';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ListTile(
        leading: Icon(
          Icons.calendar_month,
          color: Theme.of(context).colorScheme.primary,
        ),
        title: Text(
          '开学日期设置',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: Icon(
          Icons.chevron_right,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        onTap: () => _pickStartDate(context),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}年$month月$day日';
  }
}

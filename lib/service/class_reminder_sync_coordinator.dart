import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:schedu/model/app_settings.dart';
import 'package:schedu/repository/app_settings_store.dart';
import 'package:schedu/repository/course_repository.dart';
import 'package:schedu/service/class_reminder_service.dart';

/// 上课提醒同步协调器
///
/// 监听课程和设置变化，合并短时间内的多次变更后重新安排精确闹钟。
class ClassReminderSyncCoordinator with WidgetsBindingObserver {
  final CourseRepository _courseRepository;
  final AppSettingsStore _settingsStore;

  StreamSubscription<void>? _courseSubscription;
  StreamSubscription<AppSettings>? _settingsSubscription;
  Timer? _debounceTimer;
  bool _disposed = false;

  ClassReminderSyncCoordinator(this._courseRepository, this._settingsStore) {
    WidgetsBinding.instance.addObserver(this);
    _courseSubscription = _courseRepository.stream.listen((_) {
      _scheduleSync();
    });
    _settingsSubscription = _settingsStore.stream.listen((_) {
      _scheduleSync();
    });
    _scheduleSync(delay: Duration.zero);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleSync();
    }
  }

  void _scheduleSync({Duration delay = const Duration(milliseconds: 400)}) {
    if (_disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, _sync);
  }

  Future<void> _sync() async {
    if (_disposed) return;
    try {
      await ClassReminderService.syncSchedule();
    } catch (error) {
      debugPrint('同步上课提醒失败: $error');
    }
  }

  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _debounceTimer?.cancel();
    _courseSubscription?.cancel();
    _settingsSubscription?.cancel();
  }
}

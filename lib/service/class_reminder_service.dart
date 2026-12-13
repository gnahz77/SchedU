import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 上课提醒权限状态
class ClassReminderPermissionStatus {
  final bool supported;
  final bool exactAlarmGranted;
  final bool notificationGranted;

  const ClassReminderPermissionStatus({
    required this.supported,
    required this.exactAlarmGranted,
    required this.notificationGranted,
  });

  const ClassReminderPermissionStatus.unsupported()
    : supported = false,
      exactAlarmGranted = false,
      notificationGranted = false;

  /// 是否已经具备发送上课提醒的所有权限
  bool get ready => supported && exactAlarmGranted && notificationGranted;
}

/// 上课提醒服务
///
/// 负责与 Android 原生层通信，完成精确闹钟权限检查、通知权限申请，
/// 以及根据当前课程和节次时间重建提醒计划。
class ClassReminderService {
  static const MethodChannel _channel = MethodChannel('com.gnahz.schedu/main');

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  /// 查询精确闹钟与通知权限状态
  static Future<ClassReminderPermissionStatus> getPermissionStatus() async {
    if (!_isAndroid) {
      return const ClassReminderPermissionStatus.unsupported();
    }

    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'getClassReminderPermissionStatus',
      );
      if (result == null) {
        return const ClassReminderPermissionStatus.unsupported();
      }
      return ClassReminderPermissionStatus(
        supported: result['supported'] as bool? ?? false,
        exactAlarmGranted: result['exactAlarmGranted'] as bool? ?? false,
        notificationGranted: result['notificationGranted'] as bool? ?? false,
      );
    } on MissingPluginException {
      return const ClassReminderPermissionStatus.unsupported();
    } on PlatformException catch (error) {
      debugPrint('查询上课提醒权限失败: ${error.message}');
      return const ClassReminderPermissionStatus.unsupported();
    }
  }

  /// 打开系统精确闹钟权限设置页面
  ///
  /// 已授权或系统无需授权时直接返回 true；成功打开设置页面时也返回 true，
  /// 用户返回应用后需要重新查询权限状态。
  static Future<bool> requestExactAlarmPermission() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('requestExactAlarmPermission') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      debugPrint('打开精确闹钟权限设置失败: ${error.message}');
      return false;
    }
  }

  /// 申请通知权限
  static Future<bool> requestNotificationPermission() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'requestNotificationPermission',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (error) {
      debugPrint('申请通知权限失败: ${error.message}');
      return false;
    }
  }

  /// 根据当前课程、节次时间和提醒设置重建闹钟
  static Future<void> syncSchedule() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<int>('syncClassReminders');
    } on MissingPluginException {
      // 非 Android 平台或原生层尚未初始化时忽略
    } on PlatformException catch (error) {
      debugPrint('同步上课提醒失败: ${error.message}');
    }
  }

  /// 取消所有已安排的上课提醒
  static Future<void> cancelSchedule() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('cancelClassReminders');
    } on MissingPluginException {
      // 忽略
    } on PlatformException catch (error) {
      debugPrint('取消上课提醒失败: ${error.message}');
    }
  }
}

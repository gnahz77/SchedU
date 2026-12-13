package com.gnahz.schedu

import android.Manifest
import android.app.AppOpsManager
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.ContextCompat
import com.gnahz.schedu.appwidget.DailyCourseWidgetReceiver
import com.gnahz.schedu.reminder.ClassReminderScheduler
import com.gnahz.schedu.widget.FlutterWebViewFactory
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel


class MainActivity: FlutterActivity() {

    companion object {
        const val MAIN_CHANNEL = "com.gnahz.schedu/main"
        private const val REQUEST_NOTIFICATION_PERMISSION = 4101
    }

    private var notificationPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.gnahz.schedu/flutter_webview",
            FlutterWebViewFactory(flutterEngine.dartExecutor.binaryMessenger)
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MAIN_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "addDailyWidget" -> handleAddDailyWidget(result)
                    "getClassReminderPermissionStatus" ->
                        handleGetClassReminderPermissionStatus(result)
                    "requestExactAlarmPermission" ->
                        handleRequestExactAlarmPermission(result)
                    "requestNotificationPermission" ->
                        handleRequestNotificationPermission(result)
                    "syncClassReminders" -> handleSyncClassReminders(result)
                    "cancelClassReminders" -> handleCancelClassReminders(result)
                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_NOTIFICATION_PERMISSION) return

        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        notificationPermissionResult?.success(granted)
        notificationPermissionResult = null
    }

    override fun onDestroy() {
        notificationPermissionResult?.error(
            "CANCELLED",
            "页面已关闭，无法获取通知权限结果",
            null,
        )
        notificationPermissionResult = null
        super.onDestroy()
    }

    private fun handleGetClassReminderPermissionStatus(result: MethodChannel.Result) {
        result.success(
            mapOf(
                "supported" to true,
                "exactAlarmGranted" to
                    ClassReminderScheduler.canScheduleExactAlarms(applicationContext),
                "notificationGranted" to hasNotificationPermission(),
            )
        )
    }

    private fun handleRequestExactAlarmPermission(result: MethodChannel.Result) {
        if (ClassReminderScheduler.canScheduleExactAlarms(applicationContext)) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            result.success(true)
            return
        }

        try {
            val intent = Intent(
                Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                Uri.parse("package:$packageName"),
            )
            startActivity(intent)
            result.success(true)
        } catch (_: Exception) {
            try {
                val fallback = Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                )
                startActivity(fallback)
                result.success(true)
            } catch (_: Exception) {
                result.success(false)
            }
        }
    }

    private fun handleRequestNotificationPermission(result: MethodChannel.Result) {
        if (hasNotificationPermission()) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        if (notificationPermissionResult != null) {
            result.error("PENDING", "正在等待上一次通知权限申请结果", null)
            return
        }

        notificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_NOTIFICATION_PERMISSION,
        )
    }

    private fun handleSyncClassReminders(result: MethodChannel.Result) {
        val appContext = applicationContext
        Thread {
            try {
                val count = ClassReminderScheduler.scheduleAll(appContext)
                runOnUiThread { result.success(count) }
            } catch (e: Exception) {
                runOnUiThread {
                    result.error("SYNC_FAILED", e.message ?: "同步上课提醒失败", null)
                }
            }
        }.start()
    }

    private fun handleCancelClassReminders(result: MethodChannel.Result) {
        val appContext = applicationContext
        Thread {
            try {
                ClassReminderScheduler.cancelAll(appContext)
                runOnUiThread { result.success(null) }
            } catch (e: Exception) {
                runOnUiThread {
                    result.error("CANCEL_FAILED", e.message ?: "取消上课提醒失败", null)
                }
            }
        }.start()
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun handleAddDailyWidget(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            result.error("UNSUPPORTED", "该功能需要Android 8.0及以上系统", null)
            return
        }

        val appWidgetManager = AppWidgetManager.getInstance(this)
        if (!appWidgetManager.isRequestPinAppWidgetSupported) {
            result.error("UNSUPPORTED", "当前桌面不支持固定小组件", null)
            return
        }

        // 小米系统需申请com.android.launcher.permission.INSTALL_SHORTCUT权限
        if (Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true)) {
            //TODO: 事真多
            val mAppOps = context.getSystemService(APP_OPS_SERVICE) as AppOpsManager?
            val pkgName = context.getApplicationContext().getPackageName()
            val uid = context.getApplicationInfo().uid
            val appOpsClass = Class.forName(AppOpsManager::class.java.getName())
            val checkOpNoThrowMethod = appOpsClass.getDeclaredMethod(
                "checkOpNoThrow",
                Integer.TYPE,
                Integer.TYPE,
                String::class.java
            )
            val mode = checkOpNoThrowMethod.invoke(mAppOps, 10017, uid, pkgName) as Int //INSTALL_SHORTCUT is 10017
            if (mode != AppOpsManager.MODE_ALLOWED) {
                result.error("PERMISSION_DENIED", "请授予桌面快捷方式权限后重试", null)
                return
            }
        }

        val provider = ComponentName(this, DailyCourseWidgetReceiver::class.java)
        val success = appWidgetManager.requestPinAppWidget(provider, null, null)
        if (success) {
            result.success(true)
        } else {
            result.error("FAILED", "系统无法发起添加小组件请求", null)
        }
    }
}

package com.gnahz.schedu.reminder

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.gnahz.schedu.MainActivity
import com.gnahz.schedu.R

/**
 * 上课提醒通知
 */
object ClassReminderNotifier {
    const val CHANNEL_ID = "class_reminders"

    private const val CHANNEL_NAME = "上课提醒"
    private const val CHANNEL_DESCRIPTION = "在课程开始前提醒你"

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val manager = context.getSystemService(NotificationManager::class.java)
            ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return

        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = CHANNEL_DESCRIPTION
            enableVibration(true)
            setShowBadge(true)
        }
        manager.createNotificationChannel(channel)
    }

    fun show(context: Context, intent: Intent) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        ensureChannel(context)

        val courseName = intent.getStringExtra(ClassReminderScheduler.EXTRA_COURSE_NAME)
            ?.takeIf { it.isNotBlank() } ?: "课程"
        val startTime = intent.getStringExtra(ClassReminderScheduler.EXTRA_START_TIME).orEmpty()
        val endTime = intent.getStringExtra(ClassReminderScheduler.EXTRA_END_TIME).orEmpty()
        val position = intent.getStringExtra(ClassReminderScheduler.EXTRA_POSITION).orEmpty()
        val teacher = intent.getStringExtra(ClassReminderScheduler.EXTRA_TEACHER).orEmpty()
        val advanceMinutes = intent.getIntExtra(
            ClassReminderScheduler.EXTRA_ADVANCE_MINUTES,
            15,
        )

        val timeRange = if (startTime.isNotEmpty() && endTime.isNotEmpty()) {
            "$startTime-$endTime"
        } else {
            startTime
        }
        val detail = listOf(timeRange, position, teacher)
            .filter { it.isNotBlank() }
            .joinToString(" · ")

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val notificationId = intent.getIntExtra(
            ClassReminderScheduler.EXTRA_NOTIFICATION_ID,
            courseName.hashCode(),
        )
        val contentIntent = PendingIntent.getActivity(
            context,
            notificationId,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_class_reminder)
            .setContentTitle("上课提醒")
            .setContentText("《$courseName》将在 $advanceMinutes 分钟后开始")
            .setStyle(
                NotificationCompat.BigTextStyle().bigText(
                    buildString {
                        append("《$courseName》将在 $advanceMinutes 分钟后开始")
                        if (detail.isNotEmpty()) {
                            append("\n")
                            append(detail)
                        }
                    },
                ),
            )
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setContentIntent(contentIntent)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)

        try {
            NotificationManagerCompat.from(context).notify(notificationId, builder.build())
        } catch (_: SecurityException) {
            // 通知权限可能在闹钟安排后被撤销
        }
    }
}

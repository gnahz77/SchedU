package com.gnahz.schedu.reminder

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * 上课提醒与自动重排接收器
 */
class ClassReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ClassReminderScheduler.ACTION_CLASS_REMINDER -> {
                if (!ClassReminderScheduler.isEnabled(context)) return
                ClassReminderNotifier.show(context, intent)
            }

            ClassReminderScheduler.ACTION_RESCHEDULE,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> scheduleInBackground(context)
        }
    }

    private fun scheduleInBackground(context: Context) {
        val appContext = context.applicationContext
        val pendingResult = goAsync()
        Thread {
            try {
                ClassReminderScheduler.scheduleAll(appContext)
            } catch (e: Exception) {
                Log.e("ClassReminder", "重排上课提醒失败", e)
            } finally {
                pendingResult.finish()
            }
        }.start()
    }
}

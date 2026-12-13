package com.gnahz.schedu.reminder

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.util.Log
import com.gnahz.schedu.data.CourseRepository
import com.gnahz.schedu.model.Course
import com.gnahz.schedu.model.SectionTime
import java.util.Calendar

/**
 * 上课提醒调度器
 *
 * 根据课程表、节次时间和学期配置，使用 AlarmManager 精确闹钟安排未来一段
 * 时间内的上课提醒。提醒计划会在应用启动、课程变更、系统时间变更和开机后重建。
 */
object ClassReminderScheduler {
    const val ACTION_CLASS_REMINDER = "com.gnahz.schedu.reminder.CLASS_REMINDER"
    const val ACTION_RESCHEDULE = "com.gnahz.schedu.reminder.RESCHEDULE"

    const val EXTRA_COURSE_NAME = "course_name"
    const val EXTRA_START_TIME = "start_time"
    const val EXTRA_END_TIME = "end_time"
    const val EXTRA_POSITION = "position"
    const val EXTRA_TEACHER = "teacher"
    const val EXTRA_ADVANCE_MINUTES = "advance_minutes"
    const val EXTRA_NOTIFICATION_ID = "notification_id"

    private const val TAG = "ClassReminder"
    private const val HORIZON_DAYS = 30
    private const val MAINTENANCE_DAYS = 7
    private const val MAINTENANCE_REQUEST_CODE = 0x53434845
    private const val DEFAULT_ADVANCE_MINUTES = 15

    private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
    private const val KEY_ENABLED = "flutter.class_reminder_enabled"
    private const val KEY_ADVANCE_MINUTES = "flutter.class_reminder_advance_minutes"

    private const val PREFS_NAME = "schedu_class_reminders"
    private const val KEY_SCHEDULED_IDS = "scheduled_ids"

    private val ADVANCE_OPTIONS = setOf(5, 10, 15, 30)

    private data class ReminderSettings(
        val enabled: Boolean,
        val advanceMinutes: Int,
    )

    /**
     * 取消旧闹钟并根据当前设置重建提醒计划
     *
     * @return 本次安排的上课提醒数量（不包含维护闹钟）
     */
    @Synchronized
    fun scheduleAll(context: Context): Int {
        val appContext = context.applicationContext
        val alarmManager = appContext.getSystemService(AlarmManager::class.java)
            ?: return 0

        cancelTrackedAlarms(appContext, alarmManager)

        val settings = readSettings(appContext)
        if (!settings.enabled) return 0
        if (!canScheduleExactAlarms(appContext)) {
            Log.w(TAG, "精确闹钟权限未开启，跳过提醒安排")
            return 0
        }

        ClassReminderNotifier.ensureChannel(appContext)

        val repository = CourseRepository(appContext)
        val now = System.currentTimeMillis()
        val today = startOfDay(Calendar.getInstance())
        val horizonEnd = (today.clone() as Calendar).apply {
            add(Calendar.DAY_OF_YEAR, HORIZON_DAYS - 1)
        }
        val semesterStart = repository.getStartSemesterDate()?.let(::startOfDay)
        val totalWeeks = repository.getTotalWeeks().coerceAtLeast(1)
        val semesterEnd = semesterStart?.let {
            (it.clone() as Calendar).apply {
                add(Calendar.DAY_OF_YEAR, totalWeeks * 7 - 1)
            }
        }
        val scheduleStart = if (semesterStart != null && semesterStart.after(today)) {
            semesterStart
        } else {
            today
        }
        val scheduleEnd = if (semesterEnd != null && semesterEnd.before(horizonEnd)) {
            semesterEnd
        } else {
            horizonEnd
        }

        val sectionTimes = repository.getSectionTimes()
        val scheduledIds = mutableSetOf<Int>()
        val scheduledKeys = mutableSetOf<String>()
        var reminderCount = 0

        if (!scheduleStart.after(scheduleEnd)) {
            val day = scheduleStart.clone() as Calendar
            while (!day.after(scheduleEnd)) {
                val courses = repository.getCoursesForDate(day)
                for (course in courses) {
                    val requestCode = scheduleCourseReminder(
                        context = appContext,
                        alarmManager = alarmManager,
                        day = day,
                        course = course,
                        sectionTimes = sectionTimes,
                        advanceMinutes = settings.advanceMinutes,
                        now = now,
                        usedRequestCodes = scheduledIds,
                        scheduledKeys = scheduledKeys,
                    )
                    if (requestCode != null) {
                        scheduledIds.add(requestCode)
                        reminderCount++
                    }
                }
                day.add(Calendar.DAY_OF_YEAR, 1)
            }
        }

        if (semesterEnd == null || now <= semesterEnd.timeInMillis) {
            val maintenanceCode = scheduleMaintenanceAlarm(
                context = appContext,
                alarmManager = alarmManager,
            )
            if (maintenanceCode != null) {
                scheduledIds.add(maintenanceCode)
            }
        }

        saveTrackedIds(appContext, scheduledIds)
        Log.d(TAG, "已安排 $reminderCount 条上课提醒")
        return reminderCount
    }

    /**
     * 取消所有已安排的上课提醒
     */
    @Synchronized
    fun cancelAll(context: Context) {
        val appContext = context.applicationContext
        val alarmManager = appContext.getSystemService(AlarmManager::class.java)
            ?: return
        cancelTrackedAlarms(appContext, alarmManager)
    }

    fun isEnabled(context: Context): Boolean = readSettings(context).enabled

    fun canScheduleExactAlarms(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val alarmManager = context.getSystemService(AlarmManager::class.java)
            ?: return false
        return alarmManager.canScheduleExactAlarms()
    }

    private fun scheduleCourseReminder(
        context: Context,
        alarmManager: AlarmManager,
        day: Calendar,
        course: Course,
        sectionTimes: List<SectionTime>,
        advanceMinutes: Int,
        now: Long,
        usedRequestCodes: MutableSet<Int>,
        scheduledKeys: MutableSet<String>,
    ): Int? {
        if (course.sections.isEmpty()) return null

        val startSection = course.sections.first()
        val endSection = course.sections.last()
        val startTime = sectionTimes.find { it.section == startSection }?.startTime
            ?: return null
        val endTime = sectionTimes.find { it.section == endSection }?.endTime.orEmpty()

        val startAt = combineDateAndTime(day, startTime) ?: return null
        val triggerAt = (startAt.clone() as Calendar).apply {
            add(Calendar.MINUTE, -advanceMinutes)
        }
        if (triggerAt.timeInMillis <= now) return null

        val key = buildString {
            append(course.name)
            append('|')
            append(course.position)
            append('|')
            append(course.teacher)
            append('|')
            append(course.day)
            append('|')
            append(course.sections.joinToString(","))
            append('|')
            append(day.get(Calendar.YEAR))
            append('-')
            append(day.get(Calendar.DAY_OF_YEAR))
        }
        if (!scheduledKeys.add(key)) return null

        var requestCode = key.hashCode() and 0x7fffffff
        if (requestCode == 0) requestCode = 1
        while (requestCode == MAINTENANCE_REQUEST_CODE ||
            usedRequestCodes.contains(requestCode)
        ) {
            requestCode = (requestCode + 1) and 0x7fffffff
            if (requestCode == 0) requestCode = 1
        }

        val intent = Intent(context, ClassReminderReceiver::class.java).apply {
            action = ACTION_CLASS_REMINDER
            putExtra(EXTRA_COURSE_NAME, course.name)
            putExtra(EXTRA_START_TIME, startTime)
            putExtra(EXTRA_END_TIME, endTime)
            putExtra(EXTRA_POSITION, course.position)
            putExtra(EXTRA_TEACHER, course.teacher)
            putExtra(EXTRA_ADVANCE_MINUTES, advanceMinutes)
            putExtra(EXTRA_NOTIFICATION_ID, requestCode)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return if (scheduleExact(alarmManager, triggerAt.timeInMillis, pendingIntent)) {
            requestCode
        } else {
            null
        }
    }

    private fun scheduleMaintenanceAlarm(
        context: Context,
        alarmManager: AlarmManager,
    ): Int? {
        val triggerAt = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, MAINTENANCE_DAYS)
        }
        val intent = Intent(context, ClassReminderReceiver::class.java).apply {
            action = ACTION_RESCHEDULE
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            MAINTENANCE_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return if (scheduleExact(alarmManager, triggerAt.timeInMillis, pendingIntent)) {
            MAINTENANCE_REQUEST_CODE
        } else {
            null
        }
    }

    private fun scheduleExact(
        alarmManager: AlarmManager,
        triggerAtMillis: Long,
        pendingIntent: PendingIntent,
    ): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent,
                )
            } else {
                alarmManager.setExact(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent,
                )
            }
            true
        } catch (e: SecurityException) {
            Log.w(TAG, "安排精确闹钟失败", e)
            false
        }
    }

    private fun cancelTrackedAlarms(
        context: Context,
        alarmManager: AlarmManager,
    ) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val ids = prefs.getStringSet(KEY_SCHEDULED_IDS, emptySet())
            .orEmpty()
            .mapNotNull { it.toIntOrNull() }

        for (id in ids) {
            val action = if (id == MAINTENANCE_REQUEST_CODE) {
                ACTION_RESCHEDULE
            } else {
                ACTION_CLASS_REMINDER
            }
            val intent = Intent(context, ClassReminderReceiver::class.java).apply {
                this.action = action
            }
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                id,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            if (pendingIntent != null) {
                alarmManager.cancel(pendingIntent)
                pendingIntent.cancel()
            }
        }
        prefs.edit().remove(KEY_SCHEDULED_IDS).commit()
    }

    private fun saveTrackedIds(context: Context, ids: Set<Int>) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putStringSet(KEY_SCHEDULED_IDS, ids.map(Int::toString).toSet())
            .commit()
    }

    private fun readSettings(context: Context): ReminderSettings {
        val prefs: SharedPreferences = context.getSharedPreferences(
            FLUTTER_PREFS_NAME,
            Context.MODE_PRIVATE,
        )
        val enabled = prefs.all[KEY_ENABLED] as? Boolean ?: false
        val advance = (prefs.all[KEY_ADVANCE_MINUTES] as? Number)?.toInt()
        return ReminderSettings(
            enabled = enabled,
            advanceMinutes = if (advance != null && ADVANCE_OPTIONS.contains(advance)) {
                advance
            } else {
                DEFAULT_ADVANCE_MINUTES
            },
        )
    }

    private fun startOfDay(calendar: Calendar): Calendar {
        return (calendar.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
    }

    private fun combineDateAndTime(day: Calendar, time: String): Calendar? {
        val parts = time.trim().split(":")
        if (parts.size != 2) return null
        val hour = parts[0].toIntOrNull() ?: return null
        val minute = parts[1].toIntOrNull() ?: return null
        if (hour !in 0..23 || minute !in 0..59) return null

        return (day.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
    }
}

import 'package:schedu/model/app_settings.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/view/weekly/weekly_schedule_utils.dart';

/// 考试时间状态
enum ExamTimingStatus {
  /// 未来某天
  upcoming,

  /// 今天且尚未开考
  today,

  /// 正在考试中
  ongoing,

  /// 已结束
  finished,
}

/// 考试日程相关的纯计算工具
class ExamScheduleUtils {
  /// 归一化到本地零点
  static DateTime dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  /// 按自然日计算相差天数（两者都归一化到零点）
  static int daysUntil(DateTime date, DateTime now) {
    return dateOnly(date).difference(dateOnly(now)).inDays;
  }

  /// 计算考试当前状态
  static ExamTimingStatus statusOf(Exam exam, DateTime now) {
    final days = daysUntil(exam.date, now);
    if (days < 0) return ExamTimingStatus.finished;
    if (days > 0) return ExamTimingStatus.upcoming;

    final start = exam.startDateTime;
    if (now.isBefore(start)) return ExamTimingStatus.today;

    final end = exam.endDateTime;
    if (end == null) return ExamTimingStatus.finished;
    if (!now.isAfter(end)) return ExamTimingStatus.ongoing;
    return ExamTimingStatus.finished;
  }

  /// 即将到来（含今天未结束）的考试，按开考时间升序
  static List<Exam> upcomingExams(List<Exam> exams, DateTime now) {
    final result = exams
        .where((exam) => statusOf(exam, now) != ExamTimingStatus.finished)
        .toList();
    result.sort(compareByStartAsc);
    return result;
  }

  /// 已结束的考试，按时间倒序
  static List<Exam> finishedExams(List<Exam> exams, DateTime now) {
    final result = exams
        .where((exam) => statusOf(exam, now) == ExamTimingStatus.finished)
        .toList();
    result.sort(compareByStartDesc);
    return result;
  }

  /// 最近一场尚未结束的考试（用于今日页卡片）
  static Exam? nearestUpcoming(List<Exam> exams, DateTime now) {
    final upcoming = upcomingExams(exams, now);
    return upcoming.isEmpty ? null : upcoming.first;
  }

  /// 今天尚未结束的考试，按开考时间升序
  static List<Exam> remainingTodayExams(List<Exam> exams, DateTime now) {
    final result = exams
        .where((exam) =>
            daysUntil(exam.date, now) == 0 &&
            statusOf(exam, now) != ExamTimingStatus.finished)
        .toList();
    result.sort(compareByStartAsc);
    return result;
  }

  /// 指定日期（自然日）的考试，按开考时间升序
  static List<Exam> examsOnDate(
    List<Exam> exams,
    DateTime date,
  ) {
    final target = dateOnly(date);
    final result = exams
        .where((exam) => dateOnly(exam.date) == target)
        .toList();
    result.sort(compareByStartAsc);
    return result;
  }

  /// 某一周（从 weekStart 起 7 天）内的考试
  static List<Exam> weekExams(List<Exam> exams, DateTime weekStart) {
    final start = dateOnly(weekStart);
    final end = start.add(const Duration(days: 6));
    return exams.where((exam) {
      final date = dateOnly(exam.date);
      return !date.isBefore(start) && !date.isAfter(end);
    }).toList();
  }

  /// 根据开学日期推算考试所在周次；未设置开学日期或超出学期范围时返回 null
  static int? weekNumberFor(DateTime date, AppSettings settings) {
    if (settings.startSemester <= 0 || settings.totalWeeks <= 0) {
      return null;
    }
    final startSemester =
        DateTime.fromMillisecondsSinceEpoch(settings.startSemester);
    final semesterStart = WeeklyScheduleUtils.getWeekStart(startSemester);
    final day = dateOnly(date);
    final start = dateOnly(semesterStart);
    if (day.isBefore(start)) return null;

    final week = day.difference(start).inDays ~/ 7 + 1;
    if (week < 1 || week > settings.totalWeeks) return null;
    return week;
  }

  /// 倒计时短标签（列表徽标）
  static String countdownLabel(Exam exam, DateTime now) {
    final days = daysUntil(exam.date, now);
    if (days < 0) return '已结束';
    final status = statusOf(exam, now);
    if (status == ExamTimingStatus.ongoing) return '考试中';
    if (status == ExamTimingStatus.finished) return '已结束';
    if (days == 0) return '今天';
    if (days == 1) return '明天';
    return '还有 $days 天';
  }

  /// 倒计时详细文案（今日页/详情）
  static String countdownDetail(Exam exam, DateTime now) {
    final days = daysUntil(exam.date, now);
    if (days < 0) return '已结束';
    final status = statusOf(exam, now);
    if (status == ExamTimingStatus.ongoing) return '考试中';
    if (status == ExamTimingStatus.finished) return '已结束';
    if (days > 0) {
      if (days == 1) return '还有 1 天';
      return '还有 $days 天';
    }

    final diff = exam.startDateTime.difference(now);
    final totalMinutes = diff.inMinutes;
    if (totalMinutes <= 0) return '即将开考';
    if (diff.inHours >= 1) {
      return '距开考 ${diff.inHours} 小时 ${diff.inMinutes % 60} 分';
    }
    return '距开考 $totalMinutes 分钟';
  }

  /// 周几文本
  static String weekdayText(DateTime date) {
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return weekdays[date.weekday - 1];
  }

  /// 按开考时间升序比较
  static int compareByStartAsc(Exam a, Exam b) {
    return a.startDateTime.compareTo(b.startDateTime);
  }

  /// 按开考时间降序比较
  static int compareByStartDesc(Exam a, Exam b) {
    return b.startDateTime.compareTo(a.startDateTime);
  }
}

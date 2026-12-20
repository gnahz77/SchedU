import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/model/app_settings.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/service/exam_schedule_utils.dart';

Exam _exam({
  int? id,
  String name = '考试',
  required DateTime date,
  String startTime = '09:00',
  String? endTime = '11:00',
}) {
  return Exam(
    id: id,
    name: name,
    date: date,
    startTime: startTime,
    endTime: endTime,
  );
}

void main() {
  group('ExamScheduleUtils date & status', () {
    // 2026-03-02 是周一
    final semesterStart = DateTime(2026, 3, 2);
    final settings = AppSettings(
      totalWeeks: 16,
      startSemester: semesterStart.millisecondsSinceEpoch,
    );

    test('daysUntil uses calendar days across midnight boundaries', () {
      final lateNight = DateTime(2026, 3, 10, 23, 59);
      final earlyMorning = DateTime(2026, 3, 11, 0, 1);

      expect(
        ExamScheduleUtils.daysUntil(DateTime(2026, 3, 11), lateNight),
        1,
      );
      expect(
        ExamScheduleUtils.daysUntil(DateTime(2026, 3, 11), earlyMorning),
        0,
      );
      expect(
        ExamScheduleUtils.daysUntil(DateTime(2026, 3, 10), earlyMorning),
        -1,
      );
      expect(
        ExamScheduleUtils.daysUntil(DateTime(2026, 3, 25), earlyMorning),
        14,
      );
    });

    test('statusOf distinguishes today / ongoing / finished / upcoming', () {
      final date = DateTime(2026, 3, 10);
      final exam = _exam(date: date);

      expect(
        ExamScheduleUtils.statusOf(exam, DateTime(2026, 3, 10, 8, 59)),
        ExamTimingStatus.today,
      );
      expect(
        ExamScheduleUtils.statusOf(exam, DateTime(2026, 3, 10, 9, 0)),
        ExamTimingStatus.ongoing,
      );
      expect(
        ExamScheduleUtils.statusOf(exam, DateTime(2026, 3, 10, 11, 0)),
        ExamTimingStatus.ongoing,
      );
      expect(
        ExamScheduleUtils.statusOf(exam, DateTime(2026, 3, 10, 11, 1)),
        ExamTimingStatus.finished,
      );
      expect(
        ExamScheduleUtils.statusOf(exam, DateTime(2026, 3, 9, 23, 59)),
        ExamTimingStatus.upcoming,
      );
      expect(
        ExamScheduleUtils.statusOf(exam, DateTime(2026, 3, 11)),
        ExamTimingStatus.finished,
      );
    });

    test('statusOf without endTime finishes once start time passes', () {
      final exam = _exam(
        date: DateTime(2026, 3, 10),
        startTime: '09:00',
        endTime: null,
      );

      expect(
        ExamScheduleUtils.statusOf(exam, DateTime(2026, 3, 10, 8, 59)),
        ExamTimingStatus.today,
      );
      expect(
        ExamScheduleUtils.statusOf(exam, DateTime(2026, 3, 10, 9, 0)),
        ExamTimingStatus.finished,
      );
    });

    test('weekNumberFor derives week from semester start', () {
      expect(
        ExamScheduleUtils.weekNumberFor(DateTime(2026, 3, 2), settings),
        1,
      );
      expect(
        ExamScheduleUtils.weekNumberFor(DateTime(2026, 3, 8), settings),
        1,
      );
      expect(
        ExamScheduleUtils.weekNumberFor(DateTime(2026, 3, 9), settings),
        2,
      );
      // 第16周最后一天：2026-03-02 + 15*7 + 6 = 2026-06-21
      expect(
        ExamScheduleUtils.weekNumberFor(DateTime(2026, 6, 21), settings),
        16,
      );
      // 超出总周数
      expect(
        ExamScheduleUtils.weekNumberFor(DateTime(2026, 6, 22), settings),
        isNull,
      );
      // 早于开学日期
      expect(
        ExamScheduleUtils.weekNumberFor(DateTime(2026, 3, 1), settings),
        isNull,
      );
    });

    test('weekNumberFor returns null when semester date or weeks unset', () {
      expect(
        ExamScheduleUtils.weekNumberFor(
          DateTime(2026, 3, 10),
          const AppSettings(),
        ),
        isNull,
      );
      expect(
        ExamScheduleUtils.weekNumberFor(
          DateTime(2026, 3, 10),
          AppSettings(
            totalWeeks: 0,
            startSemester: semesterStart.millisecondsSinceEpoch,
          ),
        ),
        isNull,
      );
    });

    test('upcoming / finished / nearest sorting and filtering', () {
      final now = DateTime(2026, 3, 10, 10, 0);
      final finishedYesterday = _exam(
        id: 1,
        name: '已结束-昨天',
        date: DateTime(2026, 3, 9),
      );
      final finishedToday = _exam(
        id: 2,
        name: '已结束-今天上午',
        date: DateTime(2026, 3, 10),
        startTime: '08:00',
        endTime: '09:00',
      );
      final ongoingToday = _exam(
        id: 3,
        name: '考试中',
        date: DateTime(2026, 3, 10),
        startTime: '09:30',
        endTime: '11:30',
      );
      final laterToday = _exam(
        id: 4,
        name: '今天下午',
        date: DateTime(2026, 3, 10),
        startTime: '14:00',
        endTime: '16:00',
      );
      final nextWeek = _exam(
        id: 5,
        name: '下周',
        date: DateTime(2026, 3, 17),
      );

      final all = [
        nextWeek,
        finishedToday,
        laterToday,
        finishedYesterday,
        ongoingToday,
      ];

      final upcoming = ExamScheduleUtils.upcomingExams(all, now);
      expect(
        upcoming.map((e) => e.id).toList(),
        [3, 4, 5],
      );

      final finished = ExamScheduleUtils.finishedExams(all, now);
      expect(
        finished.map((e) => e.id).toList(),
        [2, 1],
      );

      expect(ExamScheduleUtils.nearestUpcoming(all, now)?.id, 3);

      final todayRemaining = ExamScheduleUtils.remainingTodayExams(all, now);
      expect(
        todayRemaining.map((e) => e.id).toList(),
        [3, 4],
      );
    });

    test('countdownLabel and countdownDetail', () {
      final today = _exam(
        date: DateTime(2026, 3, 10),
        startTime: '09:00',
        endTime: '11:00',
      );

      expect(
        ExamScheduleUtils.countdownLabel(today, DateTime(2026, 3, 10, 8, 0)),
        '今天',
      );
      expect(
        ExamScheduleUtils.countdownDetail(
          today,
          DateTime(2026, 3, 10, 8, 0),
        ),
        '距开考 1 小时 0 分',
      );
      expect(
        ExamScheduleUtils.countdownDetail(
          today,
          DateTime(2026, 3, 10, 8, 30),
        ),
        '距开考 30 分钟',
      );
      expect(
        ExamScheduleUtils.countdownDetail(
          today,
          DateTime(2026, 3, 10, 9, 30),
        ),
        '考试中',
      );
      expect(
        ExamScheduleUtils.countdownDetail(
          today,
          DateTime(2026, 3, 10, 12, 0),
        ),
        '已结束',
      );

      final tomorrow = _exam(date: DateTime(2026, 3, 11));
      expect(
        ExamScheduleUtils.countdownLabel(tomorrow, DateTime(2026, 3, 10)),
        '明天',
      );
      expect(
        ExamScheduleUtils.countdownDetail(tomorrow, DateTime(2026, 3, 10)),
        '还有 1 天',
      );

      final far = _exam(date: DateTime(2026, 3, 25));
      expect(
        ExamScheduleUtils.countdownLabel(far, DateTime(2026, 3, 10)),
        '还有 15 天',
      );
      expect(
        ExamScheduleUtils.countdownDetail(far, DateTime(2026, 3, 10)),
        '还有 15 天',
      );
    });

    test('examsOnDate and weekExams filter by calendar range', () {
      final weekStart = DateTime(2026, 3, 2); // 周一
      final inside1 = _exam(id: 1, date: DateTime(2026, 3, 2));
      final inside2 = _exam(id: 2, date: DateTime(2026, 3, 8));
      final outsideBefore = _exam(id: 3, date: DateTime(2026, 3, 1));
      final outsideAfter = _exam(id: 4, date: DateTime(2026, 3, 9));
      final all = [outsideAfter, inside2, outsideBefore, inside1];

      expect(
        ExamScheduleUtils.weekExams(all, weekStart).map((e) => e.id),
        unorderedEquals([1, 2]),
      );

      final sameDay = [
        _exam(id: 5, date: DateTime(2026, 3, 8), startTime: '14:00'),
        ...all,
      ];
      expect(
        ExamScheduleUtils.examsOnDate(sameDay, DateTime(2026, 3, 8))
            .map((e) => e.id)
            .toList(),
        [2, 5],
      );
    });
  });
}

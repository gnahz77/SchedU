import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/model/app_settings.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/style/theme.dart';
import 'package:schedu/view/widget/exam_countdown_card.dart';

void main() {
  final now = DateTime(2026, 3, 10, 8, 0);
  final settings = AppSettings(
    totalWeeks: 16,
    startSemester: DateTime(2026, 3, 2).millisecondsSinceEpoch,
  );

  Future<void> pumpCard(
    WidgetTester tester,
    List<Exam> exams, {
    DateTime? clock,
    VoidCallback? onTap,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: ExamCountdownCard(
            exams: exams,
            settings: settings,
            now: clock ?? now,
            onTap: onTap ?? () {},
          ),
        ),
      ),
    );
  }

  testWidgets('renders nothing when there are no exams', (tester) async {
    await pumpCard(tester, const []);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('renders nothing when all exams are finished', (tester) async {
    await pumpCard(tester, [
      Exam(
        name: '已结束考试',
        date: DateTime(2026, 3, 9),
        startTime: '09:00',
        endTime: '11:00',
      ),
    ]);
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('shows nearest upcoming exam with week/day/time/location',
      (tester) async {
    await pumpCard(tester, [
      Exam(
        id: 1,
        name: '高等数学',
        date: DateTime(2026, 3, 15),
        startTime: '09:00',
        endTime: '11:00',
        location: '教学楼A101',
      ),
      Exam(
        id: 2,
        name: '大学英语',
        date: DateTime(2026, 3, 20),
        startTime: '14:00',
      ),
    ]);

    expect(find.text('距离《高等数学》考试还有 5 天'), findsOneWidget);
    expect(
      find.text('第2周 · 周日 · 09:00-11:00 · 教学楼A101'),
      findsOneWidget,
    );
    // 只展示最近一场
    expect(find.textContaining('大学英语'), findsNothing);
  });

  testWidgets('highlights today exam and counts remaining exams today',
      (tester) async {
    await pumpCard(tester, [
      Exam(
        id: 1,
        name: '高等数学',
        date: DateTime(2026, 3, 10),
        startTime: '09:00',
        endTime: '11:00',
        location: '教学楼A101',
      ),
      Exam(
        id: 2,
        name: '大学英语',
        date: DateTime(2026, 3, 10),
        startTime: '14:00',
        endTime: '16:00',
      ),
    ]);

    expect(find.text('今天考试 · 高等数学'), findsOneWidget);
    expect(
      find.text('距开考 1 小时 0 分 · 09:00-11:00 · 教学楼A101'),
      findsOneWidget,
    );
    expect(find.text('今天还有 2 场考试'), findsOneWidget);
  });

  testWidgets('shows ongoing state during exam time', (tester) async {
    await pumpCard(
      tester,
      [
        Exam(
          name: '线性代数',
          date: DateTime(2026, 3, 10),
          startTime: '07:30',
          endTime: '09:30',
        ),
      ],
      clock: DateTime(2026, 3, 10, 8, 0),
    );

    expect(find.text('考试进行中 · 线性代数'), findsOneWidget);
    expect(
      find.text('考试中 · 07:30-09:30'),
      findsOneWidget,
    );
  });

  testWidgets('far future exam is still visible', (tester) async {
    await pumpCard(tester, [
      Exam(
        name: '期末考试',
        date: DateTime(2026, 5, 1),
        startTime: '09:00',
      ),
    ]);

    expect(find.textContaining('距离《期末考试》考试还有'), findsOneWidget);
  });

  testWidgets('tapping card triggers callback', (tester) async {
    var tapped = false;
    await pumpCard(
      tester,
      [
        Exam(
          name: '高等数学',
          date: DateTime(2026, 3, 15),
          startTime: '09:00',
        ),
      ],
      onTap: () => tapped = true,
    );

    await tester.tap(find.byType(InkWell));
    expect(tapped, isTrue);
  });
}

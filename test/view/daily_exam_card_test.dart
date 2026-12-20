import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/bloc/daily_course/daily_course_bloc.dart';
import 'package:schedu/bloc/daily_course/daily_course_event.dart';
import 'package:schedu/bloc/exam/exam_bloc.dart';
import 'package:schedu/bloc/settings/settings_bloc.dart';
import 'package:schedu/model/course.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/repository/app_settings_store.dart';
import 'package:schedu/repository/course_repository.dart';
import 'package:schedu/repository/exam_repository.dart';
import 'package:schedu/style/theme.dart';
import 'package:schedu/view/daily/daily_course_page.dart';
import 'package:schedu/view/route_names.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCourseRepository extends CourseRepository {
  final _controller = StreamController<void>.broadcast();

  @override
  Stream<void> get stream => _controller.stream;

  @override
  Future<List<Course>> getAllCourses() async => [];

  @override
  Future<List<Course>> getCoursesForDay(int week, int day) async => [];

  @override
  Future<List<Course>> getCoursesForWeek(int week) async => [];

  @override
  Future<void> insertCourse(Course course) async {}

  @override
  Future<void> insertCourses(List<Course> courses) async {}

  @override
  Future<void> updateCourse(Course course) async {}

  @override
  Future<void> deleteCourse(Course course) async {}

  @override
  Future<void> importCoursesFromJson(List<Map<String, dynamic>> jsonData) async {}

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }
}

class _FakeExamRepository extends ExamRepository {
  final List<Exam> exams = [];
  final _controller = StreamController<void>.broadcast();

  @override
  Stream<void> get stream => _controller.stream;

  @override
  Future<List<Exam>> getAllExams() async => List<Exam>.from(exams);

  @override
  Future<void> insertExam(Exam exam) async {
    exams.add(exam);
    _controller.add(null);
  }

  @override
  Future<void> updateExam(Exam exam) async {
    _controller.add(null);
  }

  @override
  Future<void> deleteExam(Exam exam) async {
    _controller.add(null);
  }

  @override
  Future<void> importExamsFromJson(List<Map<String, dynamic>> jsonData) async {
    _controller.add(null);
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeCourseRepository courseRepo;
  late _FakeExamRepository examRepo;
  late DailyCourseBloc dailyBloc;
  late ExamBloc examBloc;
  late SettingsBloc settingsBloc;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    courseRepo = _FakeCourseRepository();
    examRepo = _FakeExamRepository();
    dailyBloc = DailyCourseBloc(courseRepo, AppSettingsStore.instance)
      ..add(const RefreshDailyCourses());
    examBloc = ExamBloc(examRepo);
    settingsBloc = SettingsBloc(
      courseRepo,
      AppSettingsStore.instance,
      examRepo,
    );
  });

  tearDown(() async {
    await dailyBloc.close();
    await examBloc.close();
    await settingsBloc.close();
    courseRepo.dispose();
    examRepo.dispose();
  });

  Future<void> pumpDailyPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        routes: {
          RouteNames.EXAM_SCHEDULE: (_) =>
              const Scaffold(body: Text('考试日程页')),
        },
        home: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: dailyBloc),
            BlocProvider.value(value: examBloc),
            BlocProvider.value(value: settingsBloc),
          ],
          child: const DailyCoursePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }

  testWidgets('hides exam card when there are no exams', (tester) async {
    await pumpDailyPage(tester);

    expect(find.textContaining('考试'), findsNothing);
    expect(find.text('今日无课程安排'), findsOneWidget);

    // 卸载页面以取消跨天定时器
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows exam countdown card and navigates to exam page',
      (tester) async {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    examRepo.exams.add(
      Exam(
        name: '高等数学',
        date: tomorrow,
        startTime: '09:00',
        endTime: '11:00',
        location: '教学楼A101',
      ),
    );

    await pumpDailyPage(tester);

    expect(find.text('距离《高等数学》考试还有 1 天'), findsOneWidget);

    await tester.tap(find.text('距离《高等数学》考试还有 1 天'));
    await tester.pumpAndSettle();

    expect(find.text('考试日程页'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}

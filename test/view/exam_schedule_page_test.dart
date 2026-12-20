import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/bloc/exam/exam_bloc.dart';
import 'package:schedu/bloc/settings/settings_bloc.dart';
import 'package:schedu/model/course.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/repository/app_settings_store.dart';
import 'package:schedu/repository/course_repository.dart';
import 'package:schedu/repository/exam_repository.dart';
import 'package:schedu/style/theme.dart';
import 'package:schedu/view/exam/exam_schedule_page.dart';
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
  final List<Exam> _exams = [];
  final _controller = StreamController<void>.broadcast();
  int _nextId = 1;

  void seed(List<Exam> exams) {
    _exams.addAll([
      for (final exam in exams) exam.copyWith(id: _nextId++),
    ]);
  }

  @override
  Stream<void> get stream => _controller.stream;

  @override
  Future<List<Exam>> getAllExams() async => List<Exam>.from(_exams);

  @override
  Future<void> insertExam(Exam exam) async {
    _exams.add(exam.copyWith(id: _nextId++));
    _controller.add(null);
  }

  @override
  Future<void> updateExam(Exam exam) async {
    final index = _exams.indexWhere((e) => e.id == exam.id);
    if (index >= 0) _exams[index] = exam;
    _controller.add(null);
  }

  @override
  Future<void> deleteExam(Exam exam) async {
    _exams.removeWhere((e) => e.id == exam.id);
    _controller.add(null);
  }

  @override
  Future<void> importExamsFromJson(List<Map<String, dynamic>> jsonData) async {
    _exams
      ..clear()
      ..addAll([
        for (var i = 0; i < jsonData.length; i++)
          Exam.fromJson(jsonData[i]).copyWith(id: _nextId++),
      ]);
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
  late SettingsBloc settingsBloc;
  late ExamBloc examBloc;
  late DateTime today;
  late DateTime tomorrow;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime.now();
    today = DateTime(now.year, now.month, now.day);
    tomorrow = today.add(const Duration(days: 1));
    courseRepo = _FakeCourseRepository();
    examRepo = _FakeExamRepository();
    settingsBloc = SettingsBloc(
      courseRepo,
      AppSettingsStore.instance,
      examRepo,
    );
    examBloc = ExamBloc(examRepo);
  });

  tearDown(() async {
    await examBloc.close();
    await settingsBloc.close();
    courseRepo.dispose();
    examRepo.dispose();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        routes: {
          RouteNames.EXAM_EDITING: (_) =>
              const Scaffold(body: Text('考试编辑页')),
        },
        home: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: settingsBloc),
            BlocProvider.value(value: examBloc),
          ],
          child: const ExamSchedulePage(),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }

  Future<void> settleAsync(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty state shows prompt and add buttons', (tester) async {
    await pumpPage(tester);

    expect(find.text('还没有考试安排'), findsOneWidget);
    expect(find.text('添加考试'), findsWidgets);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('groups upcoming and collapsed finished exams', (tester) async {
    final finished = Exam(
      name: '历史考试',
      date: today.subtract(const Duration(days: 1)),
      startTime: '09:00',
      endTime: '11:00',
    );
    final upcoming = Exam(
      name: '明日考试',
      date: tomorrow,
      startTime: '09:00',
      endTime: '11:00',
      location: 'A101',
    );
    examRepo.seed([finished, upcoming]);

    await pumpPage(tester);

    expect(find.text('还有 1 场考试'), findsOneWidget);
    expect(find.text('即将到来'), findsOneWidget);
    expect(find.text('明日考试'), findsOneWidget);
    expect(find.text('已结束 (1)'), findsOneWidget);
    // 已结束默认折叠
    expect(find.text('历史考试'), findsNothing);

    await tester.tap(find.text('已结束 (1)'));
    await tester.pump();
    expect(find.text('历史考试'), findsOneWidget);
  });

  testWidgets('deleting exam from menu asks confirmation and updates list',
      (tester) async {
    examRepo.seed([
      Exam(
        name: '待删除考试',
        date: tomorrow,
        startTime: '09:00',
      ),
    ]);
    await pumpPage(tester);

    expect(find.text('待删除考试'), findsOneWidget);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(find.text('删除考试'), findsOneWidget);
    expect(find.textContaining('确定要删除《待删除考试》吗'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await settleAsync(tester);

    expect(find.text('待删除考试'), findsNothing);
    expect(find.text('还没有考试安排'), findsOneWidget);
  });

  testWidgets('FAB opens exam editing page', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.text('考试编辑页'), findsOneWidget);
  });
}

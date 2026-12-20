import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/bloc/settings/settings_bloc.dart';
import 'package:schedu/model/course.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/repository/app_settings_store.dart';
import 'package:schedu/repository/course_repository.dart';
import 'package:schedu/repository/exam_repository.dart';
import 'package:schedu/style/theme.dart';
import 'package:schedu/view/exam/exam_editing_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCourseRepository extends CourseRepository {
  final List<Course> courses;
  final _controller = StreamController<void>.broadcast();

  _FakeCourseRepository([this.courses = const []]);

  @override
  Stream<void> get stream => _controller.stream;

  @override
  Future<List<Course>> getAllCourses() async => courses;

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
    exams.add(exam.copyWith(id: exams.length + 1));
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
  late SettingsBloc settingsBloc;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    courseRepo = _FakeCourseRepository([
      Course(
        name: '高等数学',
        position: 'A101',
        teacher: '张老师',
        weeks: const [1, 2],
        day: 1,
        sections: const [1, 2],
      ),
    ]);
    examRepo = _FakeExamRepository();
    settingsBloc = SettingsBloc(
      courseRepo,
      AppSettingsStore.instance,
      examRepo,
    );
  });

  tearDown(() async {
    await settingsBloc.close();
    courseRepo.dispose();
    examRepo.dispose();
  });

  Future<void> pumpEditingPage(WidgetTester tester, {Exam? exam}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MultiRepositoryProvider(
                        providers: [
                          RepositoryProvider<CourseRepository>.value(
                            value: courseRepo,
                          ),
                          RepositoryProvider<ExamRepository>.value(
                            value: examRepo,
                          ),
                        ],
                        child: BlocProvider<SettingsBloc>.value(
                          value: settingsBloc,
                          child: ExamEditingPage(exam: exam),
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }

  Future<void> pumpAfterAction(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('validates required name before saving', (tester) async {
    await pumpEditingPage(tester);

    expect(find.text('添加考试'), findsOneWidget);
    expect(find.text('从课程中选择'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, '高等数学'), findsOneWidget);

    await tester.tap(find.text('保存'));
    await tester.pump();

    expect(find.text('请输入科目或考试名称'), findsOneWidget);
    expect(examRepo.exams, isEmpty);
  });

  testWidgets('saves a new exam with trimmed values', (tester) async {
    await pumpEditingPage(tester);

    // 第一个 TextFormField 是科目/考试名称
    await tester.enterText(find.byType(TextFormField).first, '高等数学');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(1), '教学楼 A101');
    await tester.enterText(fields.at(2), '32');
    await tester.enterText(fields.at(3), '闭卷考试');

    await tester.tap(find.text('保存'));
    await pumpAfterAction(tester);

    expect(examRepo.exams, hasLength(1));
    final saved = examRepo.exams.single;
    expect(saved.name, '高等数学');
    expect(saved.location, '教学楼 A101');
    expect(saved.seatNumber, '32');
    expect(saved.note, '闭卷考试');
    expect(saved.startTime, '09:00');
    expect(saved.endTime, isNull);

    // 等待 SnackBar 自动消失，避免遗留定时器
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('editing existing exam pre-fills fields', (tester) async {
    final exam = Exam(
      id: 9,
      name: '线性代数',
      date: DateTime(2026, 6, 15),
      startTime: '14:00',
      endTime: '16:00',
      location: 'B203',
      seatNumber: '12',
      note: '带计算器',
    );
    await pumpEditingPage(tester, exam: exam);

    expect(find.text('编辑考试'), findsOneWidget);
    expect(find.text('线性代数'), findsOneWidget);
    expect(find.text('B203'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('带计算器'), findsOneWidget);
    expect(find.text('14:00'), findsOneWidget);
    expect(find.text('16:00'), findsOneWidget);
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/bloc/jw_import/jw_import_config_side_effect.dart';
import 'package:schedu/bloc/jw_import/jw_import_webview_bloc.dart';
import 'package:schedu/bloc/jw_import/jw_import_webview_event.dart';
import 'package:schedu/bloc/jw_import/jw_import_webview_side_effect.dart';
import 'package:schedu/model/course.dart';
import 'package:schedu/repository/course_repository.dart';

class _FakeCourseRepository implements CourseRepository {
  List<Map<String, dynamic>>? importedCourses;

  @override
  Stream<void> get stream => const Stream.empty();

  @override
  Future<List<Course>> getAllCourses() async => [];

  @override
  Future<void> insertCourse(Course course) async {}

  @override
  Future<void> updateCourse(Course course) async {}

  @override
  Future<void> deleteCourse(Course course) async {}

  @override
  Future<void> insertCourses(List<Course> courses) async {}

  @override
  Future<List<Course>> getCoursesForDay(int week, int day) async => [];

  @override
  Future<List<Course>> getCoursesForWeek(int week) async => [];

  @override
  Future<void> importCoursesFromJson(
    List<Map<String, dynamic>> jsonData,
  ) async {
    importedCourses = jsonData;
  }

  @override
  void dispose() {}
}

void main() {
  test('JS 脚本结果会规范化数字并进入确认导入流程', () async {
    final repository = _FakeCourseRepository();
    final bloc = JwImportWebviewBloc(repository);
    final sideEffects = <JwImportWebviewSideEffect>[];
    final subscription = bloc.sideEffects.listen(sideEffects.add);

    bloc.add(
      const InitializeWebView(
        arguments: JsImportWebviewArguments(
          jwUrl: 'https://jw.example.edu.cn',
          script: 'function parseSchedule() { return []; }',
          scriptName: '测试脚本',
        ),
      ),
    );

    final parsedStateFuture = bloc.stream.firstWhere(
      (state) => state.parsedCourses != null,
    );

    bloc.add(
      ParseAndImportCourses({
        'success': true,
        'courses': [
          {
            'name': '高等数学',
            'position': 'A101',
            'teacher': '张三',
            'weeks': '1-4',
            'day': '1',
            'sections': '1,2',
          },
          {'name': '缺少必要字段'},
        ],
      }),
    );

    final parsedState = await parsedStateFuture;
    expect(parsedState.parsedCourses, hasLength(1));

    final course = parsedState.parsedCourses!.single;
    expect(course.name, '高等数学');
    expect(course.position, 'A101');
    expect(course.teacher, '张三');
    expect(course.weeks, [1, 2, 3, 4]);
    expect(course.day, 1);
    expect(course.sections, [1, 2]);

    await Future<void>.delayed(Duration.zero);
    expect(
      sideEffects.whereType<ShowImportConfirmDialog>().single.courseCount,
      1,
    );

    bloc.add(const ConfirmImportCourses());
    await Future<void>.delayed(Duration.zero);

    expect(repository.importedCourses, hasLength(1));
    expect(repository.importedCourses!.single['name'], '高等数学');

    await subscription.cancel();
    await bloc.close();
  });

  test('JS 脚本返回 success=false 时不进入确认流程', () async {
    final repository = _FakeCourseRepository();
    final bloc = JwImportWebviewBloc(repository);
    final sideEffects = <JwImportWebviewSideEffect>[];
    final subscription = bloc.sideEffects.listen(sideEffects.add);

    bloc.add(
      const InitializeWebView(
        arguments: JsImportWebviewArguments(
          jwUrl: 'https://jw.example.edu.cn',
          script: 'function parseSchedule() { return []; }',
        ),
      ),
    );

    bloc.add(ParseAndImportCourses({'success': false, 'error': '未找到课表'}));

    await Future<void>.delayed(Duration.zero);

    expect(bloc.state.parsedCourses, isNull);
    expect(sideEffects.whereType<ShowImportConfirmDialog>(), isEmpty);
    expect(
      sideEffects.whereType<ShowSnackBarMessage>().single.message,
      contains('未找到课表'),
    );

    await subscription.cancel();
    await bloc.close();
  });
}

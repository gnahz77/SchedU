import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/bloc/exam/exam_bloc.dart';
import 'package:schedu/bloc/exam/exam_event.dart';
import 'package:schedu/bloc/exam/exam_side_effect.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/repository/exam_repository.dart';

class _FakeExamRepository extends ExamRepository {
  final List<Exam> exams = [];
  final _controller = StreamController<void>.broadcast();
  int _nextId = 1;
  bool failWrites = false;
  bool failReads = false;

  @override
  Stream<void> get stream => _controller.stream;

  @override
  Future<List<Exam>> getAllExams() async {
    if (failReads) throw Exception('read failed');
    return List<Exam>.from(exams);
  }

  @override
  Future<void> insertExam(Exam exam) async {
    if (failWrites) throw Exception('write failed');
    final stored = exam.copyWith(id: _nextId++);
    exams.add(stored);
    _controller.add(null);
  }

  @override
  Future<void> updateExam(Exam exam) async {
    if (failWrites) throw Exception('write failed');
    final index = exams.indexWhere((e) => e.id == exam.id);
    if (index < 0) throw ArgumentError('not found');
    exams[index] = exam;
    _controller.add(null);
  }

  @override
  Future<void> deleteExam(Exam exam) async {
    if (failWrites) throw Exception('write failed');
    exams.removeWhere((e) => e.id == exam.id);
    _controller.add(null);
  }

  @override
  Future<void> importExamsFromJson(List<Map<String, dynamic>> jsonData) async {
    exams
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
  final fixedNow = DateTime(2026, 3, 10, 8, 0);

  Exam buildExam({String name = '高等数学'}) {
    return Exam(
      name: name,
      date: DateTime(2026, 3, 10),
      startTime: '09:00',
      endTime: '11:00',
    );
  }

  test('load emits loaded state with exams and clock time', () async {
    final repo = _FakeExamRepository();
    repo.exams.add(buildExam().copyWith(id: 1));
    final bloc = ExamBloc(repo, clock: () => fixedNow);
    addTearDown(() async {
      await bloc.close();
      repo.dispose();
    });

    final stateFuture = bloc.stream.firstWhere(
      (state) => state.loaded && !state.loading,
    );
    bloc.add(const LoadExams());
    final state = await stateFuture;

    expect(state.exams, hasLength(1));
    expect(state.now, fixedNow);
    expect(state.error, isNull);
  });

  test('load failure exposes error', () async {
    final repo = _FakeExamRepository()..failReads = true;
    final bloc = ExamBloc(repo, clock: () => fixedNow);
    addTearDown(() async {
      await bloc.close();
      repo.dispose();
    });

    final stateFuture = bloc.stream.firstWhere(
      (state) => state.loaded && state.error != null,
    );
    bloc.add(const LoadExams());
    final state = await stateFuture;
    expect(state.error, contains('加载考试日程失败'));
  });

  test('add / update / delete emit side effects and refresh via stream',
      () async {
    final repo = _FakeExamRepository();
    final bloc = ExamBloc(repo, clock: () => fixedNow);
    addTearDown(() async {
      await bloc.close();
      repo.dispose();
    });

    final loadedFuture = bloc.stream.firstWhere(
      (state) => state.loaded && !state.loading,
    );
    bloc.add(const LoadExams());
    await loadedFuture;

    // 添加
    final addMessage = bloc.sideEffect.first;
    final addedFuture = bloc.stream.firstWhere(
      (state) => state.exams.length == 1,
    );
    bloc.add(AddExam(buildExam()));
    expect(await addMessage, const ExamSuccessMessage('已添加考试'));
    final addedState = await addedFuture;
    expect(addedState.exams.single.id, 1);

    // 更新
    final updateMessage = bloc.sideEffect.first;
    final updatedFuture = bloc.stream.firstWhere(
      (state) => state.exams.single.name == '线性代数',
    );
    bloc.add(UpdateExam(addedState.exams.single.copyWith(name: '线性代数')));
    expect(await updateMessage, const ExamSuccessMessage('已更新考试'));
    await updatedFuture;

    // 删除
    final deleteMessage = bloc.sideEffect.first;
    final deletedFuture = bloc.stream.firstWhere(
      (state) => state.exams.isEmpty,
    );
    bloc.add(DeleteExam(addedState.exams.single));
    expect(await deleteMessage, const ExamSuccessMessage('已删除考试'));
    await deletedFuture;
  });

  test('write failure emits error side effect', () async {
    final repo = _FakeExamRepository()..failWrites = true;
    final bloc = ExamBloc(repo, clock: () => fixedNow);
    addTearDown(() async {
      await bloc.close();
      repo.dispose();
    });

    final messageFuture = bloc.sideEffect.first;
    bloc.add(AddExam(buildExam()));
    final message = await messageFuture;
    expect(message, isA<ExamErrorMessage>());
    expect((message as ExamErrorMessage).message, contains('添加考试失败'));
  });

  test('refresh from another source updates exams and now', () async {
    final repo = _FakeExamRepository();
    var now = fixedNow;
    final bloc = ExamBloc(repo, clock: () => now);
    addTearDown(() async {
      await bloc.close();
      repo.dispose();
    });

    final loadedFuture = bloc.stream.firstWhere(
      (state) => state.loaded && !state.loading,
    );
    bloc.add(const LoadExams());
    await loadedFuture;

    now = DateTime(2026, 3, 11, 8, 0);
    final refreshedFuture = bloc.stream.firstWhere(
      (state) => state.now == now && state.exams.length == 1,
    );
    await repo.insertExam(buildExam());
    final refreshed = await refreshedFuture;
    expect(refreshed.now, now);
    expect(refreshed.exams.single.name, '高等数学');
  });
}

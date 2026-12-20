import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:schedu/bloc/exam/exam_event.dart';
import 'package:schedu/bloc/exam/exam_side_effect.dart';
import 'package:schedu/bloc/exam/exam_state.dart';
import 'package:schedu/repository/exam_repository.dart';

class ExamBloc extends Bloc<ExamEvent, ExamState> {
  final ExamRepository _examRepository;
  final DateTime Function() _clock;

  final StreamController<ExamSideEffectEvent> _sideEffect =
      StreamController<ExamSideEffectEvent>.broadcast();
  Stream<ExamSideEffectEvent> get sideEffect => _sideEffect.stream;

  late final StreamSubscription<void> _repoSub;

  ExamBloc(this._examRepository, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now,
        super(ExamState(now: (clock ?? DateTime.now)())) {
    on<LoadExams>(_onLoadExams);
    on<RefreshExams>(_onRefreshExams);
    on<AddExam>(_onAddExam);
    on<UpdateExam>(_onUpdateExam);
    on<DeleteExam>(_onDeleteExam);

    // 仓库数据变化时自动刷新（含导入、其他页面增删改）
    _repoSub = _examRepository.stream.listen((_) {
      add(const RefreshExams());
    });
  }

  @override
  Future<void> close() async {
    await _repoSub.cancel();
    await _sideEffect.close();
    return super.close();
  }

  Future<void> _onLoadExams(LoadExams event, Emitter<ExamState> emit) async {
    emit(state.copyWith(loading: true, clearError: true));
    try {
      final exams = await _examRepository.getAllExams();
      emit(state.copyWith(
        exams: exams,
        now: _clock(),
        loading: false,
        loaded: true,
        clearError: true,
      ));
    } catch (e) {
      emit(state.copyWith(
        loading: false,
        loaded: true,
        error: '加载考试日程失败: $e',
      ));
    }
  }

  Future<void> _onRefreshExams(
    RefreshExams event,
    Emitter<ExamState> emit,
  ) async {
    try {
      final exams = await _examRepository.getAllExams();
      emit(state.copyWith(
        exams: exams,
        now: _clock(),
        loading: false,
        loaded: true,
        clearError: true,
      ));
    } catch (e) {
      emit(state.copyWith(
        loading: false,
        loaded: true,
        error: '加载考试日程失败: $e',
      ));
    }
  }

  Future<void> _onAddExam(AddExam event, Emitter<ExamState> emit) async {
    try {
      await _examRepository.insertExam(event.exam);
      _sideEffect.add(const ExamSuccessMessage('已添加考试'));
    } catch (e) {
      _sideEffect.add(ExamErrorMessage('添加考试失败: $e'));
    }
  }

  Future<void> _onUpdateExam(UpdateExam event, Emitter<ExamState> emit) async {
    try {
      await _examRepository.updateExam(event.exam);
      _sideEffect.add(const ExamSuccessMessage('已更新考试'));
    } catch (e) {
      _sideEffect.add(ExamErrorMessage('更新考试失败: $e'));
    }
  }

  Future<void> _onDeleteExam(DeleteExam event, Emitter<ExamState> emit) async {
    try {
      await _examRepository.deleteExam(event.exam);
      _sideEffect.add(const ExamSuccessMessage('已删除考试'));
    } catch (e) {
      _sideEffect.add(ExamErrorMessage('删除考试失败: $e'));
    }
  }
}

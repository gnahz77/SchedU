import 'package:equatable/equatable.dart';
import 'package:schedu/model/exam.dart';

class ExamState extends Equatable {
  final List<Exam> exams;

  /// 用于倒计时计算的当前时间
  final DateTime now;

  final bool loading;
  final bool loaded;
  final String? error;

  ExamState({
    this.exams = const [],
    DateTime? now,
    this.loading = false,
    this.loaded = false,
    this.error,
  }) : now = now ?? DateTime.now();

  ExamState copyWith({
    List<Exam>? exams,
    DateTime? now,
    bool? loading,
    bool? loaded,
    String? error,
    bool clearError = false,
  }) {
    return ExamState(
      exams: exams ?? this.exams,
      now: now ?? this.now,
      loading: loading ?? this.loading,
      loaded: loaded ?? this.loaded,
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [exams, now, loading, loaded, error];
}

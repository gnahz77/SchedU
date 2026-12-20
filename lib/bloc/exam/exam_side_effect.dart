import 'package:equatable/equatable.dart';

abstract class ExamSideEffectEvent extends Equatable {
  const ExamSideEffectEvent();

  @override
  List<Object?> get props => [];
}

/// 操作成功提示
class ExamSuccessMessage extends ExamSideEffectEvent {
  final String message;

  const ExamSuccessMessage(this.message);

  @override
  List<Object?> get props => [message];
}

/// 操作失败提示
class ExamErrorMessage extends ExamSideEffectEvent {
  final String message;

  const ExamErrorMessage(this.message);

  @override
  List<Object?> get props => [message];
}

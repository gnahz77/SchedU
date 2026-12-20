import 'package:equatable/equatable.dart';
import 'package:schedu/model/exam.dart';

abstract class ExamEvent extends Equatable {
  const ExamEvent();

  @override
  List<Object?> get props => [];
}

/// 首次加载考试列表
class LoadExams extends ExamEvent {
  const LoadExams();

  @override
  List<Object?> get props => [];
}

/// 刷新考试列表与倒计时时间
class RefreshExams extends ExamEvent {
  const RefreshExams();

  @override
  List<Object?> get props => [];
}

/// 添加考试
class AddExam extends ExamEvent {
  final Exam exam;

  const AddExam(this.exam);

  @override
  List<Object?> get props => [exam];
}

/// 更新考试
class UpdateExam extends ExamEvent {
  final Exam exam;

  const UpdateExam(this.exam);

  @override
  List<Object?> get props => [exam];
}

/// 删除考试
class DeleteExam extends ExamEvent {
  final Exam exam;

  const DeleteExam(this.exam);

  @override
  List<Object?> get props => [exam];
}

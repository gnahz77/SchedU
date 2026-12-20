import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

part 'exam.g.dart';

/// 考试日程模型类
@JsonSerializable()
class Exam extends Equatable {
  static const Object _endTimeUnset = Object();
  static const Object _locationUnset = Object();
  static const Object _seatNumberUnset = Object();
  static const Object _noteUnset = Object();

  /// 数据库主键 ID
  @JsonKey(includeFromJson: false, includeToJson: false)
  final int? id;

  /// 科目/考试名称
  final String name;

  /// 考试日期（本地时间零点）
  final DateTime date;

  /// 开始时间（HH:mm）
  final String startTime;

  /// 结束时间（HH:mm），可为空
  final String? endTime;

  /// 考试地点
  final String location;

  /// 座位号，可为空
  final String? seatNumber;

  /// 备注，可为空
  final String? note;

  const Exam({
    this.id,
    required this.name,
    required this.date,
    required this.startTime,
    this.endTime,
    this.location = '',
    this.seatNumber,
    this.note,
  });

  /// 从JSON创建Exam对象
  factory Exam.fromJson(Map<String, dynamic> json) => _$ExamFromJson(json);

  /// 转换为JSON
  Map<String, dynamic> toJson() => _$ExamToJson(this);

  /// 创建副本
  Exam copyWith({
    int? id,
    String? name,
    DateTime? date,
    String? startTime,
    Object? endTime = _endTimeUnset,
    Object? location = _locationUnset,
    Object? seatNumber = _seatNumberUnset,
    Object? note = _noteUnset,
  }) {
    return Exam(
      id: id ?? this.id,
      name: name ?? this.name,
      date: date ?? this.date,
      startTime: startTime ?? this.startTime,
      endTime: identical(endTime, _endTimeUnset)
          ? this.endTime
          : endTime as String?,
      location: identical(location, _locationUnset)
          ? this.location
          : location as String,
      seatNumber: identical(seatNumber, _seatNumberUnset)
          ? this.seatNumber
          : seatNumber as String?,
      note: identical(note, _noteUnset) ? this.note : note as String?,
    );
  }

  /// 开考时刻
  DateTime get startDateTime {
    final combined = _combine(date, startTime);
    if (combined != null) return combined;
    return DateTime(date.year, date.month, date.day);
  }

  /// 结束时刻，未设置结束时间时为 null
  DateTime? get endDateTime {
    final value = endTime;
    if (value == null || value.isEmpty) return null;
    return _combine(date, value);
  }

  /// 时间范围显示文本
  String get timeRangeText {
    final value = endTime;
    if (value == null || value.isEmpty) return startTime;
    return '$startTime-$value';
  }

  static DateTime? _combine(DateTime date, String time) {
    final parts = time.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  @override
  List<Object?> get props => [
        id,
        name,
        date,
        startTime,
        endTime,
        location,
        seatNumber,
        note,
      ];

  @override
  String toString() {
    return 'Exam(id: $id, name: $name, date: $date, startTime: $startTime, '
        'endTime: $endTime, location: $location, seatNumber: $seatNumber, '
        'note: $note)';
  }
}

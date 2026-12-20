// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'exam.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Exam _$ExamFromJson(Map<String, dynamic> json) => Exam(
  name: json['name'] as String,
  date: DateTime.parse(json['date'] as String),
  startTime: json['startTime'] as String,
  endTime: json['endTime'] as String?,
  location: json['location'] as String? ?? '',
  seatNumber: json['seatNumber'] as String?,
  note: json['note'] as String?,
);

Map<String, dynamic> _$ExamToJson(Exam instance) => <String, dynamic>{
  'name': instance.name,
  'date': instance.date.toIso8601String(),
  'startTime': instance.startTime,
  'endTime': instance.endTime,
  'location': instance.location,
  'seatNumber': instance.seatNumber,
  'note': instance.note,
};

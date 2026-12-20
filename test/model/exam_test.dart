import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/model/exam.dart';

void main() {
  group('Exam', () {
    test('fromJson parses date-only string and optional fields', () {
      final exam = Exam.fromJson({
        'name': '高等数学',
        'date': '2026-01-12',
        'startTime': '09:00',
        'endTime': '11:00',
        'location': '教学楼A101',
        'seatNumber': '32',
        'note': '闭卷考试',
      });

      expect(exam.name, '高等数学');
      expect(exam.date, DateTime(2026, 1, 12));
      expect(exam.startTime, '09:00');
      expect(exam.endTime, '11:00');
      expect(exam.location, '教学楼A101');
      expect(exam.seatNumber, '32');
      expect(exam.note, '闭卷考试');
    });

    test('fromJson handles missing optional fields', () {
      final exam = Exam.fromJson({
        'name': '大学英语',
        'date': '2026-01-15',
        'startTime': '14:00',
      });

      expect(exam.endTime, isNull);
      expect(exam.location, '');
      expect(exam.seatNumber, isNull);
      expect(exam.note, isNull);
    });

    test('toJson omits id and roundtrips through fromJson', () {
      final exam = Exam(
        id: 7,
        name: '线性代数',
        date: DateTime(2026, 1, 20),
        startTime: '08:30',
        endTime: '10:30',
        location: 'B203',
        seatNumber: '12',
        note: '带计算器',
      );

      final json = exam.toJson();
      expect(json.containsKey('id'), isFalse);
      expect(json['date'], '2026-01-20T00:00:00.000');

      final restored = Exam.fromJson(json);
      expect(
        restored,
        Exam(
          name: '线性代数',
          date: DateTime(2026, 1, 20),
          startTime: '08:30',
          endTime: '10:30',
          location: 'B203',
          seatNumber: '12',
          note: '带计算器',
        ),
      );
    });

    test('copyWith can clear nullable fields', () {
      final exam = Exam(
        id: 1,
        name: '物理',
        date: DateTime(2026, 1, 12),
        startTime: '09:00',
        endTime: '11:00',
        location: 'C101',
        seatNumber: '5',
        note: '备注',
      );

      final cleared = exam.copyWith(
        endTime: null,
        seatNumber: null,
        note: null,
      );

      expect(cleared.id, 1);
      expect(cleared.name, '物理');
      expect(cleared.endTime, isNull);
      expect(cleared.seatNumber, isNull);
      expect(cleared.note, isNull);

      final unchanged = exam.copyWith(name: '大学物理');
      expect(unchanged.endTime, '11:00');
      expect(unchanged.seatNumber, '5');
      expect(unchanged.note, '备注');
    });

    test('startDateTime / endDateTime / timeRangeText', () {
      final exam = Exam(
        name: '化学',
        date: DateTime(2026, 1, 12),
        startTime: '09:30',
        endTime: '11:15',
      );

      expect(exam.startDateTime, DateTime(2026, 1, 12, 9, 30));
      expect(exam.endDateTime, DateTime(2026, 1, 12, 11, 15));
      expect(exam.timeRangeText, '09:30-11:15');

      final openEnded = exam.copyWith(endTime: null);
      expect(openEnded.endDateTime, isNull);
      expect(openEnded.timeRangeText, '09:30');
    });
  });
}

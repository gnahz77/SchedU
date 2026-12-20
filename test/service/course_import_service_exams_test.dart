import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/model/course.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/model/section_time.dart';
import 'package:schedu/service/course_import_service.dart';

void main() {
  final course = Course(
    name: '高等数学',
    position: '教学楼A101',
    teacher: '张教授',
    weeks: const [1, 2, 3],
    day: 1,
    sections: const [1, 2],
  );
  const scheduleConfig = ScheduleConfig(
    totalWeek: 16,
    startSemester: '1772380800000',
    showWeekend: true,
    forenoon: 4,
    afternoon: 4,
    night: 2,
  );
  final exam = Exam(
    name: '高等数学',
    date: DateTime(2026, 1, 12),
    startTime: '09:00',
    endTime: '11:00',
    location: '教学楼A101',
    seatNumber: '32',
    note: '闭卷考试',
  );

  test('exportToJson includes readable exam date and roundtrips', () {
    final jsonString = CourseImportService.exportToJson(
      courses: [course],
      scheduleConfig: scheduleConfig,
      exams: [exam],
    );

    final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
    expect(decoded['exams'], isA<List>());
    final exportedExam = (decoded['exams'] as List).single as Map<String, dynamic>;
    expect(exportedExam['name'], '高等数学');
    expect(exportedExam['date'], '2026-01-12');
    expect(exportedExam['startTime'], '09:00');
    expect(exportedExam['endTime'], '11:00');
    expect(exportedExam['location'], '教学楼A101');
    expect(exportedExam['seatNumber'], '32');
    expect(exportedExam['note'], '闭卷考试');

    final parsed = CourseImportService.parseImportJsonString(jsonString);
    expect(parsed.courses, hasLength(1));
    expect(parsed.scheduleConfig, isNotNull);
    expect(parsed.exams, isNotNull);
    expect(parsed.exams, hasLength(1));
    final restored = Exam.fromJson(parsed.exams!.single);
    expect(restored.name, exam.name);
    expect(restored.date, exam.date);
    expect(restored.startTime, exam.startTime);
    expect(restored.endTime, exam.endTime);
    expect(restored.location, exam.location);
    expect(restored.seatNumber, exam.seatNumber);
    expect(restored.note, exam.note);
  });

  test('exportToJson writes empty exams array when no exams', () {
    final jsonString = CourseImportService.exportToJson(
      courses: [course],
      scheduleConfig: scheduleConfig,
    );
    final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
    expect(decoded['exams'], isEmpty);

    final parsed = CourseImportService.parseImportJsonString(jsonString);
    expect(parsed.exams, isNotNull);
    expect(parsed.exams, isEmpty);
  });

  test('legacy JSON without exams yields null exams (preserve existing)', () {
    final jsonString = jsonEncode({
      'courses': [course.toJson()],
      'timer': scheduleConfig.toJson(),
    });
    final parsed = CourseImportService.parseImportJsonString(jsonString);
    expect(parsed.exams, isNull);
    expect(parsed.courses, hasLength(1));
  });

  test('invalid exams are rejected', () {
    Map<String, dynamic> payload(List<Map<String, dynamic>> exams) => {
          'courses': [course.toJson()],
          'exams': exams,
        };

    expect(
      () => CourseImportService.parseImportJsonString(
        jsonEncode(payload([
          {
            'name': '缺少时间',
            'date': '2026-01-12',
          },
        ])),
      ),
      throwsException,
    );

    expect(
      () => CourseImportService.parseImportJsonString(
        jsonEncode(payload([
          {
            'name': '时间格式错误',
            'date': '2026-01-12',
            'startTime': '9:00',
          },
        ])),
      ),
      throwsException,
    );

    expect(
      () => CourseImportService.parseImportJsonString(
        jsonEncode(payload([
          {
            'name': '日期格式错误',
            'date': 'not-a-date',
            'startTime': '09:00',
          },
        ])),
      ),
      throwsException,
    );

    expect(
      () => CourseImportService.parseImportJsonString(
        jsonEncode({
          'courses': [course.toJson()],
          'exams': 'not-a-list',
        }),
      ),
      throwsException,
    );
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/repository/exam_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late ExamRepositoryImpl repository;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('schedu_exam_repo_test_');
    databaseFactoryFfi.setDatabasesPath(tempDir.path);
    repository = ExamRepositoryImpl();
  });

  tearDown(() async {
    repository.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('insert / getAll normalizes date to local midnight', () async {
    await repository.insertExam(
      Exam(
        name: '高等数学',
        date: DateTime(2026, 1, 12, 15, 30),
        startTime: '09:00',
        endTime: '11:00',
        location: '教学楼A101',
        seatNumber: '32',
        note: '闭卷',
      ),
    );

    final exams = await repository.getAllExams();
    expect(exams, hasLength(1));
    final exam = exams.single;
    expect(exam.id, isNotNull);
    expect(exam.name, '高等数学');
    expect(exam.date, DateTime(2026, 1, 12));
    expect(exam.startTime, '09:00');
    expect(exam.endTime, '11:00');
    expect(exam.location, '教学楼A101');
    expect(exam.seatNumber, '32');
    expect(exam.note, '闭卷');
  });

  test('update and delete require id and persist changes', () async {
    await repository.insertExam(
      Exam(
        name: '大学英语',
        date: DateTime(2026, 1, 15),
        startTime: '14:00',
      ),
    );
    final inserted = (await repository.getAllExams()).single;

    final updated = inserted.copyWith(
      name: '大学英语（听力）',
      endTime: '16:00',
      location: 'B201',
    );
    await repository.updateExam(updated);

    final afterUpdate = (await repository.getAllExams()).single;
    expect(afterUpdate.name, '大学英语（听力）');
    expect(afterUpdate.endTime, '16:00');
    expect(afterUpdate.location, 'B201');
    expect(afterUpdate.seatNumber, isNull);

    await repository.deleteExam(afterUpdate);
    expect(await repository.getAllExams(), isEmpty);

    await expectLater(
      repository.updateExam(
        Exam(
          name: '无ID',
          date: DateTime(2026, 1, 15),
          startTime: '14:00',
        ),
      ),
      throwsArgumentError,
    );
    await expectLater(
      repository.deleteExam(
        Exam(
          name: '无ID',
          date: DateTime(2026, 1, 15),
          startTime: '14:00',
        ),
      ),
      throwsArgumentError,
    );
  });

  test('importExamsFromJson replaces existing exams and notifies stream',
      () async {
    var streamEvents = 0;
    final sub = repository.stream.listen((_) => streamEvents++);

    await repository.insertExam(
      Exam(
        name: '旧考试',
        date: DateTime(2026, 1, 1),
        startTime: '09:00',
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final eventsAfterInsert = streamEvents;
    expect(eventsAfterInsert, greaterThan(0));

    await repository.importExamsFromJson([
      {
        'name': '导入考试1',
        'date': '2026-06-10',
        'startTime': '08:30',
        'endTime': '10:30',
        'location': 'A101',
        'seatNumber': '8',
        'note': '开卷',
      },
      {
        'name': '导入考试2',
        'date': '2026-06-12',
        'startTime': '14:00',
      },
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final exams = await repository.getAllExams();
    expect(exams, hasLength(2));
    expect(exams.map((e) => e.name).toSet(), {'导入考试1', '导入考试2'});
    expect(exams.first.date, DateTime(2026, 6, 10));
    expect(exams.first.endTime, '10:30');
    expect(exams.first.location, 'A101');
    expect(exams.first.seatNumber, '8');
    expect(exams.first.note, '开卷');
    expect(exams.last.endTime, isNull);
    expect(streamEvents, greaterThan(eventsAfterInsert));

    // 导入空数组代表清空考试
    await repository.importExamsFromJson([]);
    expect(await repository.getAllExams(), isEmpty);

    await sub.cancel();
  });
}

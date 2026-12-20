import 'dart:async';

import 'package:path/path.dart';
import 'package:schedu/model/exam.dart';
import 'package:sqflite/sqflite.dart';

/// 考试日程数据仓库接口
abstract class ExamRepository {
  /// 考试数据变更流
  abstract final Stream<void> stream;

  void dispose() {}

  Future<List<Exam>> getAllExams();
  Future<void> insertExam(Exam exam);
  Future<void> updateExam(Exam exam);
  Future<void> deleteExam(Exam exam);

  /// 用导入数据整体替换现有考试日程
  Future<void> importExamsFromJson(List<Map<String, dynamic>> jsonData);
}

/// 考试日程数据仓库实现（独立数据库 exams.db）
class ExamRepositoryImpl extends ExamRepository {
  static const String _tableName = 'exams';
  static const int _dbVersion = 1;

  Database? _database;
  final _stream = StreamController<void>.broadcast();

  @override
  Stream<void> get stream => _stream.stream;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  @override
  void dispose() {
    _database?.close();
    _database = null;
    _stream.close();
    super.dispose();
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'exams.db');

    return await openDatabase(
      path,
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_tableName(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            date_ms INTEGER NOT NULL,
            start_time TEXT NOT NULL,
            end_time TEXT,
            location TEXT NOT NULL DEFAULT '',
            seat_number TEXT,
            note TEXT
          )
        ''');
      },
    );
  }

  @override
  Future<List<Exam>> getAllExams() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      _tableName,
      orderBy: 'date_ms ASC, start_time ASC',
    );
    return maps.map(_mapToExam).toList();
  }

  @override
  Future<void> insertExam(Exam exam) async {
    final db = await database;
    await db.insert(
      _tableName,
      _examToMap(exam),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    _stream.add(null);
  }

  @override
  Future<void> updateExam(Exam exam) async {
    if (exam.id == null) {
      throw ArgumentError('Exam id is required when updating.');
    }
    final db = await database;
    await db.update(
      _tableName,
      _examToMap(exam),
      where: 'id = ?',
      whereArgs: [exam.id],
    );
    _stream.add(null);
  }

  @override
  Future<void> deleteExam(Exam exam) async {
    if (exam.id == null) {
      throw ArgumentError('Exam id is required when deleting.');
    }
    final db = await database;
    await db.delete(
      _tableName,
      where: 'id = ?',
      whereArgs: [exam.id],
    );
    _stream.add(null);
  }

  @override
  Future<void> importExamsFromJson(List<Map<String, dynamic>> jsonData) async {
    final db = await database;

    // 开启事务，先清空数据表，再插入新数据
    await db.transaction((txn) async {
      await txn.delete(_tableName);

      for (final json in jsonData) {
        final exam = Exam.fromJson(json);
        await txn.insert(
          _tableName,
          _examToMap(exam),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    _stream.add(null);
  }

  Map<String, dynamic> _examToMap(Exam exam) {
    final date = DateTime(exam.date.year, exam.date.month, exam.date.day);
    return {
      'name': exam.name,
      'date_ms': date.millisecondsSinceEpoch,
      'start_time': exam.startTime,
      'end_time': exam.endTime,
      'location': exam.location,
      'seat_number': exam.seatNumber,
      'note': exam.note,
    };
  }

  Exam _mapToExam(Map<String, dynamic> map) {
    return Exam(
      id: map['id'] as int?,
      name: map['name'] as String,
      date: DateTime.fromMillisecondsSinceEpoch(map['date_ms'] as int),
      startTime: map['start_time'] as String,
      endTime: map['end_time'] as String?,
      location: (map['location'] as String?) ?? '',
      seatNumber: map['seat_number'] as String?,
      note: map['note'] as String?,
    );
  }
}

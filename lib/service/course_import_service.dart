import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:schedu/model/course.dart';
import 'package:schedu/model/exam.dart';
import 'package:schedu/model/section_time.dart';

/// 导入数据模型
class ImportData {
  final List<Map<String, dynamic>> courses;
  final ScheduleConfig? scheduleConfig;

  /// 考试日程数据；null 表示导入文件中未包含 exams 字段（保留现有考试）
  final List<Map<String, dynamic>>? exams;

  ImportData({
    required this.courses,
    this.scheduleConfig,
    this.exams,
  });
}

/// 课程导入服务类
class CourseImportService {
  /// 选择JSON文件并读取其内容为字符串
  static Future<String?> _pickJsonFileContents() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      allowMultiple: false,
    );

    // 若选择成功则读取文件内容
    if (result != null && result.files.single.path != null) {
      final file = File(result.files.single.path!);
      return await file.readAsString();
    }
    return null;
  }

  /// 解析课程导入JSON字符串为ImportData对象
  static ImportData _parseImportDataFromJsonString(String contents) {
    final jsonData = jsonDecode(contents);
    return _parseImportDataFromJson(jsonData);
  }

  /// 解析课程导入JSON对象为ImportData对象
  static ImportData _parseImportDataFromJson(dynamic jsonData) {
    if (jsonData is Map<String, dynamic>) {
      if (!jsonData.containsKey('courses') || jsonData['courses'] is! List) {
        throw Exception('JSON数据格式不正确：缺少courses数组字段');
      }

      final List<Map<String, dynamic>> courseList = [];
      final coursesData = jsonData['courses'] as List;

      // 遍历每个课程对象并校验字段
      for (var item in coursesData) {
        if (item is Map<String, dynamic>) {
          if (_validateCourseData(item)) {
            courseList.add(item);
          } else {
            throw Exception('JSON数据格式不正确：课程数据缺少必要字段');
          }
        } else {
          throw Exception('JSON数据格式不正确：courses应为对象数组');
        }
      }

      // 可选时间表配置解析
      ScheduleConfig? scheduleConfig;
      if (jsonData.containsKey('timer') && jsonData['timer'] != null) {
        if (jsonData['timer'] is Map<String, dynamic>) {
          scheduleConfig = ScheduleConfig.fromJson(jsonData['timer']);
        } else {
          throw Exception('JSON数据格式不正确：timer应为对象格式');
        }
      }

      // 可选考试日程解析
      List<Map<String, dynamic>>? examList;
      if (jsonData.containsKey('exams') && jsonData['exams'] != null) {
        final examsData = jsonData['exams'];
        if (examsData is! List) {
          throw Exception('JSON数据格式不正确：exams应为对象数组');
        }
        examList = [];
        for (var item in examsData) {
          if (item is Map<String, dynamic>) {
            if (_validateExamData(item)) {
              examList.add(item);
            } else {
              throw Exception('JSON数据格式不正确：考试数据缺少必要字段');
            }
          } else {
            throw Exception('JSON数据格式不正确：exams应为对象数组');
          }
        }
      }

      return ImportData(
        courses: courseList,
        scheduleConfig: scheduleConfig,
        exams: examList,
      );
    } else if (jsonData is List) {
      // 根节点为数组时直接作为课程列表
      final List<Map<String, dynamic>> courseList = [];

      for (var item in jsonData) {
        if (item is Map<String, dynamic>) {
          if (_validateCourseData(item)) {
            courseList.add(item);
          } else {
            throw Exception('JSON数据格式不正确：缺少必要字段');
          }
        } else {
          throw Exception('JSON数据格式不正确：应为对象数组');
        }
      }

      return ImportData(courses: courseList);
    } else {
      throw Exception('JSON数据格式不正确：根元素应为对象或数组');
    }
  }

  /// 解析时间表配置JSON字符串为ScheduleConfig对象
  static ScheduleConfig _parseScheduleConfigFromJsonString(String contents) {
    final jsonData = jsonDecode(contents);
    return _parseScheduleConfigFromJson(jsonData);
  }

  /// 解析时间表配置JSON对象为ScheduleConfig对象
  static ScheduleConfig _parseScheduleConfigFromJson(dynamic jsonData) {
    if (jsonData is Map<String, dynamic>) {
      return ScheduleConfig.fromJson(jsonData);
    } else {
      throw Exception('JSON数据格式不正确：应为对象格式');
    }
  }

  /// 解析导入JSON字符串（供测试与外部调用）
  static ImportData parseImportJsonString(String contents) {
    return _parseImportDataFromJsonString(contents);
  }

  /// 选择并读取课程表配置JSON文件进行解析
  static Future<ImportData?> pickAndReadJsonFile() async {    try {
      final contents = await _pickJsonFileContents();
      if (contents == null) return null;
      return _parseImportDataFromJsonString(contents);
    } catch (e) {
      throw Exception('文件读取失败: ${e.toString()}');
    }
  }

  /// 选择并读取时间表配置JSON文件进行解析
  static Future<ScheduleConfig?> pickAndReadScheduleConfigFile() async {
    try {
      final contents = await _pickJsonFileContents();
      if (contents == null) return null;
      return _parseScheduleConfigFromJsonString(contents);
    } catch (e) {
      throw Exception('文件读取失败: ${e.toString()}');
    }
  }

  /// 验证课程数据格式
  static bool _validateCourseData(Map<String, dynamic> data) {
    // 检查必要字段
    final requiredFields = ['name', 'position', 'teacher', 'weeks', 'day', 'sections'];
    for (String field in requiredFields) {
      if (!data.containsKey(field)) {
        return false;
      }
    }

    // 验证数据类型
    try {
      // 验证 name, position, teacher 是字符串
      if (data['name'] is! String || 
          data['position'] is! String || 
          data['teacher'] is! String) {
        return false;
      }

      // 验证 day 是整数且在1-7范围内
      final day = data['day'];
      if (day is! int || day < 1 || day > 7) {
        return false;
      }

      // 验证 weeks 是整数数组且每项大于0
      final weeks = data['weeks'];
      if (weeks is! List || weeks.isEmpty) {
        return false;
      }
      for (var week in weeks) {
        if (week is! int || week < 1) {
          return false;
        }
      }

      // 验证 sections 是整数数组且每项大于0
      final sections = data['sections'];
      if (sections is! List || sections.isEmpty) {
        return false;
      }
      for (var section in sections) {
        if (section is! int || section < 1) {
          return false;
        }
      }

      return true;
    } catch (e) {
      return false;
    }
  }

  /// 验证考试数据格式
  static bool _validateExamData(Map<String, dynamic> data) {
    if (data['name'] is! String || (data['name'] as String).trim().isEmpty) {
      return false;
    }
    final date = data['date'];
    if (date is! String || DateTime.tryParse(date) == null) {
      return false;
    }
    if (data['startTime'] is! String ||
        !_isValidTime(data['startTime'] as String)) {
      return false;
    }
    final endTime = data['endTime'];
    if (endTime != null &&
        (endTime is! String ||
            (endTime.isNotEmpty && !_isValidTime(endTime)))) {
      return false;
    }
    if (data['location'] != null && data['location'] is! String) {
      return false;
    }
    if (data['seatNumber'] != null && data['seatNumber'] is! String) {
      return false;
    }
    if (data['note'] != null && data['note'] is! String) {
      return false;
    }
    return true;
  }

  static bool _isValidTime(String value) {
    final regex = RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$');
    return regex.hasMatch(value);
  }

  static String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  /// 生成示例JSON格式说明
  static String getExampleJsonFormat() {
    final example = {
      "courses": [
        {
          "name": "高等数学",
          "position": "教学楼A101",
          "teacher": "张教授",
          "weeks": [1, 2, 3, 4, 5, 6, 7, 8],
          "day": 1,
          "sections": [1, 2]
        },
        {
          "name": "大学英语",
          "position": "教学楼B201",
          "teacher": "李老师",
          "weeks": [1, 2, 3, 4, 5, 6, 7, 8],
          "day": 2,
          "sections": [3, 4]
        }
      ],
      "timer": {
        "totalWeek": 20,
        "startSemester": "1694419200000",
        "startWithSunday": false,
        "showWeekend": false,
        "forenoon": 4,
        "afternoon": 4,
        "night": 4,
        "sections": [
          {
            "section": 1,
            "startTime": "08:00",
            "endTime": "08:50"
          },
          {
            "section": 2,
            "startTime": "09:00",
            "endTime": "09:50"
          }
        ]
      },
      "exams": [
        {
          "name": "高等数学",
          "date": "2026-01-12",
          "startTime": "09:00",
          "endTime": "11:00",
          "location": "教学楼A101",
          "seatNumber": "32",
          "note": "闭卷考试，请携带学生证"
        }
      ]
    };
    return jsonEncode(example);
  }

  /// 生成时间表配置示例JSON格式
  static String getScheduleConfigExampleFormat() {
    final example = {
      "totalWeek": 20,
      "startSemester": "1694419200000", // 时间戳，13位长度字符串
      "startWithSunday": false, // 是否是周日为起始日，该选项为true时，会开启显示周末选项
      "showWeekend": false, // 是否显示周末
      "forenoon": 4, // 上午课程节数：[1, 10]之间的整数
      "afternoon": 4, // 下午课程节数：[0, 10]之间的整数
      "night": 4, // 晚间课程节数：[0, 10]之间的整数
      "sections": [
        {
          "section": 1, // 节次：[1, 30]之间的整数
          "startTime": "08:00", // 开始时间：参照这个标准格式5位长度字符串
          "endTime": "08:50" // 结束时间：同上
        },
        {
          "section": 2,
          "startTime": "09:00",
          "endTime": "09:50"
        },
        {
          "section": 3,
          "startTime": "10:00",
          "endTime": "10:50"
        },
        {
          "section": 4,
          "startTime": "11:00",
          "endTime": "11:50"
        }
      ]
    };
    return jsonEncode(example);
  }

  /// 获取字段说明
  static Map<String, String> getFieldDescriptions() {
    return {
      'courses': '课程数组（必填，对象数组）',
      'courses.name': '课程名称（字符串）',
      'courses.position': '上课地点（字符串）',
      'courses.teacher': '教师姓名（字符串）',
      'courses.weeks': '上课周数（整数数组，如[1,2,3,4]）',
      'courses.day': '星期几（整数，1-7表示周一到周日）',
      'courses.sections': '节次（整数数组，如[1,2]表示第1、2节课）',
      'timer': '时间表配置（可选，对象）',
      'exams': '考试日程（可选，对象数组）',
      'exams.name': '考试名称（字符串，必填）',
      'exams.date': '考试日期（yyyy-MM-dd 字符串，必填）',
      'exams.startTime': '开始时间（HH:mm，必填）',
      'exams.endTime': '结束时间（HH:mm，选填）',
      'exams.location': '考试地点（选填）',
    };
  }

  /// 获取时间表配置字段说明
  static Map<String, String> getScheduleConfigFieldDescriptions() {
    return {
      'totalWeek': '学期总周数（可选，整数，10-35之间）',
      'startSemester': '开学时间（可选，13位时间戳字符串）',
      'startWithSunday': '是否以周日为起始（可选，布尔值）',
      'showWeekend': '是否显示周末（可选，布尔值）',
      'forenoon': '上午课程节数（可选，整数，1-10之间）',
      'afternoon': '下午课程节数（可选，整数，0-10之间）',
      'night': '晚间课程节数（可选，整数，0-10之间）',
      'sections': '节次时间列表（可选，对象数组）',
    };
  }

  /// 导出课程和时间表配置到JSON字符串
  static String exportToJson({
    required List<Course> courses,
    required ScheduleConfig scheduleConfig,
    List<Exam> exams = const [],
  }) {
    final exportData = {
      'courses': courses.map((course) => course.toJson()).toList(),
      'timer': scheduleConfig.toJson(),
      'exams': exams
          .map(
            (exam) => {
              ...exam.toJson(),
              'date': _formatDate(exam.date),
            },
          )
          .toList(),
    };
    return jsonEncode(exportData);
  }
}

import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:schedu/gen/assets.gen.dart';
import 'package:schedu/model/ai_chat.dart';
import 'package:schedu/model/course.dart';
import 'package:schedu/repository/course_repository.dart';
import 'package:schedu/service/openai_dart_impl.dart';
import 'package:schedu/service/schedu_ai_service.dart';
import 'jw_import_config_side_effect.dart';
import 'jw_import_webview_event.dart';
import 'jw_import_webview_state.dart';
import 'jw_import_webview_side_effect.dart';

/// JwImportWebview BLoC
class JwImportWebviewBloc
    extends Bloc<JwImportWebviewEvent, JwImportWebviewState> {
  final CourseRepository _courseRepository;

  /// 副作用事件流
  final _sideEffectController =
      StreamController<JwImportWebviewSideEffect>.broadcast();
  Stream<JwImportWebviewSideEffect> get sideEffects =>
      _sideEffectController.stream;

  JwImportWebviewBloc(this._courseRepository)
    : super(const JwImportWebviewState()) {
    on<InitializeWebView>(_onInitializeWebView);
    on<PageStarted>(_onPageStarted);
    on<PageProgressUpdated>(_onPageProgressUpdated);
    on<PageFinished>(_onPageFinished);
    on<PageLoadError>(_onPageLoadError);
    on<ToggleDesktopMode>(_onToggleDesktopMode);
    on<ParseAndImportCourses>(_onParseAndImportCourses);
    on<ConfirmImportCourses>(_onConfirmImportCourses);
    on<CancelImport>(_onCancelImport);
  }

  @override
  Future<void> close() {
    _sideEffectController.close();
    return super.close();
  }

  void _emitSideEffect(JwImportWebviewSideEffect effect) {
    _sideEffectController.add(effect);
  }

  /// 初始化WebView
  void _onInitializeWebView(
    InitializeWebView event,
    Emitter<JwImportWebviewState> emit,
  ) {
    if (event.arguments == null) {
      emit(
        state.copyWith(
          hasError: true,
          errorMessage: '未提供必要的参数，请返回配置页面进行设置',
          isLoading: false,
        ),
      );
      return;
    }

    emit(state.copyWith(arguments: event.arguments, isLoading: true));
  }

  /// 页面开始加载
  void _onPageStarted(PageStarted event, Emitter<JwImportWebviewState> emit) {
    emit(state.copyWith(isLoading: true, hasError: false));
  }

  /// 页面加载进度更新
  void _onPageProgressUpdated(
    PageProgressUpdated event,
    Emitter<JwImportWebviewState> emit,
  ) {
    emit(state.copyWith(loadingProgress: event.progress));
  }

  /// 页面加载完成
  void _onPageFinished(PageFinished event, Emitter<JwImportWebviewState> emit) {
    emit(
      state.copyWith(
        isLoading: false,
        pageTitle: (event.title?.isNotEmpty == true)
            ? event.title
            : state.pageTitle,
      ),
    );
  }

  /// 页面加载错误
  void _onPageLoadError(
    PageLoadError event,
    Emitter<JwImportWebviewState> emit,
  ) {
    // emit(state.copyWith(
    //   hasError: true,
    //   errorMessage: event.description,
    //   isLoading: false,
    // ));
  }

  /// 切换桌面模式
  void _onToggleDesktopMode(
    ToggleDesktopMode event,
    Emitter<JwImportWebviewState> emit,
  ) {
    emit(state.copyWith(isDesktopMode: event.isDesktopMode));
  }

  /// 解析并导入课程
  Future<void> _onParseAndImportCourses(
    ParseAndImportCourses event,
    Emitter<JwImportWebviewState> emit,
  ) async {
    final args = state.arguments;
    if (args == null) {
      _emitSideEffect(const ShowSnackBarMessage('配置参数丢失', isError: true));
      return;
    }

    // 判断导入模式
    if (args is SystemServiceWebviewArguments) {
      // 使用系统免费解析服务
      await _parseWithSystemService(event, emit);
    } else if (args is AiImportWebviewArguments) {
      // 使用用户配置的AI服务
      await _parseWithCustomAIService(args, event, emit);
    } else if (args is JsImportWebviewArguments) {
      // 使用 JS 脚本的解析结果
      await _parseWithJsScriptResult(event.data, emit);
    } else {
      _emitSideEffect(const ShowSnackBarMessage('无法识别的导入模式', isError: true));
    }
  }

  /// 处理 JS 脚本返回的课程数据
  Future<void> _parseWithJsScriptResult(
    dynamic data,
    Emitter<JwImportWebviewState> emit,
  ) async {
    emit(
      state.copyWith(
        isParsing: true,
        parsingStatus: '正在解析脚本返回的课程数据...',
        aiResponseLength: 0,
        clearParseServiceInfo: true,
      ),
    );

    try {
      dynamic result = data;
      if (result is String) {
        result = jsonDecode(result);
      }
      if (result is List) {
        result = <String, dynamic>{'success': true, 'courses': result};
      }
      if (result is! Map) {
        throw Exception('脚本返回值不是有效的对象');
      }

      if (result['success'] == false) {
        final error = result['error'] ?? result['message'] ?? '脚本执行失败';
        throw Exception(error);
      }

      dynamic coursesData = result['courses'];
      if (coursesData is String) {
        coursesData = jsonDecode(coursesData);
      }
      if (coursesData is! List) {
        throw Exception('脚本未返回 courses 课程数组');
      }

      final courses = _parseCoursesFromJson(coursesData);

      if (courses.isEmpty) {
        emit(
          state.copyWith(
            isParsing: false,
            clearParsingStatus: true,
            aiResponseLength: 0,
            clearParseServiceInfo: true,
          ),
        );
        _emitSideEffect(
          const ShowSnackBarMessage('脚本未返回有效的课程数据', isError: true),
        );
        return;
      }

      emit(
        state.copyWith(
          isParsing: false,
          parsedCourses: courses,
          clearParsingStatus: true,
          aiResponseLength: 0,
          clearParseServiceInfo: true,
        ),
      );
      _emitSideEffect(ShowImportConfirmDialog(courses.length));
    } catch (e) {
      emit(
        state.copyWith(
          isParsing: false,
          clearParsingStatus: true,
          aiResponseLength: 0,
          clearParseServiceInfo: true,
        ),
      );
      _emitSideEffect(ShowSnackBarMessage('脚本解析失败: $e', isError: true));
    }
  }

  /// 使用系统免费解析服务
  Future<void> _parseWithSystemService(
    ParseAndImportCourses event,
    Emitter<JwImportWebviewState> emit,
  ) async {
    emit(
      state.copyWith(
        isParsing: true,
        parsingStatus: '正在获取页面内容...',
        aiResponseLength: 0,
        clearParseServiceInfo: true,
      ),
    );

    try {
      emit(state.copyWith(parsingStatus: '正在调用系统解析服务...'));

      String htmlContent = event.data['html'] as String;
      String rawText = event.data['text'] as String;

      // 创建系统服务实例
      final schedUService = SchedUAIService();

      // 使用流式API接收数据
      String fullResponse = '';
      await for (final streamEvent in schedUService.parseStream(
        html: htmlContent,
        rawText: rawText,
      )) {
        if (streamEvent is SchedUStreamStartEvent) {
          emit(
            state.copyWith(
              parsingStatus: streamEvent.message,
              parseProvider: streamEvent.provider,
              parseModelName: streamEvent.modelName,
            ),
          );
        } else if (streamEvent is SchedUStreamProgressEvent) {
          emit(
            state.copyWith(
              parsingStatus: '正在接收解析结果...',
              aiResponseLength: streamEvent.length,
            ),
          );
        } else if (streamEvent is SchedUStreamCompleteEvent) {
          if (streamEvent.success && streamEvent.content != null) {
            fullResponse = streamEvent.content!;
          } else {
            throw Exception(streamEvent.message ?? '解析失败');
          }
        } else if (streamEvent is SchedUStreamErrorEvent) {
          throw Exception(streamEvent.message);
        }
      }

      emit(state.copyWith(parsingStatus: '正在解析返回结果...'));

      // 解析返回的JSON
      final courses = _parseCoursesFromResponse(fullResponse);

      if (courses.isEmpty) {
        emit(
          state.copyWith(
            isParsing: false,
            clearParsingStatus: true,
            aiResponseLength: 0,
            clearParseServiceInfo: true,
          ),
        );
        _emitSideEffect(
          const ShowSnackBarMessage('未能从页面中解析出课程数据', isError: true),
        );
        return;
      }

      // 保存解析结果并显示确认对话框
      emit(
        state.copyWith(
          isParsing: false,
          parsedCourses: courses,
          clearParsingStatus: true,
          aiResponseLength: 0,
        ),
      );
      _emitSideEffect(ShowImportConfirmDialog(courses.length));
    } catch (e) {
      emit(
        state.copyWith(
          isParsing: false,
          clearParsingStatus: true,
          aiResponseLength: 0,
          clearParseServiceInfo: true,
        ),
      );
      _emitSideEffect(ShowSnackBarMessage('解析失败: $e', isError: true));
    }
  }

  /// 使用用户配置的AI服务
  Future<void> _parseWithCustomAIService(
    AiImportWebviewArguments aiArgs,
    ParseAndImportCourses event,
    Emitter<JwImportWebviewState> emit,
  ) async {
    emit(
      state.copyWith(
        isParsing: true,
        parsingStatus: '正在获取页面内容...',
        aiResponseLength: 0,
      ),
    );

    try {
      // 加载系统提示词
      final systemPrompt = await rootBundle.loadString(Assets.prompt);

      emit(state.copyWith(parsingStatus: '正在调用AI解析课程表...'));

      String htmlContent = event.data['html'] as String;
      String rawText = event.data['text'] as String;
      var prompt =
          '```html\n$htmlContent\n```\n'
          '\n```raw-text\n$rawText\n```';

      // 如果设置了最大文本长度，进行截断
      if (aiArgs.maxTextLength > 0 && prompt.length > aiArgs.maxTextLength) {
        prompt = prompt.substring(0, aiArgs.maxTextLength);
      }

      // 创建AI服务
      final aiService = OpenaiDartImpl(
        apiKey: aiArgs.apiKey,
        baseUrl: aiArgs.baseUrl.isNotEmpty ? aiArgs.baseUrl : null,
      );

      // 发送请求
      final request = AIChatRequest(
        model: aiArgs.aiModel,
        systemPrompt: systemPrompt,
        prompt: prompt,
      );

      // 使用流式API接收数据
      String fullResponse = '';
      await for (final chunk in aiService.chatStream(request: request)) {
        fullResponse += chunk;

        // 实时更新UI显示已接收的内容长度
        emit(
          state.copyWith(
            parsingStatus: '正在接收AI返回内容...',
            aiResponseLength: fullResponse.length,
          ),
        );
      }

      emit(state.copyWith(parsingStatus: '正在解析AI返回结果...'));

      // 解析AI返回的JSON
      final courses = _parseCoursesFromResponse(fullResponse);

      if (courses.isEmpty) {
        emit(
          state.copyWith(
            isParsing: false,
            clearParsingStatus: true,
            aiResponseLength: 0,
          ),
        );
        _emitSideEffect(
          const ShowSnackBarMessage('未能从页面中解析出课程数据', isError: true),
        );
        return;
      }

      // 保存解析结果并显示确认对话框
      emit(
        state.copyWith(
          isParsing: false,
          parsedCourses: courses,
          clearParsingStatus: true,
          aiResponseLength: 0,
        ),
      );
      _emitSideEffect(ShowImportConfirmDialog(courses.length));
    } catch (e) {
      emit(
        state.copyWith(
          isParsing: false,
          clearParsingStatus: true,
          aiResponseLength: 0,
        ),
      );
      _emitSideEffect(ShowSnackBarMessage('解析失败: $e', isError: true));
    }
  }

  /// 从AI响应中解析课程列表
  List<Course> _parseCoursesFromResponse(String response) {
    try {
      // 尝试清理响应文本（移除可能的markdown标记）
      String cleanedResponse = response.trim();

      // 移除可能的markdown代码块标记
      if (cleanedResponse.startsWith('```json')) {
        cleanedResponse = cleanedResponse.substring(7);
      } else if (cleanedResponse.startsWith('```')) {
        cleanedResponse = cleanedResponse.substring(3);
      }
      if (cleanedResponse.endsWith('```')) {
        cleanedResponse = cleanedResponse.substring(
          0,
          cleanedResponse.length - 3,
        );
      }
      cleanedResponse = cleanedResponse.trim();

      // 解析JSON
      final dynamic jsonData = jsonDecode(cleanedResponse);
      return _parseCoursesFromJson(jsonData);
    } catch (e) {
      return [];
    }
  }

  /// 从 JSON 数组解析课程列表（同时兼容数字被序列化为字符串的情况）
  List<Course> _parseCoursesFromJson(dynamic jsonData) {
    if (jsonData is! List) {
      return [];
    }

    final courses = <Course>[];
    for (final item in jsonData) {
      final data = _coerceCourseMap(item);
      if (data == null) continue;
      try {
        courses.add(Course.fromJson(data));
      } catch (e) {
        // 跳过无法解析的单个课程
        continue;
      }
    }
    return courses;
  }

  /// 规范化课程 JSON，容忍数字/数字数组以字符串形式返回
  Map<String, dynamic>? _coerceCourseMap(dynamic item) {
    if (item is! Map) return null;

    final data = Map<String, dynamic>.from(item);
    data['name'] = data['name']?.toString() ?? '';
    data['position'] = data['position']?.toString() ?? '';
    data['teacher'] = data['teacher']?.toString() ?? '';
    data['day'] = _toInt(data['day']);
    data['weeks'] = _toIntList(data['weeks']);
    data['sections'] = _toIntList(data['sections']);

    return _validateCourseData(data) ? data : null;
  }

  /// 将动态值转换为整数
  int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }

  /// 将动态值转换为整数数组，支持 "1-16"、"1,2,3" 等常见写法
  List<int> _toIntList(dynamic value) {
    final result = <int>[];

    void addToken(String token) {
      var text = token.trim();
      if (text.isEmpty) return;
      text = text
          .replaceAll('第', '')
          .replaceAll('周', '')
          .replaceAll('节', '')
          .trim();
      if (text.isEmpty) return;

      final rangeMatch = RegExp(
        r'^(\d{1,2})\s*[-~－至到]\s*(\d{1,2})$',
      ).firstMatch(text);
      if (rangeMatch != null) {
        final start = int.parse(rangeMatch.group(1)!);
        final end = int.parse(rangeMatch.group(2)!);
        if (start <= end && end - start <= 60) {
          for (var i = start; i <= end; i++) {
            result.add(i);
          }
        }
        return;
      }

      final number = int.tryParse(text);
      if (number != null) result.add(number);
    }

    if (value is List) {
      for (final item in value) {
        if (item is String) {
          addToken(item);
        } else {
          final number = _toInt(item);
          if (number != null) result.add(number);
        }
      }
    } else if (value is String) {
      final trimmed = value.trim();
      if (trimmed.startsWith('[')) {
        try {
          return _toIntList(jsonDecode(trimmed));
        } catch (_) {
          // 忽略解析错误，继续按分隔符处理
        }
      }
      final tokens = trimmed.split(RegExp(r'[,，、;；\s]+'));
      for (final token in tokens) {
        addToken(token);
      }
    } else {
      final number = _toInt(value);
      if (number != null) result.add(number);
    }

    return result;
  }

  /// 验证课程数据格式
  bool _validateCourseData(Map<String, dynamic> data) {
    final requiredFields = [
      'name',
      'position',
      'teacher',
      'weeks',
      'day',
      'sections',
    ];
    for (String field in requiredFields) {
      if (!data.containsKey(field)) {
        return false;
      }
    }

    // 验证数据类型
    try {
      if (data['name'] is! String ||
          data['position'] is! String ||
          data['teacher'] is! String) {
        return false;
      }

      final day = data['day'];
      if (day is! int || day < 1 || day > 7) {
        return false;
      }

      final weeks = data['weeks'];
      if (weeks is! List || weeks.isEmpty) {
        return false;
      }
      for (var week in weeks) {
        if (week is! int || week < 1) {
          return false;
        }
      }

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

  /// 确认导入课程
  Future<void> _onConfirmImportCourses(
    ConfirmImportCourses event,
    Emitter<JwImportWebviewState> emit,
  ) async {
    final courses = state.parsedCourses;
    if (courses == null || courses.isEmpty) {
      _emitSideEffect(const ShowSnackBarMessage('没有可导入的课程数据', isError: true));
      return;
    }

    emit(state.copyWith(isImporting: true));

    try {
      // 转换为JSON格式并导入
      final jsonData = courses.map((c) => c.toJson()).toList();
      await _courseRepository.importCoursesFromJson(jsonData);

      emit(state.copyWith(isImporting: false, clearParsedCourses: true));

      _emitSideEffect(ImportSuccessNavigateBack(courses.length));
    } catch (e) {
      emit(state.copyWith(isImporting: false));
      _emitSideEffect(ShowSnackBarMessage('导入失败: $e', isError: true));
    }
  }

  /// 取消导入
  void _onCancelImport(CancelImport event, Emitter<JwImportWebviewState> emit) {
    emit(state.copyWith(clearParsedCourses: true));
    _emitSideEffect(const HideImportConfirmDialog());
  }
}

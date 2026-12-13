import 'package:equatable/equatable.dart';
import '../../model/ai_chat.dart';
import '../../model/ai_service_provider.dart';
import '../../model/js_import_script.dart';
import '../../service/js_script_service.dart';

/// JW导入配置状态基类
abstract class JwImportConfigState extends Equatable {
  const JwImportConfigState();

  @override
  List<Object?> get props => [];
}

/// 初始状态
class JwImportConfigInitial extends JwImportConfigState {
  const JwImportConfigInitial();
}

/// 加载中状态
class JwImportConfigLoading extends JwImportConfigState {
  const JwImportConfigLoading();
}

/// 已加载状态
class JwImportConfigLoaded extends JwImportConfigState {
  final String jwUrl;
  final String importMode;
  final List<AiServiceProvider> aiProviders;
  final int selectedProviderIndex;
  final String apiUrl;
  final String apiKey;
  final String aiModel;
  final bool useCustomModel;
  final int maxTextLength;
  final List<AIModelInfo> availableModels;
  final bool isLoadingModels;
  final bool isTestingService;

  /// JS 脚本来源 (repo / url / manual)
  final String jsScriptSource;

  /// 脚本仓库来源 (official / mirror / custom)
  final String jsScriptRepositorySource;

  /// 自定义脚本仓库地址；使用默认仓库时仅用于保留用户输入
  final String jsScriptRepositoryUrl;

  /// 仓库中的脚本列表
  final List<JsImportScript> jsScripts;

  /// 选中的仓库脚本 ID
  final String selectedJsScriptId;

  /// 选中的仓库脚本名称
  final String selectedJsScriptName;

  /// 选中的仓库脚本入口函数
  final String selectedJsScriptEntry;

  /// 用户输入的脚本 URL
  final String jsScriptUrl;

  /// 从仓库下载的脚本内容
  final String jsRepoScriptContent;

  /// 从 URL 下载的脚本内容
  final String jsUrlScriptContent;

  /// 手动输入的脚本内容
  final String jsManualScriptContent;

  /// 是否正在加载脚本列表
  final bool isLoadingJsScripts;

  /// 脚本列表加载错误
  final String? jsScriptsError;

  /// 是否正在下载脚本
  final bool isLoadingJsScript;

  /// 脚本下载错误
  final String? jsScriptError;

  const JwImportConfigLoaded({
    required this.jwUrl,
    required this.importMode,
    required this.aiProviders,
    required this.selectedProviderIndex,
    required this.apiUrl,
    required this.apiKey,
    required this.aiModel,
    required this.useCustomModel,
    required this.maxTextLength,
    this.availableModels = const [],
    this.isLoadingModels = false,
    this.isTestingService = false,
    this.jsScriptSource = 'repo',
    this.jsScriptRepositorySource = 'mirror',
    this.jsScriptRepositoryUrl = '',
    this.jsScripts = const [],
    this.selectedJsScriptId = '',
    this.selectedJsScriptName = '',
    this.selectedJsScriptEntry = 'parseSchedule',
    this.jsScriptUrl = '',
    this.jsRepoScriptContent = '',
    this.jsUrlScriptContent = '',
    this.jsManualScriptContent = '',
    this.isLoadingJsScripts = false,
    this.jsScriptsError,
    this.isLoadingJsScript = false,
    this.jsScriptError,
  });

  /// 系统免费服务的标识名称
  static const String systemFreeServiceName = '系统免费解析服务';

  /// 获取当前选中的服务提供商
  AiServiceProvider? get selectedProvider {
    if (selectedProviderIndex >= 0 &&
        selectedProviderIndex < aiProviders.length) {
      return aiProviders[selectedProviderIndex];
    }
    return null;
  }

  /// 是否使用系统免费解析服务
  bool get isSystemFreeService {
    return selectedProvider?.name == systemFreeServiceName;
  }

  /// 是否使用自定义服务商
  bool get isCustomProvider {
    return selectedProvider?.name == '自定义' || selectedProviderIndex == -1;
  }

  /// 是否处于 JS 脚本导入模式
  bool get isJsMode => importMode == 'js';

  /// JS 脚本来源类型
  JsScriptSourceType get jsScriptSourceType =>
      JsScriptSourceType.fromValue(jsScriptSource);

  /// 脚本仓库来源类型
  JsScriptRepositorySource get jsRepositorySourceType =>
      JsScriptRepositorySource.fromValue(jsScriptRepositorySource);

  /// 是否使用自定义脚本仓库
  bool get isCustomJsRepository =>
      jsRepositorySourceType == JsScriptRepositorySource.custom;

  /// 默认仓库是否优先使用 jsDelivr 镜像
  bool get preferJsRepositoryMirror =>
      jsRepositorySourceType == JsScriptRepositorySource.officialMirror;

  /// 当前实际使用的脚本仓库地址
  String get effectiveJsScriptRepositoryUrl {
    if (isCustomJsRepository) {
      return jsScriptRepositoryUrl.trim();
    }
    return JsScriptService.defaultRepositoryUrl;
  }

  /// 当前选中的仓库脚本
  JsImportScript? get selectedJsScript {
    if (selectedJsScriptId.isEmpty) return null;
    for (final script in jsScripts) {
      if (script.id == selectedJsScriptId) return script;
    }
    return null;
  }

  /// 当前生效的脚本内容
  String get activeJsScriptContent {
    switch (jsScriptSourceType) {
      case JsScriptSourceType.repository:
        return jsRepoScriptContent;
      case JsScriptSourceType.url:
        return jsUrlScriptContent;
      case JsScriptSourceType.manual:
        return jsManualScriptContent;
    }
  }

  /// 当前生效的脚本名称
  String get activeJsScriptName {
    switch (jsScriptSourceType) {
      case JsScriptSourceType.repository:
        if (selectedJsScriptName.isNotEmpty) return selectedJsScriptName;
        return selectedJsScript?.name ?? '';
      case JsScriptSourceType.url:
        final uri = Uri.tryParse(jsScriptUrl);
        if (uri == null) return 'URL 脚本';
        final segments = uri.pathSegments;
        if (segments.isNotEmpty) return segments.last;
        return uri.host.isNotEmpty ? uri.host : 'URL 脚本';
      case JsScriptSourceType.manual:
        return '手动输入脚本';
    }
  }

  /// 当前生效的脚本入口函数
  String get activeJsScriptEntry {
    if (jsScriptSourceType == JsScriptSourceType.repository &&
        selectedJsScriptEntry.isNotEmpty) {
      return selectedJsScriptEntry;
    }
    return 'parseSchedule';
  }

  /// 是否已准备好可执行的脚本
  bool get hasActiveJsScript => activeJsScriptContent.trim().isNotEmpty;

  JwImportConfigLoaded copyWith({
    String? jwUrl,
    String? importMode,
    List<AiServiceProvider>? aiProviders,
    int? selectedProviderIndex,
    String? apiUrl,
    String? apiKey,
    String? aiModel,
    bool? useCustomModel,
    int? maxTextLength,
    List<AIModelInfo>? availableModels,
    bool? isLoadingModels,
    bool? isTestingService,
    String? jsScriptSource,
    String? jsScriptRepositorySource,
    String? jsScriptRepositoryUrl,
    List<JsImportScript>? jsScripts,
    String? selectedJsScriptId,
    String? selectedJsScriptName,
    String? selectedJsScriptEntry,
    String? jsScriptUrl,
    String? jsRepoScriptContent,
    String? jsUrlScriptContent,
    String? jsManualScriptContent,
    bool? isLoadingJsScripts,
    String? jsScriptsError,
    bool clearJsScriptsError = false,
    bool? isLoadingJsScript,
    String? jsScriptError,
    bool clearJsScriptError = false,
  }) {
    return JwImportConfigLoaded(
      jwUrl: jwUrl ?? this.jwUrl,
      importMode: importMode ?? this.importMode,
      aiProviders: aiProviders ?? this.aiProviders,
      selectedProviderIndex:
          selectedProviderIndex ?? this.selectedProviderIndex,
      apiUrl: apiUrl ?? this.apiUrl,
      apiKey: apiKey ?? this.apiKey,
      aiModel: aiModel ?? this.aiModel,
      useCustomModel: useCustomModel ?? this.useCustomModel,
      maxTextLength: maxTextLength ?? this.maxTextLength,
      availableModels: availableModels ?? this.availableModels,
      isLoadingModels: isLoadingModels ?? this.isLoadingModels,
      isTestingService: isTestingService ?? this.isTestingService,
      jsScriptSource: jsScriptSource ?? this.jsScriptSource,
      jsScriptRepositorySource:
          jsScriptRepositorySource ?? this.jsScriptRepositorySource,
      jsScriptRepositoryUrl:
          jsScriptRepositoryUrl ?? this.jsScriptRepositoryUrl,
      jsScripts: jsScripts ?? this.jsScripts,
      selectedJsScriptId: selectedJsScriptId ?? this.selectedJsScriptId,
      selectedJsScriptName: selectedJsScriptName ?? this.selectedJsScriptName,
      selectedJsScriptEntry:
          selectedJsScriptEntry ?? this.selectedJsScriptEntry,
      jsScriptUrl: jsScriptUrl ?? this.jsScriptUrl,
      jsRepoScriptContent: jsRepoScriptContent ?? this.jsRepoScriptContent,
      jsUrlScriptContent: jsUrlScriptContent ?? this.jsUrlScriptContent,
      jsManualScriptContent:
          jsManualScriptContent ?? this.jsManualScriptContent,
      isLoadingJsScripts: isLoadingJsScripts ?? this.isLoadingJsScripts,
      jsScriptsError: clearJsScriptsError
          ? null
          : (jsScriptsError ?? this.jsScriptsError),
      isLoadingJsScript: isLoadingJsScript ?? this.isLoadingJsScript,
      jsScriptError: clearJsScriptError
          ? null
          : (jsScriptError ?? this.jsScriptError),
    );
  }

  @override
  List<Object?> get props => [
    jwUrl,
    importMode,
    aiProviders,
    selectedProviderIndex,
    apiUrl,
    apiKey,
    aiModel,
    useCustomModel,
    maxTextLength,
    availableModels,
    isLoadingModels,
    isTestingService,
    jsScriptSource,
    jsScriptRepositorySource,
    jsScriptRepositoryUrl,
    jsScripts,
    selectedJsScriptId,
    selectedJsScriptName,
    selectedJsScriptEntry,
    jsScriptUrl,
    jsRepoScriptContent,
    jsUrlScriptContent,
    jsManualScriptContent,
    isLoadingJsScripts,
    jsScriptsError,
    isLoadingJsScript,
    jsScriptError,
  ];
}

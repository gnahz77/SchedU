import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../model/ai_chat.dart';
import '../../model/ai_service_provider.dart';
import '../../model/js_import_script.dart';
import '../../repository/jw_import_settings.dart';
import '../../service/js_script_service.dart';
import '../../service/openai_dart_impl.dart';
import '../../service/schedu_ai_service.dart';
import 'jw_import_config_event.dart';
import 'jw_import_config_side_effect.dart';
import 'jw_import_config_state.dart';

/// 测试服务的提示词
const String defaultTestSystemPrompt =
    "This is a test message. Just reply ‘ok’—no need to explain.";
const String defaultTestUserPrompt = "All you have to do is reply ok";

/// JW导入配置BLoC
class JwImportConfigBloc
    extends Bloc<JwImportConfigEvent, JwImportConfigState> {
  // SideEffect Stream Controller
  final _sideEffectController =
      StreamController<JwImportConfigSideEffect>.broadcast();
  Stream<JwImportConfigSideEffect> get sideEffectStream =>
      _sideEffectController.stream;

  final JsScriptService _jsScriptService;

  /// 防止过期的脚本列表请求覆盖新结果
  int _jsIndexRequestId = 0;

  /// 防止过期的脚本内容请求覆盖新结果
  int _jsContentRequestId = 0;

  JwImportConfigBloc({JsScriptService? jsScriptService})
    : _jsScriptService = jsScriptService ?? JsScriptService(),
      super(const JwImportConfigInitial()) {
    on<LoadConfigEvent>(_onLoadConfig);
    on<LoadAiProvidersEvent>(_onLoadAiProviders);
    on<LoadAiModelsEvent>(_onLoadAiModels);
    on<UpdateJwUrlEvent>(_onUpdateJwUrl);
    on<UpdateImportModeEvent>(_onUpdateImportMode);
    on<UpdateAiProviderEvent>(_onUpdateAiProvider);
    on<UpdateCustomApiUrlEvent>(_onUpdateCustomApiUrl);
    on<UpdateApiKeyEvent>(_onUpdateApiKey);
    on<UpdateAiModelEvent>(_onUpdateAiModel);
    on<UpdateUseCustomModelEvent>(_onUpdateUseCustomModel);
    on<UpdateMaxTextLengthEvent>(_onUpdateMaxTextLength);
    on<SaveConfigEvent>(_onSaveConfig);
    on<TestAiServiceEvent>(_onTestAiService);
    on<LoadJsScriptsEvent>(_onLoadJsScripts);
    on<UpdateJsScriptSourceEvent>(_onUpdateJsScriptSource);
    on<ApplyJsScriptRepositorySettingsEvent>(
      _onApplyJsScriptRepositorySettings,
    );
    on<SelectJsScriptEvent>(_onSelectJsScript);
    on<UpdateJsScriptUrlEvent>(_onUpdateJsScriptUrl);
    on<DownloadJsScriptFromUrlEvent>(_onDownloadJsScriptFromUrl);
    on<UpdateManualJsScriptContentEvent>(_onUpdateManualJsScriptContent);
  }

  @override
  Future<void> close() {
    _sideEffectController.close();
    return super.close();
  }

  /// 发送SideEffect事件
  void _emitSideEffect(JwImportConfigSideEffect effect) {
    if (!_sideEffectController.isClosed) {
      _sideEffectController.add(effect);
    }
  }

  Future<void> _onLoadConfig(
    LoadConfigEvent event,
    Emitter<JwImportConfigState> emit,
  ) async {
    emit(const JwImportConfigLoading());
    try {
      // 加载AI服务提供商
      final loadedProviders = await AiServiceProvider.loadProviders();

      // 在首位添加系统免费解析服务
      final systemFreeService = AiServiceProvider(
        name: JwImportConfigLoaded.systemFreeServiceName,
        baseUrl: '', // 系统服务使用默认地址
        defaultModel: '',
        icon: '',
      );
      final aiProviders = [systemFreeService, ...loadedProviders];

      // 加载保存的配置
      final jwUrl = await JwImportSettings.getJwUrl();
      final importMode = await JwImportSettings.getImportMode();
      final aiProvider = await JwImportSettings.getAiProvider();
      final apiUrl = await JwImportSettings.getCustomApiUrl();
      final apiKey = await JwImportSettings.getApiKey();
      final aiModel = await JwImportSettings.getAiModel();
      final useCustomModel = await JwImportSettings.getUseCustomModel();
      final maxTextLength = await JwImportSettings.getMaxTextLength();

      // 加载 JS 脚本配置
      final jsScriptSource = await JwImportSettings.getJsScriptSource();
      final savedRepoSource =
          await JwImportSettings.getJsScriptRepositorySource();
      final savedRepoUrl = await JwImportSettings.getJsScriptRepositoryUrl();
      final jsScriptRepositorySource = _resolveRepositorySource(
        savedRepoSource,
        savedRepoUrl,
      );
      final selectedJsScriptId = await JwImportSettings.getJsScriptSelectedId();
      final selectedJsScriptName =
          await JwImportSettings.getJsScriptSelectedName();
      final selectedJsScriptEntry =
          await JwImportSettings.getJsScriptSelectedEntry();
      final jsScriptUrl = await JwImportSettings.getJsScriptUrl();
      final jsRepoScriptContent =
          await JwImportSettings.getJsScriptRepoContent();
      final jsUrlScriptContent = await JwImportSettings.getJsScriptUrlContent();
      final jsManualScriptContent =
          await JwImportSettings.getJsScriptManualContent();
      final jsScripts = await _loadCachedScripts();

      // 查找选中的服务提供商索引
      int selectedProviderIndex = aiProviders.indexWhere(
        (provider) => provider.name == aiProvider,
      );

      // 如果没找到匹配的,使用第一个
      if (selectedProviderIndex == -1 && aiProviders.isNotEmpty) {
        selectedProviderIndex = 0;
      }

      emit(
        JwImportConfigLoaded(
          jwUrl: jwUrl,
          importMode: importMode,
          aiProviders: aiProviders,
          selectedProviderIndex: selectedProviderIndex,
          apiUrl: apiUrl,
          apiKey: apiKey,
          aiModel: aiModel,
          useCustomModel: useCustomModel,
          maxTextLength: maxTextLength,
          jsScriptSource: jsScriptSource,
          jsScriptRepositorySource: jsScriptRepositorySource.value,
          jsScriptRepositoryUrl: savedRepoUrl.trim(),
          jsScripts: jsScripts,
          selectedJsScriptId: selectedJsScriptId,
          selectedJsScriptName: selectedJsScriptName,
          selectedJsScriptEntry: selectedJsScriptEntry,
          jsScriptUrl: jsScriptUrl,
          jsRepoScriptContent: jsRepoScriptContent,
          jsUrlScriptContent: jsUrlScriptContent,
          jsManualScriptContent: jsManualScriptContent,
        ),
      );
    } catch (e) {
      _emitSideEffect(ShowErrorMessage('加载配置失败: $e'));
      emit(const JwImportConfigInitial());
    }
  }

  /// 解析仓库来源，并兼容旧版本只保存了仓库地址的情况
  JsScriptRepositorySource _resolveRepositorySource(
    String savedSource,
    String savedUrl,
  ) {
    final parsed = JsScriptRepositorySource.tryParse(savedSource);
    if (parsed != null) return parsed;

    final url = savedUrl.trim();
    if (url.isEmpty || url == JsScriptService.defaultRepositoryUrl) {
      return JsScriptRepositorySource.officialMirror;
    }
    return JsScriptRepositorySource.custom;
  }

  /// 从本地缓存加载脚本列表
  Future<List<JsImportScript>> _loadCachedScripts() async {
    final cache = await JwImportSettings.getJsScriptIndexCache();
    if (cache.trim().isEmpty) return const [];
    try {
      return JsScriptRepositoryIndex.fromJson(jsonDecode(cache)).scripts;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _onLoadAiProviders(
    LoadAiProvidersEvent event,
    Emitter<JwImportConfigState> emit,
  ) async {
    if (state is! JwImportConfigLoaded) return;

    try {
      final loadedProviders = await AiServiceProvider.loadProviders();
      // 在首位添加系统免费解析服务
      final systemFreeService = AiServiceProvider(
        name: JwImportConfigLoaded.systemFreeServiceName,
        baseUrl: '',
        defaultModel: '',
        icon: '',
      );
      final aiProviders = [systemFreeService, ...loadedProviders];
      emit((state as JwImportConfigLoaded).copyWith(aiProviders: aiProviders));
    } catch (e) {
      _emitSideEffect(ShowErrorMessage('加载AI服务提供商失败: $e'));
    }
  }

  Future<void> _onLoadAiModels(
    LoadAiModelsEvent event,
    Emitter<JwImportConfigState> emit,
  ) async {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;
    if (currentState.apiKey.isEmpty) {
      _emitSideEffect(const ShowErrorMessage('请先输入API Key'));
      return;
    }

    // 设置加载状态
    emit(currentState.copyWith(isLoadingModels: true));

    try {
      // 创建AI服务实例
      final aiService = OpenaiDartImpl(
        apiKey: currentState.apiKey,
        baseUrl: currentState.apiUrl.isEmpty
            ? currentState.selectedProvider!.baseUrl
            : currentState.apiUrl,
      );

      // 获取可用模型列表
      final models = await aiService.listModels();

      emit(
        currentState.copyWith(availableModels: models, isLoadingModels: false),
      );

      // 发送成功的SideEffect
      _emitSideEffect(ModelsLoadedSuccess(models.length));
    } catch (e) {
      emit(currentState.copyWith(isLoadingModels: false));
      _emitSideEffect(ShowErrorMessage('获取模型列表失败: $e'));
    }
  }

  void _onUpdateJwUrl(
    UpdateJwUrlEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is JwImportConfigLoaded) {
      emit((state as JwImportConfigLoaded).copyWith(jwUrl: event.jwUrl));
    }
  }

  void _onUpdateImportMode(
    UpdateImportModeEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;
    emit(currentState.copyWith(importMode: event.importMode));

    // 首次切换到 JS 模式时自动加载脚本仓库
    if (event.importMode == 'js' &&
        currentState.jsScripts.isEmpty &&
        !currentState.isLoadingJsScripts) {
      add(const LoadJsScriptsEvent());
    }
  }

  void _onUpdateAiProvider(
    UpdateAiProviderEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is JwImportConfigLoaded) {
      final currentState = state as JwImportConfigLoaded;
      final provider = currentState.aiProviders[event.providerIndex];

      emit(
        currentState.copyWith(
          selectedProviderIndex: event.providerIndex,
          aiModel: provider.defaultModel,
          availableModels: [], // 清空之前的模型列表
          useCustomModel: false, // 切换服务商时重置自定义模型模式
        ),
      );
    }
  }

  void _onUpdateCustomApiUrl(
    UpdateCustomApiUrlEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is JwImportConfigLoaded) {
      emit(
        (state as JwImportConfigLoaded).copyWith(apiUrl: event.customApiUrl),
      );
    }
  }

  void _onUpdateApiKey(
    UpdateApiKeyEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is JwImportConfigLoaded) {
      emit((state as JwImportConfigLoaded).copyWith(apiKey: event.apiKey));
    }
  }

  void _onUpdateAiModel(
    UpdateAiModelEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is JwImportConfigLoaded) {
      emit((state as JwImportConfigLoaded).copyWith(aiModel: event.aiModel));
    }
  }

  void _onUpdateUseCustomModel(
    UpdateUseCustomModelEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is JwImportConfigLoaded) {
      final currentState = state as JwImportConfigLoaded;
      emit(
        currentState.copyWith(
          useCustomModel: event.useCustomModel,
          // 切换到非自定义模式时，重置为默认模型
          aiModel: event.useCustomModel
              ? currentState.aiModel
              : (currentState.availableModels.isNotEmpty
                    ? currentState.availableModels.first.id
                    : currentState.selectedProvider?.defaultModel ?? ''),
        ),
      );
    }
  }

  void _onUpdateMaxTextLength(
    UpdateMaxTextLengthEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is JwImportConfigLoaded) {
      emit(
        (state as JwImportConfigLoaded).copyWith(
          maxTextLength: event.maxTextLength,
        ),
      );
    }
  }

  /// 加载脚本仓库列表
  Future<void> _onLoadJsScripts(
    LoadJsScriptsEvent event,
    Emitter<JwImportConfigState> emit,
  ) async {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;
    if (currentState.isLoadingJsScripts) return;

    final repositoryUrl = currentState.effectiveJsScriptRepositoryUrl;
    if (repositoryUrl.isEmpty) {
      emit(
        currentState.copyWith(
          isLoadingJsScripts: false,
          jsScriptsError: '请先在仓库设置中填写自定义仓库地址',
          clearJsScriptError: true,
        ),
      );
      _emitSideEffect(const ShowErrorMessage('请先在仓库设置中填写自定义仓库地址'));
      return;
    }

    final requestId = ++_jsIndexRequestId;
    emit(
      currentState.copyWith(
        isLoadingJsScripts: true,
        clearJsScriptsError: true,
      ),
    );

    try {
      final index = await _jsScriptService.fetchIndex(
        repositoryUrl,
        preferMirror: currentState.preferJsRepositoryMirror,
      );
      if (requestId != _jsIndexRequestId || state is! JwImportConfigLoaded) {
        return;
      }

      final latest = state as JwImportConfigLoaded;
      final selected = _chooseScript(index.scripts, latest);
      final selectionChanged = selected?.id != latest.selectedJsScriptId;
      final hasCachedContent =
          !selectionChanged && latest.jsRepoScriptContent.trim().isNotEmpty;

      // 选择发生变化时，使仍在进行的旧脚本下载请求失效
      if (selectionChanged) {
        _jsContentRequestId++;
      }

      emit(
        latest.copyWith(
          jsScripts: index.scripts,
          selectedJsScriptId: selected?.id ?? '',
          selectedJsScriptName: selected?.name ?? '',
          selectedJsScriptEntry: selected?.entry ?? 'parseSchedule',
          jsRepoScriptContent: selectionChanged ? '' : null,
          isLoadingJsScript: selectionChanged
              ? false
              : latest.isLoadingJsScript,
          isLoadingJsScripts: false,
          clearJsScriptsError: true,
        ),
      );

      // 缓存索引，离线时仍可展示脚本列表
      unawaited(
        JwImportSettings.saveJsScriptIndexCache(jsonEncode(index.toJson())),
      );

      if (selected != null &&
          !hasCachedContent &&
          (selectionChanged || !latest.isLoadingJsScript)) {
        add(SelectJsScriptEvent(selected.id));
      }
    } catch (e) {
      if (requestId != _jsIndexRequestId) return;
      final latest = state is JwImportConfigLoaded
          ? state as JwImportConfigLoaded
          : currentState;
      emit(
        latest.copyWith(
          isLoadingJsScripts: false,
          jsScriptsError: e.toString(),
        ),
      );
      _emitSideEffect(ShowErrorMessage('加载脚本仓库失败: $e'));
    }
  }

  /// 选择仓库脚本
  Future<void> _onSelectJsScript(
    SelectJsScriptEvent event,
    Emitter<JwImportConfigState> emit,
  ) async {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;
    JsImportScript? script;
    for (final item in currentState.jsScripts) {
      if (item.id == event.scriptId) {
        script = item;
        break;
      }
    }
    if (script == null) {
      _emitSideEffect(const ShowErrorMessage('未找到所选脚本，请刷新脚本列表'));
      return;
    }

    final sameSelection =
        currentState.selectedJsScriptId == script.id &&
        currentState.jsRepoScriptContent.trim().isNotEmpty;
    final requestId = ++_jsContentRequestId;

    emit(
      currentState.copyWith(
        selectedJsScriptId: script.id,
        selectedJsScriptName: script.name,
        selectedJsScriptEntry: script.entry,
        jsRepoScriptContent: sameSelection ? null : '',
        isLoadingJsScript: !sameSelection,
        clearJsScriptError: true,
      ),
    );

    if (sameSelection) return;

    try {
      final content = await _jsScriptService.fetchScriptContent(
        script,
        currentState.effectiveJsScriptRepositoryUrl,
        preferMirror: currentState.preferJsRepositoryMirror,
      );
      if (requestId != _jsContentRequestId || state is! JwImportConfigLoaded) {
        return;
      }
      emit(
        (state as JwImportConfigLoaded).copyWith(
          jsRepoScriptContent: content,
          isLoadingJsScript: false,
        ),
      );
    } catch (e) {
      if (requestId != _jsContentRequestId) return;
      final latest = state is JwImportConfigLoaded
          ? state as JwImportConfigLoaded
          : currentState;
      emit(
        latest.copyWith(isLoadingJsScript: false, jsScriptError: e.toString()),
      );
      _emitSideEffect(ShowErrorMessage('脚本下载失败: $e'));
    }
  }

  /// 根据保存的 ID / 当前教务系统域名选择脚本
  JsImportScript? _chooseScript(
    List<JsImportScript> scripts,
    JwImportConfigLoaded state,
  ) {
    if (scripts.isEmpty) return null;

    if (state.selectedJsScriptId.isNotEmpty) {
      for (final script in scripts) {
        if (script.id == state.selectedJsScriptId) return script;
      }
    }

    final host = Uri.tryParse(state.jwUrl)?.host ?? '';
    if (host.isNotEmpty) {
      for (final script in scripts) {
        if (script.matchesHost(host)) return script;
      }
    }

    return scripts.first;
  }

  void _onUpdateJsScriptSource(
    UpdateJsScriptSourceEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;
    emit(
      currentState.copyWith(
        jsScriptSource: event.source,
        clearJsScriptError: true,
      ),
    );

    if (event.source == 'repo' &&
        currentState.jsScripts.isEmpty &&
        !currentState.isLoadingJsScripts) {
      add(const LoadJsScriptsEvent());
    }
  }

  void _onApplyJsScriptRepositorySettings(
    ApplyJsScriptRepositorySettingsEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;
    final customUrl = event.url.trim();
    if (event.source == JsScriptRepositorySource.custom && customUrl.isEmpty) {
      _emitSideEffect(const ShowErrorMessage('请输入自定义脚本仓库地址'));
      return;
    }

    // 仓库设置变化后清空旧列表与旧脚本，并立即重新加载
    _jsIndexRequestId++;
    _jsContentRequestId++;
    emit(
      currentState.copyWith(
        jsScriptRepositorySource: event.source.value,
        jsScriptRepositoryUrl: customUrl,
        jsScripts: const [],
        selectedJsScriptId: '',
        selectedJsScriptName: '',
        selectedJsScriptEntry: 'parseSchedule',
        jsRepoScriptContent: '',
        isLoadingJsScripts: false,
        isLoadingJsScript: false,
        clearJsScriptsError: true,
        clearJsScriptError: true,
      ),
    );

    add(const LoadJsScriptsEvent(forceRefresh: true));
  }

  void _onUpdateJsScriptUrl(
    UpdateJsScriptUrlEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;
    final changed = event.url.trim() != currentState.jsScriptUrl;
    if (changed) {
      _jsContentRequestId++;
    }
    emit(
      currentState.copyWith(
        jsScriptUrl: event.url,
        jsUrlScriptContent: changed ? '' : null,
        isLoadingJsScript: changed ? false : currentState.isLoadingJsScript,
        clearJsScriptError: true,
      ),
    );
  }

  /// 从 URL 下载脚本
  Future<void> _onDownloadJsScriptFromUrl(
    DownloadJsScriptFromUrlEvent event,
    Emitter<JwImportConfigState> emit,
  ) async {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;
    final url = currentState.jsScriptUrl.trim();
    if (url.isEmpty) {
      emit(currentState.copyWith(jsScriptError: '请输入脚本 URL'));
      _emitSideEffect(const ShowErrorMessage('请输入脚本 URL'));
      return;
    }

    final requestId = ++_jsContentRequestId;
    emit(
      currentState.copyWith(
        isLoadingJsScript: true,
        jsUrlScriptContent: '',
        clearJsScriptError: true,
      ),
    );

    try {
      final content = await _jsScriptService.fetchScriptContentFromUrl(url);
      if (requestId != _jsContentRequestId || state is! JwImportConfigLoaded) {
        return;
      }
      emit(
        (state as JwImportConfigLoaded).copyWith(
          jsUrlScriptContent: content,
          isLoadingJsScript: false,
        ),
      );
      _emitSideEffect(ShowSuccessMessage('脚本下载成功（${content.length} 字符）'));
    } catch (e) {
      if (requestId != _jsContentRequestId) return;
      final latest = state is JwImportConfigLoaded
          ? state as JwImportConfigLoaded
          : currentState;
      emit(
        latest.copyWith(isLoadingJsScript: false, jsScriptError: e.toString()),
      );
      _emitSideEffect(ShowErrorMessage('脚本下载失败: $e'));
    }
  }

  void _onUpdateManualJsScriptContent(
    UpdateManualJsScriptContentEvent event,
    Emitter<JwImportConfigState> emit,
  ) {
    if (state is JwImportConfigLoaded) {
      emit(
        (state as JwImportConfigLoaded).copyWith(
          jsManualScriptContent: event.content,
          clearJsScriptError: true,
        ),
      );
    }
  }

  Future<void> _onSaveConfig(
    SaveConfigEvent event,
    Emitter<JwImportConfigState> emit,
  ) async {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;

    // 导航到导入页前先校验脚本是否可用
    if (event.navigateToImport &&
        currentState.importMode == 'js' &&
        !currentState.hasActiveJsScript) {
      _emitSideEffect(const ShowErrorMessage('请先选择或填写可用的 JS 脚本'));
      return;
    }

    try {
      await JwImportSettings.saveJwUrl(currentState.jwUrl);
      await JwImportSettings.saveImportMode(currentState.importMode);

      // 保存AI服务商名称
      final providerName = currentState.selectedProvider?.name ?? 'custom';
      await JwImportSettings.saveAiProvider(providerName);

      await JwImportSettings.saveCustomApiUrl(currentState.apiUrl);
      await JwImportSettings.saveApiKey(currentState.apiKey);
      await JwImportSettings.saveAiModel(currentState.aiModel);
      await JwImportSettings.saveUseCustomModel(currentState.useCustomModel);
      await JwImportSettings.saveMaxTextLength(currentState.maxTextLength);

      // 保存 JS 脚本配置
      await JwImportSettings.saveJsScriptSource(currentState.jsScriptSource);
      await JwImportSettings.saveJsScriptRepositorySource(
        currentState.jsScriptRepositorySource,
      );
      await JwImportSettings.saveJsScriptRepositoryUrl(
        currentState.jsScriptRepositoryUrl,
      );
      await JwImportSettings.saveJsScriptSelectedId(
        currentState.selectedJsScriptId,
      );
      await JwImportSettings.saveJsScriptSelectedName(
        currentState.selectedJsScriptName,
      );
      await JwImportSettings.saveJsScriptSelectedEntry(
        currentState.selectedJsScriptEntry,
      );
      await JwImportSettings.saveJsScriptUrl(currentState.jsScriptUrl);
      await JwImportSettings.saveJsScriptRepoContent(
        currentState.jsRepoScriptContent,
      );
      await JwImportSettings.saveJsScriptUrlContent(
        currentState.jsUrlScriptContent,
      );
      await JwImportSettings.saveJsScriptManualContent(
        currentState.jsManualScriptContent,
      );

      // 发送成功消息和导航作为SideEffect
      _emitSideEffect(const ShowSuccessMessage('配置已保存'));
      if (event.navigateToImport) {
        final isJsMode = currentState.importMode == 'js';
        final strongPrompt = isJsMode
            ? "导入前请确认已登录并打开 周/学期 课表页面，以确保脚本可以读取到课程信息。"
                  "\n\n脚本会在当前网页中执行，请仅使用来源可信的脚本。"
            : "导入前请确认已登录并打开 周/学期 课表页面，以确保能识别到网页中的课程信息。"
                  "\n\n导入前建议关闭不必要的弹窗和广告，以免影响对页面的解析。";

        JwImportWebviewArguments args;

        if (isJsMode) {
          args = JsImportWebviewArguments(
            jwUrl: currentState.jwUrl,
            script: currentState.activeJsScriptContent,
            scriptName: currentState.activeJsScriptName,
            entryFunction: currentState.activeJsScriptEntry,
            strongPrompt: strongPrompt,
          );
        } else if (currentState.isSystemFreeService) {
          // 判断是否使用系统免费服务
          args = SystemServiceWebviewArguments(
            jwUrl: currentState.jwUrl,
            strongPrompt: strongPrompt,
          );
        } else {
          final resolvedBaseUrl = currentState.apiUrl.isEmpty
              ? currentState.selectedProvider?.baseUrl ?? ''
              : currentState.apiUrl;
          args = AiImportWebviewArguments(
            jwUrl: currentState.jwUrl,
            providerName: providerName,
            apiKey: currentState.apiKey,
            aiModel: currentState.aiModel,
            maxTextLength: currentState.maxTextLength,
            baseUrl: resolvedBaseUrl,
            strongPrompt: strongPrompt,
          );
        }
        _emitSideEffect(NavigateToImportWebView(args));
      }
    } catch (e) {
      _emitSideEffect(ShowErrorMessage('保存配置失败: $e'));
    }
  }

  Future<void> _onTestAiService(
    TestAiServiceEvent event,
    Emitter<JwImportConfigState> emit,
  ) async {
    if (state is! JwImportConfigLoaded) return;

    final currentState = state as JwImportConfigLoaded;

    // 判断是否使用系统免费解析服务
    if (currentState.isSystemFreeService) {
      emit(currentState.copyWith(isTestingService: true));
      try {
        final schedUService = SchedUAIService();
        final result = await schedUService.testService();

        if (result.success) {
          _emitSideEffect(
            ShowSuccessMessage(
              '系统服务测试成功! ${result.timestamp != null ? "(服务器时间: ${result.timestamp})" : ""}',
            ),
          );
        } else {
          _emitSideEffect(ShowErrorMessage('系统服务测试失败: ${result.message}'));
        }
      } catch (e) {
        _emitSideEffect(ShowErrorMessage('系统服务测试失败: $e'));
      } finally {
        emit(currentState.copyWith(isTestingService: false));
      }
      return;
    }

    // 其他AI服务商的测试逻辑
    if (currentState.apiKey.isEmpty) {
      _emitSideEffect(const ShowErrorMessage('请先输入API Key'));
      return;
    }

    if (currentState.aiModel.isEmpty) {
      _emitSideEffect(const ShowErrorMessage('请先选择或输入模型名称'));
      return;
    }

    emit(currentState.copyWith(isTestingService: true));
    try {
      final aiService = OpenaiDartImpl(
        apiKey: currentState.apiKey,
        baseUrl: currentState.apiUrl.isEmpty
            ? currentState.selectedProvider!.baseUrl
            : currentState.apiUrl,
      );

      await aiService.chat(
        request: AIChatRequest(
          model: currentState.aiModel,
          systemPrompt: defaultTestSystemPrompt,
          messages: [
            AIChatMessage(
              role: AIChatRole.user,
              content: defaultTestUserPrompt,
            ),
          ],
        ),
      );

      _emitSideEffect(const ShowSuccessMessage('AI服务测试成功!'));
    } catch (e) {
      _emitSideEffect(ShowErrorMessage('AI服务测试失败: $e'));
    } finally {
      emit(currentState.copyWith(isTestingService: false));
    }
  }
}

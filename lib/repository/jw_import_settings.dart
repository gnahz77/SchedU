import 'package:shared_preferences/shared_preferences.dart';

/// 教务导入配置管理器
class JwImportSettings {
  static const String _keyJwUrl = 'jw_import_url';
  static const String _keyImportMode = 'jw_import_mode';
  static const String _keyAiProvider = 'jw_ai_provider';
  static const String _keyCustomApiUrl = 'jw_custom_api_url';
  static const String _keyApiKey = 'jw_api_key';
  static const String _keyAiModel = 'jw_ai_model';
  static const String _keyUseCustomModel = 'jw_use_custom_model';
  static const String _keyMaxTextLength = 'jw_max_text_length';
  static const String _keyJsScriptSource = 'jw_js_script_source';
  static const String _keyJsScriptRepositorySource =
      'jw_js_script_repository_source';
  static const String _keyJsScriptRepositoryUrl = 'jw_js_script_repository_url';
  static const String _keyJsScriptSelectedId = 'jw_js_script_selected_id';
  static const String _keyJsScriptSelectedName = 'jw_js_script_selected_name';
  static const String _keyJsScriptSelectedEntry = 'jw_js_script_selected_entry';
  static const String _keyJsScriptUrl = 'jw_js_script_url';
  static const String _keyJsScriptRepoContent = 'jw_js_script_repo_content';
  static const String _keyJsScriptUrlContent = 'jw_js_script_url_content';
  static const String _keyJsScriptManualContent = 'jw_js_script_manual_content';
  static const String _keyJsScriptIndexCache = 'jw_js_script_index_cache';

  /// 保存教务系统URL
  static Future<void> saveJwUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJwUrl, url);
  }

  /// 获取教务系统URL
  static Future<String> getJwUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJwUrl) ?? '';
  }

  /// 保存导入模式 (ai 或 js)
  static Future<void> saveImportMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyImportMode, mode);
  }

  /// 获取导入模式
  static Future<String> getImportMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyImportMode) ?? 'ai';
  }

  /// 保存AI服务商 (openai, anthropic, custom)
  static Future<void> saveAiProvider(String provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAiProvider, provider);
  }

  /// 获取AI服务商
  static Future<String> getAiProvider() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAiProvider) ?? 'openai';
  }

  /// 保存自定义API地址
  static Future<void> saveCustomApiUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCustomApiUrl, url);
  }

  /// 获取自定义API地址
  static Future<String> getCustomApiUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyCustomApiUrl) ?? '';
  }

  /// 保存API Key
  static Future<void> saveApiKey(String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyApiKey, apiKey);
  }

  /// 获取API Key
  static Future<String> getApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyApiKey) ?? '';
  }

  /// 保存AI模型
  static Future<void> saveAiModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAiModel, model);
  }

  /// 获取AI模型
  static Future<String> getAiModel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAiModel) ?? 'gpt-3.5-turbo';
  }

  /// 保存是否使用自定义模型
  static Future<void> saveUseCustomModel(bool useCustom) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyUseCustomModel, useCustom);
  }

  /// 获取是否使用自定义模型
  static Future<bool> getUseCustomModel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyUseCustomModel) ?? false;
  }

  /// 保存最大文本长度
  static Future<void> saveMaxTextLength(int length) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyMaxTextLength, length);
  }

  /// 获取最大文本长度
  static Future<int> getMaxTextLength() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyMaxTextLength) ?? (1024 * 32);
  }

  /// 保存 JS 脚本来源 (repo / url / manual)
  static Future<void> saveJsScriptSource(String source) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptSource, source);
  }

  /// 获取 JS 脚本来源
  static Future<String> getJsScriptSource() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptSource) ?? 'repo';
  }

  /// 保存脚本仓库来源（official / mirror / custom）
  static Future<void> saveJsScriptRepositorySource(String source) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptRepositorySource, source);
  }

  /// 获取脚本仓库来源（空字符串表示旧版本未保存，需要按地址推断）
  static Future<String> getJsScriptRepositorySource() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptRepositorySource) ?? '';
  }

  /// 保存自定义脚本仓库地址
  static Future<void> saveJsScriptRepositoryUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptRepositoryUrl, url);
  }

  /// 获取自定义脚本仓库地址（空字符串表示未填写）
  static Future<String> getJsScriptRepositoryUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptRepositoryUrl) ?? '';
  }

  /// 保存选中的仓库脚本 ID
  static Future<void> saveJsScriptSelectedId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptSelectedId, id);
  }

  /// 获取选中的仓库脚本 ID
  static Future<String> getJsScriptSelectedId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptSelectedId) ?? '';
  }

  /// 保存选中的仓库脚本名称
  static Future<void> saveJsScriptSelectedName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptSelectedName, name);
  }

  /// 获取选中的仓库脚本名称
  static Future<String> getJsScriptSelectedName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptSelectedName) ?? '';
  }

  /// 保存选中的仓库脚本入口函数
  static Future<void> saveJsScriptSelectedEntry(String entry) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptSelectedEntry, entry);
  }

  /// 获取选中的仓库脚本入口函数
  static Future<String> getJsScriptSelectedEntry() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptSelectedEntry) ?? 'parseSchedule';
  }

  /// 保存脚本 URL
  static Future<void> saveJsScriptUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptUrl, url);
  }

  /// 获取脚本 URL
  static Future<String> getJsScriptUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptUrl) ?? '';
  }

  /// 保存从仓库下载的脚本内容
  static Future<void> saveJsScriptRepoContent(String content) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptRepoContent, content);
  }

  /// 获取从仓库下载的脚本内容
  static Future<String> getJsScriptRepoContent() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptRepoContent) ?? '';
  }

  /// 保存从 URL 下载的脚本内容
  static Future<void> saveJsScriptUrlContent(String content) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptUrlContent, content);
  }

  /// 获取从 URL 下载的脚本内容
  static Future<String> getJsScriptUrlContent() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptUrlContent) ?? '';
  }

  /// 保存手动输入的脚本内容
  static Future<void> saveJsScriptManualContent(String content) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptManualContent, content);
  }

  /// 获取手动输入的脚本内容
  static Future<String> getJsScriptManualContent() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptManualContent) ?? '';
  }

  /// 保存脚本仓库索引缓存
  static Future<void> saveJsScriptIndexCache(String json) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyJsScriptIndexCache, json);
  }

  /// 获取脚本仓库索引缓存
  static Future<String> getJsScriptIndexCache() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyJsScriptIndexCache) ?? '';
  }

  /// 清除所有配置
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyJwUrl);
    await prefs.remove(_keyImportMode);
    await prefs.remove(_keyAiProvider);
    await prefs.remove(_keyCustomApiUrl);
    await prefs.remove(_keyApiKey);
    await prefs.remove(_keyAiModel);
    await prefs.remove(_keyUseCustomModel);
    await prefs.remove(_keyMaxTextLength);
    await prefs.remove(_keyJsScriptSource);
    await prefs.remove(_keyJsScriptRepositorySource);
    await prefs.remove(_keyJsScriptRepositoryUrl);
    await prefs.remove(_keyJsScriptSelectedId);
    await prefs.remove(_keyJsScriptSelectedName);
    await prefs.remove(_keyJsScriptSelectedEntry);
    await prefs.remove(_keyJsScriptUrl);
    await prefs.remove(_keyJsScriptRepoContent);
    await prefs.remove(_keyJsScriptUrlContent);
    await prefs.remove(_keyJsScriptManualContent);
    await prefs.remove(_keyJsScriptIndexCache);
  }
}

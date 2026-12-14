import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:schedu/model/js_import_script.dart';

/// JS 脚本仓库服务
///
/// 负责从 GitHub 仓库或任意 URL 获取脚本索引与脚本内容。
/// 对 GitHub 地址会自动转换为 raw.githubusercontent.com / jsDelivr 地址。
class JsScriptService {
  /// 默认脚本仓库
  static const String defaultRepositoryUrl =
      'https://github.com/gnahz77/schedu-js';

  final Dio _dio;

  JsScriptService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 10),
              followRedirects: true,
              responseType: ResponseType.plain,
            ),
          );

  /// 获取脚本仓库索引
  Future<JsScriptRepositoryIndex> fetchIndex(
    String repositoryUrl, {
    bool preferMirror = false,
  }) async {
    final candidates = buildIndexUrlCandidates(
      repositoryUrl,
      preferMirror: preferMirror,
    );
    final errors = <String>[];

    for (final url in candidates) {
      try {
        final content = _removeBom(await _fetchText(url));
        final decoded = jsonDecode(content);
        return JsScriptRepositoryIndex.fromJson(decoded);
      } catch (e) {
        errors.add(_friendlyError(e));
      }
    }

    final detail = errors.isEmpty ? '未知错误' : errors.take(3).join('；');
    throw JsScriptException('加载脚本仓库失败：$detail');
  }

  /// 下载指定脚本的内容
  Future<String> fetchScriptContent(
    JsImportScript script,
    String repositoryUrl, {
    bool preferMirror = false,
  }) async {
    final candidates = buildScriptUrlCandidates(
      script,
      repositoryUrl,
      preferMirror: preferMirror,
    );
    final errors = <String>[];

    for (final url in candidates) {
      try {
        final content = _removeBom(await _fetchText(url));
        _validateScriptContent(content);
        return content;
      } catch (e) {
        errors.add(_friendlyError(e));
      }
    }

    final detail = errors.isEmpty ? '未知错误' : errors.take(3).join('；');
    throw JsScriptException('下载脚本失败：$detail');
  }

  /// 从完整 URL 下载脚本
  Future<String> fetchScriptContentFromUrl(String scriptUrl) async {
    final url = scriptUrl.trim();
    if (url.isEmpty) {
      throw const JsScriptException('脚本 URL 不能为空');
    }
    if (!_isAbsoluteUrl(url)) {
      throw const JsScriptException('请输入以 http:// 或 https:// 开头的完整 URL');
    }

    try {
      final content = _removeBom(await _fetchText(url));
      _validateScriptContent(content);
      return content;
    } catch (e) {
      throw JsScriptException('下载脚本失败：${_friendlyError(e)}');
    }
  }

  /// 构建脚本仓库索引的候选地址
  ///
  /// 默认优先生成 raw 地址，保证拿到最新内容；`preferMirror` 为 true 时
  /// 优先使用 jsDelivr 镜像，raw 作为回退。若指定了分支，则只尝试该分支。
  static List<String> buildIndexUrlCandidates(
    String repositoryUrl, {
    bool preferMirror = false,
  }) {
    final input = repositoryUrl.trim().isEmpty
        ? defaultRepositoryUrl
        : repositoryUrl.trim();
    final candidates = <String>[];
    final lower = input.toLowerCase();
    if (lower.endsWith('.json')) {
      _addUnique(candidates, input);
      return candidates;
    }

    final github = _parseGitHubLocation(input);
    if (github != null) {
      for (final base in _githubBases(github, preferMirror: preferMirror)) {
        _addUnique(candidates, _joinUrl(base, [github.subdir, 'index.json']));
      }
      return candidates;
    }

    _addUnique(candidates, _joinUrl(input, ['index.json']));
    return candidates;
  }

  /// 构建脚本内容的候选地址
  static List<String> buildScriptUrlCandidates(
    JsImportScript script,
    String repositoryUrl, {
    bool preferMirror = false,
  }) {
    final candidates = <String>[];
    final scriptUrl = script.url.trim();
    if (scriptUrl.isNotEmpty && _isAbsoluteUrl(scriptUrl)) {
      _addUnique(candidates, scriptUrl);
    }

    final bases = _buildContentBaseCandidates(
      repositoryUrl,
      preferMirror: preferMirror,
    );
    if (scriptUrl.isNotEmpty && !_isAbsoluteUrl(scriptUrl)) {
      for (final base in bases) {
        _addUnique(candidates, _joinUrl(base, [scriptUrl]));
      }
    }
    if (script.path.trim().isNotEmpty) {
      for (final base in bases) {
        _addUnique(candidates, _joinUrl(base, [script.path.trim()]));
      }
    }
    if (candidates.isEmpty && scriptUrl.isNotEmpty) {
      _addUnique(candidates, scriptUrl);
    }
    return candidates;
  }

  /// 构建脚本执行包装代码
  ///
  /// 脚本必须定义入口函数（默认 parseSchedule），并同步返回课程数组或
  /// { success, courses } 对象。包装代码会捕获脚本中的运行时异常。
  static String buildExecutionWrapper(String script, String entryFunction) {
    final entry = RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$').hasMatch(entryFunction)
        ? entryFunction
        : 'parseSchedule';

    return '(function(){\n'
        'try {\n'
        '$script\n'
        'if (typeof $entry !== "function") {\n'
        '  return { success: false, error: "脚本未定义入口函数 $entry()" };\n'
        '}\n'
        'var __schedu_import_result_5f2c = $entry();\n'
        'if (__schedu_import_result_5f2c && typeof __schedu_import_result_5f2c.then === "function") {\n'
        '  return { success: false, error: "脚本入口函数返回了 Promise，暂不支持异步脚本" };\n'
        '}\n'
        'if (Array.isArray(__schedu_import_result_5f2c)) {\n'
        '  __schedu_import_result_5f2c = { success: true, courses: __schedu_import_result_5f2c };\n'
        '}\n'
        'if (!__schedu_import_result_5f2c || typeof __schedu_import_result_5f2c !== "object") {\n'
        '  return { success: false, error: "脚本返回值格式不正确，应为课程数组或 {success, courses} 对象" };\n'
        '}\n'
        'if (typeof __schedu_import_result_5f2c.success !== "boolean") {\n'
        '  __schedu_import_result_5f2c.success = Array.isArray(__schedu_import_result_5f2c.courses);\n'
        '}\n'
        'return __schedu_import_result_5f2c;\n'
        '} catch (e) {\n'
        '  return { success: false, error: "脚本执行出错: " + ((e && e.message) || String(e)) };\n'
        '}\n'
        '})()';
  }

  /// 解析 WebView 返回的脚本执行结果
  ///
  /// Android 的 evaluateJavascript 可能返回对象序列化后的 JSON，也可能返回
  /// 被再次 JSON 编码的字符串，因此这里最多进行两次解码。
  static dynamic decodeExecutionResult(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed == 'null') return null;

    dynamic value;
    try {
      value = jsonDecode(trimmed);
    } catch (_) {
      return null;
    }

    for (var i = 0; i < 2; i++) {
      if (value is! String) break;
      final text = value.trim();
      if (text.isEmpty) return null;
      try {
        value = jsonDecode(text);
      } catch (_) {
        return value;
      }
    }
    return value;
  }

  /// 构建 iframe 上下文初始化脚本
  ///
  /// 读取 [FlutterWebViewController.collectFrameHtml] 收集到的 frame HTML，
  /// 并在顶层页面暴露 getFrameDocuments() / getAllDocuments() 等辅助函数，
  /// 让 JS 导入脚本也能读取跨域 iframe 的内容。
  static String buildFrameContextSetupScript({String? requestId}) {
    final idLiteral = requestId == null || requestId.isEmpty
        ? 'null'
        : jsonEncode(requestId);

    return '''
(function() {
  var requestId = $idLiteral;
  var bucket = requestId && window.__scheduFrameResults
      ? window.__scheduFrameResults[requestId]
      : null;
  var frames = (bucket && bucket.frames) ? bucket.frames : [];
  window.__scheduFrames = frames.map(function(frame) {
    return {
      url: frame.url || '',
      title: frame.title || '',
      html: frame.html || '',
      isTop: !!frame.isTop
    };
  });
  var hasTop = window.__scheduFrames.some(function(frame) { return frame.isTop; });
  if (!hasTop) {
    window.__scheduFrames.unshift({
      url: location.href,
      title: document.title || '',
      html: document.documentElement ? document.documentElement.outerHTML : '',
      isTop: true
    });
  }
  // 顶层文档放在最前面，方便脚本按固定顺序处理
  window.__scheduFrames.sort(function(a, b) {
    return (b.isTop ? 1 : 0) - (a.isTop ? 1 : 0);
  });
  function toDocument(frame) {
    if (frame.isTop) {
      return {
        url: frame.url,
        title: frame.title,
        html: frame.html,
        document: document
      };
    }
    var doc = new DOMParser().parseFromString(frame.html, 'text/html');
    return {
      url: frame.url,
      title: frame.title,
      html: frame.html,
      document: doc
    };
  }
  window.getFrameHtml = function() {
    return window.__scheduFrames
        .filter(function(frame) { return !frame.isTop; })
        .map(function(frame) { return frame.html; });
  };
  window.getAllHtml = function() {
    return window.__scheduFrames.map(function(frame) { return frame.html; });
  };
  window.getFrameDocuments = function() {
    return window.__scheduFrames
        .filter(function(frame) { return !frame.isTop; })
        .map(toDocument);
  };
  window.getAllDocuments = function() {
    return window.__scheduFrames.map(toDocument);
  };
  if (requestId) {
    try { delete window.__scheduFrameResults[requestId]; } catch (e) {}
  }
  return { frameCount: window.__scheduFrames.length };
})()
''';
  }

  /// 构建 AI 导入的 iframe 感知提取脚本
  ///
  /// 对顶层页面和收集到的每个 frame 分别执行 [scheduleParseScript] 中的
  /// getSchedule()，再把命中的课表 HTML 合并后返回给 AI。
  static String buildFrameAwareScheduleExtractionScript({
    required String requestId,
    required String scheduleParseScript,
  }) {
    final idLiteral = jsonEncode(requestId);

    return '''
(function() {
  var requestId = $idLiteral;
  var bucket = window.__scheduFrameResults
      ? window.__scheduFrameResults[requestId]
      : null;
  if (!bucket || !bucket.frames || bucket.frames.length === 0) {
    return { success: false, error: '未能收集到页面内容，请确认页面已加载完成' };
  }
  $scheduleParseScript
  var frames = bucket.frames.slice().sort(function(a, b) {
    return (b.isTop ? 1 : 0) - (a.isTop ? 1 : 0);
  });
  var candidates = [];
  var seen = {};
  for (var i = 0; i < frames.length; i++) {
    var frame = frames[i];
    if (!frame || !frame.html) continue;
    var doc;
    try {
      doc = frame.isTop
          ? document
          : new DOMParser().parseFromString(frame.html, 'text/html');
    } catch (e) {
      continue;
    }
    var parsed;
    try {
      parsed = getSchedule(doc, { skipFrames: true });
    } catch (e) {
      continue;
    }
    if (!parsed || !parsed.success || !parsed.html) continue;
    if (seen[parsed.html]) continue;
    seen[parsed.html] = true;
    candidates.push(parsed);
  }
  // 优先保留评分更高的课表容器，避免某个无关的大容器占满长度上限
  candidates.sort(function(a, b) {
    var scoreA = (a.debug && a.debug.score) || 0;
    var scoreB = (b.debug && b.debug.score) || 0;
    return scoreB - scoreA;
  });
  var results = [];
  var totalLength = 0;
  var textLength = 0;
  var LIMIT = 120000;
  var TEXT_LIMIT = 60000;
  for (var k = 0; k < candidates.length; k++) {
    if (totalLength + candidates[k].html.length > LIMIT) continue;
    totalLength += candidates[k].html.length;
    results.push(candidates[k]);
  }
  if (results.length === 0) {
    var fallback = null;
    try { fallback = getSchedule(document, { skipFrames: true }); } catch (e) {}
    try { delete window.__scheduFrameResults[requestId]; } catch (e) {}
    if (fallback && fallback.html) {
      return {
        success: true,
        html: fallback.html,
        text: fallback.text || '',
        debug: { fallback: true, frames: bucket.frames.length }
      };
    }
    return { success: false, error: '未能从页面或 iframe 中找到课程表内容' };
  }
  var htmlParts = [];
  var textParts = [];
  for (var j = 0; j < results.length; j++) {
    htmlParts.push(
      '<!-- frame ' + (j + 1) + ' -->\\n' + results[j].html
    );
    if (results[j].text && textLength < TEXT_LIMIT) {
      textParts.push(results[j].text);
      textLength += results[j].text.length;
    }
  }
  try { delete window.__scheduFrameResults[requestId]; } catch (e) {}
  return {
    success: true,
    html: htmlParts.join('\\n'),
    text: textParts.join('\\n\\n'),
    debug: { frames: bucket.frames.length, matchedFrames: results.length }
  };
})()
''';
  }

  static String _removeBom(String content) {
    if (content.startsWith('﻿')) {
      return content.substring(1);
    }
    return content;
  }

  static void _validateScriptContent(String content) {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw const JsScriptException('脚本内容为空');
    }
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('<')) {
      throw const JsScriptException('下载到的内容不是脚本（可能是 404 页面）');
    }
  }

  Future<String> _fetchText(String url) async {
    final response = await _dio
        .get<String>(
          url,
          options: Options(
            responseType: ResponseType.plain,
            headers: const {
              'Accept':
                  'text/plain, application/json, application/javascript, */*',
            },
            validateStatus: (status) =>
                status != null && status >= 200 && status < 300,
          ),
        )
        // 单个镜像最多等待 10 秒，避免 raw 不可用时阻塞后续回退地址。
        .timeout(const Duration(seconds: 10));
    final data = response.data;
    if (data == null) {
      throw const JsScriptException('响应内容为空');
    }
    return data;
  }

  static List<String> _buildContentBaseCandidates(
    String repositoryUrl, {
    bool preferMirror = false,
  }) {
    final input = repositoryUrl.trim().isEmpty
        ? defaultRepositoryUrl
        : repositoryUrl.trim();
    final bases = <String>[];

    if (input.toLowerCase().endsWith('.json')) {
      final index = Uri.tryParse(input);
      if (index != null && index.pathSegments.isNotEmpty) {
        final segments = index.pathSegments.sublist(
          0,
          index.pathSegments.length - 1,
        );
        final base = index.replace(pathSegments: segments).toString();
        _addUnique(bases, base.endsWith('/') ? base : '$base/');
      } else {
        _addUnique(bases, input);
      }
      return bases;
    }

    final github = _parseGitHubLocation(input);
    if (github != null) {
      for (final base in _githubBases(github, preferMirror: preferMirror)) {
        _addUnique(bases, _joinUrl(base, [github.subdir]));
      }
      return bases;
    }

    var base = input;
    final lower = base.toLowerCase();
    if (lower.endsWith('/index.json')) {
      base = base.substring(0, base.length - '/index.json'.length);
    }
    _addUnique(bases, base.endsWith('/') ? base : '$base/');
    return bases;
  }

  /// 生成 GitHub 仓库的 raw / jsDelivr 基础地址
  ///
  /// 默认 raw 优先，保证内容实时更新；`preferMirror` 为 true 时优先使用
  /// jsDelivr，适合国内网络环境，raw 作为回退。
  static List<String> _githubBases(
    _GitHubLocation github, {
    bool preferMirror = false,
  }) {
    final bases = <String>[];
    if (github.branch.isNotEmpty) {
      if (preferMirror) {
        _addUnique(
          bases,
          'https://cdn.jsdelivr.net/gh/${github.owner}/${github.repo}@${github.branch}',
        );
        _addUnique(
          bases,
          'https://raw.githubusercontent.com/${github.owner}/${github.repo}/${github.branch}',
        );
      } else {
        _addUnique(
          bases,
          'https://raw.githubusercontent.com/${github.owner}/${github.repo}/${github.branch}',
        );
        _addUnique(
          bases,
          'https://cdn.jsdelivr.net/gh/${github.owner}/${github.repo}@${github.branch}',
        );
      }
      return bases;
    }

    if (preferMirror) {
      _addUnique(
        bases,
        'https://cdn.jsdelivr.net/gh/${github.owner}/${github.repo}@main',
      );
      _addUnique(
        bases,
        'https://raw.githubusercontent.com/${github.owner}/${github.repo}/main',
      );
      _addUnique(
        bases,
        'https://cdn.jsdelivr.net/gh/${github.owner}/${github.repo}@master',
      );
      _addUnique(
        bases,
        'https://raw.githubusercontent.com/${github.owner}/${github.repo}/master',
      );
      _addUnique(
        bases,
        'https://raw.githubusercontent.com/${github.owner}/${github.repo}/HEAD',
      );
      return bases;
    }

    _addUnique(
      bases,
      'https://raw.githubusercontent.com/${github.owner}/${github.repo}/main',
    );
    _addUnique(
      bases,
      'https://cdn.jsdelivr.net/gh/${github.owner}/${github.repo}@main',
    );
    _addUnique(
      bases,
      'https://cdn.jsdelivr.net/gh/${github.owner}/${github.repo}@master',
    );
    _addUnique(
      bases,
      'https://raw.githubusercontent.com/${github.owner}/${github.repo}/master',
    );
    _addUnique(
      bases,
      'https://raw.githubusercontent.com/${github.owner}/${github.repo}/HEAD',
    );
    return bases;
  }

  /// 解析 GitHub 仓库地址，返回 owner/repo/branch/subdir
  static _GitHubLocation? _parseGitHubLocation(String input) {
    var value = input.trim();
    if (value.isEmpty) return null;

    if (_isShorthandRepository(value)) {
      value = 'https://github.com/$value';
    }

    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;

    final host = uri.host.toLowerCase();
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) return null;

    if (host == 'raw.githubusercontent.com') {
      final owner = segments[0];
      final repo = _cleanRepoName(segments[1]);
      final branch = segments.length > 2 ? segments[2] : '';
      final subdir = segments.length > 3 ? segments.sublist(3).join('/') : '';
      return _GitHubLocation(
        owner: owner,
        repo: repo,
        branch: branch,
        subdir: subdir,
      );
    }

    if (host != 'github.com' && host != 'www.github.com') return null;

    final owner = segments[0];
    final repo = _cleanRepoName(segments[1]);
    var branch = '';
    var subdir = '';
    if (segments.length >= 4 &&
        (segments[2] == 'tree' || segments[2] == 'blob')) {
      branch = segments[3];
      var rest = segments.sublist(4);
      if (segments[2] == 'blob' && rest.isNotEmpty) {
        // blob 地址指向具体文件，去掉文件名
        rest = rest.sublist(0, rest.length - 1);
      }
      subdir = rest.join('/');
    } else if (segments.length > 2) {
      subdir = segments.sublist(2).join('/');
    }
    return _GitHubLocation(
      owner: owner,
      repo: repo,
      branch: branch,
      subdir: subdir,
    );
  }

  static bool _isShorthandRepository(String value) {
    if (value.contains('://')) return false;
    final segments = value
        .split('/')
        .where((s) => s.trim().isNotEmpty)
        .toList();
    if (segments.length < 2) return false;
    return !segments[0].contains('.') && !segments[1].contains('.');
  }

  static String _cleanRepoName(String repo) {
    return repo.endsWith('.git') ? repo.substring(0, repo.length - 4) : repo;
  }

  static bool _isAbsoluteUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  static void _addUnique(List<String> list, String value) {
    if (value.trim().isEmpty || list.contains(value)) return;
    list.add(value);
  }

  static String _joinUrl(String base, List<String> segments) {
    var result = base.trim();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    for (final segment in segments) {
      final cleaned = segment.trim().replaceAll(RegExp(r'^/+|/+$'), '');
      if (cleaned.isEmpty) continue;
      result = '$result/$cleaned';
    }
    return result;
  }

  static String _friendlyError(Object error) {
    if (error is JsScriptException) return error.message;
    if (error is TimeoutException) return '网络请求超时';
    if (error is FormatException) return '数据格式错误：${error.message}';
    if (error is DioException) {
      final status = error.response?.statusCode;
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return '网络请求超时';
        case DioExceptionType.connectionError:
          return '无法连接到服务器';
        case DioExceptionType.badResponse:
          return status == null ? '服务器响应异常' : 'HTTP $status';
        default:
          return error.message ?? '网络请求失败';
      }
    }
    return error.toString();
  }
}

/// JS 脚本服务异常
class JsScriptException implements Exception {
  final String message;

  const JsScriptException(this.message);

  @override
  String toString() => message;
}

class _GitHubLocation {
  final String owner;
  final String repo;
  final String branch;
  final String subdir;

  const _GitHubLocation({
    required this.owner,
    required this.repo,
    required this.branch,
    required this.subdir,
  });
}

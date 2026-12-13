import 'package:equatable/equatable.dart';

/// 脚本仓库来源类型
enum JsScriptRepositorySource {
  /// 默认仓库（raw 优先，获取最新内容）
  official('official'),

  /// 默认仓库（jsDelivr 镜像加速）
  officialMirror('mirror'),

  /// 用户自定义仓库
  custom('custom');

  const JsScriptRepositorySource(this.value);

  /// 持久化使用的字符串值
  final String value;

  /// 从字符串解析仓库来源，无法识别时返回 null
  static JsScriptRepositorySource? tryParse(String? value) {
    for (final source in JsScriptRepositorySource.values) {
      if (source.value == value) return source;
    }
    return null;
  }

  /// 从字符串解析仓库来源，无法识别时使用默认镜像仓库
  static JsScriptRepositorySource fromValue(String? value) {
    return tryParse(value) ?? JsScriptRepositorySource.officialMirror;
  }

  /// 显示名称
  String get label {
    switch (this) {
      case JsScriptRepositorySource.official:
        return '默认仓库';
      case JsScriptRepositorySource.officialMirror:
        return '默认仓库（jsDelivr 镜像加速）';
      case JsScriptRepositorySource.custom:
        return '自定义仓库地址';
    }
  }
}

/// JS 导入脚本来源类型
enum JsScriptSourceType {
  /// 从脚本仓库获取
  repository('repo'),

  /// 从 URL 下载
  url('url'),

  /// 用户手动输入
  manual('manual');

  const JsScriptSourceType(this.value);

  /// 持久化使用的字符串值
  final String value;

  /// 从字符串解析来源类型
  static JsScriptSourceType fromValue(String? value) {
    return JsScriptSourceType.values.firstWhere(
      (type) => type.value == value,
      orElse: () => JsScriptSourceType.repository,
    );
  }
}

/// 脚本仓库中的单个脚本信息
class JsImportScript extends Equatable {
  /// 脚本唯一标识（小写字母、数字、短横线）
  final String id;

  /// 脚本显示名称
  final String name;

  /// 适配学校名称
  final String school;

  /// 脚本说明
  final String description;

  /// 脚本作者
  final String author;

  /// 脚本版本
  final String version;

  /// 脚本入口函数名，默认 parseSchedule
  final String entry;

  /// 脚本文件在仓库中的相对路径
  final String path;

  /// 脚本文件完整 URL（可选，优先级高于 path）
  final String url;

  /// 项目主页（可选）
  final String homepage;

  /// 标签
  final List<String> tags;

  /// 匹配的教务系统域名，用于自动推荐脚本
  final List<String> matchHosts;

  /// 最低客户端版本（可选，仅展示）
  final String? minAppVersion;

  /// 最后更新时间
  final String? updatedAt;

  const JsImportScript({
    required this.id,
    required this.name,
    required this.school,
    this.description = '',
    required this.author,
    this.version = '1.0.0',
    this.entry = 'parseSchedule',
    this.path = '',
    this.url = '',
    this.homepage = '',
    this.tags = const [],
    this.matchHosts = const [],
    this.minAppVersion,
    this.updatedAt,
  });

  /// 从 JSON 创建脚本信息
  factory JsImportScript.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final path = (json['path'] ?? json['scriptPath'] ?? '').toString().trim();
    return JsImportScript(
      id: id,
      name: (json['name'] ?? id).toString().trim(),
      school: (json['school'] ?? '').toString().trim(),
      description: (json['description'] ?? '').toString().trim(),
      author: (json['author'] ?? '').toString().trim(),
      version: (json['version'] ?? '1.0.0').toString().trim(),
      entry: _normalizeEntry(json['entry']),
      path: path.isNotEmpty ? path : 'scripts/$id/script.js',
      url: (json['url'] ?? '').toString().trim(),
      homepage: (json['homepage'] ?? '').toString().trim(),
      tags: _stringList(json['tags']),
      matchHosts: _stringList(json['match'] ?? json['matchHosts']),
      minAppVersion: _nullableString(json['minAppVersion']),
      updatedAt: _nullableString(json['updatedAt']),
    );
  }

  /// 转换为 JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'school': school,
      'description': description,
      'author': author,
      'version': version,
      'entry': entry,
      'path': path,
      if (url.isNotEmpty) 'url': url,
      if (homepage.isNotEmpty) 'homepage': homepage,
      if (tags.isNotEmpty) 'tags': tags,
      if (matchHosts.isNotEmpty) 'match': matchHosts,
      if (minAppVersion != null && minAppVersion!.isNotEmpty)
        'minAppVersion': minAppVersion,
      if (updatedAt != null && updatedAt!.isNotEmpty) 'updatedAt': updatedAt,
    };
  }

  /// 判断脚本是否匹配指定域名
  bool matchesHost(String host) {
    if (host.isEmpty || matchHosts.isEmpty) return false;
    final normalizedHost = host.toLowerCase().trim();
    for (final rawPattern in matchHosts) {
      final pattern = rawPattern.toLowerCase().trim();
      if (pattern.isEmpty) continue;
      if (pattern.startsWith('*.')) {
        final suffix = pattern.substring(1);
        if (normalizedHost.endsWith(suffix)) return true;
      } else if (normalizedHost == pattern ||
          normalizedHost.endsWith('.$pattern')) {
        return true;
      }
    }
    return false;
  }

  static String _normalizeEntry(dynamic value) {
    final entry = value?.toString().trim() ?? '';
    if (entry.isEmpty) return 'parseSchedule';
    if (RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$').hasMatch(entry)) {
      return entry;
    }
    return 'parseSchedule';
  }

  static List<String> _stringList(dynamic value) {
    if (value is List) {
      return value
          .map((item) => item?.toString().trim() ?? '')
          .where((item) => item.isNotEmpty)
          .toList();
    }
    if (value is String && value.trim().isNotEmpty) {
      return [value.trim()];
    }
    return const [];
  }

  static String? _nullableString(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  @override
  List<Object?> get props => [
    id,
    name,
    school,
    description,
    author,
    version,
    entry,
    path,
    url,
    homepage,
    tags,
    matchHosts,
    minAppVersion,
    updatedAt,
  ];
}

/// 脚本仓库索引
class JsScriptRepositoryIndex extends Equatable {
  /// 索引结构版本
  final int schemaVersion;

  /// 仓库名称
  final String name;

  /// 索引最后更新时间
  final String? updatedAt;

  /// 脚本列表
  final List<JsImportScript> scripts;

  const JsScriptRepositoryIndex({
    this.schemaVersion = 1,
    this.name = 'SchedU JS 脚本仓库',
    this.updatedAt,
    this.scripts = const [],
  });

  /// 从 JSON 创建索引（兼容直接返回脚本数组的旧格式）
  factory JsScriptRepositoryIndex.fromJson(dynamic json) {
    if (json is List) {
      return JsScriptRepositoryIndex(scripts: _parseScripts(json));
    }
    if (json is! Map) {
      throw const FormatException('脚本仓库索引格式不正确');
    }
    final scripts = json['scripts'];
    if (scripts is! List) {
      throw const FormatException('脚本仓库索引缺少 scripts 数组');
    }
    final versionValue = json['schemaVersion'];
    return JsScriptRepositoryIndex(
      schemaVersion: versionValue is num
          ? versionValue.toInt()
          : int.tryParse(versionValue?.toString() ?? '') ?? 1,
      name: (json['name'] ?? 'SchedU JS 脚本仓库').toString(),
      updatedAt: _nullableString(json['updatedAt']),
      scripts: _parseScripts(scripts),
    );
  }

  /// 转换为 JSON
  Map<String, dynamic> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'name': name,
      if (updatedAt != null && updatedAt!.isNotEmpty) 'updatedAt': updatedAt,
      'scripts': scripts.map((script) => script.toJson()).toList(),
    };
  }

  /// 根据 ID 查找脚本
  JsImportScript? findById(String id) {
    for (final script in scripts) {
      if (script.id == id) return script;
    }
    return null;
  }

  static List<JsImportScript> _parseScripts(List<dynamic> rawScripts) {
    final scripts = <JsImportScript>[];
    final seenIds = <String>{};
    for (final item in rawScripts) {
      if (item is! Map) continue;
      try {
        final script = JsImportScript.fromJson(Map<String, dynamic>.from(item));
        if (script.id.isEmpty || script.name.isEmpty) continue;
        if (!seenIds.add(script.id)) continue;
        scripts.add(script);
      } catch (_) {
        // 跳过无法解析的单个脚本，避免整个索引加载失败
        continue;
      }
    }
    return scripts;
  }

  static String? _nullableString(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  @override
  List<Object?> get props => [schemaVersion, name, updatedAt, scripts];
}

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:schedu/repository/app_update_store.dart';
import 'package:schedu/service/app_update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AppUpdateService', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('标签带 v 前缀且与当前版本一致时不提示更新', () async {
      final service = AppUpdateService(
        store: AppUpdateStore(),
        dio: _fakeDio({
          'tag_name': 'v2.1.1',
          'html_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.1',
        }),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.1.1',
          buildNumber: '2011',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(result, isNull);
    });

    test('版本不一致时提示更新', () async {
      final service = AppUpdateService(
        store: AppUpdateStore(),
        dio: _fakeDio({
          'tag_name': 'v2.1.2',
          'html_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.2',
        }),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.1.1',
          buildNumber: '2011',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(result, isNotNull);
      expect(result?.latestVersion, '2.1.2');
    });

    test('本地 beta 版本高于远端稳定版时不提示更新', () async {
      final service = AppUpdateService(
        store: AppUpdateStore(),
        dio: _fakeDio({
          'tag_name': 'v2.1.2',
          'html_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.2',
        }),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.2.0-beta',
          buildNumber: '2020',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(result, isNull);
    });

    test('远端版本低于当前版本时不提示更新', () async {
      final service = AppUpdateService(
        store: AppUpdateStore(),
        dio: _fakeDio({
          'tag_name': 'v2.1.2',
          'html_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.2',
        }),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.2.0',
          buildNumber: '2020',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(result, isNull);
    });

    test('同核心版本的正式版高于 beta 时提示更新', () async {
      final service = AppUpdateService(
        store: AppUpdateStore(),
        dio: _fakeDio({
          'tag_name': 'v2.2.0',
          'html_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.2.0',
        }),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.2.0-beta',
          buildNumber: '2020',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(result, isNotNull);
      expect(result?.latestVersion, '2.2.0');
    });

    test('12小时缓存内不重复请求并使用缓存结果', () async {
      SharedPreferences.setMockInitialValues({
        'app_update_last_check_at': DateTime(2026, 4, 11, 8).millisecondsSinceEpoch,
        'app_update_cached_tag_name': 'v2.1.2',
        'app_update_cached_release_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.2',
      });

      var requestCount = 0;
      final service = AppUpdateService(
        store: AppUpdateStore(),
        dio: _countingDio(onRequest: () {
          requestCount += 1;
        }),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.1.1',
          buildNumber: '2011',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(requestCount, 0);
      expect(result, isNotNull);
      expect(result?.latestVersion, '2.1.2');
    });

    test('被标记为此版本不再提醒后不提示更新', () async {
      SharedPreferences.setMockInitialValues({
        'app_update_skipped_version': '2.1.2',
        'app_update_last_check_at': DateTime(2026, 4, 11, 8).millisecondsSinceEpoch,
        'app_update_cached_tag_name': 'v2.1.2',
        'app_update_cached_release_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.2',
      });

      var requestCount = 0;
      final service = AppUpdateService(
        store: AppUpdateStore(),
        dio: _countingDio(onRequest: () {
          requestCount += 1;
        }),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.1.1',
          buildNumber: '2011',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(result, isNull);
      expect(requestCount, 0);
    });

    test('manual为true时忽略版本静默和12小时缓存限制', () async {
      SharedPreferences.setMockInitialValues({
        'app_update_skipped_version': '2.1.2',
        'app_update_last_check_at': DateTime(2026, 4, 11, 8).millisecondsSinceEpoch,
        'app_update_cached_tag_name': 'v2.1.2',
        'app_update_cached_release_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.2',
      });

      var requestCount = 0;
      final service = AppUpdateService(
        store: AppUpdateStore(),
        dio: _countingDio(onRequest: () {
          requestCount += 1;
        }),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.1.1',
          buildNumber: '2011',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate(manual: true);
      expect(result, isNotNull);
      expect(result?.latestVersion, '9.9.9');
      expect(requestCount, 1);
    });

    test('skipVersion会保存归一化后的忽略版本号', () async {
      final store = AppUpdateStore();
      final service = AppUpdateService(store: store);

      await service.skipVersion('v2.1.2+45');

      expect(await store.getSkippedVersion(), '2.1.2');
    });

    test('请求失败时静默忽略并写入本次检查时间', () async {
      final store = AppUpdateStore();
      final service = AppUpdateService(
        store: store,
        dio: _throwingDio(),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.1.1',
          buildNumber: '2011',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(result, isNull);
      expect(
        await store.getLastCheckAt(),
        DateTime(2026, 4, 11, 10).millisecondsSinceEpoch,
      );
    });

    test('请求失败但存在旧缓存时继续使用旧缓存结果', () async {
      SharedPreferences.setMockInitialValues({
        'app_update_last_check_at': DateTime(2026, 4, 10, 8).millisecondsSinceEpoch,
        'app_update_cached_tag_name': 'v2.1.2',
        'app_update_cached_release_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.2',
      });

      final service = AppUpdateService(
        store: AppUpdateStore(),
        dio: _throwingDio(),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.1.1',
          buildNumber: '2011',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(result, isNotNull);
      expect(result?.latestVersion, '2.1.2');
    });

    test('tag_name 缺失时不提示且清理缓存', () async {
      SharedPreferences.setMockInitialValues({
        'app_update_cached_tag_name': 'v2.1.2',
        'app_update_cached_release_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.2',
      });

      final store = AppUpdateStore();
      final service = AppUpdateService(
        store: store,
        dio: _jsonDio({
          'html_url': 'https://github.com/gnahz77/SchedU/releases/tag/v2.1.3',
        }),
        packageInfoLoader: () async => PackageInfo(
          appName: 'SchedU',
          packageName: 'com.gnahz.schedu',
          version: '2.1.1',
          buildNumber: '2011',
          buildSignature: '',
          installerStore: null,
        ),
        now: () => DateTime(2026, 4, 11, 10),
      );

      final result = await service.checkForUpdate();
      expect(result, isNull);
      expect(await store.getCachedTagName(), isNull);
      expect(await store.getCachedReleaseUrl(), isNull);
    });
  });
}

Dio _fakeDio(Map<String, dynamic> data) {
  return _jsonDio(data);
}

Dio _jsonDio(Map<String, dynamic> data) {
  final dio = Dio();
  dio.httpClientAdapter = _FakeHttpClientAdapter(
    handler: (_) async => ResponseBody.fromString(
      _jsonMapToString(data),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    ),
  );
  return dio;
}

String _jsonMapToString(Map<String, dynamic> data) {
  final entries = data.entries
      .map((entry) => '"${entry.key}":"${entry.value}"')
      .join(',');
  return '{$entries}';
}

Dio _countingDio({required void Function() onRequest}) {
  final dio = Dio();
  dio.httpClientAdapter = _FakeHttpClientAdapter(
    handler: (_) async {
      onRequest();
      return ResponseBody.fromString(
        '{"tag_name":"v9.9.9","html_url":"https://github.com/gnahz77/SchedU/releases/tag/v9.9.9"}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    },
  );
  return dio;
}

Dio _throwingDio() {
  final dio = Dio();
  dio.httpClientAdapter = _FakeHttpClientAdapter(
    handler: (_) async {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        error: 'network error',
      );
    },
  );
  return dio;
}

class _FakeHttpClientAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _FakeHttpClientAdapter({required this.handler});

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }
}

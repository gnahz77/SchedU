import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:schedu/model/js_import_script.dart';
import 'package:schedu/service/js_script_service.dart';

void main() {
  group('JsImportScript', () {
    test('解析元数据并为缺失路径提供默认值', () {
      final script = JsImportScript.fromJson({
        'id': 'example-university',
        'name': '示例大学教务系统',
        'school': '示例大学',
        'author': 'tester',
        'match': ['jw.example.edu.cn', '*.example.edu.cn'],
      });

      expect(script.entry, 'parseSchedule');
      expect(script.path, 'scripts/example-university/script.js');
      expect(script.version, '1.0.0');
      expect(script.matchesHost('jw.example.edu.cn'), isTrue);
      expect(script.matchesHost('jw.example.edu.cn'), isTrue);
      expect(script.matchesHost('other.edu.cn'), isFalse);
    });

    test('无效入口函数回退为 parseSchedule', () {
      final script = JsImportScript.fromJson({
        'id': 'demo',
        'name': 'Demo',
        'school': 'Demo',
        'author': 'tester',
        'entry': 'not valid entry',
      });

      expect(script.entry, 'parseSchedule');
    });

    test('索引会跳过重复或无效脚本', () {
      final index = JsScriptRepositoryIndex.fromJson({
        'schemaVersion': 1,
        'scripts': [
          {
            'id': 'a',
            'name': 'A',
            'school': 'A',
            'author': 'tester',
            'path': 'scripts/a/script.js',
          },
          {
            'id': 'a',
            'name': 'A duplicate',
            'school': 'A',
            'author': 'tester',
            'path': 'scripts/a/script.js',
          },
          {'name': 'missing id'},
        ],
      });

      expect(index.scripts, hasLength(1));
      expect(index.scripts.single.id, 'a');
    });
  });

  group('JsScriptRepositorySource', () {
    test('未保存来源时默认使用官方镜像仓库', () {
      expect(
        JsScriptRepositorySource.fromValue(null),
        JsScriptRepositorySource.officialMirror,
      );
      expect(
        JsScriptRepositorySource.fromValue('unknown'),
        JsScriptRepositorySource.officialMirror,
      );
      expect(
        JsScriptRepositorySource.tryParse('custom'),
        JsScriptRepositorySource.custom,
      );
    });
  });

  group('JsScriptService URL', () {
    test('GitHub 仓库生成 raw 与 jsDelivr 候选地址', () {
      final urls = JsScriptService.buildIndexUrlCandidates(
        'https://github.com/gnahz77/schedu-js',
      );

      expect(
        urls,
        contains(
          'https://raw.githubusercontent.com/gnahz77/schedu-js/main/index.json',
        ),
      );
      expect(
        urls,
        contains(
          'https://raw.githubusercontent.com/gnahz77/schedu-js/master/index.json',
        ),
      );
      expect(
        urls,
        contains(
          'https://cdn.jsdelivr.net/gh/gnahz77/schedu-js@main/index.json',
        ),
      );
      // raw 内容实时更新，应优先于 jsDelivr 缓存镜像。
      expect(
        urls.first,
        'https://raw.githubusercontent.com/gnahz77/schedu-js/main/index.json',
      );
    });

    test('jsDelivr 优先模式会把镜像地址放在 raw 之前', () {
      final urls = JsScriptService.buildIndexUrlCandidates(
        'https://github.com/gnahz77/schedu-js',
        preferMirror: true,
      );

      expect(
        urls.first,
        'https://cdn.jsdelivr.net/gh/gnahz77/schedu-js@main/index.json',
      );
      expect(
        urls,
        contains(
          'https://raw.githubusercontent.com/gnahz77/schedu-js/main/index.json',
        ),
      );
    });

    test('支持 GitHub tree 子目录与分支', () {
      final urls = JsScriptService.buildIndexUrlCandidates(
        'https://github.com/owner/repo/tree/dev/sub-dir',
      );

      expect(
        urls,
        contains(
          'https://raw.githubusercontent.com/owner/repo/dev/sub-dir/index.json',
        ),
      );
      expect(
        urls.first,
        'https://raw.githubusercontent.com/owner/repo/dev/sub-dir/index.json',
      );
    });

    test('支持 owner/repo 简写', () {
      final urls = JsScriptService.buildIndexUrlCandidates('owner/repo');

      expect(
        urls,
        contains(
          'https://raw.githubusercontent.com/owner/repo/main/index.json',
        ),
      );
    });

    test('支持 owner/repo/tree/branch 简写', () {
      final urls = JsScriptService.buildIndexUrlCandidates(
        'owner/repo/tree/dev/sub',
      );

      expect(
        urls,
        contains(
          'https://raw.githubusercontent.com/owner/repo/dev/sub/index.json',
        ),
      );
    });

    test('普通 URL 自动拼接 index.json', () {
      expect(
        JsScriptService.buildIndexUrlCandidates('https://example.com/scripts/'),
        ['https://example.com/scripts/index.json'],
      );
    });

    test('直接指向 index.json 时保持原地址', () {
      const url = 'https://example.com/scripts/index.json';
      expect(JsScriptService.buildIndexUrlCandidates(url), [url]);
    });

    test('脚本路径会同时生成 raw 与 jsDelivr 地址', () {
      final script = JsImportScript.fromJson({
        'id': 'demo',
        'name': 'Demo',
        'school': 'Demo',
        'author': 'tester',
        'path': 'scripts/demo/script.js',
      });

      final urls = JsScriptService.buildScriptUrlCandidates(
        script,
        'https://github.com/owner/repo',
      );

      expect(
        urls,
        contains(
          'https://raw.githubusercontent.com/owner/repo/main/scripts/demo/script.js',
        ),
      );
      expect(
        urls,
        contains(
          'https://cdn.jsdelivr.net/gh/owner/repo@main/scripts/demo/script.js',
        ),
      );
      expect(
        urls.first,
        'https://raw.githubusercontent.com/owner/repo/main/scripts/demo/script.js',
      );
    });

    test('镜像优先模式下脚本地址也会优先使用 jsDelivr', () {
      final script = JsImportScript.fromJson({
        'id': 'demo',
        'name': 'Demo',
        'school': 'Demo',
        'author': 'tester',
        'path': 'scripts/demo/script.js',
      });

      final urls = JsScriptService.buildScriptUrlCandidates(
        script,
        'https://github.com/owner/repo',
        preferMirror: true,
      );

      expect(
        urls.first,
        'https://cdn.jsdelivr.net/gh/owner/repo@main/scripts/demo/script.js',
      );
      expect(
        urls,
        contains(
          'https://raw.githubusercontent.com/owner/repo/main/scripts/demo/script.js',
        ),
      );
    });
  });

  group('JsScriptService frame context', () {
    test('iframe 上下文脚本暴露 frame 辅助函数', () {
      final script = JsScriptService.buildFrameContextSetupScript(
        requestId: 'req_1',
      );

      expect(script, contains('req_1'));
      expect(script, contains('getFrameDocuments'));
      expect(script, contains('getAllDocuments'));
      expect(script, contains('getFrameHtml'));
      expect(script, contains('getAllHtml'));
    });

    test('未收集到 frame 时仍定义顶层文档辅助函数', () {
      final script = JsScriptService.buildFrameContextSetupScript();

      expect(script, contains('var requestId = null'));
      expect(script, contains('getAllDocuments'));
    });

    test('iframe 感知提取脚本会逐个 frame 执行 getSchedule', () {
      final script = JsScriptService.buildFrameAwareScheduleExtractionScript(
        requestId: 'req_2',
        scheduleParseScript:
            'function getSchedule(doc, options) { return { success: true }; }',
      );

      expect(script, contains('req_2'));
      expect(script, contains('function getSchedule(doc, options)'));
      expect(script, contains('skipFrames: true'));
      expect(script, contains('DOMParser'));
    });
  });

  group('JsScriptService execution', () {
    test('执行包装包含脚本与入口函数', () {
      final wrapper = JsScriptService.buildExecutionWrapper(
        'function parseSchedule() { return []; }',
        'parseSchedule',
      );

      expect(wrapper, contains('function parseSchedule()'));
      expect(wrapper, contains('parseSchedule()'));
      expect(wrapper, contains('Promise'));
    });

    test('入口函数名非法时回退为 parseSchedule', () {
      final wrapper = JsScriptService.buildExecutionWrapper(
        'function parseSchedule() { return []; }',
        'bad-entry',
      );

      expect(wrapper, contains('parseSchedule()'));
      expect(wrapper, isNot(contains('bad-entry()')));
    });

    test('解码被双重 JSON 编码的结果', () {
      final raw = jsonEncode(
        jsonEncode({
          'success': true,
          'courses': [
            {'name': '数学'},
          ],
        }),
      );

      final decoded = JsScriptService.decodeExecutionResult(raw);

      expect(decoded, isA<Map>());
      expect(decoded['success'], isTrue);
      expect(decoded['courses'], hasLength(1));
    });

    test('解码普通 JSON 对象与 null', () {
      final decoded = JsScriptService.decodeExecutionResult(
        '{"success":false,"error":"boom"}',
      );

      expect(decoded, isA<Map>());
      expect(decoded['error'], 'boom');
      expect(JsScriptService.decodeExecutionResult('null'), isNull);
      expect(JsScriptService.decodeExecutionResult(null), isNull);
    });
  });
}

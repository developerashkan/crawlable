import 'dart:convert';
import 'dart:io';

import 'package:crawlable/src/cli/report.dart';
import 'package:crawlable/src/cli/server.dart';
import 'package:crawlable/src/seo_meta.dart';
import 'package:flutter_test/flutter_test.dart';

PageResult good(String route, {String title = 'A good title', String description = 'A description that is fine.'}) {
  return PageResult(
    route: route,
    meta: SeoMeta(title: title, description: description),
    words: 100,
    headings: const <int>[1, 2],
  );
}

void main() {
  group('checkPages', () {
    test('a good page has no warnings', () {
      final List<PageResult> pages = <PageResult>[
        good('/a', title: 'A'),
        good('/b', title: 'B', description: 'Other.'),
      ];
      checkPages(pages, hasBaseUrl: true);
      expect(pages.first.warnings, isEmpty);
      expect(pages.last.warnings, isEmpty);
    });

    test('missing title, description and h1, thin content', () {
      final PageResult page = PageResult(route: '/x', words: 3);
      checkPages(<PageResult>[page], hasBaseUrl: true);
      expect(
        page.warnings.join('\n'),
        allOf(contains('No title'), contains('No description'), contains('No <h1>'), contains('Only 3 words')),
      );
    });

    test('duplicates across pages', () {
      final List<PageResult> pages = <PageResult>[good('/a'), good('/b')];
      checkPages(pages, hasBaseUrl: true);
      expect(pages.first.warnings, contains('Same title as /b.'));
      expect(pages.last.warnings, contains('Same description as /a.'));
    });

    test('noindex and failed pages are not judged', () {
      final List<PageResult> pages = <PageResult>[
        PageResult(route: '/hidden', meta: const SeoMeta(noIndex: true)),
        PageResult(route: '/broken', error: 'boom'),
      ];
      checkPages(pages, hasBaseUrl: true);
      expect(pages.every((PageResult p) => p.warnings.isEmpty), isTrue);
    });
  });

  group('BuildServer', () {
    late Directory root;
    late BuildServer server;
    final HttpClient client = HttpClient();

    setUp(() async {
      root = await Directory.systemTemp.createTemp('crawlable_server_test_');
      File('${root.path}/main.dart.js').writeAsStringSync('console.log(1)');
      File('${root.path}/index.html').writeAsStringSync('ON DISK');
      Directory('${root.path}/about').createSync();
      File('${root.path}/about/index.html').writeAsStringSync('PRERENDERED');
      File('${root.path}/app.wasm').writeAsBytesSync(<int>[0, 97, 115, 109]);
      server = await BuildServer.start(root, shell: 'SHELL');
    });

    tearDown(() async {
      await server.close();
      await root.delete(recursive: true);
    });

    Future<(int, String, String?)> get(String path) async {
      final HttpClientRequest request = await client.getUrl(Uri.parse('${server.origin}$path'));
      final HttpClientResponse response = await request.close();
      final String body = await response.transform(utf8.decoder).join();
      return (response.statusCode, body, response.headers.contentType?.mimeType);
    }

    test('serves files with their types', () async {
      expect(await get('/main.dart.js'), (200, 'console.log(1)', 'text/javascript'));
      final (int status, String _, String? type) = await get('/app.wasm');
      expect(status, 200);
      expect(type, 'application/wasm');
    });

    test('serves the in-memory shell for every route', () async {
      expect((await get('/')).$2, 'SHELL');
      expect((await get('/about')).$2, 'SHELL');
      expect((await get('/menu/dark-rye')).$2, 'SHELL');
    });

    test('missing files are 404 and traversal is refused', () async {
      expect((await get('/missing.js')).$1, 404);
      expect(server.resolve('/../secret.txt'), isNull);
      expect(server.resolve('/%2e%2e/secret.txt'), isNull);
      expect(server.resolve('/a%5Cb.js'), isNull);
    });
  });
}

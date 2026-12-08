// End-to-end: builds the example app, prerenders it with `crawlable build`,
// then checks the files and opens them in headless Chrome the way a visitor
// and a crawler without JavaScript would.
//
// Slow (it runs `flutter build web`), so it only runs when asked:
//   CRAWLABLE_E2E=1 flutter test test/e2e_test.dart
library;

import 'dart:convert';
import 'dart:io';

import 'package:crawlable/src/cli/chrome.dart';
import 'package:flutter_test/flutter_test.dart';

final bool enabled = Platform.environment['CRAWLABLE_E2E'] == '1';
final String example = '${Directory.current.path}${Platform.pathSeparator}example';
final String web = '$example${Platform.pathSeparator}build${Platform.pathSeparator}web';

String read(String relative) => File('$web/$relative').readAsStringSync();

/// A plain static host: files and folder index.html, 404.html otherwise.
/// No single-page-app fallback, so it only works if the pages exist.
Future<HttpServer> serveStatic(String root) async {
  final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((HttpRequest request) async {
    final String path = Uri.decodeComponent(request.uri.path);
    File file = File('$root$path');
    if (path.endsWith('/') || !path.split('/').last.contains('.')) {
      file = File('$root${path.endsWith('/') ? path : '$path/'}index.html');
    }
    final HttpResponse response = request.response;
    if (!file.existsSync() || path.contains('..')) {
      response.statusCode = 404;
      file = File('$root/404.html');
    }
    final String ext = file.path.split('.').last;
    response.headers.contentType = switch (ext) {
      'html' => ContentType.html,
      'js' || 'mjs' => ContentType('text', 'javascript', charset: 'utf-8'),
      'wasm' => ContentType('application', 'wasm'),
      'json' => ContentType.json,
      _ => ContentType.binary,
    };
    await response.addStream(file.openRead());
    await response.close();
  });
  return server;
}

void main() {
  test(
    'crawlable build prerenders the example',
    () async {
      final bool skipBuild = Platform.environment['CRAWLABLE_E2E_SKIP_FLUTTER_BUILD'] == '1';
      final ProcessResult result = await Process.run(
        'dart',
        <String>['run', 'crawlable', 'build', if (skipBuild) '--no-flutter-build'],
        workingDirectory: example,
        runInShell: true,
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
      expect('${result.stdout}', contains('8 pages prerendered'));

      final String home = read('index.html');
      expect(home, contains('<title>Sunday Bakery · Sourdough and pastries in Mill Lane</title>'));
      expect(home, contains('<h1>Bread worth getting up for</h1>'));
      expect(home, contains('"@type":"Bakery"'));
      expect(home, contains('<meta property="og:image" content="https://sunday-bakery.example/images/og.png">'));

      final String menu = read('menu/index.html');
      expect(menu, contains('<h1>Menu</h1>'));
      expect(menu, contains('<a href="/menu/dark-rye">Dark rye'));
      expect(menu, contains('<ul>'));
      expect(menu, isNot(contains('Demo site for the crawlable package.')), reason: 'Seo.skip content');

      final String item = read('menu/cardamom-bun/index.html');
      expect(item, contains('<article>'));
      expect(item, contains('<li>· Cardamom</li>'));
      expect(item, contains('"@type":"Product"'));

      final String fa = read('fa/index.html');
      expect(fa, contains('<html lang="fa" dir="rtl">'));
      expect(fa, contains('<h1>نانی که ارزش زود بیدار شدن دارد</h1>'));

      expect(read('sitemap.xml'), contains('<loc>https://sunday-bakery.example/menu/olive-focaccia</loc>'));
      expect(read('robots.txt'), contains('Sitemap: https://sunday-bakery.example/sitemap.xml'));
      expect(read('404.html'), contains('<meta name="robots" content="noindex">'));
      expect(File('$web/old-menu/index.html').existsSync(), isFalse, reason: 'redirects are not pages');

      final Map<String, Object?> report = (jsonDecode(
        File('$example/build/crawlable-report.json').readAsStringSync(),
      ) as Map<Object?, Object?>).cast<String, Object?>();
      expect((report['pages']! as List<Object?>).length, 8);
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 10)),
  );

  test(
    'visitors still get the Flutter app, crawlers without JavaScript get the text',
    () async {
      final HttpServer server = await serveStatic(web);
      final String origin = 'http://127.0.0.1:${server.port}';
      final Chrome chrome = await Chrome.launch(executable: findChrome()!);
      try {
        final ChromeTab visitor = await chrome.newTab(width: 1280, height: 900, prerender: false);
        await visitor.navigate('$origin/menu', timeout: const Duration(seconds: 30));
        final Object? state = await visitor.evaluate('''
        (async () => {
          for (let i = 0; i < 300 && !document.documentElement.hasAttribute('data-crawlable-booted'); i++) {
            await new Promise((r) => setTimeout(r, 100));
          }
          const content = document.getElementById('crawlable-content');
          const box = content.getBoundingClientRect();
          return {
            booted: document.documentElement.hasAttribute('data-crawlable-booted'),
            flutter: !!document.querySelector('flutter-view'),
            hidden: content.getAttribute('aria-hidden'),
            width: box.width,
            title: document.title,
          };
        })()''', timeout: const Duration(seconds: 40));
        final Map<Object?, Object?> s = state! as Map<Object?, Object?>;
        expect(s['booted'], isTrue);
        expect(s['flutter'], isTrue);
        expect(s['hidden'], 'true');
        expect(s['width'], lessThanOrEqualTo(1));
        expect(s['title'], 'Menu · Sunday Bakery');
        if (Platform.environment['CRAWLABLE_SCREENSHOTS'] case final String dir) {
          await Future<void>.delayed(const Duration(seconds: 1));
          await visitor.screenshot('$dir/visitor-menu.png');
        }
        await visitor.close();

        final ChromeTab crawler = await chrome.newTab(width: 1280, height: 900, prerender: false, javascript: false);
        await crawler.navigate('$origin/menu/dark-rye', timeout: const Duration(seconds: 30));
        final Object? text = await crawler.evaluate('document.body.textContent', timeout: const Duration(seconds: 10));
        expect('$text', contains('A dense, malty rye with sunflower seeds'));
        expect('$text', contains('Wholegrain rye'));
        await crawler.close();
      } finally {
        await chrome.close();
        await server.close(force: true);
      }
    },
    skip: !enabled,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

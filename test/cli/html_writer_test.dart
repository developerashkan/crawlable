import 'package:crawlable/src/cli/html_writer.dart';
import 'package:crawlable/src/seo_meta.dart';
import 'package:flutter_test/flutter_test.dart';

const String shell = '''
<!DOCTYPE html>
<html>
<head>
  <base href="/">
  <meta charset="UTF-8">
  <meta name="description" content="A new Flutter project.">
  <title>example</title>
  <link rel="manifest" href="manifest.json">
</head>
<body>
  <script src="flutter_bootstrap.js" async></script>
</body>
</html>
''';

void main() {
  final Uri base = Uri.parse('https://example.com');

  String page({SeoMeta meta = const SeoMeta(), String content = '<h1>Hi</h1>', Preboot preboot = Preboot.hidden}) {
    return renderPage(
      shell: shell,
      route: '/menu',
      meta: meta,
      content: content,
      direction: 'ltr',
      baseUrl: base,
      preboot: preboot,
    );
  }

  test('writes title, description, canonical and previews', () {
    final String html = page(
      meta: const SeoMeta(
        title: 'Menu · Bakery',
        description: 'What we bake.',
        image: '/images/og.png',
        siteName: 'Bakery',
        locale: 'en-GB',
      ),
    );
    expect(html, contains('<title>Menu · Bakery</title>'));
    expect(html, isNot(contains('<title>example</title>')));
    expect(html, isNot(contains('A new Flutter project.')));
    expect(html, contains('<meta name="description" content="What we bake.">'));
    expect(html, contains('<link rel="canonical" href="https://example.com/menu">'));
    expect(html, contains('<meta property="og:url" content="https://example.com/menu">'));
    expect(html, contains('<meta property="og:image" content="https://example.com/images/og.png">'));
    expect(html, contains('<meta property="og:locale" content="en_GB">'));
    expect(html, contains('<meta name="twitter:card" content="summary_large_image">'));
    expect(html, contains('<html lang="en-GB" dir="ltr">'));
    expect(html, contains('<base href="/">'));
    expect(html, contains('flutter_bootstrap.js'));
  });

  test('puts the content first in the body', () {
    final String html = page(content: '<h1>Menu</h1>\n<p>Bread</p>');
    final int body = html.indexOf('<body>');
    final int content = html.indexOf('<div id="crawlable-content" data-crawlable-route="/menu">');
    expect(content, greaterThan(body));
    expect(content, lessThan(html.indexOf('flutter_bootstrap.js')));
    expect(html, contains('  <h1>Menu</h1>\n  <p>Bread</p>'));
  });

  test('json-ld cannot close its script tag', () {
    final String html = page(
      meta: const SeoMeta(
        jsonLd: <Map<String, Object?>>[
          <String, Object?>{'name': '</script><script>alert(1)</script>'},
        ],
      ),
    );
    expect(html, isNot(contains('</script><script>alert(1)')));
    expect(html, contains(r'\u003c/script>'));
  });

  test('attributes are escaped', () {
    final String html = page(
      meta: const SeoMeta(title: 'Tom "&" Jerry <3', description: 'a "quote"'),
    );
    expect(html, contains('<title>Tom "&amp;" Jerry &lt;3</title>'));
    expect(html, contains('content="a &quot;quote&quot;"'));
  });

  test('noindex, keywords and extra tags', () {
    final String html = page(
      meta: const SeoMeta(noIndex: true, keywords: <String>['bread', 'rye'], extra: <String, String>{'og:price': '5'}),
    );
    expect(html, contains('<meta name="robots" content="noindex">'));
    expect(html, contains('<meta name="keywords" content="bread, rye">'));
    expect(html, contains('<meta property="og:price" content="5">'));
  });

  test('right-to-left pages', () {
    final String html = renderPage(
      shell: shell,
      route: '/fa',
      meta: const SeoMeta(locale: 'fa'),
      content: '<h1>سلام</h1>',
      direction: 'rtl',
      baseUrl: base,
    );
    expect(html, contains('<html lang="fa" dir="rtl">'));
  });

  test('running twice gives the same page', () {
    final String once = page(meta: const SeoMeta(title: 'A'));
    final String twice = renderPage(
      shell: once,
      route: '/menu',
      meta: const SeoMeta(title: 'A'),
      content: '<h1>Hi</h1>',
      direction: 'ltr',
      baseUrl: base,
    );
    expect(twice, once);
    expect('crawlable-content'.allMatches(twice).length, 'crawlable-content'.allMatches(once).length);
  });

  test('preboot visible adds the reading styles', () {
    expect(page(preboot: Preboot.visible), contains('html:not([data-crawlable-booted]) #crawlable-content'));
    expect(page(), isNot(contains('html:not([data-crawlable-booted])')));
  });

  test('urls under a base path', () {
    final Uri sub = Uri.parse('https://example.github.io/site/');
    expect(urlForRoute(sub, '/'), 'https://example.github.io/site/');
    expect(urlForRoute(sub, '/menu'), 'https://example.github.io/site/menu');
    expect(urlForRoute(Uri.parse('https://example.com'), '/menu'), 'https://example.com/menu');
    expect(urlForRoute(sub, '/menu', trailingSlash: true), 'https://example.github.io/site/menu/');
    expect(urlForRoute(sub, '/', trailingSlash: true), 'https://example.github.io/site/');
    expect(urlForRoute(sub, '/sitemap.xml', trailingSlash: true), 'https://example.github.io/site/sitemap.xml');
  });

  test('sitemap and robots', () {
    final String xml = renderSitemap(<String>[
      'https://example.com/',
      'https://example.com/a?b&c',
    ], lastModified: DateTime.utc(2026, 12, 8));
    expect(xml, contains('<loc>https://example.com/</loc><lastmod>2026-12-08</lastmod>'));
    expect(xml, contains('<loc>https://example.com/a?b&amp;c</loc>'));
    expect(
      renderRobots(sitemapUrl: 'https://example.com/sitemap.xml'),
      'User-agent: *\nAllow: /\nSitemap: https://example.com/sitemap.xml\n',
    );
  });

  test('a subfolder site prefixes links and resolves previews under it', () {
    final String html = renderPage(
      shell: shell.replaceFirst('<base href="/">', '<base href="/shop/">'),
      route: '/menu',
      meta: const SeoMeta(image: '/images/og.png'),
      content: '<a href="/menu/rye">Rye</a> <a href="/shop/story">Story</a> <a href="//cdn.example/x">CDN</a> <a href="https://x.dev/">X</a>',
      direction: 'ltr',
      baseUrl: Uri.parse('https://me.github.io/shop/'),
      basePath: '/shop/',
    );
    expect(html, contains('<a href="/shop/menu/rye">Rye</a>'));
    expect(html, contains('<a href="/shop/story">Story</a>'));
    expect(html, contains('<a href="//cdn.example/x">CDN</a>'));
    expect(html, contains('<a href="https://x.dev/">X</a>'));
    expect(html, contains('<link rel="canonical" href="https://me.github.io/shop/menu">'));
    expect(html, contains('<meta property="og:image" content="https://me.github.io/shop/images/og.png">'));
  });
}

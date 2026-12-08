import 'package:crawlable/src/cli/routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final List<Uri> origins = <Uri>[Uri.parse('http://127.0.0.1:5000'), Uri.parse('https://example.com')];

  group('normalizeRoute', () {
    test('adds a leading slash and drops trailing slash, query and fragment', () {
      expect(normalizeRoute(''), '/');
      expect(normalizeRoute('/'), '/');
      expect(normalizeRoute('about/'), '/about');
      expect(normalizeRoute('/blog//post?x=1#top'), '/blog/post');
      expect(normalizeRoute('/./a'), '/a');
    });
  });

  group('resolveLink', () {
    test('resolves relative and absolute links on this site', () {
      expect(resolveLink('/menu', fromRoute: '/', siteOrigins: origins).route, '/menu');
      expect(resolveLink('dark-rye', fromRoute: '/menu/', siteOrigins: origins).route, '/menu/dark-rye');
      expect(resolveLink('https://example.com/story/', fromRoute: '/', siteOrigins: origins).route, '/story');
      expect(resolveLink('http://127.0.0.1:5000/fa?ref=nav', fromRoute: '/', siteOrigins: origins).route, '/fa');
    });

    test('ignores other sites, files and non-page links', () {
      expect(resolveLink('https://other.com/x', fromRoute: '/', siteOrigins: origins).route, isNull);
      expect(resolveLink('/images/og.png', fromRoute: '/', siteOrigins: origins).route, isNull);
      expect(resolveLink('mailto:hi@example.com', fromRoute: '/', siteOrigins: origins).route, isNull);
      expect(resolveLink('tel:+44123', fromRoute: '/', siteOrigins: origins).route, isNull);
      expect(resolveLink('javascript:void(0)', fromRoute: '/', siteOrigins: origins).route, isNull);
      expect(resolveLink('', fromRoute: '/', siteOrigins: origins).route, isNull);
    });

    test('spots hash routes', () {
      final LinkTarget link = resolveLink('/#/menu', fromRoute: '/', siteOrigins: origins);
      expect(link.route, isNull);
      expect(link.isHashRoute, isTrue);
      expect(resolveLink('#section', fromRoute: '/a', siteOrigins: origins).route, '/a');
    });
  });

  group('outputPathFor', () {
    test('maps routes to index files', () {
      expect(outputPathFor('/'), 'index.html');
      expect(outputPathFor('/about'), 'about/index.html');
      expect(outputPathFor('/menu/dark-rye/'), 'menu/dark-rye/index.html');
    });

    test('decodes non-Latin slugs', () {
      expect(outputPathFor('/fa/%D9%86%D8%A7%D9%86'), 'fa/نان/index.html');
    });

    test('refuses unsafe paths', () {
      expect(outputPathFor('/a/%2e%2e/b'), isNull);
      expect(outputPathFor('/a%2Fb'), isNull);
      expect(outputPathFor('/c:'), isNull);
      expect(outputPathFor('/%E0%A4%A'), isNull);
    });
  });

  group('matchesGlob', () {
    test('single and double stars', () {
      expect(matchesGlob('/admin/users', '/admin/*'), isTrue);
      expect(matchesGlob('/admin/users/1', '/admin/*'), isFalse);
      expect(matchesGlob('/admin/users/1', '/admin/**'), isTrue);
      expect(matchesGlob('/blog/draft-1', '/blog/draft-*'), isTrue);
      expect(matchesGlob('/blog/post', '/blog/draft-*'), isFalse);
      expect(matchesGlob('/about', '/about'), isTrue);
    });
  });

  group('base path', () {
    test('basePathOf reads <base href>', () {
      expect(basePathOf('<base href="/">'), '/');
      expect(basePathOf('<base href="/shop/">'), '/shop/');
      expect(basePathOf('<base href="shop">'), '/shop/');
      expect(basePathOf('<head></head>'), '/');
    });

    test('routeFromPath drops the base', () {
      expect(routeFromPath('/shop/menu', '/shop/'), '/menu');
      expect(routeFromPath('/shop', '/shop/'), '/');
      expect(routeFromPath('/menu', '/shop/'), '/menu');
      expect(routeFromPath('/shopping', '/shop/'), '/shopping');
      expect(routeFromPath('/menu', '/'), '/menu');
    });

    test('links under the base resolve to app routes', () {
      final List<Uri> sub = <Uri>[Uri.parse('http://127.0.0.1:5000'), Uri.parse('https://me.github.io/shop/')];
      expect(resolveLink('/menu', fromRoute: '/', siteOrigins: sub, basePath: '/shop/').route, '/menu');
      expect(
        resolveLink('https://me.github.io/shop/story', fromRoute: '/', siteOrigins: sub, basePath: '/shop/').route,
        '/story',
      );
    });
  });
}

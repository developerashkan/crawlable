import 'package:crawlable/crawlable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(Crawlable.reset);

  testWidgets('nested pages merge field by field, inner wins', (WidgetTester tester) async {
    await tester.pumpWidget(
      Seo.page(
        siteName: 'Bakery',
        locale: 'en',
        title: 'Bakery',
        child: Seo.page(
          title: 'Menu',
          description: 'What we bake.',
          jsonLd: const <Map<String, Object?>>[
            <String, Object?>{'@type': 'Menu'},
          ],
          child: const SizedBox(),
        ),
      ),
    );
    final SeoMeta meta = Crawlable.meta;
    expect(meta.title, 'Menu');
    expect(meta.siteName, 'Bakery');
    expect(meta.locale, 'en');
    expect(meta.description, 'What we bake.');
    expect(meta.jsonLd, hasLength(1));
  });

  testWidgets('a page leaves when its route leaves', (WidgetTester tester) async {
    final GlobalKey<NavigatorState> nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: Seo.page(title: 'Home', child: const SizedBox()),
      ),
    );
    expect(Crawlable.meta.title, 'Home');
    nav.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Seo.page(title: 'About', child: const SizedBox()),
      ),
    );
    await tester.pumpAndSettle();
    expect(Crawlable.meta.title, 'About');
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(Crawlable.meta.title, 'Home');
  });

  test('json round trip', () {
    const SeoMeta meta = SeoMeta(
      title: 'T',
      description: 'D',
      image: 'https://x/i.png',
      canonical: '/t',
      type: 'article',
      siteName: 'S',
      locale: 'fa',
      direction: 'rtl',
      keywords: <String>['a', 'b'],
      noIndex: true,
      jsonLd: <Map<String, Object?>>[
        <String, Object?>{'@type': 'Thing'},
      ],
      extra: <String, String>{'twitter:card': 'summary'},
    );
    final SeoMeta back = SeoMeta.fromJson(meta.toJson());
    expect(back.toJson(), meta.toJson());
  });
}

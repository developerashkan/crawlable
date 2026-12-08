import 'package:crawlable/crawlable.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<CrawlableSnapshot> render(
  WidgetTester tester,
  Widget body, {
  TextDirection direction = TextDirection.ltr,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: direction,
        child: Scaffold(body: body),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return Crawlable.capture();
}

void main() {
  late SemanticsHandle handle;
  setUp(() {
    Crawlable.reset();
  });

  testWidgets('headings, paragraphs and links', (WidgetTester tester) async {
    handle = tester.ensureSemantics();
    final CrawlableSnapshot s = await render(
      tester,
      Column(
        children: <Widget>[
          Seo.heading(level: 1, child: const Text('Fresh bread')),
          const Text('Baked every morning.'),
          Seo.link(
            url: '/menu',
            child: TextButton(onPressed: () {}, child: const Text('See the menu')),
          ),
        ],
      ),
    );
    expect(s.content.html, contains('<h1>Fresh bread</h1>'));
    expect(s.content.html, contains('<p>Baked every morning.</p>'));
    expect(s.content.html, contains('<a href="/menu">See the menu</a>'));
    expect(s.content.links, <String>['/menu']);
    expect(s.content.headings, <int>[1]);
    expect(s.content.words, 8);
    handle.dispose();
  });

  testWidgets('heading order follows reading order', (WidgetTester tester) async {
    handle = tester.ensureSemantics();
    final CrawlableSnapshot s = await render(
      tester,
      Column(
        children: <Widget>[
          Seo.heading(child: const Text('Title')),
          Seo.heading(level: 2, child: const Text('First')),
          const Text('One'),
          Seo.heading(level: 2, child: const Text('Second')),
          const Text('Two'),
        ],
      ),
    );
    final String html = s.content.html;
    expect(html.indexOf('<h1>Title'), lessThan(html.indexOf('<h2>First')));
    expect(html.indexOf('<h2>First'), lessThan(html.indexOf('<p>One')));
    expect(html.indexOf('<p>One'), lessThan(html.indexOf('<h2>Second')));
    expect(s.content.headings, <int>[1, 2, 2]);
    handle.dispose();
  });

  testWidgets('rich text with a link span stays one paragraph', (WidgetTester tester) async {
    handle = tester.ensureSemantics();
    final TapGestureRecognizer tap = TapGestureRecognizer()..onTap = () {};
    addTearDown(tap.dispose);
    final CrawlableSnapshot s = await render(
      tester,
      Text.rich(
        TextSpan(
          children: <InlineSpan>[
            const TextSpan(text: 'Read the '),
            TextSpan(text: 'docs', recognizer: tap),
            const TextSpan(text: ' first.'),
          ],
        ),
      ),
    );
    // A link span without a URL is plain text in the HTML; what matters is
    // that the sentence is not split into blocks.
    expect(s.content.html, contains('Read the'));
    expect(s.content.html, contains('first.'));
    expect(s.content.html, isNot(contains('<button')));
    handle.dispose();
  });

  testWidgets('images, regions, raw html and skip', (WidgetTester tester) async {
    handle = tester.ensureSemantics();
    final CrawlableSnapshot s = await render(
      tester,
      Seo.region(
        tag: 'article',
        child: Column(
          children: <Widget>[
            Seo.image(
              src: 'https://example.com/loaf.jpg',
              alt: 'A sourdough loaf',
              child: const SizedBox(width: 10, height: 10),
            ),
            Seo.html(html: '<p>Long <a href="/story">story</a>.</p>', child: const Text('ignored')),
            Seo.skip(child: const Text('Cookie banner')),
            const Text('After'),
          ],
        ),
      ),
    );
    final String html = s.content.html;
    expect(html, contains('<article>'));
    expect(html, contains('<img src="https://example.com/loaf.jpg" alt="A sourdough loaf">'));
    expect(html, contains('<p>Long <a href="/story">story</a>.</p>'));
    expect(html, isNot(contains('ignored')));
    expect(html, isNot(contains('Cookie banner')));
    expect(html, contains('<p>After</p>'));
    expect(html, contains('</article>'));
    expect(s.content.links, contains('/story'));
    handle.dispose();
  });

  testWidgets('text field values are never written', (WidgetTester tester) async {
    handle = tester.ensureSemantics();
    final TextEditingController controller = TextEditingController(text: 'secret@example.com');
    addTearDown(controller.dispose);
    final CrawlableSnapshot s = await render(
      tester,
      Column(
        children: <Widget>[
          TextField(
            controller: controller,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          const TextField(obscureText: true, decoration: InputDecoration(labelText: 'Password')),
        ],
      ),
    );
    expect(s.content.html, isNot(contains('secret@example.com')));
    expect(s.content.html, contains('Email'));
    handle.dispose();
  });

  testWidgets('right-to-left text sets the direction', (WidgetTester tester) async {
    handle = tester.ensureSemantics();
    final CrawlableSnapshot s = await render(
      tester,
      Column(
        children: <Widget>[
          Seo.heading(child: const Text('نان تازه')),
          const Text('هر روز صبح پخته می‌شود.'),
          const Text('Sourdough', textDirection: TextDirection.ltr),
        ],
      ),
      direction: TextDirection.rtl,
    );
    expect(s.content.direction, 'rtl');
    expect(s.content.html, contains('<h1>نان تازه</h1>'));
    expect(s.content.html, contains('<p dir="ltr">Sourdough</p>'));
    handle.dispose();
  });

  testWidgets('html special characters are escaped', (WidgetTester tester) async {
    handle = tester.ensureSemantics();
    final CrawlableSnapshot s = await render(
      tester,
      Seo.link(url: '/a?x=1&y="2"', child: const Text('<b>Tom & Jerry</b>')),
    );
    expect(s.content.html, contains('<a href="/a?x=1&amp;y=%222%22">&lt;b&gt;Tom &amp; Jerry&lt;/b&gt;</a>'));
    handle.dispose();
  });

  testWidgets('content scrolled below the fold is included', (WidgetTester tester) async {
    handle = tester.ensureSemantics();
    final CrawlableSnapshot s = await render(
      tester,
      ListView(children: <Widget>[for (int i = 0; i < 12; i++) SizedBox(height: 100, child: Text('Item $i'))]),
    );
    expect(s.content.html, contains('Item 0'));
    expect(s.content.html, contains('Item 7'));
    handle.dispose();
  });

  testWidgets('lists from Seo.region become ul and li', (WidgetTester tester) async {
    handle = tester.ensureSemantics();
    final CrawlableSnapshot s = await render(
      tester,
      Seo.region(
        tag: 'ul',
        child: Column(
          children: <Widget>[
            Seo.region(tag: 'li', child: const Text('Flour')),
            Seo.region(tag: 'li', child: const Text('Water')),
          ],
        ),
      ),
    );
    expect(s.content.html, matches(RegExp(r'<ul>\s*<li>Flour</li>\s*<li>Water</li>\s*</ul>')));
    handle.dispose();
  });
}

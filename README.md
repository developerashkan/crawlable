# crawlable

**Make Flutter web apps readable by Google, link previews and AI crawlers.** One command prerenders every route of your app to real, semantic HTML, built from the semantics tree Flutter already makes for screen readers. Your app still runs as before.

[![pub package](https://img.shields.io/pub/v/crawlable.svg)](https://pub.dev/packages/crawlable)
[![CI](https://github.com/developerashkan/crawlable/actions/workflows/ci.yml/badge.svg)](https://github.com/developerashkan/crawlable/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-171717.svg)](LICENSE)

![Left: the HTML of a normal Flutter web build, with no text, links or headings. Right: the same page after crawlable build, with its title, description, preview image, navigation, heading and menu as HTML.](https://raw.githubusercontent.com/developerashkan/crawlable/main/doc/hero.gif)

**Live demo:** [developerashkan.github.io/crawlable](https://developerashkan.github.io/crawlable/menu/). It's a Flutter app; open *view-source* on any page.

## The problem

A Flutter web app draws to a canvas. Its HTML is one `<script>` tag. So:

- **Link previews** (Telegram, WhatsApp, X, Slack, LinkedIn, iMessage) read the raw HTML and show *"A new Flutter project."* for every page.
- **AI search crawlers** such as GPTBot, ClaudeBot and PerplexityBot don't run JavaScript, so your content doesn't exist for them.
- **Google** can render JavaScript, but it renders late, and a canvas has no headings, links or text to index.

This is [flutter/flutter#46789](https://github.com/flutter/flutter/issues/46789), open since 2019, and one of the most upvoted issues in the Flutter repository. `crawlable` fixes it at build time, without changing how your app runs.

## Quick start

**1. Add the package**

```sh
flutter pub add crawlable
```

**2. Initialize it, and use path URLs**

```dart
import 'package:crawlable/crawlable.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

void main() {
  usePathUrlStrategy(); // /menu, not /#/menu
  Crawlable.ensureInitialized();
  runApp(const MyApp());
}
```

**3. Describe your pages**

```dart
Seo.page(
  title: 'Menu · Sunday Bakery',
  description: 'Sourdough, rye, buns and pastries baked today.',
  image: '/images/og.png',
  child: Column(children: [
    Seo.heading(child: Text('Menu')),               // <h1>
    Text('Baked fresh each morning.'),              // <p>, automatically
    Seo.link(
      url: '/menu/dark-rye',                        // <a href>
      child: TextButton(onPressed: () => context.go('/menu/dark-rye'), child: Text('Dark rye')),
    ),
  ]),
)
```

**4. Build**

```sh
dart run crawlable build --base-url https://your.site
```

It runs `flutter build web`, opens every route in headless Chrome, follows links to find more, and writes each one next to your app:

```
build/web/
├── index.html                  ← /        with its own <title>, meta, Open Graph, content
├── menu/index.html             ← /menu
├── menu/dark-rye/index.html    ← /menu/dark-rye
├── sitemap.xml
├── robots.txt
└── 404.html                    ← app shell for every other route
```

Deploy `build/web` as usual. Visitors get the Flutter app; crawlers get the page.

```
Prerendering  http://127.0.0.1:53969/ with chrome.exe
  ✓ / 110 words, 8 links
  ✓ /menu/country-sourdough 77 words, 4 links
  ✓ /menu/dark-rye 66 words, 4 links
  ✓ /fa 68 words, 5 links
  ✓ /story 106 words, 4 links
  ✓ /menu 92 words, 8 links
  …

8 pages prerendered in 20.9s
Report: build/crawlable-report.json
```

## How it works

Flutter already describes every screen for screen readers: which text is a heading, which widget is a link and where it goes, what an image shows, in what order and direction it all reads. `crawlable` turns that **semantics tree** into HTML.

1. The CLI serves your build locally and opens each route in headless Chrome with a flag set.
2. `Crawlable.ensureInitialized()` sees the flag, turns semantics on, waits until the page has settled (first frame, tracked futures, no pending frames), and serializes the tree.
3. The CLI writes the result into a copy of your `index.html` for that route, with the head tags from `Seo.page`, and adds the links it found to the queue.

Most of a page needs nothing from you. `Text`, buttons, list tiles, `Semantics` labels and `Tooltip`s come through on their own. The `Seo` widgets only add what Flutter can't know, such as a heading level, a link's URL or an image's URL. Each of them adds semantics, so they improve accessibility too.

## API

| | Becomes | Use it for |
|---|---|---|
| `Seo.page(title:, description:, image:, canonical:, type:, siteName:, locale:, direction:, keywords:, noIndex:, jsonLd:, extra:)` | `<title>`, meta, Open Graph, Twitter card, canonical, JSON-LD | Each route. Nest one at the top for site-wide values. |
| `Seo.heading(level: 1, child:)` | `<h1>`–`<h6>` | Titles and section headings |
| `Seo.link(url:, child:)` | `<a href>` | Anything that navigates. Handle the tap as usual. |
| `Seo.image(src:, alt:, child:)` | `<img src alt>` | Images worth indexing |
| `Seo.region(tag: 'article', child:)` | `<article>`, `<nav>`, `<main>`, `<ul>`, `<li>`, … | Page structure |
| `Seo.html(html:, child:)` | your HTML | Content you already have as HTML, such as rendered Markdown |
| `Seo.skip(child:)` | nothing | Cookie banners, decoration |
| `Crawlable.track(future)` | | Data the page must wait for before it's captured |

Values typed into text fields are never written, and obscured fields are skipped. Right-to-left pages get `dir="rtl"` on their own.

## Configuration

Flags, or the same keys in a `crawlable.yaml` next to `pubspec.yaml`:

```yaml
base_url: https://your.site      # canonical URLs, absolute preview images, sitemap
routes: [/, /pricing]            # where to start; links are followed from here
exclude: [/admin/**, /account/*] # never prerender these
preboot: hidden                  # or visible: show the HTML as a plain page until Flutter draws
trailing_slash: false            # true for hosts that redirect /menu to /menu/
flutter_args: [--wasm]           # passed to flutter build web
```

`dart run crawlable build --help` lists everything: `--no-crawl`, `--max-pages`, `--concurrency`, `--viewport`, `--timeout`, `--strict` (fail on warnings), `--no-flutter-build`, `--build-dir`, `--chrome`.

The build checks every page and warns about missing titles and descriptions, missing or repeated `<h1>`, duplicate titles across pages, thin content (usually data that wasn't awaited), images without URLs and hash URLs. A JSON report goes to `build/crawlable-report.json`.

## Hosting

The output is static files, so any host works.

| Host | Notes |
|---|---|
| Firebase Hosting, Netlify, Vercel, Cloudflare Pages | Keep your single-page-app rewrite to `/index.html`. Prerendered pages are real files, and hosts serve those before applying rewrites. |
| GitHub Pages | Build with `--flutter-arg=--base-href=/repo/`, pass `--base-url https://you.github.io/repo/ --trailing-slash`. `404.html` handles other routes. See [`demo.yml`](.github/workflows/demo.yml). |
| nginx, Caddy, S3 | `try_files $uri $uri/index.html /index.html;` or the equivalent. |

## FAQ

**Is this cloaking?** No. Cloaking means showing crawlers different content from users, usually by checking the user agent. `crawlable` serves the same file to everyone, and the HTML is generated from what the app actually shows on screen. The HTML stays in the document, visually hidden, as the text equivalent of the canvas. That's the same job Flutter's own accessibility DOM does.

**Doesn't Google run JavaScript anyway?** It does, eventually. Link previews and most AI crawlers don't. And even when Google renders the app, a canvas gives it no headings or link structure to work with.

**What about content that loads from an API?** Wrap the request in `Crawlable.track(...)`. The snapshot waits for it, up to `--timeout`.

**Long lists?** Lazy lists only build what's near the screen. The prerender viewport is 1280×2400 by default; raise it with `--viewport`, or give the page a `Seo.html` summary.

**Does it slow my app down?** No. Outside the prerenderer, the runtime only keeps `document.title` and the meta tags in sync as routes change. It doesn't turn on semantics. On mobile and desktop it does nothing.

**CanvasKit, skwasm, `--wasm`?** All of them. The HTML comes from the framework's semantics, not the renderer.

## Limitations

- Routes must be reachable by a link from your start routes, or listed in `routes`.
- Content that depends on the visitor (signed-in state, cart) is prerendered as a signed-out visitor would see it.
- Text drawn with `CustomPaint` has no semantics unless you give it a `Semantics` label.
- Needs Chrome, Chromium or Edge on the build machine (GitHub's Ubuntu runners have it).
- Tested with Flutter 3.47.

## Example

[`example/`](example) is a small bakery site in English and Persian (right-to-left), with `go_router`, a page that loads its data asynchronously, JSON-LD and a redirect. `test/e2e_test.dart` builds it, prerenders it, and then checks it twice in Chrome: once as a visitor, where the Flutter app must still boot, and once as a crawler with JavaScript off, where the text must be there.

## License

MIT

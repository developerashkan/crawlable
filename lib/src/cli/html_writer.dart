import 'dart:convert';

import '../html_escape.dart';
import '../seo_meta.dart';

/// How the prerendered content behaves in the browser before Flutter draws.
enum Preboot {
  /// Present in the document for crawlers, visually hidden the whole time.
  hidden,

  /// Shown as a plain readable page until Flutter's first frame, then hidden.
  /// Visitors see text at once instead of a blank screen.
  visible,
}

const String _headStart = '<!-- crawlable:head -->';
const String _headEnd = '<!-- /crawlable:head -->';
const String _contentEnd = '<!-- /crawlable:content -->';

const String _hiddenCss =
    '#crawlable-content{position:absolute;width:1px;height:1px;margin:-1px;padding:0;overflow:hidden;'
    'clip:rect(0 0 0 0);clip-path:inset(50%);white-space:nowrap;border:0}';

const String _visibleCss =
    'html:not([data-crawlable-booted]) #crawlable-content{position:static;width:auto;height:auto;'
    'max-width:44rem;margin:0 auto;padding:2.5rem 1.25rem;overflow:visible;clip:auto;clip-path:none;'
    'white-space:normal;font:17px/1.65 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;color:#1d1d1f}'
    'html:not([data-crawlable-booted]) #crawlable-content img{max-width:100%;height:auto}';

/// Removes everything an earlier `crawlable build` added to [html], so a
/// build can be prerendered again without stacking content.
String stripCrawlable(String html) {
  return html
      .replaceAll(RegExp(r'\n?[ \t]*<!-- crawlable:head -->[\s\S]*?<!-- /crawlable:head -->'), '')
      .replaceAll(RegExp(r'\n?<div id="crawlable-content"[\s\S]*?<!-- /crawlable:content -->'), '');
}

String? _absolute(String? url, Uri? baseUrl) {
  if (url == null || baseUrl == null) {
    return url;
  }
  // A root-relative URL means the root of the app, which may sit in a
  // subfolder of the site.
  if (url.startsWith('/') && !url.startsWith('//')) {
    return urlForRoute(baseUrl, url);
  }
  return baseUrl.resolve(url).toString();
}

/// The absolute URL of [route] under [baseUrl], keeping any path the base
/// URL has (for sites served from a subfolder).
///
/// With [trailingSlash], page routes end in `/` (`/menu/`); file paths
/// such as `/sitemap.xml` never do.
String urlForRoute(Uri baseUrl, String route, {bool trailingSlash = false}) {
  final String basePath = baseUrl.path.endsWith('/') ? baseUrl.path : '${baseUrl.path}/';
  final String relative = route == '/' ? '' : route.substring(1);
  final bool slash = trailingSlash && relative.isNotEmpty && !relative.split('/').last.contains('.');
  return baseUrl.replace(path: '$basePath$relative${slash ? '/' : ''}').toString();
}

String _metaTag(String key, String value) {
  final bool property = key.startsWith('og:');
  return '<meta ${property ? 'property' : 'name'}="${escapeAttribute(key)}" content="${escapeAttribute(value)}">';
}

/// Writes one route's page: [shell] (the build's `index.html`) with the
/// route's head tags and its prerendered [content].
String renderPage({
  required String shell,
  required String route,
  required SeoMeta meta,
  required String content,
  required String direction,
  Uri? baseUrl,
  Preboot preboot = Preboot.hidden,
  String basePath = '/',
  bool trailingSlash = false,
}) {
  String html = stripCrawlable(shell);
  if (basePath != '/') {
    content = prefixLinks(content, basePath);
  }

  final String? lang = meta.locale;
  final String dir = meta.direction ?? direction;
  html = html.replaceFirstMapped(RegExp(r'<html([^>]*)>', caseSensitive: false), (Match m) {
    final String attributes = m
        .group(1)!
        .replaceAll(RegExp(r'''\s(lang|dir)\s*=\s*("[^"]*"|'[^']*'|\S+)''', caseSensitive: false), '');
    return '<html$attributes${lang != null ? ' lang="${escapeAttribute(lang)}"' : ''} dir="${escapeAttribute(dir)}">';
  });

  // Tags this page sets replace the ones in the shell.
  html = html.replaceAll(
    RegExp(
      r'''\s*<meta\s+(?:name|property)\s*=\s*["'](?:description|keywords|robots|og:[^"']*|twitter:[^"']*)["'][^>]*>''',
      caseSensitive: false,
    ),
    '',
  );
  html = html.replaceAll(RegExp(r'''\s*<link\s+rel\s*=\s*["']canonical["'][^>]*>''', caseSensitive: false), '');

  final String? title = meta.title;
  if (title != null) {
    final RegExp titleTag = RegExp(r'<title>[\s\S]*?</title>', caseSensitive: false);
    final String tag = '<title>${escapeText(title)}</title>';
    html = titleTag.hasMatch(html) ? html.replaceFirst(titleTag, tag) : html.replaceFirst('</head>', '  $tag\n</head>');
  }

  final String? pageUrl = meta.canonical != null
      ? _absolute(meta.canonical, baseUrl)
      : (baseUrl != null ? urlForRoute(baseUrl, route, trailingSlash: trailingSlash) : null);
  final String? image = _absolute(meta.image, baseUrl);

  final List<String> head = <String>[
    _headStart,
    if (meta.description != null) _metaTag('description', meta.description!),
    if (meta.keywords.isNotEmpty) _metaTag('keywords', meta.keywords.join(', ')),
    if (meta.noIndex) _metaTag('robots', 'noindex'),
    if (pageUrl != null) '<link rel="canonical" href="${escapeAttribute(pageUrl)}">',
    if (title != null) _metaTag('og:title', title),
    if (meta.description != null) _metaTag('og:description', meta.description!),
    _metaTag('og:type', meta.type ?? 'website'),
    if (pageUrl != null) _metaTag('og:url', pageUrl),
    if (image != null) _metaTag('og:image', image),
    if (meta.siteName != null) _metaTag('og:site_name', meta.siteName!),
    if (lang != null) _metaTag('og:locale', lang.replaceAll('-', '_')),
    _metaTag('twitter:card', image != null ? 'summary_large_image' : 'summary'),
    if (title != null) _metaTag('twitter:title', title),
    if (meta.description != null) _metaTag('twitter:description', meta.description!),
    if (image != null) _metaTag('twitter:image', image),
    for (final MapEntry<String, String> e in meta.extra.entries) _metaTag(e.key, e.value),
    for (final Map<String, Object?> block in meta.jsonLd)
      '<script type="application/ld+json" data-crawlable-jsonld>${jsonEncode(block).replaceAll('<', r'\u003c')}</script>',
    '<style>$_hiddenCss${preboot == Preboot.visible ? _visibleCss : ''}</style>',
    _headEnd,
  ];
  html = html.replaceFirst(RegExp('</head>', caseSensitive: false), '  ${head.join('\n  ')}\n</head>');

  final String body = <String>[
    '<div id="crawlable-content" data-crawlable-route="${escapeAttribute(route)}">',
    if (content.isNotEmpty) content.split('\n').map((String l) => '  $l').join('\n'),
    '</div>$_contentEnd',
  ].join('\n');
  html = html.replaceFirstMapped(RegExp(r'<body[^>]*>', caseSensitive: false), (Match m) => '${m.group(0)}\n$body');
  return html;
}

/// Points root-relative links (`href="/menu"`) at [basePath]
/// (`href="/shop/menu"`), so they work when the app is served from a
/// subfolder. Links already under the base path are left alone.
String prefixLinks(String html, String basePath) {
  final String base = basePath.substring(0, basePath.length - 1);
  return html.replaceAllMapped(RegExp(r'(<a\s[^>]*href=")(/[^"]*)"'), (Match m) {
    final String href = m.group(2)!;
    if (href.startsWith('//') || href == base || href.startsWith(basePath)) {
      return m.group(0)!;
    }
    return '${m.group(1)}$base$href"';
  });
}

/// A `sitemap.xml` listing [urls].
String renderSitemap(Iterable<String> urls, {DateTime? lastModified}) {
  final String? date = lastModified?.toUtc().toIso8601String().substring(0, 10);
  final StringBuffer out = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">');
  for (final String url in urls) {
    out.write('  <url><loc>${escapeText(url)}</loc>');
    if (date != null) {
      out.write('<lastmod>$date</lastmod>');
    }
    out.writeln('</url>');
  }
  out.writeln('</urlset>');
  return out.toString();
}

/// A `robots.txt` that allows everything and points at the sitemap.
String renderRobots({String? sitemapUrl}) {
  return 'User-agent: *\nAllow: /\n${sitemapUrl != null ? 'Sitemap: $sitemapUrl\n' : ''}';
}

/// Route handling: turning links into routes, routes into files, and
/// matching exclude patterns.
library;

/// Normalizes a route: a leading slash, no trailing slash (except `/`), no
/// query or fragment, and no empty segments.
String normalizeRoute(String route) {
  String path = route;
  final int cut = path.indexOf(RegExp('[?#]'));
  if (cut >= 0) {
    path = path.substring(0, cut);
  }
  final List<String> segments = path.split('/').where((String s) => s.isNotEmpty && s != '.').toList();
  return '/${segments.join('/')}';
}

/// What a link found on a page means for the crawl.
class LinkTarget {
  const LinkTarget._(this.route, {this.isHashRoute = false});

  /// The route to prerender, or null when the link leaves the site, points
  /// at a file, or is not a page link at all.
  final String? route;

  /// True for links like `/#/about`, which mean the app uses hash URLs that
  /// search engines treat as one page.
  final bool isHashRoute;
}

/// Resolves [href], found on the page at [fromRoute], to a route on this
/// site. [siteOrigins] are the origins that count as this site: the local
/// server's and the `--base-url`'s.
LinkTarget resolveLink(
  String href, {
  required String fromRoute,
  required Iterable<Uri> siteOrigins,
  String basePath = '/',
}) {
  final String trimmed = href.trim();
  if (trimmed.isEmpty) {
    return const LinkTarget._(null);
  }
  final Uri? parsed = Uri.tryParse(trimmed);
  if (parsed == null) {
    return const LinkTarget._(null);
  }
  final List<Uri> origins = siteOrigins.toList();
  final Uri base = origins.first.replace(path: fromRoute);
  final Uri resolved = base.resolveUri(parsed);
  if (resolved.scheme != 'http' && resolved.scheme != 'https') {
    return const LinkTarget._(null);
  }
  final bool sameSite = origins.any((Uri o) => o.host == resolved.host && o.port == resolved.port);
  if (!sameSite) {
    return const LinkTarget._(null);
  }
  if (resolved.fragment.startsWith('/')) {
    return const LinkTarget._(null, isHashRoute: true);
  }
  final String route = routeFromPath(resolved.path, basePath);
  final String last = route.split('/').last;
  if (last.contains('.')) {
    return const LinkTarget._(null);
  }
  return LinkTarget._(route);
}

/// The file, relative to the build folder, that holds [route]: `index.html`
/// for `/`, `about/index.html` for `/about`. Segments are percent-decoded so
/// static hosts find them. Returns null for a route that cannot be a safe
/// file path.
String? outputPathFor(String route) {
  final List<String> segments = <String>[];
  for (final String raw in normalizeRoute(route).split('/')) {
    if (raw.isEmpty) {
      continue;
    }
    final String segment;
    try {
      segment = Uri.decodeComponent(raw);
    } on ArgumentError {
      return null;
    }
    if (segment == '..' || RegExp(r'[\\:*?"<>|\x00-\x1f]').hasMatch(segment) || segment.contains('/')) {
      return null;
    }
    segments.add(segment);
  }
  return <String>[...segments, 'index.html'].join('/');
}

/// Whether [route] matches the glob [pattern]: `*` matches within one
/// segment, `**` matches any number of segments.
bool matchesGlob(String route, String pattern) {
  final StringBuffer regex = StringBuffer('^');
  final String p = normalizeRoute(pattern);
  for (int i = 0; i < p.length; i++) {
    final String c = p[i];
    if (c == '*') {
      if (i + 1 < p.length && p[i + 1] == '*') {
        regex.write('.*');
        i++;
      } else {
        regex.write('[^/]*');
      }
    } else {
      regex.write(RegExp.escape(c));
    }
  }
  regex.write(r'$');
  return RegExp(regex.toString()).hasMatch(normalizeRoute(route));
}

/// Reads the `<base href>` of a Flutter web shell, normalized to start and
/// end with `/`. Returns `/` when there is none.
String basePathOf(String shell) {
  final Match? m = RegExp(r"""<base\s+href\s*=\s*["']([^"']*)["']""", caseSensitive: false).firstMatch(shell);
  final String raw = m?.group(1)?.trim() ?? '/';
  final String withStart = raw.startsWith('/') ? raw : '/$raw';
  return withStart.endsWith('/') ? withStart : '$withStart/';
}

/// Turns a URL path into an app route by dropping [basePath]: with base
/// `/shop/`, `/shop/menu` is the route `/menu`. Paths outside the base are
/// taken as app routes already.
String routeFromPath(String path, String basePath) {
  final String base = basePath.substring(0, basePath.length - 1);
  if (base.isNotEmpty && (path == base || path.startsWith(basePath))) {
    return normalizeRoute(path.substring(base.length));
  }
  return normalizeRoute(path);
}

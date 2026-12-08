import '../seo_meta.dart';

/// What happened to one route.
class PageResult {
  /// Creates a result.
  PageResult({
    required this.route,
    this.meta = const SeoMeta(),
    this.html = '',
    this.words = 0,
    this.headings = const <int>[],
    this.links = const <String>[],
    this.imagesWithoutSource = 0,
    this.direction = 'ltr',
    this.error,
    this.pageErrors = const <String>[],
    this.outputPath,
  });

  /// The route, such as `/about`.
  final String route;

  /// The page's merged metadata.
  final SeoMeta meta;

  /// The prerendered body HTML.
  final String html;

  /// Words of text on the page.
  final int words;

  /// Heading levels, in order.
  final List<int> headings;

  /// Links found on the page.
  final List<String> links;

  /// Images described without a URL.
  final int imagesWithoutSource;

  /// `ltr` or `rtl`.
  final String direction;

  /// Why the route could not be prerendered, or null on success.
  final String? error;

  /// Errors the page itself logged while loading.
  final List<String> pageErrors;

  /// Where the page was written, relative to the build folder.
  String? outputPath;

  /// Problems that hurt how the page is found or shown in search and
  /// previews.
  final List<String> warnings = <String>[];

  /// True when the route was prerendered.
  bool get ok => error == null;

  /// A JSON form for `crawlable-report.json`.
  Map<String, Object?> toJson() => <String, Object?>{
    'route': route,
    'ok': ok,
    'error': ?error,
    'output': ?outputPath,
    'title': ?meta.title,
    'description': ?meta.description,
    'words': words,
    'headings': headings,
    'links': links.length,
    'warnings': warnings,
    if (pageErrors.isNotEmpty) 'pageErrors': pageErrors,
  };
}

/// Adds warnings to each of [pages], including ones that compare pages,
/// such as duplicate titles.
void checkPages(List<PageResult> pages, {required bool hasBaseUrl}) {
  final Map<String, List<String>> titles = <String, List<String>>{};
  final Map<String, List<String>> descriptions = <String, List<String>>{};
  for (final PageResult page in pages.where((PageResult p) => p.ok && !p.meta.noIndex)) {
    final SeoMeta meta = page.meta;
    final String? title = meta.title;
    final String? description = meta.description;
    if (title == null || title.trim().isEmpty) {
      page.warnings.add('No title. Wrap the route in Seo.page(title: ...).');
    } else {
      if (title.length > 60) {
        page.warnings.add('Title is ${title.length} characters; search results cut it near 60.');
      }
      titles.putIfAbsent(title, () => <String>[]).add(page.route);
    }
    if (description == null || description.trim().isEmpty) {
      page.warnings.add('No description. Search results and link previews will make one up.');
    } else {
      if (description.length > 160) {
        page.warnings.add('Description is ${description.length} characters; search results cut it near 160.');
      }
      descriptions.putIfAbsent(description, () => <String>[]).add(page.route);
    }
    final int h1 = page.headings.where((int h) => h == 1).length;
    if (h1 == 0) {
      page.warnings.add('No <h1>. Mark the main title with Seo.heading(level: 1, ...).');
    } else if (h1 > 1) {
      page.warnings.add('$h1 <h1> headings; one is clearer.');
    }
    if (page.words < 30) {
      page.warnings.add('Only ${page.words} words of text; is the content loaded? Use Crawlable.track(future).');
    }
    if (page.imagesWithoutSource > 0) {
      page.warnings.add('${page.imagesWithoutSource} image(s) without a URL; use Seo.image(src: ..., alt: ...).');
    }
    if (meta.image != null && !hasBaseUrl && !meta.image!.startsWith('http')) {
      page.warnings.add('Preview image "${meta.image}" is relative; pass --base-url so previews can load it.');
    }
  }
  for (final MapEntry<String, List<String>> e in titles.entries.where(
    (MapEntry<String, List<String>> e) => e.value.length > 1,
  )) {
    for (final PageResult page in pages.where((PageResult p) => e.value.contains(p.route))) {
      page.warnings.add('Same title as ${e.value.where((String r) => r != page.route).join(', ')}.');
    }
  }
  for (final MapEntry<String, List<String>> e in descriptions.entries.where(
    (MapEntry<String, List<String>> e) => e.value.length > 1,
  )) {
    for (final PageResult page in pages.where((PageResult p) => e.value.contains(p.route))) {
      page.warnings.add('Same description as ${e.value.where((String r) => r != page.route).join(', ')}.');
    }
  }
}

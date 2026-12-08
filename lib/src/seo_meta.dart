import 'dart:convert';

/// Page-level metadata for one route: what goes into `<head>`.
///
/// Set it with [Seo.page]. The prerenderer writes it into the static HTML of
/// the route, and on the web the runtime keeps `document.title` and the meta
/// tags in step with it while the app runs.
class SeoMeta {
  /// Creates page metadata. Every field is optional.
  const SeoMeta({
    this.title,
    this.description,
    this.image,
    this.canonical,
    this.type,
    this.siteName,
    this.locale,
    this.direction,
    this.keywords = const <String>[],
    this.noIndex = false,
    this.jsonLd = const <Map<String, Object?>>[],
    this.extra = const <String, String>{},
  });

  /// Creates metadata from the JSON that [toJson] wrote.
  factory SeoMeta.fromJson(Map<String, Object?> json) {
    return SeoMeta(
      title: json['title'] as String?,
      description: json['description'] as String?,
      image: json['image'] as String?,
      canonical: json['canonical'] as String?,
      type: json['type'] as String?,
      siteName: json['siteName'] as String?,
      locale: json['locale'] as String?,
      direction: json['direction'] as String?,
      keywords: <String>[
        for (final Object? k in (json['keywords'] as List<Object?>?) ?? const <Object?>[]) k! as String,
      ],
      noIndex: (json['noIndex'] as bool?) ?? false,
      jsonLd: <Map<String, Object?>>[
        for (final Object? m in (json['jsonLd'] as List<Object?>?) ?? const <Object?>[])
          (m! as Map<Object?, Object?>).cast<String, Object?>(),
      ],
      extra: ((json['extra'] as Map<Object?, Object?>?) ?? const <Object?, Object?>{}).map(
        (Object? k, Object? v) => MapEntry<String, String>(k! as String, v! as String),
      ),
    );
  }

  /// The document title, also used for `og:title` and `twitter:title`.
  final String? title;

  /// The meta description, also used for `og:description`.
  final String? description;

  /// An image URL for link previews (`og:image`, `twitter:image`).
  final String? image;

  /// The canonical URL of the page. Relative URLs are resolved against the
  /// `--base-url` given to the prerenderer.
  final String? canonical;

  /// The Open Graph type, for example `website` or `article`.
  final String? type;

  /// The site name for `og:site_name`.
  final String? siteName;

  /// The page language as a BCP 47 tag, for example `en` or `fa`. Written to
  /// `<html lang>`.
  final String? locale;

  /// `ltr` or `rtl`, written to `<html dir>`. When null the prerenderer
  /// derives it from the text direction of the page's content.
  final String? direction;

  /// Keywords for `<meta name="keywords">`.
  final List<String> keywords;

  /// When true the page gets `<meta name="robots" content="noindex">` and is
  /// left out of the sitemap.
  final bool noIndex;

  /// Structured data blocks, each written as a
  /// `<script type="application/ld+json">`.
  final List<Map<String, Object?>> jsonLd;

  /// Any other `<meta name=... content=...>` pairs. Keys that start with
  /// `og:` or `twitter:` are written as `property=` instead.
  final Map<String, String> extra;

  /// Returns a copy where every non-null field of [other] wins.
  SeoMeta merge(SeoMeta other) {
    return SeoMeta(
      title: other.title ?? title,
      description: other.description ?? description,
      image: other.image ?? image,
      canonical: other.canonical ?? canonical,
      type: other.type ?? type,
      siteName: other.siteName ?? siteName,
      locale: other.locale ?? locale,
      direction: other.direction ?? direction,
      keywords: other.keywords.isNotEmpty ? other.keywords : keywords,
      noIndex: other.noIndex || noIndex,
      jsonLd: <Map<String, Object?>>[...jsonLd, ...other.jsonLd],
      extra: <String, String>{...extra, ...other.extra},
    );
  }

  /// A JSON form of this metadata, as passed from the app to the CLI.
  Map<String, Object?> toJson() => <String, Object?>{
    if (title != null) 'title': title,
    if (description != null) 'description': description,
    if (image != null) 'image': image,
    if (canonical != null) 'canonical': canonical,
    if (type != null) 'type': type,
    if (siteName != null) 'siteName': siteName,
    if (locale != null) 'locale': locale,
    if (direction != null) 'direction': direction,
    if (keywords.isNotEmpty) 'keywords': keywords,
    if (noIndex) 'noIndex': true,
    if (jsonLd.isNotEmpty) 'jsonLd': jsonLd,
    if (extra.isNotEmpty) 'extra': extra,
  };

  @override
  String toString() => 'SeoMeta(${jsonEncode(toJson())})';
}

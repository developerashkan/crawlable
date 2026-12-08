import 'package:flutter/widgets.dart';

import 'crawlable_runtime.dart';
import 'directives.dart';
import 'semantics_html.dart';
import 'seo_meta.dart';

/// Widgets that tell crawlers what a part of the screen is.
///
/// Most of the page needs nothing: text, buttons, lists and images already
/// describe themselves through Flutter's semantics, and `crawlable` turns
/// those into HTML. Use these where the meaning is not visible to Flutter:
/// a page title, a heading, a link's URL, an image's URL.
///
/// Every helper also improves accessibility, because it only adds semantics.
abstract final class Seo {
  /// Sets the `<head>` of the current route: title, description, preview
  /// image, canonical URL, language and structured data.
  ///
  /// Nest them freely: an outer [Seo.page] can set `siteName` and `locale`
  /// for the whole app, and each route sets its own title. The most recently
  /// mounted page wins field by field.
  static Widget page({
    Key? key,
    String? title,
    String? description,
    String? image,
    String? canonical,
    String? type,
    String? siteName,
    String? locale,
    String? direction,
    List<String> keywords = const <String>[],
    bool noIndex = false,
    List<Map<String, Object?>> jsonLd = const <Map<String, Object?>>[],
    Map<String, String> extra = const <String, String>{},
    required Widget child,
  }) {
    return SeoPage(
      key: key,
      meta: SeoMeta(
        title: title,
        description: description,
        image: image,
        canonical: canonical,
        type: type,
        siteName: siteName,
        locale: locale,
        direction: direction,
        keywords: keywords,
        noIndex: noIndex,
        jsonLd: jsonLd,
        extra: extra,
      ),
      child: child,
    );
  }

  /// Marks [child] as a heading, `<h1>` to `<h6>`.
  static Widget heading({Key? key, int level = 1, required Widget child}) {
    assert(level >= 1 && level <= 6, 'Heading level must be 1 to 6.');
    return Semantics(key: key, header: true, headingLevel: level, child: child);
  }

  /// Gives [child] a link target, so it becomes `<a href="url">`.
  ///
  /// This only describes the link; handle the tap as usual, for example with
  /// a `TextButton` that calls your router.
  static Widget link({Key? key, required String url, required Widget child}) {
    return Semantics(key: key, link: true, linkUrl: Uri.parse(url), child: child);
  }

  /// Describes an image with its URL and alternative text, so it becomes
  /// `<img src alt>` and can show up in image search.
  static Widget image({Key? key, required String src, required String alt, required Widget child}) {
    return Semantics(
      key: key,
      image: true,
      label: alt,
      identifier: encodeDirectives(<String, String>{'img': src}),
      child: ExcludeSemantics(child: child),
    );
  }

  /// Wraps [child] in a structural element such as `article`, `nav`,
  /// `header`, `footer`, `main`, `section`, `ul` or `li`.
  static Widget region({Key? key, required String tag, required Widget child}) {
    assert(allowedRegionTags.contains(tag), 'Unsupported tag <$tag>. Use one of: ${allowedRegionTags.join(', ')}.');
    return Semantics(
      key: key,
      container: true,
      explicitChildNodes: true,
      identifier: encodeDirectives(<String, String>{'tag': tag}),
      child: child,
    );
  }

  /// Uses [html] for this part of the page instead of the HTML made from its
  /// semantics. Use it when you already have the content as HTML or Markdown
  /// output, such as a long article.
  static Widget html({Key? key, required String html, required Widget child}) {
    return _SeoHtml(key: key, html: html, child: child);
  }

  /// Leaves [child] out of the prerendered HTML. Screen readers still see it.
  static Widget skip({Key? key, required Widget child}) {
    return Semantics(
      key: key,
      container: true,
      identifier: encodeDirectives(<String, String>{'skip': '1'}),
      child: child,
    );
  }
}

/// The widget behind [Seo.page].
class SeoPage extends StatefulWidget {
  /// Creates a page-metadata scope.
  const SeoPage({super.key, required this.meta, required this.child});

  /// The metadata this scope adds.
  final SeoMeta meta;

  /// The rest of the page.
  final Widget child;

  @override
  State<SeoPage> createState() => _SeoPageState();
}

class _SeoPageState extends State<SeoPage> {
  late final Object _token = Object();

  @override
  void initState() {
    super.initState();
    Crawlable.pushMeta(_token, widget.meta);
  }

  @override
  void didUpdateWidget(SeoPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    Crawlable.pushMeta(_token, widget.meta);
  }

  @override
  void dispose() {
    Crawlable.removeMeta(_token);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SeoHtml extends StatefulWidget {
  const _SeoHtml({super.key, required this.html, required this.child});

  final String html;
  final Widget child;

  @override
  State<_SeoHtml> createState() => _SeoHtmlState();
}

class _SeoHtmlState extends State<_SeoHtml> {
  late String _id = registerRawHtml(widget.html);

  @override
  void didUpdateWidget(_SeoHtml oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) {
      unregisterRawHtml(_id);
      _id = registerRawHtml(widget.html);
    }
  }

  @override
  void dispose() {
    unregisterRawHtml(_id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(container: true, identifier: encodeDirectives(<String, String>{'raw': _id}), child: widget.child);
  }
}

/// Make Flutter web apps readable by search engines, social link previews
/// and AI crawlers.
///
/// Call [Crawlable.ensureInitialized] in `main`, describe pages with
/// [Seo.page], then run `dart run crawlable build` to prerender every route
/// to semantic HTML.
library;

export 'src/crawlable_runtime.dart' show Crawlable, CrawlableSnapshot;
export 'src/semantics_html.dart' show SemanticsHtml, semanticsToHtml;
export 'src/seo.dart' show Seo, SeoPage;
export 'src/seo_meta.dart' show SeoMeta;

/// Instructions that [Seo] widgets leave on a semantics node, carried in
/// [SemanticsProperties.identifier] so the serializer can read them back from
/// the semantics tree without any side channel.
///
/// The format is `crawlable?key=value&key=value`, URL-encoded.
library;

const String _prefix = 'crawlable?';

/// Encodes [directives] as a semantics identifier.
String encodeDirectives(Map<String, String> directives) {
  return _prefix + Uri(queryParameters: directives).query;
}

/// Decodes an identifier written by [encodeDirectives]. Returns an empty map
/// for any other identifier.
Map<String, String> decodeDirectives(String identifier) {
  if (!identifier.startsWith(_prefix)) {
    return const <String, String>{};
  }
  return Uri.splitQueryString(identifier.substring(_prefix.length));
}

/// Raw HTML registered by `Seo.html`, keyed by the id in its directive.
final Map<String, String> rawHtmlRegistry = <String, String>{};

int _nextRawId = 0;

/// Registers [html] and returns the id that refers to it.
String registerRawHtml(String html) {
  final String id = 'r${_nextRawId++}';
  rawHtmlRegistry[id] = html;
  return id;
}

/// Removes the HTML registered under [id].
void unregisterRawHtml(String id) {
  rawHtmlRegistry.remove(id);
}

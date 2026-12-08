/// Escapes [text] for use as HTML text content.
String escapeText(String text) {
  return text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
}

/// Escapes [value] for use inside a double-quoted HTML attribute.
String escapeAttribute(String value) {
  return escapeText(value).replaceAll('"', '&quot;');
}

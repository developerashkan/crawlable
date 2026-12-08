import 'seo_meta.dart';

/// Outside the browser nothing is prerendered.
bool get isPrerendering => false;

/// Outside the browser there is nothing to expose.
void installSnapshot(Future<String> Function(Duration? timeout) snapshot) {}

/// Outside the browser there is no document.
void markBooted() {}

/// Outside the browser there is no `<head>` to update.
void applyMeta(SeoMeta meta) {}

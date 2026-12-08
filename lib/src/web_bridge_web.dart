import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'seo_meta.dart';

/// True when the page was opened by the `crawlable` prerenderer, which sets
/// `window.__crawlablePrerender` before the app starts.
bool get isPrerendering {
  return globalContext.getProperty<JSAny?>('__crawlablePrerender'.toJS)?.dartify() == true;
}

/// Exposes `window.crawlableSnapshot(timeoutMs)`, which the prerenderer
/// calls and awaits to get the page as JSON.
void installSnapshot(Future<String> Function(Duration? timeout) snapshot) {
  JSPromise<JSString> call(JSNumber? timeoutMs) {
    final double? ms = timeoutMs?.toDartDouble;
    final Duration? timeout = ms == null ? null : Duration(milliseconds: ms.round());
    return snapshot(timeout).then((String json) => json.toJS).toJS;
  }

  globalContext.setProperty('crawlableSnapshot'.toJS, call.toJS);
}

/// Tells the prerendered content that Flutter has drawn its first frame, so
/// it steps back: it stays in the document for crawlers, but is hidden from
/// screen readers, which now read Flutter's own semantics.
void markBooted() {
  web.document.documentElement?.setAttribute('data-crawlable-booted', '');
  web.document.getElementById('crawlable-content')?.setAttribute('aria-hidden', 'true');
}

web.Element _ensure(String selector, String tag, void Function(web.Element element) init) {
  final web.Element? found = web.document.head?.querySelector(selector);
  if (found != null) {
    return found;
  }
  final web.Element created = web.document.createElement(tag);
  init(created);
  web.document.head?.append(created);
  return created;
}

void _setMeta(String key, String? content) {
  final bool isProperty = key.startsWith('og:');
  final String attribute = isProperty ? 'property' : 'name';
  final String selector = 'meta[$attribute="$key"]';
  if (content == null) {
    return;
  }
  _ensure(selector, 'meta', (web.Element e) => e.setAttribute(attribute, key)).setAttribute('content', content);
}

/// Keeps `document.title`, the meta tags, the canonical link, `<html lang>`
/// and `<html dir>` in step with [meta] while the app runs.
void applyMeta(SeoMeta meta) {
  final String? title = meta.title;
  if (title != null) {
    web.document.title = title;
  }
  _setMeta('description', meta.description);
  _setMeta('og:title', meta.title);
  _setMeta('og:description', meta.description);
  _setMeta('og:image', meta.image);
  _setMeta('og:type', meta.type);
  _setMeta('og:site_name', meta.siteName);
  _setMeta('twitter:title', meta.title);
  _setMeta('twitter:description', meta.description);
  _setMeta('twitter:image', meta.image);
  if (meta.keywords.isNotEmpty) {
    _setMeta('keywords', meta.keywords.join(', '));
  }
  _setMeta('robots', meta.noIndex ? 'noindex' : null);
  meta.extra.forEach(_setMeta);

  final String? canonical = meta.canonical;
  if (canonical != null) {
    _ensure(
      'link[rel="canonical"]',
      'link',
      (web.Element e) => e.setAttribute('rel', 'canonical'),
    ).setAttribute('href', canonical);
  }
  final web.Element? html = web.document.documentElement;
  final String? locale = meta.locale;
  if (locale != null) {
    html?.setAttribute('lang', locale);
  }
  final String? direction = meta.direction;
  if (direction != null) {
    html?.setAttribute('dir', direction);
  }

  final web.NodeList old = web.document.querySelectorAll('script[data-crawlable-jsonld]');
  for (int i = 0; i < old.length; i++) {
    final web.Node? node = old.item(i);
    node?.parentNode?.removeChild(node);
  }
  for (final Map<String, Object?> block in meta.jsonLd) {
    final web.Element script = web.document.createElement('script')
      ..setAttribute('type', 'application/ld+json')
      ..setAttribute('data-crawlable-jsonld', '')
      ..textContent = jsonEncode(block);
    web.document.head?.append(script);
  }
}

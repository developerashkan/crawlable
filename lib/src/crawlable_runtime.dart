import 'dart:async';
import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'semantics_html.dart';
import 'seo_meta.dart';
import 'web_bridge_stub.dart' if (dart.library.js_interop) 'web_bridge_web.dart' as bridge;

/// A page as the prerenderer receives it: its metadata and its HTML.
class CrawlableSnapshot {
  /// Creates a snapshot.
  const CrawlableSnapshot({required this.meta, required this.content});

  /// The merged metadata of every mounted [Seo.page].
  final SeoMeta meta;

  /// The page content made from the semantics tree.
  final SemanticsHtml content;

  /// A JSON form, as passed from the app to the CLI.
  Map<String, Object?> toJson() => <String, Object?>{'version': 1, 'meta': meta.toJson(), ...content.toJson()};
}

/// Connects a Flutter web app to the `crawlable` prerenderer.
abstract final class Crawlable {
  static final List<(Object, SeoMeta)> _stack = <(Object, SeoMeta)>[];
  static final Set<Future<Object?>> _pending = <Future<Object?>>{};
  static SemanticsHandle? _semantics;
  static bool _initialized = false;
  static bool _applyScheduled = false;

  /// Call once in `main`, before `runApp`.
  ///
  /// In normal use this only keeps the document head in step with
  /// [Seo.page]. When the prerenderer opens the page it also turns on
  /// semantics and exposes `window.crawlableSnapshot()`. On other platforms
  /// it does nothing.
  static void ensureInitialized() {
    if (_initialized) {
      return;
    }
    _initialized = true;
    final WidgetsBinding binding = WidgetsFlutterBinding.ensureInitialized();
    if (isPrerendering) {
      _semantics = binding.ensureSemantics();
    }
    bridge.installSnapshot(
      (Duration? timeout) async =>
          jsonEncode((await snapshot(timeout: timeout ?? const Duration(seconds: 10))).toJson()),
    );
    binding.waitUntilFirstFrameRasterized.then((_) => bridge.markBooted());
  }

  /// True when the prerenderer opened this page.
  static bool get isPrerendering => bridge.isPrerendering;

  /// The merged metadata of every mounted [Seo.page], in mount order.
  static SeoMeta get meta {
    SeoMeta merged = const SeoMeta();
    for (final (Object _, SeoMeta meta) in _stack) {
      merged = merged.merge(meta);
    }
    return merged;
  }

  /// Makes the prerenderer wait for [future] before it takes the snapshot,
  /// for example the request that loads the page's content.
  ///
  /// Returns [future] so it can be used inline.
  static Future<T> track<T>(Future<T> future) {
    final Future<Object?> entry = future.then<Object?>((T _) => null, onError: (Object _) => null);
    _pending.add(entry);
    entry.whenComplete(() => _pending.remove(entry));
    return future;
  }

  /// Used by [Seo.page]. Adds or replaces the metadata of [owner].
  static void pushMeta(Object owner, SeoMeta meta) {
    final int index = _stack.indexWhere(((Object, SeoMeta) e) => identical(e.$1, owner));
    if (index >= 0) {
      _stack[index] = (owner, meta);
    } else {
      _stack.add((owner, meta));
    }
    _scheduleApply();
  }

  /// Used by [Seo.page]. Removes the metadata of [owner].
  static void removeMeta(Object owner) {
    _stack.removeWhere(((Object, SeoMeta) e) => identical(e.$1, owner));
    _scheduleApply();
  }

  static void _scheduleApply() {
    if (_applyScheduled) {
      return;
    }
    _applyScheduled = true;
    scheduleMicrotask(() {
      _applyScheduled = false;
      bridge.applyMeta(meta);
    });
  }

  /// Serializes the current semantics tree right now, without waiting.
  ///
  /// Semantics must be on: the prerenderer turns them on, and in a widget
  /// test call `tester.ensureSemantics()` first.
  static CrawlableSnapshot capture() {
    final StringBuffer html = StringBuffer();
    final List<String> links = <String>[];
    final List<int> headings = <int>[];
    int words = 0;
    int imagesWithoutSource = 0;
    String direction = 'ltr';
    for (final RenderView view in RendererBinding.instance.renderViews) {
      final SemanticsNode? root = view.owner?.semanticsOwner?.rootSemanticsNode;
      if (root == null) {
        continue;
      }
      final SemanticsHtml part = semanticsToHtml(root);
      if (html.isNotEmpty) {
        html.writeln();
      }
      html.write(part.html);
      links.addAll(part.links);
      headings.addAll(part.headings);
      words += part.words;
      imagesWithoutSource += part.imagesWithoutSource;
      direction = part.direction;
    }
    return CrawlableSnapshot(
      meta: meta,
      content: SemanticsHtml(
        html: html.toString(),
        links: links,
        headings: headings,
        words: words,
        direction: direction,
        imagesWithoutSource: imagesWithoutSource,
      ),
    );
  }

  /// Waits until the page has settled, then [capture]s it.
  ///
  /// Settled means: the first frame is drawn, every [track]ed future is
  /// done, no frame has been scheduled for a short while, and two captures
  /// in a row are the same. [timeout] counts from the first frame, so a slow
  /// start (a large WebAssembly build in a software renderer) does not eat
  /// into it. An endless animation cannot hold it forever: after [timeout]
  /// it captures anyway.
  static Future<CrawlableSnapshot> snapshot({Duration timeout = const Duration(seconds: 10)}) async {
    final WidgetsBinding binding = WidgetsBinding.instance;
    // The HTML needs the framework's semantics, not pixels. Rasterizing can
    // stall in a headless software renderer (seen with skwasm), so a built
    // semantics tree is enough to go on.
    await Future.any(<Future<void>>[binding.waitUntilFirstFrameRasterized, _firstSemantics()]);
    final Stopwatch clock = Stopwatch()..start();
    bool late() => clock.elapsed >= timeout;

    String? previous;
    while (true) {
      while (_pending.isNotEmpty && !late()) {
        await Future.any(<Future<Object?>>[
          Future.wait(_pending.toList()),
          Future<Object?>.delayed(const Duration(milliseconds: 100)),
        ]);
      }
      int quiet = 0;
      while (quiet < 3 && !late()) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final bool busy = SchedulerBinding.instance.hasScheduledFrame || _pending.isNotEmpty;
        quiet = busy ? 0 : quiet + 1;
      }
      if (SchedulerBinding.instance.hasScheduledFrame) {
        await binding.endOfFrame.timeout(const Duration(seconds: 1), onTimeout: () {});
      }
      final CrawlableSnapshot snapshot = capture();
      final String current = jsonEncode(snapshot.toJson());
      if (current == previous || late()) {
        return snapshot;
      }
      previous = current;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  static Future<void> _firstSemantics() async {
    while (true) {
      for (final RenderView view in RendererBinding.instance.renderViews) {
        final SemanticsNode? root = view.owner?.semanticsOwner?.rootSemanticsNode;
        if (root != null && root.childrenCount > 0) {
          return;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Turns semantics off again if [ensureInitialized] turned them on. Only
  /// tests need this.
  @visibleForTesting
  static void reset() {
    _semantics?.dispose();
    _semantics = null;
    _stack.clear();
    _pending.clear();
    _initialized = false;
  }
}

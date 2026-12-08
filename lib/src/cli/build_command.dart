import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import '../seo_meta.dart';
import 'chrome.dart';
import 'config.dart';
import 'html_writer.dart';
import 'report.dart';
import 'routes.dart';
import 'server.dart';

/// Terminal output with optional color.
class Log {
  /// Creates a logger writing to [out].
  Log(this.out, {bool? color}) : color = color ?? (out.hasTerminal && out.supportsAnsiEscapes);

  /// Where to write.
  final Stdout out;

  /// Whether to use ANSI colors.
  final bool color;

  String _paint(String code, String text) => color ? '\x1B[${code}m$text\x1B[0m' : text;

  /// Dim text.
  String dim(String t) => _paint('2', t);

  /// Bold text.
  String bold(String t) => _paint('1', t);

  /// Green text.
  String green(String t) => _paint('32', t);

  /// Yellow text.
  String yellow(String t) => _paint('33', t);

  /// Red text.
  String red(String t) => _paint('31', t);

  /// Writes a line.
  void line([String text = '']) => out.writeln(text);
}

const String _waitScript = r'''
(async (timeoutMs) => {
  const deadline = Date.now() + timeoutMs;
  while (typeof window.crawlableSnapshot !== 'function') {
    if (Date.now() > deadline) return {missing: true, path: location.pathname, hash: location.hash};
    await new Promise((r) => setTimeout(r, 50));
  }
  const snapshot = await window.crawlableSnapshot(timeoutMs / 2);
  return {snapshot, path: location.pathname, hash: location.hash};
})''';

/// Runs `crawlable build`. Returns the process exit code.
Future<int> runBuild(BuildConfig config, Log log) async {
  final Stopwatch clock = Stopwatch()..start();

  if (config.runFlutterBuild) {
    log.line(
      log.bold('Building the web app') + log.dim('  flutter build web --release ${config.flutterArgs.join(' ')}'),
    );
    final Process flutter = await Process.start(
      'flutter',
      <String>['build', 'web', '--release', ...config.flutterArgs],
      workingDirectory: config.projectDir.path,
      runInShell: true,
      mode: ProcessStartMode.inheritStdio,
    );
    final int code = await flutter.exitCode;
    if (code != 0) {
      log.line(log.red('flutter build web failed (exit code $code).'));
      return code;
    }
  }

  final File index = File('${config.buildDir.path}${Platform.pathSeparator}index.html');
  if (!index.existsSync()) {
    log.line(
      '${log.red('No web build at ${config.buildDir.path}.')} Run "flutter build web" or drop --no-flutter-build.',
    );
    return 1;
  }
  final String shell = stripCrawlable(index.readAsStringSync());

  final String? chromePath = findChrome(explicit: config.chrome);
  if (chromePath == null) {
    log.line(
      '${log.red('No Chrome, Chromium or Edge found.')} Install one, or point CHROME_EXECUTABLE or --chrome at it.',
    );
    return 1;
  }

  final String basePath = basePathOf(shell);
  final BuildServer server = await BuildServer.start(config.buildDir, shell: shell, basePath: basePath);
  final String appOrigin = '${server.origin}${basePath.substring(0, basePath.length - 1)}';
  final Chrome chrome;
  try {
    chrome = await Chrome.launch(executable: chromePath, extraArgs: config.chromeArgs);
  } on ChromeException catch (e) {
    await server.close();
    log.line(log.red('Could not start the browser: $e'));
    return 1;
  }

  final List<Uri> origins = <Uri>[Uri.parse(server.origin), ?config.baseUrl];
  final Queue<String> queue = Queue<String>();
  final Set<String> seen = <String>{};
  final Map<String, PageResult> results = <String, PageResult>{};
  final Map<String, String> redirects = <String, String>{};
  bool hashRoutes = false;

  bool excluded(String route) => config.exclude.any((String p) => matchesGlob(route, p));

  void enqueue(String route) {
    final String normalized = normalizeRoute(route);
    if (seen.contains(normalized) || excluded(normalized) || seen.length >= config.maxPages) {
      return;
    }
    seen.add(normalized);
    queue.add(normalized);
  }

  config.routes.forEach(enqueue);
  log.line(log.bold('Prerendering') + log.dim('  $appOrigin/ with ${chromePath.split(Platform.pathSeparator).last}'));

  Future<PageResult> render(String route) async {
    ChromeTab? tab;
    try {
      tab = await chrome.newTab(width: config.width, height: config.height);
      await tab.navigate('$appOrigin$route', timeout: config.timeout);
      final Object? value = await tab.evaluate(
        '$_waitScript(${config.timeout.inMilliseconds})',
        timeout: config.timeout + const Duration(seconds: 5),
      );
      final Map<Object?, Object?> answer = (value as Map<Object?, Object?>?) ?? const <Object?, Object?>{};
      if ('${answer['hash']}'.startsWith('#/')) {
        hashRoutes = true;
      }
      if (answer['missing'] == true) {
        return PageResult(
          route: route,
          error: 'The page never exposed a snapshot. Call Crawlable.ensureInitialized() in main() before runApp().',
          pageErrors: tab.errors,
        );
      }
      final String finalPath = routeFromPath('${answer['path'] ?? route}', basePath);
      if (finalPath != route && !hashRoutes) {
        redirects[route] = finalPath;
        return PageResult(route: route, error: 'redirect');
      }
      final Map<String, Object?> json = (jsonDecode(answer['snapshot']! as String) as Map<Object?, Object?>)
          .cast<String, Object?>();
      return PageResult(
        route: route,
        meta: SeoMeta.fromJson(
          ((json['meta'] as Map<Object?, Object?>?) ?? const <Object?, Object?>{}).cast<String, Object?>(),
        ),
        html: (json['html'] as String?) ?? '',
        words: (json['words'] as int?) ?? 0,
        headings: <int>[for (final Object? h in (json['headings'] as List<Object?>?) ?? const <Object?>[]) h! as int],
        links: <String>[for (final Object? l in (json['links'] as List<Object?>?) ?? const <Object?>[]) '$l'],
        imagesWithoutSource: (json['imagesWithoutSource'] as int?) ?? 0,
        direction: (json['direction'] as String?) ?? 'ltr',
        pageErrors: tab.errors,
      );
    } on Object catch (e) {
      return PageResult(route: route, error: '$e', pageErrors: tab?.errors ?? const <String>[]);
    } finally {
      await tab?.close();
    }
  }

  final Completer<void> finished = Completer<void>();
  int active = 0;
  void pump() {
    while (active < config.concurrency && queue.isNotEmpty) {
      final String route = queue.removeFirst();
      active++;
      render(route).then((PageResult result) {
        active--;
        final String? target = redirects[route];
        if (target != null) {
          log.line('  ${log.dim('→')} $route ${log.dim('redirects to $target')}');
          enqueue(target);
        } else {
          results[route] = result;
          if (result.ok) {
            log.line('  ${log.green('✓')} $route ${log.dim('${result.words} words, ${result.links.length} links')}');
          } else {
            log.line('  ${log.red('✗')} $route ${log.red(result.error!)}');
          }
          if (result.ok && config.crawl) {
            for (final String href in result.links) {
              final LinkTarget link = resolveLink(href, fromRoute: route, siteOrigins: origins, basePath: basePath);
              if (link.isHashRoute) {
                hashRoutes = true;
              }
              final String? next = link.route;
              if (next != null) {
                enqueue(next);
              }
            }
          }
        }
        if (queue.isEmpty && active == 0) {
          if (!finished.isCompleted) {
            finished.complete();
          }
        } else {
          pump();
        }
      });
    }
  }

  if (queue.isEmpty) {
    finished.complete();
  } else {
    pump();
  }
  await finished.future;
  await chrome.close();
  await server.close();

  final List<PageResult> pages = results.values.toList()
    ..sort((PageResult a, PageResult b) => a.route.compareTo(b.route));
  checkPages(pages, hasBaseUrl: config.baseUrl != null);

  int written = 0;
  for (final PageResult page in pages.where((PageResult p) => p.ok)) {
    final String? relative = outputPathFor(page.route);
    if (relative == null) {
      page.warnings.add('Route cannot be a file path on this system; not written.');
      continue;
    }
    final File out = File('${config.buildDir.path}/$relative');
    out.parent.createSync(recursive: true);
    out.writeAsStringSync(
      renderPage(
        shell: shell,
        route: page.route,
        meta: page.meta,
        content: page.html,
        direction: page.direction,
        baseUrl: config.baseUrl,
        preboot: config.preboot,
        basePath: basePath,
        trailingSlash: config.trailingSlash,
      ),
    );
    page.outputPath = relative;
    written++;
  }

  final Uri? baseUrl = config.baseUrl;
  final List<String> notes = <String>[];
  if (config.sitemap) {
    if (baseUrl == null) {
      notes.add(
        'No sitemap.xml: pass --base-url https://your.site to get one, plus absolute canonical and preview URLs.',
      );
    } else {
      final List<String> urls = <String>[
        for (final PageResult p in pages)
          if (p.ok && !p.meta.noIndex && p.outputPath != null)
            urlForRoute(baseUrl, p.route, trailingSlash: config.trailingSlash),
      ];
      File('${config.buildDir.path}/sitemap.xml').writeAsStringSync(renderSitemap(urls, lastModified: DateTime.now()));
    }
  }
  if (config.robots) {
    final File robots = File('${config.buildDir.path}/robots.txt');
    if (!robots.existsSync()) {
      robots.writeAsStringSync(
        renderRobots(sitemapUrl: baseUrl != null && config.sitemap ? urlForRoute(baseUrl, '/sitemap.xml') : null),
      );
    }
  }
  if (config.notFoundPage) {
    final File notFound = File('${config.buildDir.path}/404.html');
    if (!notFound.existsSync()) {
      notFound.writeAsStringSync(
        shell.replaceFirst(
          RegExp('</head>', caseSensitive: false),
          '  <meta name="robots" content="noindex">\n</head>',
        ),
      );
    }
  }
  if (hashRoutes) {
    notes.add(
      'The app uses hash URLs (/#/page), which search engines see as one page. '
      'Call usePathUrlStrategy() from flutter_web_plugins in main().',
    );
  }

  final File reportFile = File('${config.buildDir.parent.path}${Platform.pathSeparator}crawlable-report.json');
  reportFile.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(<String, Object?>{
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'baseUrl': baseUrl?.toString(),
      'pages': pages.map((PageResult p) => p.toJson()).toList(),
      'notes': notes,
    }),
  );

  final int failed = pages.where((PageResult p) => !p.ok).length;
  final int warned = pages.where((PageResult p) => p.warnings.isNotEmpty).length;
  log.line();
  for (final PageResult page in pages.where((PageResult p) => p.warnings.isNotEmpty || p.pageErrors.isNotEmpty)) {
    log.line(log.yellow('! ') + log.bold(page.route));
    for (final String w in page.warnings) {
      log.line('    $w');
    }
    for (final String e in page.pageErrors.take(3)) {
      log.line(log.dim('    page error: ${e.split('\n').first}'));
    }
  }
  for (final String note in notes) {
    log.line('${log.yellow('note')} $note');
  }
  log.line();
  final String seconds = (clock.elapsedMilliseconds / 1000).toStringAsFixed(1);
  final String summary = '$written page${written == 1 ? '' : 's'} prerendered in ${seconds}s';
  log.line(failed == 0 ? log.green(summary) : log.yellow(summary) + log.red(', $failed failed'));
  log.line(log.dim('Report: ${reportFile.path}'));

  if (failed > 0) {
    return 1;
  }
  if (config.strict && warned > 0) {
    log.line(log.red('--strict: $warned page(s) have warnings.'));
    return 1;
  }
  return 0;
}

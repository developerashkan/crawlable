import 'dart:io';

import 'package:args/args.dart';
import 'package:yaml/yaml.dart';

import 'html_writer.dart';

/// Thrown for a bad flag or config value.
class UsageException implements Exception {
  /// Creates the exception.
  UsageException(this.message);

  /// What is wrong.
  final String message;

  @override
  String toString() => message;
}

/// Settings for `crawlable build`, from flags and `crawlable.yaml`. Flags win.
class BuildConfig {
  /// Creates a config.
  BuildConfig({
    required this.projectDir,
    required this.buildDir,
    required this.runFlutterBuild,
    required this.flutterArgs,
    required this.baseUrl,
    required this.routes,
    required this.exclude,
    required this.crawl,
    required this.maxPages,
    required this.concurrency,
    required this.width,
    required this.height,
    required this.timeout,
    required this.preboot,
    required this.sitemap,
    required this.robots,
    required this.notFoundPage,
    required this.strict,
    required this.chrome,
    required this.chromeArgs,
    this.trailingSlash = false,
  });

  /// The Flutter project.
  final Directory projectDir;

  /// The web build to prerender, `build/web` by default.
  final Directory buildDir;

  /// Whether to run `flutter build web` first.
  final bool runFlutterBuild;

  /// Extra arguments for `flutter build web`.
  final List<String> flutterArgs;

  /// The public URL of the site, for canonical links, previews and the
  /// sitemap.
  final Uri? baseUrl;

  /// Routes to prerender; links found on them are followed when [crawl].
  final List<String> routes;

  /// Glob patterns of routes to skip.
  final List<String> exclude;

  /// Whether to follow links to find more routes.
  final bool crawl;

  /// The most routes to prerender.
  final int maxPages;

  /// Tabs to render in at once.
  final int concurrency;

  /// The browser viewport.
  final int width;

  /// The browser viewport. Taller renders more of long pages at once.
  final int height;

  /// The longest to wait for one route.
  final Duration timeout;

  /// How the content behaves before Flutter draws.
  final Preboot preboot;

  /// Whether to write `sitemap.xml` (needs [baseUrl]).
  final bool sitemap;

  /// Whether to write `robots.txt` when the build has none.
  final bool robots;

  /// Whether to write a `404.html` app shell when the build has none.
  final bool notFoundPage;

  /// Whether warnings fail the build.
  final bool strict;

  /// The browser to use, or null to find one.
  final String? chrome;

  /// Extra browser flags.
  final List<String> chromeArgs;

  /// Whether page URLs end in `/` (`/menu/`), for hosts such as GitHub Pages
  /// that redirect `/menu` to `/menu/`.
  final bool trailingSlash;

  /// Defines the flags of `crawlable build`.
  static ArgParser parser() {
    return ArgParser()
      ..addOption(
        'base-url',
        help: 'Public URL of the site, such as https://example.com. Needed for canonical URLs and the sitemap.',
      )
      ..addMultiOption('route', abbr: 'r', help: 'A route to prerender. Repeat for more. Default: /')
      ..addMultiOption('exclude', help: 'Skip routes matching this glob, such as /admin/**. Repeatable.')
      ..addFlag('crawl', defaultsTo: true, help: 'Follow links to find more routes.')
      ..addOption('max-pages', help: 'The most routes to prerender. Default: 500')
      ..addOption('concurrency', help: 'Pages to render at once. Default: 4')
      ..addOption('viewport', help: 'Browser size, WIDTHxHEIGHT. Default: 1280x2400')
      ..addOption('timeout', help: 'Seconds to wait for one route. Default: 30')
      ..addOption(
        'preboot',
        allowed: <String>['hidden', 'visible'],
        help: 'Show the content as a plain page until Flutter draws (visible), or keep it for crawlers only (hidden). Default: hidden',
      )
      ..addFlag('flutter-build', defaultsTo: true, help: 'Run "flutter build web --release" first.')
      ..addMultiOption('flutter-arg', help: 'An extra argument for flutter build web, such as --wasm. Repeatable.')
      ..addOption('build-dir', help: 'The web build folder. Default: build/web')
      ..addFlag('sitemap', defaultsTo: true, help: 'Write sitemap.xml (needs --base-url).')
      ..addFlag('robots', defaultsTo: true, help: 'Write robots.txt if the build has none.')
      ..addFlag(
        'not-found-page',
        defaultsTo: true,
        help: 'Write a 404.html app shell if the build has none, for hosts like GitHub Pages.',
      )
      ..addFlag('strict', help: 'Fail when any page has warnings.')
      ..addFlag(
        'trailing-slash',
        help: 'Write page URLs as /menu/ in canonical links and the sitemap, for hosts like GitHub Pages that redirect /menu to /menu/.',
      )
      ..addOption(
        'chrome',
        help: 'Path to Chrome, Chromium or Edge. Default: CHROME_EXECUTABLE or the usual install path.',
      )
      ..addMultiOption('chrome-arg', help: 'An extra browser flag. Repeatable.')
      ..addOption('config', help: 'Config file. Default: crawlable.yaml in the project folder.')
      ..addFlag('help', abbr: 'h', negatable: false, help: 'Show this help.');
  }

  /// Reads flags and the config file.
  static BuildConfig from(ArgResults args, {Directory? projectDir}) {
    final Directory project = projectDir ?? Directory.current;
    final String configPath = (args['config'] as String?) ?? '${project.path}${Platform.pathSeparator}crawlable.yaml';
    final File configFile = File(configPath);
    Map<Object?, Object?> file = const <Object?, Object?>{};
    if (configFile.existsSync()) {
      final Object? parsed = loadYaml(configFile.readAsStringSync());
      if (parsed is Map<Object?, Object?>) {
        file = parsed;
      } else if (parsed != null) {
        throw UsageException('${configFile.path} must be a map of settings.');
      }
    } else if (args['config'] != null) {
      throw UsageException('Config file not found: $configPath');
    }

    T? fromFile<T>(String key) {
      final Object? value = file[key];
      if (value == null) {
        return null;
      }
      if (value is T) {
        return value as T;
      }
      throw UsageException('$key in ${configFile.path} should be a ${T.toString().replaceAll('?', '')}.');
    }

    List<String> listFromFile(String key) {
      final Object? value = file[key];
      if (value == null) {
        return const <String>[];
      }
      if (value is String) {
        return <String>[value];
      }
      if (value is List<Object?>) {
        return value.map((Object? v) => '$v').toList();
      }
      throw UsageException('$key in ${configFile.path} should be a list.');
    }

    bool flag(String name, String key) {
      return args.wasParsed(name) ? args[name] as bool : (fromFile<bool>(key) ?? args[name] as bool);
    }

    String? option(String name, String key) {
      return (args[name] as String?) ?? fromFile<Object>(key)?.toString();
    }

    int number(String name, String key, int fallback, {int min = 1}) {
      final String? raw = option(name, key);
      if (raw == null) {
        return fallback;
      }
      final int? value = int.tryParse(raw);
      if (value == null || value < min) {
        throw UsageException('--$name must be a whole number of at least $min.');
      }
      return value;
    }

    final String? base = option('base-url', 'base_url');
    Uri? baseUrl;
    if (base != null) {
      baseUrl = Uri.tryParse(base);
      if (baseUrl == null ||
          !baseUrl.hasScheme ||
          !(baseUrl.scheme == 'http' || baseUrl.scheme == 'https') ||
          baseUrl.host.isEmpty) {
        throw UsageException('--base-url must be an http(s) URL, such as https://example.com');
      }
    }

    final String viewport = option('viewport', 'viewport') ?? '1280x2400';
    final Match? size = RegExp(r'^(\d+)x(\d+)$').firstMatch(viewport);
    if (size == null) {
      throw UsageException('--viewport must look like 1280x2400.');
    }

    final List<String> argRoutes = args['route'] as List<String>;
    final List<String> argExclude = args['exclude'] as List<String>;
    final String prebootName = option('preboot', 'preboot') ?? 'hidden';
    final Preboot preboot = switch (prebootName) {
      'hidden' => Preboot.hidden,
      'visible' => Preboot.visible,
      _ => throw UsageException('preboot must be hidden or visible.'),
    };
    final String buildDir = option('build-dir', 'build_dir') ?? 'build${Platform.pathSeparator}web';
    final List<String> argFlutter = args['flutter-arg'] as List<String>;
    final List<String> argChrome = args['chrome-arg'] as List<String>;

    return BuildConfig(
      projectDir: project,
      buildDir: Directory(File(buildDir).isAbsolute ? buildDir : '${project.path}${Platform.pathSeparator}$buildDir'),
      runFlutterBuild: flag('flutter-build', 'flutter_build'),
      flutterArgs: argFlutter.isNotEmpty ? argFlutter : listFromFile('flutter_args'),
      baseUrl: baseUrl,
      routes: argRoutes.isNotEmpty
          ? argRoutes
          : (listFromFile('routes').isNotEmpty ? listFromFile('routes') : const <String>['/']),
      exclude: argExclude.isNotEmpty ? argExclude : listFromFile('exclude'),
      crawl: flag('crawl', 'crawl'),
      maxPages: number('max-pages', 'max_pages', 500),
      concurrency: number('concurrency', 'concurrency', 4),
      width: int.parse(size.group(1)!),
      height: int.parse(size.group(2)!),
      timeout: Duration(seconds: number('timeout', 'timeout', 30)),
      preboot: preboot,
      sitemap: flag('sitemap', 'sitemap'),
      robots: flag('robots', 'robots'),
      notFoundPage: flag('not-found-page', 'not_found_page'),
      strict: flag('strict', 'strict'),
      chrome: option('chrome', 'chrome'),
      chromeArgs: argChrome.isNotEmpty ? argChrome : listFromFile('chrome_args'),
      trailingSlash: flag('trailing-slash', 'trailing_slash'),
    );
  }
}

import 'dart:io';

import 'package:args/args.dart';
import 'package:crawlable/src/cli/build_command.dart';
import 'package:crawlable/src/cli/config.dart';

const String _usage = '''
Make a Flutter web app readable by search engines, link previews and AI crawlers.

Usage: dart run crawlable build [options]

Builds the app, opens every route in headless Chrome, and writes each one as
real HTML (headings, text, links, images, meta tags, Open Graph, JSON-LD) next
to the app, plus sitemap.xml and robots.txt. Flutter still runs as before.
''';

Future<void> main(List<String> arguments) async {
  final ArgParser build = BuildConfig.parser();
  final ArgParser parser = ArgParser()
    ..addCommand('build', build)
    ..addFlag('help', abbr: 'h', negatable: false)
    ..addFlag('version', negatable: false);
  final Log log = Log(stdout);
  try {
    final ArgResults args = parser.parse(arguments);
    final ArgResults? command = args.command;
    if (args['version'] as bool) {
      log.line('crawlable 0.1.0');
      return;
    }
    if (command == null || args['help'] as bool || command['help'] as bool) {
      log.line(_usage);
      log.line(build.usage);
      exitCode = command == null && !(args['help'] as bool) ? 64 : 0;
      return;
    }
    if (command.rest.isNotEmpty) {
      throw UsageException('Unexpected arguments: ${command.rest.join(' ')}');
    }
    exitCode = await runBuild(BuildConfig.from(command), log);
  } on FormatException catch (e) {
    log.line(log.red(e.message));
    log.line(build.usage);
    exitCode = 64;
  } on UsageException catch (e) {
    log.line(log.red(e.message));
    exitCode = 64;
  }
}

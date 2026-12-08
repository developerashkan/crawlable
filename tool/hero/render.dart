// Renders tool/hero/hero.html to PNG frames for the README animation:
//   dart run tool/hero/render.dart <out-dir>
// then tool/hero/make_gif.py turns the frames into doc/hero.gif.
import 'dart:io';

import 'package:crawlable/src/cli/chrome.dart';

Future<void> main(List<String> args) async {
  final String outDir = args.isEmpty ? 'build/hero' : args.first;
  Directory(outDir).createSync(recursive: true);
  final Chrome chrome = await Chrome.launch(executable: findChrome()!);
  try {
    final ChromeTab tab = await chrome.newTab(width: 1280, height: 640, prerender: false);
    final String page = File('tool/hero/hero.html').absolute.uri.toString();
    await tab.navigate(page, timeout: const Duration(seconds: 20));
    final num duration = (await tab.evaluate('window.duration', timeout: const Duration(seconds: 5)))! as num;
    const double fps = 12;
    final int frames = (duration * fps).ceil();
    for (int i = 0; i <= frames; i++) {
      await tab.evaluate('setFrame(${i / fps})', timeout: const Duration(seconds: 5));
      await tab.screenshot('$outDir/f${i.toString().padLeft(4, '0')}.png');
    }
    await tab.close();
    print('$frames frames in $outDir');
  } finally {
    await chrome.close();
  }
}

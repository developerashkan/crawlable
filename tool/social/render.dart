// Renders tool/social/social.html to doc/social-preview.png (1280×640), the
// image for GitHub's Settings → Social preview.
//   dart run tool/social/render.dart [out.png]
import 'dart:io';

import 'package:crawlable/src/cli/chrome.dart';

Future<void> main(List<String> args) async {
  final String out = args.isEmpty ? 'doc/social-preview.png' : args.first;
  final Chrome chrome = await Chrome.launch(executable: findChrome()!);
  try {
    final ChromeTab tab = await chrome.newTab(width: 1280, height: 640, prerender: false);
    await tab.navigate(File('tool/social/social.html').absolute.uri.toString(), timeout: const Duration(seconds: 20));
    await tab.evaluate('document.fonts.ready.then(() => true)', timeout: const Duration(seconds: 10));
    await tab.screenshot(out);
    await tab.close();
    print(out);
  } finally {
    await chrome.close();
  }
}

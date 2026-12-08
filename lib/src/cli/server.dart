import 'dart:io';

const Map<String, String> _types = <String, String>{
  'html': 'text/html; charset=utf-8',
  'js': 'text/javascript; charset=utf-8',
  'mjs': 'text/javascript; charset=utf-8',
  'json': 'application/json; charset=utf-8',
  'wasm': 'application/wasm',
  'css': 'text/css; charset=utf-8',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'avif': 'image/avif',
  'svg': 'image/svg+xml',
  'ico': 'image/x-icon',
  'ttf': 'font/ttf',
  'otf': 'font/otf',
  'woff': 'font/woff',
  'woff2': 'font/woff2',
  'txt': 'text/plain; charset=utf-8',
  'xml': 'application/xml; charset=utf-8',
  'map': 'application/json; charset=utf-8',
  'frag': 'application/octet-stream',
  'bin': 'application/octet-stream',
};

/// Serves a Flutter web build the way a single-page-app host does: files as
/// they are, and the app shell for every other path, so each route can be
/// opened directly.
class BuildServer {
  BuildServer._(this._server, this.root, this.shell, this.basePath);

  final HttpServer _server;

  /// The build folder being served.
  final Directory root;

  /// The HTML served for routes, kept in memory because the prerenderer
  /// replaces `index.html` on disk while it works.
  final String shell;

  /// The path the app is served under, from the build's `<base href>`:
  /// `/` normally, `/repo/` for a GitHub Pages project site.
  final String basePath;

  /// The server's origin, such as `http://127.0.0.1:53111`.
  String get origin => 'http://${_server.address.host}:${_server.port}';

  /// Starts serving [root] on a free loopback port.
  static Future<BuildServer> start(Directory root, {required String shell, String basePath = '/'}) async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final BuildServer build = BuildServer._(server, root, shell, basePath);
    server.listen(build._handle);
    return build;
  }

  Future<void> _handle(HttpRequest request) async {
    final HttpResponse response = request.response;
    try {
      if (request.method != 'GET' && request.method != 'HEAD') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      final String path = request.uri.path;
      final String base = basePath.substring(0, basePath.length - 1);
      final File? file = path.startsWith(basePath) || path == base ? resolve(path.substring(base.length)) : null;
      if (file != null && !file.path.endsWith('${Platform.pathSeparator}index.html')) {
        final String extension = file.path.split('.').last.toLowerCase();
        response.headers.contentType = ContentType.parse(_types[extension] ?? 'application/octet-stream');
        response.headers.set('cache-control', 'no-store');
        await response.addStream(file.openRead());
        return;
      }
      final String last = request.uri.pathSegments.isEmpty ? '' : request.uri.pathSegments.last;
      if (last.contains('.') && file == null) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      response.headers.contentType = ContentType.html;
      response.headers.set('cache-control', 'no-store');
      response.write(shell);
    } finally {
      await response.close();
    }
  }

  /// The file under [root] for a URL [path], or null when there is none or
  /// the path tries to leave [root].
  File? resolve(String path) {
    final List<String> segments = <String>[];
    for (final String raw in path.split('/')) {
      final String segment = Uri.decodeComponent(raw);
      if (segment.isEmpty || segment == '.') {
        continue;
      }
      if (segment == '..' || segment.contains('\\') || segment.contains('/') || segment.contains(':')) {
        return null;
      }
      segments.add(segment);
    }
    if (segments.isEmpty) {
      return null;
    }
    final File file = File(<String>[root.path, ...segments].join(Platform.pathSeparator));
    return file.existsSync() ? file : null;
  }

  /// Stops the server.
  Future<void> close() => _server.close(force: true);
}

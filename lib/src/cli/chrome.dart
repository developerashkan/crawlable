import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Thrown when Chrome cannot be found, started or talked to.
class ChromeException implements Exception {
  /// Creates the exception.
  ChromeException(this.message);

  /// What went wrong.
  final String message;

  @override
  String toString() => message;
}

/// Finds a Chrome, Chromium or Edge executable.
///
/// Checks, in order: [explicit], the `CHROME_EXECUTABLE` environment variable
/// (the same one `flutter run -d chrome` uses), then the usual install paths.
String? findChrome({String? explicit}) {
  final List<String> candidates = <String>[
    ?explicit,
    ?Platform.environment['CHROME_EXECUTABLE'],
    if (Platform.isWindows) ...<String>[
      for (final String? base in <String?>[
        Platform.environment['PROGRAMFILES'],
        Platform.environment['PROGRAMFILES(X86)'],
        Platform.environment['LOCALAPPDATA'],
      ])
        if (base != null) ...<String>[
          '$base\\Google\\Chrome\\Application\\chrome.exe',
          '$base\\Chromium\\Application\\chrome.exe',
          '$base\\Microsoft\\Edge\\Application\\msedge.exe',
        ],
    ],
    if (Platform.isMacOS) ...<String>[
      '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
      '/Applications/Chromium.app/Contents/MacOS/Chromium',
      '/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge',
    ],
    if (Platform.isLinux) ...<String>[
      '/usr/bin/google-chrome',
      '/usr/bin/google-chrome-stable',
      '/usr/bin/chromium',
      '/usr/bin/chromium-browser',
      '/snap/bin/chromium',
      '/usr/bin/microsoft-edge',
    ],
  ];
  for (final String path in candidates) {
    if (File(path).existsSync()) {
      return path;
    }
  }
  return null;
}

/// An event pushed by Chrome over the DevTools protocol.
class CdpEvent {
  /// Creates an event.
  const CdpEvent(this.method, this.params, this.sessionId);

  /// The event name, such as `Page.loadEventFired`.
  final String method;

  /// The event's parameters.
  final Map<String, Object?> params;

  /// The session (tab) the event belongs to, or null for the browser.
  final String? sessionId;
}

/// A headless Chrome driven over the DevTools protocol, with no other
/// dependency than `dart:io`.
class Chrome {
  Chrome._(this._process, this._socket, this._dataDir) {
    _socket.listen(_onMessage, onDone: _onDone, onError: (Object _) => _onDone());
  }

  final Process _process;
  final WebSocket _socket;
  final Directory _dataDir;
  final Map<int, Completer<Map<String, Object?>>> _calls = <int, Completer<Map<String, Object?>>>{};
  final StreamController<CdpEvent> _events = StreamController<CdpEvent>.broadcast();
  int _nextId = 0;
  bool _closed = false;

  /// Events from every tab.
  Stream<CdpEvent> get events => _events.stream;

  /// Starts Chrome headless and connects to it.
  static Future<Chrome> launch({required String executable, List<String> extraArgs = const <String>[]}) async {
    final Directory dataDir = await Directory.systemTemp.createTemp('crawlable_chrome_');
    final List<String> args = <String>[
      '--headless=new',
      '--remote-debugging-port=0',
      '--user-data-dir=${dataDir.path}',
      '--no-first-run',
      '--no-default-browser-check',
      '--disable-extensions',
      '--disable-background-networking',
      '--disable-sync',
      '--disable-dev-shm-usage',
      '--mute-audio',
      '--hide-scrollbars',
      '--use-angle=swiftshader',
      '--enable-unsafe-swiftshader',
      if (Platform.environment['CI'] == 'true' && Platform.isLinux) '--no-sandbox',
      ...extraArgs,
      'about:blank',
    ];
    final Process process = await Process.start(executable, args);
    final StringBuffer stderrLog = StringBuffer();
    process.stderr.transform(utf8.decoder).listen(stderrLog.write);
    process.stdout.drain<void>();

    final File portFile = File('${dataDir.path}${Platform.pathSeparator}DevToolsActivePort');
    final Stopwatch clock = Stopwatch()..start();
    List<String>? lines;
    while (clock.elapsed < const Duration(seconds: 30)) {
      if (portFile.existsSync()) {
        final List<String> read = portFile.readAsLinesSync();
        if (read.length >= 2 && read[0].trim().isNotEmpty) {
          lines = read;
          break;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (lines == null) {
      process.kill();
      throw ChromeException('Chrome did not start within 30 seconds.\n$stderrLog');
    }
    final String url = 'ws://127.0.0.1:${lines[0].trim()}${lines[1].trim()}';
    final WebSocket socket = await WebSocket.connect(url);
    return Chrome._(process, socket, dataDir);
  }

  void _onMessage(Object? message) {
    final Map<String, Object?> json = (jsonDecode(message! as String) as Map<Object?, Object?>).cast<String, Object?>();
    final Object? id = json['id'];
    if (id is int) {
      final Completer<Map<String, Object?>>? call = _calls.remove(id);
      if (call == null) {
        return;
      }
      final Object? error = json['error'];
      if (error != null) {
        call.completeError(ChromeException('DevTools error: ${jsonEncode(error)}'));
      } else {
        call.complete(
          ((json['result'] as Map<Object?, Object?>?) ?? const <Object?, Object?>{}).cast<String, Object?>(),
        );
      }
      return;
    }
    final Object? method = json['method'];
    if (method is String) {
      _events.add(
        CdpEvent(
          method,
          ((json['params'] as Map<Object?, Object?>?) ?? const <Object?, Object?>{}).cast<String, Object?>(),
          json['sessionId'] as String?,
        ),
      );
    }
  }

  void _onDone() {
    _closed = true;
    for (final Completer<Map<String, Object?>> call in _calls.values) {
      call.completeError(ChromeException('Chrome closed the connection.'));
    }
    _calls.clear();
  }

  /// Sends one DevTools command and returns its result.
  Future<Map<String, Object?>> send(String method, {Map<String, Object?>? params, String? sessionId}) {
    if (_closed) {
      return Future<Map<String, Object?>>.error(ChromeException('Chrome is not running.'));
    }
    final int id = _nextId++;
    final Completer<Map<String, Object?>> call = Completer<Map<String, Object?>>();
    _calls[id] = call;
    _socket.add(jsonEncode(<String, Object?>{'id': id, 'method': method, 'params': ?params, 'sessionId': ?sessionId}));
    return call.future;
  }

  /// Opens a new tab and returns it.
  ///
  /// When [prerender] is true the page sees `window.__crawlablePrerender`,
  /// as it does during `crawlable build`. Turn it off to see the page the
  /// way a visitor does.
  Future<ChromeTab> newTab({
    required int width,
    required int height,
    bool prerender = true,
    bool javascript = true,
  }) async {
    final Map<String, Object?> created = await send(
      'Target.createTarget',
      params: <String, Object?>{'url': 'about:blank'},
    );
    final String targetId = created['targetId']! as String;
    final Map<String, Object?> attached = await send(
      'Target.attachToTarget',
      params: <String, Object?>{'targetId': targetId, 'flatten': true},
    );
    final ChromeTab tab = ChromeTab._(this, targetId, attached['sessionId']! as String);
    await tab._init(width: width, height: height, prerender: prerender, javascript: javascript);
    return tab;
  }

  /// Stops Chrome and removes its temporary profile.
  Future<void> close() async {
    try {
      if (!_closed) {
        await send('Browser.close').timeout(const Duration(seconds: 5));
      }
    } on Object {
      // Killed below.
    }
    await _socket.close();
    _process.kill();
    await _process.exitCode.timeout(const Duration(seconds: 10), onTimeout: () => -1);
    for (int i = 0; i < 10; i++) {
      try {
        await _dataDir.delete(recursive: true);
        break;
      } on FileSystemException {
        // Chrome may still hold files open for a moment on Windows.
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
    await _events.close();
  }
}

/// One tab of a [Chrome].
class ChromeTab {
  ChromeTab._(this._chrome, this._targetId, this._sessionId);

  final Chrome _chrome;
  final String _targetId;
  final String _sessionId;

  /// Errors the page reported: uncaught exceptions and `console.error`.
  final List<String> errors = <String>[];
  StreamSubscription<CdpEvent>? _errorSubscription;

  Future<Map<String, Object?>> _send(String method, [Map<String, Object?>? params]) {
    return _chrome.send(method, params: params, sessionId: _sessionId);
  }

  Stream<CdpEvent> get _events => _chrome.events.where((CdpEvent e) => e.sessionId == _sessionId);

  Future<void> _init({
    required int width,
    required int height,
    required bool prerender,
    required bool javascript,
  }) async {
    _errorSubscription = _events.listen((CdpEvent e) {
      if (e.method == 'Runtime.exceptionThrown') {
        final Map<Object?, Object?>? details = e.params['exceptionDetails'] as Map<Object?, Object?>?;
        final Map<Object?, Object?>? exception = details?['exception'] as Map<Object?, Object?>?;
        errors.add('${exception?['description'] ?? details?['text'] ?? 'Uncaught exception'}');
      } else if (e.method == 'Runtime.consoleAPICalled' && e.params['type'] == 'error') {
        final List<Object?> args = (e.params['args'] as List<Object?>?) ?? const <Object?>[];
        errors.add(
          args
              .map((Object? a) {
                final Map<Object?, Object?>? arg = a as Map<Object?, Object?>?;
                return arg?['value'] ?? arg?['description'] ?? '';
              })
              .join(' '),
        );
      }
    });
    await _send('Page.enable');
    await _send('Runtime.enable');
    if (prerender) {
      await _send('Page.addScriptToEvaluateOnNewDocument', <String, Object?>{
        'source': 'window.__crawlablePrerender = true;',
      });
    }
    if (!javascript) {
      await _send('Emulation.setScriptExecutionDisabled', <String, Object?>{'value': true});
    }
    await _send('Emulation.setDeviceMetricsOverride', <String, Object?>{
      'width': width,
      'height': height,
      'deviceScaleFactor': 1,
      'mobile': false,
    });
  }

  /// Loads [url] and waits for its load event.
  Future<void> navigate(String url, {required Duration timeout}) async {
    final Future<CdpEvent> loaded = _events.firstWhere((CdpEvent e) => e.method == 'Page.loadEventFired');
    final Map<String, Object?> result = await _send('Page.navigate', <String, Object?>{'url': url});
    final Object? errorText = result['errorText'];
    if (errorText != null) {
      throw ChromeException('Could not load $url: $errorText');
    }
    await loaded.timeout(
      timeout,
      onTimeout: () => throw ChromeException('$url did not finish loading in ${timeout.inSeconds}s.'),
    );
  }

  /// Evaluates [expression], awaiting it if it is a promise, and returns its
  /// value as JSON-compatible Dart.
  Future<Object?> evaluate(String expression, {required Duration timeout}) async {
    final Map<String, Object?> result = await _send('Runtime.evaluate', <String, Object?>{
      'expression': expression,
      'awaitPromise': true,
      'returnByValue': true,
    }).timeout(timeout, onTimeout: () => throw ChromeException('The page did not answer in ${timeout.inSeconds}s.'));
    final Map<Object?, Object?>? exception = result['exceptionDetails'] as Map<Object?, Object?>?;
    if (exception != null) {
      final Map<Object?, Object?>? detail = exception['exception'] as Map<Object?, Object?>?;
      throw ChromeException('${detail?['description'] ?? exception['text']}');
    }
    return (result['result'] as Map<Object?, Object?>?)?['value'];
  }

  /// Saves a PNG screenshot of the viewport to [path].
  Future<void> screenshot(String path) async {
    final Map<String, Object?> shot = await _send('Page.captureScreenshot', <String, Object?>{'format': 'png'});
    await File(path).writeAsBytes(base64Decode(shot['data']! as String));
  }

  /// Closes the tab.
  Future<void> close() async {
    await _errorSubscription?.cancel();
    try {
      await _chrome.send('Target.closeTarget', params: <String, Object?>{'targetId': _targetId});
    } on ChromeException {
      // Already gone.
    }
  }
}

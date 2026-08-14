import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// Palabra's strongest claim is that it makes no network calls. This file is
/// what keeps that claim true after the person who made it has stopped thinking
/// about it.
///
/// Four layers, because no single check covers the ground:
///
///  1. the resolved dependency graph — the layer that would have caught `pdfrx`
///     dragging `http` and `url_launcher` in behind a PDF reader;
///  2. our own Dart source, for the direct `HttpClient`/`WebSocket`/
///     `Image.network` mistake a dependency scan cannot see;
///  3. our own NATIVE source. `AppDelegate.swift` and `MainActivity.kt` are
///     hand-written, they are excluded from `flutter analyze` by
///     `analysis_options.yaml`, and a `URLSession` there would open a socket
///     with no Dart involved at all — outside every other guard in this file;
///  4. the Android manifest source, for the permission itself.
///
/// What is deliberately NOT here: the MERGED release manifest. A Dart test
/// cannot produce one — it is an output of a real Gradle build — so that check
/// lives in `tools/verify_release.sh`, run by a human before a release. Any
/// version of this file that claimed to check the merged manifest would be
/// lying.

/// Packages that can open a connection, or hand a URL to something that will.
///
/// The last four were rejected by name during planning. They are listed here so
/// that re-adding one fails a test instead of failing a code review that, with
/// one developer, does not happen.
const _banned = <String, String>{
  'http': 'a general-purpose HTTP client',
  'http2': 'a general-purpose HTTP client',
  'dio': 'a general-purpose HTTP client',
  'web_socket_channel': 'opens web sockets',
  'web_socket': 'opens web sockets',
  'grpc': 'opens connections',
  'url_launcher': 'hands a URL to the system browser',
  'url_launcher_android': 'hands a URL to the system browser',
  'url_launcher_ios': 'hands a URL to the system browser',
  'google_fonts': 'downloads font files over HTTP on first use',
  'pdfrx': 'pulls http and url_launcher into the graph',
  'file_picker': 'pulls http and url_launcher into the graph',
  'syncfusion_flutter_pdf': 'cut with the PDF import feature',
};

/// Prefix families: any package whose name starts with one of these is an
/// online service client, whatever the rest of the name says.
const _bannedPrefixes = <String>[
  'firebase',
  'googleapis',
  'google_sign_in',
  'sentry',
  'posthog',
  'amplitude',
  'mixpanel',
];

/// Banned packages that ARE in the shipped graph today, mapped to the single
/// dependency each is allowed to arrive through.
///
/// An entry is a debt with a named creditor, not an exemption: `staleTolerated`
/// below fails when one stops being necessary, and a package that shows up via
/// any OTHER parent is not covered and fails immediately.
const _tolerated = <String, String>{
  // Declared by the Flutter team's file_selector platform interface and then
  // never imported by it — verified against the package source, `lib/` contains
  // no reference to `package:http` at all. It is a stale dependency
  // declaration, not a code path: nothing in file_selector_android or
  // file_selector_ios can reach it, and on Android the release build has no
  // INTERNET permission to use it with even if something did.
  'http': 'file_selector_platform_interface',
};

/// One thing the source must not contain, and why.
///
/// Patterns, not substrings. The substring form these replace let three
/// `dart:io` socket types through: `RawDatagramSocket` does not contain
/// "RawSocket" (it is Raw + Datagram + Socket), and neither `ServerSocket.bind`
/// nor `RawDatagramSocket.bind` contains "Socket.connect" — so the UDP and
/// listening-socket halves of `dart:io` were never covered at all.
class _Rule {
  _Rule(String pattern, this.reason) : pattern = RegExp(pattern);

  final RegExp pattern;
  final String reason;
}

/// Things our own Dart code must never contain.
final _forbiddenDart = <_Rule>[
  _Rule(r'package:http\b', 'an HTTP client import'),
  _Rule(r'dart:html', 'the browser networking library'),
  _Rule(r'dart:js_interop', 'browser interop'),
  _Rule(r'\bHttpClient\b', 'opens connections'),
  _Rule(r'\bHttpServer\b', 'accepts connections'),
  _Rule(r'\bInternetAddress\b', 'resolves hosts'),
  _Rule(r'\bNetworkInterface\b', 'enumerates the network stack'),
  // Every socket class in `dart:io` in one pattern: Socket, RawSocket,
  // SecureSocket, RawSecureSocket, ServerSocket, RawServerSocket,
  // SecureServerSocket, RawSecureServerSocket and RawDatagramSocket. The word
  // boundary is what keeps it off `WebSocket` (its own rule below, with its own
  // reason) and off a name like `MockSocket` that has nothing to do with io.
  _Rule(r'\b(Raw)?(Secure)?(Datagram|Server)?Socket\b', 'opens a socket'),
  _Rule(r'\bWebSocket\b', 'opens a web socket'),
  _Rule(r'url_launcher', 'hands a URL to the system browser'),
  _Rule(r'\bNetworkImage\b', 'fetches an image over HTTP'),
  _Rule(r'\bImage\.network\b', 'fetches an image over HTTP'),
];

/// Things our hand-written native code must never contain.
///
/// One list for Swift, Kotlin, Java and Objective-C rather than four: the file
/// extensions differ, the question does not, and a rule that is inert on three
/// of them costs nothing. What each entry buys is a socket that Dart cannot see
/// — `URLSession.shared.dataTask` inside `AppDelegate.swift` would be invisible
/// to every other check in this file, and would not even be analysed, because
/// `analysis_options.yaml` excludes `ios/` and `macos/` outright.
final _forbiddenNative = <_Rule>[
  // Apple: Foundation, Network.framework, CFNetwork, and the two web views —
  // a WebView is a browser, and loading anything into one is a network call
  // wearing a UI.
  _Rule(r'\b(NS)?URLSession\b', 'the Foundation HTTP client'),
  _Rule(r'\b(NS)?URLRequest\b', 'builds an HTTP request'),
  _Rule(r'\b(NS)?URLConnection\b', 'opens a connection'),
  _Rule(r'\bNW(Connection|Listener|Browser|Endpoint)\b', 'Network.framework'),
  _Rule(r'\bimport\s+Network', 'Network.framework'),
  _Rule(r'\bCF(Socket|Stream|Host|ReadStream|WriteStream)', 'CFNetwork'),
  _Rule(r'\bSCNetworkReachability', 'probes for a network'),
  _Rule(r'\b(WK|UI)WebView\b', 'a web view loads remote content'),
  // Android.
  _Rule(r'\bjava\.net\.', 'the Java networking package'),
  _Rule(r'\bHttps?URLConnection\b', 'opens an HTTP connection'),
  _Rule(r'\bopenConnection\s*\(', 'opens a connection'),
  _Rule(r'\b[Oo]kHttp|\bokhttp3\b', 'an HTTP client'),
  _Rule(r'\bRetrofit\b', 'an HTTP client'),
  _Rule(r'\bWebView\b', 'a web view loads remote content'),
  _Rule(r'\bloadUrl\s*\(', 'navigates a web view'),
  _Rule(r'\bInetAddress\b', 'resolves hosts'),
  _Rule(r'\bConnectivityManager\b', 'inspects the network state'),
  // The Android equivalent of `url_launcher`, which is a banned dependency on
  // the Dart side; hiding the same hand-off in an Intent would not make it a
  // different act.
  _Rule(r'\bACTION_VIEW\b', 'hands a URI to another app'),
  // Both platforms.
  _Rule(r'\b(Datagram|Server|Multicast|SSL)?Socket\b', 'opens a socket'),
  _Rule(r'\bgetaddrinfo\b|\bgethostbyname\b', 'resolves a host'),
];

/// The hand-written native trees, and the extensions worth reading in each.
///
/// `windows/`, `linux/` and `web/` are absent from this repo; if one is ever
/// added it arrives with its own `Runner`, and this map is where it must be
/// declared. The test below fails if any of these roots stops producing files,
/// so a rename cannot turn the scan into a no-op that passes.
const _nativeRoots = <String, List<String>>{
  'ios/Runner': ['.swift', '.h', '.m'],
  'macos/Runner': ['.swift'],
  'android/app/src/main/kotlin': ['.kt'],
  'android/app/src/main/java': ['.java'],
};

/// Files that must be inside the native scan for it to mean anything.
const _nativeMustScan = <String>[
  'ios/Runner/AppDelegate.swift',
  'ios/Runner/SceneDelegate.swift',
  'macos/Runner/AppDelegate.swift',
  'macos/Runner/MainFlutterWindow.swift',
  'android/app/src/main/kotlin/com/palabra/palabra/MainActivity.kt',
];

/// Escape hatch for an honest exception, written on the offending line.
const _exemptMarker = '// no-network-exempt';

void main() {
  late _Graph graph;

  setUpAll(() {
    graph = _Graph.resolve();
  });

  group('shipped dependency graph', () {
    test('the resolved graph matches pubspec.lock', () {
      // Everything below reads `.dart_tool/package_graph.json`, which pub
      // rewrites on `pub get`. Comparing it against the lockfile is what stops
      // a stale graph from quietly making the real checks vacuous.
      expect(
        graph.allPackages,
        _lockedPackages(),
        reason:
            'package_graph.json disagrees with pubspec.lock — '
            'run `flutter pub get` and re-run this test',
      );
    });

    test('nothing that can open a connection reaches a phone', () {
      // The SHIPPED closure, not the whole lockfile: build_runner legitimately
      // pulls web_socket_channel and shelf, and failing on those would make the
      // guard noise that gets deleted. What matters is what a build can carry
      // onto a device.
      final violations = <String>[];
      for (final package in graph.shipped) {
        final reason = _bannedReason(package);
        if (reason == null) continue;

        final parents = graph.parentsOf(package);
        final allowedParent = _tolerated[package];
        if (allowedParent != null &&
            parents.isNotEmpty &&
            parents.difference({allowedParent}).isEmpty) {
          continue;
        }
        violations.add(
          '$package ($reason) is in the shipped graph via '
          '${parents.isEmpty ? "a direct dependency" : parents.join(", ")}',
        );
      }
      expect(violations, isEmpty, reason: violations.join('\n'));
    });

    test('no banned package is a direct dependency', () {
      // Separate from the closure check because a direct dependency is a
      // decision somebody made, and `_tolerated` must never cover one.
      final pubspec =
          loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
      final direct = <String>{
        ...?(pubspec['dependencies'] as YamlMap?)?.keys.cast<String>(),
        ...?(pubspec['dev_dependencies'] as YamlMap?)?.keys.cast<String>(),
      };
      expect(direct.where((p) => _bannedReason(p) != null), isEmpty);
    });

    test('the tolerated arrivals are all still real', () {
      final stale = <String>[];
      for (final entry in _tolerated.entries) {
        if (!graph.shipped.contains(entry.key)) {
          stale.add(
            '${entry.key} is no longer in the shipped graph — delete its '
            'entry from _tolerated',
          );
          continue;
        }
        final parents = graph.parentsOf(entry.key);
        if (!parents.contains(entry.value)) {
          stale.add(
            '${entry.key} no longer arrives via ${entry.value} (now: '
            '${parents.join(", ")}) — re-verify before updating _tolerated',
          );
        }
      }
      expect(stale, isEmpty, reason: stale.join('\n'));
    });

    test('no url_launcher implementation exists for a phone', () {
      // share_plus brings url_launcher_web, _linux and _windows for its desktop
      // and web share paths. Those cannot run on Android or iOS: the packages
      // that could, url_launcher_android and url_launcher_ios, are absent, and
      // this is the assertion that says so out loud rather than leaving the
      // family looking harmless because most of it happens to be inert.
      expect(graph.shipped, isNot(contains('url_launcher_android')));
      expect(graph.shipped, isNot(contains('url_launcher_ios')));
      expect(graph.shipped, contains('url_launcher_web'));
    });
  });

  group('source', () {
    test('no file under lib/ reaches for the network', () {
      final violations = <String>[];
      for (final file in _sourceFiles(Directory('lib'), const ['.dart'])) {
        violations.addAll(
          _scan(file.path, file.readAsStringSync(), _forbiddenDart),
        );
      }
      expect(violations, isEmpty, reason: violations.join('\n'));
    });

    test('no hand-written native source reaches for the network', () {
      // The layer nothing else covers. These files are ours, they are not Dart,
      // and `analysis_options.yaml` excludes `android/`, `ios/` and `macos/`
      // from the analyzer — so a socket opened here would be caught by no
      // dependency scan, no lint and no Dart test, and on Android it would not
      // even need the INTERNET permission removed from the manifest to be a
      // decision somebody made silently.
      final violations = <String>[];
      final scanned = <String>[];
      for (final root in _nativeRoots.entries) {
        for (final file in _sourceFiles(Directory(root.key), root.value)) {
          scanned.add(file.path);
          violations.addAll(
            _scan(file.path, file.readAsStringSync(), _forbiddenNative),
          );
        }
      }

      expect(violations, isEmpty, reason: violations.join('\n'));
      // A scan that reads no files passes for the wrong reason. Naming the
      // files is what stops a moved directory from turning this into a test
      // that always agrees with you.
      expect(scanned, containsAll(_nativeMustScan));
    });

    test('the Dart scanner catches every dart:io socket class', () {
      // This fixture is the test. Each line below was legal under the substring
      // patterns this scanner used to carry: `RawDatagramSocket` does not
      // contain "RawSocket", and `bind` is not `connect`. A UDP socket and a
      // listening socket are exactly as much of a network call as a client one.
      const fixture = '''
final a = await Socket.connect(host, 443);
final b = await SecureSocket.connect(host, 443);
final c = await RawDatagramSocket.bind(host, 0);
final d = await ServerSocket.bind(host, 0);
final e = await RawSecureServerSocket.bind(host, 0);
final f = await InternetAddress.lookup(host);
''';
      expect(
        _scan('lib/fixture.dart', fixture, _forbiddenDart),
        hasLength(6),
        reason: 'every line of the fixture must be flagged',
      );
    });

    test('the native scanner catches a connection opened without Dart', () {
      const swift = '''
import Network
let task = URLSession.shared.dataTask(with: URLRequest(url: url))
''';
      const kotlin = '''
val connection = java.net.URL(spec).openConnection() as HttpURLConnection
''';

      expect(
        _scan('ios/Runner/Fixture.swift', swift, _forbiddenNative),
        hasLength(3), // import Network, URLSession, URLRequest
      );
      expect(
        _scan('android/.../Fixture.kt', kotlin, _forbiddenNative),
        hasLength(3), // java.net., openConnection(, HttpURLConnection
      );
    });

    test('a comment describing the rules is not a violation of them', () {
      // The escape hatch that keeps this file's own prose — and the paragraphs
      // in `tts_service.dart` about system speech engines — from failing the
      // build they document.
      const fixture = '''
// URLSession is exactly what must never appear here.
let x = 1 // Socket, but only in a comment
''';
      expect(
        _scan('ios/Runner/Fixture.swift', fixture, _forbiddenNative),
        isEmpty,
      );
    });
  });

  group('platform configuration', () {
    test('the Android manifest removes the INTERNET permission', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' ');

      expect(
        manifest,
        contains('xmlns:tools="http://schemas.android.com/tools"'),
        reason: 'the tools namespace is what makes tools:node usable',
      );
      expect(
        RegExp(
          r'<uses-permission[^>]*android\.permission\.INTERNET[^>]*'
          r'tools:node="remove"[^>]*/>',
        ).hasMatch(manifest),
        isTrue,
        reason:
            'without tools:node="remove" any merged plugin manifest can '
            'reintroduce INTERNET into the release build',
      );
    });

    test('the debug manifests keep INTERNET, and only they do', () {
      // Hot reload needs the permission. If a future change moved the removal
      // marker somewhere that outranks these, development would break in a way
      // that looks like a network fault rather than a manifest edit.
      for (final flavour in const ['debug', 'profile']) {
        expect(
          File('android/app/src/$flavour/AndroidManifest.xml')
              .readAsStringSync(),
          contains('android.permission.INTERNET'),
          reason: '$flavour needs INTERNET for the Flutter tooling',
        );
      }
      expect(
        File('android/app/src/release/AndroidManifest.xml').existsSync(),
        isFalse,
        reason:
            'a release manifest overlay would outrank the main one; if it is '
            'ever added it must not grant INTERNET',
      );
    });

    test('iOS declares no transport-security exception', () {
      // These keys only ever exist to permit connections. In an app that makes
      // none, either is a sign that something started making them.
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, isNot(contains('NSAppTransportSecurity')));
      expect(plist, isNot(contains('NSAllowsArbitraryLoads')));
      expect(plist, contains('<key>ITSAppUsesNonExemptEncryption</key>'));
    });

    test('the macOS release build is denied the network by the sandbox', () {
      // The macOS analogue of the missing INTERNET permission, and the same
      // kind of guarantee: inside the App Sandbox, a process without
      // `network.client` cannot connect however hard its code tries. The debug
      // profile keeps `network.server` because the Dart VM service listens on
      // localhost for hot reload — which is why the two files are asserted
      // separately rather than together.
      final release = File('macos/Runner/Release.entitlements')
          .readAsStringSync();
      expect(release, contains('com.apple.security.app-sandbox'));
      expect(release, isNot(contains('com.apple.security.network.client')));
      expect(release, isNot(contains('com.apple.security.network.server')));
    });
  });
}

/// Why [package] may not ship, or null if it may.
String? _bannedReason(String package) {
  final named = _banned[package];
  if (named != null) return named;
  for (final prefix in _bannedPrefixes) {
    if (package.startsWith(prefix)) {
      return 'matches the banned family "$prefix*"';
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// The resolved package graph
// ---------------------------------------------------------------------------

/// `.dart_tool/package_graph.json`, reduced to the two questions this file asks:
/// what can reach a device, and who brought it.
class _Graph {
  _Graph._(this.allPackages, this.shipped, this._parents);

  factory _Graph.resolve() {
    final file = File('.dart_tool/package_graph.json');
    if (!file.existsSync()) {
      throw StateError(
        'missing .dart_tool/package_graph.json — run `flutter pub get` first. '
        'This test needs the dependency EDGES, which pubspec.lock does not '
        'record: without them a dev-only package looks exactly like one that '
        'ships.',
      );
    }
    final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final packages = (json['packages']! as List<Object?>)
        .cast<Map<String, Object?>>();

    final dependencies = <String, List<String>>{
      for (final package in packages)
        package['name']!
            as String: (package['dependencies'] as List<Object?>? ?? const [])
            .cast<String>(),
    };

    final root = (json['roots']! as List<Object?>).cast<String>().single;
    final shipped = <String>{};
    final parents = <String, Set<String>>{};
    // Seeded from the root's `dependencies` only: `devDependencies` are the
    // build-time half of the graph and cannot reach a device.
    final queue = [...dependencies[root]!];
    while (queue.isNotEmpty) {
      final package = queue.removeLast();
      if (!shipped.add(package)) continue;
      for (final child in dependencies[package] ?? const <String>[]) {
        (parents[child] ??= <String>{}).add(package);
        queue.add(child);
      }
    }

    return _Graph._(dependencies.keys.toSet()..remove(root), shipped, parents);
  }

  /// Every resolved package, dev included.
  final Set<String> allPackages;

  /// The transitive closure of the root's runtime dependencies.
  final Set<String> shipped;

  final Map<String, Set<String>> _parents;

  Set<String> parentsOf(String package) =>
      _parents[package]?.intersection(shipped) ?? const {};
}

/// Package names in `pubspec.lock`, which is a flat two-space-indented map.
Set<String> _lockedPackages() {
  final names = <String>{};
  final entry = RegExp(r'^  ([a-z0-9_]+):$');
  for (final line in File('pubspec.lock').readAsLinesSync()) {
    final match = entry.firstMatch(line);
    if (match != null) names.add(match.group(1)!);
  }
  return names;
}

// ---------------------------------------------------------------------------
// Source scanning
// ---------------------------------------------------------------------------

Iterable<File> _sourceFiles(Directory root, List<String> extensions) sync* {
  if (!root.existsSync()) return;
  final files =
      root
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => extensions.any(f.path.endsWith))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  yield* files;
}

/// Every [rules] violation in [source], as `path:line: pattern — reason`.
///
/// Comments are blanked first (see [_stripComments]) and a line carrying
/// [_exemptMarker] is skipped entirely, so the rules can be written down in
/// prose next to the code they govern.
List<String> _scan(String path, String source, List<_Rule> rules) {
  final violations = <String>[];
  final raw = source.split('\n');
  final code = _stripComments(source).split('\n');
  for (var i = 0; i < code.length; i++) {
    if (i < raw.length && raw[i].contains(_exemptMarker)) continue;
    for (final rule in rules) {
      if (rule.pattern.hasMatch(code[i])) {
        violations.add(
          '$path:${i + 1}: `${rule.pattern.pattern}` — ${rule.reason}',
        );
      }
    }
  }
  return violations;
}

/// Blanks comments while preserving line numbers, so prose explaining the rules
/// — including the paragraphs in this repo that name the forbidden APIs — never
/// fails the build. String contents are kept, so an import written as a literal
/// is still caught.
///
/// The one heuristic: `//` immediately after a colon is a URL inside a string,
/// not a comment. Without it a licence URL in a Russian attribution block would
/// blank the rest of its line and hide anything after it.
///
/// Used unchanged on Swift, Kotlin, Java and Objective-C: all four spell
/// comments `//` and `/* */` exactly as Dart does. Swift's nested block comments
/// would end a comment early here, which can only ever cause a FALSE POSITIVE —
/// the safe direction for a guard.
String _stripComments(String source) {
  final out = StringBuffer();
  var i = 0;
  while (i < source.length) {
    final c = source[i];
    if (c == '/' && i + 1 < source.length) {
      final next = source[i + 1];
      if (next == '/' && (i == 0 || source[i - 1] != ':')) {
        while (i < source.length && source[i] != '\n') {
          out.write(' ');
          i++;
        }
        continue;
      }
      if (next == '*') {
        out.write('  ');
        i += 2;
        while (i < source.length &&
            !(source[i] == '*' &&
                i + 1 < source.length &&
                source[i + 1] == '/')) {
          out.write(source[i] == '\n' ? '\n' : ' ');
          i++;
        }
        if (i < source.length) {
          out.write('  ');
          i += 2;
        }
        continue;
      }
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

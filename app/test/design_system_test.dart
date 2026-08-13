import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/palabra_async.dart';
import 'package:palabra/src/ui/palabra_error_view.dart';
import 'package:palabra/src/ui/palabra_messenger.dart';
import 'package:palabra/src/ui/spanish_text.dart';
import 'package:yaml/yaml.dart';

/// Files under `lib/src/features/**` that are knowingly still breaking the
/// rules, each with the task that removes the entry.
///
/// This list is the whole reason the test can land NOW instead of after the
/// screens are rewritten. A test that is red for four waves is not a test —
/// people stop reading its output and it protects nothing. An allowlist with a
/// named owner is a debt with a due date.
///
/// The `staleAllowlist` test below fails if an entry stops being needed, so an
/// entry cannot outlive the violation it covers.
const _allowlist = <String, String>{
  'lib/src/features/capture/capture_screen.dart':
      'Two inlined `TextStyle(fontFamily: Georgia, ...)` copies of the '
      'italic-serif rule (~lines 174 and 216) plus every Russian string '
      'still hard-coded. Both are fixed by T5.1, which replaces the styles '
      'with SpanishText and the strings with AppLocalizations; removing '
      'this entry is an acceptance criterion of that task.',
};

/// Raw values a feature file must never construct. Tokens live in
/// `lib/src/theme/`, components in `lib/src/ui/`, and a screen that reaches
/// past both is how a design system dies — quietly, one "just this once" at a
/// time, with nobody to review it because there is one developer.
const _forbidden = <String, String>{
  'TextStyle(': 'use PalabraTypography or SpanishText',
  'Color(0x': 'use PalabraColors',
  'fontFamily:': 'use PalabraTypography',
};

/// Escape hatch for the rare honest exception, on the offending line itself.
const _exemptMarker = '// design-system-exempt';

final _cyrillic = RegExp(r'[Ѐ-ӿ]');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('design system', () {
    test('no feature file constructs a raw style, colour or font', () {
      final violations = <String>[];
      for (final file in _featureFiles()) {
        if (_allowlist.containsKey(file.relative)) continue;
        for (final hit in _rawStyleHits(file)) {
          violations.add(hit);
        }
      }
      expect(violations, isEmpty, reason: violations.join('\n'));
    });

    test('no feature file hard-codes a Russian string', () {
      // Cyrillic in a feature file means a string that gen_l10n does not know
      // about: it cannot be reviewed as copy, and the "every user-facing string
      // comes from the ARB" rule rots one screen at a time.
      final violations = <String>[];
      for (final file in _featureFiles()) {
        if (_allowlist.containsKey(file.relative)) continue;
        for (final hit in _cyrillicLiteralHits(file)) {
          violations.add(hit);
        }
      }
      expect(violations, isEmpty, reason: violations.join('\n'));
    });

    test('the allowlist has no stale entries', () {
      final stale = <String>[];
      for (final entry in _allowlist.entries) {
        final file = File(entry.key);
        if (!file.existsSync()) {
          stale.add('${entry.key}: file is gone — delete the allowlist entry');
          continue;
        }
        final scanned = _SourceFile.read(file);
        final clean =
            _rawStyleHits(scanned).isEmpty &&
            _cyrillicLiteralHits(scanned).isEmpty;
        if (clean) {
          stale.add(
            '${entry.key}: no longer violates anything — delete the '
            'allowlist entry',
          );
        }
      }
      expect(stale, isEmpty, reason: stale.join('\n'));
    });
  });

  group('bundled fonts', () {
    setUpAll(() async {
      await _loadFamily('Literata', const [
        'assets/fonts/Literata.ttf',
        'assets/fonts/Literata-Italic.ttf',
      ]);
      await _loadFamily('Inter', const ['assets/fonts/Inter.ttf']);
    });

    test('both families resolve and are actually used', () {
      // A family Flutter cannot find silently falls back, which is exactly the
      // bug being fixed here: the old theme asked for Georgia with a Literata
      // fallback and got NEITHER on Android. Measuring against a deliberately
      // missing family is the only way a test can tell "used" from "fell back".
      final fallbackWidth = _width('la palabra', family: '__no_such_family__');
      expect(_width('la palabra', family: 'Literata'), isNot(fallbackWidth));
      expect(_width('la palabra', family: 'Inter'), isNot(fallbackWidth));
    });

    test('render Cyrillic and Spanish diacritics', () async {
      const russian = 'Привет, ёжик!';
      const spanish = 'el niño años ¿qué? ¡olé!';
      final fallbackRu = _width(russian, family: '__no_such_family__');
      final fallbackEs = _width(spanish, family: '__no_such_family__');

      for (final family in const ['Literata', 'Inter']) {
        expect(_width(russian, family: family), isNot(fallbackRu));
        expect(_width(spanish, family: family), isNot(fallbackEs));
      }

      // And the glyphs are genuinely in the files rather than being pulled from
      // a host font that will not exist on a phone.
      for (final asset in const [
        'assets/fonts/Literata.ttf',
        'assets/fonts/Literata-Italic.ttf',
        'assets/fonts/Inter.ttf',
      ]) {
        final coverage = await _coverageOf(asset);
        for (final rune in '$russian$spanish'.runes) {
          if (rune == 0x20) continue;
          expect(
            coverage.covers(rune),
            isTrue,
            reason:
                '$asset is missing U+${rune.toRadixString(16).toUpperCase()}',
          );
        }
      }
    });

    test('IPA renders in Inter because Literata cannot show it', () async {
      // Measured against the shipped bundle, and the reason PalabraTypography
      // has a dedicated `ipa` style at all: 22 of the characters the bundle's
      // IPA strings use are absent from Literata — ɾ alone appears 443 times —
      // so 37% of those strings would be tofu in the serif.
      const literataMissing = [
        0x0254,
        0x025B,
        0x025F,
        0x0263,
        0x026A,
        0x026D,
        0x0270,
        0x0271,
        0x0272,
        0x027E,
        0x0283,
        0x028E,
        0x029D,
        0x02A7,
        0x02D0,
        0x031E,
        0x0320,
        0x0329,
        0x032A,
        0x032F,
        0x033A,
        0x0361,
      ];
      // The six Inter is missing too are combining diacritics, which is what
      // `ipaFallback` is for; they touch 3% of the strings.
      const interMissing = [0x031E, 0x0320, 0x0329, 0x032A, 0x032F, 0x033A];

      final literata = await _coverageOf('assets/fonts/Literata.ttf');
      final inter = await _coverageOf('assets/fonts/Inter.ttf');

      for (final cp in literataMissing) {
        expect(
          literata.covers(cp),
          isFalse,
          reason:
              'Literata gained U+${cp.toRadixString(16).toUpperCase()} — '
              're-measure before moving IPA back to the serif',
        );
      }
      for (final cp in literataMissing) {
        if (interMissing.contains(cp)) continue;
        expect(
          inter.covers(cp),
          isTrue,
          reason: 'Inter must cover U+${cp.toRadixString(16).toUpperCase()}',
        );
      }

      expect(PalabraTypography.ipa.fontFamily, PalabraTypography.sans);
      expect(PalabraTypography.ipa.fontFamilyFallback, isNotEmpty);
    });

    test('fontWeight drives the wght axis of the variable fonts', () async {
      // These are variable fonts, so weight is an axis, not a second file. If a
      // future engine stopped mapping fontWeight onto `wght` it would fall back
      // to synthetic emboldening — which looks wrong and cannot render a weight
      // LIGHTER than the default at all. Both halves are asserted.
      for (final family in const ['Literata', 'Inter']) {
        final viaWeight = await _ink(
          'Hamburgefonstiv',
          family: family,
          weight: ui.FontWeight.w600,
        );
        final viaAxis = await _ink(
          'Hamburgefonstiv',
          family: family,
          variations: const [ui.FontVariation('wght', 600)],
        );
        expect(viaWeight, closeTo(viaAxis, 0.5), reason: family);

        final regular = await _ink('Hamburgefonstiv', family: family);
        final light = await _ink(
          'Hamburgefonstiv',
          family: family,
          weight: ui.FontWeight.w200,
        );
        expect(light, lessThan(regular), reason: family);
        expect(viaWeight, greaterThan(regular), reason: family);
      }
    });

    test('Literata italic is a true italic, not a synthesised slant', () {
      // A synthesised oblique is a shear: it keeps the upright advances exactly.
      // A real italic has its own letterforms and its own metrics. Since every
      // Spanish word in this app is italic, a fake slant would be visible on
      // every screen of the product.
      final upright = _width('la palabra', family: 'Literata');
      final italic = _width('la palabra', family: 'Literata', italic: true);
      expect(italic, isNot(closeTo(upright, 0.01)));
    });
  });

  group('ui kit', () {
    testWidgets('SpanishText is italic serif and announces its language', (
      tester,
    ) async {
      await tester.pumpWidget(_harness(const SpanishText('la casa')));

      final style = tester.widget<Text>(find.text('la casa')).style!;
      expect(style.fontStyle, FontStyle.italic);
      expect(style.fontFamily, PalabraTypography.serif);
      // Without this prefix a screen reader announces «casa» in the Russian
      // voice, as "каса", with nothing to signal that it changed language.
      expect(find.bySemanticsLabel('по-испански: la casa'), findsOneWidget);
    });

    testWidgets(
      'PalabraAsync stays silent, then shows blocks, never a spinner',
      (tester) async {
        final controller = StreamController<List<String>>();
        addTearDown(controller.close);

        await tester.pumpWidget(
          _harness(
            PalabraAsync<List<String>>(
              stream: controller.stream,
              builder: (context, data) => Text(data.join()),
            ),
          ),
        );

        // A local query answers in single-digit milliseconds; a loading state
        // here would be a flash of anxiety, not information.
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(SizedBox), findsWidgets);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        await tester.pump(const Duration(milliseconds: 100));
        final blocks = tester.widgetList<Container>(find.byType(Container));
        expect(blocks, isNotEmpty);
        expect(
          blocks.every(
            (c) =>
                (c.decoration as BoxDecoration?)?.color ==
                PalabraColors.sandTint,
          ),
          isTrue,
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);

        controller.add(const ['готово']);
        await tester.pump();
        await tester.pump();
        expect(find.text('готово'), findsOneWidget);
      },
    );

    testWidgets('PalabraMessenger lifts the snackbar clear of the tab bar', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => PalabraMessenger.show(context, 'сохранено'),
              child: const Text('tap'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('tap'));
      await tester.pump();
      expect(
        (tester.widget<SnackBar>(find.byType(SnackBar)).margin as EdgeInsets)
            .bottom,
        16,
      );

      await tester.pumpWidget(
        _harness(
          _FakeShell(
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => PalabraMessenger.show(context, 'сохранено'),
                child: const Text('tap'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('tap'));
      await tester.pump();
      expect(
        (tester.widget<SnackBar>(find.byType(SnackBar)).margin as EdgeInsets)
            .bottom,
        80,
      );
    });

    testWidgets('PalabraErrorView keeps the raw error one tap away', (
      tester,
    ) async {
      await tester.pumpWidget(
        _harness(
          const PalabraErrorView(error: 'schema v1, this build needs v2'),
        ),
      );

      expect(find.text('schema v1, this build needs v2'), findsNothing);
      await tester.tap(find.text('Подробности'));
      await tester.pumpAndSettle();
      // There is no crash reporting anywhere in this product, so this text is
      // the only route a failure has out of the device.
      expect(find.text('schema v1, this build needs v2'), findsOneWidget);
    });

    test('badges are sage with espresso numerals, never red', () {
      // Material's default badge colour is `colorScheme.error`. A red badge is
      // a manipulation device; a sage one is a fact.
      final theme = PalabraTheme.light;
      expect(theme.badgeTheme.backgroundColor, PalabraColors.sage);
      expect(theme.badgeTheme.textColor, PalabraColors.espresso);
      expect(theme.colorScheme.error, isNot(const Color(0xFFB3261E)));
      expect(theme.navigationBarTheme.backgroundColor, PalabraColors.cream);
      // Dark mode is not supported, and pointing darkTheme at light is what
      // stops a dark phone getting Material's dark dialogs over a cream page.
      expect(PalabraTheme.dark.scaffoldBackgroundColor, PalabraColors.cream);
    });
  });

  group('pubspec', () {
    late YamlMap pubspec;

    setUpAll(() {
      pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    });

    test('no forbidden package has crept in', () {
      // Each of these was rejected for a specific reason, all of them easy to
      // forget six months from now: google_fonts fetches over HTTP on first
      // use; pdfrx and file_picker drag http/url_launcher into an app whose
      // headline claim is that it makes no network calls; fsrs is vendored so
      // our five patches and the MIT notice stay auditable; the rest are state
      // and routing packages the architecture deliberately does without.
      const forbidden = [
        'google_fonts',
        'fsrs',
        'pdfrx',
        'file_picker',
        'syncfusion_flutter_pdf',
        'flutter_local_notifications',
        'go_router',
        'riverpod',
        'flutter_riverpod',
        'provider',
        'rxdart',
        'freezed',
        'http',
        'url_launcher',
      ];
      final declared = <String>{
        ...?(pubspec['dependencies'] as YamlMap?)?.keys.cast<String>(),
        ...?(pubspec['dev_dependencies'] as YamlMap?)?.keys.cast<String>(),
      };
      expect(declared.intersection(forbidden.toSet()), isEmpty);
    });

    test('declares the fonts, with a real italic file', () {
      final families = <String, Map<String, Object?>>{};
      for (final entry
          in (pubspec['flutter'] as YamlMap)['fonts'] as YamlList) {
        final map = entry as YamlMap;
        for (final font in map['fonts'] as YamlList) {
          final f = font as YamlMap;
          families['${map['family']}|${f['asset']}'] = {'style': f['style']};
        }
      }
      expect(families.keys, contains('Literata|assets/fonts/Literata.ttf'));
      expect(families.keys, contains('Inter|assets/fonts/Inter.ttf'));
      expect(
        families['Literata|assets/fonts/Literata-Italic.ttf']?['style'],
        'italic',
      );
    });

    test('ships the fonts and their licences as assets', () {
      final assets = ((pubspec['flutter'] as YamlMap)['assets'] as YamlList)
          .cast<String>();
      expect(assets, contains('assets/fonts/'));
      // The seed TSV is a lossier duplicate of the bundle and must not ship.
      expect(assets, isNot(contains('assets/dictionary/seed_inbox.tsv')));
      for (final licence in const [
        'assets/fonts/OFL-Literata.txt',
        'assets/fonts/OFL-Inter.txt',
      ]) {
        expect(
          File(licence).existsSync(),
          isTrue,
          reason: '$licence must ship with the fonts',
        );
      }
    });
  });
}

// ---------------------------------------------------------------------------
// Widget harness
// ---------------------------------------------------------------------------

/// The app as the kit sees it: forced Russian, the real theme, one screen.
Widget _harness(Widget child) => MaterialApp(
  locale: const Locale('ru'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: PalabraTheme.light,
  home: Scaffold(body: child),
);

/// Stands in for T4.1's `HomeShellScope`, which implements the same marker.
class _FakeShell extends InheritedWidget implements PalabraShellMarker {
  const _FakeShell({required super.child});

  @override
  bool get insideShell => true;

  @override
  bool updateShouldNotify(_FakeShell oldWidget) => false;
}

// ---------------------------------------------------------------------------
// Source scanning
// ---------------------------------------------------------------------------

Iterable<_SourceFile> _featureFiles() sync* {
  final root = Directory('lib/src/features');
  if (!root.existsSync()) return;
  final files =
      root
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final file in files) {
    yield _SourceFile.read(file);
  }
}

Iterable<String> _rawStyleHits(_SourceFile file) sync* {
  for (var i = 0; i < file.codeLines.length; i++) {
    if (file.rawAt(i).contains(_exemptMarker)) continue;
    for (final entry in _forbidden.entries) {
      if (file.codeLines[i].contains(entry.key)) {
        yield '${file.relative}:${i + 1}: '
            '`${entry.key}` — ${entry.value}';
      }
    }
  }
}

Iterable<String> _cyrillicLiteralHits(_SourceFile file) sync* {
  for (final literal in file.literals) {
    if (!_cyrillic.hasMatch(literal.value)) continue;
    if (file.rawAt(literal.line - 1).contains(_exemptMarker)) continue;
    yield '${file.relative}:${literal.line}: hard-coded Russian '
        '"${literal.value}" — move it to lib/src/l10n/app_ru.arb';
  }
}

class _StringLiteral {
  const _StringLiteral(this.line, this.value);
  final int line;
  final String value;
}

/// A Dart file split into what the compiler sees and what a reader wrote.
///
/// The checks run against code with comments blanked out, so a comment that
/// mentions `TextStyle(` — including the ones in this repo explaining why you
/// must not write one — never fails the build. String contents are kept in the
/// code view so `fontFamily: 'Georgia'` is still caught.
class _SourceFile {
  _SourceFile._(this.relative, this.rawLines, this.codeLines, this.literals);

  factory _SourceFile.read(File file) {
    final source = file.readAsStringSync();
    final code = StringBuffer();
    final literals = <_StringLiteral>[];

    var line = 1;
    var i = 0;
    while (i < source.length) {
      final c = source[i];

      if (c == '\n') {
        code.write(c);
        line++;
        i++;
        continue;
      }

      if (c == '/' && i + 1 < source.length) {
        final next = source[i + 1];
        if (next == '/') {
          while (i < source.length && source[i] != '\n') {
            code.write(' ');
            i++;
          }
          continue;
        }
        if (next == '*') {
          code.write('  ');
          i += 2;
          while (i < source.length &&
              !(source[i] == '*' &&
                  i + 1 < source.length &&
                  source[i + 1] == '/')) {
            if (source[i] == '\n') {
              code.write('\n');
              line++;
            } else {
              code.write(' ');
            }
            i++;
          }
          if (i < source.length) {
            code.write('  ');
            i += 2;
          }
          continue;
        }
      }

      if (c == "'" || c == '"') {
        final startLine = line;
        final quote = c;
        final triple =
            i + 2 < source.length &&
            source[i + 1] == quote &&
            source[i + 2] == quote;
        final delimiter = triple ? quote * 3 : quote;
        code.write(delimiter);
        i += delimiter.length;

        final value = StringBuffer();
        while (i < source.length) {
          if (source[i] == r'\' && i + 1 < source.length) {
            value.write(source.substring(i, i + 2));
            code.write(source.substring(i, i + 2));
            i += 2;
            continue;
          }
          if (source.startsWith(delimiter, i)) break;
          if (source[i] == '\n') {
            line++;
            // Only triple-quoted strings legally span lines; for anything else
            // this means the scanner lost the thread, and eating the rest of
            // the file would hide real violations.
            if (!triple) break;
          }
          value.write(source[i]);
          code.write(source[i]);
          i++;
        }
        if (source.startsWith(delimiter, i)) {
          code.write(delimiter);
          i += delimiter.length;
        }
        literals.add(_StringLiteral(startLine, value.toString()));
        continue;
      }

      code.write(c);
      i++;
    }

    return _SourceFile._(
      file.path.replaceFirst(RegExp(r'^\./'), ''),
      source.split('\n'),
      code.toString().split('\n'),
      literals,
    );
  }

  final String relative;
  final List<String> rawLines;
  final List<String> codeLines;
  final List<_StringLiteral> literals;

  String rawAt(int index) =>
      index >= 0 && index < rawLines.length ? rawLines[index] : '';
}

// ---------------------------------------------------------------------------
// Font measurement
// ---------------------------------------------------------------------------

Future<void> _loadFamily(String family, List<String> assets) async {
  final loader = FontLoader(family);
  for (final asset in assets) {
    loader.addFont(rootBundle.load(asset));
  }
  await loader.load();
}

ui.Paragraph _paragraph(
  String text, {
  required String family,
  bool italic = false,
  ui.FontWeight? weight,
  List<ui.FontVariation>? variations,
}) {
  final builder =
      ui.ParagraphBuilder(ui.ParagraphStyle(fontFamily: family, fontSize: 64))
        ..pushStyle(
          ui.TextStyle(
            fontFamily: family,
            fontSize: 64,
            fontWeight: weight,
            fontVariations: variations,
            fontStyle: italic ? ui.FontStyle.italic : ui.FontStyle.normal,
            color: const ui.Color(0xFF000000),
          ),
        )
        ..addText(text);
  return builder.build()..layout(const ui.ParagraphConstraints(width: 4000));
}

double _width(String text, {required String family, bool italic = false}) =>
    _paragraph(text, family: family, italic: italic).maxIntrinsicWidth;

/// Total alpha painted by a string — a direct measure of how heavy the strokes
/// came out, which is what a weight axis actually changes.
Future<double> _ink(
  String text, {
  required String family,
  ui.FontWeight? weight,
  List<ui.FontVariation>? variations,
}) async {
  final paragraph = _paragraph(
    text,
    family: family,
    weight: weight,
    variations: variations,
  );
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawParagraph(paragraph, ui.Offset.zero);
  final image = await recorder.endRecording().toImage(1200, 120);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  image.dispose();
  var ink = 0.0;
  for (var i = 3; i < bytes.lengthInBytes; i += 4) {
    ink += bytes.getUint8(i) / 255.0;
  }
  return ink;
}

// ---------------------------------------------------------------------------
// Font glyph coverage (TrueType `cmap`, formats 4 and 12)
// ---------------------------------------------------------------------------

Future<_Coverage> _coverageOf(String asset) async {
  return _Coverage.parse(await rootBundle.load(asset));
}

class _Coverage {
  _Coverage._(this._chars, this._ranges);

  factory _Coverage.parse(ByteData font) {
    final chars = <int>{};
    final ranges = <List<int>>[];

    final numTables = font.getUint16(4);
    var cmap = -1;
    for (var i = 0; i < numTables; i++) {
      final record = 12 + i * 16;
      final tag = String.fromCharCodes([
        font.getUint8(record),
        font.getUint8(record + 1),
        font.getUint8(record + 2),
        font.getUint8(record + 3),
      ]);
      if (tag == 'cmap') {
        cmap = font.getUint32(record + 8);
        break;
      }
    }
    if (cmap < 0) throw StateError('font has no cmap table');

    final subtableCount = font.getUint16(cmap + 2);
    for (var i = 0; i < subtableCount; i++) {
      final sub = cmap + font.getUint32(cmap + 4 + i * 8 + 4);
      switch (font.getUint16(sub)) {
        case 4:
          _parseFormat4(font, sub, chars);
        case 12:
          final groups = font.getUint32(sub + 12);
          for (var g = 0; g < groups; g++) {
            final at = sub + 16 + g * 12;
            ranges.add([font.getUint32(at), font.getUint32(at + 4)]);
          }
      }
    }
    return _Coverage._(chars, ranges);
  }

  static void _parseFormat4(ByteData font, int sub, Set<int> chars) {
    final segCountX2 = font.getUint16(sub + 6);
    final ends = sub + 14;
    final starts = ends + segCountX2 + 2;
    final deltas = starts + segCountX2;
    final rangeOffsets = deltas + segCountX2;

    for (var s = 0; s < segCountX2 ~/ 2; s++) {
      final end = font.getUint16(ends + s * 2);
      final start = font.getUint16(starts + s * 2);
      if (start == 0xFFFF) continue;
      final delta = font.getInt16(deltas + s * 2);
      final rangeOffset = font.getUint16(rangeOffsets + s * 2);
      for (var c = start; c <= end; c++) {
        int glyph;
        if (rangeOffset == 0) {
          glyph = (c + delta) & 0xFFFF;
        } else {
          final at = rangeOffsets + s * 2 + rangeOffset + (c - start) * 2;
          if (at + 2 > font.lengthInBytes) continue;
          glyph = font.getUint16(at);
          if (glyph != 0) glyph = (glyph + delta) & 0xFFFF;
        }
        if (glyph != 0) chars.add(c);
      }
    }
  }

  final Set<int> _chars;
  final List<List<int>> _ranges;

  bool covers(int codePoint) {
    if (_chars.contains(codePoint)) return true;
    for (final range in _ranges) {
      if (codePoint >= range[0] && codePoint <= range[1]) return true;
    }
    return false;
  }
}

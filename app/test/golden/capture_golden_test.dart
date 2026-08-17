import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/capture/capture_screen.dart';
import 'package:palabra/src/features/shell/home_shell.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/spanish_text.dart';
import 'package:path/path.dart' as p;

/// The capture screen with a hit on screen, at three text scales.
///
/// **Regenerate with**
/// `flutter test --update-goldens test/golden` **and look at the PNGs.**
/// Correction B12: a golden detects none of the things that actually break
/// here — overflow, contrast, a tap target — so those live in `a11y_test.dart`
/// and this is a small visual-regression set. What it holds is the layout the
/// product's benchmark depends on: catch a word in under two seconds, which is
/// only true if the word, its pronunciation and the meaning to tap are all on
/// screen at once.
///
/// The fixture is the worst hit the shipped bundle can produce, with nothing
/// edited: `foro`, rank 1934, whose SIX senses include the longest gloss in the
/// dictionary at 187 characters. If a six-item decision list with one enormous
/// option holds, every shorter one does.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late Directory scratch;
  late PalabraServices services;

  setUpAll(() async {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    await loadPalabraFonts();
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    scratch = await Directory.systemTemp.createTemp('palabra-golden-capture');
    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: FixedClock(DateTime.utc(2026, 8, 14, 9)),
      tts: TtsService(engine: SilentEngine(), androidProbe: true),
    );
  });

  tearDown(() {
    // The database is deliberately NOT closed: `db.close()` waits on futures
    // scheduled inside `testWidgets`'s fake async zone, which nothing drains
    // again once the body has returned.
    scratch.deleteSync(recursive: true);
  });

  /// The screen inside the shell's scope, prefilled with [word].
  ///
  /// The prefill is the Share-Sheet seam, and it is used here because it
  /// reaches the hit state without a keystroke — which keeps the picture a
  /// picture of the LAYOUT rather than of an input method.
  Future<void> open(WidgetTester tester, String word, double scale) =>
      pumpGolden(
        tester,
        services: services,
        textScale: scale,
        child: HomeShellScope(
          selectedTab: HomeShell.captureTab,
          pendingCaptureText: word,
          goToTab: (_) {},
          captureText: (_) {},
          consumeCaptureText: () {},
          child: const CaptureScreen(),
        ),
      );

  for (final scale in goldenScales) {
    testWidgets('the hit state at ${scale}x', (tester) async {
      await open(tester, 'foro', scale);

      // A wrong fixture would produce a pretty, meaningless picture, so what
      // the golden is a golden OF is asserted before it is taken.
      expect(find.text(l10n.captureChooseSense), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SpanishText),
          matching: find.text('foro'),
        ),
        findsOneWidget,
      );
      // The rank line must name the textbooks: `frequency_rank` is derived from
      // *Nuevo español en marcha* A1–A2, and a bare «№1934» reads as a claim
      // about Spanish at large that `pizza` at about this rank makes false.
      expect(
        find.textContaining(l10n.captureRankInTextbooks(1934)),
        findsOneWidget,
      );
      // `foro` ships six usable senses, which is exactly why it is the fixture:
      // this is the state the per-sense choice serves badly, so the bulk action
      // is part of the layout being photographed. A single-sense word is not
      // offered it at all.
      //
      // Only at 1x: at the accessibility scales six senses no longer fit, the
      // button is below the fold, and a `ListView` does not build what it does
      // not show — so this asserts it exactly where the golden shows it.
      if (scale == 1) {
        expect(find.text(l10n.captureAddAllSenses(6)), findsOneWidget);
      }

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/capture_hit@${scale.toInt()}x.png'),
      );
      expect(tester.takeException(), isNull);
      await disposeGolden(tester);
    });
  }

  testWidgets('every sense is offered, including the 187-character one', (
    tester,
  ) async {
    // Six senses, all of them tappable, none of them silently dropped. The
    // decision this screen exists to take is «which meaning did I meet», and a
    // list that quietly hides the awkward one takes it on the user's behalf.
    await open(tester, 'foro', 1);
    expect(find.textContaining('консенсуальный договор'), findsOneWidget);
    expect(find.text('истор. форум'), findsOneWidget);
    expect(find.text('жилищный наём'), findsOneWidget);
    await disposeGolden(tester);
  });

  testWidgets('a nine-character headword and its IPA hold at 3x', (
    tester,
  ) async {
    // `preguntar` — rank 39, nine characters, and one of the 1438 lemmas that
    // carry IPA. A baseline-aligned `Row` with only the word `Flexible` in it
    // used to run the transcription off the right edge here, and an overflowing
    // row still PAINTS, so the exception is the assertion.
    await open(tester, 'preguntar', 3);

    expect(find.text('[pɾe̞ɣũnˈtaɾ]'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // The whole screen has to remain reachable, not merely un-crashed.
    expect(find.byType(Scrollable), findsWidgets);
    await disposeGolden(tester);
  });
}

// ---------------------------------------------------------------------------
// Shared golden harness
//
// Deliberately duplicated in each of the three golden files rather than lifted
// into a fourth: T6.1 owns exactly these files, and a shared helper would be a
// file with no owner. Thirty lines of harness is the cheaper of the two costs.
// ---------------------------------------------------------------------------

/// The three scales every golden is taken at.
const goldenScales = <double>[1, 2, 3];

/// A phone, in logical pixels, at a device pixel ratio of 1.
const goldenSurface = Size(390, 844);

/// Registers the bundled fonts with the test engine.
///
/// Without this every golden is a picture of Ahem boxes, which records nothing
/// about the one rule the product cares most about: Spanish is always italic
/// serif.
Future<void> loadPalabraFonts() async {
  Future<void> family(String name, List<String> assets) async {
    final loader = FontLoader(name);
    for (final asset in assets) {
      loader.addFont(rootBundle.load(asset));
    }
    await loader.load();
  }

  await family('Literata', const [
    'assets/fonts/Literata.ttf',
    'assets/fonts/Literata-Italic.ttf',
  ]);
  await family('Inter', const ['assets/fonts/Inter.ttf']);
  // Material's icon font, which `uses-material-design: true` puts in the test
  // asset bundle but does not register.
  await family('MaterialIcons', const ['fonts/MaterialIcons-Regular.otf']);
}

/// Mounts [child] on a phone-sized surface at [textScale] and settles it.
Future<void> pumpGolden(
  WidgetTester tester, {
  required PalabraServices services,
  required Widget child,
  required double textScale,
}) async {
  tester.view.physicalSize = goldenSurface;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    AppScope(
      services: services,
      child: MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: PalabraTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
            size: goldenSurface,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child,
        ),
      ),
    ),
  );

  // A bounded number of frames rather than `pumpAndSettle`: the capture field
  // is focused and a blinking caret schedules a frame forever. 1.2 seconds
  // clears the 180ms lookup debounce and the first event of the Инбокс stream.
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Tears the tree down, cancelling the watched queries behind it.
Future<void> disposeGolden(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  // ONE millisecond, not zero: drift defers its stream-store cleanup onto a
  // zero-duration timer, and a zero-duration pump does not fire it.
  await tester.pump(const Duration(milliseconds: 1));
}

/// A speech engine that says nothing and reports a Spanish voice.
class SilentEngine implements TtsEngine {
  @override
  Future<Object?> isLanguageAvailable(String language) async => true;

  @override
  Future<Object?> isLanguageInstalled(String language) async => true;

  @override
  Future<Object?> languages() async => const ['es-ES'];

  @override
  Future<Object?> voices() async => const <Object>[];

  @override
  Future<void> setLanguage(String language) async {}

  @override
  Future<void> setSpeechRate(double rate) async {}

  @override
  Future<void> setVoice(Map<String, String> voice) async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}

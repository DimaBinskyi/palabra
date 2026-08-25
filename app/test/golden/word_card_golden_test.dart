import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/vocabulary/word_card_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/spanish_text.dart';
import 'package:path/path.dart' as p;

/// The word card at three text scales, as a picture.
///
/// **Regenerate with**
/// `flutter test --update-goldens test/golden` **and look at the PNGs.**
/// They are checked in, they are host-rendered, and they are the only artifact
/// in this repo that a reviewer is expected to LOOK at rather than read. Keep
/// the set small (correction B12): a golden per screen state is a set nobody
/// re-reads, and an unread reference image is worse than no reference image
/// because it gets rubber-stamped.
///
/// What a golden is NOT: an overflow detector. A `RenderFlex` that ran out of
/// room still paints — it paints a yellow-and-black band, which a reference
/// image records perfectly happily and a `--update-goldens` run then blesses.
/// Overflow, contrast, semantics and tap size are asserted in `a11y_test.dart`
/// against the same fixtures. What a golden catches is the class of change
/// nothing else can state: a line that moved, a weight that changed, an italic
/// that stopped being italic.
///
/// The fixture is the worst real data the shipped bundle contains, so that the
/// picture is of the hard case and not of `casa`: `preguntar` (rank 151 in the
/// subtitle corpus, nine characters, IPA, a verb and therefore a six-row
/// presente grid) carrying the LONGEST gloss in the dictionary — 187
/// characters, from `foro` — and a source line with the longest Russian word
/// in it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late Directory scratch;
  late PalabraServices services;
  late String lemmaId;

  setUpAll(() async {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    await loadPalabraFonts();
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    scratch = await Directory.systemTemp.createTemp('palabra-golden-card');
    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: FixedClock(DateTime.utc(2026, 8, 14, 9)),
      tts: TtsService(engine: SilentEngine(), androidProbe: true),
    );

    final enrichment = await services.enrichment.lookup(
      'preguntar',
      lang: dictionary.lang,
      glossLang: dictionary.glossLang,
    );
    final captured = await services.capture.captureSense(
      enrichment: enrichment!,
      sense: enrichment.senses.first,
    );
    await services.editing.editGloss(
      senseId: captured.senseId,
      gloss: worstGloss,
    );
    await services.capture.addSource(
      learningUnitId: captured.learningUnitId,
      kind: SourceKind.conversation,
      contextPhrase: 'высокочувствительный микрофон',
      placeName: 'Мадрид',
    );
    await services.promotion.promote([captured.learningUnitId]);
    lemmaId = captured.lemmaId;
  });

  tearDown(() {
    // The database is deliberately NOT closed: `db.close()` waits on futures
    // scheduled inside `testWidgets`'s fake async zone, which nothing drains
    // again once the body has returned.
    scratch.deleteSync(recursive: true);
  });

  Future<void> open(WidgetTester tester, double scale) => pumpGolden(
    tester,
    services: services,
    child: WordCardScreen(lemmaId: lemmaId),
    textScale: scale,
  );

  for (final scale in goldenScales) {
    testWidgets('the word card at ${scale}x', (tester) async {
      await open(tester, scale);

      // A wrong fixture would produce a beautiful, meaningless picture, so the
      // things the golden is a golden OF are asserted before it is taken.
      expect(find.text(worstGloss), findsOneWidget);
      // Only at 1x: `ListView` inflates what is in view plus a 250px cache
      // extent, and at 2x the paradigm is already past it — which is the point
      // of taking the picture at three scales in the first place.
      if (scale == 1) {
        expect(find.text(l10n.wordCardSectionConjugation), findsOneWidget);
      }
      expect(
        find.descendant(
          of: find.byType(SpanishText),
          matching: find.text('preguntar'),
        ),
        findsWidgets,
      );

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/word_card@${scale.toInt()}x.png'),
      );
      await disposeGolden(tester);
    });
  }

  testWidgets('the card scrolls, so the conjugation grid survives 3x', (
    tester,
  ) async {
    // The card is several screens long at AX5 and the paradigm is at the
    // bottom of it. A page that does not scroll does not shorten — it loses its
    // bottom half.
    await open(tester, 3);
    expect(find.byType(Scrollable), findsWidgets);

    await tester.scrollUntilVisible(
      find.text(l10n.wordCardSectionConjugation),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(l10n.wordCardSectionConjugation), findsOneWidget);
    await disposeGolden(tester);
  });

  testWidgets('display text clamps at 1.8x while the rest scales freely', (
    tester,
  ) async {
    // The rule from the spec, measured on the two styles it distinguishes.
    //
    // A 30pt headword at iOS AX5 (~3.1×) is ~93 logical pixels: at that size a
    // two-word Spanish headword is wider than any phone and the page stops
    // being a page. Clamping it is not taking accessibility away — the WORD is
    // still enormous — whereas clamping the 12pt meta line, which is what a
    // low-vision user actually needs bigger, would be.
    await open(tester, 3);

    final headword = tester.renderObject<RenderParagraph>(
      find
          .descendant(
            of: find.byType(SpanishText),
            matching: find.text('preguntar'),
          )
          .first,
    );
    expect(
      headword.textScaler.scale(30),
      closeTo(30 * 1.8, 0.01),
      reason: 'the display headword must be clamped at 1.8x',
    );

    // «ЗНАЧЕНИЯ» — `PalabraTypography.label`, 12pt, the smallest style in the
    // product and the one a large-text setting exists for.
    final sectionLabel = tester.renderObject<RenderParagraph>(
      find.text(l10n.wordCardSectionSenses),
    );
    expect(
      sectionLabel.textScaler.scale(12),
      closeTo(12 * 3, 0.01),
      reason: 'label text must scale unclamped',
    );

    // And the gloss, which is the content of the card.
    final gloss = tester.renderObject<RenderParagraph>(find.text(worstGloss));
    expect(gloss.textScaler.scale(16), closeTo(16 * 3, 0.01));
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
///
/// 1.0, 2.0 and iOS AX5 (~3.1×, taken as 3.0). Two scales would not show the
/// point at which a layout gives up, and four would double a set that has to
/// stay small enough to be looked at.
const goldenScales = <double>[1, 2, 3];

/// The longest gloss in the shipped dictionary: 187 characters, on `foro`.
const worstGloss =
    'истор., юр. консенсуальный договор, по которому кто-либо передает другому '
    'лицу, обычно на три поколения, полезное право собственности на что-либо '
    'посредством определенной платы или пенсии';

/// A phone, in logical pixels, at a device pixel ratio of 1.
///
/// A ratio of 1 keeps the PNGs at their logical size — about 40KB each instead
/// of 160 — and changes nothing about layout, which is what these images are of.
const goldenSurface = Size(390, 844);

/// Registers the bundled fonts with the test engine.
///
/// Without this every golden is a picture of Ahem boxes, which records nothing
/// about the one rule the product cares most about: Spanish is always italic
/// serif. `flutter test` copies declared assets into `build/unit_test_assets`,
/// so `rootBundle` can reach them.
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
  // asset bundle but does not register. Without it every icon in the picture is
  // an empty box — and a chevron that turned into a close button would then be
  // invisible to the very test that exists to see it.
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

  // A bounded number of frames rather than `pumpAndSettle`: every one of these
  // screens owns a focused field or a caret somewhere, and "settled" never
  // arrives. 1.2 seconds clears the 150ms `PalabraAsync` quiet period, the
  // 180ms lookup debounce and the first event of every watched query.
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
///
/// The real service would put a three-second platform timeout inside every one
/// of these tests, and a word card that is still deciding whether to draw its
/// speaker button is not a stable picture.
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

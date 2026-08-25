import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/capture/capture_screen.dart';
import 'package:palabra/src/features/inbox/inbox_screen.dart';
import 'package:palabra/src/features/review/review_session_screen.dart';
import 'package:palabra/src/features/shell/home_shell.dart';
import 'package:palabra/src/features/vocabulary/widgets/conjugation_grid.dart';
import 'package:palabra/src/features/vocabulary/word_card_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/spanish_text.dart';
import 'package:path/path.dart' as p;

/// Accessibility, against the four surfaces a user actually touches.
///
/// Everything is driven against the REAL shipped bundle carrying the worst real
/// data in it — the 187-character gloss `foro` ships with, the nine-character
/// headword `preguntar` and its IPA, and the longest Russian word in the
/// dictionary (`высокочувствительный`, 20 characters). The failures being
/// hunted are layout and perception failures, and a three-letter fixture cannot
/// produce one.
///
/// Four claims, in the order they cost a user the most.
///
/// **Spanish announces itself.** Flutter's semantics tree has no per-node
/// language, so VoiceOver and TalkBack read every Spanish word with the user's
/// RUSSIAN voice: «casa» comes out as "каса" with nothing to signal that the
/// language changed. `SpanishText` prefixes «по-испански: » and the word card
/// offers tap-to-hear; together that is the whole honest mitigation, and it
/// only works if every Spanish string on every screen really goes through the
/// widget. Asserted per screen rather than once on `SpanishText`, because the
/// bug this catches is a screen rendering Spanish through a plain `Text`.
///
/// **Nothing is said in colour or in italics alone.** An irregular stem is
/// tinted terracotta and every Spanish word is italic; neither reaches a screen
/// reader or a colour-blind reader, so both carry a word as well.
///
/// **Everything tappable is at least 44×44**, at 1.0 and at 3.0.
///
/// **Contrast is measured, not assumed.** Every token is measured against every
/// surface it can land on, and then Flutter's `textContrastGuideline` is run
/// over the RENDERED pixels of all four screens with no exemption. The palette
/// carries two greys for this: `muted` for 18pt-and-up and for things that are
/// not text, `mutedStrong` for the small print — see [_mutedOnCream] for the
/// number that split them.
///
/// Correction B12 is the shape of this file: goldens do not detect overflow, a
/// missing semantics label or a small tap target. Everything that can actually
/// fail is asserted here; the goldens next door are a small visual-regression
/// set and nothing more.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late Directory scratch;
  late PalabraServices services;
  late _Fixtures fixtures;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-a11y');
    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      // A silent engine that reports a Spanish voice, so tap-to-hear is on
      // screen and gets measured. The real service would put a three-second
      // platform timeout inside every widget test in this file.
      tts: TtsService(engine: _SilentEngine(), androidProbe: true),
    );
  });

  tearDown(() {
    // The database is deliberately NOT closed. `db.close()` waits on futures
    // whose continuations were scheduled inside `testWidgets`'s fake async
    // zone; nothing drains that zone again after the body returns, so the run
    // would hang with no failure printed. Every database here is in-memory and
    // dies with the process.
    scratch.deleteSync(recursive: true);
  });

  Future<CaptureResult> capture(String word) async {
    final enrichment = await services.enrichment.lookup(
      word,
      lang: dictionary.lang,
      glossLang: dictionary.glossLang,
    );
    expect(enrichment, isNotNull, reason: '$word must be in the shipped bundle');
    return services.capture.captureSense(
      enrichment: enrichment!,
      sense: enrichment.senses.first,
    );
  }

  /// The worst real data the bundle can produce, on words the bundle really has.
  ///
  /// `preguntar` is rank 151 in the subtitle corpus: nine characters, IPA, and
  /// a verb, so its card also renders the six-row presente grid. Its gloss is
  /// replaced with the LONGEST gloss in the shipped dictionary and its source
  /// line carries the longest Russian word in it. Nothing here is invented —
  /// every string is one this app will really render.
  Future<void> seed() async {
    final preguntar = await capture('preguntar');
    await services.editing.editGloss(
      senseId: preguntar.senseId,
      gloss: _worstGloss,
    );
    await services.capture.addSource(
      learningUnitId: preguntar.learningUnitId,
      kind: SourceKind.conversation,
      contextPhrase: 'высокочувствительный микрофон',
      placeName: 'Мадрид',
    );

    // Left in the Инбокс on purpose: that screen needs a row, and `tener` is
    // the fixture the "colour is never the only signal" test reads — all six of
    // its presente forms are irregular in the shipped bundle.
    final tener = await capture('tener');
    await services.promotion.promote([preguntar.learningUnitId]);

    fixtures = _Fixtures(
      lemmaId: preguntar.lemmaId,
      irregularLemmaId: tener.lemmaId,
    );
  }

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      // `AppScope` sits ABOVE `MaterialApp`: routes pushed on the root navigator
      // are siblings of `home`, not descendants of it, so a scope under `home`
      // would be invisible to every screen this app pushes.
      AppScope(
        services: services,
        child: MaterialApp(
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: PalabraTheme.light,
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: child,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Pumps a bounded number of frames instead of settling.
  ///
  /// `pumpAndSettle` can never finish on these screens: the capture field and
  /// the typed answer own focus, and a blinking caret schedules a frame forever.
  Future<void> settle(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // ONE millisecond, not zero: drift defers its stream-store cleanup onto a
    // zero-duration timer when the last subscription is cancelled, and `pump()`
    // with no duration does not fire it.
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// The four surfaces, by the Russian name of the thing they are.
  ///
  /// One map rather than four copies of every test body: an accessibility rule
  /// that holds on the word card and not in a review session is not a rule, and
  /// iterating the screens is the only way to keep that true as they change.
  Map<String, Widget> surfaces() => {
    'Слово': HomeShellScope(
      selectedTab: HomeShell.captureTab,
      pendingCaptureText: 'preguntar',
      goToTab: (_) {},
      captureText: (_) {},
      consumeCaptureText: () {},
      child: const CaptureScreen(),
    ),
    'Инбокс': const InboxScreen(),
    'карточка слова': WordCardScreen(lemmaId: fixtures.lemmaId),
    'подход': const ReviewSessionScreen(
      only: ExerciseType.mcRecognition,
      seed: 5,
    ),
  };

  // -------------------------------------------------------------------------
  // Contrast
  // -------------------------------------------------------------------------

  group('contrast', () {
    test('every foreground token, measured against the two page colours', () {
      // Measured, not thresholded: changing a token has to force somebody to
      // re-read the number rather than to re-run the build until it goes green.
      const aaNormal = 4.5;
      const aaLarge = 3.0;

      for (final background in const [
        PalabraColors.cream,
        PalabraColors.surfaceRaised,
        // Included for `mutedStrong` and `espresso` only: a small label lands on
        // `sandTint` whenever its row is the highlighted one, which is exactly
        // the case a test that only ever checks the page colour misses.
        PalabraColors.sandTint,
      ]) {
        // Headwords, glosses, body text, numerals — everything carrying a word
        // the user must read at any size.
        expect(
          _contrast(PalabraColors.espresso, background),
          greaterThan(aaNormal),
        );
        // The only accent that ever carries text: the irregular stem in the
        // conjugation grid and the missing accent in the answer panel.
        expect(
          _contrast(PalabraColors.terracotta, background),
          greaterThan(aaNormal),
        );
        // `success`, and the border of a correct option.
        expect(
          _contrast(PalabraColors.sageDark, background),
          greaterThan(aaNormal),
        );
        // Small print: 12pt labels, 14pt IPA, 13pt `bodySmall`. Held to the
        // NORMAL-text threshold, because at those sizes it is normal text —
        // WCAG's "large" starts at 18pt.
        expect(
          _contrast(PalabraColors.mutedStrong, background),
          greaterThan(aaNormal),
          reason: 'mutedStrong carries every caption in the product',
        );
      }

      // `muted` is what `mutedStrong` was split OFF from, and it stays exactly
      // where it was: 18pt and up, icons, hints, disabled controls. Measured
      // 3.914:1 on cream and 3.767:1 on a raised surface — over the 3.0:1 AA
      // floor for large text and UI components, under the 4.5:1 body-text one,
      // which is the whole reason the second token exists.
      expect(
        _contrast(PalabraColors.muted, PalabraColors.cream),
        closeTo(_mutedOnCream, 0.01),
      );
      expect(
        _contrast(PalabraColors.muted, PalabraColors.surfaceRaised),
        closeTo(3.77, 0.01),
      );
      expect(
        _mutedOnCream,
        greaterThan(aaLarge),
        reason: 'below 3.0 it would fail even as a non-text UI colour',
      );
      expect(
        _mutedOnCream,
        lessThan(aaNormal),
        reason:
            'if this ever clears 4.5 the split has stopped paying for itself — '
            'collapse the two tokens back into one rather than keeping a '
            'distinction nobody can see',
      );

      // The rendered check below can only catch a `muted` label that is really
      // on a screen it drives. THIS is the check that catches the style
      // declaration, including the 42 call sites of `label` that no test pumps.
      for (final style in const [
        PalabraTypography.label,
        PalabraTypography.ipa,
      ]) {
        expect(
          style.color,
          PalabraColors.mutedStrong,
          reason:
              'a ${style.fontSize}pt style is body-sized text; muted misses AA '
              'there',
        );
      }
      expect(
        PalabraTypography.textTheme.bodySmall!.color,
        PalabraColors.mutedStrong,
      );

      // The hairline is a 1px rule that carries no text, which is the only
      // reason it is allowed to be all but invisible.
      expect(
        _contrast(PalabraColors.hairline, PalabraColors.cream),
        lessThan(aaLarge),
      );
    });

    testWidgets('every screen meets WCAG AA, with no exemption', (tester) async {
      // Flutter's own evaluator, over the RENDERED pixels rather than over the
      // declared styles — so it also catches a label that landed on `sandTint`,
      // which a test reading `TextStyle.color` never would.
      //
      // This assertion used to be an allowance («nothing worse than the one
      // token that is known to be bad»), because `muted` at 12pt missed 4.5:1
      // on four nodes: the meta line and the verb hint on «Слово», and the
      // prompt label and the IPA in a session. `mutedStrong` closed all four,
      // so the guideline is now ON with no exemption — and it must stay that
      // way. If this goes red, a caption has gone back to `muted` or has landed
      // on a surface the palette did not plan for; darkening the text is the
      // fix, not adding an entry here.
      final handle = tester.ensureSemantics();
      await seed();

      for (final entry in surfaces().entries) {
        await pump(tester, entry.value);
        await settle(tester);
        await expectLater(
          tester,
          meetsGuideline(textContrastGuideline),
          reason: entry.key,
        );
        await shutdown(tester);
      }
      handle.dispose();
    });

    testWidgets('and the small print the guideline measures is really there', (
      tester,
    ) async {
      // The guard on the test above. `textContrastGuideline` passes vacuously
      // over a screen with no small text on it, so a refactor that dropped every
      // caption — or that stopped rendering them through `PalabraTypography` —
      // would turn the guideline green while making it measure nothing.
      final handle = tester.ensureSemantics();
      await seed();

      var captions = 0;
      for (final entry in surfaces().entries) {
        await pump(tester, entry.value);
        await settle(tester);
        captions += tester
            .widgetList<Text>(find.byType(Text))
            .where((text) => text.style?.color == PalabraColors.mutedStrong)
            .length;
        await shutdown(tester);
      }

      expect(
        captions,
        greaterThan(0),
        reason:
            'not one caption on any of the four screens — either the small '
            'print is gone or it stopped taking its colour from the palette, '
            'and either way the guideline above is now checking nothing',
      );
      handle.dispose();
    });
  });

  // -------------------------------------------------------------------------
  // Screen readers
  // -------------------------------------------------------------------------

  group('screen readers', () {
    testWidgets('every Spanish string announces its language', (tester) async {
      final handle = tester.ensureSemantics();
      await seed();

      for (final entry in surfaces().entries) {
        await pump(tester, entry.value);
        await settle(tester);

        final spanish = tester
            .widgetList<SpanishText>(find.byType(SpanishText))
            .map((widget) => widget.text)
            .where((text) => text.trim().isNotEmpty)
            .toSet();
        expect(
          spanish,
          isNotEmpty,
          reason: '${entry.key} renders no Spanish at all — wrong fixture',
        );

        for (final word in spanish) {
          // A substring match, not an equality one: `InkWell`, `ListTile` and
          // every button MERGE their descendants' labels, so on a tappable row
          // the prefix arrives inside a longer sentence — which is correct, and
          // which an exact match would call a failure.
          expect(
            find.bySemanticsLabel(
              RegExp(RegExp.escape(l10n.spanishSemantics(word))),
            ),
            findsWidgets,
            reason:
                '${entry.key}: «$word» is on screen without «по-испански: » in '
                'front of it, so a screen reader will read it in Russian',
          );
        }
        await shutdown(tester);
      }
      handle.dispose();
    });

    testWidgets('an irregular form is named, not only tinted', (tester) async {
      // A tall viewport so the whole card is laid out: `ListView` only inflates
      // what is in view plus its cache extent, and semantics exist only for
      // what was inflated — so on an 800×600 surface the presente grid is not
      // absent from the tree, it simply was never built.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final handle = tester.ensureSemantics();
      await seed();

      // `tener` — rank 2, and all six of its presente forms are irregular in
      // the shipped bundle: `tengo`, `tienes`, `tiene`, `tenemos`, `tenéis`,
      // `tienen`.
      await pump(tester, WordCardScreen(lemmaId: fixtures.irregularLemmaId));
      await settle(tester);

      expect(find.byType(ConjugationGrid), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp(RegExp.escape(l10n.conjugationIrregularForm)),
        ),
        findsWidgets,
        reason:
            'terracotta is the only thing marking an irregular stem on screen, '
            'and colour alone may not carry information',
      );
      await shutdown(tester);
      handle.dispose();
    });

    testWidgets('italics never carry meaning on their own', (tester) async {
      final handle = tester.ensureSemantics();
      await seed();

      // «Which of these four is the Spanish» is answerable at a glance because
      // Spanish is italic and Russian is upright. That is a sighted reader's
      // affordance; the same distinction reaches a screen reader only through
      // the prefix, so the two must be in one-to-one correspondence.
      await pump(
        tester,
        const ReviewSessionScreen(only: ExerciseType.mcRecognition, seed: 5),
      );
      await settle(tester);

      final italic = tester
          .widgetList<Text>(find.byType(Text))
          .where((text) => text.style?.fontStyle == FontStyle.italic)
          .map((text) => text.data)
          .nonNulls
          .where((data) => data.trim().isNotEmpty)
          .toSet();
      expect(italic, isNotEmpty, reason: 'no italics on screen — wrong fixture');

      for (final word in italic) {
        expect(
          find.bySemanticsLabel(
            RegExp(RegExp.escape(l10n.spanishSemantics(word))),
          ),
          findsWidgets,
          reason:
              'an italic string nobody announces as Spanish is a distinction '
              'that cannot be heard — either it is not Spanish, or it is not '
              'rendered through SpanishText',
        );
      }
      await shutdown(tester);
      handle.dispose();
    });
  });

  // -------------------------------------------------------------------------
  // Tap targets
  // -------------------------------------------------------------------------

  group('tap targets', () {
    testWidgets('nothing tappable is under 44pt, with no exception', (
      tester,
    ) async {
      // 44, not Material's 48: `PalabraSpacing.minTapTarget` takes the stricter
      // of the two platform readings and applies it everywhere, and the iOS
      // guideline is the one that measures exactly 44.
      expect(PalabraSpacing.minTapTarget, 44);

      // This used to carry one named exception — the optional «где / от кого»
      // field on «Слово», which the dense `inputDecorationTheme` rendered 39pt
      // tall. `capture_screen.dart` now puts a `minHeight` on that decorator, so
      // the exemption is gone rather than being kept around as a dead entry.
      final handle = tester.ensureSemantics();
      await seed();

      for (final entry in surfaces().entries) {
        await pump(tester, entry.value);
        await settle(tester);
        await expectLater(
          tester,
          meetsGuideline(iOSTapTargetGuideline),
          reason: entry.key,
        );
        await shutdown(tester);
      }
      handle.dispose();
    });

    testWidgets('and nothing tappable is unlabelled', (tester) async {
      // An unlabelled target is worse than a small one: a small button can be
      // hit twice, an unlabelled one is invisible to a screen reader entirely.
      final handle = tester.ensureSemantics();
      await seed();

      for (final entry in surfaces().entries) {
        await pump(tester, entry.value);
        await settle(tester);
        await expectLater(
          tester,
          meetsGuideline(labeledTapTargetGuideline),
          reason: entry.key,
        );
        await shutdown(tester);
      }
      handle.dispose();
    });

    testWidgets('and at 3x every target still clears 44', (tester) async {
      // Large text pushes rows taller, never shorter — but a control with a
      // fixed height and a wrapped label is exactly how a target gets clipped,
      // and that is only visible at scale.
      final handle = tester.ensureSemantics();
      await seed();

      for (final entry in surfaces().entries) {
        await pump(tester, entry.value, textScale: 3);
        await settle(tester);
        await expectLater(
          tester,
          meetsGuideline(iOSTapTargetGuideline),
          reason: '${entry.key} at 3x',
        );
        await shutdown(tester);
      }
      handle.dispose();
    });
  });

  // -------------------------------------------------------------------------
  // Dynamic type
  // -------------------------------------------------------------------------

  group('dynamic type', () {
    testWidgets('no screen overflows between 1x and 3x', (tester) async {
      // Correction B12: a golden does NOT detect overflow. An overflowing
      // RenderFlex still paints — it paints a yellow-and-black band that a
      // reference image happily records — so the exception the render tree
      // throws is the only mechanism that catches it. That is why this
      // assertion lives here and not inside the golden files.
      await seed();

      for (final scale in const [1.0, 1.3, 2.0, 3.0]) {
        for (final entry in surfaces().entries) {
          await pump(tester, entry.value, textScale: scale);
          await settle(tester);
          expect(
            tester.takeException(),
            isNull,
            reason: '${entry.key} at ${scale}x',
          );
          await shutdown(tester);
        }
      }
    });

    testWidgets('every screen scrolls, so nothing is unreachable at 3x', (
      tester,
    ) async {
      // At iOS AX5 (~3.1×) a 30pt headword is roughly 93 logical pixels tall
      // and a word card is several screens long. A page that does not scroll
      // simply loses its bottom half — on the review session, that half is the
      // answer options.
      await seed();

      for (final entry in surfaces().entries) {
        await pump(tester, entry.value, textScale: 3);
        await settle(tester);
        expect(
          find.byType(Scrollable),
          findsWidgets,
          reason: '${entry.key} has no scrollable at 3x',
        );
        await shutdown(tester);
      }
    });
  });
}

/// The longest gloss in the shipped dictionary: 187 characters, on `foro`.
const _worstGloss =
    'истор., юр. консенсуальный договор, по которому кто-либо передает другому '
    'лицу, обычно на три поколения, полезное право собственности на что-либо '
    'посредством определенной платы или пенсии';

/// `PalabraColors.muted` on `PalabraColors.cream`, measured.
///
/// The number that made the 12pt `label` style miss WCAG AA, before the small
/// styles moved to `mutedStrong`. It is asserted rather than deleted because it
/// is the reason there are two greys: if `muted` ever gets dark enough to pass
/// on its own, the split has stopped earning its keep. See the `contrast` group.
const double _mutedOnCream = 3.91;

/// Fixture ids, so the surface list reads as a list of screens.
class _Fixtures {
  const _Fixtures({required this.lemmaId, required this.irregularLemmaId});

  final String lemmaId;
  final String irregularLemmaId;
}

/// WCAG 2.1 relative luminance.
double _luminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4) as double;
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

/// WCAG 2.1 contrast ratio: 1.0 for identical colours, 21.0 for black on white.
double _contrast(Color foreground, Color background) {
  final a = _luminance(foreground);
  final b = _luminance(background);
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

/// A speech engine that says nothing and reports a Spanish voice.
class _SilentEngine implements TtsEngine {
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

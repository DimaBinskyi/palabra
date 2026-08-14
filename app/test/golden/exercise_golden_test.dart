import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:drift/drift.dart' show Value;
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/review/exercise.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';
import 'package:palabra/src/domain/text/text_fold.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/review/exercise_views.dart';
import 'package:palabra/src/features/review/review_session_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/spanish_text.dart';
import 'package:path/path.dart' as p;

/// The two question shapes a session is mostly made of, at three text scales.
///
/// **Regenerate with**
/// `flutter test --update-goldens test/golden` **and look at the PNGs.**
/// Correction B12: this is a SMALL visual-regression set, not a screenshot of
/// every state. A golden does not detect overflow — an overflowing `RenderFlex`
/// still paints, and `--update-goldens` would bless the yellow-and-black band —
/// so every failure criterion that can be stated as an assertion is stated as
/// one, here and in `a11y_test.dart`. What these pictures hold is the thing no
/// assertion can: that four options still read as four options, that Spanish is
/// still the italic side of the card, and that the blank is still a blank.
///
/// Both fixtures are real rows from the shipped bundle, chosen for being hard.
/// `preguntar` is rank 39 with the longest gloss in the dictionary pasted onto
/// it (187 characters, from `foro`), which is what forces `GlossText.display`
/// to cap the correct option to the same length as its distractors — option
/// length is otherwise a free tell. `sol` is rank 183 and its only bundled
/// example is a 110-character sentence from the Reina Valera bible with a
/// citation CC BY-SA obliges the app to carry verbatim.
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
    scratch = await Directory.systemTemp.createTemp('palabra-golden-exercise');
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

  /// One due-today unit, with ids a reference image can depend on.
  ///
  /// Inserted rather than captured, and that is not a shortcut. The distractor
  /// draw is seeded from a stable hash of `(unitId, sessionSeed, questionIndex)`
  /// — which is exactly right in the product, because it makes the four options
  /// a permanent property of the card rather than of the moment it was shown —
  /// but `unitId` is a client-generated UUID, so a fixture that CAPTURES the
  /// word draws a different four options on every run and no golden of it could
  /// ever be stable. Every string below is copied verbatim out of the shipped
  /// bundle; only the identifiers are pinned.
  ///
  /// One card rather than a deck, too: a session of two would make the picture
  /// depend on the queue's ordering rules, which are tested where they live and
  /// have no business deciding what a reference image contains.
  Future<void> seedUnit({
    required String id,
    required String word,
    required String gloss,
    required String partOfSpeech,
    required int frequencyRank,
    String? ipa,
    String? gender,
    _Example? example,
  }) async {
    await db
        .into(db.lemmas)
        .insert(
          LemmasCompanion.insert(
            id: 'lemma-$id',
            word: word,
            wordFolded: Value(foldEs(word)),
            language: 'es',
            partOfSpeech: partOfSpeech,
            gender: Value(gender),
            ipa: Value(ipa),
            frequencyRank: Value(frequencyRank),
            dataSource: DataSource.openData,
            createdAt: 0,
            updatedAt: 0,
          ),
        );
    await db
        .into(db.senses)
        .insert(
          SensesCompanion.insert(
            id: 'sense-$id',
            lemmaId: 'lemma-$id',
            gloss: gloss,
            glossFolded: Value(foldRu(gloss)),
            dataSource: DataSource.openData,
            createdAt: 0,
            updatedAt: 0,
          ),
        );
    if (example != null) {
      await db
          .into(db.exampleSentences)
          .insert(
            ExampleSentencesCompanion.insert(
              id: 'example-$id',
              senseId: 'sense-$id',
              sentence: example.sentence,
              translation: Value(example.translation),
              blankStart: Value(example.blankStart),
              blankEnd: Value(example.blankEnd),
              attribution: Value(example.attribution),
              dataSource: DataSource.openData,
              createdAt: 0,
              updatedAt: 0,
            ),
          );
    }
    await db
        .into(db.learningUnits)
        .insert(
          LearningUnitsCompanion.insert(
            id: 'unit-$id',
            kind: UnitKind.sense,
            senseId: Value('sense-$id'),
            status: UnitStatus.active,
            // Fresh and due now: a first meeting is the state the default mix
            // was weighted for, and it is the card a new user actually sees.
            fsrsState: const Value(FsrsState.fresh),
            dueAt: Value(DateTime.utc(2026, 8, 14, 9).millisecondsSinceEpoch),
            createdAt: 0,
            updatedAt: 0,
          ),
        );
  }

  /// `preguntar`, rank 39, carrying the longest gloss in the dictionary.
  Future<void> seedRecognitionCard() => seedUnit(
    id: 'preguntar',
    word: 'preguntar',
    gloss: worstGloss,
    partOfSpeech: 'verb',
    frequencyRank: 39,
    ipa: '[pɾe̞ɣũnˈtaɾ]',
  );

  /// `sol`, rank 183, and the only example sentence the bundle has for it.
  Future<void> seedClozeCard() => seedUnit(
    id: 'sol',
    word: 'sol',
    gloss: 'солнце',
    partOfSpeech: 'noun',
    gender: 'm',
    frequencyRank: 183,
    ipa: '[sol]',
    example: const _Example(
      sentence:
          'Empero en aquellos días, después de aquella aflicción, el sol se '
          'obscurecerá, y la luna no dará su resplandor;',
      translation:
          'Но в те дни, после скорби той, солнце померкнет, и луна не даст '
          'света своего,',
      blankStart: 58,
      blankEnd: 61,
      attribution: '«Biblia Reina Valera», Евангелие от Марка 13:24, 1909 г.',
    ),
  );

  Future<void> open(
    WidgetTester tester,
    ExerciseType type,
    double scale,
  ) => pumpGolden(
    tester,
    services: services,
    // The seed pins the option shuffle: without it the reference image records
    // whichever order the clock happened to produce, and every later run
    // "fails" for a reason that is not a change.
    child: ReviewSessionScreen(only: type, seed: 7),
    textScale: scale,
  );

  // -------------------------------------------------------------------------
  // es→ru, four options
  // -------------------------------------------------------------------------

  group('mcRecognition', () {
    for (final scale in goldenScales) {
      testWidgets('four options at ${scale}x', (tester) async {
        await seedRecognitionCard();
        await open(tester, ExerciseType.mcRecognition, scale);

        final view = tester.widget<McExerciseView>(find.byType(McExerciseView));
        // Four, from the READ-ONLY BUNDLE: it holds 2920 lemmas on every
        // install, so multiple choice works on the very first review of a
        // three-word deck, which a user-database-backed pool could not do.
        expect(view.exercise.options, hasLength(4));
        expect(
          view.exercise.options.map((option) => option.key).toSet(),
          contains(view.exercise.correctKey),
        );
        expect(
          find.descendant(
            of: find.byType(SpanishText),
            matching: find.text('preguntar'),
          ),
          findsOneWidget,
        );

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/mc_recognition@${scale.toInt()}x.png'),
        );
        expect(tester.takeException(), isNull);
        await disposeGolden(tester);
      });
    }

    testWidgets('the correct option is capped like every other one', (
      tester,
    ) async {
      // The 187-character gloss is the whole point of this fixture. If the
      // correct option were rendered in full while the distractors were capped,
      // the answer would be identifiable by LENGTH — and because this app
      // derives the grade from correctness and speed rather than a self-rating,
      // a free tell does not merely flatter the user, it feeds the scheduler a
      // recall that never happened.
      await seedRecognitionCard();
      await open(tester, ExerciseType.mcRecognition, 1);

      final view = tester.widget<McExerciseView>(find.byType(McExerciseView));
      final correct = view.exercise.options.firstWhere(
        (option) => option.key == view.exercise.correctKey,
      );

      // Not «shorter than 187» — exactly what the shared shaping function
      // returns, which is the only formulation that fails when the correct
      // option is capped by a DIFFERENT rule from its distractors.
      expect(correct.text, GlossText.display(worstGloss));
      expect(
        view.exercise.options.map((option) => option.text.length),
        everyElement(lessThanOrEqualTo(_displayCap)),
        reason: 'options: ${view.exercise.options}',
      );
      await disposeGolden(tester);
    });
  });

  // -------------------------------------------------------------------------
  // A real sentence with a hole in it
  // -------------------------------------------------------------------------

  group('cloze', () {
    for (final scale in goldenScales) {
      testWidgets('a bundled sentence at ${scale}x', (tester) async {
        await seedClozeCard();
        await open(tester, ExerciseType.cloze, scale);

        final view = tester.widget<ClozeExerciseView>(
          find.byType(ClozeExerciseView),
        );
        expect(view.exercise.origin, ClozeOrigin.bundledExample);
        // CC BY-SA obliges the citation to travel with the sentence, and a
        // bundled example is exactly the redistribution it covers.
        expect(view.exercise.attribution, isNotNull);
        expect(find.text(view.exercise.attribution!), findsOneWidget);

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/cloze@${scale.toInt()}x.png'),
        );
        expect(tester.takeException(), isNull);
        await disposeGolden(tester);
      });
    }

    testWidgets('the blank is fixed width and the translation is withheld', (
      tester,
    ) async {
      await seedClozeCard();
      await open(tester, ExerciseType.cloze, 1);

      final view = tester.widget<ClozeExerciseView>(
        find.byType(ClozeExerciseView),
      );
      // `_____`, whatever the answer is. Answer length belongs behind the hint
      // button, which charges the grade for it.
      expect(view.exercise.blanked, contains(l10n.reviewClozeBlank));
      expect(
        RegExp('_+').allMatches(view.exercise.blanked).map((m) => m[0]).toSet(),
        {l10n.reviewClozeBlank},
      );
      expect(view.exercise.blanked, isNot(contains(view.exercise.answer)));

      // Before the answer, the translation IS the answer.
      final translation = view.exercise.translation;
      expect(translation, isNotNull);
      expect(find.text(translation!), findsNothing);
      await disposeGolden(tester);
    });
  });
}

/// One bundled example sentence, as its four columns.
class _Example {
  const _Example({
    required this.sentence,
    required this.translation,
    required this.blankStart,
    required this.blankEnd,
    required this.attribution,
  });

  final String sentence;
  final String translation;

  /// Inclusive; `blankEnd` is exclusive. The offsets come from the bundle, not
  /// from a search — a search would find `sol` inside `solo`.
  final int blankStart;
  final int blankEnd;

  /// The citation CC BY-SA obliges the app to carry verbatim.
  final String attribution;
}

/// `GlossText.display`'s default `maxChars`.
///
/// Repeated here rather than imported because it is a DEFAULT argument and not
/// a constant: if it ever moves, this test should fail and say so rather than
/// silently follow it.
const _displayCap = 42;

// ---------------------------------------------------------------------------
// Shared golden harness
//
// Deliberately duplicated in each of the three golden files rather than lifted
// into a fourth: T6.1 owns exactly these files, and a shared helper would be a
// file with no owner. Thirty lines of harness is the cheaper of the two costs.
// ---------------------------------------------------------------------------

/// The three scales every golden is taken at.
const goldenScales = <double>[1, 2, 3];

/// The longest gloss in the shipped dictionary: 187 characters, on `foro`.
const worstGloss =
    'истор., юр. консенсуальный договор, по которому кто-либо передает другому '
    'лицу, обычно на три поколения, полезное право собственности на что-либо '
    'посредством определенной платы или пенсии';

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

  // A bounded number of frames rather than `pumpAndSettle`: a review session
  // owns a caret and a progress animation, and "settled" never arrives.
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

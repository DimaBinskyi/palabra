import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/review/exercise.dart' show ExerciseInput;
import 'package:palabra/src/domain/review/exercise_eligibility.dart'
    show UnitDefect;
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/review/exercise_views.dart';
import 'package:palabra/src/features/review/review_home_screen.dart';
import 'package:palabra/src/features/review/review_session_controller.dart';
import 'package:palabra/src/features/review/review_session_screen.dart';
import 'package:palabra/src/features/review/review_summary_screen.dart';
import 'package:palabra/src/features/review/widgets/accent_key_row.dart';
import 'package:palabra/src/features/review/widgets/source_context_card.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/platform/answer_sounds.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/spanish_text.dart';
import 'package:path/path.dart' as p;

/// The review surfaces, driven against the REAL bundle and a real database.
///
/// Every test here answers a question that only a widget test can: does the
/// screen the user touches produce the write the scheduler acts on. The
/// distractors come from the shipped bundle (byte-identical on every install),
/// the clock is fixed so every graded duration is exact, and the option
/// shuffles are seeded — so a failure here is a real failure and never a flake.
///
/// Three of the assertions are about what must NOT be on screen: no percentage,
/// no timer, no overdue count. They are as load-bearing as the ones about the
/// grade, because the product's whole argument is that an archive you keep does
/// not need a scoreboard to make you come back.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late Directory scratch;
  late PalabraServices services;
  late _Deck deck;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-review-ui');
    deck = _Deck(db);

    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      // A silent engine that reports a Spanish voice: the listening exercise is
      // opt-in and eligible only when one exists, and driving the REAL service
      // here would put a three-second platform timeout inside a widget test.
      tts: TtsService(engine: _SilentEngine(), androidProbe: false),
    );
  });

  tearDown(() {
    // The database is deliberately NOT closed. `db.close()` waits on futures
    // whose continuations were scheduled inside `testWidgets`'s fake async
    // zone; from `tearDown` nothing drains that zone again, so it can never
    // complete and the whole run hangs with no failure printed. Every database
    // here is in-memory and dies with the process.
    scratch.deleteSync(recursive: true);
  });

  Widget host(Widget child) => MaterialApp(
    locale: const Locale('ru'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: PalabraTheme.light,
    home: AppScope(services: services, child: child),
  );

  /// Pumps a bounded number of frames instead of settling.
  ///
  /// `pumpAndSettle` never settles once a text field has focus — the caret
  /// schedules a frame forever — and half of these screens have one.
  Future<void> settle(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  /// Tears the tree down, cancelling the streams and the 60-second pulse timer.
  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // ONE MILLISECOND, not zero: drift defers its stream-store cleanup onto a
    // zero-duration timer when the last subscription is cancelled, and a
    // zero-duration pump does not fire it.
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<void> openSession(
    WidgetTester tester, {
    ExerciseType? only,
    int seed = 5,
  }) async {
    await tester.pumpWidget(host(ReviewSessionScreen(only: only, seed: seed)));
    await settle(tester);
  }

  /// Every Spanish string currently on screen, in tree order.
  List<String> spanish(WidgetTester tester) => [
    for (final text in tester.widgetList<SpanishText>(find.byType(SpanishText)))
      text.text,
  ];

  Future<List<ReviewLog>> logs() => db.select(db.reviewLogs).get();

  // -------------------------------------------------------------------------
  // «Сегодня»
  // -------------------------------------------------------------------------

  group('Сегодня', () {
    testWidgets('one editorial line, a Начать button and the mode selector', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await tester.pumpWidget(host(const ReviewHomeScreen()));
      await settle(tester);

      expect(find.text(l10n.reviewDueLine(1)), findsOneWidget);
      expect(find.text(l10n.actionStart), findsOneWidget);
      expect(find.text(l10n.reviewModeMix), findsOneWidget);
      expect(find.text(l10n.reviewModeConjugation), findsOneWidget);
      // Opt-in only: nothing has probed for a voice yet, so audio is not an
      // option the user can stumble into.
      expect(find.text(l10n.reviewModeListening), findsNothing);

      // The archive, in three numbers — and none of them is a debt.
      expect(
        find.text(l10n.reviewArchiveLine(l10n.wordsCount(1), 0, 1)),
        findsOneWidget,
      );

      await tester.tap(find.text(l10n.reviewModeConjugation));
      await settle(tester);
      expect(
        (await services.settings.read()).reviewExerciseType,
        ExerciseType.conjugationDrill,
      );
      await shutdown(tester);
    });

    testWidgets('«Ещё раз» appears only once the day has asked something', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');

      // Nothing answered yet, so there is nothing to repeat and the offer would
      // open an empty session.
      await tester.pumpWidget(host(const ReviewHomeScreen()));
      await settle(tester);
      expect(find.text(l10n.actionStart), findsOneWidget);
      expect(find.text(l10n.reviewPracticeAgain), findsNothing);
      await shutdown(tester);

      // Answer it, through the real screen and the real write path.
      await openSession(tester, only: ExerciseType.mcRecognition);
      clock.advance(const Duration(seconds: 2));
      await tester.tap(find.text('дом'));
      await settle(tester);
      await shutdown(tester);

      await tester.pumpWidget(host(const ReviewHomeScreen()));
      await settle(tester);

      // The day is genuinely clear — that sentence stays true and is still the
      // headline. «Ещё раз» is the way back in beside it, which is what
      // «На сегодня всё» used to lack: a user with fifteen spare minutes was
      // told to come back tomorrow.
      expect(find.text(l10n.actionStart), findsNothing);
      expect(find.text(l10n.reviewPracticeAgain), findsOneWidget);
      // And the reason accepting it is free, said every time, because nobody can
      // see that nothing was written.
      expect(find.text(l10n.reviewPracticeHint), findsOneWidget);
      await shutdown(tester);
    });

    testWidgets('an empty day names the date, and only ever a future one', (
      tester,
    ) async {
      await deck.senseUnit(
        id: 'u1',
        word: 'casa',
        gloss: 'дом',
        dueAt: clock.nowUtc().add(const Duration(days: 1)),
      );

      await tester.pumpWidget(host(const ReviewHomeScreen()));
      await settle(tester);

      expect(find.text(l10n.reviewDueLine(1)), findsNothing);
      expect(
        find.text(
          l10n.reviewNothingDue(
            DateTime.fromMillisecondsSinceEpoch(
              clock.nowMs() + const Duration(days: 1).inMilliseconds,
            ),
          ),
        ),
        findsOneWidget,
      );
      await shutdown(tester);
    });

    testWidgets('«год назад» is the only return mechanic on a quiet day', (
      tester,
    ) async {
      await deck.senseUnit(
        id: 'u1',
        word: 'madrugada',
        gloss: 'рассвет',
        dueAt: clock.nowUtc().add(const Duration(days: 2)),
      );
      await deck.source(
        unitId: 'u1',
        capturedAt: clock.nowUtc().subtract(const Duration(days: 365)),
        contextPhrase: 'в кафе на Malasaña',
      );

      await tester.pumpWidget(host(const ReviewHomeScreen()));
      await settle(tester);

      expect(find.text(l10n.reviewYearAgo), findsOneWidget);
      expect(spanish(tester), contains('madrugada'));
      await shutdown(tester);
    });
  });

  // -------------------------------------------------------------------------
  // The six exercise views
  // -------------------------------------------------------------------------

  group('exercise views', () {
    testWidgets('es→ru renders the word and grades the tapped meaning', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.mcRecognition);

      expect(spanish(tester), contains('casa'));
      expect(find.text(l10n.reviewPromptRecognition), findsOneWidget);

      clock.advance(const Duration(seconds: 2));
      await tester.tap(find.text('дом'));
      await settle(tester);

      final log = (await logs()).single;
      expect(log.exerciseType, ExerciseType.mcRecognition);
      expect(log.grade, ReviewGrade.good);
      expect(log.isCorrect, isTrue);
      expect(find.text(l10n.reviewNext), findsOneWidget);
      await shutdown(tester);
    });

    testWidgets('ru→es renders the gloss and grades the tapped word', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.mcProduction);

      expect(find.text('дом'), findsOneWidget);
      expect(spanish(tester), contains('casa'));

      clock.advance(const Duration(seconds: 2));
      await tester.tap(find.text('casa'));
      await settle(tester);

      final log = (await logs()).single;
      expect(log.exerciseType, ExerciseType.mcProduction);
      expect(log.grade, ReviewGrade.good);
      await shutdown(tester);
    });

    testWidgets('a typed answer grades, and the accent row is there to type '
        'it with', (tester) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.typedProduction);

      expect(find.byType(AccentKeyRow), findsOneWidget);

      clock.advance(const Duration(seconds: 2));
      await tester.enterText(find.byType(TextField), 'casa');
      await settle(tester);
      await tester.tap(find.text(l10n.reviewCheck));
      await settle(tester);

      final log = (await logs()).single;
      expect(log.exerciseType, ExerciseType.typedProduction);
      expect(log.grade, ReviewGrade.good);
      await shutdown(tester);
    });

    testWidgets('a missing accent is Hard, named, and pointed at', (
      tester,
    ) async {
      // The whole tolerance rule in one card: `mama` is not wrong, it is
      // expensive. Grading it `Again` would bury a word the user knows.
      await deck.senseUnit(id: 'u1', word: 'mamá', gloss: 'мама');
      await openSession(tester, only: ExerciseType.typedProduction);

      clock.advance(const Duration(seconds: 2));
      await tester.enterText(find.byType(TextField), 'mama');
      await settle(tester);
      await tester.tap(find.text(l10n.reviewCheck));
      await settle(tester);

      final log = (await logs()).single;
      expect(log.grade, ReviewGrade.hard);
      expect(log.isCorrect, isTrue, reason: 'a tolerated miss is still recall');
      expect(find.text(l10n.reviewAccentMissing), findsOneWidget);

      // «почти — не хватает ударения» beats a red cross, and the accent it
      // means is the one lit up in terracotta.
      expect(
        _accentedSpans(tester),
        contains('á'),
        reason: 'the missing accent must be highlighted, not just described',
      );
      await shutdown(tester);
    });

    testWidgets('the cloze blank is fixed width whatever the answer is', (
      tester,
    ) async {
      // Answer length is a free hint, and because the grade is derived from
      // correctness and speed rather than self-rated, a free hint corrupts the
      // scheduler's input rather than merely flattering the user.
      await deck.senseUnit(
        id: 'u1',
        word: 'sol',
        gloss: 'солнце',
        example: 'Hoy el sol brilla mucho.',
      );
      await deck.senseUnit(
        id: 'u2',
        word: 'universidad',
        gloss: 'университет',
        example: 'Mi hermana estudia en la universidad nueva.',
      );

      await openSession(tester, only: ExerciseType.cloze);

      final prompts = <String>[];
      for (var card = 0; card < 2; card++) {
        prompts.addAll(spanish(tester).where((s) => s.contains('_')));

        // A cloze is a choice below `master` and typed at it, so the test asks
        // the screen which one it got rather than assuming a stage.
        final view = tester.widget<ClozeExerciseView>(
          find.byType(ClozeExerciseView),
        );
        clock.advance(const Duration(seconds: 3));
        if (view.exercise.input == ExerciseInput.typed) {
          await tester.enterText(find.byType(TextField), view.exercise.answer);
          await settle(tester);
          await tester.tap(find.text(l10n.reviewCheck));
        } else {
          await tester.tap(find.text(view.exercise.answer));
        }
        await settle(tester);
        await tester.tap(find.text(l10n.reviewNext));
        await settle(tester);
      }

      expect(prompts, hasLength(2));
      for (final prompt in prompts) {
        final runs = RegExp('_+').allMatches(prompt).map((m) => m[0]!).toSet();
        expect(runs, {'_____'}, reason: prompt);
      }
      await shutdown(tester);
    });

    testWidgets('a conjugation drill asks the slot and grades the form', (
      tester,
    ) async {
      await deck.verb(infinitive: 'hablar');
      await openSession(tester, only: ExerciseType.conjugationDrill);

      expect(find.text(l10n.reviewPromptConjugation), findsOneWidget);
      // The headword and the slot, both in the Spanish face.
      expect(spanish(tester), contains('hablar'));

      clock.advance(const Duration(seconds: 3));
      final answer = _typedAnswer(tester);
      if (answer == null) {
        await tester.tap(find.text(l10n.reviewRevealAnswer).first);
      } else {
        await tester.enterText(find.byType(TextField), answer);
        await settle(tester);
        await tester.tap(find.text(l10n.reviewCheck));
      }
      await settle(tester);

      final log = (await logs()).single;
      expect(log.exerciseType, ExerciseType.conjugationDrill);
      await shutdown(tester);
    });

    testWidgets('listening plays on a tap and withholds the written form', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.listening);

      // Showing the word would turn this into recognition with a sound effect.
      expect(spanish(tester), isNot(contains('casa')));
      expect(find.text(l10n.reviewPlayAgain), findsOneWidget);

      await tester.tap(find.text(l10n.reviewPlayAgain));
      await settle(tester);
      expect(_SilentEngine.spoken, contains('casa'));

      clock.advance(const Duration(seconds: 3));
      await tester.tap(find.text('дом'));
      await settle(tester);

      expect((await logs()).single.exerciseType, ExerciseType.listening);
      // Withheld until AFTER the answer, and then named.
      expect(spanish(tester), contains('casa'));
      await shutdown(tester);
    });
  });

  // -------------------------------------------------------------------------
  // Chrome, feedback and the leech offer
  // -------------------------------------------------------------------------

  group('answer sounds', () {
    /// What the screen asked the platform to play, in order.
    ///
    /// Captured through `AnswerSounds.debugPlayer` rather than a mock
    /// method-channel handler, because `play` short-circuits off iOS and Android
    /// — so on the machine this test runs on the channel is never invoked at all
    /// and a handler would observe nothing.
    late List<AnswerSound> played;

    setUp(() {
      played = [];
      AnswerSounds.debugPlayer = (sound) async => played.add(sound);
    });

    tearDown(() => AnswerSounds.debugPlayer = null);

    testWidgets('a right answer plays the right sound', (tester) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.mcRecognition);

      clock.advance(const Duration(seconds: 2));
      await tester.tap(find.text('дом'));
      await settle(tester);

      expect(played, [AnswerSound.correct]);
      await shutdown(tester);
    });

    testWidgets('a wrong one plays the other', (tester) async {
      // «Показать ответ» rather than a tapped distractor: it is the one way to
      // fail a card that does not depend on which options the seeded shuffle
      // drew, and it grades `again` exactly as a wrong tap does.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.mcRecognition);

      clock.advance(const Duration(seconds: 3));
      await tester.tap(find.text(l10n.reviewRevealAnswer).first);
      await settle(tester);

      expect((await logs()).single.isCorrect, isFalse);
      expect(played, [AnswerSound.wrong]);
      await shutdown(tester);
    });

    testWidgets('one sound per answer, however often the screen rebuilds', (
      tester,
    ) async {
      // The controller notifies several times per card — the phase flip before
      // the write, the write landing — and the panel stays on screen across any
      // number of frames. A sound per notification would machine-gun.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.mcRecognition);

      clock.advance(const Duration(seconds: 2));
      await tester.tap(find.text('дом'));
      await settle(tester);
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(played, hasLength(1));
      await shutdown(tester);
    });

    testWidgets('a mis-tap is silent — it was never an answer', (tester) async {
      // Under 350ms nothing is written, the session requeues and moves on, and
      // telling somebody they were wrong about a card they never read is worse
      // than saying nothing.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.senseUnit(id: 'u2', word: 'libro', gloss: 'книга');
      await openSession(tester, only: ExerciseType.mcRecognition);

      clock.advance(const Duration(milliseconds: 100));
      await tester.tap(find.text('дом'));
      await settle(tester);

      expect(await logs(), isEmpty, reason: 'a mis-tap writes nothing');
      expect(played, isEmpty);
      await shutdown(tester);
    });
  });

  group('the session', () {
    testWidgets('the progress line carries no number, no timer, no percent', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.senseUnit(id: 'u2', word: 'libro', gloss: 'книга');
      await openSession(tester, only: ExerciseType.mcRecognition);

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      final digits = RegExp(r'\d');
      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        final data = text.data;
        if (data == null) continue;
        expect(data.contains('%'), isFalse, reason: data);
        expect(digits.hasMatch(data), isFalse, reason: data);
      }
      await shutdown(tester);
    });

    testWidgets('«Легко» appears only over a clean, fast, unhinted answer', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.typedProduction);

      clock.advance(const Duration(seconds: 2));
      await tester.enterText(find.byType(TextField), 'casa');
      await settle(tester);
      expect(find.text(l10n.reviewEasy), findsOneWidget);

      // A hint the user needed caps the grade at Hard, so «легко» would be a
      // contradiction the grader would refuse anyway.
      await tester.tap(find.text(l10n.reviewHint));
      await settle(tester);
      expect(find.text(l10n.reviewEasy), findsNothing);
      await shutdown(tester);
    });

    testWidgets('«Легко» is absent once the answer is slow', (tester) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.typedProduction);

      await tester.enterText(find.byType(TextField), 'cas');
      await settle(tester);
      // Past the typed budget (10s + the per-character allowance).
      clock.advance(const Duration(seconds: 30));
      await tester.enterText(find.byType(TextField), 'casa');
      await settle(tester);

      expect(find.text(l10n.reviewEasy), findsNothing);
      await shutdown(tester);
    });

    testWidgets('a lapse re-anchors the word instead of branding it', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.source(
        unitId: 'u1',
        capturedAt: clock.nowUtc().subtract(const Duration(days: 200)),
        contextPhrase: 'la casa de mi abuela',
        placeName: 'Madrid',
      );
      await openSession(tester, only: ExerciseType.mcRecognition);

      clock.advance(const Duration(seconds: 3));
      await tester.tap(find.text(l10n.reviewRevealAnswer).first);
      await settle(tester);

      expect((await logs()).single.grade, ReviewGrade.again);
      expect(find.byType(SourceContextCard), findsOneWidget);
      expect(find.text('la casa de mi abuela'), findsOneWidget);
      await shutdown(tester);
    });

    testWidgets('a leech crossing offers exactly two choices and suspends '
        'nothing by itself', (tester) async {
      // One lapse short of the default threshold, so this answer crosses it.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом', lapses: 5);
      await openSession(tester, only: ExerciseType.mcRecognition);

      clock.advance(const Duration(seconds: 3));
      await tester.tap(find.text(l10n.reviewRevealAnswer).first);
      await settle(tester);

      expect(find.text(l10n.reviewLeechPrompt), findsOneWidget);
      expect(find.text(l10n.reviewPostpone), findsOneWidget);
      expect(find.text(l10n.reviewAddContext), findsOneWidget);
      // NEVER automatic: these are words from the user's life, and removing one
      // on their behalf is the app deciding to forget something for them.
      expect((await deck.read('u1')).status, UnitStatus.active);

      // The panel sits at the end of a scrolling question, so on a small
      // screen the offer can be below the fold — which is fine for a choice
      // that must never be taken by accident.
      await tester.ensureVisible(find.text(l10n.reviewPostpone));
      await settle(tester);
      await tester.tap(find.text(l10n.reviewPostpone));
      await settle(tester);
      expect((await deck.read('u1')).status, UnitStatus.suspended);
      await shutdown(tester);
    });

    testWidgets('«Добавить контекст» writes a new Source and keeps the word', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом', lapses: 5);
      await openSession(tester, only: ExerciseType.mcRecognition);

      clock.advance(const Duration(seconds: 3));
      await tester.tap(find.text(l10n.reviewRevealAnswer).first);
      await settle(tester);

      await tester.ensureVisible(find.text(l10n.reviewAddContext));
      await settle(tester);
      await tester.tap(find.text(l10n.reviewAddContext));
      await settle(tester);

      await tester.enterText(find.byType(TextField), 'от Марии, в кафе');
      await settle(tester);
      await tester.tap(find.text(l10n.actionSave));
      await settle(tester);

      final sources = await db.select(db.sources).get();
      expect(sources.single.contextPhrase, 'от Марии, в кафе');
      // The other half of «never auto-suspends»: the answer to a leech can be
      // to attach it to something real rather than to put it away.
      expect((await deck.read('u1')).status, UnitStatus.active);
      await shutdown(tester);
    });

    testWidgets('finishing lands on a summary with no score in it', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await openSession(tester, only: ExerciseType.mcRecognition);

      clock.advance(const Duration(seconds: 2));
      await tester.tap(find.text('дом'));
      await settle(tester);
      await tester.tap(find.text(l10n.reviewNext));
      await settle(tester);

      expect(find.byType(ReviewSummaryScreen), findsOneWidget);
      // A perfect session gets a flat statement, not praise.
      expect(find.text(l10n.reviewSummaryReturnedLine(1)), findsOneWidget);
      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        expect(text.data?.contains('%') ?? false, isFalse);
      }
      await shutdown(tester);
    });
  });

  // -------------------------------------------------------------------------
  // The summary, on its own
  // -------------------------------------------------------------------------

  group('the summary', () {
    testWidgets('names what did not settle, and what the mode skipped', (
      tester,
    ) async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.source(
        unitId: 'u1',
        capturedAt: clock.nowUtc().subtract(const Duration(days: 30)),
        contextPhrase: 'la casa de mi abuela',
      );

      await tester.pumpWidget(
        host(
          const ReviewSummaryScreen(
            summary: SessionSummary(
              reviewed: 3,
              solid: 2,
              shaky: 1,
              toRevisit: [
                ShakyUnit(unitId: 'u1', headword: 'casa', gloss: 'дом'),
              ],
              needsAttention: [
                DefectiveUnit(
                  unitId: 'u2',
                  defect: UnitDefect.noUsableGloss,
                  headword: 'pareja',
                ),
              ],
              remainingDue: 12,
              excludedByMode: 5,
            ),
          ),
        ),
      );
      await settle(tester);

      expect(find.text(l10n.reviewSummaryReturnedLine(3)), findsOneWidget);
      expect(find.text(l10n.reviewSummaryUnsettled(1)), findsOneWidget);
      expect(find.text(l10n.reviewSummaryNeedsAttention), findsOneWidget);
      expect(find.text(l10n.reviewSummaryRemaining(12)), findsOneWidget);
      expect(find.text(l10n.reviewSummaryExcluded(5)), findsOneWidget);

      // The word that came loose brings its provenance with it — the same
      // re-anchoring the feedback panel makes, one screen later.
      expect(find.byType(SourceContextCard), findsOneWidget);
      await shutdown(tester);
    });
  });

  // -------------------------------------------------------------------------
  // What this feature may never render
  // -------------------------------------------------------------------------

  group('the shape of the feature', () {
    test('no review screen can render a streak, a percentage or an overdue '
        'count', () {
      // A grep rather than a widget assertion on purpose: the forbidden thing
      // is not one screen state, it is the whole class of mechanic, and the
      // only way to keep it out of a directory is to keep the words out of it.
      const forbidden = ['streak', 'стрик', 'просроч', 'overdue', 'accuracy'];
      final violations = <String>[];

      for (final file
          in Directory('lib/src/features/review')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final code = lines[i].split('//').first;
          if (code.trim().isEmpty) continue;
          for (final word in forbidden) {
            if (code.toLowerCase().contains(word)) {
              violations.add('${file.path}:${i + 1}: $word');
            }
          }
          // A literal percent sign in code is either a percentage or a format
          // string that will become one.
          if (code.contains("'%'") || code.contains('%s')) {
            violations.add('${file.path}:${i + 1}: percentage');
          }
        }
      }

      expect(violations, isEmpty, reason: violations.join('\n'));
    });

    test('the accent row covers every character a Cyrillic layout cannot '
        'reach', () {
      // Without these nine, `á` costs a layout switch plus a long-press — which
      // is enough friction that accents stop being typed at all, and every
      // answer missing one grades Hard forever.
      expect(AccentKeyRow.keys, ['á', 'é', 'í', 'ó', 'ú', 'ü', 'ñ', '¿', '¡']);
    });
  });
}

/// Terracotta characters inside any `Text.rich` currently on screen.
List<String> _accentedSpans(WidgetTester tester) {
  final marked = <String>[];
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    final span = text.textSpan;
    if (span is! TextSpan) continue;
    for (final child in span.children ?? const <InlineSpan>[]) {
      if (child is! TextSpan) continue;
      if (child.style?.color == PalabraColors.terracotta &&
          child.text != null) {
        marked.add(child.text!);
      }
    }
  }
  return marked;
}

/// The answer the typed exercise on screen expects, or null when the card on
/// screen is a choice.
///
/// A conjugation drill is a choice at `introduce` and typed above it, and the
/// stage is a function of the fixture's FSRS state — so the test asks the
/// screen what kind of card it got rather than assuming one.
String? _typedAnswer(WidgetTester tester) {
  if (find.byType(TextField).evaluate().isEmpty) return null;
  final view = tester.widget<ConjugationExerciseView>(
    find.byType(ConjugationExerciseView),
  );
  return view.exercise.answer;
}

/// A silent speech engine that reports a Spanish voice.
class _SilentEngine implements TtsEngine {
  /// Everything that was ever asked for, so a test can assert the tap spoke.
  static final List<String> spoken = [];

  @override
  Future<Object?> isLanguageAvailable(String language) async => true;

  @override
  Future<Object?> isLanguageInstalled(String language) async => true;

  @override
  Future<Object?> languages() async => const ['es-ES'];

  @override
  Future<Object?> voices() async => const <Map<String, String>>[];

  @override
  Future<void> setLanguage(String language) async {}

  @override
  Future<void> setSpeechRate(double rate) async {}

  @override
  Future<void> setVoice(Map<String, String> voice) async {}

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}
}

/// Rows in the shape promotion leaves behind.
class _Deck {
  _Deck(this.db);

  final AppDatabase db;

  static final _due = DateTime.utc(2026, 8, 14);
  static final _reviewed = DateTime.utc(2026, 8, 11);

  var _seq = 0;

  Future<String> lemma({required String word, String pos = 'noun'}) async {
    final id = 'lemma-${_seq++}';
    await db
        .into(db.lemmas)
        .insert(
          LemmasCompanion.insert(
            id: id,
            word: word,
            language: 'es',
            partOfSpeech: pos,
            dataSource: DataSource.openData,
            createdAt: 0,
            updatedAt: 0,
          ),
        );
    return id;
  }

  Future<String> senseUnit({
    required String id,
    required String word,
    required String gloss,
    String? lemmaId,
    String pos = 'noun',
    String? example,
    DateTime? dueAt,
    int lapses = 0,
  }) async {
    final lemma = lemmaId ?? await this.lemma(word: word, pos: pos);
    final senseId = 'sense-${_seq++}';
    await db
        .into(db.senses)
        .insert(
          SensesCompanion.insert(
            id: senseId,
            lemmaId: lemma,
            gloss: gloss,
            dataSource: DataSource.openData,
            createdAt: 0,
            updatedAt: 0,
          ),
        );

    if (example != null) {
      final at = example.indexOf(word);
      await db
          .into(db.exampleSentences)
          .insert(
            ExampleSentencesCompanion.insert(
              id: 'example-${_seq++}',
              senseId: senseId,
              sentence: example,
              blankStart: Value(at < 0 ? null : at),
              blankEnd: Value(at < 0 ? null : at + word.length),
              dataSource: DataSource.openData,
              createdAt: 0,
              updatedAt: 0,
            ),
          );
    }

    await _unit(
      id: id,
      kind: UnitKind.sense,
      senseId: Value(senseId),
      dueAt: dueAt,
      lapses: lapses,
    );
    return id;
  }

  /// A verb with its six presente forms, exactly as promotion creates them.
  Future<void> verb({required String infinitive}) async {
    final lemmaId = await lemma(word: infinitive, pos: 'verb');
    const forms = ['hablo', 'hablas', 'habla', 'hablamos', 'habláis', 'hablan'];
    const persons = [1, 2, 3, 1, 2, 3];
    const numbers = ['sg', 'sg', 'sg', 'pl', 'pl', 'pl'];

    for (var i = 0; i < forms.length; i++) {
      final formId = 'form-${_seq++}';
      await db
          .into(db.conjugationForms)
          .insert(
            ConjugationFormsCompanion.insert(
              id: formId,
              lemmaId: lemmaId,
              form: forms[i],
              tense: 'presente',
              mood: 'indicativo',
              person: persons[i],
              number: numbers[i],
              createdAt: 0,
              updatedAt: 0,
            ),
          );
      await _unit(
        id: '$infinitive-$i',
        kind: UnitKind.conjugationForm,
        conjugationFormId: Value(formId),
      );
    }
  }

  Future<void> source({
    required String unitId,
    required DateTime capturedAt,
    String? contextPhrase,
    String? placeName,
  }) => db
      .into(db.sources)
      .insert(
        SourcesCompanion.insert(
          id: 'source-${_seq++}',
          learningUnitId: unitId,
          kind: SourceKind.manual,
          capturedAt: capturedAt.millisecondsSinceEpoch,
          contextPhrase: Value(contextPhrase),
          placeName: Value(placeName),
          createdAt: 0,
          updatedAt: 0,
        ),
      );

  Future<void> _unit({
    required String id,
    required UnitKind kind,
    Value<String?> senseId = const Value.absent(),
    Value<String?> conjugationFormId = const Value.absent(),
    DateTime? dueAt,
    int lapses = 0,
  }) => db
      .into(db.learningUnits)
      .insert(
        LearningUnitsCompanion.insert(
          id: id,
          kind: kind,
          senseId: senseId,
          conjugationFormId: conjugationFormId,
          status: UnitStatus.active,
          // `review` rather than `fresh`: a lapse is forgetting something that
          // was learned, and half of what these screens do only happens to a
          // unit that has a memory to lose.
          fsrsState: const Value(FsrsState.review),
          fsrsStability: const Value(12),
          fsrsDifficulty: const Value(5),
          fsrsStep: const Value(null),
          reps: const Value(1),
          lapses: Value(lapses),
          lastReviewedAt: Value(_reviewed.millisecondsSinceEpoch),
          dueAt: Value((dueAt ?? _due).millisecondsSinceEpoch),
          createdAt: 0,
          updatedAt: 0,
        ),
      );

  Future<LearningUnit> read(String id) =>
      (db.select(db.learningUnits)..where((u) => u.id.equals(id))).getSingle();
}

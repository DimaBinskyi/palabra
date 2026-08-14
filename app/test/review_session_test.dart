import 'dart:math' show Random;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/review_repository.dart';
import 'package:palabra/src/data/vocabulary_repository.dart';
import 'package:palabra/src/domain/review/distractor_pool.dart';
import 'package:palabra/src/domain/review/exercise.dart';
import 'package:palabra/src/domain/review/exercise_answer.dart';
import 'package:palabra/src/domain/review/exercise_builder.dart';
import 'package:palabra/src/domain/review/exercise_eligibility.dart';
import 'package:palabra/src/domain/review/exercise_selector.dart';
import 'package:palabra/src/domain/review/review_candidate.dart';
import 'package:palabra/src/domain/srs/grade_derivation.dart';
import 'package:palabra/src/domain/srs/palabra_scheduler.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/review/answer_timer.dart';
import 'package:palabra/src/features/review/review_session_controller.dart';

/// The session loop, held to the three promises that make it safe to abandon.
///
/// Every answer commits immediately, FSRS runs at most ONCE per unit per
/// session, and a unit the engine cannot ask about is never graded. The requeue
/// rules are the interesting part: they are the one place where the session
/// decides to write less than it could, and getting them wrong corrupts the
/// only review history that will ever exist for this user.
///
/// Everything here is deterministic: a [FixedClock] drives both the scheduler
/// and the answer timer, fuzzing is off, the option shuffles are seeded, and
/// the distractors come from the real shipped bundle, which is byte-identical
/// on every install.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BundledDictionary dictionary;
  late DistractorPool pool;

  late AppDatabase db;
  late FixedClock clock;
  late ReviewRepository repo;
  late _Deck deck;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    pool = DistractorPool.fromBundle(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime(2026, 8, 14, 9));
    repo = ReviewRepository(
      db,
      scheduler: PalabraScheduler(
        clock: clock,
        enableFuzzing: false,
        random: Random(11),
      ),
    );
    deck = _Deck(db);
  });

  tearDown(() => db.close());

  Future<List<ReviewCandidate>> queued() async {
    final entries = await repo.queue.build();
    return repo.loadCandidates([for (final entry in entries) entry.unitId]);
  }

  /// A controller over the current queue, disposed with the test.
  Future<ReviewSessionController> session({
    ExerciseType? only,
    ExerciseSelector? selector,
    int seed = 5,
  }) async {
    final controller = ReviewSessionController(
      review: repo,
      builder: ExerciseBuilder(
        pool: pool,
        selector: selector ?? const ExerciseSelector(),
      ),
      candidates: await queued(),
      only: only,
      seed: seed,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  /// The same, through the public factory — queue, candidates, pool and engine.
  Future<ReviewSessionController> startSession({
    ExerciseType? only,
    int seed = 5,
  }) async {
    final controller = await ReviewSessionController.start(
      deps: ReviewSessionDeps(
        review: repo,
        dictionary: dictionary,
        vocabulary: VocabularyRepository(db, clock: clock),
      ),
      only: only,
      seed: seed,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  /// Answers the current question, spending [ms] of measured time on it.
  ///
  /// Drives the real path a widget drives: `promptReady` on the (simulated)
  /// post-frame callback, then a tap or a typed string.
  Future<AnswerFeedback?> answer(
    ReviewSessionController controller, {
    required bool correct,
    int ms = 2000,
  }) async {
    final exercise = controller.current!;
    controller.promptReady();
    clock.advance(Duration(milliseconds: ms));

    if (exercise.input == ExerciseInput.choice) {
      final key = correct
          ? exercise.correctKey!
          : exercise.options
                .map((option) => option.key)
                .firstWhere((key) => key != exercise.correctKey);
      return controller.submitChoice(key);
    }
    // `zzzqqq` is six characters long, so it clears the typo tier's minimum
    // length, and it is not a word in the bundle, so no tolerance tier can
    // rescue it.
    return controller.submitTyped(
      correct ? exercise.accepted!.primary : 'zzzqqq',
    );
  }

  /// Plays the session to the end, alternating right and wrong answers.
  Future<List<String>> playOut(
    ReviewSessionController controller, {
    bool Function(int index)? correct,
  }) async {
    final served = <String>[];
    var guard = 0;
    // Callers may hand over a session that is mid-feedback; the card showing
    // then has already been answered and must not be counted as served again.
    if (controller.phase == SessionPhase.feedback) controller.next();
    while (controller.phase != SessionPhase.finished && guard < 500) {
      served.add(controller.current!.unitId);
      await answer(controller, correct: correct?.call(guard) ?? true, ms: 2000);
      if (controller.phase == SessionPhase.feedback) controller.next();
      guard++;
    }
    expect(controller.phase, SessionPhase.finished, reason: 'session stalled');
    return served;
  }

  group('AnswerTimer', () {
    test('a backgrounded interval is not billed to the answer', () {
      // Answering after a phone call must not be graded Hard. Without this the
      // user is punished for something that happened to them.
      final timer = AnswerTimer(clock: clock);
      timer.start();
      clock.advance(const Duration(milliseconds: 1200));

      timer.handleLifecycle(AppLifecycleState.paused);
      clock.advance(const Duration(minutes: 10));
      expect(timer.elapsedMs, 1200);
      expect(timer.isRunning, isFalse);

      timer.handleLifecycle(AppLifecycleState.resumed);
      clock.advance(const Duration(milliseconds: 800));
      expect(timer.elapsedMs, 2000);
    });

    test('audio playback is excluded, and outlives a lifecycle resume', () {
      // Two independent holds. A notification arriving mid-utterance must not
      // let the following `resume` restart a clock the audio still owns.
      final timer = AnswerTimer(clock: clock);
      timer.start();
      clock.advance(const Duration(milliseconds: 100));

      timer.audioStarted();
      clock.advance(const Duration(seconds: 3));
      timer.pause();
      clock.advance(const Duration(seconds: 5));
      timer.resume();
      clock.advance(const Duration(seconds: 1));
      expect(timer.elapsedMs, 100, reason: 'audio still holds the clock');

      timer.audioFinished();
      clock.advance(const Duration(milliseconds: 400));
      expect(timer.elapsedMs, 500);
    });

    test('time to first keystroke is measured once', () {
      // Correction B3: a Russian speaker's phone sits in the Cyrillic layout,
      // so the gap before the first character is a layout switch, not
      // hesitation. Every later keystroke is part of the answer.
      final timer = AnswerTimer(clock: clock);
      timer.start();
      clock.advance(const Duration(milliseconds: 900));
      timer.markFirstKeystroke();
      clock.advance(const Duration(milliseconds: 1500));
      timer.markFirstKeystroke();

      expect(timer.timeToFirstKeystrokeMs, 900);
      expect(timer.elapsedMs, 2400);
    });

    test('stop freezes the measurement for good', () {
      final timer = AnswerTimer(clock: clock);
      timer.start();
      clock.advance(const Duration(milliseconds: 500));
      timer.stop();

      clock.advance(const Duration(minutes: 5));
      timer.resume();
      clock.advance(const Duration(minutes: 5));
      expect(timer.elapsedMs, 500);
    });
  });

  group('the loop', () {
    test('submit does not advance and next does', () async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.senseUnit(id: 'u2', word: 'perro', gloss: 'собака');
      final controller = await session();

      final first = controller.current!.unitId;
      expect(controller.phase, SessionPhase.question);

      final feedback = await answer(controller, correct: true);
      expect(feedback, isNotNull);
      expect(controller.phase, SessionPhase.feedback);
      expect(controller.current!.unitId, first, reason: 'submit advanced');

      controller.next();
      expect(controller.phase, SessionPhase.question);
      expect(controller.current!.unitId, isNot(first));
    });

    test('a second submit on an answered card is swallowed', () async {
      // The double-tap guard flips the phase BEFORE the first await, so the
      // second half of a fat-fingered double tap cannot grade the same card
      // twice while the first write is still in flight.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      final controller = await session();

      await answer(controller, correct: true);
      final again = await controller.submitChoice('whatever');

      expect(again, isNull);
      expect(await db.select(db.reviewLogs).get(), hasLength(1));
    });

    test('the timer starts even when the screen forgets promptReady', () async {
      // A screen that never calls `promptReady` measures slightly too much
      // rather than zero — which would make every answer a sub-350ms mis-tap
      // and grade nothing at all.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      final controller = await session();

      clock.advance(const Duration(milliseconds: 1500));
      final exercise = controller.current!;
      await controller.submitChoice(exercise.correctKey ?? 'x');

      final log = (await db.select(db.reviewLogs).get()).single;
      expect(log.durationMs, 1500);
    });
  });

  group('defective units', () {
    test('a unit with no usable gloss is skipped, never graded', () async {
      // 121 of the bundle's senses ship with an unusable gloss. Grading one
      // `Again` would train FSRS to resurface, ever more often, a word the app
      // has no question for.
      await deck.senseUnit(id: 'u0', word: 'casa', gloss: '[[]]');
      await deck.senseUnit(id: 'u1', word: 'perro', gloss: 'собака');
      final controller = await session();

      expect(controller.current!.unitId, 'u1', reason: 'u0 was not skipped');
      expect(controller.summary.needsAttention, hasLength(1));
      expect(controller.summary.needsAttention.single.unitId, 'u0');
      expect(
        controller.summary.needsAttention.single.defect,
        UnitDefect.noUsableGloss,
      );

      await playOut(controller);
      expect(
        [
          for (final log in await db.select(db.reviewLogs).get())
            log.learningUnitId,
        ],
        ['u1'],
      );
      expect((await deck.read('u0')).reps, _Deck.initialReps);
      expect(controller.summary.reviewed, 1);
    });
  });

  group('mis-taps', () {
    test('a mis-tap writes nothing, leaves the unit byte-identical and '
        'requeues', () async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.senseUnit(id: 'u2', word: 'perro', gloss: 'собака');
      await deck.senseUnit(id: 'u3', word: 'libro', gloss: 'книга');
      final controller = await session();
      final before = await deck.read('u1');

      final feedback = await answer(
        controller,
        correct: true,
        ms: misTapFloorMs - 1,
      );

      expect(feedback!.result.write, ReviewWrite.misTap);
      expect(await db.select(db.reviewLogs).get(), isEmpty);
      expect(await deck.read('u1'), before);

      // Not an answer, so no feedback panel: the session has already moved on.
      expect(controller.phase, SessionPhase.question);
      expect(controller.current!.unitId, isNot('u1'));

      final served = await playOut(controller);
      expect(served, contains('u1'));
    });

    test('the third mis-tap on one unit is graded instead of requeued', () async {
      // Correction B8. Unbounded requeue on a sticky digitizer is a soft lock:
      // the card returns forever and the session cannot end.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      final controller = await session();

      for (var i = 0; i < 2; i++) {
        final feedback = await answer(
          controller,
          correct: true,
          ms: misTapFloorMs - 1,
        );
        expect(feedback!.result.write, ReviewWrite.misTap);
        expect(controller.current!.unitId, 'u1', reason: 'requeue $i lost');
      }
      expect(await db.select(db.reviewLogs).get(), isEmpty);

      final third = await answer(
        controller,
        correct: true,
        ms: misTapFloorMs - 1,
      );
      expect(third!.result.write, ReviewWrite.scheduled);
      expect(third.result.grade, ReviewGrade.good);
      expect(controller.phase, SessionPhase.feedback);

      final log = (await db.select(db.reviewLogs).get()).single;
      expect(log.durationMs, misTapFloorMs);
      expect((await deck.read('u1')).reps, _Deck.initialReps + 1);
    });
  });

  group('the again requeue', () {
    /// Pins the drawn type so the ladder is observable, while still honouring a
    /// forced type exactly as the real selector does.
    const pinned = _PinnedSelector(ExerciseType.typedProduction);

    Future<void> eightWords() async {
      const words = {
        'u1': ('casa', 'дом'),
        'u2': ('perro', 'собака'),
        'u3': ('libro', 'книга'),
        'u4': ('mesa', 'стол'),
        'u5': ('agua', 'вода'),
        'u6': ('tiempo', 'время'),
        'u7': ('trabajo', 'работа'),
        'u8': ('ciudad', 'город'),
      };
      for (final entry in words.entries) {
        await deck.senseUnit(
          id: entry.key,
          word: entry.value.$1,
          gloss: entry.value.$2,
        );
      }
    }

    test('again requeues at index+4 with a strictly easier type', () async {
      await eightWords();
      final controller = await session(selector: pinned);

      final failed = controller.current!.unitId;
      expect(controller.current!.type, ExerciseType.typedProduction);

      final feedback = await answer(controller, correct: false);
      expect(feedback!.result.write, ReviewWrite.scheduled);
      expect(feedback.result.grade, ReviewGrade.again);

      final seen = <String>[];
      Exercise? retry;
      for (var i = 0; i < 4; i++) {
        controller.next();
        seen.add(controller.current!.unitId);
        if (i == 3) retry = controller.current;
        await answer(controller, correct: true);
      }

      expect(
        seen[3],
        failed,
        reason: 'the retry is the fourth card, not sooner',
      );
      expect(seen.take(3), isNot(contains(failed)));
      // cloze -> typed -> mcProduction -> mcRecognition is the ladder, and it
      // runs production-to-recognition because that is the direction difficulty
      // actually runs: the point of the second exposure is to end the card on
      // something the user gets right.
      expect(
        retry!.type,
        ExerciseSelector.easier(ExerciseType.typedProduction),
      );
      expect(retry.type, ExerciseType.mcProduction);
      expect(retry.input, ExerciseInput.choice);
    });

    test(
      'the retry logs without scheduling and never requeues again',
      () async {
        await eightWords();
        final controller = await session(selector: pinned);

        final failed = controller.current!.unitId;
        await answer(controller, correct: false);

        // Walk to the retry, failing it too.
        for (var i = 0; i < 3; i++) {
          controller.next();
          await answer(controller, correct: true);
        }
        controller.next();
        expect(controller.current!.unitId, failed);

        final totalBefore = controller.progress.total;
        final retry = await answer(controller, correct: false);
        expect(retry!.result.write, ReviewWrite.logged);
        expect(retry.result.grade, ReviewGrade.again);
        expect(
          controller.progress.total,
          totalBefore,
          reason: 'a second failure requeued a third time',
        );

        final logs = await (db.select(
          db.reviewLogs,
        )..where((l) => l.learningUnitId.equals(failed))).get();
        expect(logs, hasLength(2));
        expect(logs.where((l) => l.newStability != null), hasLength(1));
        expect(logs.where((l) => l.newStability == null), hasLength(1));

        // `reps` counts only scheduled reviews, so the forced retest neither
        // bumps it nor lets FSRS see the same unit twice in one session.
        final unit = await deck.read(failed);
        expect(unit.reps, _Deck.initialReps + 1);

        final served = await playOut(controller);
        expect(served, isNot(contains(failed)));
      },
    );
  });

  group('sibling spacing', () {
    test('conjugation units of one verb stay apart while other cards remain', () async {
      // Correction B7: the guarantee is «a gap of at least three WHILE
      // non-sibling cards remain». At the tail of a session there is nothing
      // left to interleave with, and asking the last two forms back to back is
      // better than not asking them at all.
      final verb = await deck.verb(infinitive: 'hablar');
      for (var i = 0; i < 12; i++) {
        await deck.senseUnit(
          id: 'w${i.toString().padLeft(2, '0')}',
          word: _fillerWords[i],
          gloss: _fillerGlosses[i],
        );
      }

      final controller = await startSession();
      final served = await playOut(controller);

      expect(served.where(verb.unitIds.contains), hasLength(7));
      _expectSiblingGap(served, deck.siblingKeys, minGap: 3);
    });
  });

  group('a pinned mode', () {
    test('a conjugationDrill-only session filters the queue and says how much '
        'it skipped', () async {
      final verb = await deck.verb(infinitive: 'hablar', withSenseUnit: false);
      for (var i = 0; i < 4; i++) {
        await deck.senseUnit(
          id: 'w$i',
          word: _fillerWords[i],
          gloss: _fillerGlosses[i],
        );
      }

      final controller = await startSession(
        only: ExerciseType.conjugationDrill,
      );
      final served = await playOut(controller);

      expect(served.toSet(), verb.unitIds.toSet());
      expect(controller.summary.excludedByMode, 4);
      // «не подходят выбранному режиму» is a report, not a grade: the four
      // meaning units are untouched.
      for (var i = 0; i < 4; i++) {
        expect((await deck.read('w$i')).reps, _Deck.initialReps);
      }
      expect(
        await (db.select(
          db.reviewLogs,
        )..where((l) => l.learningUnitId.isIn(['w0', 'w1', 'w2', 'w3']))).get(),
        isEmpty,
      );
    });
  });

  group('the summary', () {
    test('counts reconcile exactly with the review log rows written', () async {
      const words = {
        'u1': ('casa', 'дом'),
        'u2': ('perro', 'собака'),
        'u3': ('libro', 'книга'),
        'u4': ('mesa', 'стол'),
        'u5': ('agua', 'вода'),
        'u6': ('tiempo', 'время'),
        'u7': ('trabajo', 'работа'),
        'u8': ('ciudad', 'город'),
      };
      for (final entry in words.entries) {
        await deck.senseUnit(
          id: entry.key,
          word: entry.value.$1,
          gloss: entry.value.$2,
        );
      }

      final controller = await startSession(seed: 21);
      // Every third answer is wrong, which guarantees both requeues and
      // re-exposures without making the session unfinishable.
      await playOut(controller, correct: (index) => index % 3 != 0);

      final logs = await db.select(db.reviewLogs).get();
      final scheduled = [
        for (final l in logs)
          if (l.newStability != null) l,
      ];
      final summary = controller.summary;

      expect(summary.reviewed, scheduled.length);
      expect(
        summary.solid + summary.shaky + summary.forgotten,
        summary.reviewed,
      );
      expect(
        summary.solid,
        scheduled
            .where(
              (l) => l.grade == ReviewGrade.good || l.grade == ReviewGrade.easy,
            )
            .length,
      );
      expect(
        summary.shaky,
        scheduled.where((l) => l.grade == ReviewGrade.hard).length,
      );
      expect(
        summary.forgotten,
        scheduled.where((l) => l.grade == ReviewGrade.again).length,
      );

      // The distinction actually bites: some answers were re-exposures, which
      // are evidence rather than schedules and are deliberately absent from
      // every count above.
      expect(logs.length, greaterThan(scheduled.length));
      expect(summary.reviewed, words.length);

      // `reps` is the same predicate, per unit.
      for (final id in words.keys) {
        final unit = await deck.read(id);
        expect(
          unit.reps,
          _Deck.initialReps +
              scheduled.where((l) => l.learningUnitId == id).length,
          reason: 'reps disagrees with the scheduled logs for $id',
        );
      }

      expect(summary.remainingDue, 0);
      expect(summary.excludedByMode, 0);
      expect(summary.needsAttention, isEmpty);
      expect(summary.toRevisit.map((u) => u.unitId).toSet(), {
        for (final l in scheduled)
          if (l.grade == ReviewGrade.hard || l.grade == ReviewGrade.again)
            l.learningUnitId,
      });
      // A session summary carries no score and no accuracy: `elapsed` and the
      // four counts are facts, and there is nothing here to be proud of.
      expect(summary.elapsed, greaterThan(Duration.zero));
    });
  });
}

/// Asserts the weaker, correct sibling guarantee.
///
/// `spaceSiblings` picks the first remaining card whose lemma is not among the
/// last [minGap] emitted, and falls back to the first remaining card only when
/// EVERY candidate collides. So a violation is legal exactly when nothing else
/// was left to interleave with — which is what this checks, rather than an
/// absolute gap the tail of a session can never honour.
void _expectSiblingGap(
  List<String> served,
  Map<String, String> siblingKeys, {
  required int minGap,
}) {
  String? keyOf(int i) => siblingKeys[served[i]];

  for (var i = 0; i < served.length; i++) {
    final key = keyOf(i);
    if (key == null) continue;

    final recent = <String?>[
      for (var back = 1; back <= minGap && i - back >= 0; back++)
        keyOf(i - back),
    ];
    if (!recent.contains(key)) continue;

    final stranded = [
      for (var k = i; k < served.length; k++)
        if (!recent.contains(keyOf(k))) served[k],
    ];
    expect(
      stranded,
      isEmpty,
      reason:
          'card ${served[i]} was served $minGap cards after a sibling while '
          '$stranded were still available',
    );
  }
}

/// Honours a forced type exactly as `ExerciseSelector` does, and otherwise
/// always draws the same one, so a test can watch the requeue ladder instead of
/// hoping the weighted draw cooperates.
class _PinnedSelector extends ExerciseSelector {
  const _PinnedSelector(this.type);

  final ExerciseType type;

  @override
  ExerciseType? select({
    required Set<ExerciseType> eligible,
    required ExerciseStage stage,
    required Random random,
    ExerciseType? forced,
    ExerciseType? lastTypeForUnit,
    List<ExerciseType> recentTypes = const [],
  }) {
    final want = forced ?? type;
    return eligible.contains(want) ? want : null;
  }
}

const _fillerWords = [
  'noche',
  'padre',
  'madre',
  'coche',
  'campo',
  'puerta',
  'fuego',
  'verdad',
  'cabeza',
  'camino',
  'nombre',
  'cuerpo',
];

const _fillerGlosses = [
  'ночь',
  'отец',
  'мать',
  'машина',
  'поле',
  'дверь',
  'огонь',
  'правда',
  'голова',
  'дорога',
  'имя',
  'тело',
];

/// One verb's units, as the promotion cascade would have left them.
class _Verb {
  const _Verb(this.lemmaId, this.unitIds);

  final String lemmaId;
  final List<String> unitIds;
}

/// The smallest set of rows a schedulable learning unit needs.
///
/// Everything lands in `review` state with identical stability and last-review
/// time, so the queue's retrievability ordering ties and the tie-break falls to
/// `unitId` — which is what makes the served order in these tests predictable
/// without pinning the scheduler's arithmetic.
class _Deck {
  _Deck(this.db);

  final AppDatabase db;

  /// `unitId -> the lemma behind it`, for the sibling-gap assertion.
  final Map<String, String> siblingKeys = {};

  /// `reps` every unit starts with.
  ///
  /// A unit in `review` state that had never been scheduled would be an
  /// impossible row, so the fixture seeds one — and every assertion about what
  /// a SESSION wrote has to count from here rather than from zero.
  static const initialReps = 1;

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

    await _unit(
      id: id,
      kind: UnitKind.sense,
      senseId: Value(senseId),
      lemmaId: lemma,
    );
    return id;
  }

  /// A verb with its six presente forms, exactly as promotion creates them.
  Future<_Verb> verb({
    required String infinitive,
    bool withSenseUnit = true,
  }) async {
    final lemmaId = await lemma(word: infinitive, pos: 'verb');
    final unitIds = <String>[];

    if (withSenseUnit) {
      unitIds.add(
        await senseUnit(
          id: '$infinitive-sense',
          word: infinitive,
          gloss: 'говорить',
          lemmaId: lemmaId,
        ),
      );
    }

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

      final unitId = '$infinitive-$i';
      await _unit(
        id: unitId,
        kind: UnitKind.conjugationForm,
        conjugationFormId: Value(formId),
        lemmaId: lemmaId,
      );
      unitIds.add(unitId);
    }

    return _Verb(lemmaId, unitIds);
  }

  Future<void> _unit({
    required String id,
    required UnitKind kind,
    required String lemmaId,
    Value<String?> senseId = const Value.absent(),
    Value<String?> conjugationFormId = const Value.absent(),
  }) async {
    await db
        .into(db.learningUnits)
        .insert(
          LearningUnitsCompanion.insert(
            id: id,
            kind: kind,
            senseId: senseId,
            conjugationFormId: conjugationFormId,
            status: UnitStatus.active,
            fsrsState: const Value(FsrsState.review),
            fsrsStability: const Value(12),
            fsrsDifficulty: const Value(5),
            fsrsStep: const Value(null),
            reps: const Value(1),
            lastReviewedAt: Value(_reviewed.millisecondsSinceEpoch),
            dueAt: Value(_due.millisecondsSinceEpoch),
            createdAt: 0,
            updatedAt: 0,
          ),
        );
    siblingKeys[id] = lemmaId;
  }

  Future<LearningUnit> read(String id) =>
      (db.select(db.learningUnits)..where((u) => u.id.equals(id))).getSingle();
}

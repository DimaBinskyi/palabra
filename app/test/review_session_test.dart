import 'dart:math' show Random;

import 'package:drift/drift.dart' show OrderingTerm, Value;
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
import 'package:palabra/src/features/review/review_home_screen.dart'
    show yearAgoWord;
import 'package:palabra/src/features/review/review_session_controller.dart';

/// The session loop, held to the three promises that make it safe to abandon.
///
/// Every answer commits immediately, a FORCED retry never schedules, and a unit
/// the engine cannot ask about is never graded. The rules about when a card
/// comes back are the interesting part: they are the one place where the
/// session decides to write less — or more — than the queue handed it, and
/// getting them wrong either corrupts the only review history this user will
/// ever have or ends the session with cards it has just made due.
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
    bool practice = false,
    int seed = 5,
  }) async {
    final controller = await ReviewSessionController.start(
      deps: ReviewSessionDeps(
        review: repo,
        dictionary: dictionary,
        vocabulary: VocabularyRepository(db, clock: clock),
      ),
      only: only,
      practice: practice,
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

  group('practice — the same words again', () {
    /// The day's real session, played to the end. Every practice test needs one
    /// first: practice draws from what today ALREADY asked.
    Future<void> playToday() async {
      final controller = await startSession();
      await playOut(controller);
    }

    test('is empty until the day has asked something', () async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      expect(await repo.queue.practiceEntries(), isEmpty);

      final overview = await repo.overview();
      expect(overview.practiceSize, 0, reason: '«Ещё раз» would be a dead end');
    });

    test('offers exactly the words today asked, once each', () async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.senseUnit(id: 'u2', word: 'perro', gloss: 'собака');
      // Failed, so it was asked TWICE today — once off the queue and once as the
      // `again` requeue. It is still one word to practise.
      await deck.senseUnit(id: 'u3', word: 'libro', gloss: 'книга');

      final today = await startSession();
      await playOut(today, correct: (index) => index != 0);

      final entries = await repo.queue.practiceEntries();
      expect(entries.map((entry) => entry.unitId).toSet(), {'u1', 'u2', 'u3'});
      expect(entries, hasLength(3), reason: 'a requeued word is one card');
      expect((await repo.overview()).practiceSize, 3);
    });

    test('a suspended word drops out of the offer', () async {
      // The reason `practiceSize` is a real query rather than «did anything
      // happen today»: this would otherwise open an empty session.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await playToday();

      await (db.update(
        db.learningUnits,
      )..where((u) => u.id.equals('u1'))).write(
        const LearningUnitsCompanion(status: Value(UnitStatus.suspended)),
      );

      expect(await repo.queue.practiceEntries(), isEmpty);
      expect((await repo.overview()).practiceSize, 0);
    });

    test('WRITES NO SCHEDULE — the whole safety property', () async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.senseUnit(id: 'u2', word: 'perro', gloss: 'собака');
      await playToday();

      final before = await db.select(db.learningUnits).get();
      final scheduledBefore = await _scheduledLogs(db);

      final practice = await startSession(practice: true);
      expect(practice.practice, isTrue);
      await playOut(practice, correct: (index) => index.isEven);

      // Not one column of FSRS state moved: not `due_at`, not `stability`, not
      // `difficulty`, not `reps`, not `lapses`. Practising a word can therefore
      // neither bring it forward nor push it away.
      final after = await db.select(db.learningUnits).get();
      expect(after, before);

      // And no new SCHEDULED log, so `reps`, `introducedToday` and the day's
      // stats — all of which count exactly those rows — are untouched too.
      expect(await _scheduledLogs(db), scheduledBefore);
    });

    test('every answer is still recorded as evidence', () async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await playToday();
      final loggedBefore = (await db.select(db.reviewLogs).get()).length;

      final practice = await startSession(practice: true);
      await playOut(practice);

      final logs = await db.select(db.reviewLogs).get();
      expect(logs.length, greaterThan(loggedBefore));
      // Evidence, not a review: the discriminator is `new_stability`, which is
      // the same predicate `reps` counts.
      for (final log in logs.skip(loggedBefore)) {
        expect(log.newStability, isNull);
        expect(log.scheduledDays, isNull);
      }
    });

    test('the summary reports a run, not a review', () async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.senseUnit(id: 'u2', word: 'perro', gloss: 'собака');
      await playToday();

      final practice = await startSession(practice: true);
      await playOut(practice);
      final summary = practice.summary;

      expect(summary.isPractice, isTrue);
      expect(summary.practiced, greaterThan(0));
      // `reviewed` reconciles with the scheduled rows, and practice wrote none.
      expect(summary.reviewed, 0);
      expect(summary.solid, 0);
      // But the run still happened, so the summary must not read as empty.
      expect(summary.isEmpty, isFalse);
    });

    test('a failed word still comes back inside the run', () async {
      // The point of drilling is to end a word on something you get right, so
      // the `again` requeue has to survive the switch to unscheduled writes —
      // and it used to be gated on the write being `scheduled`.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.senseUnit(id: 'u2', word: 'perro', gloss: 'собака');
      await playToday();

      final practice = await startSession(practice: true);
      final served = await playOut(practice, correct: (index) => index != 0);

      expect(
        served.length,
        greaterThan(2),
        reason: 'the failed word was never re-asked',
      );
      expect(served.where((id) => id == served.first), hasLength(2));
    });

    test('it ends — there are no step returns to admit', () async {
      // A practice answer returns no memory, so `_registerStepReturn` has
      // nothing to read and the run is exactly its cards plus one retry each.
      // `playOut`'s own guard would catch a loop; this states the bound.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом', fresh: true);
      await playToday();

      final practice = await startSession(practice: true);
      final served = await playOut(practice, correct: (index) => false);

      expect(served.length, lessThanOrEqualTo(2));
      expect(practice.phase, SessionPhase.finished);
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

        final retry = await answer(controller, correct: false);
        expect(retry!.result.write, ReviewWrite.logged);
        expect(retry.result.grade, ReviewGrade.again);

        // `reps` counts only scheduled reviews, so the forced retest neither
        // bumps it nor lets FSRS rate the same recall twice.
        expect((await deck.read(failed)).reps, _Deck.initialReps + 1);
        expect(
          await (db.select(
            db.reviewLogs,
          )..where((l) => l.learningUnitId.equals(failed))).get(),
          hasLength(2),
        );

        // A second failure earns no second FORCED retry — but the unit is now
        // in `relearning` on a ten-minute step, so its OWN schedule brings it
        // back exactly once more, and that exposure schedules. Anything else
        // would end the session with the card still due.
        final served = await playOut(controller);
        expect(served.where((id) => id == failed), hasLength(1));

        final logs =
            await (db.select(db.reviewLogs)
                  ..where((l) => l.learningUnitId.equals(failed))
                  ..orderBy([(l) => OrderingTerm.asc(l.reviewedAt)]))
                .get();
        expect(logs, hasLength(3));
        expect(logs.where((l) => l.newStability == null), hasLength(1));
        expect(
          logs.last.newStability,
          isNotNull,
          reason: 'the step return is a review, not a retry: it must schedule',
        );
        expect((await deck.read(failed)).reps, _Deck.initialReps + 2);
        expect(await repo.queue.build(), isEmpty);
      },
    );
  });

  group('the learning ladder', () {
    /// Six fresh words, which is what a first session actually holds.
    Future<List<String>> sixFresh() async {
      final ids = <String>[];
      for (var i = 0; i < 6; i++) {
        ids.add(
          await deck.senseUnit(
            id: 'f$i',
            word: _fillerWords[i],
            gloss: _fillerGlosses[i],
            fresh: true,
          ),
        );
      }
      return ids;
    }

    test('a session finishes the steps it started, and «Сегодня» agrees', () async {
      // THE DEFECT: the queue is a snapshot, but the schedule the session
      // writes is not. Learning steps are 1 and 10 minutes and the queue looks
      // 20 minutes ahead, so a unit answered Good at step 0 is due again — by
      // the queue's own predicate — before the user has put the phone down.
      // Without the step return the session ends, shows a summary, and
      // «Сегодня» offers the same six cards one tap later.
      final ids = await sixFresh();
      final controller = await session();

      final served = await playOut(controller);

      expect(served.toSet(), ids.toSet());
      for (final id in ids) {
        expect(
          served.where((unitId) => unitId == id),
          hasLength(2),
          reason: '$id never came back for its ten-minute step',
        );
      }

      // The summary is not contradicted: nothing this session asked about is
      // still sitting on the tab it came from.
      expect(await repo.queue.build(), isEmpty);
      for (final id in ids) {
        final unit = await deck.read(id);
        expect(
          unit.fsrsState,
          FsrsState.review,
          reason: '$id did not graduate',
        );
        // A step return is a genuine second review, so it schedules — and
        // `reps` counts it, which is the only thing that moves the unit out of
        // the queue's twenty-minute window.
        expect(unit.reps, 2, reason: id);
      }
      expect(controller.summary.reviewed, ids.length * 2);
      expect(controller.summary.remainingDue, 0);
    });

    test('a card that graduates by day is never brought back', () async {
      // The other side of the rule, and the reason it is not "re-ask
      // everything": a `review` unit is due by DAY, so its next exposure
      // belongs to another morning even though it was answered seconds ago.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.senseUnit(id: 'u2', word: 'perro', gloss: 'собака');
      final controller = await session();

      final served = await playOut(controller);

      expect(served, hasLength(2));
      expect(await repo.queue.build(), isEmpty);
    });

    test('a unit that keeps failing is capped, not looped', () async {
      // A failed card regenerates a one-minute step every single time, so the
      // return has to be capped or the session cannot end. Past the cap the
      // unit stays due and tomorrow deals with it — which is honest for a word
      // the user has just failed four times running.
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом', fresh: true);
      final controller = await session();

      final served = await playOut(controller, correct: (_) => false);

      // One first exposure, one forced retry, two step returns — spelled out
      // rather than derived from the constants, so that changing a cap has to
      // be a decision somebody takes here too.
      expect(served, ['u1', 'u1', 'u1', 'u1']);
      expect(ReviewSessionController.maxStepReturns, 2);

      final logs = await db.select(db.reviewLogs).get();
      expect(logs, hasLength(4));
      // The forced retry is evidence; both step returns schedule.
      expect(logs.where((l) => l.newStability == null), hasLength(1));
      expect(logs.where((l) => l.newStability != null), hasLength(3));
      expect((await deck.read('u1')).reps, 3);

      // Still due, and left that way deliberately rather than chased.
      expect(await repo.queue.build(), hasLength(1));
    });
  });

  group('sibling spacing', () {
    test('a verb brings ONE card to an ordinary session, not its paradigm', () async {
      // This used to assert the opposite: seven cards for one verb — the sense
      // plus six presente forms — spaced at least three apart so that `hablo`
      // did not give `hablas` away. Both halves are gone. `ReviewQueue` filters
      // conjugation units out of every ordinary session, so a verb contributes
      // exactly its meaning and the spacing rule has nothing to space here.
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

      expect(served.where(verb.unitIds.contains), hasLength(1));
      // And the guarantee still holds over what IS served — a lemma with several
      // senses is still several cards, which is what the rule now protects.
      _expectSiblingGap(served, deck.siblingKeys, minGap: 3);
    });
  });

  group('a pinned mode', () {
    test('a pinned mode reports what it skipped', () async {
      // Was a `conjugationDrill`-only session. That mode is gone from the
      // selector: conjugation units never reach an ordinary session, so pinning
      // it could only ever produce an empty screen. `cloze` carries the same
      // property this test is really about — a mode that cannot ask about every
      // unit must SAY so rather than grade what it skipped.
      await deck.senseUnit(
        id: 'withExample',
        word: 'casa',
        gloss: 'дом',
        example: 'Vivo en una casa blanca.',
      );
      for (var i = 0; i < 4; i++) {
        await deck.senseUnit(
          id: 'w$i',
          word: _fillerWords[i],
          gloss: _fillerGlosses[i],
        );
      }

      final controller = await startSession(only: ExerciseType.cloze);
      final served = await playOut(controller);

      expect(served.toSet(), {'withExample'});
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

  group('«год назад»', () {
    /// A day inside the anniversary window: the line looks three days back and
    /// four forward around this date one year ago.
    final lastYear = DateTime(2025, 8, 14);

    Future<({String word, String? lemmaId})?> line() =>
        yearAgoWord(db: db, review: repo, clock: clock);

    test('a bulk import never claims the user caught the word', () async {
      // The seed importer stamps every row it creates `lesson` with ONE
      // `capturedAt`, so an unfiltered window picks an imported word — and the
      // same one for every word in the import. «Вы поймали» is a claim about
      // the user, and it has to be true.
      await deck.senseUnit(id: 'u1', word: 'madrugada', gloss: 'рассвет');
      await deck.source(unitId: 'u1', capturedAt: lastYear);

      await deck.senseUnit(id: 'u2', word: 'casa', gloss: 'дом');
      await deck.source(
        unitId: 'u2',
        // NEWER than the real capture, which is what makes the unfiltered
        // query prefer it.
        capturedAt: lastYear.add(const Duration(days: 1)),
        kind: SourceKind.lesson,
      );

      expect((await line())?.word, 'madrugada');
    });

    test('an import on its own says nothing at all', () async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.source(
        unitId: 'u1',
        capturedAt: lastYear,
        kind: SourceKind.lesson,
      );

      expect(await line(), isNull);
    });

    test('a word that cannot be rendered does not blank the line', () async {
      // `loadCandidates` hydrates only what is in «Словарь», so the newest
      // capture in the window can be un-promoted, suspended or deleted and
      // resolve to nothing. Stopping at it would lose a line there IS something
      // true to say on.
      await deck.senseUnit(id: 'u1', word: 'madrugada', gloss: 'рассвет');
      await deck.source(unitId: 'u1', capturedAt: lastYear);

      await deck.senseUnit(
        id: 'u2',
        word: 'casa',
        gloss: 'дом',
        status: UnitStatus.inbox,
      );
      await deck.source(
        unitId: 'u2',
        capturedAt: lastYear.add(const Duration(days: 1)),
      );

      final found = await line();
      expect(found?.word, 'madrugada');
      expect(found?.lemmaId, isNotNull, reason: 'the line has to be tappable');
    });

    test('nothing in the window says nothing', () async {
      await deck.senseUnit(id: 'u1', word: 'casa', gloss: 'дом');
      await deck.source(
        unitId: 'u1',
        capturedAt: lastYear.subtract(const Duration(days: 30)),
      );

      expect(await line(), isNull);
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

      // The distinction actually bites: some answers were FORCED retries,
      // which are evidence rather than schedules and are deliberately absent
      // from every count above.
      expect(logs.length, greaterThan(scheduled.length));
      // And some were step returns, which are genuine second reviews of a unit
      // whose relearning step landed inside the session — so `reviewed` counts
      // rows, not units, and there are more of them than there are words.
      expect(summary.reviewed, greaterThan(words.length));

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
/// The `review_logs` rows that actually scheduled something.
///
/// `new_stability IS NOT NULL` is the app's one discriminator between a review
/// and a piece of evidence — the same predicate `LearningUnits.reps` counts — so
/// asserting on this set is asserting that FSRS did or did not run.
Future<List<ReviewLog>> _scheduledLogs(AppDatabase db) =>
    (db.select(db.reviewLogs)
          ..where((log) => log.newStability.isNotNull())
          ..orderBy([(log) => OrderingTerm.asc(log.id)]))
        .get();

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

  /// [fresh] builds a unit that has never been reviewed — the state every
  /// promoted word starts in, and the only one whose next step is measured in
  /// minutes rather than days.
  ///
  /// [status] follows the seed importer: an Inbox row carries NO schedule,
  /// which is what makes it invisible to the queue and to `loadCandidates`.
  Future<String> senseUnit({
    required String id,
    required String word,
    required String gloss,
    String? lemmaId,
    String pos = 'noun',
    bool fresh = false,
    UnitStatus status = UnitStatus.active,
    String? example,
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

    // The only thing that makes `cloze` eligible: a real sentence containing the
    // target. Without one the mode has nothing to blank out.
    if (example != null) {
      await db
          .into(db.exampleSentences)
          .insert(
            ExampleSentencesCompanion.insert(
              id: 'example-${_seq++}',
              senseId: senseId,
              sentence: example,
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
      lemmaId: lemma,
      fresh: fresh,
      status: status,
    );
    return id;
  }

  /// Where and when the word was met. [kind] is the whole point of the fixture:
  /// a bulk import stamps `lesson`, a user stamps `manual`.
  Future<void> source({
    required String unitId,
    required DateTime capturedAt,
    SourceKind kind = SourceKind.manual,
  }) => db
      .into(db.sources)
      .insert(
        SourcesCompanion.insert(
          id: 'source-${_seq++}',
          learningUnitId: unitId,
          kind: kind,
          capturedAt: capturedAt.millisecondsSinceEpoch,
          createdAt: 0,
          updatedAt: 0,
        ),
      );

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
    bool fresh = false,
    UnitStatus status = UnitStatus.active,
  }) async {
    await db
        .into(db.learningUnits)
        .insert(
          LearningUnitsCompanion.insert(
            id: id,
            kind: kind,
            senseId: senseId,
            conjugationFormId: conjugationFormId,
            status: status,
            // `fresh <=> never reviewed <=> reps == 0` — `FsrsMemory` asserts
            // all three together, because a row with two of them has had its
            // state written by something other than the single write path.
            fsrsState: Value(fresh ? FsrsState.fresh : FsrsState.review),
            fsrsStability: Value(fresh ? 0 : 12),
            fsrsDifficulty: Value(fresh ? 0 : 5),
            fsrsStep: const Value(null),
            reps: Value(fresh ? 0 : initialReps),
            lastReviewedAt: fresh
                ? const Value(null)
                : Value(_reviewed.millisecondsSinceEpoch),
            dueAt: status == UnitStatus.inbox
                ? const Value(null)
                : Value(_due.millisecondsSinceEpoch),
            createdAt: 0,
            updatedAt: 0,
          ),
        );
    siblingKeys[id] = lemmaId;
  }

  Future<LearningUnit> read(String id) =>
      (db.select(db.learningUnits)..where((u) => u.id.equals(id))).getSingle();
}

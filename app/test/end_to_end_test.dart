import 'dart:io';
import 'dart:math' as math;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/backup/archive_service.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/review_queue.dart';
import 'package:palabra/src/data/seed/seed_importer.dart';
import 'package:palabra/src/domain/review/exercise.dart';
import 'package:palabra/src/domain/review/exercise_selector.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/review/review_session_controller.dart';
import 'package:palabra/src/features/review/review_session_scope.dart';
import 'package:palabra/src/features/shell/home_shell.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:path/path.dart' as p;

/// The product, end to end, against the REAL shipped bundle.
///
/// Everything else in this suite tests one seam. This file tests the claim: a
/// word goes in, gets decided about, comes back at the right time, and survives
/// the phone. If this file passes and everything else fails, the product works;
/// if this file fails, nothing else matters.
///
/// Two walks, because they answer different questions.
///
/// **The narrative** (`test`) drives the service graph directly and follows one
/// import of the first 500 textbook ranks all the way to a restored backup. It
/// is the only place the pacing arithmetic is checked against the numbers the
/// SHIPPED bundle really produces rather than against the numbers a plan
/// document quoted — see [_seedSliceLemmas] and [_seedSliceForms], both
/// re-derived here.
///
/// **The screens** (`testWidgets`) drive the real widgets: type a word, tap a
/// meaning, swipe it into the Словарь, start a session, answer the card, and
/// find it scheduled. Nothing is called directly that a finger could not reach.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The backup round trip has the live in-memory database and the restored file
  // database open at once. They are different databases, so drift's shared-
  // executor warning does not apply.
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late Directory scratch;
  late PalabraServices services;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-e2e');
    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      tts: TtsService(engine: _SilentEngine(), androidProbe: true),
      // The PURE importer, not `SeedImportRunner`. The runner's whole job is the
      // `computeWithDatabase` hop, which cannot serialise an in-memory database
      // — so the runner is the one thing in the loop that no test can drive, and
      // it is deliberately thin enough that reading it is the coverage.
      importSeed:
          ({
            required int fromRankExclusive,
            required int toRankInclusive,
            SeedImportProgress? onProgress,
          }) => SeedImporter(dictionary, clock: clock).import(
            db,
            fromRankExclusive: fromRankExclusive,
            toRankInclusive: toRankInclusive,
            onProgress: onProgress,
          ),
    );
  });

  tearDown(() {
    // The database is deliberately NOT closed here. `db.close()` waits on
    // futures whose continuations were scheduled inside `testWidgets`'s fake
    // async zone, and nothing drains that zone again after the body returns.
    scratch.deleteSync(recursive: true);
  });

  Future<List<ReviewLog>> logs() => db.select(db.reviewLogs).get();

  Future<List<LearningUnit>> units() => db.select(db.learningUnits).get();

  // -------------------------------------------------------------------------
  // The narrative
  // -------------------------------------------------------------------------

  test('import 500 → promote → review → back up → restore', () async {
    // --- 1. Onboarding imports the first 500 textbook ranks. ----------------

    final imported = await services.importSeed(
      fromRankExclusive: 0,
      toRankInclusive: 500,
    );

    // The full 500: `ai_fill_v3.tsv` filled the four lemmas (`pareja`,
    // `estilo`, `tenis`, `soltero`) that bundle v2 shipped with no usable
    // gloss and would have skipped rather than imported as words the app can
    // never ask a question about.
    expect(imported.lemmasImported, _seedSliceLemmas);
    expect(imported.unitsCreated, _seedSliceLemmas);
    expect(imported.highWaterRank, 500);
    // Reference forms only, and now the WHOLE paradigm of each verb — 25 tenses.
    // Not one of them is a card: units are created lazily, the first time a form
    // is practised, which is what keeps the Инбокс a queue of decisions rather
    // than 14168 rows of `hablo`/`hablas`/`habla`.
    expect(imported.conjugationFormsCopied, _seedSliceForms);
    expect(await units(), hasLength(_seedSliceLemmas));

    // The import sets this inside its own transaction, which is what turns a
    // finished import into the shell with nothing in between knowing about
    // navigation.
    expect((await services.settings.read()).onboardingSeen, isTrue);

    // --- 2. The Инбокс holds all of them, in textbook-frequency order. ------

    final inboxIds = await services.triage.inboxIds();
    expect(inboxIds, hasLength(_seedSliceLemmas));

    // Every imported row carries ONE identical `createdAt`, so the default sort
    // (newest first, frequency as tie-break) degenerates to pure frequency
    // inside the seed — with no extra column and no "is this mine" flag. A
    // per-row `DateTime.now()` would have scrambled 500 words into insertion
    // order, which is nobody's order.
    final head = await services.triage.hydrate(inboxIds.take(5).toList());
    expect(
      [for (final entry in head) entry.headword],
      ['ir', 'tener', 'hacer', 'gustar', 'mucho'],
    );
    expect(
      <int>{for (final entry in head) entry.createdAt},
      hasLength(1),
      reason: 'the seed shares one timestamp, and the Инбокс order depends on it',
    );

    // --- 3. Bulk promotion, at ten new units a day. -------------------------

    final promotion = await services.promotion.promote(inboxIds);

    // Promotion creates NOTHING beyond the units it promotes. This used to be
    // the opposite assertion — correction A8 had the cascade turning 500 lemmas
    // into 1186 units, and the pacing arithmetic had to be quoted from that
    // larger number. The cascade is gone, so «500 words spread over 50 days» is
    // finally what actually happens.
    expect(promotion.createdUnitIds, isEmpty);
    expect(await units(), hasLength(_seedSliceLemmas));

    const perDay = ReviewQueue.defaultDailyNewUnitLimit;
    expect(perDay, 10);
    final firstDay = _dayOffset(clock, promotion.firstDueAt!);
    final lastDay = _dayOffset(clock, promotion.lastDueAt!);
    expect(firstDay, 0, reason: 'the first ten are due today');
    expect(
      lastDay,
      (_seedSliceLemmas / perDay).ceil() - 1,
      reason:
          'one day per ten units — this is the number the confirm sheet quotes, '
          'and it has to be the true one',
    );

    // Reservation now levels exactly, because the thing that used to unbalance
    // it is gone: a conjugation form was due `max(reserved slot, parent + 1
    // day)`, so a form whose parent sat on the last day of its own slot slid
    // onto the next one and a handful of days held eleven or twelve reserved
    // units. Nothing slides any more. The promise «по 10 в день» was safe even
    // then, because the QUEUE and not the reservation is the closed loop — it
    // admits at most `dailyNewUnitLimit - introducedToday` fresh units per review
    // day — and it stays safe now.
    final byDay = <int, int>{};
    for (final unit in await units()) {
      byDay.update(
        _dayOffset(clock, unit.dueAt!),
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    expect(byDay[0], perDay);
    expect(
      byDay.values,
      everyElement(lessThanOrEqualTo(perDay + _cascadeSlack)),
      reason:
          'a day carrying more than a verb\'s worth of overspill means the '
          'reservation stopped being a reservation',
    );
    // Nothing is stranded past the plan either: the arithmetic the confirm
    // sheet quotes has to describe every unit, not most of them.
    expect(byDay.keys.reduce(math.max), lastDay);

    // --- 4. Today's queue is exactly the day's budget. ----------------------

    final queue = await services.review.queue.build();
    expect(queue, hasLength(perDay));
    expect(
      queue.map((entry) => entry.isFresh),
      everyElement(isTrue),
      reason: 'nothing has been reviewed yet, so every card is a first meeting',
    );

    // --- 5. Answering them, and answering what the ladder asks back. --------

    final session = await ReviewSessionController.start(
      deps: ReviewSessionDeps(
        review: services.review,
        dictionary: services.dictionary,
        vocabulary: services.vocabulary,
      ),
      seed: 11,
    );
    addTearDown(session.dispose);

    // The first card is answered WRONG on purpose: the requeue is the one place
    // where the session decides to write less than it could, and it is the rule
    // that most easily corrupts the only review history this user will ever
    // have.
    final failedUnit = session.current!.unitId;
    final failedType = session.current!.type;

    final served = <String>[];
    final types = <String, List<ExerciseType>>{};
    var guard = 0;
    while (session.phase != SessionPhase.finished && guard < 100) {
      final exercise = session.current!;
      served.add(exercise.unitId);
      (types[exercise.unitId] ??= []).add(exercise.type);

      session.promptReady();
      clock.advance(const Duration(seconds: 3));
      await _answer(session, correct: guard != 0);
      if (session.phase == SessionPhase.feedback) session.next();
      guard++;
    }
    expect(session.phase, SessionPhase.finished, reason: 'the session stalled');

    // Twenty-two exposures of ten units, every one of them derivable, because
    // A SESSION IS NOT A SNAPSHOT OF A QUEUE.
    //
    // `PalabraScheduler.learningSteps` are 1 and 10 minutes and `learnAhead` is
    // 20, so a unit answered here is due again — by the QUEUE'S OWN predicate —
    // while the user is still in the session that answered it. A session that
    // ignored that would end, show a summary, and be contradicted by «Сегодня»
    // one tap later with the same ten cards. So:
    //
    //   10  first meetings;
    // +  1  forced retry, for the card answered wrong;
    // +  9  step returns, one per card answered Good: `fresh` + Good lands on
    //       step 1 (10 minutes), and Good at the last step graduates the card,
    //       so a single return finishes an ordinary word;
    // +  2  step returns for the failed one: `Again` put it back on step 0
    //       (1 minute), so it has both rungs left to walk — which is exactly
    //       the pair `maxStepReturns` allows, and the cap is what makes this
    //       arithmetic terminate at all;
    // = 22.
    const forcedRetries = 1;
    const stepReturns = perDay + 1;
    expect(served, hasLength(perDay + forcedRetries + stepReturns));
    expect(served.toSet(), hasLength(perDay));

    // THE DEFECT THIS NOW GUARDS, stated per unit: a word whose learning step
    // lands inside the session IS asked again before the summary, rather than
    // left due behind a screen that claims to be finished. Four exposures for
    // the one that was failed, two for every other, and nothing unbounded.
    expect(
      {for (final entry in types.entries) entry.key: entry.value.length},
      {
        for (final id in served.toSet())
          id: id == failedUnit ? 1 + forcedRetries + 2 : 1 + 1,
      },
    );

    // A booked return waits for the working queue to run dry, so every unit is
    // met once before any is asked a second time by its own schedule: the first
    // eleven exposures are the ten first meetings plus the retry, and the
    // eleven after them are the returns. Nothing is ever asked twice running,
    // which would be answered off the screen rather than out of memory.
    expect(served.take(perDay + forcedRetries).toSet(), hasLength(perDay));
    expect(served.skip(perDay + forcedRetries).toSet(), hasLength(perDay));
    for (var i = 1; i < served.length; i++) {
      expect(
        served[i],
        isNot(served[i - 1]),
        reason: 'the same card twice in a row is not a second recall',
      );
    }

    // The forced retry is the SECOND exposure of the failed unit — `requeueGap`
    // cards after the first — and pinned by position, not by `.last`: the two
    // step returns that follow it are fresh reviews, drawn by the selector with
    // no forced type at all.
    expect(
      types[failedUnit]![1],
      ExerciseSelector.easier(failedType),
      reason:
          'the retry has to be gentler than what beat the user — the point of '
          'the second exposure is to end the card on something they got right',
    );

    final written = await logs();
    expect(written, hasLength(perDay + forcedRetries + stepReturns));
    final scheduled = written.where((log) => log.newStability != null).toList();
    final evidence = written.where((log) => log.newStability == null).toList();
    // The two kinds of second look, and only one of them is a review.
    //
    // A FORCED RETRY re-asks a recall FSRS has already rated. Rating it again
    // four cards later corrupts `elapsed_days` and inflates stability for a
    // word the user just failed, so it writes a log with `new_stability` null:
    // evidence about what the user did, scheduling nothing.
    //
    // A STEP RETURN is not a retry of an answer at all. The scheduler itself
    // put the card one or ten minutes out, and when that lands inside the
    // session, answering it is a genuine second review — it MUST schedule, or
    // the unit stays due and the session ends while «Сегодня» still holds every
    // card it has just asked.
    //
    // So exactly one row is evidence, and every other exposure carries a
    // `new_stability`.
    expect(evidence, hasLength(1));
    expect(evidence.single.learningUnitId, failedUnit);
    expect(scheduled, hasLength(perDay + stepReturns));

    // Ten units moved, and only those ten.
    final answeredAtMs = clock.nowMs();
    final reviewed = [
      for (final unit in await units())
        if (unit.reps > 0) unit,
    ];
    expect(reviewed, hasLength(perDay));
    for (final unit in reviewed) {
      // `reps` counts SCHEDULED reviews only (correction A6): the first meeting
      // plus one per step return. The forced retry is still absent from it —
      // evidence is not a rep — which is why the failed unit reads 3 for its
      // four exposures.
      expect(unit.reps, unit.id == failedUnit ? 3 : 2, reason: unit.id);
      // Every one of the ten walked the [1m, 10m] ladder to its end INSIDE the
      // session, which is what makes the summary a true statement: nothing was
      // left standing on a one-minute step for «Сегодня» to hand straight back.
      expect(unit.fsrsState, FsrsState.review, reason: unit.id);
      expect(unit.lastReviewedAt, isNotNull);
      expect(unit.dueAt, greaterThan(answeredAtMs));
    }
    expect(
      reviewed.fold(0, (total, unit) => total + unit.reps),
      scheduled.length,
      reason: 'a scheduled row and a rep are the same event, counted twice',
    );
    expect(
      reviewed.firstWhere((unit) => unit.id == failedUnit).lapses,
      0,
      reason: 'a first-ever exposure cannot be a lapse — there was no memory yet',
    );

    // --- 6. The summary is a statement, and it reconciles. ------------------

    final summary = session.summary;
    // ROWS, not units: a unit whose step fell inside the session was genuinely
    // reviewed twice and is counted twice here, exactly as `reps` counts it.
    // The forced retry is the one exposure deliberately missing from this
    // number, on the same predicate the database uses.
    expect(summary.reviewed, scheduled.length);
    expect(summary.solid + summary.shaky + summary.forgotten, summary.reviewed);
    expect(summary.forgotten, 1);
    expect(summary.remainingDue, 0);
    expect(
      summary.toRevisit.map((unit) => unit.unitId),
      contains(failedUnit),
    );

    // --- 7. Tomorrow is another ten, and not one more. ----------------------

    // The closed loop from correction A7, in the only place it can be observed:
    // a skipped or a heavy day must not pile fresh units onto the next one.
    clock.advance(const Duration(days: 1));
    final tomorrow = await services.review.queue.build();
    expect(
      tomorrow.where((entry) => entry.isFresh),
      hasLength(perDay),
      reason: 'the queue caps introductions per review day, not per promotion',
    );
    // Exactly ONE of yesterday's ten comes back, and it is the one that was
    // failed. The other nine finished their ladder in the session and left it
    // with a two-day interval, so they are due the day AFTER tomorrow — the
    // half-open day window in `PalabraScheduler.dayDueBoundMs` is what stops
    // them surfacing a day early, forever. The failed one graduated on a
    // stability under half a day, which the scheduler floors at one.
    expect(
      [for (final entry in tomorrow.where((e) => !e.isFresh)) entry.unitId],
      [failedUnit],
      reason:
          'the word the user got wrong is the one that comes back tomorrow; '
          'the ones they finished were finished',
    );
    expect(
      tomorrow.length,
      lessThanOrEqualTo(
        ReviewQueue.defaultDailyReviewLimit + perDay,
      ),
      reason: 'a session is ~50 cards at the very most, by construction',
    );

    // --- 8. The archive survives the phone. ---------------------------------

    // A service with test-owned directories: the real one resolves its staging
    // and safety paths through `path_provider`, which has no implementation in
    // a widget test. Everything else — `VACUUM INTO`, the manifest, the
    // pre-import copy, the atomic replace — is the shipping code.
    final restoredPath = p.join(scratch.path, 'palabra.sqlite');
    final archive = ArchiveService(
      database: db,
      databasePath: restoredPath,
      clock: clock,
      sharer: const _NoSharer(),
      stagingDirectory: () async => Directory(p.join(scratch.path, 'staging')),
      safetyDirectory: () async =>
          Directory(p.join(scratch.path, 'safety'))..createSync(recursive: true),
    );

    final export = await archive.export();
    expect(export.file.existsSync(), isTrue);
    expect(export.manifest.unitCount, _seedSliceLemmas);
    expect(export.manifest.schemaVersion, db.schemaVersion);

    // Import CLOSES the live database and replaces the file behind it, so
    // nothing above may run after this line — which is exactly the contract the
    // backup screen has to honour by rebuilding the whole service graph.
    final report = await archive.import(export.file);
    expect(report.safetyCopy.existsSync(), isTrue);
    expect(report.migratedFrom, isNull);

    final restored = AppDatabase(
      executor: NativeDatabase(File(restoredPath)),
    );
    addTearDown(restored.close);

    // The whole state, not just the words: the review history is the only
    // record from which FSRS could ever be re-optimised for this user, and a
    // backup that loses it silently loses the thing that cannot be rebuilt.
    expect(
      await restored.select(restored.learningUnits).get(),
      hasLength(_seedSliceLemmas),
    );
    // The reference paradigms travel too, and they are the bulk of the archive:
    // 14168 rows nothing schedules.
    expect(
      await restored.select(restored.conjugationForms).get(),
      hasLength(_seedSliceForms),
    );
    expect(
      await restored.select(restored.reviewLogs).get(),
      hasLength(perDay + forcedRetries + stepReturns),
    );
    final restoredReviewed = [
      for (final unit in await restored.select(restored.learningUnits).get())
        if (unit.reps > 0) unit,
    ];
    expect(restoredReviewed, hasLength(perDay));
    expect(
      restoredReviewed.map((unit) => unit.dueAt),
      everyElement(greaterThan(answeredAtMs)),
      reason: 'the schedule came back, not just the words',
    );
    expect(
      (await restored.select(restored.appSettings).getSingle()).onboardingSeen,
      isTrue,
    );
  }, timeout: const Timeout(Duration(minutes: 3)));

  // -------------------------------------------------------------------------
  // The same loop, through the screens
  // -------------------------------------------------------------------------

  testWidgets('catch a word, decide about it, meet it again, see it settle', (
    tester,
  ) async {
    Future<void> settle({int frames = 12}) async {
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(
      AppScope(
        services: services,
        child: MaterialApp(
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: PalabraTheme.light,
          home: const HomeShell(),
        ),
      ),
    );
    await settle();

    // --- Catch it. ----------------------------------------------------------

    // `casa` is rank 6 in the shipped bundle and has exactly one sense, so the
    // whole decision is one tap — which is the two-second benchmark the product
    // is built around.
    await tester.enterText(find.byType(TextField).first, 'casa');
    await settle(frames: 4);
    expect(find.text(l10n.captureChooseSense), findsOneWidget);

    await tester.tap(find.text('дом'));
    await settle();

    final captured = await units();
    expect(captured, hasLength(1));
    // Capture is not promotion. Nothing enters the rotation until the user says
    // so, which is the whole reason the Инбокс exists.
    expect(captured.single.status, UnitStatus.inbox);

    // --- Decide about it. ---------------------------------------------------

    await tester.tap(find.text(l10n.tabInbox));
    await settle();
    expect(find.text(l10n.inboxHeader(1)), findsOneWidget);

    // A right swipe is «В словарь» — the real gesture, not a call into the
    // promotion service.
    await tester.drag(find.text('casa'), const Offset(600, 0));
    await settle();

    final promoted = (await units()).single;
    expect(promoted.status, UnitStatus.active);
    expect(promoted.fsrsState, FsrsState.fresh);
    expect(promoted.dueAt, isNotNull);

    // --- Meet it again. -----------------------------------------------------

    await tester.tap(find.text(l10n.tabReview));
    await settle();
    expect(find.text(l10n.reviewDueLine(1)), findsOneWidget);

    await tester.tap(find.text(l10n.actionStart));
    await settle();
    // The session is pushed on the ROOT navigator: a review with a visible tab
    // bar is an invitation to abandon it halfway.
    expect(find.byType(NavigationBar), findsNothing);

    // Whatever the session decided to ask. Pinning a type here would test the
    // mode selector instead of the loop: `casa` ships with a bundled example
    // sentence, so the default mix can legitimately serve a cloze, and a test
    // that only knows how to tap a gloss would then be measuring the draw.
    final controller = tester
        .widget<ReviewSessionScope>(find.byType(ReviewSessionScope))
        .notifier!;
    final exercise = controller.current!;

    // Three seconds of thinking. Under 350ms the answer would be a mis-tap and
    // would write nothing at all — which is correct behaviour and the wrong
    // test.
    clock.advance(const Duration(seconds: 3));
    if (exercise.input == ExerciseInput.choice) {
      final correct = exercise.options.firstWhere(
        (option) => option.key == exercise.correctKey,
      );
      // `.last`: the options are painted below the prompt, and on a ru→es card
      // the prompt is a gloss that could read the same as an option.
      await tester.tap(find.text(correct.text).last);
    } else {
      await tester.enterText(
        find.byType(TextField),
        exercise.accepted!.primary,
      );
      await settle(frames: 4);
      await tester.tap(find.text(l10n.reviewCheck));
    }
    await settle();

    // --- See it settle. -----------------------------------------------------

    final log = (await logs()).single;
    expect(log.learningUnitId, promoted.id);
    expect(log.exerciseType, exercise.type);
    expect(log.isCorrect, isTrue);
    expect(log.grade, ReviewGrade.good);
    expect(log.newStability, isNotNull);

    final scheduled = (await units()).single;
    expect(scheduled.reps, 1);
    expect(scheduled.lastReviewedAt, clock.nowMs());
    expect(scheduled.dueAt, greaterThan(clock.nowMs()));

    // A first `good` puts the card on the minute-scale STEP LADDER, and a
    // learning card is due by exact instant — deliberately not day-snapped.
    // That is what makes a "10 minute" step actually mean ten minutes inside a
    // three-to-eight-minute session. Day snapping is the other predicate, and
    // it applies from the graduation onward; `palabra_scheduler_test` owns it.
    expect(scheduled.fsrsState, FsrsState.learning);
    expect(scheduled.fsrsStep, isNotNull);
    expect(
      scheduled.dueAt! - clock.nowMs(),
      lessThan(const Duration(days: 1).inMilliseconds),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  // -------------------------------------------------------------------------
  // The release gate
  // -------------------------------------------------------------------------

  test('every mechanical guard is still in the suite', () {
    // `flutter test` is the gate, and this is the one thing `flutter test`
    // cannot check about itself: that nothing was REMOVED. Each of these five
    // guards protects a claim that has no other enforcement — no network calls,
    // no raw styles in a feature file, no hard delete, no untested migration,
    // no drifting FSRS — and each one is a file somebody under deadline could
    // delete to make a build go green. A suite that quietly got smaller looks
    // exactly like a suite that passed.
    for (final guard in const {
      'test/no_network_test.dart': 'the app makes no network calls',
      'test/design_system_test.dart': 'tokens live in theme/, not in screens',
      'test/soft_delete_test.dart': 'nothing is ever hard-deleted',
      'test/migration_test.dart': 'v1 -> v2 is tested against a real database',
      'test/srs/fsrs_conformance_test.dart': 'the vendored FSRS still conforms',
    }.entries) {
      final file = File(guard.key);
      expect(file.existsSync(), isTrue, reason: '${guard.key}: ${guard.value}');
      expect(
        file.readAsStringSync(),
        contains('void main('),
        reason: '${guard.key} is present but no longer runs anything',
      );
    }
  });
}

/// Lemmas the `(0, 500]` seed slice really imports, from the shipped bundle.
///
/// The full 500, in bundle v3: `pareja`, `estilo`, `tenis` and `soltero` used
/// to be four fewer, among the 121 senses that shipped with a literally empty
/// gloss in bundle v2 (each is its lemma's only sense) — `ai_fill_v3.tsv`
/// filled all four, so nothing in this range is skipped as unaskable anymore.
const _seedSliceLemmas = 500;

/// Reference conjugation rows those lemmas carry: 116 verbs, whole paradigms.
///
/// Read off the shipped bundle rather than multiplied out — the paradigm is
/// complete per verb but its SIZE is per verb, since a weather verb has 8 slots
/// where a regular verb has 123.
///
/// **None of these becomes a unit.** They are reference data for the word card;
/// a form gets a learning unit only when it is first practised in the
/// conjugation mode, which is why the introduction budget below pays for the
/// 500 meanings and nothing else.
const _seedSliceForms = 14168;

/// Units one verb's cascade may push past its reserved day.
///
/// Six presente forms share one due date, so a verb whose forms land on the
/// boundary of a full day moves at most that many units onto the next one.
const _cascadeSlack = 6;

/// Whole days between `now` and [dueAtMs], on the review-day grid.
int _dayOffset(Clock clock, int dueAtMs) {
  final from = DateTime.fromMillisecondsSinceEpoch(clock.nowMs(), isUtc: true);
  final to = DateTime.fromMillisecondsSinceEpoch(dueAtMs, isUtc: true);
  return DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
}

/// Answers the question on screen the way a finger would.
Future<void> _answer(
  ReviewSessionController session, {
  required bool correct,
}) async {
  final exercise = session.current!;
  if (exercise.input == ExerciseInput.choice) {
    final key = correct
        ? exercise.correctKey!
        : exercise.options
              .map((option) => option.key)
              .firstWhere((key) => key != exercise.correctKey);
    await session.submitChoice(key);
    return;
  }
  // `zzzqqq` is six characters, so it clears the typo tier's minimum length,
  // and it is not a word in the bundle, so no tolerance tier can rescue it.
  await session.submitTyped(correct ? exercise.accepted!.primary : 'zzzqqq');
}

/// A share sheet that is never opened.
class _NoSharer extends ArchiveSharer {
  const _NoSharer();

  @override
  Future<bool> share(File archive) async => true;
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

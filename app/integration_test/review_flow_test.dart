/// The review loop, driven the way a person drives it: real taps, real
/// keyboard, real database, on a real device.
///
/// Every other test of this feature mounts a screen or calls the pure function
/// underneath a button. That is how a green suite shipped a session whose
/// «Проверить» sits under the software keyboard, a Russian prompt that says
/// «noun · f», and a mode selector that promises cards and then reports «На
/// сегодня всё». Each test below drives the product from the first-run gate,
/// CREATES the words it needs through the real capture and promotion services
/// rather than hoping the device already has some, and fails — never skips —
/// when a precondition is missing.
///
///     flutter test integration_test/review_flow_test.dart -d <device-id>
library;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart' show FsrsState;
import 'package:palabra/src/features/inbox/inbox_row.dart';
import 'package:palabra/src/features/review/review_session_controller.dart';
import 'package:palabra/src/features/review/review_session_scope.dart';
import 'package:palabra/src/platform/answer_sounds.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Pumps in bounded steps rather than settling.
  ///
  /// `pumpAndSettle` never returns while the capture field's caret is blinking,
  /// and the capture field is one tab away from every screen here.
  Future<void> settle(WidgetTester tester, {int frames = 20}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  PalabraServices servicesOf(WidgetTester tester) =>
      AppScope.of(tester.element(find.byType(Navigator).first));

  List<String> textsOf(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(find.byType(Text)))
      if (text.data != null) text.data!,
  ];

  /// The running session, read off the widget tree.
  ///
  /// Used to learn WHICH option is the right one, so the test can tap the
  /// correct answer through the real UI instead of guessing and turning every
  /// assertion into a coin flip.
  ReviewSessionController sessionOf(WidgetTester tester) {
    final scope = find.byType(ReviewSessionScope);
    expect(scope, findsWidgets, reason: 'no review session is running');
    return tester.widget<ReviewSessionScope>(scope.first).notifier!;
  }

  /// Boots the app and leaves it in the shell, through the real first-run gate.
  Future<PalabraServices> boot(WidgetTester tester) async {
    await tester.pumpWidget(const PalabraApp());
    await settle(tester, frames: 40);

    final ownWords = find.text('Начну со своих слов');
    if (ownWords.evaluate().isNotEmpty) {
      await tester.tap(ownWords.first, warnIfMissed: false);
      await settle(tester, frames: 30);
    }
    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason: 'the first-run gate never opened the shell',
    );
    return servicesOf(tester);
  }

  /// Puts the device at the start of a review day with nothing due on it.
  ///
  /// Each case here creates the words it needs, and that was not enough: "due"
  /// and "already introduced today" are properties of the DEVICE, not of one
  /// case. Run in file order against one install, the earlier cases left ~60
  /// promoted words due and ~15 answers in `review_logs`, so the queue served
  /// somebody else's words («Ввод» asked about `ir` in the case that needs
  /// `café`), the day's introduction budget was half spent before the case that
  /// counts on it, and `statsForToday().reviewed` opened at 16 where a case
  /// asserted 1. All three failed — on a suite whose whole point is that it
  /// creates its preconditions instead of hoping for them.
  ///
  /// A week out AND already LEARNED, which is what this used to get wrong.
  ///
  /// Pushing a fresh unit's `due_at` into next week does not take it out of
  /// today's session and must not: that column is a queue POSITION, and
  /// `ReviewQueue.freshAhead` pulls the head of the introduction queue forward
  /// whenever the day's introduction budget is unspent. Parking alone therefore
  /// left every earlier case's words in the session — «Ввод» asked about
  /// `comer` in the case that needs `café`. A `review`-state unit is due BY DAY,
  /// so next week means next week for it, and that is the only shape of row
  /// that is honestly not part of today.
  Future<void> emptyTheDay(PalabraServices services) async {
    final db = services.db;
    final now = services.clock.nowMs();
    final week = now + const Duration(days: 7).inMilliseconds;

    await (db.update(db.learningUnits)..where((u) => u.dueAt.isNotNull()))
        .write(
          LearningUnitsCompanion(
            fsrsState: const Value(FsrsState.review),
            fsrsStability: const Value(20),
            fsrsDifficulty: const Value(5),
            reps: const Value(1),
            lastReviewedAt: Value(now),
            dueAt: Value(week),
          ),
        );
    // The introduction budget and every «сегодня» number are derived from this
    // table, so a day with no answers in it is the only way to start one.
    await db.delete(db.reviewLogs).go();
  }

  /// Brings [ids] back to the top of the queue, whatever state they are in.
  ///
  /// A session SETTLES the words it asked about — that is what it is for — so a
  /// case that runs two sessions has to put its own words back before the second
  /// one, exactly as it put them there before the first. Inheriting them from
  /// the previous session is what left «Сегодня» empty, and an empty «Сегодня»
  /// draws no mode chips at all, so the second half of such a case was tapping a
  /// widget that was not on the screen.
  Future<void> makeDue(PalabraServices services, List<String> ids) async {
    final db = services.db;
    final now = services.clock.nowMs();
    for (final id in ids) {
      await (db.update(db.learningUnits)..where((u) => u.id.equals(id))).write(
        LearningUnitsCompanion(dueAt: Value(now - 60000)),
      );
    }
  }

  /// Captures [words] from the bundle, promotes them and makes them due NOW.
  ///
  /// The precondition is CREATED rather than hoped for. Forcing `due_at` is the
  /// same write the introduction scheduler makes for the first day's slice, and
  /// it is what keeps these tests independent of how many words the previous
  /// test in this run already introduced today.
  Future<List<String>> promoteDue(
    PalabraServices services,
    List<String> words, {
    bool withConjugations = false,
  }) async {
    // Everything else on the device stops being due first. See [emptyTheDay]:
    // without it these cases only pass in the position they were written in.
    await emptyTheDay(services);

    // The pace the introduction budget runs at, raised so a probe of six words
    // is never held back by what an earlier test in the same run introduced.
    await services.settings.setDailyNewUnitLimit(50);

    final ids = <String>[];
    for (final word in words) {
      final enrichment = await services.enrichment.lookup(
        word,
        lang: 'es',
        glossLang: 'ru',
      );
      expect(enrichment, isNotNull, reason: 'the bundle has no «$word»');
      final result = await services.capture.captureSense(
        enrichment: enrichment!,
        sense: enrichment.senses.first,
      );
      ids.add(result.learningUnitId);
    }
    await services.promotion.promote(ids, withConjugations: withConjugations);
    await makeDue(services, ids);
    return ids;
  }

  Future<void> openToday(WidgetTester tester) async {
    await tester.tap(find.text('Сегодня').first, warnIfMissed: false);
    await settle(tester, frames: 20);
  }

  /// Taps a tab on the `NavigationBar` itself.
  ///
  /// Not `find.text('Инбокс').first`: «Инбокс» is also the heading of the screen
  /// behind that tab, so a bare text finder taps a title and the case passes
  /// while the tab bar is broken.
  Future<void> openTab(WidgetTester tester, String label) async {
    final tab = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    );
    expect(tab, findsOneWidget, reason: 'no «$label» tab on the tab bar');
    await tester.tap(tab, warnIfMissed: false);
    await settle(tester, frames: 25);
  }

  /// Puts the device back to a FIRST MORNING: no archive, no history, and the
  /// product's own default pace.
  ///
  /// The two cases below are about what the first promotions of a fresh install
  /// are offered, and neither can be shown on a device already carrying another
  /// case's sixty promoted words — the introduction queue is laid out from a
  /// live count of what is already waiting, so the state of the device IS the
  /// input. The alternative was `markTestSkipped`, which is how this suite
  /// stayed green while the first morning of the product served two cards.
  ///
  /// Child-first, because these tables really do have foreign keys, and the
  /// settings row is UPDATED rather than deleted: `SettingsRepository` treats it
  /// as a singleton that always exists.
  Future<void> firstMorning(PalabraServices services) async {
    for (final table in const [
      'review_logs',
      'sources',
      'learning_units',
      'example_sentences',
      'senses',
      'conjugation_forms',
      'phrases',
      'lemmas',
      'dismissed_lemmas',
    ]) {
      await services.db.customStatement('DELETE FROM $table');
    }
    await services.settings.setSeedImportedRank(0);
    await services.settings.setDailyNewUnitLimit(10);
    await services.settings.setDailyReviewLimit(40);
    await services.settings.setReviewExerciseType(null);
  }

  /// Swipes [count] rows out of the Инбокс and into «Словарь», ONE AT A TIME.
  ///
  /// The product's real promotion gesture, and the one that reproduces the
  /// defect: each swipe is its own promotion, and a verb's swipe reserves seven
  /// introduction slots for a sense plus six presente forms it then defers to
  /// tomorrow. Returns the words that left, in the order they left.
  Future<List<String>> promoteBySwipe(WidgetTester tester, int count) async {
    final promoted = <String>[];
    for (var i = 0; i < count; i++) {
      final rows = find.byType(InboxRow);
      expect(
        rows,
        findsWidgets,
        reason: 'the Инбокс ran out of rows after ${promoted.length} swipes',
      );
      promoted.add(tester.widget<InboxRow>(rows.first).entry.headword);
      await tester.drag(rows.first, const Offset(600, 0));
      await settle(tester, frames: 24);
    }
    return promoted;
  }

  /// Pins a mode chip and starts the session behind «Начать».
  Future<void> startSession(WidgetTester tester, String mode) async {
    await openToday(tester);
    await tester.tap(find.text(mode).first, warnIfMissed: false);
    await settle(tester, frames: 20);
    expect(
      find.text('Начать'),
      findsOneWidget,
      reason: 'nothing was offered on «Сегодня» after promoting due words',
    );
    await tester.tap(find.text('Начать').first, warnIfMissed: false);
    await settle(tester, frames: 30);
  }

  /// Answers the card on screen correctly, through the real widgets.
  Future<void> answerCorrectly(WidgetTester tester) async {
    final exercise = sessionOf(tester).current!;
    if (exercise.options.isNotEmpty) {
      final correct = exercise.options.firstWhere(
        (option) => option.key == exercise.correctKey,
      );
      await tester.tap(find.text(correct.text).last, warnIfMissed: false);
    } else {
      await tester.enterText(
        find.byType(TextField).first,
        exercise.accepted!.primary,
      );
      await settle(tester, frames: 4);
      await tester.tap(find.text('Проверить').first, warnIfMissed: false);
    }
    await settle(tester, frames: 12);
  }

  /// Plays the session behind «Начать» to its summary, answering correctly.
  ///
  /// Returns the Spanish headwords it was asked about, so a case can claim the
  /// words it promoted are the words it was shown. Bounded, because a card
  /// answered right at step 0 legitimately returns inside the same session.
  Future<List<String>> playToSummary(WidgetTester tester) async {
    final asked = <String>[];
    for (var card = 0; card < 90; card++) {
      if (find.text('Итог подхода').evaluate().isNotEmpty) break;
      if (find.text('Дальше').evaluate().isNotEmpty) {
        await tester.tap(find.text('Дальше').first, warnIfMissed: false);
        await settle(tester, frames: 10);
        continue;
      }
      expect(
        find.byType(ReviewSessionScope),
        findsWidgets,
        reason: 'the session route disappeared without a summary',
      );
      if (sessionOf(tester).current == null) {
        await settle(tester, frames: 10);
        continue;
      }
      final candidate = sessionOf(tester).currentCandidate;
      final word = candidate?.targetSurface;
      if (word != null) asked.add(word);
      // Waits first, and that is not politeness: an answer under
      // `misTapFloorMs` is deliberately not a review at all, so a loop that
      // tapped instantly would grade nothing and never reach the summary.
      await settle(tester, frames: 10);
      await answerCorrectly(tester);
    }
    expect(
      find.text('Итог подхода'),
      findsOneWidget,
      reason: 'answering every card correctly never reached the summary',
    );
    await tester.tap(find.text('Готово').first, warnIfMissed: false);
    await settle(tester, frames: 40);
    return asked;
  }

  /// A small phone with the software keyboard over the bottom third.
  ///
  /// 740pt rather than the 667pt of an actual iPhone SE for one reason, and the
  /// reason is somebody else's file: the capture tab, which the shell keeps
  /// alive behind the session route, overflows its own `Column` by 48px once
  /// the viewport drops below ~720pt with the keyboard up, and a framework
  /// layout exception fails whichever test happens to be running. That defect
  /// is in `capture_screen.dart` and is reported separately. Measured at both
  /// heights, the review card itself behaves the same: this test is about the
  /// review loop, so it runs at the tallest height that keeps the capture tab
  /// out of it.
  const keyboardHeight = 336.0;
  const screenHeight = 740.0;

  void smallScreen(WidgetTester tester) {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(750, screenHeight * 2);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  void raiseKeyboard(WidgetTester tester) {
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight * 2);
    addTearDown(tester.view.resetViewInsets);
  }

  testWidgets('the platform can actually play both answer sounds', (
    tester,
  ) async {
    // ONLY A DEVICE CAN ANSWER THIS. The widget tests assert that the screen
    // asks for the right sound; they cannot assert that the asset ships, that
    // `lookupKey(forAsset:)` resolves it inside the built bundle, or that the
    // platform will register and play it. Every one of those failures is
    // silent — and silence is exactly what a working app on a muted phone
    // sounds like, so nobody would notice for months.
    //
    // The raw channel, not `AnswerSounds.play`: that swallows failures by
    // design, because a feedback panel must not be taken down by a speaker.
    await boot(tester);

    for (final sound in AnswerSound.values) {
      await expectLater(
        AnswerSounds.channel.invokeMethod<void>('play', sound.name),
        completes,
        reason: 'the host refused to play ${sound.name}',
      );
      // Long enough for the ~250ms clip, so the two do not overlap and a
      // failure names one sound rather than "audio".
      await settle(tester, frames: 10);
    }
  });

  testWidgets('a typed answer can be given with the keyboard up', (
    tester,
  ) async {
    smallScreen(tester);
    final services = await boot(tester);
    await promoteDue(services, ['casa', 'libro', 'agua']);

    await startSession(tester, 'Ввод');
    final field = find.byType(TextField);
    expect(
      field,
      findsOneWidget,
      reason: '«Ввод» served a card with nothing to type into',
    );

    // The user taps the field; the keyboard comes up over the bottom third.
    await tester.tap(field.first, warnIfMissed: false);
    await settle(tester, frames: 6);
    raiseKeyboard(tester);
    await settle(tester, frames: 20);

    const visibleBottom = screenHeight - keyboardHeight;
    for (final finder in <(String, Finder)>[
      ('поле ответа', field),
      ('ряд с ударениями', find.text('á')),
      ('«Проверить»', find.text('Проверить')),
    ]) {
      expect(
        finder.$2,
        findsWidgets,
        reason: '${finder.$1} is not on screen at all',
      );
      expect(
        tester.getRect(finder.$2.first).bottom,
        lessThanOrEqualTo(visibleBottom),
        reason:
            '${finder.$1} sits under the software keyboard — a typed card '
            'cannot be answered without first scrolling blind',
      );
    }

    // And it really can be answered from there.
    final answer = sessionOf(tester).current!.accepted!.primary;
    await tester.enterText(field.first, answer);
    await settle(tester, frames: 4);
    await tester.tap(find.text('Проверить').first, warnIfMissed: false);
    await settle(tester, frames: 15);
    expect(
      find.text('Дальше'),
      findsOneWidget,
      reason: 'the answer was never accepted',
    );
  });

  testWidgets('a prompt never shows a raw tag in a Russian sentence', (
    tester,
  ) async {
    final services = await boot(tester);
    final ids = await promoteDue(services, ['casa']);

    // A word the bundle does not know: `part_of_speech` is the literal
    // placeholder «unknown», which must never reach the screen.
    final manual = await services.capture.captureManual(
      word: 'chiringuito',
      gloss: 'пляжный бар',
      language: 'es',
    );
    await services.promotion.promote([manual.learningUnitId]);
    ids.add(manual.learningUnitId);

    for (final mode in ['Ввод', 'Узнавание']) {
      // Both words, due again, for EVERY mode. The first session settles them —
      // correctly — and «Сегодня» then has nothing to offer, so it draws no mode
      // chips and the second pass had nothing to tap.
      await makeDue(services, ids);
      await startSession(tester, mode);
      final seen = <String>[];
      for (var card = 0; card < 6; card++) {
        if (find.text('Итог подхода').evaluate().isNotEmpty) break;
        seen.addAll(textsOf(tester));
        if (find.text('Дальше').evaluate().isNotEmpty) {
          await tester.tap(find.text('Дальше').first, warnIfMissed: false);
          await settle(tester, frames: 10);
          continue;
        }
        await answerCorrectly(tester);
      }
      expect(seen, isNotEmpty, reason: '«$mode» asked nothing at all');

      for (final line in seen) {
        expect(
          line,
          isNot(contains('unknown')),
          reason: '«$mode» showed the internal placeholder «unknown»',
        );
        expect(
          RegExp(r'(^|·\s)[mfc](\s|$)').hasMatch(line),
          isFalse,
          reason:
              '«$mode» printed the raw gender letter in «$line» instead of the '
              'Russian the rest of the app uses',
        );
      }
      expect(
        seen.any((line) => line.contains('женский род')),
        isTrue,
        reason: '«$mode» never said the gender of «casa» in Russian',
      );

      // Back to «Сегодня» for the next mode.
      if (find.text('Готово').evaluate().isNotEmpty) {
        await tester.tap(find.text('Готово').first, warnIfMissed: false);
      } else if (find.byIcon(Icons.close).evaluate().isNotEmpty) {
        await tester.tap(find.byIcon(Icons.close).first, warnIfMissed: false);
      }
      await settle(tester, frames: 25);
    }
  });

  testWidgets('a mode with nothing to ask says so instead of «всё»', (
    tester,
  ) async {
    final services = await boot(tester);
    // Nouns only: there is not a single conjugation form to drill.
    await promoteDue(services, ['casa', 'libro']);

    await startSession(tester, 'Спряжения');
    expect(
      find.text('Итог подхода'),
      findsOneWidget,
      reason: 'a session with nothing to ask did not reach its summary',
    );
    expect(
      find.text('На сегодня всё.'),
      findsNothing,
      reason:
          'the summary claimed the day was done while «Сегодня» was still '
          'offering the same words in another mode',
    );
    expect(
      find.textContaining('режим'),
      findsWidgets,
      reason: 'the summary never explained that the MODE, not the day, was empty',
    );

    // «Сегодня» still has them, so the user can change mode and go on.
    await tester.tap(find.text('Готово').first, warnIfMissed: false);
    await settle(tester, frames: 30);
    expect(
      find.text('Начать'),
      findsOneWidget,
      reason: 'the words vanished from «Сегодня» after an empty drill',
    );
  });

  testWidgets('a session answered right ends, and «Сегодня» agrees', (
    tester,
  ) async {
    final services = await boot(tester);
    final ids = await promoteDue(services, [
      'casa',
      'libro',
      'agua',
      'niño',
      'verde',
    ]);

    await startSession(tester, 'Микс по умолчанию');
    var answered = 0;
    for (var step = 0; step < 60; step++) {
      if (find.text('Итог подхода').evaluate().isNotEmpty) break;
      if (find.text('Дальше').evaluate().isNotEmpty) {
        await tester.tap(find.text('Дальше').first, warnIfMissed: false);
        await settle(tester, frames: 10);
        continue;
      }
      await answerCorrectly(tester);
      answered++;
    }

    expect(
      find.text('Итог подхода'),
      findsOneWidget,
      reason: 'answering every card correctly never reached the summary',
    );
    expect(
      answered,
      greaterThanOrEqualTo(ids.length),
      reason: 'the session asked fewer cards than there were words',
    );
    expect(
      find.textContaining('Вы вернулись к'),
      findsWidgets,
      reason: 'the summary did not say what the session held',
    );

    await tester.tap(find.text('Готово').first, warnIfMissed: false);
    await settle(tester, frames: 40);

    // The whole point of the step returns: a finished session and «Сегодня»
    // must not disagree one tap later.
    expect(
      find.text('Начать'),
      findsNothing,
      reason: '«Сегодня» offered the cards the summary had just settled',
    );
    expect(
      find.textContaining('На сегодня всё'),
      findsWidgets,
      reason: '«Сегодня» said neither «всё» nor anything else after a session',
    );
  });

  testWidgets('a tap before anyone could have read the card is not a review', (
    tester,
  ) async {
    final services = await boot(tester);
    await promoteDue(services, ['casa', 'libro', 'agua']);
    await startSession(tester, 'Узнавание');

    // One honest answer first, so the second card arrives the way it does in a
    // session — the instant «Дальше» is tapped, with the stopwatch at zero.
    await answerCorrectly(tester);
    final before = await services.review.statsForToday();
    expect(
      before.reviewed,
      1,
      reason: 'the first answer was not recorded, so this test proves nothing',
    );

    await tester.tap(find.text('Дальше').first, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 16));

    final session = sessionOf(tester);
    final exercise = session.current!;
    final option = exercise.options.firstWhere(
      (o) => o.key == exercise.correctKey,
    );
    // A fat finger landing on the option a third of a second in. Nobody reads
    // four Russian glosses that fast, and counting it as a fast correct answer
    // would push the word weeks into the future.
    await tester.tap(find.text(option.text).last, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 16));
    await settle(tester, frames: 10);

    final after = await services.review.statsForToday();
    expect(
      after.reviewed,
      before.reviewed,
      reason: 'a sub-350ms tap was written to review_logs and scheduled',
    );
    expect(
      sessionOf(tester).phase,
      SessionPhase.question,
      reason:
          'a mis-tap showed a feedback panel — telling the user they were '
          'wrong about a card they never read',
    );
  });

  testWidgets('the seed import, promoted, gives a session that can be played', (
    tester,
  ) async {
    final services = await boot(tester);
    await emptyTheDay(services);
    // The product's own default pace, not the 50/day an earlier case in this
    // file raised it to. This case IS the first morning, the bulk sheet
    // initialises its slider from the live setting, and at 50/day the session it
    // produces is five times longer than the one a real first morning gets.
    await services.settings.setDailyNewUnitLimit(10);

    // The onboarding button's own call, on a slice small enough to run inside
    // a test: this is the path the reported «Сегодня says nothing is due»
    // walkthrough took, and it has to end in a playable session.
    await services.importSeed(fromRankExclusive: 0, toRankInclusive: 60);
    await settle(tester, frames: 20);

    await tester.tap(find.text('Инбокс').first, warnIfMissed: false);
    await settle(tester, frames: 30);
    expect(
      find.text('Разобрать всё'),
      findsOneWidget,
      reason: 'the imported seed never reached the Инбокс',
    );

    // «Разобрать всё» -> the bulk sheet -> «В словарь (N)» -> «Готово».
    await tester.tap(find.text('Разобрать всё').first, warnIfMissed: false);
    await settle(tester, frames: 30);
    final confirm = find.textContaining('В словарь');
    expect(confirm, findsWidgets, reason: 'the bulk sheet offered no promotion');
    await tester.tap(confirm.first, warnIfMissed: false);
    await settle(tester, frames: 120);
    expect(
      find.text('Готово'),
      findsWidgets,
      reason: 'the promotion never reported what it did',
    );
    await tester.tap(find.text('Готово').first, warnIfMissed: false);
    await settle(tester, frames: 30);

    await openToday(tester);
    expect(
      find.textContaining('ждут возвращения').evaluate().isNotEmpty ||
          find.textContaining('ждёт возвращения').evaluate().isNotEmpty,
      isTrue,
      reason:
          'nothing was due after importing and promoting the seed — the first '
          'morning of the product is empty',
    );
    expect(find.text('Начать'), findsOneWidget);

    await tester.tap(find.text('Начать').first, warnIfMissed: false);
    await settle(tester, frames: 30);

    var answered = 0;
    for (var step = 0; step < 80; step++) {
      if (find.text('Итог подхода').evaluate().isNotEmpty) break;
      if (find.text('Дальше').evaluate().isNotEmpty) {
        await tester.tap(find.text('Дальше').first, warnIfMissed: false);
        await settle(tester, frames: 8);
        continue;
      }
      await answerCorrectly(tester);
      answered++;
    }
    expect(
      answered,
      greaterThanOrEqualTo(10),
      reason: 'the first session out of the seed served fewer than ten cards',
    );
    expect(
      find.text('Итог подхода'),
      findsOneWidget,
      reason: 'the seed session never finished',
    );
  });

  testWidgets('a missing accent is forgiven and explained', (tester) async {
    final services = await boot(tester);
    await promoteDue(services, ['café']);

    await startSession(tester, 'Ввод');
    final exercise = sessionOf(tester).current!;
    final answer = exercise.accepted!.primary;
    expect(
      answer,
      contains('é'),
      reason: 'this test needs a word whose answer carries an accent',
    );

    await tester.enterText(
      find.byType(TextField).first,
      answer.replaceAll('é', 'e'),
    );
    await settle(tester, frames: 4);
    await tester.tap(find.text('Проверить').first, warnIfMissed: false);
    await settle(tester, frames: 15);

    expect(
      find.text('почти — не хватает ударения'),
      findsOneWidget,
      reason: 'a tolerated miss did not say WHY it was graded the way it was',
    );
  });

  testWidgets('every word promoted this morning is offered this morning', (
    tester,
  ) async {
    final services = await boot(tester);
    await firstMorning(services);
    // Enough of the textbook slice to reach the Инбокс with real rows. The five
    // most frequent are ir, tener, hacer, gustar and mucho — four verbs, which
    // is what makes this the sequence that broke: every verb swipe reserves
    // seven introduction slots and then defers six of them to tomorrow, so the
    // day's budget of ten is spent laying out two cards.
    await services.importSeed(fromRankExclusive: 0, toRankInclusive: 30);
    await settle(tester, frames: 25);

    await openTab(tester, 'Инбокс');
    final promoted = await promoteBySwipe(tester, 5);
    expect(promoted, hasLength(5));

    await openToday(tester);
    final overview = await services.review.overview();
    expect(
      overview.freshDue,
      promoted.length,
      reason:
          'five words were swiped into «Словарь» ($promoted) with a limit of '
          'ten new units a day, and «Сегодня» offers ${overview.freshDue} of '
          'them — the rest were laid out on days the budget had already paid '
          'for. $overview',
    );
    expect(
      find.text('${promoted.length} слов ждут возвращения'),
      findsOneWidget,
      reason: '«Сегодня» does not say what the queue holds. On screen: '
          '${textsOf(tester).join(' | ')}',
    );

    // And it is really playable: every word that was swiped is asked about.
    await tester.tap(find.text('Начать').first, warnIfMissed: false);
    await settle(tester, frames: 30);
    final asked = await playToSummary(tester);
    for (final word in promoted) {
      expect(
        asked,
        contains(word),
        reason: '«$word» was swiped into «Словарь» this morning and the '
            'session never asked about it. Asked: $asked',
      );
    }

    // A verb met minutes ago must NOT have its six presente forms served in the
    // same day — that is a spelling drill, not a memory one, and it is the one
    // rule the deferred introduction slots exist to keep.
    final after = await services.review.overview();
    expect(
      after.freshDue,
      0,
      reason: 'the forms of a verb introduced minutes ago were offered the '
          'same day — $after',
    );
    expect(
      find.textContaining('На сегодня всё'),
      findsWidgets,
      reason: 'the morning is done and «Сегодня» does not say so. On screen: '
          '${textsOf(tester).join(' | ')}',
    );
  });

  testWidgets('a word promoted after a session is reachable the same day', (
    tester,
  ) async {
    final services = await boot(tester);
    await firstMorning(services);
    await services.importSeed(fromRankExclusive: 0, toRankInclusive: 30);
    await settle(tester, frames: 25);

    await openTab(tester, 'Инбокс');
    await promoteBySwipe(tester, 3);
    await openToday(tester);
    expect(
      find.text('Начать'),
      findsOneWidget,
      reason: 'three swiped words gave «Сегодня» nothing to start',
    );
    await tester.tap(find.text('Начать').first, warnIfMissed: false);
    await settle(tester, frames: 30);
    await playToSummary(tester);

    // The exact complaint: the morning's session is done, three more words are
    // put into «Словарь», and the day's introduction budget is nowhere near
    // spent — so «Сегодня» must have something to say about them.
    await openTab(tester, 'Инбокс');
    final later = await promoteBySwipe(tester, 3);
    await openToday(tester);

    final overview = await services.review.overview();
    expect(
      overview.remainingNewToday,
      greaterThanOrEqualTo(later.length),
      reason: 'this case only means anything while the day still has room for '
          'new words — $overview',
    );
    expect(
      overview.freshDue,
      later.length,
      reason: '$later were promoted after the session, the day still had '
          '${overview.remainingNewToday} new words in it, and «Сегодня» offers '
          '${overview.freshDue}. $overview',
    );
    expect(
      find.text('Начать'),
      findsOneWidget,
      reason: '«Сегодня» offers no way to reach the words just promoted '
          '($later). On screen: ${textsOf(tester).join(' | ')}',
    );
    expect(
      find.textContaining('На сегодня всё'),
      findsNothing,
      reason: '«Сегодня» said the day was done about words promoted a moment '
          'ago. On screen: ${textsOf(tester).join(' | ')}',
    );
  });
}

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
import 'package:palabra/src/features/review/review_session_controller.dart';
import 'package:palabra/src/features/review/review_session_scope.dart';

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
  /// A week out rather than null, and only for units that already carry a
  /// position: a fresh unit's `due_at` IS a queue position and moving it is what
  /// `IntroductionScheduler.rebalance` does for real, and a unit still waiting
  /// in the Инбокс has no position to move.
  Future<void> emptyTheDay(PalabraServices services) async {
    final db = services.db;
    final week =
        services.clock.nowMs() + const Duration(days: 7).inMilliseconds;

    await (db.update(db.learningUnits)..where((u) => u.dueAt.isNotNull()))
        .write(LearningUnitsCompanion(dueAt: Value(week)));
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
}

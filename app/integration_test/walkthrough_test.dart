import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/diagnostics/error_log.dart';
import 'package:palabra/src/domain/level/cefr_level.dart';
import 'package:palabra/src/features/inbox/inbox_row.dart';
import 'package:palabra/src/features/review/review_session_controller.dart';
import 'package:palabra/src/features/review/review_session_scope.dart';
import 'package:palabra/src/features/vocabulary/word_card_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';

/// The whole product in one file, walked the way its owner walks it: install,
/// answer the first question, fill the Инбокс from a CEFR level, triage it,
/// and get to a finished review session.
///
/// Every other file in `integration_test/` drives ONE area deeply. This one owns
/// the seams between them, which is where the app was actually unusable: the
/// first walkthrough imported five hundred words, could not find anything on the
/// Инбокс that said what to do with them, promoted nothing, and then reported
/// that «Сегодня» had nothing due — three areas, each of which passed its own
/// tests. The case marked `_theChain` below is the one that closes that loop:
/// after real swipes on real rows, «Сегодня» must offer a session, and that
/// session must be playable to its summary.
///
///     flutter test integration_test/walkthrough_test.dart -d <device-id>
///
/// **Nothing here skips itself.** The previous version of this file guarded
/// nine of its ten cases with `markTestSkipped` — «still on first run», «nothing
/// to triage on this device», «nothing is due on this device» — which is exactly
/// how a suite stays green while the product does not work: the state the test
/// hoped for was the state the bug prevented. Every precondition below is
/// CREATED instead. `reinstall` puts the database back to how it leaves a fresh
/// install, so the first case really does walk a first run, on any device, in
/// any order, twice in a row.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late AppLocalizations l10n;

  /// Every error the app swallowed while we drove it.
  ///
  /// `main()` never runs under `integration_test`, so the app's own log is not
  /// installed and every failure a screen catches and reports to it — a badge
  /// stream, a side query on «Сегодня», a hydration — would vanish. Installed
  /// here so the last case can hold the whole walk to "nothing failed
  /// silently".
  final errors = ErrorLog();

  setUpAll(() async {
    errors.install();
    await errors.clear();
  });

  /// Pumps in bounded steps rather than settling.
  ///
  /// `pumpAndSettle` never returns while the capture field's caret is blinking,
  /// and the capture field is the launch screen.
  Future<void> settle(WidgetTester tester, {int frames = 30}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  PalabraServices servicesOf(WidgetTester tester) =>
      AppScope.of(tester.element(find.byType(Navigator).first));

  /// Every string currently on screen, for assertions about what a person sees.
  List<String> texts(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(find.byType(Text)))
      if (text.data != null) text.data!,
  ];

  String screen(WidgetTester tester) => texts(tester).join(' | ');

  /// The software keyboard's height in logical pixels, as the OS reports it.
  double keyboardHeight(WidgetTester tester) =>
      tester.view.viewInsets.bottom / tester.view.devicePixelRatio;

  /// Boots the real app and reads the localisations off the live tree.
  ///
  /// A key per call, because `PalabraApp` boots its service graph once per
  /// State: without one, a second `pumpWidget` reuses the old graph and nothing
  /// written to disk in between is read again.
  Future<void> pump(WidgetTester tester, {required String at}) async {
    await tester.pumpWidget(PalabraApp(key: ValueKey(at)));
    await settle(tester, frames: 40);
    expect(
      find.byType(Navigator),
      findsWidgets,
      reason: 'the app never built a screen at «$at»',
    );
    l10n = AppLocalizations.of(tester.element(find.byType(Navigator).first));
  }

  /// Puts the device back to how it comes out of the App Store.
  ///
  /// The alternative was `markTestSkipped('already past first run on this
  /// device')`, which meant the seed import — the one step that crashed on a
  /// real iPhone — was driven exactly once ever and skipped on every re-run.
  /// Deleting the rows costs a second and makes the first case below a real
  /// first run every time.
  ///
  /// Child-first, because these tables really do have foreign keys, and the
  /// settings row is UPDATED rather than deleted: `SettingsRepository` treats it
  /// as a singleton that always exists.
  Future<void> reinstall(WidgetTester tester) async {
    final services = servicesOf(tester);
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

    await services.settings.setDailyNewUnitLimit(10);
    await services.settings.setDailyReviewLimit(40);
    await services.settings.setReviewExerciseType(null);
    await services.settings.setOnboardingSeen(value: false);
    await settle(tester, frames: 10);
  }

  /// Taps a tab by its label on the `NavigationBar` itself.
  ///
  /// Not `find.text('Словарь').first`: «Словарь» is also the title of the screen
  /// behind that tab, and «Сегодня» is the title of another, so a bare text
  /// finder taps a heading and the test passes while the tab bar is broken.
  Future<void> tapTab(WidgetTester tester, String label) async {
    final tab = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    );
    expect(tab, findsOneWidget, reason: 'no «$label» tab on the tab bar');
    await tester.tap(tab, warnIfMissed: false);
    await settle(tester);
  }

  /// Hands the keyboard back the way iOS itself does, by dragging the page.
  ///
  /// Whenever the capture field holds focus the tab bar is laid out BEHIND the
  /// OS keyboard. A widget test taps straight through that; a person cannot, so
  /// nothing else in this file may tap a tab before this has run.
  ///
  /// It is a no-op on the launch frame now, and deliberately: the capture screen
  /// no longer takes focus on arrival, so the launch screen reaches every tab
  /// with no recovery gesture at all. The early return is what keeps this a
  /// statement about the keyboard rather than about when it happens to be up —
  /// the field still focuses on the way BACK into the tab, and after a save.
  Future<void> dismissKeyboard(WidgetTester tester) async {
    if (keyboardHeight(tester) == 0) return;
    // The body's own scroll view, NOT `find.byType(Scrollable).first`: the first
    // `Scrollable` on this screen is the one inside the capture field's
    // `EditableText`, and dragging that drags the caret and leaves the keyboard
    // exactly where it was.
    final page = find.byWidgetPredicate((widget) => widget is ScrollView);
    expect(
      page,
      findsWidgets,
      reason:
          'the capture screen has nothing to drag, so the keyboard that '
          'covers the tab bar can never be dismissed',
    );
    await tester.drag(page.first, const Offset(0, -160));
    await settle(tester, frames: 20);
  }

  /// The A1 checkbox on the levels gate, by the key the screen gives it.
  Finder levelCheckbox(String level) =>
      find.byKey(ValueKey('onboarding-level-$level'));

  /// Cold launch onto a shell that holds A1's words in the Инбокс.
  ///
  /// The precondition every case after the first two needs, CREATED rather than
  /// hoped for: through the real first-run gate when it is up, checking A1 and
  /// starting exactly the way a person would, and through the level import
  /// service directly when this file is being re-run against a device that is
  /// already past the gate.
  Future<void> bootWithLevel(WidgetTester tester, {required String at}) async {
    await pump(tester, at: at);

    if (find.text(l10n.onboardingTitle).evaluate().isNotEmpty) {
      final checkbox = levelCheckbox('A1');
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox, warnIfMissed: false);
      await settle(tester, frames: 4);
      final start = find.text(l10n.onboardingLevelsStart);
      await tester.ensureVisible(start);
      await tester.tap(start, warnIfMissed: false);
      // ~522 lemmas through a background isolate; give it real time.
      await settle(tester, frames: 300);
    }
    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason: 'the first-run gate never opened the shell at «$at»',
    );

    final services = servicesOf(tester);
    final counts = await services.triage.watchCounts().first;
    if (counts.total == 0) {
      // A device whose queue has already been emptied — by an earlier case here
      // or by a previous run. Top up with a level A1 has not already used up,
      // so there is always something to triage and the case that needs one
      // never has to shrug.
      await services.levelImport.importLevel('A2');
      await settle(tester, frames: 80);
    }
  }

  /// The number of cards «Сегодня» would serve right now, from the database.
  ///
  /// The oracle the rendered sentence is checked against, so the assertion is
  /// «the screen says what the queue holds» rather than «the screen says a
  /// number».
  Future<int> sessionSize(WidgetTester tester) async =>
      (await servicesOf(tester).review.overview()).sessionSize;

  /// The running session, read off the tree, so the RIGHT answer can be tapped.
  ///
  /// Guessing an option would make every assertion after it a coin flip; this is
  /// how the walk can claim it played a session correctly.
  ReviewSessionController sessionOf(WidgetTester tester) {
    final scope = find.byType(ReviewSessionScope);
    expect(scope, findsWidgets, reason: 'no review session is running');
    return tester.widget<ReviewSessionScope>(scope.first).notifier!;
  }

  /// Answers the card on screen correctly, through the real widgets.
  ///
  /// Waits first, and that is not politeness: an answer under
  /// `misTapFloorMs` (350ms) is deliberately not a review at all, so a test
  /// that tapped instantly would grade nothing and never end the session.
  Future<void> answerCorrectly(WidgetTester tester) async {
    await settle(tester, frames: 6);

    final exercise = sessionOf(tester).current!;
    if (exercise.options.isNotEmpty) {
      final correct = exercise.options.firstWhere(
        (option) => option.key == exercise.correctKey,
      );
      final option = find.text(correct.text);
      expect(
        option,
        findsWidgets,
        reason: 'the correct answer «${correct.text}» is not on screen',
      );
      await tester.tap(option.last, warnIfMissed: false);
    } else {
      await tester.enterText(
        find.byType(TextField).first,
        exercise.accepted!.primary,
      );
      await settle(tester, frames: 4);
      await tester.tap(find.text(l10n.reviewCheck).first, warnIfMissed: false);
    }
    await settle(tester, frames: 10);
  }

  /// Swipes [count] rows out of the Инбокс and into «Словарь», one at a time.
  ///
  /// The product's real promotion gesture, on real rows. Returns the words that
  /// left, so a later case can look for them where they landed.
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
      await settle(tester, frames: 12);
    }
    return promoted;
  }

  // --- the walk ---------------------------------------------------------------

  testWidgets('a clean install asks one question and offers own words or a '
      'level', (tester) async {
    await pump(tester, at: 'cold');

    if (find.byType(NavigationBar).evaluate().isNotEmpty) {
      // This device has been walked before. Rather than skip the first run —
      // which is what let the level import go untested on every re-run — put
      // the database back and boot again.
      await reinstall(tester);
      await pump(tester, at: 'after reinstall');
    }

    expect(tester.takeException(), isNull, reason: 'boot threw');
    expect(
      find.text(l10n.onboardingTitle),
      findsOneWidget,
      reason:
          'a clean install did not show the first-run question. On screen: '
          '${screen(tester)}',
    );

    expect(
      find.text(l10n.onboardingSeedNone),
      findsOneWidget,
      reason: 'the own-words path is missing from the gate',
    );
    for (final level in cefrLevels) {
      expect(
        levelCheckbox(level),
        findsOneWidget,
        reason: '$level has no checkbox on the gate',
      );
    }
    expect(
      find.text(l10n.onboardingLevelsStart),
      findsOneWidget,
      reason: 'the levels path offers no way to start',
    );
  });

  testWidgets('checking A1 imports it and opens the shell', (tester) async {
    await pump(tester, at: 'gate');
    if (find.byType(NavigationBar).evaluate().isNotEmpty) {
      await reinstall(tester);
      await pump(tester, at: 'gate after reinstall');
    }

    final checkbox = levelCheckbox('A1');
    expect(checkbox, findsOneWidget, reason: 'A1 is not on the gate');
    await tester.ensureVisible(checkbox);
    await tester.tap(checkbox, warnIfMissed: false);
    await settle(tester, frames: 4);
    final start = find.text(l10n.onboardingLevelsStart);
    expect(
      tester
          .widget<OutlinedButton>(
            find.ancestor(of: start, matching: find.byType(OutlinedButton)),
          )
          .onPressed,
      isNotNull,
      reason: 'checking A1 did not enable the start button',
    );
    await tester.ensureVisible(start);
    await tester.tap(start, warnIfMissed: false);

    // The step that crashed a physical iPhone with «Illegal argument in isolate
    // message: object is unsendable» while every unit test passed. Driven
    // through the button, on the device, every run.
    var reportedProgress = false;
    for (var frame = 0; frame < 300; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(LinearProgressIndicator).evaluate().isNotEmpty) {
        reportedProgress = true;
      }
      if (find.byType(NavigationBar).evaluate().isNotEmpty) break;
    }

    expect(tester.takeException(), isNull, reason: 'the level import threw');
    expect(
      reportedProgress,
      isTrue,
      reason: 'the import never said it was working',
    );
    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason:
          'the import finished but the gate never opened the shell. '
          'On screen: ${screen(tester)}',
    );

    final counts = await servicesOf(tester).triage.watchCounts().first;
    final a1 = servicesOf(tester).dictionary.levelCounts['A1'] ?? 0;
    expect(a1, greaterThan(0), reason: 'the bundle reports no A1 words at all');
    expect(
      counts.total,
      greaterThanOrEqualTo((a1 * 0.9).floor()),
      reason: 'A1 ($a1 words) landed as only ${counts.total} words to triage',
    );
  });

  testWidgets('the launch screen can reach every other tab', (tester) async {
    await bootWithLevel(tester, at: 'tabs');

    // The launch screen should need no recovery gesture at all: the capture
    // field is the destination but does not take focus, so nothing covers the
    // tab bar. The call is kept rather than deleted because it is the assertion
    // — if a future change puts the keyboard back on the launch frame, this
    // drags it away and the `keyboardHeight` check below still has to hold.
    await dismissKeyboard(tester);
    expect(
      keyboardHeight(tester),
      0,
      reason:
          'dragging the launch screen left the keyboard up, so the tab bar '
          'stays behind it and no other tab can be tapped',
    );

    for (final tab in [l10n.tabReview, l10n.tabInbox, l10n.tabDictionary]) {
      await tapTab(tester, tab);
      expect(
        tester.takeException(),
        isNull,
        reason: 'opening the «$tab» tab threw',
      );
    }
    await tapTab(tester, l10n.tabCapture);
    expect(tester.takeException(), isNull, reason: 'going back to Слово threw');
  });

  testWidgets('a word the bundle knows never answers in English', (
    tester,
  ) async {
    await bootWithLevel(tester, at: 'placeholder');

    // `galleta` is one of four bundle lemmas whose part of speech is the
    // literal placeholder «unknown» — and it is an ordinary word a learner
    // looks up in week one. The capture screen printed that placeholder
    // verbatim under the headword, on the launch screen of a Russian app.
    await tester.enterText(find.byType(TextField).first, 'galleta');
    await settle(tester, frames: 15);

    expect(
      find.text('галета; лепёшка'),
      findsWidgets,
      reason:
          'the bundle holds «galleta» and looking it up found nothing. '
          'On screen: ${screen(tester)}',
    );
    expect(
      texts(tester).where((line) => line.contains('unknown')),
      isEmpty,
      reason:
          'the lookup answered with the internal tag «unknown». On screen: '
          '${screen(tester)}',
    );
    // And the line it does print must not open with a dangling separator where
    // the dropped tag used to be.
    expect(
      texts(tester).where((line) => line.trimLeft().startsWith('·')),
      isEmpty,
      reason:
          'a line begins with the separator of a part of speech that was '
          'dropped. On screen: ${screen(tester)}',
    );
  });

  testWidgets('the Инбокс names its gestures and a swipe really promotes', (
    tester,
  ) async {
    await bootWithLevel(tester, at: 'inbox');
    await dismissKeyboard(tester);
    await tapTab(tester, l10n.tabInbox);

    expect(
      find.byType(InboxRow),
      findsWidgets,
      reason: 'the imported words never reached the Инбокс',
    );
    // The screen at rest has to say what a row can be DONE to. Everything else
    // on it is a noun, and the two verbs live in a swipe and a long press,
    // neither of which draws anything until it is already happening.
    expect(
      find.text(l10n.inboxGestureHint),
      findsOneWidget,
      reason:
          'nothing on the Инбокс says how a word leaves it. On screen: '
          '${screen(tester)}',
    );

    final before = await servicesOf(tester).triage.watchCounts().first;
    final promoted = await promoteBySwipe(tester, 1);
    final after = await servicesOf(tester).triage.watchCounts().first;

    expect(
      after.total,
      before.total - 1,
      reason:
          'a swipe right did not take «${promoted.single}» out of the queue',
    );
    expect(
      texts(tester).any((line) => line.startsWith('осталось')),
      isTrue,
      reason:
          'the header never acknowledged that the queue got shorter. '
          'On screen: ${screen(tester)}',
    );
    expect(tester.takeException(), isNull, reason: 'the swipe threw');
  });

  testWidgets('promoted words turn up on «Сегодня» — _theChain', (
    tester,
  ) async {
    await bootWithLevel(tester, at: 'chain');
    await dismissKeyboard(tester);
    await tapTab(tester, l10n.tabInbox);

    final promoted = await promoteBySwipe(tester, 5);
    expect(promoted, hasLength(5));

    await tapTab(tester, l10n.tabReview);

    // The exact failure the first walkthrough reported and could not explain.
    // Checked against the queue rather than against a hard-coded number, so the
    // sentence on screen has to be TRUE and not merely present.
    //
    // The floor is ONE, not five, and that is a finding rather than a
    // concession: promoting five verbs one at a time really does leave only one
    // or two cards on today, because every verb's six presente forms are pushed
    // to «the day after their sense» while still consuming today's introduction
    // slots. See the note in the walk's report; the chain itself — swipe, and
    // «Сегодня» has something — is what this case holds shut.
    final overview = await servicesOf(tester).review.overview();
    final due = overview.sessionSize;
    expect(
      overview.activeUnits,
      greaterThanOrEqualTo(promoted.length),
      reason:
          'five words were swiped into «Словарь» ($promoted) and only '
          '${overview.activeUnits} units are active there',
    );
    expect(
      due,
      greaterThanOrEqualTo(1),
      reason:
          'five words were promoted through the real gesture ($promoted) '
          'and «Сегодня» has nothing to offer — $overview',
    );
    expect(
      find.text(l10n.reviewDueLine(due)),
      findsOneWidget,
      reason:
          '«Сегодня» does not say what the queue holds ($due). On screen: '
          '${screen(tester)}',
    );
    expect(
      find.text(l10n.actionStart),
      findsOneWidget,
      reason:
          'promoted words are due and «Сегодня» still offers no way to '
          'start. On screen: ${screen(tester)}',
    );
  });

  testWidgets('a session plays to its summary and «Сегодня» agrees', (
    tester,
  ) async {
    await bootWithLevel(tester, at: 'session');
    await dismissKeyboard(tester);
    await tapTab(tester, l10n.tabInbox);

    // Promoted here, not inherited from the case above, so this one still runs
    // on its own. Anything already promoted simply adds to the session.
    await promoteBySwipe(tester, 3);
    await tapTab(tester, l10n.tabReview);

    final before = await sessionSize(tester);
    expect(
      before,
      greaterThanOrEqualTo(1),
      reason: 'nothing was due after promoting three more words',
    );

    await tester.tap(find.text(l10n.actionStart), warnIfMissed: false);
    await settle(tester, frames: 20);

    // Bounded, because a card answered correctly at step 0 legitimately returns
    // inside the same session, twice at most, per unit.
    var answered = 0;
    for (var card = 0; card < 80; card++) {
      if (find.text(l10n.reviewSummaryTitle).evaluate().isNotEmpty) break;

      final next = find.text(l10n.reviewNext);
      if (next.evaluate().isNotEmpty) {
        await tester.tap(next.first, warnIfMissed: false);
        await settle(tester, frames: 8);
        continue;
      }
      // The session route is gone and no summary came up: something took the
      // session down, and the assertions after the loop have to see that rather
      // than a null-check crash inside the answering helper.
      if (find.byType(ReviewSessionScope).evaluate().isEmpty) break;
      if (sessionOf(tester).current == null) {
        await settle(tester, frames: 10);
        continue;
      }

      await answerCorrectly(tester);
      answered++;
      expect(
        tester.takeException(),
        isNull,
        reason: 'answering card $card threw',
      );
    }

    expect(
      answered,
      greaterThanOrEqualTo(before),
      reason: '«Сегодня» offered $before cards and the session asked $answered',
    );
    expect(
      find.text(l10n.reviewSummaryTitle),
      findsOneWidget,
      reason:
          'the session never reached its summary. On screen: '
          '${screen(tester)}',
    );
    // A session that graded cards must not report the sentence for a day with
    // nothing in it.
    expect(
      find.text(l10n.reviewNothingDueEver),
      findsNothing,
      reason:
          'a session that answered $answered cards summarised itself as '
          '«На сегодня всё»',
    );

    await tester.tap(find.text(l10n.actionDone), warnIfMissed: false);
    await settle(tester, frames: 20);

    // Back on «Сегодня», which must have noticed. Everything answered correctly
    // has left today, so the screen either offers a smaller session or says the
    // day is done — never the same number it opened with.
    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason: '«Готово» did not return to the shell',
    );
    final after = await sessionSize(tester);
    expect(
      after,
      lessThan(before),
      reason:
          'the session graded $answered cards and «Сегодня» still counts '
          '$after of the $before it started with',
    );
    if (after == 0) {
      expect(
        texts(tester).any(
          (line) => line.startsWith(l10n.reviewNothingDueEver.split('.').first),
        ),
        isTrue,
        reason:
            'nothing is due and «Сегодня» does not say so. On screen: '
            '${screen(tester)}',
      );
    } else {
      expect(
        find.text(l10n.reviewDueLine(after)),
        findsOneWidget,
        reason:
            '«Сегодня» is out of step with the queue after a session. '
            'On screen: ${screen(tester)}',
      );
    }
  });

  testWidgets('«Словарь» holds the promoted words and opens a card', (
    tester,
  ) async {
    await bootWithLevel(tester, at: 'dictionary');
    await dismissKeyboard(tester);
    await tapTab(tester, l10n.tabInbox);

    final promoted = await promoteBySwipe(tester, 1);
    final word = promoted.single;

    await tapTab(tester, l10n.tabDictionary);

    // Through the search field, because that is how a person finds one word in
    // a collection of hundreds — the row itself is somewhere below the fold of
    // a list ordered by when things were promoted.
    await tester.enterText(find.byType(TextField).first, word);
    // Longer than the field's 180ms debounce, plus the query behind it.
    await settle(tester, frames: 15);

    final row = find.descendant(
      of: find.byType(ListView),
      matching: find.text(word),
    );
    expect(
      row,
      findsWidgets,
      reason:
          '«$word» was swiped into «Словарь» and searching for it there '
          'finds nothing. On screen: ${screen(tester)}',
    );

    await tester.tap(row.first, warnIfMissed: false);
    await settle(tester, frames: 20);
    expect(tester.takeException(), isNull, reason: 'opening a word card threw');
    expect(
      find.byType(WordCardScreen),
      findsOneWidget,
      reason:
          'tapping «$word» in «Словарь» opened no card. On screen: '
          '${screen(tester)}',
    );
    // The placeholder the schema uses for a word with no known part of speech
    // is not a Russian word and must never reach a card.
    expect(
      texts(tester).any((line) => line.contains('unknown')),
      isFalse,
      reason:
          'the word card shows the internal tag «unknown». On screen: '
          '${screen(tester)}',
    );

    // Not `tester.pageBack()`: that finds the button by the ENGLISH tooltip
    // «Back», and this app runs in Russian, so it would report "no back button"
    // about a screen that has one. The assertion is worth making directly
    // anyway — a pushed screen with no visible way back is a trap.
    final back = find.byType(BackButton);
    expect(
      back,
      findsOneWidget,
      reason:
          'the word card has no back button, so the only way out is the '
          'iOS edge swipe. On screen: ${screen(tester)}',
    );
    await tester.tap(back, warnIfMissed: false);
    await settle(tester, frames: 15);
    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason: 'going back from the word card did not return to the shell',
    );
  });

  testWidgets('Settings and the licences open from «Словарь»', (tester) async {
    await bootWithLevel(tester, at: 'settings');
    await dismissKeyboard(tester);
    await tapTab(tester, l10n.tabDictionary);

    final gear = find.byIcon(Icons.settings_outlined);
    expect(
      gear,
      findsWidgets,
      reason:
          'Settings is unreachable: the gear on «Словарь» is the only way '
          'in, and it is not on screen',
    );
    await tester.tap(gear.first, warnIfMissed: false);
    await settle(tester, frames: 20);
    expect(
      find.text(l10n.settingsTitle),
      findsWidgets,
      reason: 'the gear did not open Настройки. On screen: ${screen(tester)}',
    );

    // Settings is taller than a phone, so the licences are reached the way a
    // person reaches them: by scrolling to them.
    final attribution = find.text(l10n.settingsAttribution);
    await tester.scrollUntilVisible(
      attribution,
      240,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 40,
    );
    await settle(tester, frames: 6);
    expect(
      attribution,
      findsWidgets,
      reason:
          'the bundled dictionary is CC BY-SA and its attribution cannot be '
          'reached by scrolling Настройки. On screen: ${screen(tester)}',
    );
    await tester.tap(attribution.first, warnIfMissed: false);
    await settle(tester, frames: 20);
    expect(
      tester.takeException(),
      isNull,
      reason: 'opening the attribution screen threw',
    );
    expect(
      texts(tester).any((line) => line.contains('CC BY-SA')),
      isTrue,
      reason:
          'the attribution screen does not name the licence. On screen: '
          '${screen(tester)}',
    );
  });

  testWidgets('a triaged Инбокс does not make the app claim an empty archive', (
    tester,
  ) async {
    await bootWithLevel(tester, at: 'triage all');
    await dismissKeyboard(tester);
    await tapTab(tester, l10n.tabInbox);

    // «Разобрать всё» is the first morning's real gesture: five hundred words
    // arrived in one import and nobody swipes five hundred rows.
    final all = find.text(l10n.inboxTriageAll);
    expect(
      all,
      findsOneWidget,
      reason: 'the Инбокс offers no way to bulk-sort',
    );
    await tester.tap(all, warnIfMissed: false);
    await settle(tester, frames: 20);

    final waiting = (await servicesOf(tester).triage.watchCounts().first).total;
    final confirm = find.text(l10n.inboxPromoteSelected(waiting));
    expect(
      confirm,
      findsOneWidget,
      reason:
          'the sheet does not offer to promote the $waiting waiting words. '
          'On screen: ${screen(tester)}',
    );
    await tester.tap(confirm, warnIfMissed: false);
    // A transaction over ~1200 units, on a background isolate past 200 of them.
    await settle(tester, frames: 200);
    expect(tester.takeException(), isNull, reason: 'the bulk promotion threw');

    await tester.tap(find.text(l10n.actionDone).first, warnIfMissed: false);
    await settle(tester, frames: 30);

    final after = await servicesOf(tester).triage.watchCounts().first;
    expect(
      after.total,
      0,
      reason: '«Разобрать всё» left ${after.total} words in the Инбокс',
    );
    final words = await servicesOf(tester).vocabulary.wordCount();
    expect(
      words,
      greaterThanOrEqualTo(100),
      reason: 'the bulk promotion moved nothing into «Словарь»',
    );

    // And now the launch screen, which is where this went wrong. An empty
    // Инбокс is what a user in good standing looks like; the app used to greet
    // them with «Тихий архив слов, с которыми вы живёте. Начните с любого» while
    // they held $words of them.
    await tapTab(tester, l10n.tabCapture);
    expect(
      find.textContaining(l10n.captureEmptyTitle),
      findsNothing,
      reason:
          'the archive holds $words words and the launch screen says it is '
          'empty. On screen: ${screen(tester)}',
    );

    // The one line it does offer must name the whole catalog: it is browsed,
    // not consumed, so the count never shrinks as levels get imported.
    final bundleWords =
        int.tryParse(servicesOf(tester).dictionary.meta['lemmas'] ?? '') ?? 0;
    expect(
      find.text(l10n.captureCatalogLink(bundleWords)),
      findsOneWidget,
      reason:
          'the launch screen does not offer the catalog link. On screen: '
          '${screen(tester)}',
    );
  });

  testWidgets('nothing failed silently during the whole walk — _quietLog', (
    tester,
  ) async {
    await errors.flush();
    final log = await errors.read();

    // The screens in this app catch their own failures and report them here
    // rather than taking the app down, which is right — and which means a badge
    // stream, a side query or a hydration can fail for the whole walk without
    // anything on screen ever saying so.
    expect(
      ErrorLog.splitEntries(log),
      isEmpty,
      reason: 'the app swallowed errors while it was being walked:\n$log',
    );
  });
}

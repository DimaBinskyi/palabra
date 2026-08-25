import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/features/inbox/inbox_row.dart';
import 'package:palabra/src/features/inbox/inbox_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';

/// The Инбокс, driven with real gestures on a real device.
///
/// `inbox_screen_test.dart` mounts this screen and drives it well, and it stayed
/// green through every failure below — because a widget test asks "does a swipe
/// promote the row", and the questions the product actually failed were "how
/// would anyone know a swipe promotes the row", "what does a row with no
/// translation say", and "is the line under the word even Russian". Those are
/// only visible when the app is walked from a cold install by something that
/// reads what is on the screen instead of asserting what it already knows is
/// there.
///
/// The chain the first walkthrough could not explain runs through here. It
/// imported five hundred words, opened the Инбокс, looked for something that
/// said «в словарь», found nothing, promoted nothing — and then reported that
/// «Сегодня» had nothing due. Nothing was due because nothing had ever been
/// promoted, and nothing had been promoted because the only two verbs on the
/// screen lived in a `Dismissible` and a long press, neither of which draws
/// anything. [_gestureHint] is the test that holds that shut.
///
/// Run it against a booted simulator or a wired phone:
///
///     flutter test integration_test/triage_flow_test.dart -d <device-id>
///
/// It creates every precondition it needs — it imports A1 if the device is on
/// its first run, and it captures its own untranslated word — so it never
/// skips itself into a false pass, and it undoes everything it promotes so the
/// tests can run in any order and twice in a row.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late AppLocalizations l10n;

  /// Pumps in bounded steps rather than settling.
  ///
  /// `pumpAndSettle` never returns while the capture field's caret is blinking,
  /// and the capture field is tab zero of the shell this test lives in.
  Future<void> settle(WidgetTester tester, {int frames = 30}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  PalabraServices servicesOf(WidgetTester tester) =>
      AppScope.of(tester.element(find.byType(InboxScreen)));

  /// Cold launch, through the first-run gate if it is up, onto the Инбокс.
  ///
  /// A level import is a PRECONDITION, not a step that may be skipped: an
  /// Инбокс with nothing in it answers none of the questions below, and a test
  /// that shrugs at an empty one is how the suite stayed green.
  Future<void> boot(WidgetTester tester) async {
    await tester.pumpWidget(const PalabraApp());
    await settle(tester, frames: 60);

    final checkbox = find.byKey(const ValueKey('onboarding-level-A1'));
    if (checkbox.evaluate().isNotEmpty) {
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox, warnIfMissed: false);
      await settle(tester, frames: 4);
      final start = find.text('Включить выбранные уровни');
      await tester.ensureVisible(start);
      await tester.tap(start, warnIfMissed: false);
      // ~522 rows through an isolate; give it real time.
      await settle(tester, frames: 300);
    }
    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason: 'the first-run gate never opened the shell',
    );

    l10n = AppLocalizations.of(tester.element(find.byType(NavigationBar)));
    await tester.tap(find.text(l10n.tabInbox), warnIfMissed: false);
    await settle(tester);

    final services = servicesOf(tester);
    if ((await services.triage.watchCounts().first).total == 0) {
      // A device whose A1 queue has already been triaged clean by an earlier
      // case here or by a previous run. Top up with a level A1 does not
      // already cover, so the Инбокс this file needs is CREATED rather than
      // hoped for.
      await services.levelImport.importLevel('A2');
      await settle(tester, frames: 80);
    }
    expect(
      find.byType(InboxRow),
      findsWidgets,
      reason: 'the Инбокс is empty, so nothing here can be triaged',
    );
  }

  List<String> headwords(WidgetTester tester) => [
    for (final row in tester.widgetList<InboxRow>(find.byType(InboxRow)))
      row.entry.headword,
  ];

  Future<void> tapUndo(WidgetTester tester) async {
    final undo = find.text(l10n.actionUndo);
    expect(undo, findsWidgets, reason: 'the action offered no «Отменить»');
    await tester.tap(undo.first, warnIfMissed: false);
    await settle(tester);
  }

  /// How many `conjugationForm` units exist at all, tombstones included.
  ///
  /// Counted without `deleted_at IS NULL` on purpose: undo is specified to
  /// HARD-delete the units a promotion created, and a soft delete would pass a
  /// laxer count while leaving 690 rows for every future query to step over.
  Future<int> conjugationUnits(WidgetTester tester) async {
    final row = await servicesOf(tester).db
        .customSelect(
          'SELECT COUNT(*) AS c FROM learning_units '
          "WHERE kind = 'conjugationForm'",
        )
        .getSingle();
    return row.data['c']! as int;
  }

  testWidgets('the Инбокс says out loud how a word leaves it', (tester) async {
    await boot(tester);

    // The screen at rest, before any gesture. Every noun on it — the words, the
    // filter chips, the sort order — is inert; this is the only thing that
    // names a verb.
    expect(
      find.text(l10n.inboxGestureHint),
      findsOneWidget,
      reason:
          'the Инбокс showed rows and no instruction: a first-time user has to '
          'guess that a row can be swiped, and a user who does not guess never '
          'promotes a word and never has anything to review',
    );
    expect(
      find.textContaining('словарь'),
      findsWidgets,
      reason:
          'nothing on the resting Инбокс mentions the dictionary at all — this '
          'is the exact assertion the first walkthrough could not make, and '
          'why it promoted nothing',
    );

    // Now do what the hint says, and check that the screen agrees it happened.
    final word = tester.widget<InboxRow>(find.byType(InboxRow).first).entry;
    final pending = tester
        .state<InboxScreenState>(find.byType(InboxScreen))
        .pendingCount;
    await tester.drag(find.byType(InboxRow).first, const Offset(600, 0));
    await settle(tester);

    expect(
      find.text(l10n.inboxPromotedWord(word.headword)),
      findsOneWidget,
      reason: 'a promoted word left no confirmation naming it',
    );
    expect(
      headwords(tester),
      isNot(contains(word.headword)),
      reason: 'the promoted row is still in the list',
    );
    // The instruction stops the moment it has been followed, and the count
    // that replaces it is the honest one.
    expect(
      find.text(l10n.inboxGestureHint),
      findsNothing,
      reason: 'the hint kept nagging after the user had demonstrably read it',
    );
    expect(
      find.text(l10n.inboxRemaining(pending - 1)),
      findsOneWidget,
      reason: 'the header did not count the word that just left',
    );

    await tapUndo(tester);
    expect(
      headwords(tester).first,
      word.headword,
      reason: '«Отменить» did not put the word back where it was',
    );
    expect(
      find.text(l10n.inboxGestureHint),
      findsOneWidget,
      reason: 'undo returned the list to untouched but not the instruction',
    );
  });

  testWidgets('a word saved without a translation says so, in Russian', (
    tester,
  ) async {
    await boot(tester);

    // The precondition is CREATED, not hoped for: the capture screen can file a
    // word the bundle has never heard of with no translation at all — that is
    // the whole point of catching «chapuza» off a building site — and this is
    // the queue it lands in.
    final services = servicesOf(tester);
    await services.capture.captureManual(
      word: 'chapuza',
      gloss: '',
      language: services.dictionary.lang,
    );
    await settle(tester, frames: 40);

    expect(
      headwords(tester).first,
      'chapuza',
      reason: 'a freshly caught word did not reach the top of the Инбокс',
    );
    expect(
      find.text(l10n.captureNeedsGloss),
      findsOneWidget,
      reason:
          'the row for a word with no translation said nothing about it — a '
          'blank line where the meaning goes, on the one unit that can never '
          'be asked about until the meaning is filled in',
    );
    // `CaptureRepository.captureManual` files these under the literal
    // `unknown`. It is a placeholder, not a part of speech, and it is English.
    expect(
      find.text('unknown'),
      findsNothing,
      reason: 'an English placeholder was rendered under the user\'s own word',
    );

    // Leave the device as we found it.
    await tester.drag(find.byType(InboxRow).first, const Offset(-600, 0));
    await settle(tester);
  });

  testWidgets('the row counts senses and forms in Russian', (tester) async {
    await boot(tester);

    // The oracle is spelled out here rather than taken from `AppLocalizations`
    // on purpose: comparing the screen against the very function that renders
    // it is a tautology that passes on «+1 значения» just as happily.
    const forms = <String, List<String>>{
      'значени': ['значение', 'значения', 'значений'],
      'форм': ['форма', 'формы', 'форм'],
    };
    String declineOf(int count, List<String> cases) {
      final hundreds = count % 100;
      final tens = count % 10;
      if (hundreds >= 11 && hundreds <= 14) return cases[2];
      if (tens == 1) return cases[0];
      if (tens >= 2 && tens <= 4) return cases[1];
      return cases[2];
    }

    final seen = <String>{};
    final wrong = <String>{};
    final pattern = RegExp(r'\+(\d+) (значени\S*|форм\S*)');

    void inspect() {
      for (final text in tester.widgetList<Text>(find.byType(Text))) {
        final data = text.data;
        if (data == null) continue;
        for (final match in pattern.allMatches(data)) {
          final count = int.parse(match.group(1)!);
          final noun = match.group(2)!;
          final stem = noun.startsWith('значени') ? 'значени' : 'форм';
          seen.add('$stem${declineOf(count, const ['one', 'few', 'many'])}');
          if (noun != declineOf(count, forms[stem]!)) {
            wrong.add(
              '«${match.group(0)}» should be '
              '«+$count ${declineOf(count, forms[stem]!)}»',
            );
          }
        }
      }
    }

    // Walk far enough down the seed to meet every plural category. Rank 12
    // («comer») carries one extra sense and rank 2 («tener») five, so both the
    // singular and the genitive plural are on the first screens.
    inspect();
    final list = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    );
    for (var page = 0; page < 12; page++) {
      await tester.drag(list.first, const Offset(0, -600));
      await tester.pump(const Duration(milliseconds: 80));
      inspect();
    }

    expect(
      seen,
      containsAll(<String>['значениone', 'значениmany']),
      reason:
          'never met both a «+1 …» and a «+5 …» row, so this test proved '
          'nothing about how the line declines',
    );
    expect(
      wrong,
      isEmpty,
      reason:
          'the meta line does not decline: Russian counts three ways and this '
          'line sits on most rows of the first screen a new user ever sees',
    );
  });

  testWidgets('promoting a verb creates no conjugation cards', (tester) async {
    await boot(tester);

    // Was «Отменить» takes back the six forms a verb creates. There are no forms
    // to take back: promoting a verb used to cascade its six presente units, and
    // with 123 forms per verb in the bundle that became indefensible. A form
    // becomes a card only when it is practised in the conjugation mode, so the
    // property worth holding on a real device is that promotion adds NOTHING to
    // the deck beyond the meaning — and that undo still returns the word.
    final rows = tester.widgetList<InboxRow>(find.byType(InboxRow));
    final verb = rows.firstWhere(
      (row) => row.entry.isVerb,
      orElse: () => throw StateError('no verb on screen'),
    );
    final index = headwords(tester).indexOf(verb.entry.headword);
    final formsBefore = await conjugationUnits(tester);

    await tester.drag(find.byType(InboxRow).at(index), const Offset(600, 0));
    await settle(tester);

    expect(
      await conjugationUnits(tester),
      formsBefore,
      reason: 'promoting a verb put conjugation cards in the deck',
    );

    await tapUndo(tester);

    expect(
      await conjugationUnits(tester),
      formsBefore,
      reason: 'undo invented conjugation units that promotion never made',
    );
    expect(
      headwords(tester),
      contains(verb.entry.headword),
      reason: 'the verb itself did not come back',
    );
  });

  testWidgets('a word promoted from its own card stops being listed here', (
    tester,
  ) async {
    await boot(tester);

    final row = tester.widget<InboxRow>(find.byType(InboxRow).first).entry;
    final screen = tester.state<InboxScreenState>(find.byType(InboxScreen));
    final pending = screen.pendingCount;

    // Reading the word before deciding about it is the obvious thing to do
    // with an unfamiliar word, and the card that opens can promote it.
    await tester.tap(find.byType(InboxRow).first, warnIfMissed: false);
    await settle(tester);
    final promote = find.text(l10n.wordCardPromoteSense);
    expect(
      promote,
      findsWidgets,
      reason: 'the card of an Инбокс word did not offer to learn its sense',
    );
    await tester.tap(promote.first, warnIfMissed: false);
    await settle(tester);

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester, frames: 40);

    expect(
      headwords(tester),
      isNot(contains(row.headword)),
      reason:
          '«${row.headword}» is in the dictionary and the Инбокс still lists it '
          'as waiting: the screen ignores every count that falls, so a word '
          'triaged from its own card haunts the queue for the rest of the '
          'session and swiping it does nothing at all',
    );
    expect(
      tester.state<InboxScreenState>(find.byType(InboxScreen)).pendingCount,
      pending - 1,
      reason: 'the Инбокс is counting a word it no longer holds',
    );
  });

  testWidgets('a translation written on the card reaches the row', (
    tester,
  ) async {
    await boot(tester);

    final services = servicesOf(tester);
    await services.capture.captureManual(
      word: 'chapuza',
      gloss: '',
      language: services.dictionary.lang,
    );
    await settle(tester, frames: 40);
    expect(headwords(tester).first, 'chapuza');
    expect(find.text(l10n.captureNeedsGloss), findsOneWidget);

    // Do exactly what «нужен перевод» asks for.
    await tester.tap(find.byType(InboxRow).first, warnIfMissed: false);
    await settle(tester);
    final edit = find.text(l10n.wordCardEditGloss);
    expect(
      edit,
      findsWidgets,
      reason: 'the card offered no way to write the missing translation',
    );
    await tester.tap(edit.first, warnIfMissed: false);
    await settle(tester, frames: 15);
    await tester.enterText(find.byType(TextField).first, 'халтура');
    await settle(tester, frames: 10);
    await tester.tap(find.text(l10n.actionSave).last, warnIfMissed: false);
    await settle(tester, frames: 25);

    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(tester, frames: 40);

    expect(
      find.text('халтура'),
      findsWidgets,
      reason:
          'the row still shows the state it was cached in: the Инбокс told the '
          'user to go and write a translation and then refused to notice that '
          'they had',
    );
    expect(
      find.text(l10n.captureNeedsGloss),
      findsNothing,
      reason: 'a translated word is still marked as needing a translation',
    );

    // Leave the device as we found it.
    await tester.drag(find.byType(InboxRow).first, const Offset(-600, 0));
    await settle(tester);
  });
}

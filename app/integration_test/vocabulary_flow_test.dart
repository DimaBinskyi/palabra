import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/diagnostics/error_log.dart';
import 'package:palabra/src/features/vocabulary/word_card_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';

/// Drives «Словарь», the word card and the bundle browser with real taps.
///
/// The unit and widget suites for this feature all call `VocabularyRepository`
/// or mount one screen with a hand-built row. Both of the defects this file was
/// written for survived that: they live in what the SCREEN does with an empty
/// result and with a placeholder string, so nothing that stops short of tapping
/// the chip or opening the card can see them.
///
/// The whole file is one run against one database. Test 1 imports A1 and
/// promotes it, and everything after depends on that state — deliberately: a
/// collection is what this feature is about, and a test that skipped itself
/// when the archive was empty is exactly how a green suite came to describe an
/// app the owner could not use.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Pumps in bounded steps rather than settling.
  ///
  /// `pumpAndSettle` never returns while the capture field's caret is blinking,
  /// and the capture field is the home screen.
  Future<void> settle(WidgetTester tester, {int frames = 20}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Pumps until [finder] matches, then returns — or fails saying what it was
  /// waiting for.
  ///
  /// Never a fixed sleep: an import writes ~1200 rows and a query returns in
  /// single-digit milliseconds, and a suite built on sleeps long enough for the
  /// first is minutes of dead time for the second.
  Future<void> waitFor(
    WidgetTester tester,
    Finder finder,
    String what, {
    int frames = 100,
  }) async {
    for (var i = 0; i < frames; i++) {
      if (finder.evaluate().isNotEmpty) return;
      await tester.pump(const Duration(milliseconds: 100));
    }
    fail('waited ${frames * 100}ms for $what and it never appeared');
  }

  Future<void> tap(WidgetTester tester, Finder finder, String what) async {
    await waitFor(tester, finder, what);
    await tester.tap(finder.first, warnIfMissed: false);
    await settle(tester);
  }

  /// Taps something on the open word card, scrolling the card to reach it.
  ///
  /// The card is as long as the word is interesting: `casa` carries a
  /// 130-character attested example with its translation and its citation, which
  /// puts «Убрать» — one of the three actions the screen exists to offer —
  /// below the fold on a 6.1" phone. A blind tap there lands on empty space and
  /// reports nothing at all.
  Future<void> tapOnCard(
    WidgetTester tester,
    Finder finder,
    String what,
  ) async {
    final card = find.byType(ListView).last;
    for (var i = 0; i < 10 && finder.evaluate().isEmpty; i++) {
      await tester.drag(card, const Offset(0, -320));
      await settle(tester, frames: 4);
    }
    await waitFor(tester, finder, what);
    await tester.ensureVisible(finder.first);
    await settle(tester, frames: 4);
    await tester.tap(finder.first, warnIfMissed: false);
    await settle(tester);
  }

  /// Taps one of the four filter chips.
  ///
  /// Separate from [tap] because the chip row scrolls horizontally and the four
  /// Russian labels are wider than a phone: «Трудные» sits past the right edge,
  /// and a blind tap on its centre lands outside the viewport and does nothing
  /// at all — silently, which is how a test can "tap a filter" and assert about
  /// a screen that never changed.
  Future<void> tapChip(WidgetTester tester, String label) async {
    final chip = find.widgetWithText(FilterChip, label);
    await waitFor(tester, chip, 'the «$label» chip');
    await tester.ensureVisible(chip.first);
    await settle(tester, frames: 4);
    await tester.tap(chip.first, warnIfMissed: false);
    await settle(tester);
  }

  /// Text inside the list, never inside the search field the query was typed
  /// into — `find.text` matches an `EditableText` too.
  Finder inList(String text) =>
      find.descendant(of: find.byType(ListView), matching: find.text(text));

  /// Types into the pinned search field of «Словарь».
  Future<void> search(WidgetTester tester, String query) async {
    final field = find.byType(TextField).first;
    // Tapped first rather than typed into blind. `enterText` on a field that has
    // just LOST focus — which is what a keyboard-dismissing drag does, and what
    // half the tests below do on purpose — does not reliably deliver on device,
    // and a query that silently never ran leaves the previous query's results on
    // screen for the next expectation to pass against.
    await tester.tap(field, warnIfMissed: false);
    await settle(tester, frames: 2);
    await tester.enterText(field, query);
    // Longer than the field's 180ms debounce, plus the query behind it.
    await settle(tester, frames: 12);
  }

  /// The text field the software keyboard is currently up for, if any.
  ///
  /// Focus is the honest proxy: iOS raises the keyboard for exactly as long as
  /// a field holds focus, and `MediaQuery.viewInsets` on a test view does not
  /// follow the real keyboard.
  Finder focusedField() => find.byWidgetPredicate(
    (widget) => widget is EditableText && widget.focusNode.hasFocus,
  );

  void expectNoErrors(WidgetTester tester, String step) {
    expect(
      tester.takeException(),
      isNull,
      reason: 'an exception escaped during: $step',
    );
  }

  /// Whether this run has already emptied the on-device error log. See the last
  /// test in the file.
  var logCleared = false;

  Future<void> boot(WidgetTester tester) async {
    ErrorLog().install();
    if (!logCleared) {
      logCleared = true;
      await ErrorLog.installed!.clear();
    }
    await tester.pumpWidget(const PalabraApp());
    await settle(tester, frames: 10);
  }

  /// Boots, and on the first test of the run imports A1 and promotes all of
  /// it — the path a first-time user actually walks.
  Future<void> openApp(WidgetTester tester) async {
    await boot(tester);

    final gate = find.byKey(const ValueKey('onboarding-level-A1'));
    if (gate.evaluate().isNotEmpty) {
      await tester.ensureVisible(gate);
      await tap(tester, gate, 'the A1 checkbox');
      final start = find.text('Включить выбранные уровни');
      await tester.ensureVisible(start);
      await tap(tester, start, 'the levels start button');
      // The import spawns an isolate and writes several thousand rows.
      await waitFor(
        tester,
        find.byType(NavigationBar),
        'the shell after the level import',
        frames: 1200,
      );
      await tap(tester, find.text('Инбокс'), 'the Инбокс tab');
      await tap(tester, find.text('Разобрать всё'), '«Разобрать всё»');
      await tap(tester, find.textContaining('В словарь ('), 'the promote step');
      await waitFor(
        tester,
        find.text('Готово'),
        'the promotion result',
        frames: 900,
      );
      await tap(tester, find.text('Готово'), '«Готово»');
    }

    await waitFor(tester, find.byType(NavigationBar), 'the tab bar');
  }

  /// The Инбокс/Словарь live word count, read straight off the services.
  ///
  /// The oracle the rendered header is checked against, so the assertion is
  /// «the screen says what the archive holds» rather than a number copied
  /// down by hand the day the bundle happens to agree with it.
  Future<int> wordCount(WidgetTester tester) =>
      AppScope.of(tester.element(find.byType(Navigator).first)).vocabulary
          .wordCount();

  /// «СЛОВАРЬ — N слов», through the app's own pluralisation rather than a
  /// hand-rolled one that would drift from `l10n.wordsCount` the day the
  /// count's declension changes.
  Future<String> collectionHeader(WidgetTester tester) async {
    final l10n = AppLocalizations.of(
      tester.element(find.byType(Navigator).first),
    );
    return l10n.dictionaryHeader(l10n.wordsCount(await wordCount(tester)));
  }

  Future<void> openDictionary(WidgetTester tester) async {
    await openApp(tester);
    await tap(tester, find.text('Словарь'), 'the Словарь tab');
  }

  testWidgets('the imported level lands in «Словарь» as one row per word', (
    tester,
  ) async {
    await openDictionary(tester);

    // The header states the size of the archive, read the same way the
    // screen reads it — a hard-coded count here would fail the day A1 grows
    // or shrinks a lemma, for no reason.
    await waitFor(
      tester,
      find.text(await collectionHeader(tester)),
      'the collection header',
    );
    expectNoErrors(tester, 'opening «Словарь»');

    // One row per LEMMA: a promoted verb owns seven units and must still be one
    // line. `jugar` is an A1 verb and its six presente forms were created by
    // the promotion above.
    await search(tester, 'jugar');
    await waitFor(tester, inList('jugar'), 'the jugar row');
    expect(
      inList('jugar'),
      findsOneWidget,
      reason: 'a verb with seven units was listed more than once',
    );
    expect(inList('7 единиц'), findsOneWidget);
  });

  testWidgets('search finds a word from both sides, accents and case aside', (
    tester,
  ) async {
    await openDictionary(tester);

    // Spanish, by prefix.
    await search(tester, 'cas');
    await waitFor(tester, find.text('casa'), '«casa» from the Spanish side');

    // Russian, by substring of any sense — the way a learner who cannot
    // remember `casa` actually looks for it.
    await search(tester, 'дом');
    await waitFor(tester, find.text('casa'), '«casa» from the Russian side');

    // Case, on the Cyrillic side: SQLite's own `lower()` is ASCII-only, so this
    // only works because the fold happens in Dart on both sides.
    await search(tester, 'ДОМ');
    await waitFor(tester, find.text('casa'), '«casa» from «ДОМ»');

    // ё/е: «ребёнок» has to be findable by someone typing «ребенок», which is
    // what every Russian keyboard produces.
    await search(tester, 'ребенок');
    await waitFor(tester, find.text('niño'), '«niño» from «ребенок»');

    // And the same word typed WITH the ё.
    await search(tester, 'ребёнок');
    await waitFor(tester, find.text('niño'), '«niño» from «ребёнок»');

    // Spanish accents: `día` is an A1 word and nobody types the accent.
    await search(tester, 'dia');
    await waitFor(tester, find.text('día'), '«día» from «dia»');

    expectNoErrors(tester, 'searching');
  });

  testWidgets('a filter that matches nothing keeps the chips on screen', (
    tester,
  ) async {
    await openDictionary(tester);
    await waitFor(
      tester,
      find.text(await collectionHeader(tester)),
      'the collection header',
    );
    final words = await wordCount(tester);

    // Both of these are empty by construction an hour after an import:
    // «Отложенные» needs a suspended unit and «Трудные» needs four lapses on
    // one, and nothing has been reviewed yet. Tapping either is one tap away
    // from the first screen a new user lands on.
    for (final chip in ['Отложенные', 'Трудные']) {
      await tapChip(tester, chip);

      expect(
        find.text('В словаре пока пусто.'),
        findsNothing,
        reason:
            'the empty «$chip» filter claimed the archive was empty, and the '
            'archive holds $words words',
      );
      await waitFor(
        tester,
        find.text('В этом отборе ничего нет.'),
        'the empty-filter line under «$chip»',
      );

      // The chips must survive their own empty result: they are the only way
      // back out of it, and they used to be inside the widget the empty state
      // replaced — which left the user on a dead page.
      for (final other in ['Все', 'Глаголы', 'Отложенные', 'Трудные']) {
        expect(
          find.text(other),
          findsWidgets,
          reason: 'the «$other» chip disappeared with the list it filters',
        );
      }
      expect(
        find.byIcon(Icons.sort),
        findsOneWidget,
        reason: 'the sort control disappeared with the list it sorts',
      );

      // And tapping the way back actually works.
      await tapChip(tester, 'Все');
      await waitFor(tester, find.textContaining('единиц'), 'the words again');
      expectNoErrors(tester, 'filtering by «$chip»');
    }

    // «Глаголы» is not empty, and must still list verbs.
    await tapChip(tester, 'Глаголы');
    await waitFor(tester, inList('7 единиц'), 'a promoted verb');
    await tapChip(tester, 'Все');
  });

  testWidgets('searching «Словарь» is not a one-way trip', (tester) async {
    await openDictionary(tester);

    // The search field is pinned in the app bar, so using it raises the
    // keyboard — 291pt of it on an iPhone 16e, over a `NavigationBar` that
    // lives in the bottom 64pt. The Russian and Spanish iOS keyboards have no
    // hide key. So unless SOMETHING on this screen hands the keyboard back, the
    // tab bar is unreachable and «Словарь» is where the session ends.
    await search(tester, 'cas');
    await waitFor(tester, inList('casa'), 'the casa row');
    expect(
      focusedField(),
      findsOneWidget,
      reason: 'nothing was focused, so this test is not proving anything',
    );

    await tester.drag(find.byType(ListView).first, const Offset(0, -260));
    await settle(tester, frames: 8);
    expect(
      focusedField(),
      findsNothing,
      reason:
          'dragging the collection did not give the keyboard back, and the '
          'keyboard is sitting on top of the tab bar',
    );

    // The state a search most often ends in, and the one with nothing obvious
    // to drag: a miss. The list is still a list — one row under the header —
    // precisely so this gesture exists here too.
    await search(tester, 'абракадабра');
    await waitFor(tester, find.text('Ничего не нашлось'), 'the miss');
    expect(focusedField(), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -120));
    await settle(tester, frames: 8);
    expect(
      focusedField(),
      findsNothing,
      reason: 'a search that found nothing left the user with the keyboard up',
    );

    // And the same on the other segment, whose empty state is a bare sentence.
    await tap(tester, find.text('Все слова'), 'the «Все слова» segment');
    await search(tester, 'абракадабра');
    await waitFor(tester, find.text('Ничего не нашлось'), 'the bundle miss');
    expect(focusedField(), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -120));
    await settle(tester, frames: 8);
    expect(
      focusedField(),
      findsNothing,
      reason: 'the bundle browser held the keyboard over the tab bar',
    );

    await search(tester, '');
    await tap(tester, find.text('Мои слова'), 'back to the collection');
    expectNoErrors(tester, 'searching «Словарь»');
  });

  testWidgets('an «Отменить» bar goes away by itself', (tester) async {
    await openDictionary(tester);
    await search(tester, 'libro');
    await tap(tester, find.text('libro'), 'the libro row');
    await waitFor(tester, find.text('ЗНАЧЕНИЯ'), 'the senses section');

    // Every reversible action in this app answers with a snackbar carrying
    // «Отменить». `SnackBar.persist` defaults to `action != null`, which made
    // every one of them ignore its own duration and stay until something else
    // replaced it — a black bar permanently across the bottom of the app, over
    // list rows, over «+ ещё одна встреча», over the card's own action row and
    // over modal dialogs. Measured before the fix: still there after 25s.
    // The one in the sense row, which is on screen without scrolling; the
    // screen's own action bar carries the same word and the same call.
    await tap(tester, find.text('Отложить').first, 'the postpone action');
    await waitFor(tester, find.text('Отменить'), 'the undo bar');
    expect(find.textContaining('«libro» отложено'), findsOneWidget);

    // Its own promise is six seconds. Nine is not a race, it is a verdict.
    await settle(tester, frames: 90);
    expect(
      find.text('Отменить'),
      findsNothing,
      reason:
          'the undo bar was still covering the bottom of the word card nine '
          'seconds after the action it was announcing',
    );
    expect(find.textContaining('«libro» отложено'), findsNothing);

    // Put the word back the way the rest of this file expects to find it.
    await tap(tester, find.text('Вернуть в повторение'), 'the resume action');
    await waitFor(tester, find.text('Отложить'), 'the resumed sense');
    await tap(tester, find.byType(BackButton), 'back');
    expectNoErrors(tester, 'the undo bar');
  });

  testWidgets('the word card of a verb shows the presente grid and encounters', (
    tester,
  ) async {
    await openDictionary(tester);
    await search(tester, 'jugar');
    await tap(tester, find.text('jugar'), 'the jugar row');

    await waitFor(tester, find.text('ЗНАЧЕНИЯ'), 'the senses section');
    expect(find.text('[χuˈɣaɾ]'), findsOneWidget, reason: 'the IPA is missing');

    // The whole paradigm, in pronoun order rather than in SQL's.
    final list = find.byType(ListView).last;
    for (var i = 0; i < 3; i++) {
      await tester.drag(list, const Offset(0, -400));
      await settle(tester, frames: 6);
    }
    await waitFor(tester, find.text('PRESENTE'), 'the presente section');
    for (final form in ['juego', 'juegas', 'juega', 'jugamos', 'juegan']) {
      expect(find.text(form), findsOneWidget, reason: '«$form» is missing');
    }
    expect(find.text('yo'), findsOneWidget);
    expect(find.text('ellos/ellas'), findsOneWidget);

    // The timeline. The level import records one encounter, from the catalog.
    await waitFor(tester, find.text('ГДЕ ВСТРЕЧАЛОСЬ'), 'the timeline');
    expect(find.textContaining('встречено 1 раз'), findsOneWidget);

    // «+ ещё одна встреча» — meeting a word again is the normal case.
    await tap(tester, find.text('+ ещё одна встреча'), 'the encounter button');
    await waitFor(
      tester,
      find.textContaining('встречено 2 раза'),
      'the second encounter',
    );
    expectNoErrors(tester, 'adding an encounter');

    // Tap-to-hear is present exactly when the device can actually speak
    // Spanish — a speaker that does nothing is worse than no speaker. Read off
    // the root, which is above `MaterialApp` and therefore still mounted no
    // matter how far the card has been scrolled.
    final services = AppScope.of(tester.element(find.byType(Navigator).first));
    final canSpeak = await services.tts.isAvailable;
    // Back to the top: the speaker lives beside the headword.
    await tester.drag(list, const Offset(0, 1600));
    await settle(tester, frames: 8);
    expect(
      find.byIcon(Icons.volume_up_outlined),
      canSpeak ? findsOneWidget : findsNothing,
      reason: canSpeak
          ? 'a Spanish voice exists but the card offers no way to hear the word'
          : 'the card offers a speaker on a device with no Spanish voice',
    );
    if (canSpeak) {
      await tap(tester, find.byIcon(Icons.volume_up_outlined), 'the speaker');
      expectNoErrors(tester, 'tap to hear');
    }
  });

  testWidgets('a word with no IPA still renders a whole card', (tester) async {
    await openDictionary(tester);
    // 97 of the first 500 ranks ship with an empty `ipa`, and `españa` is one
    // of them — the pipeline writes '' rather than NULL, so this is also the
    // case that would render an empty brackets line if the null check drifted.
    await search(tester, 'españa');
    await tap(tester, inList('españa'), 'the españa row');

    await waitFor(tester, find.text('ЗНАЧЕНИЯ'), 'the senses section');
    expect(find.text('Испания'), findsOneWidget);
    expect(
      find.textContaining('['),
      findsNothing,
      reason: 'a word with no IPA drew an IPA line anyway',
    );
    // The rest of the card is still there.
    expect(find.textContaining('женский род'), findsOneWidget);
    await waitFor(tester, find.text('ГДЕ ВСТРЕЧАЛОСЬ'), 'the timeline');
    expectNoErrors(tester, 'a card with no IPA');
  });

  testWidgets('an edited translation survives leaving and reopening the card', (
    tester,
  ) async {
    await openDictionary(tester);
    await search(tester, 'casa');
    await tap(tester, find.text('casa'), 'the casa row');

    // A noun with a gender, an IPA and an attested example.
    await waitFor(tester, find.textContaining('женский род'), 'the gender');
    expect(find.text('дом'), findsOneWidget);

    await tap(tester, find.text('Исправить перевод').first, 'the edit action');
    await tester.enterText(find.byType(TextField).last, 'жилище');
    await settle(tester, frames: 4);
    await tap(tester, find.text('Сохранить'), 'the save button');

    await waitFor(tester, find.text('жилище'), 'the edited gloss');
    expect(
      find.textContaining('ваш перевод'),
      findsOneWidget,
      reason: 'an edited sense is not marked as the user\'s own wording',
    );

    // Leave the screen entirely and come back through the list.
    await tap(tester, find.byType(BackButton), 'back');
    await waitFor(tester, find.text('жилище'), 'the edit in the list row');
    await tap(tester, find.text('casa'), 'the casa row again');
    await waitFor(tester, find.text('жилище'), 'the edit after a rebuild');
    expect(
      find.text('дом'),
      findsNothing,
      reason: 'the dictionary wording came back after the user replaced it',
    );

    // Adding a meaning of your own, on a word that came from the bundle.
    await tap(tester, find.text('Добавить своё значение'), 'the add action');
    await tester.enterText(find.byType(TextField).last, 'моё значение');
    await settle(tester, frames: 4);
    await tap(tester, find.text('Сохранить'), 'the save button');
    await waitFor(tester, find.text('моё значение'), 'the added sense');
    expectNoErrors(tester, 'editing the card');

    // «вернуть исходное» puts the dictionary's words back.
    await tap(tester, find.text('вернуть исходное'), 'the revert action');
    await waitFor(tester, find.text('дом'), 'the reverted gloss');
    expect(find.textContaining('ваш перевод'), findsNothing);
  });

  testWidgets('a word you caught yourself never says «unknown»', (
    tester,
  ) async {
    await openApp(tester);
    await tap(tester, find.text('Слово'), 'the capture tab');

    // A word the bundle has never heard of: `CaptureRepository.captureManual`
    // files it under `part_of_speech = 'unknown'`, which is a placeholder and
    // not a fact about the word.
    await tester.enterText(find.byType(TextField).first, 'chiringuito');
    await waitFor(
      tester,
      find.text('НЕТ В СЛОВАРЕ — НАПИШИТЕ ПЕРЕВОД САМИ'),
      'the manual translation field',
    );
    await tester.enterText(find.byType(TextField).at(1), 'пляжный бар');
    await settle(tester, frames: 4);
    await tap(tester, find.text('Сохранить в инбокс'), 'the save button');

    // Route one into the card: the Инбокс row.
    await tap(tester, find.text('Инбокс'), 'the Инбокс tab');
    await tap(tester, find.text('chiringuito'), 'the chiringuito row');
    await waitFor(tester, find.text('ЗНАЧЕНИЯ'), 'the word card');
    expect(
      find.text('unknown'),
      findsNothing,
      reason:
          'the card printed the internal placeholder «unknown» as this '
          'word\'s part of speech, in a Russian UI',
    );
    expect(find.text('пляжный бар'), findsOneWidget);
    expectNoErrors(tester, 'the word card of a captured word');

    // Promote it, and reach the same card by the other route.
    await tap(tester, find.byType(BackButton), 'back');
    await tester.drag(find.text('chiringuito'), const Offset(300, 0));
    await waitFor(tester, find.text('Инбокс пуст.'), 'the emptied Инбокс');

    await tap(tester, find.text('Словарь'), 'the Словарь tab');
    await search(tester, 'chiringuito');
    await tap(tester, find.text('chiringuito'), 'the chiringuito row');
    await waitFor(tester, find.text('ЗНАЧЕНИЯ'), 'the word card');
    expect(
      find.text('unknown'),
      findsNothing,
      reason: 'the placeholder is still on the card reached from «Словарь»',
    );
    expect(find.text('в словаре'), findsOneWidget);
    expectNoErrors(tester, 'the word card from «Словарь»');
  });

  testWidgets('«unknown» is a placeholder, not a part of speech', (
    tester,
  ) async {
    // The unit behind the screen assertions above, so a regression names the
    // cause rather than a missing widget.
    expect(partOfSpeechLabel('unknown'), '');
    expect(partOfSpeechLabel('adj|noun'), 'adj · noun');
    expect(partOfSpeechLabel('noun|unknown'), 'noun');
    expect(partOfSpeechLabel(''), '');
  });

  testWidgets('the bundle browser hides what you already own', (tester) async {
    await openDictionary(tester);
    await tap(tester, find.text('Все слова'), 'the «Все слова» segment');
    await waitFor(tester, find.text('В инбокс'), 'the browser rows');

    // The bundle and the user database are two separate SQLite files with no
    // ATTACH between them, so this exclusion is done in memory against a key
    // built two ways. `casa` is an A1 word, imported by test 1; the row
    // count check above already proves the list is showing the bundle and
    // not an empty one.
    expect(
      find.text('casa'),
      findsNothing,
      reason: 'the browser offered a word the user already has',
    );

    // «я это уже знаю» — a dismissal that has to stick. `dibujo` is A2, so it
    // is genuinely not owned by the imported A1 level.
    await search(tester, 'dibujo');
    await waitFor(tester, find.text('dibujo'), 'the searched row');
    await tap(tester, find.text('я это уже знаю'), 'the dismiss action');
    await waitFor(
      tester,
      find.textContaining('вы это уже знаете'),
      'the dismissal confirmation',
    );
    expectNoErrors(tester, 'dismissing a bundle word');

    await search(tester, '');
    await waitFor(tester, find.text('В инбокс'), 'the browser again');
    expect(
      find.text('dibujo'),
      findsNothing,
      reason: 'a dismissed word came back as soon as the list reloaded',
    );

    // «В инбокс» — the normal capture path, from the browser.
    await search(tester, 'gastar');
    await waitFor(tester, find.text('gastar'), 'the gastar row');
    await tap(tester, find.text('В инбокс'), 'the add action');
    await waitFor(
      tester,
      find.textContaining('«gastar» — в инбоксе'),
      'the capture confirmation',
    );
    expectNoErrors(tester, 'adding a bundle word');

    await tap(tester, find.text('Инбокс'), 'the Инбокс tab');
    await waitFor(tester, find.text('gastar'), 'gastar in the Инбокс');
  });

  testWidgets('the bundle browser answers a Russian query too', (tester) async {
    await openDictionary(tester);
    await tap(tester, find.text('Все слова'), 'the «Все слова» segment');
    await waitFor(tester, find.text('В инбокс'), 'the browser rows');

    // «Словарь» has ONE search field across both segments and a Russian
    // speaker's phone sits in the Cyrillic layout, so this is what gets typed.
    // The bundle holds `frigorífico` and `nevera`, both A2 — not part of the
    // imported A1 level, so neither is excluded — and the Spanish-prefix scan
    // that used to be the only search here can never match a Cyrillic string.
    await search(tester, 'холодильник');
    await waitFor(
      tester,
      inList('frigorífico'),
      'a Spanish word found by its Russian meaning',
    );
    expect(inList('nevera'), findsOneWidget);
    expect(
      find.text('Ничего не нашлось'),
      findsNothing,
      reason: 'the browser denied knowing a word that is in the bundle',
    );
    expectNoErrors(tester, 'searching the bundle in Russian');

    // And the row found this way is a real row: it can be captured.
    await tap(tester, find.text('В инбокс').first, 'the add action');
    await waitFor(
      tester,
      find.textContaining('в инбоксе'),
      'the capture confirmation',
    );
    expectNoErrors(tester, 'capturing a reverse-found word');

    // A query that genuinely is not there still says so, from either side.
    await search(tester, 'абракадабра');
    await waitFor(tester, find.text('Ничего не нашлось'), 'the honest miss');
  });

  testWidgets('the browser notices a word caught on another tab', (
    tester,
  ) async {
    await openDictionary(tester);
    await tap(tester, find.text('Все слова'), 'the «Все слова» segment');
    await waitFor(tester, find.text('В инбокс'), 'the browser rows');

    // `pareja` is A2, so it is genuinely not owned by the imported A1 level.
    await search(tester, 'pareja');
    await waitFor(tester, inList('pareja'), 'the pareja row');

    // Catch it the ordinary way, on the capture tab. Both segments of «Словарь»
    // are kept alive on purpose, so this is the case where the browser is asked
    // to notice something that happened somewhere else: its exclusion set used
    // to be read once, when it opened, and never again.
    await tap(tester, find.text('Слово'), 'the capture tab');
    await tester.enterText(find.byType(TextField).first, 'pareja');
    await waitFor(tester, find.text('пара, партнёр'), 'the looked-up sense');
    await tap(tester, find.text('пара, партнёр'), 'the sense tile');
    await waitFor(
      tester,
      find.textContaining('«pareja» — в инбоксе'),
      'the capture confirmation',
    );

    // Same search, still in the field on «Словарь»'s own screen: the
    // exclusion set changed underneath it while it was not even mounted.
    await tap(tester, find.text('Словарь'), 'the Словарь tab');
    expect(
      inList('pareja'),
      findsNothing,
      reason:
          'the browser is still offering «pareja» for a word the user caught '
          'a moment ago on the next tab',
    );

    // And it did not answer by going blank: clearing the search shows the
    // rest of the unowned bundle is still there.
    await search(tester, '');
    await waitFor(tester, find.text('В инбокс'), 'the browser again');
    expectNoErrors(tester, 'the browser after a capture elsewhere');
  });

  testWidgets('a word you remove is offered by the browser again', (
    tester,
  ) async {
    await openDictionary(tester);
    // Open the browser first, so it is holding a page computed while `casa` was
    // still owned — which is the state the bug lived in.
    await tap(tester, find.text('Все слова'), 'the «Все слова» segment');
    await waitFor(tester, find.text('В инбокс'), 'the browser rows');
    await tap(tester, find.text('Мои слова'), 'the «Мои слова» segment');

    await search(tester, 'casa');
    await tap(tester, find.text('casa'), 'the casa row');
    await waitFor(tester, find.text('ЗНАЧЕНИЯ'), 'the senses section');

    // «Убрать» soft-deletes the units and keeps the reference rows, and
    // `capturedLemmaKeys` is keyed on a LIVE unit precisely so that a word the
    // user put down is on offer again — otherwise the only way back to it is to
    // spell it into the capture field, which is what the browser exists to
    // spare them.
    await tapOnCard(tester, find.text('Убрать'), 'the remove action');
    await waitFor(tester, find.textContaining('«casa» убрано'), 'the removal');
    await tap(tester, find.byType(BackButton), 'back');

    // Straight back to the browser, with the query untouched — no reload is
    // triggered by anything the user does here.
    await tap(tester, find.text('Все слова'), 'the «Все слова» segment');
    // `inList`, not `find.text`: the query «casa» is still sitting in the search
    // field, and `find.text` matches an `EditableText` too. Unambiguous because
    // the only other list on screen is the collection, whose «casa» row is the
    // one that was just removed — the bundle's `casar`, `casado` and `casi` do
    // not answer to this finder.
    await waitFor(
      tester,
      inList('casa'),
      'the removed word back on offer in «Все слова»',
    );
    expect(inList('casa'), findsOneWidget);
    expect(find.text('В инбокс'), findsWidgets);
    expectNoErrors(tester, 'the browser after a removal');
  });

  testWidgets('nothing was written to the on-device error log', (tester) async {
    await boot(tester);

    // `takeException` cannot see any of this. Every write on the word card and
    // every action in the bundle browser CATCHES its own failure, shows
    // «Что-то пошло не так» for two seconds and records the trace here — which
    // is the whole of this product's error reporting. So the walk above can
    // leave a trail of silently-failed writes and still pass every assertion in
    // this file; the log is the only place that shows.
    final log = ErrorLog.installed!;
    await log.flush();
    final entries = ErrorLog.splitEntries(await log.read());

    expect(
      entries,
      isEmpty,
      reason:
          'the walk above recorded ${entries.length} failure(s) that the '
          'screens swallowed:\n${entries.join('\n\n')}',
    );
  });
}

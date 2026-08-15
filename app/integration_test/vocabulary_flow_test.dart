import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/diagnostics/error_log.dart';
import 'package:palabra/src/features/vocabulary/word_card_screen.dart';

/// Drives «Словарь», the word card and the bundle browser with real taps.
///
/// The unit and widget suites for this feature all call `VocabularyRepository`
/// or mount one screen with a hand-built row. Both of the defects this file was
/// written for survived that: they live in what the SCREEN does with an empty
/// result and with a placeholder string, so nothing that stops short of tapping
/// the chip or opening the card can see them.
///
/// The whole file is one run against one database. Test 1 imports the seed and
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
    await tester.enterText(find.byType(TextField).first, query);
    // Longer than the field's 180ms debounce, plus the query behind it.
    await settle(tester, frames: 12);
  }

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

  /// Boots, and on the first test of the run imports the 500-word seed and
  /// promotes all of it — the path a first-time user actually walks.
  Future<void> openApp(WidgetTester tester) async {
    await boot(tester);

    final seed = find.text('500 самых частых из учебников A1–A2');
    if (seed.evaluate().isNotEmpty) {
      await tap(tester, seed, 'the 500-word seed button');
      // The import spawns an isolate and writes ~1200 rows.
      await waitFor(
        tester,
        find.byType(NavigationBar),
        'the shell after the seed import',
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

  Future<void> openDictionary(WidgetTester tester) async {
    await openApp(tester);
    await tap(tester, find.text('Словарь'), 'the Словарь tab');
  }

  testWidgets('the imported seed lands in «Словарь» as one row per word', (
    tester,
  ) async {
    await openDictionary(tester);

    // 496 of the 500 ranks carry a usable gloss; the other four are skipped by
    // the importer. The number is the ARCHIVE's, not the filter's.
    await waitFor(
      tester,
      find.text('СЛОВАРЬ — 496 слов'),
      'the collection header',
    );
    expectNoErrors(tester, 'opening «Словарь»');

    // One row per LEMMA: a promoted verb owns seven units and must still be one
    // line. `jugar` is rank 57 and its six presente forms were created by the
    // promotion above.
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

    // ё/е: «Счёт» has to be findable by someone typing «счет», which is what
    // every Russian keyboard produces.
    await search(tester, 'счет');
    await waitFor(tester, find.text('cuenta'), '«cuenta» from «счет»');

    // And the same word typed WITH the ё.
    await search(tester, 'счёт');
    await waitFor(tester, find.text('cuenta'), '«cuenta» from «счёт»');

    // Spanish accents: `día` is rank 11 and nobody types the accent.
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
      find.text('СЛОВАРЬ — 496 слов'),
      'the collection header',
    );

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
            'archive holds 496 words',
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

    // The timeline. The seed import records one encounter, on the textbook.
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
    // built two ways. `casa` is rank 6 and was imported by test 1.
    expect(
      find.text('casa'),
      findsNothing,
      reason: 'the browser offered a word the user already has',
    );
    // And it is genuinely showing the bundle, not an empty list: `dibujo` is
    // rank 501 — the first word past the imported slice.
    await waitFor(tester, find.text('dibujo'), 'the first unowned word');

    // «я это уже знаю» — a dismissal that has to stick.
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
    // The bundle holds `frigorífico` (rank 712) and `nevera` (739) — outside
    // the imported slice, so neither is excluded — and the Spanish-prefix scan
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

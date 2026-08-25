import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:palabra/src/app.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// First run and capture, driven the way a person drives them: real taps on a
/// real device, with the real software keyboard up.
///
/// Everything here failed on a device while the unit and widget suite was green,
/// and every case names why the green suite could not see it:
///
///  * the tab bar is behind the software keyboard, which a widget test can
///    still tap through;
///  * the draft translation belonged to the screen rather than to the word, so
///    it survived a change of query — a pure function was never asked twice;
///  * the translation typed on a second capture was dropped by the repository
///    call, which the repository's own test never made twice;
///  * an unreadable on-disk dictionary copy could not be repaired, because the
///    stamp beside it still said "current" — and no test ever ran boot twice
///    against a broken file.
///
/// Run it against a booted simulator or a wired phone:
///
///     flutter test integration_test/capture_flow_test.dart -d <device-id>
///
/// Nothing skips itself. Every precondition a case needs — the shell, an empty
/// slot for a word, a first-run gate, a corrupt bundle — is created here.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Pumps in bounded steps rather than settling.
  ///
  /// `pumpAndSettle` never returns while the capture field's caret is blinking,
  /// and the capture field is the home screen.
  Future<void> settle(WidgetTester tester, {int frames = 30}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Every string currently rendered, for assertions about what the user sees.
  String screen(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
      .join(' | ');

  /// The software keyboard's height in logical pixels, as the OS reports it.
  double keyboardHeight(WidgetTester tester) =>
      tester.view.viewInsets.bottom / tester.view.devicePixelRatio;

  bool fieldHasFocus(WidgetTester tester) =>
      tester
          .widget<TextField>(find.byType(TextField).first)
          .focusNode
          ?.hasFocus ??
      false;

  PalabraServices servicesOf(WidgetTester tester) =>
      AppScope.of(tester.element(find.byType(MaterialApp)));

  /// Boots the real app and leaves it in the shell, taking the own-words path
  /// through the first-run gate if this device has never been past it.
  ///
  /// A key on every pump, because `PalabraApp` boots once per State: without it
  /// a second `pumpWidget` reuses the old service graph and nothing that
  /// happened on disk in between is read again.
  Future<void> boot(WidgetTester tester, {String at = 'boot'}) async {
    await tester.pumpWidget(PalabraApp(key: ValueKey(at)));
    await settle(tester);

    final ownWords = find.text('Начну со своих слов');
    if (ownWords.evaluate().isNotEmpty) {
      await tester.tap(ownWords.first, warnIfMissed: false);
      await settle(tester, frames: 40);
    }
    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason: 'the app did not reach the shell at «$at»',
    );
  }

  /// Removes [words] and everything hanging off them from the user database.
  ///
  /// The capture cases below assert what happens when a word is filed, so each
  /// has to start from a device that does not already hold it — including a
  /// device that ran this file an hour ago. Hard deletes in foreign-key order,
  /// because a soft delete still occupies the unique index capture dedupes on.
  Future<void> forget(WidgetTester tester, List<String> words) async {
    final db = servicesOf(tester).db;
    for (final word in words) {
      const unitsOfWord =
          'SELECT u.id FROM learning_units u '
          'JOIN senses s ON s.id = u.sense_id '
          'JOIN lemmas l ON l.id = s.lemma_id WHERE l.text = ?';
      const sensesOfWord =
          'SELECT s.id FROM senses s '
          'JOIN lemmas l ON l.id = s.lemma_id WHERE l.text = ?';

      for (final statement in [
        'DELETE FROM sources WHERE learning_unit_id IN ($unitsOfWord)',
        'DELETE FROM review_logs WHERE learning_unit_id IN ($unitsOfWord)',
        'DELETE FROM learning_units WHERE sense_id IN ($sensesOfWord)',
        'DELETE FROM learning_units WHERE conjugation_form_id IN ('
            'SELECT c.id FROM conjugation_forms c '
            'JOIN lemmas l ON l.id = c.lemma_id WHERE l.text = ?)',
        'DELETE FROM example_sentences WHERE sense_id IN ($sensesOfWord)',
        'DELETE FROM senses WHERE lemma_id IN '
            '(SELECT id FROM lemmas WHERE text = ?)',
        'DELETE FROM conjugation_forms WHERE lemma_id IN '
            '(SELECT id FROM lemmas WHERE text = ?)',
        'DELETE FROM lemmas WHERE text = ?',
      ]) {
        await db.customStatement(statement, [word]);
      }
    }
    await settle(tester, frames: 5);
  }

  Future<void> type(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField).first, query);
    // Longer than the 180ms debounce, plus the lookup itself.
    await settle(tester, frames: 12);
  }

  // ---------------------------------------------------------------------------

  testWidgets(
    'the rest of the app is reachable from the launch screen, keyboard and all',
    (tester) async {
      await boot(tester, at: 'reachability');

      // NOTHING owns the keyboard on arrival, and that is now the first half of
      // the fix. The capture field is the launch DESTINATION, not a focused
      // cursor: the app used to open with the OS keyboard already up, and
      // Flutter's Scaffold lays the tab bar out underneath it — measured on an
      // iPhone 17 Pro, keyboard from y=566 with the tab bar at 810–874 — so
      // «Сегодня», «Инбокс» and «Словарь» could not be seen or tapped at all on
      // the very first screen of the app.
      expect(
        fieldHasFocus(tester),
        isFalse,
        reason: 'the app opened behind a keyboard nobody asked for',
      );
      expect(
        keyboardHeight(tester),
        0,
        reason: 'the OS keyboard is up on the launch frame',
      );
      await tester.tap(find.text('Инбокс').first, warnIfMissed: false);
      await settle(tester, frames: 20);
      expect(
        find.text('Разобрать всё'),
        findsWidgets,
        reason: 'the tab bar is not usable from a freshly launched app',
      );
      await tester.tap(find.text('Слово').first, warnIfMissed: false);
      await settle(tester, frames: 20);

      // The second half. Once the user DOES ask for the keyboard — which is the
      // whole point of this screen — the tab bar goes behind it again, and the
      // one gesture an iPhone user has for that has to work.
      await tester.tap(find.byType(TextField).first, warnIfMissed: false);
      await settle(tester, frames: 20);
      expect(
        fieldHasFocus(tester),
        isTrue,
        reason: 'tapping the capture field did not focus it',
      );

      final covered = keyboardHeight(tester);
      final bar = tester.getRect(find.byType(NavigationBar));
      final height =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      if (covered > 0) {
        expect(
          bar.bottom,
          greaterThan(height - covered),
          reason:
              'this case is only meaningful while the keyboard covers the '
              'tab bar, and on this device it does not',
        );
      }

      // The one gesture an iPhone user has for this: drag the page. Targeted at
      // the body's `ScrollView` rather than at `Scrollable`, because the first
      // `Scrollable` in this tree is the one inside the capture field's own
      // `EditableText`.
      await tester.drag(
        find.byWidgetPredicate((widget) => widget is ScrollView).first,
        const Offset(0, -160),
      );
      await settle(tester, frames: 20);

      expect(
        fieldHasFocus(tester),
        isFalse,
        reason:
            'dragging the page left the keyboard up, so the tab bar stayed '
            'unreachable — this is the whole defect',
      );
      expect(
        keyboardHeight(tester),
        0,
        reason: 'the OS keyboard is still on screen after the drag',
      );

      // And the bar is now genuinely usable, not merely hit-testable.
      await tester.tap(find.text('Инбокс').first, warnIfMissed: false);
      await settle(tester, frames: 20);
      expect(find.text('Разобрать всё'), findsWidgets);
    },
  );

  testWidgets('a translation belongs to the word it was typed for', (
    tester,
  ) async {
    await boot(tester, at: 'drafts');
    await forget(tester, ['chapuza', 'guiri']);

    // A word the bundle does not know, and a translation for it.
    await type(tester, 'chapuza');
    expect(find.text('НЕТ В СЛОВАРЕ — НАПИШИТЕ ПЕРЕВОД САМИ'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), 'халтура');
    await settle(tester, frames: 6);

    // Second thoughts: another word entirely, saved without a translation.
    await type(tester, 'guiri');
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller?.text,
      isEmpty,
      reason:
          'the translation written for «chapuza» is still in the field '
          'under «guiri»',
    );
    await tester.tap(
      find.text('Сохранить в инбокс').first,
      warnIfMissed: false,
    );
    await settle(tester, frames: 25);

    expect(
      screen(tester),
      isNot(contains('халтура')),
      reason: '«guiri» was filed with the translation of another word',
    );
    expect(screen(tester), contains('guiri'));
    expect(screen(tester), contains('нужен перевод'));
  });

  testWidgets('a translation added on a second capture is kept', (
    tester,
  ) async {
    await boot(tester, at: 'second capture');
    await forget(tester, ['chiringuito']);

    // The capture this screen exists for: a word met without knowing it.
    await type(tester, 'chiringuito');
    await tester.tap(
      find.text('Сохранить в инбокс').first,
      warnIfMissed: false,
    );
    await settle(tester, frames: 25);
    expect(
      screen(tester),
      contains('нужен перевод'),
      reason: 'the untranslated capture did not reach the queue',
    );

    // Later the user finds out what it means and types it in again, which is
    // exactly what «уточните его потом» invites.
    await type(tester, 'chiringuito');
    await tester.enterText(find.byType(TextField).at(1), 'пляжный бар');
    await settle(tester, frames: 6);
    await tester.tap(
      find.text('Сохранить в инбокс').first,
      warnIfMissed: false,
    );
    await settle(tester, frames: 25);

    expect(
      screen(tester),
      contains('пляжный бар'),
      reason: 'the translation typed on the second capture was thrown away',
    );
  });

  testWidgets(
    'the first-run gate imports a level, reports progress and opens the '
    'shell',
    (tester) async {
      // Put the device back to a genuinely empty first run. Emptying the
      // archive as well as the flag is what makes this a real import: with
      // A1's words already present every lemma is «уже было», the loop
      // finishes before a single frame is painted, and a progress bar that
      // never renders would pass an assertion that it moved.
      await boot(tester, at: 'reset for first run');
      final services = servicesOf(tester);
      for (final table in const [
        'sources',
        'review_logs',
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
      await services.settings.setOnboardingSeen(value: false);
      await settle(tester, frames: 10);

      await tester.pumpWidget(PalabraApp(key: const ValueKey('first run')));
      await settle(tester);
      expect(
        find.text('С чего начать'),
        findsOneWidget,
        reason: 'the first-run gate did not come back',
      );

      // A1: ~522 lemmas, enough to cross the importer's progress tick more
      // than once, so the determinate bar this case exists to catch is
      // exercised for real rather than finishing before a frame paints.
      final checkbox = find.byKey(const ValueKey('onboarding-level-A1'));
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox, warnIfMissed: false);
      await settle(tester, frames: 4);

      final started = DateTime.now();
      final start = find.text('Включить выбранные уровни').first;
      await tester.ensureVisible(start);
      await tester.tap(start, warnIfMissed: false);

      // The import runs on a background isolate — the one that used to die
      // with «object is unsendable» the moment a real UI callback was
      // attached to it.
      final progress = <String>{};
      while (DateTime.now().difference(started) < const Duration(seconds: 60)) {
        await tester.pump(const Duration(milliseconds: 16));
        for (final text in tester.widgetList<Text>(find.byType(Text))) {
          final line = text.data;
          if (line != null && line.startsWith('A1:')) {
            progress.add(line);
          }
        }
        if (find.byType(NavigationBar).evaluate().isNotEmpty) break;
      }
      final took = DateTime.now().difference(started);

      expect(
        find.byType(NavigationBar),
        findsOneWidget,
        reason: 'importing A1 never opened the shell (took $took)',
      );
      expect(
        progress.length,
        greaterThan(1),
        reason:
            'the progress line never moved during a $took import, so the bar '
            'was decoration',
      );

      // The queue is read by a watched query, so it lands a frame or two after
      // the gate opens.
      await settle(tester, frames: 30);
      final a1 = servicesOf(tester).dictionary.levelCounts['A1'] ?? 0;
      expect(a1, greaterThan(0), reason: 'the bundle reports no A1 words');
      final counts = await services.triage.watchCounts().first;
      expect(
        counts.total,
        greaterThanOrEqualTo((a1 * 0.9).floor()),
        reason:
            'A1 ($a1 words) landed as only ${counts.total} words in the '
            'queue',
      );
    },
  );

  testWidgets('an unreadable dictionary copy repairs itself instead of '
      'bricking the app', (tester) async {
    await boot(tester, at: 'before corruption');

    // A truncated write or a bad sector, with the stamp beside it still saying
    // «current» — which is what made this unrecoverable: every relaunch read
    // the same broken bytes, «Попробовать снова» could not help, and the only
    // other advice on that screen deletes the archive with the app.
    final support = await getApplicationSupportDirectory();
    final copy = File(p.join(support.path, 'dictionary.sqlite'));
    final stamp = File(p.join(support.path, 'dictionary.stamp'));
    expect(copy.existsSync(), isTrue);
    expect(stamp.existsSync(), isTrue);
    final stamped = stamp.readAsStringSync();
    await copy.writeAsBytes(List.filled(8192, 0), flush: true);
    expect(
      stamp.readAsStringSync(),
      stamped,
      reason: 'the case only bites while the stamp still claims to be current',
    );

    await tester.pumpWidget(
      PalabraApp(key: const ValueKey('after corruption')),
    );
    await settle(tester, frames: 40);

    expect(
      find.text('Не удалось открыть словарь'),
      findsNothing,
      reason:
          'a corrupt copy of a file the app package still holds took the '
          'whole app down',
    );
    expect(find.byType(NavigationBar), findsOneWidget);

    // Repaired, not merely opened: the dictionary has to answer.
    await type(tester, 'casa');
    expect(
      screen(tester),
      contains('дом'),
      reason: 'the bundle opened but holds nothing',
    );
  });
}

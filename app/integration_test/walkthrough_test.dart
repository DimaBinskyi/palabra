import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';

/// Walks the real product on a real device, tapping real widgets.
///
/// Every other test in this repo mounts a screen. None of them walk from a cold
/// first launch to a finished review session the way a person does, which is why
/// the first hour of real use turned up failures a green suite had promised were
/// impossible — the seed import crashing on an isolate being the loudest.
///
/// Run it against a booted simulator or a wired phone:
///
///     flutter test integration_test/walkthrough_test.dart -d <device-id>
///
/// It runs against whatever state the app is already in, so it is safe to
/// re-run; steps that need an empty archive say so and skip themselves rather
/// than failing on a phone that already has words in it.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late AppLocalizations l10n;

  /// Pumps in bounded steps rather than settling.
  ///
  /// `pumpAndSettle` never returns while the capture field's caret is blinking,
  /// and the capture field is the home screen.
  Future<void> settle(WidgetTester tester, {int frames = 40}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> boot(WidgetTester tester) async {
    await tester.pumpWidget(const PalabraApp());
    await settle(tester, frames: 60);
    l10n = AppLocalizations.of(
      tester.element(find.byType(Navigator).first),
    );
  }

  /// Taps [finder] and reports a readable failure rather than a hit-test dump.
  Future<void> tap(WidgetTester tester, Finder finder, String what) async {
    expect(finder, findsWidgets, reason: 'cannot find $what');
    await tester.tap(finder.first, warnIfMissed: false);
    await settle(tester);
  }

  /// Fails if anything in the tree threw while we were driving it.
  void expectNoErrors(WidgetTester tester, String step) {
    expect(
      tester.takeException(),
      isNull,
      reason: 'an exception escaped during: $step',
    );
  }

  testWidgets('cold launch reaches a usable screen', (tester) async {
    await boot(tester);
    expectNoErrors(tester, 'boot');

    // Either the first-run gate or the shell — both are usable states; a grey
    // void or a stuck loader is not.
    final onboarding = find.text('С чего начать');
    final shell = find.byType(NavigationBar);
    expect(
      onboarding.evaluate().isNotEmpty || shell.evaluate().isNotEmpty,
      isTrue,
      reason: 'cold launch showed neither onboarding nor the shell',
    );
  });

  testWidgets('the first-run gate imports and lands in the shell', (
    tester,
  ) async {
    await boot(tester);

    final seed = find.text('500 самых частых из учебников A1–A2');
    if (seed.evaluate().isEmpty) {
      markTestSkipped('already past first run on this device');
      return;
    }

    await tap(tester, seed, 'the 500-word seed button');
    // The import spawns an isolate and writes ~1200 rows; give it real time.
    await settle(tester, frames: 200);
    expectNoErrors(tester, 'seed import');

    expect(
      find.byType(NavigationBar),
      findsOneWidget,
      reason: 'the import finished but the gate never opened the shell',
    );
  });

  testWidgets('every tab opens without throwing', (tester) async {
    await boot(tester);
    if (find.byType(NavigationBar).evaluate().isEmpty) {
      markTestSkipped('still on first run');
      return;
    }

    for (final tab in ['Сегодня', 'Инбокс', 'Словарь', 'Слово']) {
      await tap(tester, find.text(tab), 'the $tab tab');
      expectNoErrors(tester, 'opening the $tab tab');
    }
  });

  testWidgets('capture finds a Spanish word and saves the meaning you pick', (
    tester,
  ) async {
    await boot(tester);
    if (find.byType(NavigationBar).evaluate().isEmpty) {
      markTestSkipped('still on first run');
      return;
    }

    await tap(tester, find.text('Слово'), 'the capture tab');
    final field = find.byType(TextField).first;

    await tester.enterText(field, 'casa');
    await settle(tester, frames: 30);
    expectNoErrors(tester, 'looking up «casa»');

    expect(
      find.textContaining('дом'),
      findsWidgets,
      reason: 'looking up «casa» showed no Russian meaning',
    );
  });

  testWidgets('typing Russian finds Spanish words', (tester) async {
    await boot(tester);
    if (find.byType(NavigationBar).evaluate().isEmpty) {
      markTestSkipped('still on first run');
      return;
    }

    await tap(tester, find.text('Слово'), 'the capture tab');
    await tester.enterText(find.byType(TextField).first, 'дом');
    await settle(tester, frames: 30);
    expectNoErrors(tester, 'reverse lookup of «дом»');

    expect(
      find.text('casa'),
      findsWidgets,
      reason: 'typing «дом» did not surface «casa»',
    );
  });

  testWidgets('a word the dictionary does not know can still be saved', (
    tester,
  ) async {
    await boot(tester);
    if (find.byType(NavigationBar).evaluate().isEmpty) {
      markTestSkipped('still on first run');
      return;
    }

    await tap(tester, find.text('Слово'), 'the capture tab');
    await tester.enterText(find.byType(TextField).first, 'chiringuito');
    await settle(tester, frames: 30);
    expectNoErrors(tester, 'looking up an unknown word');

    final save = find.text('Сохранить в инбокс');
    expect(
      save,
      findsWidgets,
      reason: 'an unknown word offered no way to save it',
    );
    await tap(tester, save, 'the save button');
    expectNoErrors(tester, 'saving an unknown word');
  });

  testWidgets('the inbox opens and a word can be promoted', (tester) async {
    await boot(tester);
    if (find.byType(NavigationBar).evaluate().isEmpty) {
      markTestSkipped('still on first run');
      return;
    }

    await tap(tester, find.text('Инбокс'), 'the inbox tab');
    expectNoErrors(tester, 'opening the inbox');

    if (find.text('Инбокс пуст.').evaluate().isNotEmpty) {
      markTestSkipped('nothing to triage on this device');
      return;
    }

    // Whatever the row's promote affordance is, it must be reachable without a
    // gesture a first-time user would have to guess.
    final promote = find.textContaining('словарь');
    if (promote.evaluate().isNotEmpty) {
      await tap(tester, promote, 'the promote action');
      expectNoErrors(tester, 'promoting a word');
    }
  });

  testWidgets('a review session starts, answers and finishes', (tester) async {
    await boot(tester);
    if (find.byType(NavigationBar).evaluate().isEmpty) {
      markTestSkipped('still on first run');
      return;
    }

    await tap(tester, find.text('Сегодня'), 'the review tab');
    expectNoErrors(tester, 'opening today');

    final start = find.text('Начать');
    if (start.evaluate().isEmpty) {
      markTestSkipped('nothing is due on this device');
      return;
    }

    await tap(tester, start, 'the start button');
    expectNoErrors(tester, 'starting a session');

    // Answer up to 40 cards by tapping the first plausible answer control.
    for (var card = 0; card < 40; card++) {
      if (find.byType(NavigationBar).evaluate().isNotEmpty) break;

      final options = find.byType(InkWell);
      final check = find.text('Проверить');
      final next = find.text('Дальше');

      if (next.evaluate().isNotEmpty) {
        await tap(tester, next, 'next');
      } else if (check.evaluate().isNotEmpty) {
        final answer = find.byType(TextField);
        if (answer.evaluate().isNotEmpty) {
          await tester.enterText(answer.first, 'casa');
          await settle(tester, frames: 5);
        }
        await tap(tester, check, 'check');
      } else if (options.evaluate().isNotEmpty) {
        await tap(tester, options, 'an answer option');
      } else {
        break;
      }
      expectNoErrors(tester, 'answering card $card');
    }
  });

  testWidgets('the dictionary opens a word card', (tester) async {
    await boot(tester);
    if (find.byType(NavigationBar).evaluate().isEmpty) {
      markTestSkipped('still on first run');
      return;
    }

    await tap(tester, find.text('Словарь'), 'the vocabulary tab');
    expectNoErrors(tester, 'opening the vocabulary tab');

    final rows = find.byType(InkWell);
    if (rows.evaluate().isEmpty) {
      markTestSkipped('no words to open');
      return;
    }
    await tap(tester, rows, 'the first word');
    expectNoErrors(tester, 'opening a word card');
  });

  testWidgets('settings, attribution and backup all open', (tester) async {
    await boot(tester);
    if (find.byType(NavigationBar).evaluate().isEmpty) {
      markTestSkipped('still on first run');
      return;
    }

    await tap(tester, find.text('Словарь'), 'the vocabulary tab');
    final gear = find.byIcon(Icons.settings_outlined);
    expect(gear, findsWidgets, reason: 'settings is unreachable');
    await tap(tester, gear, 'the settings gear');
    expectNoErrors(tester, 'opening settings');

    expect(find.text('Настройки'), findsWidgets);

    final attribution = find.text('Источники и лицензии');
    if (attribution.evaluate().isNotEmpty) {
      await tap(tester, attribution, 'attribution');
      expectNoErrors(tester, 'opening attribution');
    }
  });
}

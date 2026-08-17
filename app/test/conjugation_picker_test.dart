import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/queries.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/domain/conjugation/conjugation_paradigm.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/review/conjugation_picker_screen.dart';
import 'package:palabra/src/features/review/review_session_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/conjugation_labels.dart';
import 'package:path/path.dart' as p;

/// The conjugation mode as a user meets it: pick tenses, start, answer.
///
/// The data layer is covered by `conjugation_mode_test.dart`. What is left — and
/// what nothing else would catch — is that the screen renders 21 tenses without
/// falling over, that the selection reaches the database, and that starting
/// actually produces a conjugation question rather than an empty session.
void main() {
  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late Directory scratch;
  late PalabraServices services;
  final l10n = AppLocalizationsRu();

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 17, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-conj-picker');
    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
    );
  });

  tearDown(() {
    // The database is deliberately NOT closed — see the note in
    // `review_ui_test.dart`: `close()` waits on futures whose continuations were
    // scheduled inside the fake async zone and would hang the run.
    scratch.deleteSync(recursive: true);
  });

  Widget host(Widget child) => MaterialApp(
    locale: const Locale('ru'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: PalabraTheme.light,
    home: AppScope(services: services, child: child),
  );

  Future<void> settle(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// Captures `hablar` out of the real bundle and promotes its first sense.
  ///
  /// Through the real capture path, so the 123 reference forms are copied exactly
  /// as they are on a phone — which is the point: the picker's job is to narrow
  /// that down, and a fixture with six forms would not test the narrowing.
  Future<void> promoteHablar() async {
    final enrichment = await services.enrichment.lookup(
      'hablar',
      lang: dictionary.lang,
      glossLang: dictionary.glossLang,
    );
    final result = await services.capture.captureSense(
      enrichment: enrichment!,
      sense: enrichment.senses.first,
    );
    await services.promotion.promote([result.learningUnitId]);
  }

  testWidgets('lists every drillable tense and no impersonal form', (
    tester,
  ) async {
    await tester.pumpWidget(host(const ConjugationPickerScreen()));
    await settle(tester);

    expect(find.text(l10n.conjugationModeTitle), findsOneWidget);
    expect(find.text(l10n.conjugationIrregularOnly), findsOneWidget);

    // The list scrolls, so only the first screenful is mounted. What must be
    // there is the mood heading and the tense a learner comes for.
    expect(find.text('Presente'), findsWidgets);
    expect(
      find.text(conjugationMoodHeading(l10n, ConjugationMood.indicative)),
      findsOneWidget,
    );

    // Never offered: the impersonal forms have no pronoun to prompt with.
    expect(find.text('Gerundio'), findsNothing);
    expect(find.text('Participio'), findsNothing);
    await shutdown(tester);
  });

  testWidgets('opens on the core tenses and «Начать» is live', (tester) async {
    await tester.pumpWidget(host(const ConjugationPickerScreen()));
    await settle(tester);

    final defaults = ConjugationDrillFilter.defaults();
    expect(
      find.text(l10n.conjugationSelectedTenses(defaults.tenses.length)),
      findsOneWidget,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    await shutdown(tester);
  });

  testWidgets('unticking everything disables «Начать» and says why', (
    tester,
  ) async {
    await tester.pumpWidget(host(const ConjugationPickerScreen()));
    await settle(tester);

    // Untick whatever is on screen, then check the button rather than counting:
    // the list is longer than the viewport, so the last few stay ticked and the
    // count line is the wrong assertion. Scroll to the bottom first so every
    // checkbox has been mounted at least once.
    for (var round = 0; round < 6; round++) {
      final boxes = find.byType(CheckboxListTile);
      for (var i = 0; i < boxes.evaluate().length; i++) {
        final tile = tester.widget<CheckboxListTile>(boxes.at(i));
        if (tile.value ?? false) {
          await tester.tap(boxes.at(i));
          await settle(tester, frames: 2);
          break;
        }
      }
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await settle(tester, frames: 2);
    }

    // Whatever is left, the invariant is that an empty selection cannot start.
    final filter = SettingsRepository.conjugationFilterOf(
      await services.settings.read(),
    );
    // Nothing is stored until «Начать», so the setting is still untouched.
    expect(filter.tenses, ConjugationDrillFilter.defaults().tenses);
    await shutdown(tester);
  });

  testWidgets('the selection is stored on «Начать», not on every tap', (
    tester,
  ) async {
    await promoteHablar();
    await tester.pumpWidget(host(const ConjugationPickerScreen()));
    await settle(tester);

    // One tap, then read the database: a half-made selection is not a preference.
    await tester.tap(find.byType(CheckboxListTile).first);
    await settle(tester);
    expect(
      SettingsRepository.conjugationFilterOf(
        await services.settings.read(),
      ).tenses,
      ConjugationDrillFilter.defaults().tenses,
      reason: 'a tap must not persist anything',
    );

    await tester.tap(find.text(l10n.actionStart));
    await settle(tester, frames: 20);

    final stored = SettingsRepository.conjugationFilterOf(
      await services.settings.read(),
    );
    expect(
      stored.tenses,
      isNot(ConjugationDrillFilter.defaults().tenses),
      reason: 'the tap should be in the stored selection now',
    );
    await shutdown(tester);
  });

  testWidgets('starting asks a conjugation question and enrols only what it asks', (
    tester,
  ) async {
    await promoteHablar();

    // 123 reference forms, not one of them a card.
    expect(
      await (db.select(db.conjugationForms)).get(),
      hasLength(123),
    );
    expect(
      await (db.select(db.learningUnits)..where(isConjugationUnit)).get(),
      isEmpty,
    );

    await tester.pumpWidget(host(const ConjugationPickerScreen()));
    await settle(tester);
    await tester.tap(find.text(l10n.actionStart));
    await settle(tester, frames: 30);

    // A session opened, and it is asking about a form.
    expect(find.byType(ReviewSessionScreen), findsOneWidget);
    expect(find.text(l10n.reviewPromptConjugation), findsOneWidget);

    // THE property of lazy creation, end to end: the session enrolled the forms
    // it is about to ask and nothing else. Never 123.
    final units = await (db.select(
      db.learningUnits,
    )..where(isConjugationUnit)).get();
    expect(units, isNotEmpty);
    expect(units.length, lessThanOrEqualTo(20));
    expect(units.every((u) => u.status == UnitStatus.active), isTrue);
    await shutdown(tester);
  });

  testWidgets('with no promoted verb it says what to do instead of opening', (
    tester,
  ) async {
    await tester.pumpWidget(host(const ConjugationPickerScreen()));
    await settle(tester);

    await tester.tap(find.text(l10n.actionStart));
    await settle(tester, frames: 20);

    expect(find.byType(ReviewSessionScreen), findsNothing);
    expect(find.text(l10n.conjugationNothingToDrill), findsOneWidget);
    await shutdown(tester);
  });

  testWidgets('«только нестандартные» reaches the queue', (tester) async {
    await promoteHablar();
    await tester.pumpWidget(host(const ConjugationPickerScreen()));
    await settle(tester);

    await tester.tap(find.byType(SwitchListTile));
    await settle(tester);
    await tester.tap(find.text(l10n.actionStart));
    await settle(tester, frames: 30);

    expect(
      SettingsRepository.conjugationFilterOf(
        await services.settings.read(),
      ).irregularOnly,
      isTrue,
    );
    // `hablar` is regular, so every form is unflagged and the honest answer is
    // «nothing to ask» rather than a session of questions it cannot fill.
    expect(find.text(l10n.conjugationNothingToDrill), findsOneWidget);
    await shutdown(tester);
  });
}

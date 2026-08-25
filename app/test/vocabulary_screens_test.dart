import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/vocabulary/bundle_browse_screen.dart';
import 'package:palabra/src/features/vocabulary/dictionary_screen.dart';
import 'package:palabra/src/features/vocabulary/word_card_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/spanish_text.dart';
import 'package:path/path.dart' as p;

/// «Словарь», the word card and the bundle browser, driven against the REAL
/// shipped dictionary and an in-memory user database.
///
/// Every fixture below is a word that actually exists in `dictionary.sqlite` at
/// the rank quoted, because the claims being tested are claims about the shipped
/// artifact: that a promoted verb is ONE row and not seven, that a Russian
/// speaker can find their own word by typing Russian, and that the browser stops
/// offering words the user already has.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late Directory scratch;
  late PalabraServices services;
  late _FakeTtsEngine speech;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-vocabulary');
    speech = _FakeTtsEngine();

    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      // `androidProbe: true` picks the `isLanguageInstalled` branch, which is
      // the one that answers "can this phone speak Spanish OFFLINE".
      tts: TtsService(engine: speech, androidProbe: true),
    );
  });

  tearDown(() {
    // The database is deliberately not closed — see [shutdown].
    scratch.deleteSync(recursive: true);
  });

  /// Captures one sense of [word] through the real enrichment path.
  Future<CaptureResult> capture(String word, {int senseIndex = 0}) async {
    final enrichment = await services.enrichment.lookup(
      word,
      lang: dictionary.lang,
      glossLang: dictionary.glossLang,
    );
    expect(enrichment, isNotNull, reason: '$word must be in the bundle');
    return services.capture.captureSense(
      enrichment: enrichment!,
      sense: enrichment.senses[senseIndex],
    );
  }

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: PalabraTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: AppScope(services: services, child: child),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Pumps a bounded number of frames instead of settling.
  ///
  /// `pumpAndSettle` cannot be used on any of these screens: the search field
  /// and every gloss dialog own focus, a blinking caret schedules a frame
  /// forever, and "settled" never arrives — the run stalls until pumpAndSettle's
  /// own ten-minute budget expires. The 100ms step also clears `PalabraAsync`'s
  /// 150ms quiet period and the 180ms search debounce.
  Future<void> pumpFrames(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Tears the tree down at the end of a test.
  ///
  /// The database is deliberately NOT closed, here or in `tearDown`:
  /// `db.close()` waits on futures whose continuations were scheduled inside
  /// `testWidgets`'s fake async zone, nothing drains that zone again after the
  /// body returns, and the whole run hangs with no failure printed. Every
  /// database here is in-memory and dies with the process.
  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // ONE millisecond, not zero: drift defers its stream-store cleanup onto a
    // zero-duration timer when the last subscription is cancelled, and `pump()`
    // with no duration does not fire it.
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// Every Spanish word currently rendered, in list order.
  List<String> spanishWords(WidgetTester tester) => tester
      .widgetList<SpanishText>(find.byType(SpanishText))
      .map((widget) => widget.text)
      .toList();

  group('Словарь', () {
    testWidgets('a promoted verb is ONE row carrying ONE unit', (
      tester,
    ) async {
      final hablar = await capture('hablar');
      await services.promotion.promote([hablar.learningUnitId]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);

      // A user thinks «у меня 1 слово», and the row must agree. This used to
      // read «7 единиц» — the sense plus six cascaded presente forms; promotion
      // creates one unit now, and the paradigm carries no cards until it is
      // drilled.
      expect(spanishWords(tester), ['hablar']);
      expect(find.text(l10n.dictionaryHeader(l10n.wordsCount(1))), findsOne);
      expect(find.textContaining(l10n.unitsCount(1)), findsOne);
      await shutdown(tester);
    });

    testWidgets('search finds a word by its Russian gloss and unaccented', (
      tester,
    ) async {
      // «дерево», «матем. дерево», «мачта» — rank 1152 in the shipped bundle.
      final arbol = await capture('árbol');
      final casa = await capture('casa');
      // «Словарь» is active plus suspended: a captured word is still in the
      // Инбокс and is deliberately not in the collection yet.
      await services.promotion.promote([
        arbol.learningUnitId,
        casa.learningUnitId,
      ]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);
      expect(spanishWords(tester), hasLength(2));

      // Typed without the accent, which is how a phone in the Cyrillic layout
      // produces Spanish: `word_folded` is what makes this match at all.
      await tester.enterText(find.byType(TextField).first, 'arbol');
      await pumpFrames(tester);
      expect(spanishWords(tester), ['árbol']);

      // And from the other side. A user's mental index of their own vocabulary
      // is Russian — «дерево» is what they type when `árbol` will not come.
      await tester.enterText(find.byType(TextField).first, 'дерево');
      await pumpFrames(tester);
      expect(spanishWords(tester), ['árbol']);

      await tester.enterText(find.byType(TextField).first, 'ничего');
      await pumpFrames(tester);
      expect(find.text(l10n.dictionaryNothingFound), findsOne);
      // The single most likely moment a user wants to catch a word is a miss in
      // their own dictionary.
      expect(find.text(l10n.dictionaryCatchThisWord), findsOne);
      await shutdown(tester);
    });

    testWidgets('«Все слова» switches to the bundle without leaving the tab', (
      tester,
    ) async {
      // Taller than this file's other cases: the level and topic filter rows
      // now sit above the list in this segment too, and at the default test
      // canvas they push the third row below the fold before this test even
      // gets to assert on it.
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final casa = await capture('casa');
      await services.promotion.promote([casa.learningUnitId]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);
      expect(spanishWords(tester), ['casa']);

      await tester.tap(find.text(l10n.dictionarySegmentAll));
      await pumpFrames(tester);

      // The bundle, by subtitle frequency, with `casa` (rank 86 — nowhere
      // near the head) excluded because the user already has it.
      expect(spanishWords(tester).take(3), ['de', 'que', 'el']);
      expect(find.text(l10n.bundleAlreadyKnow), findsWidgets);
      await shutdown(tester);
    });

    testWidgets('renders at 3x text scale without overflowing', (tester) async {
      final long = await capture('electrodoméstico');
      await services.promotion.promote([long.learningUnitId]);

      await pump(tester, const DictionaryScreen(), textScale: 3);
      await pumpFrames(tester);

      // The app bar's bottom is one of the few boxes in Flutter that cannot
      // size itself to its child, so a search field at 3x is exactly where a
      // constant height would blow up.
      expect(tester.takeException(), isNull);
      await shutdown(tester);
    });
  });

  group('карточка слова', () {
    testWidgets('promoting sense #2 creates a unit for that sense only', (
      tester,
    ) async {
      // `hora` — rank 31, a noun with exactly two senses, so nothing cascades
      // and the second «Учить это значение» on screen is unambiguous.
      final hora = await capture('hora');
      await services.promotion.promote([hora.learningUnitId]);

      await pump(tester, WordCardScreen(lemmaId: hora.lemmaId));
      await pumpFrames(tester);

      // Sense 0 is scheduled, so it offers «Отложить»; only the untaken meaning
      // offers to be learned. THIS IS THE ONLY PLACE PER-SENSE PROMOTION EXISTS
      // — an Inbox row only ever exposes sense 0.
      expect(find.text(l10n.wordCardPromoteSense), findsOne);
      await tester.tap(find.text(l10n.wordCardPromoteSense));
      await pumpFrames(tester);

      final senses = await (db.select(db.senses)
            ..orderBy([(s) => OrderingTerm.asc(s.orderIndex)]))
          .get();
      final units = await db.select(db.learningUnits).get();
      expect(units, hasLength(2));

      final created = units.firstWhere((u) => u.id != hora.learningUnitId);
      expect(created.senseId, senses[1].id);
      expect(created.kind, UnitKind.sense);
      expect(created.status, UnitStatus.active);
      await shutdown(tester);
    });

    testWidgets('editing a gloss marks it as the user\'s and offers revert', (
      tester,
    ) async {
      final casa = await capture('casa');
      final before = await (db.select(
        db.senses,
      )..where((s) => s.id.equals(casa.senseId))).getSingle();

      await pump(tester, WordCardScreen(lemmaId: casa.lemmaId));
      await pumpFrames(tester);
      expect(find.text(l10n.wordCardRestoreOriginal), findsNothing);

      await tester.tap(find.text(l10n.wordCardEditGloss).first);
      await pumpFrames(tester, frames: 4);
      await tester.enterText(find.byType(TextField).first, 'дом, жильё');
      await tester.tap(find.text(l10n.actionSave));
      await pumpFrames(tester);

      final after = await (db.select(
        db.senses,
      )..where((s) => s.id.equals(casa.senseId))).getSingle();
      expect(after.gloss, 'дом, жильё');
      // The one-way flip. It marks a row a future bundle upgrade must not
      // overwrite, and stops the attribution screen claiming Wiktionary
      // provenance for a sentence the user wrote.
      expect(after.dataSource, DataSource.user);
      // The dictionary's reading exists nowhere else once this row is
      // overwritten, which is the whole reason the column is there.
      expect(after.originalGloss, before.gloss);

      // The marker shares its line with the unit's status: «в инбоксе · ваш
      // перевод».
      expect(find.textContaining(l10n.wordCardYourTranslation), findsOne);
      expect(find.text(l10n.wordCardRestoreOriginal), findsOne);

      await tester.tap(find.text(l10n.wordCardRestoreOriginal));
      await pumpFrames(tester);
      final reverted = await (db.select(
        db.senses,
      )..where((s) => s.id.equals(casa.senseId))).getSingle();
      expect(reverted.gloss, before.gloss);
      await shutdown(tester);
    });

    testWidgets('tap-to-hear is absent without a voice and present with one', (
      tester,
    ) async {
      final casa = await capture('casa');

      await pump(tester, WordCardScreen(lemmaId: casa.lemmaId));
      await pumpFrames(tester);
      // A speaker that does nothing is worse than no speaker: the user taps it
      // twice, turns the volume up, and concludes the app is broken.
      expect(find.byIcon(Icons.volume_up_outlined), findsNothing);
      await shutdown(tester);

      speech.available = true;
      services.tts.invalidate();
      await pump(tester, WordCardScreen(lemmaId: casa.lemmaId));
      await pumpFrames(tester);
      expect(find.byIcon(Icons.volume_up_outlined), findsOne);

      await tester.tap(find.byIcon(Icons.volume_up_outlined));
      await pumpFrames(tester, frames: 3);
      expect(speech.spoken, ['casa']);
      await shutdown(tester);
    });

    testWidgets(
      'a catalog-level source names the level instead of a bare code',
      (tester) async {
        final casa = await capture('casa');
        // `level_import_service.dart` stores the level code verbatim in
        // `note` and leaves the formatting to the UI — this is the only
        // place that formatting happens, so a regression here means the
        // card goes back to showing a bare «B2» next to real context
        // phrases like «un electrodoméstico nuevo».
        await services.capture.addSource(
          learningUnitId: casa.learningUnitId,
          kind: SourceKind.catalogLevel,
          note: 'B2',
        );
        await services.promotion.promote([casa.learningUnitId]);

        await pump(tester, WordCardScreen(lemmaId: casa.lemmaId));
        await pumpFrames(tester);

        expect(find.text(l10n.wordCardSourceCatalog('B2')), findsOne);
        expect(find.text('B2'), findsNothing);
        await shutdown(tester);
      },
    );

    testWidgets('renders a long headword and a long gloss at 3x text scale', (
      tester,
    ) async {
      // The longest headword in the shipped bundle (16 characters) carrying a
      // gloss as long as the longest one in it (187 characters).
      final long = await capture('electrodoméstico');
      await services.editing.editGloss(
        senseId: long.senseId,
        gloss:
            'истор., юр. консенсуальный договор, по которому кто-либо передает '
            'другому лицу, обычно на три поколения, полезное право '
            'собственности на что-либо посредством определенной платы',
      );
      await services.capture.addSource(
        learningUnitId: long.learningUnitId,
        kind: SourceKind.conversation,
        contextPhrase: 'un electrodoméstico nuevo',
        placeName: 'Мадрид',
      );
      await services.promotion.promote([long.learningUnitId]);

      await pump(
        tester,
        WordCardScreen(lemmaId: long.lemmaId),
        textScale: 3,
      );
      await pumpFrames(tester);

      // Correction B12: goldens do not detect overflow. A RenderFlex that ran
      // out of room reports a FlutterError, and this is what catches it.
      expect(tester.takeException(), isNull);
      expect(find.text(l10n.wordCardSectionSenses), findsOne);
      await shutdown(tester);
    });
  });

  group('каталог', () {
    testWidgets('hides captured and dismissed lemmas, and «знаю» is permanent', (
      tester,
    ) async {
      // Ranks 1 and 2 of the shipped bundle, by subtitle frequency. Without
      // the exclusion set the browser would open on exactly these two.
      await capture('de');
      await services.vocabulary.dismiss(
        language: 'es',
        text: 'que',
        partOfSpeech: 'conj|pron',
      );

      await pump(tester, const BundleBrowseScreen());
      await pumpFrames(tester);

      // Ranks 3, 4, 5 — the exclusion is done in MEMORY against a `Set<String>`
      // of `language|text|part_of_speech`, because the bundle and the user
      // database are two SQLite handles with no ATTACH between them.
      expect(spanishWords(tester).take(3), ['el', 'no', 'ser']);
      expect(find.text('de'), findsNothing);
      expect(find.text('que'), findsNothing);

      await tester.tap(find.text(l10n.bundleAlreadyKnow).first);
      await pumpFrames(tester);

      expect(find.text('el'), findsNothing);
      expect(spanishWords(tester).take(2), ['no', 'ser']);
      // Permanent, and not a delete: the browser hides it, capture still finds
      // it, and Settings can put it back.
      expect(
        await services.vocabulary.dismissedLemmaKeys(),
        containsAll(<String>['es|que|conj|pron', 'es|el|article']),
      );
      await shutdown(tester);
    });

    testWidgets('«В инбокс» captures through the normal path', (tester) async {
      await pump(tester, const BundleBrowseScreen());
      await pumpFrames(tester);
      expect(spanishWords(tester).first, 'de');

      await tester.tap(find.text(l10n.bundleAddToInbox).first);
      await pumpFrames(tester);

      final units = await db.select(db.learningUnits).get();
      expect(units, hasLength(1));
      // The Inbox, never straight into the Словарь: promotion stays a separate,
      // deliberate act however the word got in.
      expect(units.single.status, UnitStatus.inbox);

      final sources = await db.select(db.sources).get();
      expect(sources, hasLength(1));
      expect(sources.single.learningUnitId, units.single.id);

      // And it is gone from the browser, in memory, with no reload.
      expect(find.text('de'), findsNothing);
      await shutdown(tester);
    });
  });
}

/// A speech engine whose availability a test can move.
///
/// The real ladder cannot be driven from a widget test: `flutter_tts` answers
/// through a method channel that does not exist in one, and the three
/// behaviours worth testing — a device with a voice, a device without, and a
/// tap that actually speaks — are exactly the three no integration test can
/// produce on demand.
class _FakeTtsEngine implements TtsEngine {
  bool available = false;
  final spoken = <String>[];

  @override
  Future<Object?> isLanguageAvailable(String language) async => available;

  @override
  Future<Object?> isLanguageInstalled(String language) async => available;

  @override
  Future<Object?> languages() async => const <String>[];

  @override
  Future<Object?> voices() async => const <Object>[];

  @override
  Future<void> setLanguage(String language) async {}

  @override
  Future<void> setVoice(Map<String, String> voice) async {}

  @override
  Future<void> setSpeechRate(double rate) async {}

  @override
  Future<void> speak(String text) async => spoken.add(text);

  @override
  Future<void> stop() async {}
}

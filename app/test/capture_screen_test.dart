import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/review/exercise_eligibility.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/capture/capture_screen.dart';
import 'package:palabra/src/features/capture/widgets/reverse_hits.dart';
import 'package:palabra/src/features/shell/home_shell.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/spanish_text.dart';
import 'package:path/path.dart' as p;

/// The capture screen, driven against the REAL shipped bundle and an in-memory
/// user database.
///
/// Everything asserted here is a claim about the product's benchmark — catch a
/// word in under two seconds — or about one of the three things that were
/// actually broken: focus stolen on every tab return, «дом» answered with «НЕТ В
/// СЛОВАРЕ», and an IPA row that ran off the right edge at large text scales.
/// The bundle is real because the interesting inputs are facts about it:
/// `casa` has one sense, `hablar` has six and six presente forms, and `drama`
/// ships with no usable gloss at all.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late Directory scratch;
  late PalabraServices services;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    scratch = await Directory.systemTemp.createTemp('palabra-capture');
    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: FixedClock(DateTime.utc(2026, 8, 14, 9)),
    );
  });

  tearDown(() {
    // The database is deliberately NOT closed. `db.close()` waits on futures
    // whose continuations were scheduled inside `testWidgets`'s fake async
    // zone; from `tearDown` nothing drains that zone again, so it never
    // completes and the whole run hangs with no failure printed. Every database
    // here is in-memory and dies with the process.
    scratch.deleteSync(recursive: true);
  });

  /// The screen inside the shell's scope, which is what makes it the selected
  /// tab and what `PalabraMessenger` looks for when it lifts a snackbar clear of
  /// the `NavigationBar`.
  Future<void> pump(
    WidgetTester tester, {
    int selectedTab = HomeShell.captureTab,
    String? prefill,
    double textScale = 1,
    VoidCallback? onConsumePrefill,
    NavigatorObserver? observer,
  }) async {
    await tester.pumpWidget(
      // `AppScope` sits ABOVE `MaterialApp`, not inside its `home`. An
      // InheritedWidget under `home` is invisible to anything pushed on the root
      // navigator — routes are built by the Navigator, which is `home`'s
      // ancestor, not its descendant — so the services would be unreachable from
      // the bundle browser this screen links into.
      AppScope(
        services: services,
        child: MaterialApp(
          locale: const Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: PalabraTheme.light,
          navigatorObservers: [?observer],
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: HomeShellScope(
              selectedTab: selectedTab,
              pendingCaptureText: prefill,
              goToTab: (_) {},
              captureText: (_) {},
              consumeCaptureText: onConsumePrefill ?? () {},
              child: const CaptureScreen(),
            ),
          ),
        ),
      ),
    );
    // Two frames: one to mount, one for the post-frame focus request and the
    // first event of the Инбокс stream.
    await tester.pump();
    await tester.pump();
  }

  /// Pumps a bounded number of frames instead of settling.
  ///
  /// `pumpAndSettle` can never finish on this screen: the field is focused and
  /// a blinking caret schedules a frame forever.
  Future<void> settle(WidgetTester tester, {int frames = 6}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    // Past the 180ms lookup debounce, then a frame for the result.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
  }

  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // A ONE MILLISECOND pump: drift defers its stream-store cleanup onto a
    // zero-duration timer, and `pump()` with no duration does not fire it.
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<List<LearningUnit>> units() => db.select(db.learningUnits).get();

  /// What a graded session would decide about the unit just captured.
  ///
  /// Promoted first, because that is the only way the question can be asked at
  /// all: `loadCandidates` only hydrates units in the Словарь. It is also the
  /// worst case — the user decided to learn a word they could not translate —
  /// and the one where being graded would actually hurt.
  ///
  /// Asked through the real loader and the real rules rather than by reading
  /// the gloss column: the claim being tested is «this word is never asked»,
  /// and that is `ExerciseEligibility`'s to answer, not the test's. Distractors
  /// and a cloze source are granted so that nothing but the gloss can be the
  /// reason a verdict comes back defective.
  Future<EligibilityVerdict> verdictFor(String unitId) async {
    await services.promotion.promote([unitId]);
    final candidates = await services.review.loadCandidates([unitId]);
    return const ExerciseEligibility().evaluate(
      candidate: candidates.single,
      hasDistractors: (_) => true,
      hasClozeSource: true,
    );
  }

  group('lookup', () {
    testWidgets(
      'a headword answers inside the debounce, and one tap saves it',
      (tester) async {
        await pump(tester);
        await type(tester, 'casa');

        // The whole benchmark in three widgets: the word, its pronunciation and
        // the meaning to tap. `casa` ships one sense, «дом».
        expect(find.text(l10n.captureChooseSense), findsOneWidget);
        expect(find.text('[ˈkasa]'), findsOneWidget);
        // One meta line: part of speech · rank · provenance.
        expect(
          find.textContaining(l10n.captureRankInTextbooks(6)),
          findsOneWidget,
        );

        await tester.tap(find.text('дом'));
        await settle(tester);

        final saved = await units();
        expect(saved, hasLength(1));
        expect(saved.single.kind, UnitKind.sense);
        // Capture is not promotion: nothing enters the review rotation here.
        expect(saved.single.status, UnitStatus.inbox);

        // Back to an empty focused field, with the confirmation on screen.
        expect(find.text(l10n.captureAdded('casa')), findsOneWidget);
        expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller!
              .text,
          isEmpty,
        );
        await shutdown(tester);
      },
    );

    testWidgets('every meaning of a word can be taken in one action', (
      tester,
    ) async {
      await pump(tester);
      // `ir` ships three usable senses — «идти», «ехать», «собираться» — which
      // is the case the per-sense choice serves badly: a user taking the verb on
      // deliberately wants all three, and used to have to look the word up
      // three times to get them.
      await type(tester, 'ir');

      expect(find.text('идти'), findsOneWidget);
      expect(find.text(l10n.captureAddAllSenses(3)), findsOneWidget);

      await tester.tap(find.text(l10n.captureAddAllSenses(3)));
      await settle(tester);

      final saved = await units();
      expect(saved, hasLength(3));
      expect(saved.map((unit) => unit.kind).toSet(), {UnitKind.sense});
      // Three DISTINCT senses, not the same one three times.
      expect(saved.map((unit) => unit.senseId).toSet(), hasLength(3));
      // Capture is not promotion, in bulk exactly as much as one at a time.
      expect(saved.map((unit) => unit.status).toSet(), {UnitStatus.inbox});

      expect(
        find.text(l10n.captureAddedAll('ir', l10n.sensesCount(3))),
        findsOneWidget,
      );
      await shutdown(tester);
    });

    testWidgets('a one-meaning word is offered no bulk action', (tester) async {
      await pump(tester);
      // `casa` ships one sense, so the button and the tile would do the same
      // thing — and two ways to perform one action is how a screen this small
      // stops being obvious.
      await type(tester, 'casa');

      expect(find.text('дом'), findsOneWidget);
      expect(find.text(l10n.captureAddAllSenses(1)), findsNothing);
      await shutdown(tester);
    });

    testWidgets('capturing a verb creates ZERO conjugation units', (
      tester,
    ) async {
      await pump(tester);
      // `leer` rather than `hablar`: one sense, so the whole answer — the sense
      // to tap and the line about the paradigm — is on screen at once, which is
      // the layout the benchmark actually depends on.
      await type(tester, 'leer');

      // Stated, not silently done: no form becomes a card at capture, so the
      // old «вместе с ним в инбокс попадут 6 форм» would
      // be a lie about what this tap is doing.
      expect(find.text(l10n.captureVerbHint), findsOneWidget);

      await tester.tap(find.text('читать'));
      await settle(tester);

      final saved = await units();
      expect(saved, hasLength(1));
      expect(saved.single.kind, UnitKind.sense);
      expect(
        saved.where((u) => u.kind == UnitKind.conjugationForm),
        isEmpty,
        reason: 'promotion creates these, not capture',
      );
      // The reference forms ARE copied, because the word card needs the whole
      // paradigm the moment the word exists. `leer` is irregular in the
      // preterite and the participle, so its count is its own.
      final forms = await db.select(db.conjugationForms).get();
      expect(forms, hasLength(123));
      expect(forms.map((f) => f.form), containsAll(['leo', 'leyó', 'leído']));
      await shutdown(tester);
    });

    testWidgets('an inflected form explains itself', (tester) async {
      await pump(tester);
      await type(tester, 'hablo');

      // Without this line the user typed `hablo` and is looking at `hablar`
      // with no explanation.
      expect(
        find.text(l10n.captureMatchedForm('yo', 'presente')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(SpanishText),
          matching: find.text('hablo'),
        ),
        findsOneWidget,
      );
      await shutdown(tester);
    });

    testWidgets('a word that is not in the bundle offers the manual path', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'zzzquux');

      expect(find.text(l10n.captureNotInDictionary), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), 'моё слово');
      await tester.enterText(find.byType(TextField).at(2), 'из разговора');
      await tester.pump();

      await tester.tap(find.text(l10n.captureSaveToInbox));
      await settle(tester);

      final saved = await units();
      expect(saved, hasLength(1));
      final lemma = await db.select(db.lemmas).getSingle();
      expect(lemma.word, 'zzzquux');
      // The learned language is a parameter: it comes from the bundle manifest,
      // never from a literal in the screen.
      expect(lemma.language, dictionary.lang);

      // «где / от кого» is the only thing keeping Sources non-empty now that
      // media capture is cut — and the best cloze source the app has.
      final source = await db.select(db.sources).getSingle();
      expect(source.contextPhrase, 'из разговора');
      await shutdown(tester);
    });

    testWidgets('a bundled word with no usable gloss falls through to manual', (
      tester,
    ) async {
      await pump(tester);
      // Correction B4. In bundle v2 this was `pareja` (rank 281), one of 122
      // senses that shipped empty. Bundle v3's `ai_fill_v3.tsv` filled all of
      // those; the one sense left bundle-wide with an unusable gloss is
      // `drama`'s (the Wiktionary artifact `[[]]`), at textbook rank 1665.
      await type(tester, 'drama');

      expect(find.text(l10n.captureNoGloss), findsOneWidget);
      expect(find.text(l10n.captureNotInDictionary), findsNothing);
      expect(find.text(l10n.captureChooseSense), findsNothing);
      // The WORD is in the bundle — only its translation is missing — so what
      // the bundle does know stays on screen.
      expect(
        find.textContaining(l10n.captureRankInTextbooks(1665)),
        findsOneWidget,
      );
      await shutdown(tester);
    });
  });

  group('a word you cannot translate yet', () {
    testWidgets('saves with the translation left blank', (tester) async {
      await pump(tester);
      // The real scenario: heard on a building site, not in the bundle, and the
      // whole reason it is being captured is that the Russian for it is
      // unknown. The save button was enabled and `_captureManual` returned on
      // the empty gloss, so this tap used to do NOTHING — no row, no error, no
      // message.
      //
      // `chapucilla` (a plausible-looking diminutive of the old fixture
      // `chapuza`, "botched job"), not `chapuza` itself: bundle v3 appended
      // the verb `chapuzar`, whose 3sg-presente/2sg-imperativo conjugated
      // form is spelled exactly `chapuza` — so `.lookup()`'s `findByForm`
      // fallback now resolves it as a known inflected form instead of
      // missing it. Verified against the shipped bundle that `chapucilla`
      // matches no `lemma.text` and no `conjugation.form`, exactly nor
      // folded.
      await type(tester, 'chapucilla');

      expect(find.text(l10n.captureNotInDictionary), findsOneWidget);
      // The line that makes a blank field legible as an optional one.
      expect(find.text(l10n.captureGlossOptional), findsOneWidget);

      await tester.tap(find.text(l10n.captureSaveToInbox));
      await settle(tester);

      final saved = await units();
      expect(saved, hasLength(1));
      expect(saved.single.status, UnitStatus.inbox);

      final lemma = await db.select(db.lemmas).getSingle();
      expect(lemma.word, 'chapucilla');
      expect(lemma.language, dictionary.lang);
      final sense = await db.select(db.senses).getSingle();
      expect(
        sense.gloss,
        isEmpty,
        reason: 'the meaning is filled in at triage',
      );

      // Confirmed and reset, exactly like every other capture.
      expect(find.text(l10n.captureAdded('chapucilla')), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        isEmpty,
      );
      await shutdown(tester);
    });

    testWidgets('is marked «нужен перевод» in the Инбокс preview', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'chapucilla');
      await tester.tap(find.text(l10n.captureSaveToInbox));
      await settle(tester);

      // A row with no gloss would otherwise be a Spanish word above a blank
      // line, which reads as a rendering bug rather than as work to do.
      expect(find.text(l10n.captureNeedsGloss), findsOneWidget);
      expect(find.text(l10n.inboxHeader(1)), findsOneWidget);
      await shutdown(tester);
    });

    testWidgets('is never chosen for a graded exercise', (tester) async {
      await pump(tester);
      await type(tester, 'chapucilla');
      await tester.tap(find.text(l10n.captureSaveToInbox));
      await settle(tester);

      final saved = await units();
      final verdict = await verdictFor(saved.single.id);
      // Skipped with no ReviewLog and no FSRS call. Grading it `Again` would
      // train the scheduler to resurface, ever more often, a word the app has
      // no question for.
      expect(verdict.isDefective, isTrue);
      expect(verdict.defect, UnitDefect.noUsableGloss);
      expect(verdict.types, isEmpty);
      await shutdown(tester);
    });

    testWidgets('and the same word typed twice is one unit, not two', (
      tester,
    ) async {
      await pump(tester);
      for (var i = 0; i < 2; i++) {
        await type(tester, 'chapucilla');
        await tester.tap(find.text(l10n.captureSaveToInbox));
        await settle(tester);
      }

      // A repeat capture is another meeting with the same word: one unit, two
      // sources. An empty gloss must not change that.
      expect(await units(), hasLength(1));
      expect(await db.select(db.lemmas).get(), hasLength(1));
      expect(await db.select(db.sources).get(), hasLength(2));
      expect(find.text(l10n.captureAlreadyThere('chapucilla')), findsOneWidget);
      await shutdown(tester);
    });
  });

  group('a bundled word with no usable gloss', () {
    // What the bundle really holds for `drama`: textbook rank 1665, no
    // gender on file, a noun, and one sense whose gloss is the Wiktionary
    // artifact `[[]]` (bundle v2's equivalent fixture was `pareja`, rank
    // 281, feminine — `ai_fill_v3.tsv` filled its gloss along with the other
    // 120 that shipped literally empty, leaving `drama` as the one lemma
    // bundle-wide this scenario can still be demonstrated on). Every one of
    // these facts is what the manual path used to throw away.
    Future<void> expectBundleLemmaIntact() async {
      final lemma = await db.select(db.lemmas).getSingle();
      expect(lemma.word, 'drama');
      expect(
        lemma.partOfSpeech,
        'noun',
        reason: 'captureManual would have filed this as «unknown»',
      );
      expect(lemma.gender, isNull);
      expect(lemma.frequencyRank, 1665);
      expect(lemma.dataSource, DataSource.openData);
    }

    testWidgets('keeps the bundle lemma when the user writes a translation', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'drama');
      expect(find.text(l10n.captureNoGloss), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(1), 'драма');
      await tester.pump();
      await tester.tap(find.text(l10n.captureSaveToInbox));
      await settle(tester);

      // ONE lemma. `captureManual` filed a SECOND row for a word the bundle
      // already has, so the user could meet «drama» twice with two histories.
      expect(await db.select(db.lemmas).get(), hasLength(1));
      await expectBundleLemmaIntact();

      final sense = await db.select(db.senses).getSingle();
      expect(sense.gloss, 'драма');
      // Written through EditingRepository, which is what records that the
      // dictionary itself had nothing to say here.
      expect(sense.dataSource, DataSource.user);
      expect(sense.originalGloss, isNotNull);

      final saved = await units();
      expect(saved.single.senseId, sense.id);

      // The fork, made visible: meeting the same word again through the bundle
      // — the browser's «+», or a second capture — must land on the row that is
      // already there. Under `captureManual` this word was filed as
      // `(es, drama, unknown)` and the bundle's `(es, drama, noun)` did not
      // match it, so the user ended up with two «drama»s and two histories.
      final fromBundle = await services.enrichment.lookup(
        'drama',
        lang: dictionary.lang,
        glossLang: dictionary.glossLang,
      );
      await services.capture.captureSense(
        enrichment: fromBundle!,
        sense: fromBundle.senses.first,
      );
      expect(await db.select(db.lemmas).get(), hasLength(1));
      expect(await units(), hasLength(1));

      // With a meaning on it, it is a normal card again.
      final verdict = await verdictFor(saved.single.id);
      expect(verdict.isDefective, isFalse);
      expect(verdict.types, contains(ExerciseType.typedProduction));
      await shutdown(tester);
    });

    testWidgets('and keeps it when the translation is left blank too', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'drama');
      await tester.tap(find.text(l10n.captureSaveToInbox));
      await settle(tester);

      expect(await db.select(db.lemmas).get(), hasLength(1));
      await expectBundleLemmaIntact();

      final saved = await units();
      expect(saved, hasLength(1));
      expect(
        (await verdictFor(saved.single.id)).defect,
        UnitDefect.noUsableGloss,
      );
      expect(find.text(l10n.captureNeedsGloss), findsOneWidget);
      await shutdown(tester);
    });
  });

  group('typing Russian', () {
    testWidgets('«дом» finds Spanish words instead of a dead end', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'дом');

      // The bug this replaces: a Russian speaker's phone sits in the Cyrillic
      // layout, and «дом» used to answer «НЕТ В СЛОВАРЕ — НАПИШИТЕ ПЕРЕВОД
      // САМИ» about a word the bundle has always held.
      expect(find.text(l10n.captureNotInDictionary), findsNothing);
      expect(find.byType(ReverseHits), findsOneWidget);
      expect(find.text(l10n.captureReverseTitle), findsOneWidget);

      final casa = find.descendant(
        of: find.byType(ReverseHits),
        matching: find.text('casa'),
      );
      expect(casa, findsOneWidget);

      // Tapping a hit asks the question this screen always asks rather than
      // choosing a meaning on the user's behalf.
      await tester.tap(casa);
      await settle(tester);
      expect(find.text(l10n.captureChooseSense), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'casa',
      );
      await shutdown(tester);
    });

    testWidgets('a Russian word with no match never offers a Spanish save', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'квантование');

      // Filing «квантование» as a Spanish headword is what the manual field
      // would do here, so there is no manual field.
      expect(find.text(l10n.dictionaryNothingFound), findsOneWidget);
      expect(find.text(l10n.captureSaveToInbox), findsNothing);
      await shutdown(tester);
    });
  });

  group('the empty archive', () {
    testWidgets('says what it is and links into the bundle', (tester) async {
      final pushes = _PushRecorder();
      await pump(tester, observer: pushes);

      expect(
        find.text('${l10n.captureEmptyTitle}\n${l10n.captureEmptyBody}'),
        findsOneWidget,
      );

      // Correction B5 cut the starter chips; this one line is the whole of the
      // "get more words in" path from here. The destination is asserted through
      // an observer rather than by its contents, so this test stays a test of
      // the LINK when the browser behind it changes.
      final catalogWords = int.parse(dictionary.meta['lemmas']!);
      await tester.tap(find.text(l10n.captureCatalogLink(catalogWords)));
      await settle(tester);
      expect(pushes.routes, hasLength(1));
      await shutdown(tester);
    });

    testWidgets('gives way to the Инбокс preview as soon as a word lands', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, 'casa');
      await tester.tap(find.text('дом'));
      await settle(tester);

      // No manual reload anywhere: the capture wrote a row, the count stream
      // fired, the window was re-hydrated.
      expect(find.text(l10n.inboxHeader(1)), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SpanishText),
          matching: find.text('casa'),
        ),
        findsOneWidget,
      );
      await shutdown(tester);
    });

    testWidgets(
      'once the queue is triaged, the action matches the Инбокс\'s own',
      (tester) async {
        await pump(tester);
        await type(tester, 'casa');
        await tester.tap(find.text('дом'));
        await settle(tester);

        final unit = (await units()).single;
        await services.promotion.promote([unit.id]);
        await settle(tester);

        // Same state, same two sentences as the Инбокс's own empty state —
        // borrowed precisely so the screens cannot drift apart — and now the
        // same action too: «Открыть каталог», not a second «Каталог: N
        // слов →» pitch for an archive that is not actually empty.
        expect(find.text(l10n.inboxEmptyTitle), findsOneWidget);
        expect(find.text(l10n.inboxEmptyBody), findsOneWidget);
        expect(find.text(l10n.inboxOpenCatalog), findsOneWidget);
        final catalogWords = int.parse(dictionary.meta['lemmas']!);
        expect(find.text(l10n.captureCatalogLink(catalogWords)), findsNothing);
        await shutdown(tester);
      },
    );
  });

  group('focus', () {
    testWidgets('is NOT taken on launch', (tester) async {
      // The capture tab is the launch destination, and that is exactly why it
      // must not grab the keyboard: opening the app puts a keyboard over half
      // the screen before the user has decided whether they came to catch a
      // word or to check «Сегодня». The field is one tap away either way.
      await pump(tester);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .focusNode
            .hasFocus,
        isFalse,
      );
      await shutdown(tester);
    });

    testWidgets('is taken on the edge back into the tab', (tester) async {
      // The other half of the rule above: coming BACK to Слово is an explicit
      // "I want to add a word", so the field is ready without a tap. The shell
      // drops focus on every tab switch, which is what makes this an edge.
      await pump(tester, selectedTab: HomeShell.inboxTab);
      await pump(tester);
      await pump(tester);

      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .focusNode
            .hasFocus,
        isTrue,
      );
      await shutdown(tester);
    });

    testWidgets('is not taken while another tab is selected', (tester) async {
      await pump(tester, selectedTab: HomeShell.inboxTab);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .focusNode
            .hasFocus,
        isFalse,
      );
      await shutdown(tester);
    });

    testWidgets('is not stolen back over a half-typed word', (tester) async {
      await pump(tester);
      await type(tester, 'casa');

      // The shell drops focus on every tab switch. Coming back must not yank
      // the keyboard up over a word the user is still deciding about.
      FocusManager.instance.primaryFocus?.unfocus();
      await pump(tester, selectedTab: HomeShell.inboxTab);
      await pump(tester);

      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'casa',
      );
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).first)
            .focusNode
            .hasFocus,
        isFalse,
      );
      await shutdown(tester);
    });

    testWidgets('a Share-Sheet prefill lands in the field, once', (
      tester,
    ) async {
      var consumed = 0;
      await pump(tester, prefill: 'casa', onConsumePrefill: () => consumed++);
      await settle(tester);

      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'casa',
      );
      expect(find.text(l10n.captureChooseSense), findsOneWidget);
      expect(consumed, 1, reason: 'delivered exactly once');
      await shutdown(tester);
    });
  });

  group('tap targets', () {
    // The debt `a11y_test.dart` used to carry as `_knownSmallTargets`: the
    // app-wide `isDense` input theme rendered «где / от кого» 39 logical pixels
    // tall at text scale 1.0, five under the floor `PalabraSpacing.minTapTarget`
    // declares. It cleared 44 at 2x and 3x, which is exactly why only a
    // measurement at 1.0 catches it.
    testWidgets('every field clears 44pt at text scale 1, on both paths', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      // The dictionary-hit path: the sense list plus the optional «где / от
      // кого» line under it.
      await pump(tester);
      await type(tester, 'casa');
      await settle(tester);
      expect(find.text(l10n.captureContextHint), findsOneWidget);
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

      // The manual path: the translation field, the context field and the save
      // button, all on screen at once.
      await type(tester, 'chapucilla');
      await settle(tester);
      expect(find.text(l10n.captureManualGlossHint), findsOneWidget);
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

      handle.dispose();
      await shutdown(tester);
    });

    testWidgets(
      'and still clears it at 3x, where they were never the problem',
      (tester) async {
        // A minimum, not a fixed height: the fields must still grow with the
        // text. A `SizedBox` here would clip the hint at large scales instead.
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final handle = tester.ensureSemantics();
        await pump(tester, textScale: 3);
        await type(tester, 'chapucilla');
        await settle(tester);

        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        expect(tester.takeException(), isNull);
        handle.dispose();
        await shutdown(tester);
      },
    );
  });

  group('layout', () {
    testWidgets('the IPA does not overflow at 3x text scale', (tester) async {
      // A baseline-aligned Row with only the word `Flexible` used to run the
      // IPA off the right edge here. Overflow does not fail a golden, so the
      // assertion is the exception the render tree throws.
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await pump(tester, textScale: 3);
      await type(tester, 'conocimiento');

      expect(tester.takeException(), isNull);
      await shutdown(tester);
    });

    testWidgets('the confirmation clears the NavigationBar', (tester) async {
      await pump(tester);
      await type(tester, 'casa');
      await tester.tap(find.text('дом'));
      await settle(tester, frames: 2);

      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      // 64pt of bar plus a 16pt margin. Inside the shell a floating snackbar
      // sits at the bottom of the Scaffold, which is BEHIND the NavigationBar —
      // and this is the most-seen message in the product.
      expect((snack.margin as EdgeInsets).bottom, 80);
      await shutdown(tester);
    });
  });
}

/// Records the routes pushed after the first, which is `home`.
class _PushRecorder extends NavigatorObserver {
  final routes = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) routes.add(route);
  }
}

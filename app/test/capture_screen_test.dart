import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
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
/// `casa` has one sense, `hablar` has six and six presente forms, and `pareja`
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

  Future<List<LearningUnit>> units() =>
      db.select(db.learningUnits).get();

  group('lookup', () {
    testWidgets('a headword answers inside the debounce, and one tap saves it', (
      tester,
    ) async {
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
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        isEmpty,
      );
      await shutdown(tester);
    });

    testWidgets('capturing a verb creates ZERO conjugation units', (
      tester,
    ) async {
      await pump(tester);
      // `leer` rather than `hablar`: one sense, so the whole answer — the sense
      // to tap and the line about the presente forms — is on screen at once,
      // which is the layout the benchmark actually depends on.
      await type(tester, 'leer');

      // Stated, not silently done: the six presente forms are created at
      // PROMOTION now, so the old «вместе с ним в инбокс попадут 6 форм» would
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
      // The reference forms ARE copied, because the word card needs the grid the
      // moment the word exists.
      expect(await db.select(db.conjugationForms).get(), hasLength(6));
      await shutdown(tester);
    });

    testWidgets('an inflected form explains itself', (tester) async {
      await pump(tester);
      await type(tester, 'hablo');

      // Without this line the user typed `hablo` and is looking at `hablar`
      // with no explanation.
      expect(find.text(l10n.captureMatchedForm('yo', 'presente')), findsOneWidget);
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
      // Correction B4. `pareja` is one of the 122 senses that ship empty; it is
      // rank 281, so the user would meet it early.
      await type(tester, 'pareja');

      expect(find.text(l10n.captureNoGloss), findsOneWidget);
      expect(find.text(l10n.captureNotInDictionary), findsNothing);
      expect(find.text(l10n.captureChooseSense), findsNothing);
      // The WORD is in the bundle — only its translation is missing — so what
      // the bundle does know stays on screen.
      expect(
        find.textContaining(l10n.captureRankInTextbooks(281)),
        findsOneWidget,
      );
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
      await tester.tap(find.text(l10n.captureBundleLink(2920)));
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
  });

  group('focus', () {
    testWidgets('is taken on arrival', (tester) async {
      await pump(tester);
      expect(
        tester.widget<EditableText>(find.byType(EditableText).first).focusNode
            .hasFocus,
        isTrue,
      );
      await shutdown(tester);
    });

    testWidgets('is not taken while another tab is selected', (tester) async {
      await pump(tester, selectedTab: HomeShell.inboxTab);
      expect(
        tester.widget<EditableText>(find.byType(EditableText).first).focusNode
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
        tester.widget<EditableText>(find.byType(EditableText).first).focusNode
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

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/vocabulary/bundle_browse_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:palabra/src/ui/spanish_text.dart';
import 'package:path/path.dart' as p;

/// The bundle browser's level and topic chips, driven against the REAL
/// shipped dictionary.
///
/// Fixture copied from `vocabulary_screens_test.dart`/`levels_screen_test.dart`:
/// the real bundle, a real `PalabraServices.wire` graph, Russian l10n. Every
/// filtered-row claim is checked against the browser's own bundle query
/// rather than a typed-out word list, because the claim under test is "the
/// chip actually filtered", not "these particular words happen to be in this
/// bundle build".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
    final clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-bundle-browse');

    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
    );
  });

  tearDown(() {
    // Deliberately not `db.close()` — see `onboarding_screen_test.dart` for
    // why closing here can hang the run without printing a failure.
    scratch.deleteSync(recursive: true);
  });

  Future<void> pump(WidgetTester tester) async {
    // Tall: the top of the shipped bundle's frequency order and its A1 slice
    // (and its most common topic) share their first few words almost
    // exactly — the divergence a filter test needs to see is often dozens of
    // rows down now that the unfiltered order is subtitle frequency, where A1
    // words dominate even more of the head than the old textbook order did
    // (`deber`, the first non-A1 word, is rank 45). A `ListView.builder` never
    // builds a row it cannot show.
    tester.view.physicalSize = const Size(1000, 12000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: PalabraTheme.light,
        home: AppScope(services: services, child: const BundleBrowseScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Pumps a bounded number of frames instead of settling — the exclusion-set
  /// load and every re-filter are real futures against the in-memory
  /// database, and `pumpAndSettle` never "settles" on this screen (a blinking
  /// text-field caret schedules a frame forever). Same convention as
  /// `vocabulary_screens_test.dart`.
  Future<void> pumpFrames(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// Every Spanish word currently rendered, in list order.
  List<String> spanishWords(WidgetTester tester) => tester
      .widgetList<SpanishText>(find.byType(SpanishText))
      .map((widget) => widget.text)
      .toList();

  group('level chip', () {
    testWidgets('tapping A1 leaves only A1 rows on screen', (tester) async {
      await pump(tester);
      await pumpFrames(tester);
      expect(spanishWords(tester), isNotEmpty);

      await tester.tap(find.byKey(const ValueKey('browse-level-A1')));
      await pumpFrames(tester);

      final rendered = spanishWords(tester);
      expect(rendered, isNotEmpty);

      // The claim under test: every word on screen really is A1 in the
      // shipped bundle, checked against the browser's own query rather than
      // a typed-out list.
      final a1Words = dictionary
          .browse(level: 'A1', limit: 1000)
          .map((row) => row['text'] as String)
          .toSet();
      for (final word in rendered) {
        expect(a1Words, contains(word), reason: '$word is not A1');
      }
      await shutdown(tester);
    });
  });

  group('topic chip', () {
    testWidgets('selecting a topic leaves only that topic\'s rows on screen', (
      tester,
    ) async {
      await pump(tester);
      await pumpFrames(tester);

      // The first topic chip in the row the browser itself renders — same
      // order the widget builds its `ChoiceChip`s in, from
      // `BundledDictionary.topics()`.
      final topic = dictionary.topics().first;
      final topicId = topic['id'] as int;

      await tester.tap(find.byKey(ValueKey('browse-topic-$topicId')));
      await pumpFrames(tester);

      final rendered = spanishWords(tester);
      expect(rendered, isNotEmpty);

      final topicWords = dictionary
          .browse(topicId: topicId, limit: 1000)
          .map((row) => row['text'] as String)
          .toSet();
      for (final word in rendered) {
        expect(topicWords, contains(word), reason: '$word is not in $topicId');
      }
      await shutdown(tester);
    });
  });

  group('«все»', () {
    testWidgets('resets the level filter back to the unfiltered browse', (
      tester,
    ) async {
      await pump(tester);
      await pumpFrames(tester);
      final unfiltered = spanishWords(tester);
      expect(unfiltered, isNotEmpty);

      await tester.tap(find.byKey(const ValueKey('browse-level-A1')));
      await pumpFrames(tester);
      expect(spanishWords(tester), isNot(equals(unfiltered)));

      await tester.tap(find.byKey(const ValueKey('browse-level-all')));
      await pumpFrames(tester);

      expect(spanishWords(tester), equals(unfiltered));
      await shutdown(tester);
    });

    testWidgets('resets the topic filter back to the unfiltered browse', (
      tester,
    ) async {
      await pump(tester);
      await pumpFrames(tester);
      final unfiltered = spanishWords(tester);
      expect(unfiltered, isNotEmpty);

      final topicId = dictionary.topics().first['id'] as int;
      await tester.tap(find.byKey(ValueKey('browse-topic-$topicId')));
      await pumpFrames(tester);
      expect(spanishWords(tester), isNot(equals(unfiltered)));

      await tester.tap(find.byKey(const ValueKey('browse-topic-all')));
      await pumpFrames(tester);

      expect(spanishWords(tester), equals(unfiltered));
      await shutdown(tester);
    });
  });
}

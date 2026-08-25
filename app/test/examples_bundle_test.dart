import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';
import 'package:palabra/src/domain/text/text_fold.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Contract tests for the shipped bundle, run against the real artifact.
///
/// These fail if the dictionary regresses — that is the whole point. Every
/// expected number is read from the bundle's own `meta` table rather than typed
/// in here, so a rebuilt bundle with different counts still passes while a
/// bundle whose *shape* or *internal consistency* broke does not.
void main() {
  late BundledDictionary dictionary;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  int metaInt(String key) => int.parse(dictionary.meta[key]!);

  int count(String sql) => dictionary.db.select(sql).first.values.first! as int;

  group('bundle shape', () {
    test('is the schema version this build was written against', () {
      expect(dictionary.meta['schema_version'], '3');
      expect(dictionary.meta['bundle_version'], '3');
      expect(
        dictionary.meta['schema_version'],
        '${BundledDictionary.supportedSchemaVersion}',
      );
    });

    test('a bundle from an older pipeline is refused, loudly', () {
      final dir = Directory.systemTemp.createTempSync('palabra_bundle_test');
      addTearDown(() => dir.deleteSync(recursive: true));

      String write(String name, String? version) {
        final path = p.join(dir.path, name);
        final db = sqlite3.open(path);
        db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
        if (version != null) {
          db.execute("INSERT INTO meta VALUES ('schema_version', ?)", [
            version,
          ]);
        }
        db.close();
        return path;
      }

      // The message has to name the fix, not just the fault: this failure only
      // ever happens on a developer's machine with a stale asset, and the
      // difference between a good and a bad message here is an afternoon.
      expect(
        () => BundledDictionary.fromFile(write('v1.sqlite', '1')),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('schema v1'),
              contains('needs v3'),
              contains('tools/dictionary-pipeline/build_all.sh'),
            ),
          ),
        ),
      );

      // A bundle old enough to have no manifest at all must not crash with
      // «no such table: meta» from somewhere three screens away.
      final noMeta = p.join(dir.path, 'ancient.sqlite');
      sqlite3.open(noMeta)
        ..execute('CREATE TABLE lemma (id TEXT)')
        ..close();
      expect(
        () => BundledDictionary.fromFile(noMeta),
        throwsA(isA<StateError>()),
      );

      expect(
        () => BundledDictionary.fromFile(write('blank.sqlite', null)),
        throwsA(isA<StateError>()),
      );
    });

    test('the manifest counts match the tables they describe', () {
      expect(count('SELECT COUNT(*) FROM lemma'), metaInt('lemmas'));
      expect(count('SELECT COUNT(*) FROM sense'), metaInt('senses'));
      expect(
        count('SELECT COUNT(*) FROM conjugation'),
        metaInt('conjugations'),
      );
      expect(count('SELECT COUNT(*) FROM example'), metaInt('examples'));
      expect(
        count('SELECT COUNT(*) FROM example WHERE blank_start IS NOT NULL'),
        metaInt('examples_with_blank'),
      );
      expect(
        count('SELECT COUNT(*) FROM example WHERE translation IS NOT NULL'),
        metaInt('examples_with_translation'),
      );
      expect(
        count('SELECT COUNT(DISTINCT sense_id) FROM example'),
        metaInt('example_senses'),
      );
      expect(
        count('SELECT COUNT(DISTINCT lemma_id) FROM example'),
        metaInt('example_lemmas'),
      );
      expect(
        count(
          "SELECT COUNT(*) FROM lemma WHERE gender IS NOT NULL AND gender <> ''",
        ),
        metaInt('gender_filled'),
      );
    });

    test('every example hangs off a sense of its own lemma', () {
      // A dangling sense_id would render as an example under the wrong word,
      // which no crash and no test other than this one would ever catch.
      expect(
        count(
          'SELECT COUNT(*) FROM example e '
          'LEFT JOIN sense s ON s.id = e.sense_id WHERE s.id IS NULL',
        ),
        0,
      );
      expect(
        count(
          'SELECT COUNT(*) FROM example e '
          'LEFT JOIN lemma l ON l.id = e.lemma_id WHERE l.id IS NULL',
        ),
        0,
      );
      expect(
        count(
          'SELECT COUNT(*) FROM example e JOIN sense s ON s.id = e.sense_id '
          'WHERE s.lemma_id <> e.lemma_id',
        ),
        0,
      );
    });

    test('gender is one of the three values the app knows', () {
      final values = [
        for (final row in dictionary.db.select(
          'SELECT DISTINCT gender FROM lemma WHERE gender IS NOT NULL',
        ))
          row['gender'] as String,
      ];
      expect(values, everyElement(isIn(const ['m', 'f', 'c'])));
    });
  });

  group('cloze blanks', () {
    test('every blank is a real span of its sentence, in Dart', () {
      // The offsets were computed in Python over CODE POINTS and are consumed
      // in Dart over UTF-16 CODE UNITS. They agree for every character in this
      // language pair — this is the test that says so, and it is the one that
      // fires if the pipeline ever emits an emoji or a rarer script.
      final letter = RegExp(r'\p{L}', unicode: true);
      var checked = 0;

      for (final row in dictionary.db.select(
        'SELECT id, text, blank_start, blank_end FROM example '
        'WHERE blank_start IS NOT NULL',
      )) {
        final id = row['id'] as String;
        final text = row['text'] as String;
        final start = row['blank_start'] as int;
        final end = row['blank_end'] as int;

        expect(start, greaterThanOrEqualTo(0), reason: id);
        expect(end, greaterThan(start), reason: id);
        expect(end, lessThanOrEqualTo(text.length), reason: id);

        final answer = text.substring(start, end);
        expect(answer, isNotEmpty, reason: id);
        expect(
          letter.hasMatch(answer[0]),
          isTrue,
          reason: '$id blanks "$answer", which does not start with a letter',
        );
        checked++;
      }

      expect(checked, metaInt('examples_with_blank'));
    });
  });

  group('reads', () {
    test('examplesForLemma returns one query worth of ordered rows', () {
      final rows = dictionary.examplesForLemma('lem_00001'); // ir

      expect(rows, isNotEmpty);
      final bySense = <String, List<int>>{};
      for (final row in rows) {
        (bySense[row['sense_id'] as String] ??= []).add(
          row['order_index'] as int,
        );
      }
      for (final entry in bySense.entries) {
        expect(
          entry.value,
          orderedEquals(entry.value.toList()..sort()),
          reason: 'examples of ${entry.key} are out of order_index order',
        );
      }
    });

    test('examplesFor narrows to one sense', () {
      final all = dictionary.examplesForLemma('lem_00001');
      final one = dictionary.examplesFor('lem_00001_s0');

      expect(one, isNotEmpty);
      expect(one.length, lessThan(all.length));
      expect(one.map((r) => r['sense_id']), everyElement('lem_00001_s0'));
    });

    test('browse pages without repeating or skipping', () {
      final first = dictionary.browse(limit: 20);
      final second = dictionary.browse(offset: 20, limit: 20);

      expect(first, hasLength(20));
      expect(second, hasLength(20));
      expect(
        first.first['frequency_rank'],
        lessThan(second.first['frequency_rank'] as int),
      );
      final ids = {
        for (final row in first) row['id'],
        for (final row in second) row['id'],
      };
      expect(ids, hasLength(40));

      final alphabetical = dictionary.browse(
        limit: 5,
        orderBy: BundleBrowseOrder.alphabetical,
      );
      final words = [for (final row in alphabetical) row['text'] as String];
      expect(words, orderedEquals(words.toList()..sort()));
    });

    test('searchLemmas prefix-matches, and forgives a missing accent', () {
      final cas = [
        for (final row in dictionary.searchLemmas('cas')) row['text'] as String,
      ];
      expect(cas, contains('casa'));
      // NOT `everyElement(startsWith('cas'))`: with only 31 lemmas whose RAW
      // text starts with `cas` (bundle v3's larger catalog still falls short
      // of `limit`), the folded fallback kicks in exactly as it does for
      // `cafe`/`café` below — and now legitimately surfaces `cáscara`, whose
      // FOLDED form starts with `cas` but whose accented raw form does not.
      // The invariant the fallback actually promises is on the folded form.
      expect(
        cas,
        everyElement(predicate<String>((w) => foldEs(w).startsWith('cas'))),
      );

      // The indexed range scan is accent-sensitive by construction, so this can
      // only come from the folded fallback.
      final cafe = [
        for (final row in dictionary.searchLemmas('cafe'))
          row['text'] as String,
      ];
      expect(cafe, contains('café'));

      expect(dictionary.searchLemmas('   '), isEmpty);
      expect(dictionary.searchLemmas('zzzqxwv'), isEmpty);
    });

    test('searchGlosses finds the senses a Russian word could mean', () {
      final hits = [
        for (final row in dictionary.searchGlosses('дом'))
          row['text'] as String,
      ];
      expect(hits, contains('casa'));

      // The gloss is «Мадрид», capitalised, and SQLite's own lower() is
      // ASCII-only — 129 glosses like it would be permanently unfindable if the
      // fold did not run in Dart.
      final madrid = [
        for (final row in dictionary.searchGlosses('мадрид'))
          row['text'] as String,
      ];
      expect(madrid, contains('madrid'));

      expect(dictionary.searchGlosses(''), isEmpty);
    });

    test('topByFrequency starts at rank 1 and stays in order', () {
      final rows = dictionary.topByFrequency(5);
      final ranks = [for (final row in rows) row['frequency_rank'] as int];

      expect(ranks.first, 1);
      expect(ranks, orderedEquals(ranks.toList()..sort()));
    });
  });

  group('sliceForLemmas', () {
    // `seedSlice` is gone — the level import is the only caller left, and it
    // feeds `sliceForLemmas` whatever `levelLemmas` hands back. These tests
    // exercise that real pipeline, rather than a rank range nothing calls
    // with any more.
    test('A1 comes back importable and grouped', () {
      final level = dictionary
          .levelLemmas(cursorByLevel: {'A1': 0}, limit: 10000)
          .toList();
      // Derived from the manifest, not hand-counted: this is the whole level.
      expect(level, hasLength(dictionary.levelCounts['A1']!));

      final slice = dictionary.sliceForLemmas(level);

      for (final lemma in slice.lemmas) {
        final id = lemma['id'] as String;
        expect(slice.sensesByLemma[id], isNotEmpty, reason: id);
        expect(
          slice.firstUsableSense(id),
          isNotNull,
          reason: '$id survived the filter but has no usable gloss',
        );
      }

      // Every conjugation row `sliceForLemmas` returns for a verb is exactly
      // the bundle's own paradigm for that lemma — no row dropped, none
      // invented — checked against an independent query rather than a
      // hand-counted total that would silently rot if A1's verb mix changes.
      for (final lemma in slice.lemmas) {
        final id = lemma['id'] as String;
        final forms = slice.conjugationsByLemma[id] ?? const [];
        final independent =
            dictionary.db.select(
                  'SELECT COUNT(*) AS n FROM conjugation '
                  'WHERE lemma_id = ?',
                  [id],
                ).first['n']
                as int;
        expect(forms.length, independent, reason: id);
      }
    });

    test('the filter drops exactly the lemmas nothing can ask about', () {
      // NOT A1: every A1 lemma has a usable sense, so a slice over it would
      // drop nothing and this test would pass without its loop body ever
      // running. B1 carries the bundle's only lemma with no usable sense at
      // all (`drama` — see the matching pin in
      // `level_import_service_test.dart`'s "the largest level imports whole,
      // minus its one unusable lemma"), so this is the level that can
      // actually exercise the drop path.
      final level = dictionary
          .levelLemmas(cursorByLevel: {'B1': 0}, limit: 10000)
          .toList();
      expect(level, hasLength(dictionary.levelCounts['B1']!));

      final slice = dictionary.sliceForLemmas(level);
      final kept = {for (final l in slice.lemmas) l['id'] as String};
      final dropped = level
          .map((l) => l['id'] as String)
          .where((id) => !kept.contains(id))
          .toList();

      expect(
        dropped,
        isNotEmpty,
        reason:
            'B1 should have dropped its one unusable lemma; if this is '
            'empty the loop below never ran and proved nothing',
      );
      expect(
        [for (final id in dropped) dictionary.lemmaById(id)!['text']],
        contains('drama'),
        reason:
            'the day this fails, either the bundle grew a second '
            'unusable lemma or the import started dropping the wrong rows',
      );
      for (final id in dropped) {
        expect(
          slice.sensesByLemma[id]!.every(
            (s) => GlossText.isEmpty(s['gloss'] as String),
          ),
          isTrue,
          reason: '$id was dropped but has a usable gloss',
        );
      }
    });
  });

  group('folding', () {
    test('foldAccents is foldEs, on every headword in the bundle', () {
      // The delegation is the point: three designs each proposed their own copy
      // of accent folding, and this asserts there is now exactly one.
      for (final row in dictionary.db.select('SELECT text FROM lemma')) {
        final text = row['text'] as String;
        expect(BundledDictionary.foldAccents(text), foldEs(text), reason: text);
      }
      expect(BundledDictionary.foldAccents('AÑO'), 'año');
      expect(BundledDictionary.foldAccents('está'), 'esta');
    });

    test('SQL sees the same fold Dart does', () {
      // `fold_es` is registered as a UDF calling foldEs itself, so this is
      // really asserting that registration happened on this connection —
      // including the one a spawned isolate opens through fromFile.
      final mismatches = dictionary.db.select(
        'SELECT text, fold_es(text) AS folded FROM lemma',
      );
      for (final row in mismatches) {
        final text = row['text'] as String;
        expect(row['folded'], foldEs(text), reason: text);
      }

      expect(
        dictionary.db.select("SELECT fold_ru('Счёт') AS f").first['f'],
        'счет',
      );
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/level/cefr_level.dart';

/// The v3 level/topic read surface, measured against the REAL shipped
/// bundle — same convention as `examples_bundle_test.dart`: a rebuilt bundle
/// that breaks these facts is supposed to fail here.
void main() {
  late BundledDictionary dictionary;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });
  tearDownAll(() => dictionary.dispose());

  test('every lemma carries a known CEFR level', () {
    final distinct = dictionary.db.select('SELECT DISTINCT level FROM lemma');
    final seen = {for (final row in distinct) row['level']};
    expect(seen, isNot(contains(null)));
    expect(seen, everyElement(isIn(cefrLevels)));
  });

  test('meta level counts match the table', () {
    final counts = dictionary.levelCounts;
    expect(counts.keys, containsAll(cefrLevels));
    for (final level in cefrLevels) {
      final n =
          dictionary.db.select(
                'SELECT COUNT(*) AS n FROM lemma WHERE level = ?',
                [level],
              ).first['n']
              as int;
      expect(counts[level], n, reason: 'meta count for $level');
    }
  });

  test('levelLemmas pages by freq_global per level cursor', () {
    final first = dictionary.levelLemmas(cursorByLevel: {'A1': 0}, limit: 10);
    expect(first, hasLength(10));
    final freqs = [for (final row in first) row['freq_global'] as int];
    for (var i = 1; i < freqs.length; i++) {
      expect(freqs[i], greaterThan(freqs[i - 1]));
    }

    final next = dictionary.levelLemmas(
      cursorByLevel: {'A1': freqs.last},
      limit: 10,
    );
    expect([
      for (final row in next) row['freq_global'] as int,
    ], everyElement(greaterThan(freqs.last)));
    final firstIds = {for (final row in first) row['id']};
    expect(firstIds.intersection({for (final row in next) row['id']}), isEmpty);
  });

  test('levelLemmas interleaves enabled levels by global frequency', () {
    final rows = dictionary.levelLemmas(
      cursorByLevel: {'A1': 0, 'B1': 0},
      limit: 40,
    );
    final expected = dictionary.db.select(
      "SELECT id FROM lemma WHERE level IN ('A1', 'B1') "
      'AND freq_global > 0 ORDER BY freq_global, id LIMIT 40',
    );
    expect(
      [for (final row in rows) row['id']],
      [for (final row in expected) row['id']],
    );
  });

  // Every A1 lemma in this page has a usable sense, so this only exercises the
  // KEPT side. The drop side — a lemma every one of whose senses is
  // unusable — has exactly one bundle-wide example, in B1, and is pinned in
  // `examples_bundle_test.dart` instead of being duplicated here.
  test('sliceForLemmas keeps a lemma with a usable sense, unusable senses '
      'included', () {
    final lemmas = dictionary
        .levelLemmas(cursorByLevel: {'A1': 0}, limit: 20)
        .toList();
    final slice = dictionary.sliceForLemmas(lemmas);
    expect(slice.lemmas, isNotEmpty);
    for (final lemma in slice.lemmas) {
      expect(
        slice.firstUsableSense(lemma['id'] as String),
        isNotNull,
        reason: '${lemma['text']} has no usable sense yet was kept',
      );
    }
    // Every kept lemma keeps ALL its senses, unusable ones included.
    for (final lemma in slice.lemmas) {
      final own =
          dictionary.db.select(
                'SELECT COUNT(*) AS n FROM sense WHERE lemma_id = ?',
                [lemma['id']],
              ).first['n']
              as int;
      expect(slice.sensesByLemma[lemma['id']], hasLength(own));
    }
  });

  test('topics exist and every tag joins a real lemma', () {
    final topics = dictionary.topics();
    expect(topics, isNotEmpty);
    final orphans =
        dictionary.db
                .select(
                  'SELECT COUNT(*) AS n FROM lemma_topic lt '
                  'LEFT JOIN lemma l ON l.id = lt.lemma_id WHERE l.id IS NULL',
                )
                .first['n']
            as int;
    expect(orphans, 0);
  });

  test('browse filters by level and by topic', () {
    final page = dictionary.browse(limit: 20, level: 'A1');
    expect(page, isNotEmpty);
    expect({for (final row in page) row['level']}, {'A1'});

    final topicId = dictionary.topics().first['id'] as int;
    final byTopic = dictionary.browse(limit: 20, topicId: topicId);
    expect(byTopic, isNotEmpty);
    for (final row in byTopic) {
      expect(
        dictionary.db.select(
          'SELECT 1 FROM lemma_topic WHERE lemma_id = ? AND topic_id = ?',
          [row['id'], topicId],
        ),
        isNotEmpty,
      );
    }
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/domain/conjugation/conjugation_paradigm.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// The registry is a hand-written mirror of what `conjugate.py` emits, and the
/// two live in different languages in different directories on different
/// release schedules. This suite exists to make that split safe: the first
/// group checks the registry against the SHIPPED BUNDLE, so a tense the
/// generator adds or renames fails here rather than silently disappearing off
/// the word card.
void main() {
  group('registry vs the shipped bundle', () {
    late sql.Database bundle;

    setUpAll(() {
      final path = 'assets/dictionary/dictionary.sqlite';
      expect(
        File(path).existsSync(),
        isTrue,
        reason: 'the bundle is the reference this suite checks against',
      );
      bundle = sql.sqlite3.open(path, mode: sql.OpenMode.readOnly);
    });

    tearDownAll(() => bundle.close());

    test('every (mood, tense) in the bundle resolves to a known tense', () {
      final rows = bundle.select(
        'SELECT DISTINCT mood, tense FROM conjugation ORDER BY mood, tense',
      );
      final unresolved = <String>[];
      for (final row in rows) {
        final mood = row['mood'] as String;
        final tense = row['tense'] as String;
        if (ConjugationTense.fromDb(mood, tense) == null) {
          unresolved.add('$mood/$tense');
        }
      }
      expect(
        unresolved,
        isEmpty,
        reason: 'the bundle names slots the registry has no entry for; add '
            'them to ConjugationTense or the word card will hide these forms',
      );
    });

    test('every registry tense exists in the bundle', () {
      // The other direction, and it catches the likelier mistake: a typo in a
      // `dbTense` string produces an entry that matches nothing, which no
      // amount of using the app would reveal.
      final present = {
        for (final row in bundle.select(
          'SELECT DISTINCT mood, tense FROM conjugation',
        ))
          '${row['mood']}/${row['tense']}',
      };
      final missing = [
        for (final tense in ConjugationTense.values)
          if (!present.contains('${tense.mood.dbValue}/${tense.dbTense}'))
            tense.name,
      ];
      expect(missing, isEmpty);
    });

    test('the bundle carries all 25 tenses for a regular verb', () {
      final count = bundle.select(
        // Single quotes: SQLite reads a double-quoted "/" as an identifier.
        "SELECT COUNT(DISTINCT mood || '/' || tense) AS n FROM conjugation c "
        'JOIN lemma l ON l.id = c.lemma_id WHERE l.text = ?',
        ['hablar'],
      ).first['n'];
      expect(count, ConjugationTense.values.length);
    });

    test('is_irregular is per form, not per verb', () {
      // The regression this replaced: one flag for the whole verb meant
      // `tenemos` was tinted as an irregular stem alongside `tengo`.
      String formOf(String lemma, String tense, int person, String number) =>
          bundle.select(
            'SELECT form, is_irregular FROM conjugation c '
            'JOIN lemma l ON l.id = c.lemma_id '
            'WHERE l.text = ? AND c.mood = ? AND c.tense = ? '
            'AND c.person = ? AND c.number = ?',
            [lemma, 'indicative', tense, person, number],
          ).first.values.join('|');

      expect(formOf('tener', 'presente', 1, 'sg'), 'tengo|1');
      expect(formOf('tener', 'presente', 1, 'pl'), 'tenemos|0');
      expect(formOf('hablar', 'presente', 1, 'sg'), 'hablo|0');
      // Sound-preserving spelling is not irregularity: a learner is taught
      // `buscar` as a regular verb.
      expect(formOf('buscar', 'preterito_indefinido', 1, 'sg'), 'busqué|0');
    });

    test('weather verbs carry only the third person singular', () {
      final persons = bundle
          .select(
            'SELECT DISTINCT person FROM conjugation c '
            'JOIN lemma l ON l.id = c.lemma_id WHERE l.text = ? '
            'ORDER BY person',
            ['llover'],
          )
          .map((row) => row['person'] as int)
          .toList();
      // 0 is the impersonal forms (llover, lloviendo, llovido); 3 is `llueve`.
      expect(persons, [0, 3]);
    });
  });

  group('display order', () {
    test('presente indicativo comes first and is the only one open', () {
      expect(ConjugationTense.values.first, ConjugationTense.presenteIndicativo);
      expect(
        ConjugationTense.values.where((t) => t.expandedByDefault),
        [ConjugationTense.presenteIndicativo],
      );
    });

    test('moods are contiguous, indicative first, impersonal last', () {
      final order = ConjugationTense.values.map((t) => t.mood).toList();
      expect(order.first, ConjugationMood.indicative);
      expect(order.last, ConjugationMood.impersonal);
      // Contiguous: each mood appears in exactly one run, so the accordion can
      // emit headers by walking the list once.
      final runs = <ConjugationMood>[];
      for (final mood in order) {
        if (runs.isEmpty || runs.last != mood) runs.add(mood);
      }
      expect(runs.length, runs.toSet().length);
    });

    test('a simple tense precedes the compound built on it', () {
      int at(ConjugationTense tense) => ConjugationTense.values.indexOf(tense);
      expect(
        at(ConjugationTense.presenteIndicativo),
        lessThan(at(ConjugationTense.preteritoPerfecto)),
      );
      expect(
        at(ConjugationTense.futuro),
        lessThan(at(ConjugationTense.futuroPerfecto)),
      );
    });
  });

  group('drillability', () {
    test('the archaic tenses are shown but never drilled', () {
      final archaic = ConjugationTense.values.where(
        (t) => t.tier == ConjugationTier.archaic,
      );
      expect(archaic, isNotEmpty);
      for (final tense in archaic) {
        expect(tense.drillable, isFalse, reason: tense.name);
        expect(tense.selectedByDefault, isFalse, reason: tense.name);
      }
      expect(
        ConjugationTense.futuroSubjuntivo.tier,
        ConjugationTier.archaic,
        reason: '`hablare` is not a form to test a learner on',
      );
    });

    test('the impersonal forms are never drilled', () {
      for (final tense in ConjugationTense.ofMood(ConjugationMood.impersonal)) {
        expect(tense.isFinite, isFalse, reason: tense.name);
        expect(tense.drillable, isFalse, reason: tense.name);
      }
    });

    test('every drillable tense is finite and current', () {
      for (final tense in ConjugationTense.drillableTenses) {
        expect(tense.isFinite, isTrue, reason: tense.name);
        expect(tense.tier, isNot(ConjugationTier.archaic), reason: tense.name);
      }
    });
  });

  group('ConjugationDrillFilter', () {
    test('the default selection is the core finite tenses', () {
      final filter = ConjugationDrillFilter.defaults();
      expect(filter.isEmpty, isFalse);
      expect(filter.tenses, contains(ConjugationTense.presenteIndicativo));
      expect(filter.tenses, contains(ConjugationTense.preteritoIndefinido));
      expect(filter.tenses, isNot(contains(ConjugationTense.futuroSubjuntivo)));
      expect(filter.tenses, isNot(contains(ConjugationTense.gerundio)));
    });

    test('admits only rows of a selected tense', () {
      final filter = ConjugationDrillFilter(
        tenses: {ConjugationTense.preteritoIndefinido},
      );
      expect(
        filter.admits(
          mood: 'indicative',
          tense: 'preterito_indefinido',
          isIrregular: false,
          person: 1,
        ),
        isTrue,
      );
      expect(
        filter.admits(
          mood: 'indicative',
          tense: 'presente',
          isIrregular: false,
          person: 1,
        ),
        isFalse,
      );
    });

    test('the two moods sharing a tense name do not collide', () {
      // `presente` names a tense in both the indicative and the subjunctive.
      // A filter on one must not admit the other.
      final filter = ConjugationDrillFilter(
        tenses: {ConjugationTense.presenteSubjuntivo},
      );
      expect(
        filter.admits(
          mood: 'subjunctive',
          tense: 'presente',
          isIrregular: false,
          person: 1,
        ),
        isTrue,
      );
      expect(
        filter.admits(
          mood: 'indicative',
          tense: 'presente',
          isIrregular: false,
          person: 1,
        ),
        isFalse,
      );
    });

    test('irregularOnly drops the regular forms of an irregular verb', () {
      final filter = ConjugationDrillFilter(
        tenses: {ConjugationTense.presenteIndicativo},
        irregularOnly: true,
      );
      // `tengo`
      expect(
        filter.admits(
          mood: 'indicative',
          tense: 'presente',
          isIrregular: true,
          person: 1,
        ),
        isTrue,
      );
      // `tenemos` — same verb, same tense, regular form
      expect(
        filter.admits(
          mood: 'indicative',
          tense: 'presente',
          isIrregular: false,
          person: 1,
        ),
        isFalse,
      );
    });

    test('an impersonal row is never admitted, whatever is selected', () {
      final filter = ConjugationDrillFilter(
        tenses: ConjugationTense.values.toSet(),
      );
      expect(
        filter.admits(
          mood: 'impersonal',
          tense: 'gerundio',
          isIrregular: false,
          person: 0,
        ),
        isFalse,
      );
    });

    test('an unknown slot is not admitted', () {
      final filter = ConjugationDrillFilter(
        tenses: ConjugationTense.values.toSet(),
      );
      expect(
        filter.admits(
          mood: 'optative',
          tense: 'invented',
          isIrregular: false,
          person: 1,
        ),
        isFalse,
      );
    });

    test('equality ignores set order', () {
      const a = ConjugationDrillFilter(
        tenses: {
          ConjugationTense.presenteIndicativo,
          ConjugationTense.futuro,
        },
      );
      const b = ConjugationDrillFilter(
        tenses: {
          ConjugationTense.futuro,
          ConjugationTense.presenteIndicativo,
        },
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });
}

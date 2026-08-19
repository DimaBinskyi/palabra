import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';

/// `SourceKind.catalogLevel` — the provenance of a level-import unit.
///
/// `textEnum` stores the NAME as plain TEXT with no CHECK constraint, so
/// adding an enum value is migration-safe; this test is the proof that the
/// stored string is what a future build will read back.
void main() {
  test('catalogLevel is stored by name and read back', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);

    await db.into(db.lemmas).insert(
      LemmasCompanion.insert(
        id: 'lemma',
        word: 'casa',
        language: 'es',
        partOfSpeech: 'noun',
        dataSource: DataSource.openData,
        createdAt: 1,
        updatedAt: 1,
      ),
    );
    await db.into(db.senses).insert(
      SensesCompanion.insert(
        id: 'sense',
        lemmaId: 'lemma',
        gloss: 'дом',
        dataSource: DataSource.openData,
        createdAt: 1,
        updatedAt: 1,
      ),
    );
    await db.into(db.learningUnits).insert(
      LearningUnitsCompanion.insert(
        id: 'unit',
        kind: UnitKind.sense,
        senseId: const Value('sense'),
        status: UnitStatus.active,
        createdAt: 1,
        updatedAt: 1,
      ),
    );
    await db.into(db.sources).insert(
      SourcesCompanion.insert(
        id: 'src',
        learningUnitId: 'unit',
        kind: SourceKind.catalogLevel,
        capturedAt: 1,
        note: const Value('A1'),
        createdAt: 1,
        updatedAt: 1,
      ),
    );

    final row = await db.select(db.sources).getSingle();
    expect(row.kind, SourceKind.catalogLevel);
    final raw = await db.customSelect('SELECT kind FROM sources').getSingle();
    expect(raw.read<String>('kind'), 'catalogLevel');
  });
}

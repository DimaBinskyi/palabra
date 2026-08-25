import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../domain/text/text_fold.dart';
import '../domain/time/clock.dart';
import 'db/app_database.dart';
import 'db/tables.dart';
import 'queries.dart';

/// The user's edits to their own reference data.
///
/// Separated from `CaptureRepository` because the two write for opposite
/// reasons: capture COPIES what the bundle says, editing REPLACES it. Keeping
/// them apart is what makes the one-way `dataSource` flip legible — every write
/// in this file marks its row as the user's, and no write anywhere else does.
///
/// A note on licensing, so nobody over-engineers this: a private edit triggers
/// no CC BY-SA obligation. Its conditions attach on distribution and nothing
/// here leaves the device. [DataSource.user] earns its place for two other
/// reasons — it marks rows a future bundle upgrade must not overwrite, and it
/// stops the attribution screen from claiming Wiktionary provenance for a
/// sentence the user wrote.
class EditingRepository {
  EditingRepository(this._db, {this.clock = const SystemClock()});

  final AppDatabase _db;

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;
  static const _uuid = Uuid();

  /// Replaces a sense's translation with the user's own wording.
  ///
  /// The user's phrasing is usually the one that recalls the word, so this is a
  /// normal thing to do rather than an escape hatch. Three things happen
  /// together and must: `glossFolded` is recomputed (a stale fold makes the
  /// word unfindable by search, silently); the pre-edit text is preserved in
  /// [Senses.originalGloss] the FIRST time only, because that is the reading
  /// the attribution and any future re-import need and it exists nowhere else
  /// once overwritten; and `dataSource` becomes [DataSource.user].
  ///
  /// Throws [ArgumentError] on an empty gloss — a sense with no translation is
  /// a unit no exercise can ask about, and the app already has 122 of those it
  /// did not choose.
  Future<void> editGloss({
    required String senseId,
    required String gloss,
  }) async {
    final text = gloss.trim();
    if (text.isEmpty) {
      throw ArgumentError.value(
        gloss,
        'gloss',
        'a translation cannot be empty',
      );
    }

    await _db.transaction(() async {
      final sense = await _senseOrThrow(senseId);
      if (sense.gloss == text) return;

      await (_db.update(_db.senses)..where((s) => s.id.equals(senseId))).write(
        SensesCompanion(
          gloss: Value(text),
          glossFolded: Value(foldRu(text)),
          // Only ever captured once: a second edit must still be able to get
          // back to what the dictionary said, not to the user's first attempt.
          originalGloss: Value(sense.originalGloss ?? sense.gloss),
          dataSource: const Value(DataSource.user),
          updatedAt: Value(clock.nowMs()),
        ),
      );
    });
  }

  /// Puts the dictionary's wording back, from [Senses.originalGloss].
  ///
  /// `originalGloss` is deliberately KEPT and `dataSource` stays
  /// [DataSource.user]. Both are one-way on purpose: the original `dataSource`
  /// — `openData` or `aiFilled` — is not recorded anywhere, so restoring it
  /// would mean guessing which of two provenance claims to make about a row.
  /// Staying `user` under-claims, and under-claiming is the safe direction for
  /// an attribution screen.
  ///
  /// Returns false when there was nothing to revert to.
  Future<bool> revertGloss(String senseId) async {
    return _db.transaction(() async {
      final sense = await _senseOrThrow(senseId);
      final original = sense.originalGloss;
      if (original == null || original == sense.gloss) return false;

      await (_db.update(_db.senses)..where((s) => s.id.equals(senseId))).write(
        SensesCompanion(
          gloss: Value(original),
          glossFolded: Value(foldRu(original)),
          updatedAt: Value(clock.nowMs()),
        ),
      );
      return true;
    });
  }

  /// Adds a meaning the dictionary does not have.
  ///
  /// Appended after every existing sense, so the bundled numbering the word
  /// card and the level importer both key on (`orderIndex == 0` is the sense
  /// that becomes a unit) is never disturbed. Creating a learning unit for it
  /// is a separate, deliberate act — `CaptureRepository.ensureUnitForSense`.
  Future<String> addUserSense({
    required String lemmaId,
    required String gloss,
    String? definition,
  }) async {
    final text = gloss.trim();
    if (text.isEmpty) {
      throw ArgumentError.value(
        gloss,
        'gloss',
        'a translation cannot be empty',
      );
    }

    return _db.transaction(() async {
      // Counts REMOVED senses too: `captureSense` finds an existing sense by
      // `(lemma_id, order_index)` without filtering, so reusing a removed
      // sense's index would make that lookup match two rows and throw.
      final highest = _db.senses.orderIndex.max();
      final query = _db.selectOnly(_db.senses)
        ..addColumns([highest])
        ..where(_db.senses.lemmaId.equals(lemmaId));
      final nextIndex = ((await query.getSingle()).read(highest) ?? -1) + 1;

      final now = clock.nowMs();
      final id = _uuid.v4();
      await _db
          .into(_db.senses)
          .insert(
            SensesCompanion.insert(
              id: id,
              lemmaId: lemmaId,
              gloss: text,
              glossFolded: Value(foldRu(text)),
              definition: Value(definition),
              orderIndex: Value(nextIndex),
              dataSource: DataSource.user,
              createdAt: now,
              updatedAt: now,
            ),
          );
      return id;
    });
  }

  /// Points an untouched unit at a different sense of the same lemma.
  ///
  /// The fix for «я поймал не то значение», and it is only ever legal while the
  /// unit is still in the Inbox with no review history. Moving `senseId` on a
  /// unit that has been reviewed would attach an FSRS curve built from
  /// answering one meaning to a different meaning — the schedule would look
  /// healthy and would be describing a word the user has never been asked.
  /// Throws [StateError] rather than silently doing something defensible.
  Future<void> retargetUnit({
    required String unitId,
    required String senseId,
  }) async {
    await _db.transaction(() async {
      final unit = await (_db.select(
        _db.learningUnits,
      )..where((u) => alive(u) & u.id.equals(unitId))).getSingleOrNull();
      if (unit == null) {
        throw StateError('learning unit $unitId does not exist');
      }
      if (unit.kind != UnitKind.sense) {
        throw StateError(
          'only a sense unit can be retargeted; $unitId is a ${unit.kind.name}',
        );
      }
      if (unit.status != UnitStatus.inbox || unit.reps != 0) {
        throw StateError(
          'unit $unitId has left the inbox (status ${unit.status.name}, '
          '${unit.reps} reviews); retargeting it would attach its FSRS history '
          'to a different meaning',
        );
      }

      await _senseOrThrow(senseId);

      await (_db.update(
        _db.learningUnits,
      )..where((u) => u.id.equals(unitId))).write(
        LearningUnitsCompanion(
          senseId: Value(senseId),
          updatedAt: Value(clock.nowMs()),
        ),
      );
    });
  }

  Future<Sense> _senseOrThrow(String senseId) async {
    final sense = await (_db.select(
      _db.senses,
    )..where((s) => alive(s) & s.id.equals(senseId))).getSingleOrNull();
    if (sense == null) throw StateError('sense $senseId does not exist');
    return sense;
  }
}

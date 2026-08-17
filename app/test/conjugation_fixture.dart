import 'package:drift/drift.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/queries.dart';

/// Puts a verb's six `presente` forms into the deck, for suites that need one.
///
/// Fixtures used to call `CaptureRepository.createConjugationUnits(lemmaId)`,
/// which made a learning unit for every copied form of a verb. That method is
/// gone: the bundle carries 123 forms per verb across 25 tenses, so enrolling a
/// whole paradigm at once would be exactly the flood the design avoids, and
/// units are created lazily now — one per form actually practised, through
/// [CaptureRepository.ensureUnitForForm].
///
/// Several suites still need «a verb whose forms are in the deck» to assert
/// sibling spacing, soft-delete cascades and word-card grouping, and they were
/// written around the six-unit shape. This builds that shape on purpose:
/// narrowed to the present indicative, in pronoun order, which is both what the
/// old method produced and what a user drilling the default tense selection
/// would end up with.
///
/// Returns the created unit ids, in pronoun order, so a caller can keep using
/// them as a stable list.
Future<List<String>> enrolPresente(
  AppDatabase db,
  CaptureRepository capture,
  String lemmaId, {
  int? dueAt,
}) async {
  final forms =
      await (db.select(db.conjugationForms)..where(
            (f) =>
                alive(f) &
                f.lemmaId.equals(lemmaId) &
                f.mood.equals('indicative') &
                f.tense.equals('presente'),
          ))
          .get();

  // yo, tú, él, nosotros, vosotros, ellos — so creation order, and every
  // id-tied tie-break downstream, is stable.
  forms.sort((a, b) {
    final byNumber = (a.number == 'sg' ? 0 : 1).compareTo(
      b.number == 'sg' ? 0 : 1,
    );
    return byNumber != 0 ? byNumber : a.person.compareTo(b.person);
  });

  return [
    for (final form in forms)
      await capture.ensureUnitForForm(form.id, dueAt: dueAt),
  ];
}

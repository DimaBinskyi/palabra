/// Which tenses a Spanish verb has, in what order, and how prominent each one is.
///
/// The bundle stores `mood` and `tense` as free text — deliberately, because
/// the generator in `tools/dictionary-pipeline/conjugate.py` owns what a slot
/// IS and the app should not need a schema migration to learn about a tense.
/// This is the other half of that arrangement: the one place that knows what
/// those strings MEAN, what to call them, and where they belong on a screen.
///
/// It holds Spanish and structure, not Russian. `pretérito indefinido` is the
/// name of the thing in the language being learned and belongs with the forms;
/// the Russian gloss under it is UI copy and lives in `app_ru.arb` like every
/// other string in the product.
library;

import 'package:flutter/foundation.dart' show immutable;

/// The four moods, which are the accordion's top-level grouping.
enum ConjugationMood {
  indicative('indicative', 'Indicativo'),
  subjunctive('subjunctive', 'Subjuntivo'),
  imperative('imperative', 'Imperativo'),

  /// Infinitive, gerund and participle. Not a mood in any grammar, but they
  /// have to hang somewhere and they behave like one here: a section of forms
  /// with no person.
  impersonal('impersonal', 'Formas impersonales');

  const ConjugationMood(this.dbValue, this.spanish);

  /// Exactly what `conjugation_forms.mood` holds.
  final String dbValue;

  /// The Spanish name, as a textbook prints it.
  final String spanish;

  static ConjugationMood? fromDb(String value) {
    for (final mood in values) {
      if (mood.dbValue == value) return mood;
    }
    return null;
  }
}

/// How much of a learner's attention a tense deserves.
///
/// Not a difficulty rating — a frequency one. It decides three things and
/// nothing else: whether a word-card section starts expanded, whether the
/// tense is pre-ticked in the practice picker, and the order tenses are
/// offered in.
enum ConjugationTier {
  /// Met in the first year. `hablo`, `hablé`, `hablaba`, `he hablado`.
  core,

  /// Real, current Spanish that a learner reaches later. `hablara`,
  /// `habría hablado`, `no hables`.
  extended,

  /// Attested but effectively dead outside legal and literary registers:
  /// the future subjunctive (`hablare`) and the preterite anterior
  /// (`hube hablado`). Shipped because the paradigm is not complete without
  /// them and a reference table that quietly omits forms is lying, but never
  /// expanded by default and never drilled unless asked for by name.
  archaic,
}

/// One cell of the paradigm: a mood and tense pair, named and ranked.
///
/// The enum is the display order. Simple tenses before the compounds they
/// combine into, indicative before subjunctive before imperative, and the
/// non-finite forms last — which is the order every Spanish grammar prints,
/// and a learner who has to hunt for `presente` is being failed by the screen.
enum ConjugationTense {
  presenteIndicativo(
    ConjugationMood.indicative,
    'presente',
    'Presente',
    ConjugationTier.core,
  ),
  preteritoIndefinido(
    ConjugationMood.indicative,
    'preterito_indefinido',
    'Pretérito indefinido',
    ConjugationTier.core,
  ),
  preteritoImperfecto(
    ConjugationMood.indicative,
    'preterito_imperfecto',
    'Pretérito imperfecto',
    ConjugationTier.core,
  ),
  futuro(
    ConjugationMood.indicative,
    'futuro',
    'Futuro simple',
    ConjugationTier.core,
  ),
  condicional(
    ConjugationMood.indicative,
    'condicional',
    'Condicional simple',
    ConjugationTier.core,
  ),
  preteritoPerfecto(
    ConjugationMood.indicative,
    'preterito_perfecto',
    'Pretérito perfecto',
    ConjugationTier.core,
  ),
  preteritoPluscuamperfecto(
    ConjugationMood.indicative,
    'preterito_pluscuamperfecto',
    'Pretérito pluscuamperfecto',
    ConjugationTier.extended,
  ),
  futuroPerfecto(
    ConjugationMood.indicative,
    'futuro_perfecto',
    'Futuro perfecto',
    ConjugationTier.extended,
  ),
  condicionalPerfecto(
    ConjugationMood.indicative,
    'condicional_perfecto',
    'Condicional perfecto',
    ConjugationTier.extended,
  ),
  preteritoAnterior(
    ConjugationMood.indicative,
    'preterito_anterior',
    'Pretérito anterior',
    ConjugationTier.archaic,
  ),

  presenteSubjuntivo(
    ConjugationMood.subjunctive,
    'presente',
    'Presente',
    ConjugationTier.core,
  ),

  /// The two imperfect subjunctives are fully interchangeable in modern
  /// Spanish, which is why they are two tenses here rather than one with
  /// variants: a learner picks one and should be able to drill only that one.
  imperfectoSubjuntivoRa(
    ConjugationMood.subjunctive,
    'preterito_imperfecto_ra',
    'Pretérito imperfecto (-ra)',
    ConjugationTier.extended,
  ),
  imperfectoSubjuntivoSe(
    ConjugationMood.subjunctive,
    'preterito_imperfecto_se',
    'Pretérito imperfecto (-se)',
    ConjugationTier.extended,
  ),
  perfectoSubjuntivo(
    ConjugationMood.subjunctive,
    'preterito_perfecto',
    'Pretérito perfecto',
    ConjugationTier.extended,
  ),
  pluscuamperfectoSubjuntivoRa(
    ConjugationMood.subjunctive,
    'preterito_pluscuamperfecto_ra',
    'Pretérito pluscuamperfecto (-ra)',
    ConjugationTier.extended,
  ),
  pluscuamperfectoSubjuntivoSe(
    ConjugationMood.subjunctive,
    'preterito_pluscuamperfecto_se',
    'Pretérito pluscuamperfecto (-se)',
    ConjugationTier.extended,
  ),
  futuroSubjuntivo(
    ConjugationMood.subjunctive,
    'futuro',
    'Futuro simple',
    ConjugationTier.archaic,
  ),
  futuroPerfectoSubjuntivo(
    ConjugationMood.subjunctive,
    'futuro_perfecto',
    'Futuro perfecto',
    ConjugationTier.archaic,
  ),

  imperativoAfirmativo(
    ConjugationMood.imperative,
    'afirmativo',
    'Afirmativo',
    ConjugationTier.core,
  ),
  imperativoNegativo(
    ConjugationMood.imperative,
    'negativo',
    'Negativo',
    ConjugationTier.extended,
  ),

  infinitivo(
    ConjugationMood.impersonal,
    'infinitivo',
    'Infinitivo',
    ConjugationTier.core,
  ),
  gerundio(
    ConjugationMood.impersonal,
    'gerundio',
    'Gerundio',
    ConjugationTier.core,
  ),
  participio(
    ConjugationMood.impersonal,
    'participio',
    'Participio',
    ConjugationTier.core,
  ),
  infinitivoCompuesto(
    ConjugationMood.impersonal,
    'infinitivo_compuesto',
    'Infinitivo compuesto',
    ConjugationTier.extended,
  ),
  gerundioCompuesto(
    ConjugationMood.impersonal,
    'gerundio_compuesto',
    'Gerundio compuesto',
    ConjugationTier.extended,
  );

  const ConjugationTense(this.mood, this.dbTense, this.spanish, this.tier);

  final ConjugationMood mood;

  /// Exactly what `conjugation_forms.tense` holds. NOT unique on its own —
  /// `presente` and `futuro` each name a tense in two different moods, which
  /// is why every lookup here takes the pair.
  final String dbTense;

  /// The Spanish grammatical name, as a textbook prints it.
  final String spanish;

  final ConjugationTier tier;

  /// Whether this tense inflects for person at all.
  ///
  /// False only for the impersonal forms, and it is what tells the word card to
  /// print the tense name where the pronoun column would go, and the drill to
  /// leave these five slots alone: «hablar — ?, infinitivo» is not a question.
  bool get isFinite => mood != ConjugationMood.impersonal;

  /// Whether a word-card section for this tense starts open.
  bool get expandedByDefault => this == presenteIndicativo;

  /// Whether the practice picker pre-selects this tense.
  bool get selectedByDefault => tier == ConjugationTier.core && isFinite;

  /// Whether the drill may ever ask for this tense.
  ///
  /// The archaic tenses are excluded: a learner who is handed `hablareis` and
  /// told they got it wrong has been failed by the app, not by their memory.
  /// They remain visible on the word card, which is the honest split — a
  /// reference table should be complete, a drill should be useful.
  bool get drillable => isFinite && tier != ConjugationTier.archaic;

  /// The tense a `(mood, tense)` row belongs to, or null if the bundle names a
  /// slot this build has never heard of.
  ///
  /// Null rather than a throw, and the callers render such rows in an
  /// «other forms» group rather than dropping them. The bundle is generated by
  /// a separate tool on a separate schedule; a newer bundle naming a
  /// twenty-sixth tense must not blank out the word card.
  static ConjugationTense? fromDb(String mood, String tense) {
    for (final value in values) {
      if (value.mood.dbValue == mood && value.dbTense == tense) return value;
    }
    return null;
  }

  /// Every tense of one mood, in display order.
  static List<ConjugationTense> ofMood(ConjugationMood mood) => [
    for (final value in values)
      if (value.mood == mood) value,
  ];

  /// The tenses the practice picker offers, in display order.
  static List<ConjugationTense> get drillableTenses => [
    for (final value in values)
      if (value.drillable) value,
  ];
}

/// Which slots of the paradigm a practice session may draw from.
///
/// A value type because it is chosen on one screen, carried into another and
/// asserted about in tests — and because «the empty selection» has to be
/// representable and obviously wrong rather than silently meaning «all».
@immutable
class ConjugationDrillFilter {
  const ConjugationDrillFilter({
    required this.tenses,
    this.irregularOnly = false,
  });

  /// Every drillable tense, nothing filtered. What the picker opens on when
  /// the user has never chosen before.
  ConjugationDrillFilter.defaults()
    : tenses = {
        for (final tense in ConjugationTense.values)
          if (tense.selectedByDefault) tense,
      },
      irregularOnly = false;

  final Set<ConjugationTense> tenses;

  /// Restrict to forms that deviate from the regular pattern — `tengo` and
  /// `tienes` but not `tenemos`.
  ///
  /// Leans on `conjugation_forms.is_irregular` being a PER-FORM flag. It was
  /// a per-verb flag until the full paradigm landed, and this filter would
  /// have been useless with the old data: every form of `tener` carried it.
  final bool irregularOnly;

  bool get isEmpty => tenses.isEmpty;

  /// Whether one row of the paradigm may be asked.
  bool admits({
    required String mood,
    required String tense,
    required bool isIrregular,
    required int person,
  }) {
    if (irregularOnly && !isIrregular) return false;
    // Person 0 is an impersonal form. It has no pronoun to prompt with, so it
    // cannot be a drill question however the filter is set.
    if (person == 0) return false;
    final resolved = ConjugationTense.fromDb(mood, tense);
    return resolved != null && tenses.contains(resolved);
  }

  ConjugationDrillFilter copyWith({
    Set<ConjugationTense>? tenses,
    bool? irregularOnly,
  }) => ConjugationDrillFilter(
    tenses: tenses ?? this.tenses,
    irregularOnly: irregularOnly ?? this.irregularOnly,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ConjugationDrillFilter &&
          other.irregularOnly == irregularOnly &&
          other.tenses.length == tenses.length &&
          other.tenses.containsAll(tenses);

  @override
  int get hashCode => Object.hash(
    irregularOnly,
    Object.hashAllUnordered(tenses),
  );

  @override
  String toString() =>
      'ConjugationDrillFilter(${tenses.length} tenses'
      '${irregularOnly ? ', irregular only' : ''})';
}

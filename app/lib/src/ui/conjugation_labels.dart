/// The Russian names of the moods and tenses, in one place.
///
/// `ConjugationTense` carries the Spanish name, because that is the name of the
/// thing in the language being learned and belongs with the forms. The Russian
/// gloss under it is UI copy and lives in `app_ru.arb` like every other string
/// in the product — which leaves a 25-arm switch from the enum to the ARB
/// getters, and that switch is what this file exists to have exactly one of.
///
/// Two screens need it: the word card's paradigm accordion and the conjugation
/// mode's tense picker. Two copies of a 25-arm switch is how the same tense
/// comes to be called two different things on two screens, and how adding a
/// twenty-sixth compiles in one place and not the other.
library;

import '../domain/conjugation/conjugation_paradigm.dart';
import '../l10n/generated/app_localizations.dart';

/// «изъявительное», «сослагательное», …
String conjugationMoodGloss(AppLocalizations l10n, ConjugationMood mood) =>
    switch (mood) {
      ConjugationMood.indicative => l10n.conjugationMoodIndicative,
      ConjugationMood.subjunctive => l10n.conjugationMoodSubjunctive,
      ConjugationMood.imperative => l10n.conjugationMoodImperative,
      ConjugationMood.impersonal => l10n.conjugationMoodImpersonal,
    };

/// «настоящее», «простое прошедшее», …
///
/// Exhaustive on purpose — no default arm. A tense added to the registry has to
/// break this switch at compile time, because the alternative is a section
/// heading that silently renders with no gloss.
String conjugationTenseGloss(AppLocalizations l10n, ConjugationTense tense) =>
    switch (tense) {
      ConjugationTense.presenteIndicativo =>
        l10n.conjugationTensePresenteIndicativo,
      ConjugationTense.preteritoIndefinido =>
        l10n.conjugationTensePreteritoIndefinido,
      ConjugationTense.preteritoImperfecto =>
        l10n.conjugationTensePreteritoImperfecto,
      ConjugationTense.futuro => l10n.conjugationTenseFuturo,
      ConjugationTense.condicional => l10n.conjugationTenseCondicional,
      ConjugationTense.preteritoPerfecto =>
        l10n.conjugationTensePreteritoPerfecto,
      ConjugationTense.preteritoPluscuamperfecto =>
        l10n.conjugationTensePreteritoPluscuamperfecto,
      ConjugationTense.futuroPerfecto => l10n.conjugationTenseFuturoPerfecto,
      ConjugationTense.condicionalPerfecto =>
        l10n.conjugationTenseCondicionalPerfecto,
      ConjugationTense.preteritoAnterior =>
        l10n.conjugationTensePreteritoAnterior,
      ConjugationTense.presenteSubjuntivo =>
        l10n.conjugationTensePresenteSubjuntivo,
      ConjugationTense.imperfectoSubjuntivoRa =>
        l10n.conjugationTenseImperfectoSubjuntivoRa,
      ConjugationTense.imperfectoSubjuntivoSe =>
        l10n.conjugationTenseImperfectoSubjuntivoSe,
      ConjugationTense.perfectoSubjuntivo =>
        l10n.conjugationTensePerfectoSubjuntivo,
      ConjugationTense.pluscuamperfectoSubjuntivoRa =>
        l10n.conjugationTensePluscuamperfectoSubjuntivoRa,
      ConjugationTense.pluscuamperfectoSubjuntivoSe =>
        l10n.conjugationTensePluscuamperfectoSubjuntivoSe,
      ConjugationTense.futuroSubjuntivo => l10n.conjugationTenseFuturoSubjuntivo,
      ConjugationTense.futuroPerfectoSubjuntivo =>
        l10n.conjugationTenseFuturoPerfectoSubjuntivo,
      ConjugationTense.imperativoAfirmativo =>
        l10n.conjugationTenseImperativoAfirmativo,
      ConjugationTense.imperativoNegativo =>
        l10n.conjugationTenseImperativoNegativo,
      ConjugationTense.infinitivo => l10n.conjugationTenseInfinitivo,
      ConjugationTense.gerundio => l10n.conjugationTenseGerundio,
      ConjugationTense.participio => l10n.conjugationTenseParticipio,
      ConjugationTense.infinitivoCompuesto =>
        l10n.conjugationTenseInfinitivoCompuesto,
      ConjugationTense.gerundioCompuesto =>
        l10n.conjugationTenseGerundioCompuesto,
    };

/// «INDICATIVO · изъявительное» — the heading both screens print over a run of
/// tenses of one mood.
String conjugationMoodHeading(AppLocalizations l10n, ConjugationMood mood) =>
    '${mood.spanish.toUpperCase()} · ${conjugationMoodGloss(l10n, mood)}';

/// Which questions a given unit can actually be asked.
///
/// One method per rule, because each rule exists for a different reason and
/// they are argued about separately. Together they answer two questions: what
/// may this unit be asked as, and — if the answer is "nothing" — WHY, so the
/// session can skip it honestly instead of grading it.
///
/// The skip is the load-bearing part. 122 of the bundle's senses ship with an
/// unusable gloss and each is its lemma's only sense; silently grading such a
/// unit `Again` would train FSRS to resurface, ever more often, a word the app
/// has no question for.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../data/db/tables.dart';
import '../text/gloss_text.dart';
import 'distractor_selector.dart' show DistractorMode;
import 'review_candidate.dart';

/// Why a unit cannot be asked at all.
enum UnitDefect {
  /// Every gloss on it is `GlossText.isEmpty`.
  ///
  /// The session skips the unit with NO ReviewLog and NO FSRS call, and lists
  /// it afterwards under «уточните перевод» — a defect the user can fix in one
  /// tap, which is the only reason it is worth naming rather than hiding.
  noUsableGloss,

  /// The row the unit points at is missing or empty.
  ///
  /// Not in the original spec, and it is not paranoia: `kind` and the three
  /// target foreign keys are guaranteed consistent by CHECK constraints, but
  /// the LEMMA behind a sense can be soft-deleted from the word card while a
  /// session holds the unit in memory, and then there is no Spanish surface to
  /// ask for. Without this the eligible set would come back empty with no
  /// defect, and «a non-defective unit always has an exercise» — the invariant
  /// the builder relies on — would be false.
  missingTarget,
}

/// Whether the pool can supply enough distractors for a given side of the card.
typedef DistractorAvailability = bool Function(DistractorMode mode);

/// The eligible types, or the reason there are none.
@immutable
class EligibilityVerdict {
  const EligibilityVerdict(this.types) : defect = null;

  const EligibilityVerdict.defective(UnitDefect this.defect) : types = const {};

  /// Empty only when [defect] is set — see [UnitDefect.missingTarget].
  final Set<ExerciseType> types;

  final UnitDefect? defect;

  bool get isDefective => defect != null;

  @override
  String toString() => isDefective
      ? 'EligibilityVerdict(defect: ${defect!.name})'
      : 'EligibilityVerdict(${types.map((t) => t.name).join(', ')})';
}

/// The rules. Pure: every data-backed judgement arrives as an argument.
class ExerciseEligibility {
  const ExerciseEligibility({this.ttsAvailable = false});

  /// Whether a Spanish voice is installed on this device.
  ///
  /// The single gate on [listening]. It ships opt-in — weight 0 in the default
  /// mix, reachable only from the mode selector — but even then it must not be
  /// OFFERED on a device that would answer with silence.
  final bool ttsAvailable;

  /// The full verdict for one unit.
  EligibilityVerdict evaluate({
    required ReviewCandidate candidate,
    required DistractorAvailability hasDistractors,
    required bool hasClozeSource,
  }) {
    final defect = defectOf(candidate);
    if (defect != null) return EligibilityVerdict.defective(defect);

    final types = <ExerciseType>{
      if (mcRecognition(candidate, hasDistractors: hasDistractors))
        ExerciseType.mcRecognition,
      if (mcProduction(candidate, hasDistractors: hasDistractors))
        ExerciseType.mcProduction,
      if (typedProduction(candidate)) ExerciseType.typedProduction,
      if (cloze(candidate, hasClozeSource: hasClozeSource)) ExerciseType.cloze,
      if (conjugationDrill(candidate)) ExerciseType.conjugationDrill,
      if (listening(candidate, hasDistractors: hasDistractors))
        ExerciseType.listening,
    };

    // The invariant the builder leans on: a unit that is not defective always
    // has something to be asked as. It holds because the two types that need
    // nothing but the row itself — typedProduction for a meaning,
    // conjugationDrill for a form — are exactly the two cases [defectOf] lets
    // through.
    assert(
      types.isNotEmpty,
      'no exercise for non-defective ${candidate.unitId}; either a rule got '
      'stricter or defectOf got laxer, and the session will now stall',
    );
    return EligibilityVerdict(types);
  }

  /// The reason this unit cannot be asked anything, or null.
  UnitDefect? defectOf(ReviewCandidate candidate) {
    switch (candidate.kind) {
      case UnitKind.conjugationForm:
        // No gloss is needed: the content is a grammatical slot. What IS needed
        // is the form itself and the headword to prompt with.
        final form = candidate.form?.form.trim() ?? '';
        final infinitive = candidate.lemma?.word.trim() ?? '';
        return form.isEmpty || infinitive.isEmpty
            ? UnitDefect.missingTarget
            : null;

      case UnitKind.sense:
      case UnitKind.phrase:
        final surface = candidate.targetSurface?.trim() ?? '';
        if (surface.isEmpty) return UnitDefect.missingTarget;
        final gloss = candidate.promptGloss ?? '';
        // Judged with `GlossText.isEmpty`, not `gloss.isEmpty`: one of the 122
        // unusable senses is the Wiktionary artifact `[[]]` and others are bare
        // register labels, all of which are non-empty strings that say nothing.
        return GlossText.isEmpty(gloss) ? UnitDefect.noUsableGloss : null;
    }
  }

  /// es→ru multiple choice.
  ///
  /// The ambiguity clause is the interesting half. «You learn meanings, not
  /// words» makes es→ru genuinely unanswerable for a lemma the user captured
  /// twice: shown `hacer`, they cannot know whether «делать» or «создавать» is
  /// the sense being asked for, the bundle has no `definition` to discriminate
  /// with, and 439 lemmas have 2 senses while 613 have 3 or more.
  bool mcRecognition(
    ReviewCandidate candidate, {
    required DistractorAvailability hasDistractors,
  }) =>
      _hasMeaning(candidate) &&
      !candidate.lemmaHasOtherSenseUnit &&
      hasDistractors(DistractorMode.recognition);

  /// ru→es multiple choice.
  ///
  /// Same as [mcRecognition] minus the ambiguity clause: shown «делать», there
  /// is exactly one Spanish word being asked for, however many senses it has.
  bool mcProduction(
    ReviewCandidate candidate, {
    required DistractorAvailability hasDistractors,
  }) => _hasMeaning(candidate) && hasDistractors(DistractorMode.production);

  /// ru→es typed.
  ///
  /// Needs nothing but a gloss and a surface, which is what makes it the floor
  /// of the eligible set for every meaning unit.
  bool typedProduction(ReviewCandidate candidate) => _hasMeaning(candidate);

  /// A blank in a real sentence.
  ///
  /// Available to a `conjugationForm` unit too, but only when a sentence
  /// contains THAT EXACT form — which `ClozeBuilder.targetSurfaces` enforces,
  /// so by the time [hasClozeSource] is true the question is already a fair one.
  bool cloze(ReviewCandidate candidate, {required bool hasClozeSource}) =>
      hasClozeSource;

  /// «hacer — tú, presente».
  ///
  /// The only thing a conjugation unit can be asked, apart from a cloze: its
  /// content is a grammatical slot, not a meaning, so there is no gloss to
  /// recognise or produce.
  bool conjugationDrill(ReviewCandidate candidate) =>
      candidate.kind == UnitKind.conjugationForm;

  /// Hear the word, pick the meaning. Opt-in, and never in the default mix.
  bool listening(
    ReviewCandidate candidate, {
    required DistractorAvailability hasDistractors,
  }) =>
      ttsAvailable &&
      _hasMeaning(candidate) &&
      // Same ambiguity clause as [mcRecognition], and for the same reason:
      // hearing `hacer` narrows nothing that seeing it would not.
      !candidate.lemmaHasOtherSenseUnit &&
      hasDistractors(DistractorMode.recognition);

  /// A unit whose content is a MEANING, with both halves of it present.
  ///
  /// `conjugationForm` units are excluded here rather than in each rule: their
  /// content is a slot, and every meaning-shaped question about them would be
  /// asking about the parent verb instead of the card in front of the user.
  static bool _hasMeaning(ReviewCandidate candidate) {
    if (candidate.kind == UnitKind.conjugationForm) return false;
    final surface = candidate.targetSurface?.trim() ?? '';
    if (surface.isEmpty) return false;
    return !GlossText.isEmpty(candidate.promptGloss ?? '');
  }
}

import 'package:flutter/material.dart';

import '../../../domain/review/exercise.dart';
import '../../../domain/review/exercise_answer.dart';
import '../../../domain/srs/grade_derivation.dart';
import '../../../domain/text/text_fold.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../theme/palabra_colors.dart';
import '../../../theme/palabra_spacing.dart';
import '../../../theme/palabra_typography.dart';
import '../../../ui/palabra_scaffold.dart';
import '../../../ui/spanish_text.dart';
import 'source_context_card.dart';

/// What the user is told after an answer.
///
/// Two rules shape everything here, and both come from the fact that the grade
/// is DERIVED rather than self-rated.
///
/// **It names the intended word.** A red cross tells the user they were wrong,
/// which they already know; the useful information is which word the card was
/// teaching, and after a tolerated miss what exactly was tolerated.
///
/// **It says WHY the grade was what it was.** `GradeReason` carries it, so
/// «почти — не хватает ударения» and «с подсказкой» come from the same verdict
/// the scheduler acted on and cannot drift away from it. A user who is told
/// nothing reads a shortened interval as arbitrary, and an arbitrary scheduler
/// is one nobody trusts.
///
/// A lapse additionally expands the [SourceContextCard]: the answer to «I keep
/// forgetting this» is «here is where you met it», not a counter.
class AnswerFeedbackPanel extends StatelessWidget {
  const AnswerFeedbackPanel({
    required this.feedback,
    required this.exercise,
    this.source,
    this.onShowCard,
    this.onPostpone,
    this.onAddContext,
    super.key,
  });

  final AnswerFeedback feedback;

  /// The question that was just answered. Its TYPE decides whether the correct
  /// answer is Spanish or Russian, which decides how it is rendered.
  final Exercise exercise;

  /// Where the word was met. Drawn only on a lapse — see [SourceContextCard].
  final SourceContextCard? source;

  /// Opens the word card. Null for a unit with no card to open.
  final VoidCallback? onShowCard;

  /// The two leech choices. Both null ⇒ no offer, which is also what happens
  /// once the user has taken one of them.
  final VoidCallback? onPostpone;
  final VoidCallback? onAddContext;

  /// Whether [AnswerFeedback.correctAnswerDisplay] is a Spanish surface or a
  /// Russian gloss.
  ///
  /// Exhaustive over the sealed [Exercise], with no default: a seventh exercise
  /// shape must break this switch rather than silently render Spanish upright.
  bool get _answerIsSpanish => switch (exercise) {
    // es→ru and listening both ANSWER with a Russian gloss.
    McRecognitionExercise() => false,
    ListeningExercise() => false,
    McProductionExercise() => true,
    TypedProductionExercise() => true,
    ClozeExercise() => true,
    ConjugationDrillExercise() => true,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final correct = feedback.result.derived?.isCorrect ?? false;
    final note = feedback.note;
    final reasonLine = _reasonLine(l10n);
    final spoken = exercise is ListeningExercise
        ? (exercise as ListeningExercise).spokenText
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The label appears only when the user did not get there: after a
        // correct answer «ПРАВИЛЬНЫЙ ОТВЕТ» above the word they just produced
        // is the app explaining itself to someone who was not confused.
        if (!correct) PalabraSectionLabel(l10n.reviewCorrectAnswer),

        // The written form of a listening prompt was withheld until now: it IS
        // the thing being learned, and the Russian gloss below only says which
        // one it was.
        if (spoken != null) ...[
          SpanishText(spoken, size: SpanishTextSize.title),
          const SizedBox(height: PalabraSpacing.xs),
        ],

        if (_answerIsSpanish)
          _AnswerWithAccents(
            answer: feedback.correctAnswerDisplay,
            // Highlighting is reserved for the one case it explains something.
            // Everywhere else a second colour on a word is decoration.
            highlightAccents: note?.kind == FeedbackNoteKind.accentMissing,
          )
        else
          Text(feedback.correctAnswerDisplay, style: PalabraTypography.gloss),

        if (note?.kind == FeedbackNoteKind.synonymAccepted) ...[
          const SizedBox(height: PalabraSpacing.sm),
          // Wrapped rather than interpolated: the Spanish word inside the
          // sentence stays italic serif, which is the whole rule.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: PalabraSpacing.xs,
            children: [
              Text(l10n.reviewSynonymHint, style: PalabraTypography.gloss),
              SpanishText(
                note?.target ?? feedback.correctAnswerDisplay,
                size: SpanishTextSize.inline,
              ),
            ],
          ),
        ] else if (reasonLine != null) ...[
          const SizedBox(height: PalabraSpacing.sm),
          Text(reasonLine, style: PalabraTypography.label),
        ],

        // `sourceContext` is non-null ONLY on a lapse — the factory decides
        // that, not this widget — so the gate is the flag itself.
        if (feedback.sourceContext != null && source != null) ...[
          const SizedBox(height: PalabraSpacing.lg),
          source!,
        ],

        if (feedback.result.becameLeech &&
            (onPostpone != null || onAddContext != null)) ...[
          const SizedBox(height: PalabraSpacing.lg),
          Text(l10n.reviewLeechPrompt, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.xs),
          // EXACTLY TWO CHOICES, and neither of them happens on its own. A
          // leech in this product is a word from the user's life that has come
          // loose, so auto-suspending it would be the app deciding to forget
          // something on the user's behalf.
          Wrap(
            spacing: PalabraSpacing.sm,
            children: [
              if (onPostpone != null)
                TextButton(
                  onPressed: onPostpone,
                  child: Text(l10n.reviewPostpone),
                ),
              if (onAddContext != null)
                TextButton(
                  onPressed: onAddContext,
                  child: Text(l10n.reviewAddContext),
                ),
            ],
          ),
        ],

        if (onShowCard != null) ...[
          const SizedBox(height: PalabraSpacing.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onShowCard,
              child: Text(l10n.reviewShowCard),
            ),
          ),
        ],
      ],
    );
  }

  /// The one line that explains the grade, or null when there is nothing to
  /// explain.
  ///
  /// `FeedbackNote` covers the three tolerance tiers; the other three reasons
  /// that cap a correct answer at Hard — slow, hint, retry — have no note
  /// because they need no target word, and they are exactly the cases where a
  /// user who is told nothing concludes the app is punishing them at random.
  String? _reasonLine(AppLocalizations l10n) {
    final note = feedback.note;
    if (note != null) {
      return switch (note.kind) {
        FeedbackNoteKind.accentMissing => l10n.reviewAccentMissing,
        FeedbackNoteKind.typoForgiven => l10n.reviewTypoForgiven,
        // Rendered as a rich line above, because it carries a Spanish word.
        FeedbackNoteKind.synonymAccepted => null,
      };
    }

    return switch (feedback.result.reason) {
      GradeReason.slow => l10n.reviewReasonSlow,
      GradeReason.hint => l10n.reviewReasonHint,
      GradeReason.retry => l10n.reviewReasonRetry,
      // `wrong` needs no line: the correct answer above IS the explanation.
      // `misTap` never reaches a panel — the session requeues and moves on.
      GradeReason.clean ||
      GradeReason.wrong ||
      GradeReason.misTap ||
      GradeReason.accent ||
      GradeReason.typo ||
      GradeReason.synonym ||
      null => null,
    };
  }
}

/// The correct answer, with its accents picked out in terracotta.
///
/// Only ever shown for an `accentOnly` match, where the user's answer
/// differed from this one in nothing BUT accents — so every accented character
/// here is precisely what was missing, and no comparison against what they
/// typed is needed to know it. `ñ` is never folded and therefore can never be
/// the difference, which is why it does not light up.
///
/// The one place in this feature that renders Spanish without [SpanishText]:
/// that widget has no span API, and a per-character colour needs one. The style
/// is still the same token, so the italic-serif rule holds.
class _AnswerWithAccents extends StatelessWidget {
  const _AnswerWithAccents({
    required this.answer,
    this.highlightAccents = false,
  });

  final String answer;
  final bool highlightAccents;

  @override
  Widget build(BuildContext context) {
    if (!highlightAccents) {
      return SpanishText(answer, size: SpanishTextSize.title);
    }

    final base = PalabraTypography.spanishTitle;
    final marked = base.copyWith(color: PalabraColors.terracotta);

    return Semantics(
      label: AppLocalizations.of(context).spanishSemantics(answer),
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: [
            for (final character in answer.characters)
              TextSpan(
                text: character,
                style: _isAccented(character) ? marked : base,
              ),
          ],
        ),
      ),
    );
  }

  /// True when folding the character changes it — i.e. it carries a diacritic
  /// the matcher would have forgiven. Delegates to `foldEs` so "accented" has
  /// one definition here and in the grader.
  static bool _isAccented(String character) =>
      foldEs(character) != character.toLowerCase();
}

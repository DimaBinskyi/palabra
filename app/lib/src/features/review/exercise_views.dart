/// The six ways this app asks a question.
///
/// One widget per shape of [Exercise], all of them built from the same three
/// pieces — a prompt, an answer area and a quiet row of escapes — so that a
/// session of mixed types reads as one screen changing its question rather than
/// six screens taking turns.
///
/// Two rules are structural rather than decorative:
///
/// **Every Spanish string goes through `SpanishText`.** Italic serif for
/// Spanish, upright serif for Russian, is what makes «which of these four is
/// the Spanish» answerable at a glance with no colour and no label — and it is
/// the product's single most identity-defining rule.
///
/// **The blank in a cloze is a fixed-width `_____`.** Never length-matched:
/// answer length is a free hint, and because the grade is DERIVED from
/// correctness and speed rather than self-rated, a free hint does not merely
/// flatter the user, it corrupts the scheduler's input. Length is available —
/// behind the hint button, which charges the grade for it.
///
/// Nothing here owns session state. The queue, the phase, the timer and the
/// tally live in `ReviewSessionController`; these widgets read it through
/// `ReviewSessionScope`, repaint at the LEAF with `ListenableBuilder`, and hold
/// exactly the state that dies with one question: which option was tapped, what
/// is in the text field, and whether the hint was spent.
library;

import 'package:flutter/material.dart';

import '../../domain/review/exercise.dart';
import '../../domain/srs/answer_match.dart';
import '../../domain/srs/grade_derivation.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_colors.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/spanish_text.dart';
import 'review_session_controller.dart';
import 'review_session_scope.dart';
import 'widgets/accent_key_row.dart';

// ---------------------------------------------------------------------------
// The six views
// ---------------------------------------------------------------------------

/// A multiple-choice question: es→ru or ru→es.
///
/// The two directions differ only in which side is Spanish, which is why they
/// are one widget with two constructors rather than two widgets that would
/// drift apart.
class McExerciseView extends StatelessWidget {
  const McExerciseView({
    required this.exercise,
    required this.prompt,
    required this.spanishOptions,
    super.key,
  });

  /// es→ru. The Spanish word is shown; the options are Russian glosses.
  McExerciseView.recognition(McRecognitionExercise exercise, {Key? key})
    : this(
        exercise: exercise,
        prompt: _SpanishPrompt(
          word: exercise.word,
          gender: exercise.gender,
          ipa: exercise.ipa,
        ),
        spanishOptions: false,
        key: key,
      );

  /// ru→es. The Russian gloss is shown; the options are Spanish words.
  McExerciseView.production(McProductionExercise exercise, {Key? key})
    : this(
        exercise: exercise,
        prompt: _GlossPrompt(exercise.glossPrompt),
        spanishOptions: true,
        key: key,
      );

  final Exercise exercise;
  final Widget prompt;
  final bool spanishOptions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _ExerciseLayout(
      label: spanishOptions
          ? l10n.reviewPromptProduction
          : l10n.reviewPromptRecognition,
      prompt: prompt,
      answer: _ChoiceAnswers(
        exercise: exercise,
        spanishOptions: spanishOptions,
      ),
    );
  }
}

/// The word is SPOKEN and the user picks the Russian meaning.
///
/// Opt-in only: weight 0 in every stage of the default mix and reachable only
/// by choosing «Аудирование» in the mode selector, because on Android the
/// system voice may fetch data over the network and this app's headline claim
/// is that it makes no network calls of its own.
///
/// The audio plays on a TAP, never automatically, and the timer is held for the
/// whole utterance — a card cannot be answered before it has been said, so
/// counting playback would make every listening answer look slow.
class ListeningExerciseView extends StatelessWidget {
  const ListeningExerciseView(this.exercise, {this.speak, super.key});

  final ListeningExercise exercise;

  /// Says the word. Null on a device with no Spanish voice, where the whole
  /// exercise is unreachable anyway.
  final Future<void> Function(String text)? speak;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ReviewSessionScope.of(context);

    return _ExerciseLayout(
      label: l10n.reviewPromptListening,
      prompt: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: speak == null
              ? null
              : () async {
                  session.audioStarted();
                  try {
                    await speak!(exercise.spokenText);
                  } finally {
                    session.audioFinished();
                  }
                },
          icon: const Icon(Icons.volume_up_outlined),
          label: Text(l10n.reviewPlayAgain),
        ),
      ),
      answer: _ChoiceAnswers(exercise: exercise, spanishOptions: false),
    );
  }
}

/// ru→es with no options: the user writes the Spanish word.
class TypedExerciseView extends StatelessWidget {
  const TypedExerciseView(this.exercise, {super.key});

  final TypedProductionExercise exercise;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _ExerciseLayout(
      label: l10n.reviewPromptProduction,
      prompt: _GlossPrompt(
        exercise.glossPrompt,
        meta: grammarMeta(
          l10n,
          partOfSpeech: exercise.partOfSpeech,
          gender: exercise.gender,
        ),
      ),
      answer: _TypedAnswer(exercise: exercise),
    );
  }
}

/// The internal placeholder a word the bundle never knew carries.
///
/// It is a database value, not a fact about the word, and «unknown» in the
/// middle of a Russian sentence is the app showing its own schema to somebody
/// who typed in their own translation.
const _unknownPartOfSpeech = 'unknown';

/// «noun · женский род» — a disambiguator, never a hint.
///
/// It narrows «дом»/«здание» without giving away a letter, and it is built the
/// way the word card and the Инбокс build theirs: the international part-of-
/// speech tag verbatim (`adj|noun` reads as `adj · noun`), the placeholder tag
/// dropped, and the GENDER in Russian — `m` and `f` are columns in a database,
/// not something a Russian sentence says out loud.
@visibleForTesting
String? grammarMeta(
  AppLocalizations l10n, {
  String? partOfSpeech,
  String? gender,
}) {
  final tags = [
    for (final tag in (partOfSpeech ?? '').split('|'))
      if (tag.isNotEmpty && tag != _unknownPartOfSpeech) tag,
  ];
  final parts = <String>[
    ...tags,
    if (gender != null && gender.isNotEmpty) l10n.wordCardGender(gender),
  ];
  // `wordCardGender` returns an empty string for a gender it has no word for,
  // which must not become a dangling separator.
  parts.removeWhere((part) => part.trim().isEmpty);
  return parts.isEmpty ? null : parts.join(' · ');
}

/// A real sentence with every occurrence of the target blanked out.
///
/// A choice below `master` and typed at it — difficulty grows WITHIN the type,
/// which keeps `review_logs.exercise_type` comparable across the whole history.
/// The translation is withheld until after the answer, because before it, it is
/// the answer.
class ClozeExerciseView extends StatelessWidget {
  const ClozeExerciseView(this.exercise, {super.key});

  final ClozeExercise exercise;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ReviewSessionScope.of(context);

    return _ExerciseLayout(
      label: l10n.reviewPromptCloze,
      // `blanked` already carries the fixed-width `_____`; the width is decided
      // in `cloze_builder.dart` so that the sentence and the grader can never
      // disagree about where the blank is.
      prompt: SpanishText(exercise.blanked, size: SpanishTextSize.title),
      answer: exercise.input == ExerciseInput.choice
          ? _ChoiceAnswers(exercise: exercise, spanishOptions: true)
          : _TypedAnswer(exercise: exercise),
      footnote: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final answered = session.phase != SessionPhase.question;
          final translation = exercise.translation;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (answered && translation != null && translation.isNotEmpty)
                Text(translation, style: PalabraTypography.gloss),
              // CC BY-SA obliges us to carry the citation verbatim, and a
              // bundled sentence is exactly the redistribution it covers.
              if (exercise.attribution != null) ...[
                const SizedBox(height: PalabraSpacing.xs),
                Text(exercise.attribution!, style: PalabraTypography.label),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// «hacer — tú, presente» → `haces`.
///
/// Six buttons drawn from one paradigm stop being a test very quickly, which is
/// why this becomes typed a stage earlier than the cloze does.
class ConjugationExerciseView extends StatelessWidget {
  const ConjugationExerciseView(this.exercise, {super.key});

  final ConjugationDrillExercise exercise;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return _ExerciseLayout(
      label: l10n.reviewPromptConjugation,
      prompt: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SpanishText(exercise.infinitive, size: SpanishTextSize.display),
          const SizedBox(height: PalabraSpacing.xs),
          // The slot itself is Spanish grammar («tú · presente»), so it stays in
          // the Spanish face rather than being translated into Russian
          // terminology the user does not need.
          SpanishText(
            '${exercise.pronoun} · ${exercise.tense}',
            size: SpanishTextSize.inline,
            color: PalabraColors.muted,
          ),
          if (exercise.gloss != null && exercise.gloss!.isNotEmpty) ...[
            const SizedBox(height: PalabraSpacing.xs),
            // A drill on a verb whose meaning has been forgotten is a spelling
            // test, and spelling is not what this exercise measures.
            Text(exercise.gloss!, style: PalabraTypography.gloss),
          ],
        ],
      ),
      answer: exercise.input == ExerciseInput.choice
          ? _ChoiceAnswers(exercise: exercise, spanishOptions: true)
          : _TypedAnswer(exercise: exercise),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared layout
// ---------------------------------------------------------------------------

/// Question above, answer below, with the page's breathing room stated once.
class _ExerciseLayout extends StatelessWidget {
  const _ExerciseLayout({
    required this.label,
    required this.prompt,
    required this.answer,
    this.footnote,
  });

  /// The Russian question line: «что это значит?».
  final String label;

  final Widget prompt;
  final Widget answer;

  /// The cloze translation and its attribution. Nothing else has one.
  final Widget? footnote;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: PalabraTypography.label),
        const SizedBox(height: PalabraSpacing.md),
        prompt,
        if (footnote != null) ...[
          const SizedBox(height: PalabraSpacing.sm),
          footnote!,
        ],
        const SizedBox(height: PalabraSpacing.xxl),
        answer,
      ],
    );
  }
}

/// A Spanish headword, with the two facts that are not hints.
class _SpanishPrompt extends StatelessWidget {
  const _SpanishPrompt({required this.word, this.gender, this.ipa});

  final String word;

  /// One of the densest error classes for a Russian speaker, and the bundle
  /// now carries it.
  final String? gender;

  final String? ipa;

  @override
  Widget build(BuildContext context) {
    // In Russian, exactly as the word card says it. A bare `f` under a headword
    // is a column name, and the gender of a Spanish noun is one of the densest
    // error classes there is for a Russian speaker — it is worth a word.
    final genderSaid = grammarMeta(
      AppLocalizations.of(context),
      gender: gender,
    );
    final meta = <String>[if (ipa != null && ipa!.isNotEmpty) ipa!, ?genderSaid];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SpanishText(word, size: SpanishTextSize.display),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: PalabraSpacing.xs),
          // IPA renders in the SANS: Literata is missing 22 of the characters
          // the bundle's transcriptions use, so 37% of them would be tofu in
          // the serif.
          Text(meta.join('  ·  '), style: PalabraTypography.ipa),
        ],
      ],
    );
  }
}

/// The Russian side of a card. Upright serif — never italic, which is reserved.
class _GlossPrompt extends StatelessWidget {
  const _GlossPrompt(this.gloss, {this.meta});

  final String gloss;
  final String? meta;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(gloss, style: PalabraTypography.textTheme.headlineMedium),
        if (meta != null) ...[
          const SizedBox(height: PalabraSpacing.xs),
          Text(meta!, style: PalabraTypography.label),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Answer areas
// ---------------------------------------------------------------------------

/// How one option is drawn once the answer is in.
enum _OptionState {
  /// Unanswered, or an option nobody picked.
  idle,

  /// The one that was right.
  correct,

  /// The one the user picked, and it was not the right one.
  chosen,
}

/// The tappable options, and the 50/50 escape.
///
/// The chosen key is held HERE rather than read back off the session: nothing
/// in `ReviewResult` records which option was tapped, and it is a fact about
/// this screen rather than about the schedule.
class _ChoiceAnswers extends StatefulWidget {
  const _ChoiceAnswers({required this.exercise, required this.spanishOptions});

  final Exercise exercise;

  /// Whether the OPTIONS are Spanish. False for es→ru and for listening, where
  /// they are Russian glosses.
  final bool spanishOptions;

  @override
  State<_ChoiceAnswers> createState() => _ChoiceAnswersState();
}

class _ChoiceAnswersState extends State<_ChoiceAnswers> {
  String? _chosen;
  bool _hintUsed = false;

  /// The 50/50: keep the correct option and one wrong one.
  ///
  /// A real hint rather than a cosmetic one, which is why it caps the grade at
  /// Hard — the user who needed it did not recall the word, and a scheduler
  /// told otherwise pushes it too far into the future.
  List<McOption> get _visibleOptions {
    final options = widget.exercise.options;
    if (!_hintUsed || options.length <= 2) return options;

    final correctKey = widget.exercise.correctKey;
    final correct = options.where((o) => o.key == correctKey);
    final wrong = options.where((o) => o.key != correctKey);
    if (correct.isEmpty || wrong.isEmpty) return options;

    // Filtered rather than rebuilt, so the surviving pair keeps the order the
    // seeded shuffle gave it: an answer that jumps to a fixed position when the
    // hint is spent is a tell the hint did not charge for.
    final kept = {correct.first.key, wrong.first.key};
    return [
      for (final option in options)
        if (kept.contains(option.key)) option,
    ];
  }

  Future<void> _choose(ReviewSessionController session, String key) async {
    // The session swallows a second submit anyway; stopping here as well keeps
    // the local highlight from moving to the option of a fat-fingered second
    // tap while the first write is still in flight.
    if (session.phase != SessionPhase.question) return;
    setState(() => _chosen = key);
    await session.submitChoice(key, hintUsed: _hintUsed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ReviewSessionScope.of(context);

    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final answered = session.phase != SessionPhase.question;
        final correctKey = widget.exercise.correctKey;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in _visibleOptions)
              Padding(
                padding: const EdgeInsets.only(bottom: PalabraSpacing.sm),
                child: _OptionTile(
                  text: option.text,
                  spanish: widget.spanishOptions,
                  state: !answered
                      ? _OptionState.idle
                      : option.key == correctKey
                      ? _OptionState.correct
                      : option.key == _chosen
                      ? _OptionState.chosen
                      : _OptionState.idle,
                  onTap: answered ? null : () => _choose(session, option.key),
                ),
              ),
            if (!answered)
              Wrap(
                spacing: PalabraSpacing.sm,
                children: [
                  if (!_hintUsed && widget.exercise.options.length > 2)
                    TextButton(
                      onPressed: () => setState(() => _hintUsed = true),
                      child: Text(l10n.reviewHint),
                    ),
                  // The honest escape from a four-option guess. Without it a
                  // user who does not know the word must gamble, and a lucky
                  // tap teaches the scheduler that they knew it — which is the
                  // one input FSRS cannot sanity-check.
                  TextButton(
                    onPressed: () => session.reveal(hintUsed: _hintUsed),
                    child: Text(l10n.reviewRevealAnswer),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// One option: a flat rectangle with a rule around it, never a radio button.
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.text,
    required this.spanish,
    required this.state,
    this.onTap,
  });

  final String text;
  final bool spanish;
  final _OptionState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Sage for the right answer and sand for the miss — deliberately NOT a
    // green/red pair. A scoreboard palette would import exactly the language
    // the product refuses to speak; what a wrong answer gets instead is a
    // sentence in the panel below.
    final background = switch (state) {
      _OptionState.correct => PalabraColors.sage,
      _OptionState.chosen => PalabraColors.sandTint,
      _OptionState.idle => PalabraColors.surfaceRaised,
    };
    final border = switch (state) {
      _OptionState.correct => PalabraColors.sageDark,
      _OptionState.chosen => PalabraColors.terracottaLight,
      _OptionState.idle => PalabraColors.hairline,
    };

    return Material(
      color: background,
      borderRadius: PalabraSpacing.cardRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: PalabraSpacing.cardRadius,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(
            minHeight: PalabraSpacing.minTapTarget,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: PalabraSpacing.lg,
            vertical: PalabraSpacing.md,
          ),
          decoration: BoxDecoration(
            borderRadius: PalabraSpacing.cardRadius,
            border: Border.fromBorderSide(
              BorderSide(color: border, width: PalabraSpacing.hairlineWidth),
            ),
          ),
          alignment: Alignment.centerLeft,
          child: spanish
              ? SpanishText(text, size: SpanishTextSize.body)
              : Text(text, style: PalabraTypography.gloss),
        ),
      ),
    );
  }
}

/// A text field, the accent row, and the two escapes.
class _TypedAnswer extends StatefulWidget {
  const _TypedAnswer({required this.exercise});

  final Exercise exercise;

  @override
  State<_TypedAnswer> createState() => _TypedAnswerState();
}

class _TypedAnswerState extends State<_TypedAnswer> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();

  bool _hintUsed = false;

  AcceptedAnswers get _accepted => widget.exercise.accepted!;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Correction B3's other half. A programmatic edit does not fire `onChanged`,
  /// so the accent row calls this itself — otherwise inserting `á` as the first
  /// character would leave the keyboard-switch allowance unmeasured and the
  /// whole layout switch would be billed as hesitation.
  void _noteTyping(ReviewSessionController session) {
    session.noteKeystroke();
    // The «Проверить» and «Легко» affordances are functions of the text.
    setState(() {});
  }

  Future<void> _submit(
    ReviewSessionController session, {
    bool easy = false,
  }) async {
    if (session.phase != SessionPhase.question) return;
    _focus.unfocus();
    await session.submitTyped(
      _controller.text,
      hintUsed: _hintUsed,
      selfEasy: easy,
    );
  }

  /// `m····` — the first letter and the shape of the rest.
  ///
  /// This is where answer length lives. It is a real tell, so it costs the
  /// grade a cap at Hard; putting it in the width of the cloze blank instead
  /// would hand it out for free on every card.
  String get _hint {
    final characters = _accepted.primary.characters;
    if (characters.isEmpty) return '';
    return characters.first + ('·' * (characters.length - 1));
  }

  /// Whether to offer «Легко» at all.
  ///
  /// The spec's optional explicit tap, and deliberately not a four-button
  /// rating grid — that would reintroduce the Anki model the derived-grading
  /// decision rejected. It appears only over an answer that is already exact,
  /// first-attempt, unhinted and inside the type's time budget, which is the
  /// only state `derive` can return Easy from at all.
  ///
  /// `AcceptedAnswers.judge` is called with the DEFAULT matcher: exactness
  /// needs no bundle behind it, and this decides whether to draw a button, not
  /// what the answer is worth. The grade still comes from the session.
  bool _canSayEasy(ReviewSessionController session) {
    if (_hintUsed) return false;
    if (_accepted.judge(_controller.text) != AnswerMatch.exact) return false;

    final allowance = (session.timer.timeToFirstKeystrokeMs ?? 0).clamp(
      0,
      maxKeystrokeAllowanceMs,
    );
    final graded = session.timer.elapsedMs - allowance;
    return graded <=
        SlowThresholds.forAnswer(
          exerciseType: widget.exercise.type,
          typed: true,
          answerLength: _accepted.expectedLength,
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ReviewSessionScope.of(context);

    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final answered = session.phase != SessionPhase.question;
        final empty = _controller.text.trim().isEmpty;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _controller,
              focusNode: _focus,
              // Focused on arrival, so a typed card costs one tap fewer than it
              // reads. This was deliberately NOT the case for a long time, on
              // the argument that the keyboard opens over the prompt before the
              // user has read it — and on a real phone that argument lost:
              // the prompt is one short line, it stays above the field, and the
              // scroll view brings the field into view by itself. What the old
              // behaviour actually cost was a tap on every single typed
              // question.
              //
              // It does NOT distort the grade. `AnswerTimer` measures from the
              // frame the prompt paints, and the keyboard-switch allowance it
              // subtracts is `timeToFirstKeystroke` — which now measures
              // thinking rather than a layout change, which is what it was
              // always meant to be worth.
              autofocus: !answered,
              readOnly: answered,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              // The answer is Spanish, so it is written in the same italic
              // serif it will be read back in.
              style: PalabraTypography.spanishTitle,
              decoration: InputDecoration(hintText: l10n.reviewAnswerHint),
              onChanged: (_) => _noteTyping(session),
              onSubmitted: (_) {
                if (!empty) _submit(session);
              },
            ),
            const Divider(height: PalabraSpacing.lg),
            AccentKeyRow(
              controller: _controller,
              enabled: !answered,
              onInsert: () => _noteTyping(session),
            ),

            if (_hintUsed) ...[
              const SizedBox(height: PalabraSpacing.md),
              SpanishText(
                _hint,
                size: SpanishTextSize.body,
                color: PalabraColors.muted,
              ),
            ],

            if (!answered) ...[
              const SizedBox(height: PalabraSpacing.lg),
              Row(
                children: [
                  FilledButton(
                    onPressed: empty ? null : () => _submit(session),
                    child: Text(l10n.reviewCheck),
                  ),
                  if (_canSayEasy(session)) ...[
                    const SizedBox(width: PalabraSpacing.sm),
                    // A quiet text affordance beside the primary action, never
                    // a self-rating row.
                    TextButton(
                      onPressed: () => _submit(session, easy: true),
                      child: Text(l10n.reviewEasy),
                    ),
                  ],
                ],
              ),
              Wrap(
                spacing: PalabraSpacing.sm,
                children: [
                  if (!_hintUsed)
                    TextButton(
                      onPressed: () => setState(() => _hintUsed = true),
                      child: Text(l10n.reviewHint),
                    ),
                  TextButton(
                    onPressed: () => session.reveal(hintUsed: _hintUsed),
                    child: Text(l10n.reviewRevealAnswer),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

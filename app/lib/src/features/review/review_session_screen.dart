import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/db/tables.dart' show ExerciseType, SourceKind;
import '../../diagnostics/error_log.dart';
import '../../domain/conjugation/conjugation_paradigm.dart';
import '../../domain/review/exercise.dart';
import '../../domain/review/exercise_answer.dart' show AnswerFeedback;
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../platform/answer_sounds.dart';
import '../../theme/palabra_spacing.dart';
import '../../ui/palabra_error_view.dart';
import '../../ui/palabra_scaffold.dart';
import 'exercise_views.dart';
import 'review_session_controller.dart';
import 'review_session_scope.dart';
import 'widgets/answer_feedback_panel.dart';
import 'widgets/source_context_card.dart';

/// One review session, full screen, deliberately over the `NavigationBar`.
///
/// A session with a visible tab bar is an invitation to abandon it halfway,
/// which is why this is pushed on the ROOT navigator. It is also why leaving
/// costs nothing: every answer commits inside `ReviewRepository.recordAnswer`
/// as it happens, so the ✕ pops without a confirmation dialog and there is no
/// session state on disk to resume, invalidate or repair.
///
/// The chrome is deliberately almost nothing. A terracotta HAIRLINE for
/// position — no percentage, no visible timer, no ring — because the whole
/// product refuses the gamified frame, and a countdown on screen is the fastest
/// way to make a five-minute ritual feel like an exam.
///
/// The body is an EXHAUSTIVE switch on the sealed [Exercise] with no default,
/// so a seventh question shape is a compile error rather than a blank screen.
class ReviewSessionScreen extends StatefulWidget {
  const ReviewSessionScreen({
    this.only,
    this.practice = false,
    this.conjugation,
    this.seed,
    super.key,
  });

  /// Restricts the session to one exercise type — the mode selector on
  /// «Сегодня», and the opt-in listening drill.
  final ExerciseType? only;

  /// «Ещё раз» — today's words again, with nothing written to the schedule.
  /// See [ReviewSessionController.practice].
  final bool practice;

  /// Set by the conjugation mode, and the one session that draws inflected forms
  /// rather than meanings. Names the tenses the user ticked in the picker.
  final ConjugationDrillFilter? conjugation;

  /// Pins the option shuffles. Set by tests; null means "seed from the clock".
  final int? seed;

  @override
  State<ReviewSessionScreen> createState() => _ReviewSessionScreenState();
}

class _ReviewSessionScreenState extends State<ReviewSessionScreen> {
  PalabraServices? _services;
  ReviewSessionController? _controller;
  Object? _error;

  /// True once the summary has been asked for, so the finished session cannot
  /// push it twice — the controller notifies for reasons other than the phase.
  bool _leaving = false;

  /// Units whose leech offer the user has already answered. The offer is made
  /// once per crossing, and acting on it takes it off the screen.
  final Set<String> _leechHandled = {};

  /// The panel the answer sound has already been played for.
  ///
  /// Held by IDENTITY, not by unit id or index: the controller notifies for
  /// several reasons per card — the phase flip before the write, the write
  /// landing, a leech choice — and a card can be asked twice in one session. One
  /// `AnswerFeedback` instance is created per answer and never reused, so it is
  /// the only thing in reach that means «this exact answer».
  AnswerFeedback? _sounded;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    unawaited(_start(services));
  }

  @override
  void dispose() {
    _controller
      ?..removeListener(_onSessionChanged)
      ..dispose();
    super.dispose();
  }

  /// Builds the queue, the candidates, the distractor pool and the engine.
  ///
  /// All of it lazily, here rather than in the app's service graph: the pool is
  /// three queries over 2920 bundled lemmas, and a user who opened the app to
  /// catch one word on a bus must not pay for them.
  Future<void> _start(PalabraServices services) async {
    try {
      final controller = await ReviewSessionController.start(
        deps: ReviewSessionDeps(
          review: services.review,
          dictionary: services.dictionary,
          vocabulary: services.vocabulary,
          // Only the conjugation mode writes units while a session is being
          // assembled, and only for the forms it is about to ask.
          capture: services.capture,
          tts: services.tts,
        ),
        only: widget.only,
        practice: widget.practice,
        conjugation: widget.conjugation,
        seed: widget.seed,
      );

      if (!mounted) {
        controller.dispose();
        return;
      }
      controller.addListener(_onSessionChanged);
      setState(() => _controller = controller);
      // A queue that was empty — or held nothing askable — is already finished
      // and will never notify, so the summary has to be checked for here too.
      _onSessionChanged();
    } catch (error, stack) {
      // There is no crash reporting in this product; the on-device log is all
      // of it, and the raw message is what the error view puts one tap away.
      ErrorLog.installed?.record(error, stack, context: 'review session');
      if (mounted) setState(() => _error = error);
    }
  }

  void _onSessionChanged() {
    final controller = _controller;
    if (controller == null) return;
    // Before the `_leaving` guard: the last answer of a session is followed
    // immediately by the finished phase, and a sound skipped on the way out
    // would make exactly one card in every session silent.
    _playAnswerSound(controller);
    if (_leaving) return;
    if (controller.phase != SessionPhase.finished) return;

    _leaving = true;
    // Deferred to after the frame: this listener runs inside `notifyListeners`,
    // which can be inside a build, and `pushReplacement` disposes this route —
    // and with it the controller that is currently notifying.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(PalabraRoutes.showSummary(context, controller.summary));
    });
  }

  /// Sounds the answer just committed, exactly once.
  ///
  /// Driven off the controller's own notifications rather than from the exercise
  /// widgets, because there are six of those and five ways to answer — a tap, a
  /// typed string, «Проверить», «Показать ответ», a skip — and each would need
  /// the same call. The feedback panel is the one place all of them converge.
  ///
  /// Two answers deliberately make no sound. A MIS-TAP does not: nothing was
  /// written, the session has already moved to the next card, and telling
  /// somebody they were wrong about a card they never read is worse than
  /// silence. A REJECTED write does not either — the unit was suspended or
  /// deleted from another screen while the session held it, so there is no
  /// verdict to sound, which is what the null [DerivedGrade] means here.
  void _playAnswerSound(ReviewSessionController controller) {
    final feedback = controller.feedback;
    if (feedback == null || identical(feedback, _sounded)) return;
    _sounded = feedback;

    // The same expression `AnswerFeedbackPanel` reads, so the sound and the
    // panel can never disagree about whether the answer was right.
    final correct = feedback.result.derived?.isCorrect;
    if (correct == null) return;
    unawaited(
      AnswerSounds.play(correct ? AnswerSound.correct : AnswerSound.wrong),
    );
  }

  // --- the two leech choices -------------------------------------------------

  /// «Отложить» — kept, findable, not scheduled. Never automatic.
  Future<void> _postpone(String unitId) async {
    final services = _services;
    if (services == null) return;
    setState(() => _leechHandled.add(unitId));
    await services.capture.suspend(unitId);
    // Restarts the refractory window, so a word the user has already dealt with
    // does not raise the same offer at the next lapse.
    await services.review.acknowledgeLeech(unitId);
  }

  /// «Добавить контекст» — a new `Source` on the existing unit.
  ///
  /// The other half of the leech answer: a word that keeps coming loose is
  /// re-anchored to something real rather than removed.
  Future<void> _addContext(String unitId) async {
    final services = _services;
    if (services == null) return;

    final phrase = await showDialog<String>(
      context: context,
      builder: (context) => const _AddContextDialog(),
    );
    if (phrase == null || phrase.trim().isEmpty || !mounted) return;

    await services.capture.addSource(
      learningUnitId: unitId,
      kind: SourceKind.manual,
      contextPhrase: phrase.trim(),
    );
    await services.review.acknowledgeLeech(unitId);
    if (mounted) setState(() => _leechHandled.add(unitId));
  }

  // --- build -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = _controller;
    final error = _error;

    final Widget body;
    if (error != null) {
      body = PalabraErrorView(error: error);
    } else if (controller == null) {
      // A bare page, never a spinner: building the session is tens of
      // milliseconds of local sqlite, and a loader that flashes for 40ms is a
      // flash of anxiety rather than information.
      body = const SizedBox.expand();
    } else {
      body = _body(controller);
    }

    final screen = PalabraScreen(
      gutter: false,
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: l10n.actionClose,
        // No confirmation: every answer has already been written, so there is
        // nothing to lose and nothing to ask about.
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      bottom: controller == null ? null : _ProgressHairline(controller),
      child: body,
    );

    if (controller == null) return screen;
    return ReviewSessionScope(controller: controller, child: screen);
  }

  Widget _body(ReviewSessionController controller) {
    final l10n = AppLocalizations.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final exercise = controller.current;
        // Finished. The summary is already on its way in from the post-frame
        // callback; drawing anything else here would flash for one frame.
        if (exercise == null) return const SizedBox.expand();

        if (controller.phase == SessionPhase.question) {
          // THE TIMER STARTS HERE, on the frame the prompt is actually
          // interactive — not on route push, which would bill the user for the
          // transition animation and turn a clean recall into `Hard`. Only the
          // first call per question is honoured.
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => controller.promptReady(),
          );
        }

        // Null in the question phase, so one null check gates both the panel
        // and the «Дальше» button and they cannot disagree about the phase.
        final feedback = controller.phase == SessionPhase.feedback
            ? controller.feedback
            : null;

        return Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  PalabraSpacing.gutter,
                  PalabraSpacing.xl,
                  PalabraSpacing.gutter,
                  PalabraSpacing.xxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Keyed on the exercise itself, so every question gets a
                    // fresh State: the chosen option, the text field and the
                    // spent hint all belong to ONE card and must not survive it.
                    KeyedSubtree(
                      key: ObjectKey(exercise),
                      child: _view(exercise),
                    ),
                    if (feedback != null) ...[
                      const SizedBox(height: PalabraSpacing.xxl),
                      AnswerFeedbackPanel(
                        feedback: feedback,
                        exercise: exercise,
                        source: _sourceCard(controller),
                        onShowCard: _showCardCallback(controller, exercise),
                        onPostpone: _offersLeechChoice(controller, exercise)
                            ? () => unawaited(_postpone(exercise.unitId))
                            : null,
                        onAddContext: _offersLeechChoice(controller, exercise)
                            ? () => unawaited(_addContext(exercise.unitId))
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (feedback != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  PalabraSpacing.gutter,
                  0,
                  PalabraSpacing.gutter,
                  PalabraSpacing.lg,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: controller.next,
                    child: Text(l10n.reviewNext),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// THE EXHAUSTIVE SWITCH. No default, on purpose.
  Widget _view(Exercise exercise) => switch (exercise) {
    McRecognitionExercise() => McExerciseView.recognition(exercise),
    McProductionExercise() => McExerciseView.production(exercise),
    TypedProductionExercise() => TypedExerciseView(exercise),
    ClozeExercise() => ClozeExerciseView(exercise),
    ConjugationDrillExercise() => ConjugationExerciseView(exercise),
    // `speak` self-gates on the availability probe, so a device with no Spanish
    // voice gets a button that does nothing rather than a crash — and it cannot
    // get here at all, since listening is only eligible when the probe passed.
    ListeningExercise() => ListeningExerciseView(
      exercise,
      speak: _services?.tts.speak,
    ),
  };

  /// Where the word was met, for a lapse.
  ///
  /// Prefers the source that actually carries a phrase — the same one
  /// `AnswerFeedback.of` picked for its own gate — so the card and the string
  /// behind it can never describe two different occasions.
  SourceContextCard? _sourceCard(ReviewSessionController controller) {
    final sources = controller.currentCandidate?.sources ?? const [];
    if (sources.isEmpty) return null;

    final source =
        sources
            .where((s) => s.contextPhrase?.isNotEmpty ?? false)
            .firstOrNull ??
        sources.first;

    return SourceContextCard(
      contextPhrase: source.contextPhrase,
      placeName: source.placeName,
      capturedAt: DateTime.fromMillisecondsSinceEpoch(source.capturedAt),
    );
  }

  VoidCallback? _showCardCallback(
    ReviewSessionController controller,
    Exercise exercise,
  ) {
    final lemmaId = controller.currentCandidate?.lemmaId;
    if (lemmaId == null) return null;
    return () => unawaited(
      PalabraRoutes.wordCard(
        context,
        lemmaId: lemmaId,
        highlightUnitId: exercise.unitId,
      ),
    );
  }

  bool _offersLeechChoice(
    ReviewSessionController controller,
    Exercise exercise,
  ) =>
      (controller.feedback?.result.becameLeech ?? false) &&
      !_leechHandled.contains(exercise.unitId);
}

/// Position in the session, as a 2pt terracotta rule and nothing else.
///
/// No percentage, no «12 / 40», no timer, no ring. The count exists — it is on
/// the semantics node, so a screen-reader user is not left without it — but
/// putting it on screen would turn a quiet ritual into a target, and the total
/// GROWS when a failed card is requeued, which reads as punishment when it is
/// written as a number and as nothing at all when it is written as a line.
class _ProgressHairline extends StatelessWidget implements PreferredSizeWidget {
  const _ProgressHairline(this.controller);

  final ReviewSessionController controller;

  @override
  Size get preferredSize => const Size.fromHeight(2);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final progress = controller.progress;
        final total = progress.total;
        return LinearProgressIndicator(
          // A determinate value never animates, which is what keeps this line
          // still. The colour and the 2pt height come from the theme.
          value: total == 0 ? 0 : progress.answered / total,
          semanticsLabel: l10n.reviewProgressSemantics(
            progress.answered,
            total,
          ),
        );
      },
    );
  }
}

/// One line, for «Добавить контекст».
///
/// The same field the capture screen offers, asked at the moment it means the
/// most: a word has just come loose and the user is being asked what it was
/// attached to.
class _AddContextDialog extends StatefulWidget {
  const _AddContextDialog();

  @override
  State<_AddContextDialog> createState() => _AddContextDialogState();
}

class _AddContextDialogState extends State<_AddContextDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AlertDialog(
      title: Text(l10n.reviewAddContext),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(hintText: l10n.captureContextHint),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

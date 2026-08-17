import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../domain/review/review_candidate.dart';
import '../../domain/text/gloss_text.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import 'review_session_controller.dart';
import 'widgets/source_context_card.dart';

/// What the session held. A statement, never a score.
///
/// There is no accuracy percentage here, no streak, no XP, no celebration and
/// no confetti, and there will not be: the brief forbids the whole class of
/// mechanic, and — more practically — a perfect session gets the same flat
/// sentence an imperfect one gets, because the alternative is a product that
/// praises you for a good day and therefore judges you for a bad one.
///
/// What it does carry are facts the user can act on. The words that did not
/// settle are listed WITH THEIR SOURCE CONTEXT, which is the same
/// re-anchoring move the feedback panel makes: «you met this one in the café in
/// June» is a reason to remember, and «you got 71%» is not.
class ReviewSummaryScreen extends StatefulWidget {
  const ReviewSummaryScreen({required this.summary, super.key});

  final SessionSummary summary;

  @override
  State<ReviewSummaryScreen> createState() => _ReviewSummaryScreenState();
}

class _ReviewSummaryScreenState extends State<ReviewSummaryScreen> {
  PalabraServices? _services;

  /// `unitId -> the candidate behind it`, for the lemma id a row links to and
  /// the provenance it shows.
  Map<String, ReviewCandidate> _details = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    unawaited(_load(services));
  }

  /// ONE batched read, for the handful of rows that have one.
  ///
  /// The copy on this screen is built entirely from the in-memory outcome and
  /// renders on the first frame; this fills in the two things `SessionSummary`
  /// cannot carry, because `ShakyUnit` holds a unit id and a headword and
  /// nothing else: the lemma a row deep-links to, and where the word was met.
  Future<void> _load(PalabraServices services) async {
    final ids = <String>{
      for (final unit in widget.summary.toRevisit) unit.unitId,
      for (final unit in widget.summary.needsAttention) unit.unitId,
    };
    if (ids.isEmpty) return;

    final candidates = await services.review.loadCandidates(ids.toList());
    if (!mounted) return;
    setState(() {
      _details = {
        for (final candidate in candidates) candidate.unitId: candidate,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final summary = widget.summary;

    return PalabraScreen(
      title: l10n.reviewSummaryTitle,
      gutter: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          PalabraSpacing.gutter,
          PalabraSpacing.lg,
          PalabraSpacing.gutter,
          PalabraSpacing.xxl,
        ),
        children: [
          Text(
            // A session that asked nothing gets the same sentence «Сегодня»
            // shows when nothing is due, rather than «вы вернулись к 0 словам»
            // — EXCEPT when it asked nothing because of the pinned mode. Then
            // «На сегодня всё» is a plain falsehood: the words are still due,
            // «Сегодня» is still offering them, and the user who just watched a
            // session open and close in one frame has no way to tell that the
            // chip they tapped is the reason.
            _headline(l10n, summary),
            style: PalabraTypography.gloss,
          ),

          // A practice run wrote no schedule, so it must not promise one. «Они
          // придут завтра» is a statement about FSRS state that a second pass
          // never touched; when those words come back was decided by the day's
          // real session, and saying otherwise here would be the app inventing a
          // schedule out of a drill.
          if (summary.isPractice) ...[
            const SizedBox(height: PalabraSpacing.sm),
            Text(
              l10n.reviewSummaryPracticeNoSchedule,
              style: PalabraTypography.label,
            ),
          ],

          if (summary.toRevisit.isNotEmpty) ...[
            const SizedBox(height: PalabraSpacing.sm),
            Text(
              summary.isPractice
                  ? l10n.reviewSummaryPracticeShaky(summary.toRevisit.length)
                  : l10n.reviewSummaryUnsettled(summary.toRevisit.length),
              style: PalabraTypography.gloss,
            ),
            const SizedBox(height: PalabraSpacing.lg),
            for (final unit in summary.toRevisit)
              _WordRow(
                headword: unit.headword,
                gloss: unit.gloss,
                candidate: _details[unit.unitId],
                onOpen: () => _openCard(unit.unitId),
              ),
          ],

          if (summary.needsAttention.isNotEmpty) ...[
            const SizedBox(height: PalabraSpacing.lg),
            for (final unit in summary.needsAttention)
              _WordRow(
                headword: unit.headword ?? '',
                // The one defect a user can fix in one tap, said as a task
                // rather than as an error: these units were never graded, and
                // nothing about their schedule has moved.
                gloss: l10n.reviewSummaryNeedsAttention,
                candidate: _details[unit.unitId],
                onOpen: () => _openCard(unit.unitId),
              ),
          ],

          if (summary.remainingDue > 0) ...[
            const SizedBox(height: PalabraSpacing.lg),
            Text(
              l10n.reviewSummaryRemaining(summary.remainingDue),
              style: PalabraTypography.label,
            ),
          ],

          // Said out loud, because a mode that silently serves a third of the
          // queue looks broken while one that says how much it skipped looks
          // deliberate. Suppressed when the mode served NOTHING: the headline
          // above has already said exactly that, and «2 пропущено» under «ничего
          // не подошло» is the same sentence twice.
          if (summary.excludedByMode > 0 &&
              (summary.reviewed > 0 || summary.practiced > 0)) ...[
            const SizedBox(height: PalabraSpacing.sm),
            Text(
              l10n.reviewSummaryExcluded(summary.excludedByMode),
              style: PalabraTypography.label,
            ),
          ],

          const SizedBox(height: PalabraSpacing.xxl),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(l10n.actionDone),
            ),
          ),
        ],
      ),
    );
  }

  /// The one sentence at the top: what this session was.
  ///
  /// Four cases, and the two middle ones are the ones that were missing. A
  /// session that graded nothing is either a day with nothing due (say so) or a
  /// MODE with nothing to ask (say that instead) — and the difference matters,
  /// because in the second case «Сегодня» is still holding every one of those
  /// words and one tap on another chip will serve them.
  ///
  /// A PRACTICE run gets its own sentence for the same class of reason:
  /// «вы вернулись к 12 словам» is a claim about twelve reviews, and a second
  /// pass performed none — see [SessionSummary.practiced].
  String _headline(AppLocalizations l10n, SessionSummary summary) {
    if (summary.isPractice && summary.practiced > 0) {
      return l10n.reviewSummaryPracticedLine(summary.practiced);
    }
    if (summary.reviewed > 0) {
      return l10n.reviewSummaryReturnedLine(summary.reviewed);
    }
    // A practice run that asked nothing falls through to the same two sentences
    // as a session that asked nothing, and for the same reason: the interesting
    // distinction is «nothing to ask» versus «nothing this MODE can ask».
    return summary.excludedByMode > 0
        ? l10n.reviewSummaryModeEmpty
        : l10n.reviewNothingDueEver;
  }

  /// Opens the word card, when the row resolved to a lemma.
  ///
  /// A phrase with no head lemma has no card, and a unit suspended during the
  /// session no longer resolves at all — both simply do nothing rather than
  /// pushing an empty screen.
  void _openCard(String unitId) {
    final lemmaId = _details[unitId]?.lemmaId;
    if (lemmaId == null) return;
    unawaited(
      PalabraRoutes.wordCard(
        context,
        lemmaId: lemmaId,
        highlightUnitId: unitId,
      ),
    );
  }
}

/// One word that ended the session unsettled, with where it came from.
class _WordRow extends StatelessWidget {
  const _WordRow({
    required this.headword,
    required this.gloss,
    this.candidate,
    this.onOpen,
  });

  final String headword;
  final String? gloss;

  /// Null until the batched read lands, and for a unit that no longer resolves.
  final ReviewCandidate? candidate;

  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final source = candidate?.sources
        .where((s) => s.contextPhrase?.isNotEmpty ?? false)
        .firstOrNull;
    final tappable = candidate?.lemmaId != null ? onOpen : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: PalabraSpacing.lg),
      child: InkWell(
        onTap: tappable,
        borderRadius: PalabraSpacing.cardRadius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SpanishText(headword, size: SpanishTextSize.body),
            if (gloss != null && gloss!.isNotEmpty)
              Text(
                // Raw glosses run to 187 characters in the shipped bundle;
                // shortening is the view's job, not the repository's.
                GlossText.display(gloss!),
                style: PalabraTypography.gloss,
              ),
            if (source != null) ...[
              const SizedBox(height: PalabraSpacing.sm),
              SourceContextCard(
                contextPhrase: source.contextPhrase,
                placeName: source.placeName,
                capturedAt: DateTime.fromMillisecondsSinceEpoch(
                  source.capturedAt,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

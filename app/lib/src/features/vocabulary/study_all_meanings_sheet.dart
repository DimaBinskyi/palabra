import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/promotion/triage_action.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_scaffold.dart';

/// «Учить все значения» — every meaning of the selected words, in one gesture,
/// with the real arithmetic said out loud.
///
/// Same two-step shape as `BulkPromoteSheet`, for the same reason: before the
/// write the only honest numbers are how many meanings will move and at what
/// pace. Selecting 30 words can mean 70 meanings, and the user is committing
/// to meeting every one of them — so the plan count comes from the SAME
/// resolution the write uses (`PromotionService.planAllMeanings`), and the
/// second step reads its numbers off the returned [PromoteAction], with an
/// untimed «Отменить» before the user has to decide whether they meant it.
///
/// Lives in `vocabulary/` rather than `inbox/` because meanings are the
/// vocabulary feature's subject; the Инбокс imports it as a caller.
class StudyAllMeaningsSheet extends StatefulWidget {
  const StudyAllMeaningsSheet({required this.lemmaIds, super.key});

  /// Same bounds as `BulkPromoteSheet`, for the same reasons: below five the
  /// queue becomes years long, above fifty the introduction budget stops
  /// bounding the session at all.
  static const minPerDay = 5;
  static const maxPerDay = 50;

  /// In DISPLAY order — that order becomes the introduction-slot order.
  final List<String> lemmaIds;

  /// Opens the sheet. Returns null when the user backed out or undid.
  static Future<StudyAllMeaningsResult?> show(
    BuildContext context, {
    required List<String> lemmaIds,
  }) {
    // A sheet is a ROUTE, a sibling of `MaterialApp.home`, so the caller's
    // AppScope does not reach the builder below — re-provide the graph.
    final services = AppScope.of(context);
    // Defensive copy, taken NOW: a caller may hand over a live selection list
    // that mutates under the open sheet, and a copy taken inside the builder
    // would be evaluated at first build (and again on every rebuild) rather
    // than at call time.
    final ids = List.of(lemmaIds);
    return showModalBottomSheet<StudyAllMeaningsResult>(
      context: context,
      isScrollControlled: true,
      builder: (context) => AppScope(
        services: services,
        child: StudyAllMeaningsSheet(lemmaIds: ids),
      ),
    );
  }

  @override
  State<StudyAllMeaningsSheet> createState() => _StudyAllMeaningsSheetState();
}

/// How the sheet ended.
///
/// A cancelled sheet, a failed read and a failed write are all "no action to
/// undo", but the two failures each owe the user a sentence — and a
/// DIFFERENT one, because a failed read means nothing was attempted yet, and
/// announcing it as a failed write would be false. Same type shape as
/// `BulkPromoteResult`, split in two.
@immutable
class StudyAllMeaningsResult {
  const StudyAllMeaningsResult.promoted(PromoteAction this.action)
    : readFailed = false,
      writeFailed = false;

  /// The plan/settings read threw before anything was attempted — nothing
  /// was written, and the message the caller shows must not claim otherwise.
  const StudyAllMeaningsResult.readFailed()
    : action = null,
      readFailed = true,
      writeFailed = false;

  /// The write itself threw. One transaction, so nothing partial stands.
  const StudyAllMeaningsResult.writeFailed()
    : action = null,
      readFailed = false,
      writeFailed = true;

  /// The one undo entry for the whole gesture. Null unless promoted.
  final PromoteAction? action;

  final bool readFailed;
  final bool writeFailed;

  bool get failed => readFailed || writeFailed;
}

class _StudyAllMeaningsSheetState extends State<StudyAllMeaningsSheet> {
  /// `AppSettings.dailyNewUnitLimit` as it was when the sheet opened. Null
  /// until the live read lands.
  int? _initialPerDay;

  /// Seeded from the boot-time snapshot so the very first frame has content.
  int _perDay = 10;

  /// How many meanings the batch will actually act on. Null until the plan
  /// query lands; the confirm is gated on it, because a button that promises
  /// an unknown number is exactly what this sheet exists to prevent.
  int? _planned;

  /// Null until the promotion has actually run — the sheet's two steps.
  PromoteAction? _action;

  bool _busy = false;

  /// One [_prepare] per lifetime: a dependency change while the reads are in
  /// flight (locale, most realistically) must not launch a second plan query
  /// — and, on failure, a second pop.
  bool _started = false;

  bool get _ready => _initialPerDay != null && _planned != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final services = AppScope.of(context);
    _perDay = _clamp(services.initialSettings.dailyNewUnitLimit);
    unawaited(_prepare(services));
  }

  /// Reads the LIVE pace and the honest plan count, once.
  Future<void> _prepare(PalabraServices services) async {
    try {
      final settings = await services.settings.read();
      final planned = await services.promotion.planAllMeanings(widget.lemmaIds);
      if (!mounted) return;
      setState(() {
        _initialPerDay = settings.dailyNewUnitLimit;
        _perDay = _clamp(settings.dailyNewUnitLimit);
        _planned = planned;
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'study all plan');
      if (!mounted) return;
      // `mounted` survives the exit animation; popping then would pop the
      // CALLER's route. Only a sheet that is still current may pop itself.
      if (ModalRoute.of(context)?.isCurrent != true) return;
      Navigator.of(context).pop(const StudyAllMeaningsResult.readFailed());
    }
  }

  static int _clamp(int perDay) => perDay.clamp(
    StudyAllMeaningsSheet.minPerDay,
    StudyAllMeaningsSheet.maxPerDay,
  );

  /// Writes the pace, promotes, and stays open to report what that did.
  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);

    final services = AppScope.of(context);
    try {
      // BEFORE the promotion, always: `PromotionService` reads the limit out
      // of settings itself — a slider that wrote afterwards did nothing to
      // this batch.
      if (_perDay != _initialPerDay) {
        await services.settings.setDailyNewUnitLimit(_perDay);
      }

      final action = await services.promotion.promoteAllMeanings(
        widget.lemmaIds,
      );
      if (!mounted) return;
      if (action.isEmpty) {
        // Everything was activated from somewhere else while the sheet was
        // open. Show the zero state rather than vanishing on a deliberate
        // tap.
        setState(() {
          _planned = 0;
          _busy = false;
        });
        return;
      }
      setState(() {
        _action = action;
        _busy = false;
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'study all meanings');
      if (!mounted) return;
      Navigator.of(context).pop(const StudyAllMeaningsResult.writeFailed());
    }
  }

  /// «Отменить», in full, before the sheet closes — no six-second timer.
  Future<void> _undo() async {
    final action = _action;
    if (_busy || action == null) return;
    setState(() => _busy = true);

    final services = AppScope.of(context);
    try {
      await services.promotion.undo(action);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'study all undo');
      if (!mounted) return;
      // The promotion still stands — hand it back so the caller's snackbar is
      // a second chance at the same undo.
      Navigator.of(context).pop(StudyAllMeaningsResult.promoted(action));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            PalabraSpacing.gutter,
            0,
            PalabraSpacing.gutter,
            PalabraSpacing.gutter,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                PalabraSectionLabel(l10n.studyAllTitle),
                if (_action case final action?)
                  ..._result(l10n, action)
                else
                  ..._plan(l10n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Step one: what is about to move, and how fast.
  List<Widget> _plan(AppLocalizations l10n) {
    final planned = _planned;
    final nothingNew = planned == 0;

    return [
      Text(
        planned == null
            // The plan query is in flight; the words line keeps the sheet
            // from opening at zero height.
            ? l10n.wordsCount(widget.lemmaIds.length)
            : nothingNew
            ? l10n.studyAllNothingNew
            : l10n.studyAllPlanLine(
                l10n.wordsCount(widget.lemmaIds.length),
                l10n.sensesCount(planned),
              ),
        style: PalabraTypography.gloss,
      ),
      const SizedBox(height: PalabraSpacing.lg),
      if (!nothingNew) ...[
        Text(l10n.bulkPromotePerDay, style: PalabraTypography.label),
        Row(
          children: [
            Expanded(
              child: Slider(
                value: _perDay.toDouble(),
                min: StudyAllMeaningsSheet.minPerDay.toDouble(),
                max: StudyAllMeaningsSheet.maxPerDay.toDouble(),
                divisions:
                    StudyAllMeaningsSheet.maxPerDay -
                    StudyAllMeaningsSheet.minPerDay,
                label: '$_perDay',
                onChanged: _busy || !_ready
                    ? null
                    : (value) => setState(() => _perDay = value.round()),
              ),
            ),
            // Tabular figures, so the number does not shift the slider.
            Text('$_perDay', style: PalabraTypography.numeric),
          ],
        ),
        const SizedBox(height: PalabraSpacing.lg),
      ],
      Wrap(
        spacing: PalabraSpacing.sm,
        runSpacing: PalabraSpacing.sm,
        children: [
          if (!nothingNew)
            FilledButton(
              onPressed: _busy || !_ready ? null : _confirm,
              child: Text(l10n.studyAllSelected(widget.lemmaIds.length)),
            ),
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(nothingNew ? l10n.actionClose : l10n.actionCancel),
          ),
        ],
      ),
    ];
  }

  /// Step two: what actually happened, in the transaction's own numbers.
  List<Widget> _result(AppLocalizations l10n, PromoteAction action) {
    final units = action.unitCount;
    final lastDueOn = action.lastDueOn;

    return [
      Text(
        l10n.studyAllDone(l10n.sensesCount(units)),
        style: PalabraTypography.gloss,
      ),
      const SizedBox(height: PalabraSpacing.sm),
      if (action.introducedCount > 0 && lastDueOn != null)
        Text(
          // Introductions only: the resumed meanings in this batch come back
          // due now, and «по N в день» must divide the number that is
          // actually paced.
          l10n.bulkPromotePlan(
            l10n.unitsCount(action.introducedCount),
            _perDay,
            lastDueOn,
          ),
          style: PalabraTypography.label,
        ),
      const SizedBox(height: PalabraSpacing.lg),
      Wrap(
        spacing: PalabraSpacing.sm,
        runSpacing: PalabraSpacing.sm,
        children: [
          FilledButton(
            onPressed: _busy
                ? null
                : () =>
                      Navigator.of(context)
                          .pop(StudyAllMeaningsResult.promoted(action)),
            child: Text(l10n.actionDone),
          ),
          TextButton(
            onPressed: _busy ? null : _undo,
            child: Text(l10n.actionUndo),
          ),
        ],
      ),
    ];
  }
}

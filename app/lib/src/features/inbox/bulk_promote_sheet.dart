import 'dart:async';

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/promotion/triage_action.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_scaffold.dart';

/// «Разобрать всё» — the whole visible Инбокс, in one gesture, with the real
/// arithmetic said out loud.
///
/// **Two steps, and the split is the point.** Before the write, the only honest
/// things to show are how many rows are about to move and the pace they will
/// arrive at — a date computed here would be a second implementation of the
/// introduction queue, and the number it produced would be wrong the first time
/// somebody promoted a verb. Promoting 496 lemmas does not create 496 units: 115
/// of them are verbs whose six presente forms come into existence at that
/// moment, so the real number is 1186 and the real last date is four months
/// further out than "496 ÷ 10 days" suggests.
///
/// So the second step reads its numbers off [PromoteAction] — which the
/// transaction that assigned those slots produced — and the whole thing is
/// undoable from inside the sheet, with no six-second timer, before the user
/// has to decide whether they meant it. Undo restores every snapshot and hard
/// deletes every cascaded form, so «Отменить» here really is "as if it never
/// happened", which is what makes showing the truth AFTER the write honest
/// rather than a fait accompli.
///
/// Without any of this the introduction queue is a trap the user cannot see:
/// they tap «Разобрать всё» over a big Инбокс, and the app quietly commits
/// them to meeting new words every day until October 2027.
class BulkPromoteSheet extends StatefulWidget {
  const BulkPromoteSheet({required this.unitIds, super.key});

  /// The narrowest and widest pace the queue is allowed to run at.
  ///
  /// Below five, a 9000-word catalog is a five-year queue and the sheet
  /// becomes a joke. Above fifty, the introduction budget stops bounding
  /// the session at all — `dailyReviewLimit` caps review-state units only,
  /// so fifty introductions plus forty reviews is already the ~90-card
  /// worst case.
  static const minPerDay = 5;
  static const maxPerDay = 50;

  /// In DISPLAY order. That order becomes the order of the introduction slots,
  /// so after a level import the words the user is most likely to meet in the
  /// subtitle corpus arrive first.
  final List<String> unitIds;

  /// Opens the sheet. Returns null when the user backed out or undid.
  static Future<BulkPromoteResult?> show(
    BuildContext context, {
    required List<String> unitIds,
  }) {
    // A sheet is a ROUTE, and every route is a sibling of `MaterialApp.home`
    // rather than a descendant of it — so the `AppScope` the caller is standing
    // in does not reach the builder below, and every lookup inside the sheet
    // would throw. Re-providing the graph the caller already holds is one line
    // and costs nothing; reaching for a global service locator instead would
    // cost the whole reason this app has no DI framework.
    final services = AppScope.of(context);
    return showModalBottomSheet<BulkPromoteResult>(
      context: context,
      // The plan is four lines at default scale and eight at 2x; a half-height
      // sheet would clip the date, which is the only line that matters.
      isScrollControlled: true,
      builder: (context) => AppScope(
        services: services,
        child: BulkPromoteSheet(unitIds: unitIds),
      ),
    );
  }

  @override
  State<BulkPromoteSheet> createState() => _BulkPromoteSheetState();
}

/// How «Разобрать всё» ended.
///
/// A cancelled sheet and a failed write are both "no action to undo", but only
/// one of them owes the user a sentence — which is why this is a type and not a
/// nullable [PromoteAction].
@immutable
class BulkPromoteResult {
  const BulkPromoteResult.promoted(PromoteAction this.action) : failed = false;
  const BulkPromoteResult.failed() : action = null, failed = true;

  /// The one undo entry for the whole gesture. Null only when [failed].
  final PromoteAction? action;

  final bool failed;
}

class _BulkPromoteSheetState extends State<BulkPromoteSheet> {
  /// `AppSettings.dailyNewUnitLimit`, as it was when the sheet opened. Null
  /// until the live read lands, which is what [_ready] gates the confirm on.
  int? _initialPerDay;

  /// Seeded from the boot-time snapshot so the sheet has real content on its
  /// very first frame — a modal that opens at zero height and grows a frame
  /// later reads as a glitch, and a `SizedBox.shrink()` inside a bottom sheet
  /// is not a layout Material handles gracefully.
  int _perDay = 10;

  /// Null until the promotion has actually run — the sheet's two steps.
  PromoteAction? _action;

  bool _busy = false;

  bool get _ready => _initialPerDay != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    final services = AppScope.of(context);
    _perDay = _clamp(services.initialSettings.dailyNewUnitLimit);
    unawaited(_readPace(services));
  }

  /// Corrects the pace from the LIVE settings row, not `initialSettings`.
  ///
  /// The boot-time snapshot is stale the moment somebody moves the same slider
  /// in Settings, and a sheet that confirmed at the wrong number would silently
  /// write that wrong number back. Read once rather than watched: the slider IS
  /// the editor for this value while the sheet is open, and a stream would
  /// fight the user's thumb.
  Future<void> _readPace(PalabraServices services) async {
    final settings = await services.settings.read();
    if (!mounted) return;
    setState(() {
      _initialPerDay = settings.dailyNewUnitLimit;
      _perDay = _clamp(settings.dailyNewUnitLimit);
    });
  }

  static int _clamp(int perDay) =>
      perDay.clamp(BulkPromoteSheet.minPerDay, BulkPromoteSheet.maxPerDay);

  /// Writes the pace, promotes, and stays open to report what that did.
  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);

    final services = AppScope.of(context);
    try {
      // BEFORE the promotion, always: `PromotionService` reads the limit out of
      // settings itself, so a slider that wrote afterwards would be a slider
      // that did nothing to this batch — the only batch the user was looking at.
      if (_perDay != _initialPerDay) {
        await services.settings.setDailyNewUnitLimit(_perDay);
      }

      final action = await services.promotion.promote(widget.unitIds);
      if (!mounted) return;
      if (action.isEmpty) {
        // Every row was triaged from somewhere else while the sheet was open.
        // Nothing happened, so there is nothing to report and nothing to undo.
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _action = action;
        _busy = false;
      });
    } catch (error, stack) {
      // There is no crash reporting in this product; the on-device log is all
      // of it. The screen owns the message, because it is the screen that has
      // to re-read the list the failed write left it out of step with.
      ErrorLog.installed?.record(error, stack, context: 'bulk promote');
      if (!mounted) return;
      Navigator.of(context).pop(const BulkPromoteResult.failed());
    }
  }

  /// «Отменить», in full, before the sheet closes.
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
      ErrorLog.installed?.record(error, stack, context: 'bulk promote undo');
      if (!mounted) return;
      // The promotion still stands, so hand it back rather than swallowing it:
      // the screen's snackbar is then a second chance at the same undo.
      Navigator.of(context).pop(BulkPromoteResult.promoted(action));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PopScope(
      // A drag-to-dismiss in the middle of a 1186-row transaction would leave
      // the screen with no idea what the database now holds.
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
                PalabraSectionLabel(l10n.inboxTriageAll),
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
  List<Widget> _plan(AppLocalizations l10n) => [
    Text(
      l10n.wordsCount(widget.unitIds.length),
      style: PalabraTypography.gloss,
    ),
    const SizedBox(height: PalabraSpacing.lg),
    Text(l10n.bulkPromotePerDay, style: PalabraTypography.label),
    Row(
      children: [
        Expanded(
          child: Slider(
            value: _perDay.toDouble(),
            min: BulkPromoteSheet.minPerDay.toDouble(),
            max: BulkPromoteSheet.maxPerDay.toDouble(),
            divisions: BulkPromoteSheet.maxPerDay - BulkPromoteSheet.minPerDay,
            label: '$_perDay',
            onChanged: _busy || !_ready
                ? null
                : (value) => setState(() => _perDay = value.round()),
          ),
        ),
        // Tabular figures, so the number does not shift the slider as it ticks.
        Text('$_perDay', style: PalabraTypography.numeric),
      ],
    ),
    const SizedBox(height: PalabraSpacing.lg),
    // A `Wrap`, not a `Row`: «В словарь (496)» beside «Отмена» is wider than a
    // 360pt phone once the user asks for 2x type, and a `Row` answers that with
    // a barber's-pole overflow rather than a second line.
    Wrap(
      spacing: PalabraSpacing.sm,
      runSpacing: PalabraSpacing.sm,
      children: [
        FilledButton(
          // Disabled until the live pace has been read: confirming against the
          // boot-time value could write a number the user changed in Settings
          // back over their choice.
          onPressed: _busy || !_ready ? null : _confirm,
          child: Text(l10n.inboxPromoteSelected(widget.unitIds.length)),
        ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
      ],
    ),
  ];

  /// Step two: what actually happened, in the numbers the transaction produced.
  ///
  /// A flat statement, not praise. The product has no celebration and no
  /// progress ring; «496 слов отправлено в словарь» is a fact, and the two lines
  /// under it are the fact's consequences.
  List<Widget> _result(AppLocalizations l10n, PromoteAction action) {
    // Units and words are the same number now: a promotion creates one unit per
    // meaning and nothing behind it. They were different while a verb cascaded
    // six presente forms, which is why the plan line still says «единиц» — the
    // pace divides units, and the day it diverges again this line stays true.
    final units = action.before.length;
    final lastDueOn = action.lastDueOn;

    return [
      Text(
        l10n.bulkPromoteDone(l10n.wordsCount(action.before.length)),
        style: PalabraTypography.gloss,
      ),
      const SizedBox(height: PalabraSpacing.sm),
      if (lastDueOn != null)
        Text(
          // Units, not words, because that is what the pace divides: 496 words
          // that carry 1186 units really do take 119 days at ten a day, and
          // quoting «496 слов» beside that date would read as arithmetic the
          // user can see is wrong.
          l10n.bulkPromotePlan(l10n.unitsCount(units), _perDay, lastDueOn),
          style: PalabraTypography.label,
        ),
      // «вместе с глаголами добавятся N форм» used to follow, sizing the
      // conjugation cascade before the user committed. There is no cascade: a
      // bulk promotion creates one unit per meaning and not a single form.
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
                          .pop(BulkPromoteResult.promoted(action)),
            child: Text(l10n.actionDone),
          ),
          // «Отменить» here has no six-second timer on it: the user is reading
          // a date four months out and deciding whether they meant it, which is
          // not a decision a snackbar's lifetime should bound.
          TextButton(
            onPressed: _busy ? null : _undo,
            child: Text(l10n.actionUndo),
          ),
        ],
      ),
    ];
  }
}

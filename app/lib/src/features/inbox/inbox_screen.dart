import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/triage_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/promotion/triage_action.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_colors.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';
import '../vocabulary/study_all_meanings_sheet.dart';
import 'bulk_promote_sheet.dart';
import 'inbox_row.dart';

/// «Инбокс» — the triage surface, and the only screen in the product built for
/// making the same decision hundreds of times.
///
/// **Why a list and not a card deck.** The Инбокс holds two different
/// populations. A hand-captured word is already decided and needs a confirm —
/// one swipe, no mode switch. A seed word is an unchosen binary judgement,
/// repeated 496 times. A list keeps everything a deck destroys: you can skim
/// ahead, see how many remain in context, and bulk-act on a homogeneous run. A
/// Tinder-style deck at 1.5s a card would be over an hour of forced swiping for
/// the full seed, with no skim, no bulk action and no sense of position.
///
/// **Why the id list is loaded whole and the rows are not.** [TriageRepository]
/// splits [TriageRepository.inboxIds] from [TriageRepository.hydrate] precisely
/// so this screen can hold 2920 ordered ids (one ~5ms query, well under a
/// megabyte) and turn only the ~60 rows a `ListView.builder` is about to paint
/// into objects. A watched three-way join would re-run and re-deserialise every
/// row on the UI isolate after each swipe — 15–30ms, on the frame budget, to
/// remove one row from a list the user is swiping at ~700ms a gesture.
///
/// **Why removal is optimistic.** The gesture is the decision; waiting for a
/// transaction before the row leaves would put a database round trip inside the
/// animation. The cost is that a failed write leaves the screen out of step, so
/// a failure re-fetches the ids and says so — a silent desync would show phantom
/// rows that come back on the next launch, which is the one outcome that makes a
/// triage queue untrustworthy.
///
/// **Undo, never a confirmation dialog.** A modal per deletion is friction paid
/// by everybody; an undo is paid only by the people who made a mistake. Every
/// gesture here — including a bulk one, which is ONE entry — leaves a six-second
/// «Отменить».
class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => InboxScreenState();
}

/// Public so a widget test can assert the windowing invariant.
///
/// "Only the rows about to be painted are hydrated" is the load-bearing claim of
/// this whole screen and it is invisible from the outside: with 600 rows seeded,
/// a passing screen and a screen that deserialised all 600 look identical. The
/// alternative — injecting a spy repository — would mean a seam in
/// `PalabraServices` that exists for one assertion.
class InboxScreenState extends State<InboxScreen> {
  /// How many rows one hydration covers.
  ///
  /// Comfortably more than a phone screen holds (~8) plus `ListView`'s default
  /// cache extent, so an unhurried scroll never waits, and small enough that the
  /// four queries behind it stay a single-digit-millisecond job.
  static const _windowSize = 60;

  /// Height of the filter-chip bar under the title.
  static const _chipBarHeight = 56.0;

  PalabraServices? _services;

  /// The Инбокс count, watched only as an INVALIDATION SIGNAL.
  ///
  /// The screen's list is deliberately not a stream — see the class doc — but it
  /// still has to notice rows that arrived or left while it sat alive in the
  /// shell's `IndexedStack`, and it lives there for the whole app session.
  ///
  /// A count that GREW is unambiguous: something else captured or restored a
  /// word. A count that FELL used to be assumed to be this screen's own
  /// optimistic removal — and that assumption is how the Инбокс came to lie.
  /// The word card is reachable by tapping a row and can promote, postpone or
  /// remove that very unit; the count falls, this screen ignores it, and the
  /// row stays listed as untriaged for the rest of the session, with «ИНБОКС —
  /// 496» over a queue that holds 495. Swiping the ghost then does nothing and
  /// says nothing, because the promotion guard rejects a unit that is already
  /// active.
  ///
  /// So a fall is compared against [_selfRemoved] — what this screen has taken
  /// off the list itself and is still waiting for the count to confirm — and
  /// only the unexplained remainder forces a re-fetch.
  StreamSubscription<InboxCounts>? _counts;
  int _knownTotal = -1;

  /// Units removed optimistically whose fall the count has not yet reported.
  ///
  /// A COUNTER and not a set: the counts query is a single `COUNT(*)` and drift
  /// may coalesce several writes into one event, so all this has to survive is
  /// arithmetic. Reset by [_load], after which the list matches the database and
  /// nothing is owed.
  int _selfRemoved = 0;

  InboxFilter _filter = const InboxFilter();

  /// Every unit awaiting triage, in display order. The screen's source of truth
  /// for position, order and «осталось N».
  List<String> _ids = const [];

  /// The sparse window cache: only rows that have been painted.
  final Map<String, InboxEntry> _hydrated = {};

  /// Ids a hydration is in flight for, so a rebuild mid-flight does not ask
  /// again for the same window.
  final Set<String> _requested = {};

  /// [_ids] as it was at the last load, for «ИНБОКС — 496 · осталось 483».
  int _loadedCount = 0;

  bool _loading = true;

  /// Discards the result of a load a newer one has overtaken.
  int _generation = 0;

  /// How far the seed import has reached, for the empty state's one link out.
  int _seedImportedRank = 0;

  final Set<String> _selected = {};
  bool _selecting = false;

  /// Where «выбрать до сюда» measures from. An ID rather than an index, because
  /// a capture on another tab can re-order the list underneath a selection.
  String? _anchorId;

  /// Triage writes in flight.
  ///
  /// A COUNTER rather than a flag, and it never blocks a swipe. Two swipes 300ms
  /// apart are two independent transactions over two different units, and drift
  /// serialises them anyway — but a `Dismissible` whose row is not removed from
  /// the list in the same frame as `onDismissed` throws, so refusing the second
  /// gesture would turn a fast triager into a crash. What it does guard is the
  /// bulk buttons, where a double tap really would be two promotions of the same
  /// selection.
  int _inFlight = 0;

  bool get _busy => _inFlight > 0;

  @visibleForTesting
  int get hydratedCount => _hydrated.length;

  /// Rows still awaiting a decision — what «осталось N» claims.
  ///
  /// Exposed so an integration test can hold the header's arithmetic against
  /// the list the user is actually looking at, rather than against a number it
  /// parsed back out of the sentence that renders it.
  @visibleForTesting
  int get pendingCount => _ids.length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;

    unawaited(_counts?.cancel());
    _counts = services.triage.watchCounts().listen(
      _onCounts,
      onError: (Object error, StackTrace stack) =>
          ErrorLog.installed?.record(error, stack, context: 'inbox counts'),
    );
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_counts?.cancel());
    super.dispose();
  }

  // --- loading --------------------------------------------------------------

  void _onCounts(InboxCounts counts) {
    final previous = _knownTotal;
    _knownTotal = counts.total;
    // The first event after a load is only a baseline: the list was just read
    // from the same database, so there is nothing this count can add.
    if (previous < 0) return;

    if (counts.total > previous) {
      unawaited(_load());
      return;
    }

    final fell = previous - counts.total;
    final unexplained = fell - _selfRemoved;
    _selfRemoved = math.max(0, _selfRemoved - fell);
    if (unexplained > 0) unawaited(_load());
  }

  /// Re-fetches the ordered id list. Also the resync after a failure or an undo.
  ///
  /// The row cache SURVIVES a reload on purpose. Entries are keyed by unit id
  /// and a headword does not change while somebody triages, so dropping them
  /// would flash every visible row back to a placeholder each time a word is
  /// caught on another tab — a cost paid on every capture to refresh data that
  /// did not move.
  Future<void> _load() async {
    final services = _services;
    if (services == null) return;
    final token = ++_generation;

    try {
      final ids = await services.triage.inboxIds(_filter);
      final settings = await services.settings.read();
      if (!mounted || token != _generation) return;

      final live = ids.toSet();
      setState(() {
        _ids = ids;
        _loadedCount = ids.length;
        _seedImportedRank = settings.seedImportedRank;
        _loading = false;
        _selected.removeWhere((id) => !live.contains(id));
        if (_selected.isEmpty) _exitSelectionState();
        // The list is now exactly what the database holds, so nothing is owed:
        // an optimistic removal that this reload has just put back would
        // otherwise stay on the books and mask one later removal made
        // elsewhere. [_knownTotal] is deliberately NOT reset — it is the last
        // count actually observed, and blanking it would make the very next
        // event a baseline, which is how a word captured on another tab in the
        // same instant would go unnoticed.
        _selfRemoved = 0;
      });
    } catch (error, stack) {
      // A read that fails leaves the last good list on screen rather than
      // blanking it: a stale list is triageable, an empty one is not.
      ErrorLog.installed?.record(error, stack, context: 'inbox load');
      if (mounted && token == _generation) setState(() => _loading = false);
    }
  }

  /// Fills the window containing [index] if that row is not cached yet.
  ///
  /// Called from `itemBuilder`, so it may not call `setState` — it only marks
  /// ids as requested and starts the query, whose continuation runs after the
  /// frame.
  void _ensureHydrated(int index) {
    final id = _ids[index];
    if (_hydrated.containsKey(id) || _requested.contains(id)) return;

    final start = (index ~/ _windowSize) * _windowSize;
    final end = math.min(start + _windowSize, _ids.length);
    final wanted = <String>[
      for (var i = start; i < end; i++)
        if (!_hydrated.containsKey(_ids[i]) && !_requested.contains(_ids[i]))
          _ids[i],
    ];
    if (wanted.isEmpty) return;

    _requested.addAll(wanted);
    unawaited(_hydrateWindow(wanted));
  }

  Future<void> _hydrateWindow(List<String> ids) async {
    final services = _services;
    if (services == null) return;
    try {
      final entries = await services.triage.hydrate(ids);
      if (!mounted) return;
      setState(() {
        for (final entry in entries) {
          _hydrated[entry.unitId] = entry;
        }
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'inbox hydrate');
      // Un-mark them, so scrolling back over the window retries rather than
      // leaving a permanent band of placeholders.
      _requested.removeAll(ids);
    }
  }

  // --- triage ---------------------------------------------------------------

  /// Removes ids from the list before the write, and reports the write.
  ///
  /// [message] is the sentence the undo snackbar shows. It is a parameter
  /// because «В словарь», «Отложить», «Убрать» and «Вернуть» are four different
  /// things and a single generic «Готово» is how somebody undoes the wrong one.
  Future<void> _apply(
    List<String> unitIds, {
    required Future<TriageAction> Function() write,
    required String message,
  }) async {
    if (unitIds.isEmpty) return;
    final l10n = AppLocalizations.of(context);

    setState(() {
      _inFlight++;
      final gone = unitIds.toSet();
      _ids = [
        for (final id in _ids)
          if (!gone.contains(id)) id,
      ];
      // Owed to [_onCounts]: this many rows are about to leave the count, and
      // that fall is this screen's own doing rather than a reason to re-fetch.
      _selfRemoved += gone.length;
      _selected.removeAll(gone);
      if (_selected.isEmpty) _exitSelectionState();
    });

    try {
      final action = await write();
      if (!mounted) return;
      setState(() => _inFlight--);

      if (action.isEmpty) {
        // Every id was rejected by the guard — already promoted, already
        // removed. Nothing happened, so there is nothing to offer an undo for,
        // but the list this screen holds is now a guess.
        await _load();
        return;
      }
      PalabraMessenger.undo(
        context,
        message,
        onUndo: () => unawaited(_undo(action)),
      );
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'inbox triage');
      if (!mounted) return;
      setState(() => _inFlight--);
      // The rows were taken off the list optimistically and the write did not
      // happen, so the list is now wrong in the one direction that matters: it
      // is hiding words that are still waiting.
      await _load();
      if (mounted) PalabraMessenger.show(context, l10n.inboxWriteFailed);
    }
  }

  /// «Отменить». Puts every row back exactly as the action found it.
  ///
  /// The introduction slots come back on their own: a reserved slot is derived
  /// from a live `COUNT` of units still waiting, so a unit restored to the
  /// Инбокс stops being counted and the day it held is free again — nothing
  /// decrements anything.
  Future<void> _undo(TriageAction action) async {
    final services = _services;
    if (services == null) return;
    try {
      await services.promotion.undo(action);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'inbox undo');
      if (mounted) PalabraMessenger.show(context, _l10n.inboxWriteFailed);
    }
    await _load();
  }

  Future<void> _promote(List<String> unitIds, {String? word}) {
    final services = _services;
    if (services == null) return Future<void>.value();
    return _apply(
      unitIds,
      write: () => services.promotion.promote(unitIds),
      message: word != null
          ? _l10n.inboxPromotedWord(word)
          : _l10n.inboxPromotedCount(unitIds.length),
    );
  }

  /// «Убрать» — a soft delete. Deliberately NOT «Отложить», which suspends a
  /// unit that is already being learned and keeps its FSRS history; an Инбокс
  /// row has no history to keep.
  Future<void> _dismiss(List<String> unitIds, {String? word}) {
    final services = _services;
    if (services == null) return Future<void>.value();
    return _apply(
      unitIds,
      write: () => services.promotion.dismiss(unitIds),
      message: word != null
          ? _l10n.inboxDismissedWord(word)
          : _l10n.inboxDismissedCount(unitIds.length),
    );
  }

  /// «Разобрать всё» — every row currently listed, through the confirm sheet.
  ///
  /// No optimistic removal here, and the difference from a swipe is the point: a
  /// swipe is one row at 700ms cadence, where a round trip would be visible,
  /// while this is one deliberate gesture that moves hundreds of rows and can be
  /// partly rejected by the guard. Re-reading 2920 ids afterwards costs ~5ms and
  /// removes every question about what actually moved.
  Future<void> _triageAll() async {
    if (_busy || _ids.isEmpty) return;
    final result = await BulkPromoteSheet.show(context, unitIds: List.of(_ids));
    if (!mounted) return;

    await _load();
    if (!mounted) return;

    if (result == null) return;
    if (result.failed) {
      PalabraMessenger.show(context, _l10n.inboxWriteFailed);
      return;
    }
    final action = result.action!;
    PalabraMessenger.undo(
      context,
      _l10n.inboxPromotedCount(action.before.length),
      onUndo: () => unawaited(_undo(action)),
    );
  }

  /// «Учить все значения» over the selection — the selected words AND every
  /// other meaning they carry, through the confirm sheet.
  ///
  /// Same shape as [_triageAll]: no optimistic removal, because the sheet can
  /// be cancelled, partly rejected by the guard, or undone from inside — and
  /// re-reading the ids afterwards removes every question about what moved.
  Future<void> _studyAllMeanings(List<String> unitIds) async {
    final services = _services;
    if (services == null || _busy || unitIds.isEmpty) return;
    // Claimed synchronously: unlike [_triageAll], a real query sits between
    // the tap and the sheet, and an unguarded second tap in that window
    // stacks a second sheet over the first.
    setState(() => _inFlight++);

    final List<String> lemmaIds;
    try {
      lemmaIds = await services.triage.lemmaIdsForUnits(unitIds);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'inbox study all');
      if (!mounted) return;
      setState(() => _inFlight--);
      PalabraMessenger.show(context, _l10n.dictionaryReadFailed);
      return;
    }
    if (!mounted) return;
    setState(() => _inFlight--);

    if (lemmaIds.isEmpty) {
      // Only phrases were selected: a phrase has no separate meanings to
      // take up — «В словарь» is its whole promotion. A dead button is the
      // one silent outcome this screen's own doc forbids.
      PalabraMessenger.show(context, _l10n.inboxSelectionNoMeanings);
      return;
    }

    final result = await StudyAllMeaningsSheet.show(
      context,
      lemmaIds: lemmaIds,
    );
    if (!mounted) return;

    await _load();
    if (!mounted) return;

    if (result == null) return;
    if (result.failed) {
      PalabraMessenger.show(
        context,
        result.readFailed ? _l10n.dictionaryReadFailed : _l10n.inboxWriteFailed,
      );
      return;
    }
    final action = result.action!;
    final units = action.unitCount;
    PalabraMessenger.undo(
      context,
      _l10n.studyAllDone(_l10n.sensesCount(units)),
      onUndo: () => unawaited(_undo(action)),
    );
  }

  // --- selection ------------------------------------------------------------

  void _onRowTap(InboxEntry entry) {
    if (_selecting) {
      setState(() {
        if (!_selected.remove(entry.unitId)) {
          _selected.add(entry.unitId);
          _anchorId = entry.unitId;
        }
        if (_selected.isEmpty) _exitSelectionState();
      });
      return;
    }
    // A phrase with no head lemma has no word card to open — the card is keyed
    // on the lemma, not on the unit.
    if (entry.lemmaId == null) return;
    unawaited(_openWordCard(entry));
  }

  /// Opens the row's word card and re-reads the row when it closes.
  ///
  /// Awaited, not fired and forgotten, because the card is an EDITOR for the
  /// thing that was tapped: it can promote the unit, postpone it, remove it, and
  /// — the reason the Инбокс now sends people there — write the translation a
  /// row is missing. Both halves of this screen's state go stale on that trip.
  /// The id list is resynced by [_load]; the row's own contents are cached by
  /// unit id and would otherwise keep showing «нужен перевод» over a word the
  /// user has just translated, which is the one instruction the Инбокс gives.
  Future<void> _openWordCard(InboxEntry entry) async {
    await PalabraRoutes.wordCard(
      context,
      lemmaId: entry.lemmaId!,
      highlightUnitId: entry.unitId,
    );
    if (!mounted) return;
    _hydrated.remove(entry.unitId);
    _requested.remove(entry.unitId);
    await _load();
  }

  Future<void> _onRowLongPress(
    BuildContext rowContext,
    InboxEntry entry,
  ) async {
    if (!_selecting) {
      setState(() {
        _selecting = true;
        _selected.add(entry.unitId);
        _anchorId = entry.unitId;
      });
      return;
    }
    await _offerRangeExtension(rowContext, entry);
  }

  /// «выбрать до сюда» — the gesture that makes a homogeneous run bulk-actable.
  ///
  /// Offered as a one-item menu rather than performed silently: a long press
  /// that jumped from one selected row to forty is indistinguishable from a
  /// misfire, and on a 496-row seed the difference is a bulk promotion nobody
  /// asked for.
  Future<void> _offerRangeExtension(
    BuildContext rowContext,
    InboxEntry entry,
  ) async {
    final anchorId = _anchorId;
    if (anchorId == null || anchorId == entry.unitId) return;
    final anchor = _ids.indexOf(anchorId);
    final here = _ids.indexOf(entry.unitId);
    if (anchor < 0 || here < 0) return;

    final position = _menuPosition(rowContext);
    if (position == null) return;

    final extend = await showMenu<bool>(
      context: context,
      position: position,
      items: [
        PopupMenuItem<bool>(value: true, child: Text(_l10n.inboxSelectToHere)),
      ],
    );
    if (extend != true || !mounted) return;

    setState(() {
      for (var i = math.min(anchor, here); i <= math.max(anchor, here); i++) {
        _selected.add(_ids[i]);
      }
      _anchorId = entry.unitId;
    });
  }

  /// The row's own rectangle, in the overlay's coordinates.
  RelativeRect? _menuPosition(BuildContext rowContext) {
    final row = rowContext.findRenderObject() as RenderBox?;
    final overlay =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    if (row == null || overlay == null || !row.hasSize) return null;

    final topLeft = row.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = row.localToGlobal(
      row.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    return RelativeRect.fromLTRB(
      topLeft.dx,
      topLeft.dy,
      overlay.size.width - bottomRight.dx,
      overlay.size.height - bottomRight.dy,
    );
  }

  /// Leaves multi-select. Call inside a `setState` — it only mutates.
  void _exitSelectionState() {
    _selecting = false;
    _selected.clear();
    _anchorId = null;
  }

  // --- build ----------------------------------------------------------------

  AppLocalizations get _l10n => AppLocalizations.of(context);

  void _setFilter(InboxFilter filter) {
    if (filter == _filter) return;
    setState(() {
      _filter = filter;
      _loading = true;
    });
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      title: _selecting
          ? l10n.inboxSelectedCount(_selected.length)
          : l10n.inboxTitle,
      leading: _selecting
          ? IconButton(
              tooltip: l10n.actionClose,
              icon: const Icon(Icons.close),
              onPressed: () => setState(_exitSelectionState),
            )
          : null,
      actions: _selecting ? _selectionActions(l10n) : _actions(l10n),
      // Hidden while selecting: changing the filter under a selection would
      // silently drop rows out of it, and the bar below already owns the screen.
      bottom: _selecting ? null : _chips(context, l10n),
      gutter: false,
      child: Column(
        children: [
          Expanded(child: _body(l10n)),
          if (_selecting) _selectionBar(l10n),
        ],
      ),
    );
  }

  List<Widget> _actions(AppLocalizations l10n) => [
    PopupMenuButton<InboxSort>(
      tooltip: l10n.inboxSortOrder,
      icon: const Icon(Icons.swap_vert),
      initialValue: _filter.sort,
      onSelected: (sort) => _setFilter(_filter.copyWith(sort: sort)),
      itemBuilder: (context) => [
        for (final entry in <InboxSort, String>{
          InboxSort.newestFirst: l10n.inboxSortNewest,
          InboxSort.byFrequency: l10n.inboxSortFrequency,
          InboxSort.oldestFirst: l10n.inboxSortOldest,
        }.entries)
          PopupMenuItem<InboxSort>(value: entry.key, child: Text(entry.value)),
      ],
    ),
    TextButton(
      onPressed: _ids.isEmpty || _busy ? null : _triageAll,
      child: Text(l10n.inboxTriageAll),
    ),
    const SizedBox(width: PalabraSpacing.sm),
  ];

  /// «Выбрать всё» — the whole visible list is already in memory as [_ids],
  /// so select-all is a set union, not a query.
  List<Widget> _selectionActions(AppLocalizations l10n) => [
    TextButton(
      onPressed: _selected.length == _ids.length
          ? null
          : () => setState(() => _selected.addAll(_ids)),
      child: Text(l10n.actionSelectAll),
    ),
    const SizedBox(width: PalabraSpacing.sm),
  ];

  /// Все / Мои / Из учебника, plus Глаголы.
  ///
  /// The first three are one choice — provenance — and «Глаголы» is orthogonal
  /// to them, because it is a part of speech. Making it a fourth value of the
  /// same choice would mean "the verbs I caught myself" is unaskable, which is
  /// exactly the run somebody wants to bulk-promote.
  PreferredSizeWidget _chips(BuildContext context, AppLocalizations l10n) {
    // Material gives a chip a 48pt tap target regardless of its own height, so
    // the bar has to clear that with room to spare — and it has to KEEP
    // clearing it at 2x text, which is why the height is scaled rather than
    // constant. A chip row that overflows by two pixels is a yellow-and-black
    // barber's pole across the whole screen, and the person who sees it is the
    // one who most needed the larger type.
    final height = MediaQuery.textScalerOf(context).scale(_chipBarHeight);

    return PreferredSize(
      preferredSize: Size.fromHeight(height),
      child: SizedBox(
        height: height,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
            horizontal: PalabraSpacing.gutter,
          ),
          children: [
            for (final entry in <InboxSource, String>{
              InboxSource.all: l10n.inboxFilterAll,
              InboxSource.mine: l10n.inboxFilterMine,
              InboxSource.textbook: l10n.inboxFilterFromTextbook,
            }.entries)
              Padding(
                padding: const EdgeInsets.only(right: PalabraSpacing.sm),
                child: FilterChip(
                  label: Text(entry.value),
                  selected: _filter.source == entry.key,
                  onSelected: (_) =>
                      _setFilter(_filter.copyWith(source: entry.key)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: PalabraSpacing.sm),
              child: FilterChip(
                label: Text(l10n.inboxFilterVerbs),
                selected: _filter.verbsOnly,
                onSelected: (value) =>
                    _setFilter(_filter.copyWith(verbsOnly: value)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(AppLocalizations l10n) {
    if (_ids.isEmpty) {
      // Nothing at all yet: a local query answers in single-digit milliseconds,
      // and a loader that flashes for one frame is anxiety, not information.
      if (_loading) return const SizedBox.shrink();
      return _empty(l10n);
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
      itemCount: _ids.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _header(l10n);
        return _row(index - 1);
      },
    );
  }

  /// The one line of the product that says what a row can be DONE to.
  ///
  /// Everything on this screen at rest is a noun: 496 words, four filter chips
  /// and a sort order. The two verbs live in a `Dismissible` and a long press,
  /// neither of which draws anything until it is already happening — so a
  /// first-time user could import five hundred words and have no way to learn
  /// that any of them can be moved. That is not a nitpick about affordances: a
  /// word only becomes reviewable by being promoted, so an Инбокс nobody can
  /// operate leaves «Сегодня» permanently empty, which is exactly what the
  /// first walkthrough of this app found and could not explain.
  ///
  /// It is shown while nothing has been triaged in this visit and replaced by
  /// «осталось N» as soon as something has: one signal at a time, and the
  /// instruction stops the moment the user has demonstrated they do not need
  /// it. No stored "seen" flag — the state that decides this is the list
  /// itself.
  Widget _header(AppLocalizations l10n) {
    final untouched = _ids.length == _loadedCount;
    // Not while selecting: swiping is off in that mode, so half the sentence
    // would be describing a gesture the screen is currently refusing.
    final hint = untouched && !_selecting;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PalabraSpacing.gutter,
        PalabraSpacing.sm,
        PalabraSpacing.gutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          PalabraSectionLabel(
            l10n.inboxHeader(_loadedCount),
            // Two different facts: how big this batch was, and how much of it
            // is still here. Identical numbers would be noise, so the second
            // only appears once the first swipe has made it true.
            trailing: untouched
                ? null
                : Text(
                    l10n.inboxRemaining(_ids.length),
                    style: PalabraTypography.label,
                  ),
          ),
          if (hint)
            Padding(
              padding: const EdgeInsets.only(bottom: PalabraSpacing.sm),
              child: Text(
                l10n.inboxGestureHint,
                style: PalabraTypography.label,
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(int index) {
    final id = _ids[index];
    final entry = _hydrated[id];
    if (entry == null) {
      _ensureHydrated(index);
      return const InboxRowPlaceholder();
    }

    // A `Builder` so the long-press callback gets the ROW's own context: the
    // range-extension menu is anchored on the row's rectangle, and
    // `itemBuilder`'s context resolves to the viewport.
    final row = Builder(
      builder: (rowContext) => InboxRow(
        entry: entry,
        selecting: _selecting,
        selected: _selected.contains(id),
        onTap: () => _onRowTap(entry),
        onLongPress: () => unawaited(_onRowLongPress(rowContext, entry)),
      ),
    );

    return Dismissible(
      // The load generation is part of the key, and that is not decoration.
      // `Dismissible` asserts if a row it has already dismissed reappears under
      // the same key — which is exactly what a failed write does, since the
      // resync puts the optimistically-removed word back. Re-keying on reload
      // gives the resurrected row a fresh state; the ~60 widgets it also
      // rebuilds are the cheapest part of a query that just ran.
      key: ValueKey<String>('$_generation:$id'),
      // Swiping is off while selecting: the two gestures overlap on a phone,
      // and a swipe that promoted one row out of a selection of forty would be
      // unrecoverable in any way the user could understand.
      direction: _selecting
          ? DismissDirection.none
          : DismissDirection.horizontal,
      background: const _SwipeAffordance(
        alignment: Alignment.centerLeft,
        color: PalabraColors.sage,
        iconColor: PalabraColors.espresso,
        icon: Icons.check,
      ),
      secondaryBackground: const _SwipeAffordance(
        alignment: Alignment.centerRight,
        color: PalabraColors.terracottaLight,
        iconColor: PalabraColors.cream,
        icon: Icons.close,
      ),
      onDismissed: (direction) {
        if (direction == DismissDirection.startToEnd) {
          unawaited(_promote([id], word: entry.headword));
        } else {
          unawaited(_dismiss([id], word: entry.headword));
        }
      },
      child: row,
    );
  }

  Widget _empty(AppLocalizations l10n) {
    // A filter that matches nothing is not an empty Инбокс, and telling
    // somebody who tapped «Глаголы» that they have caught no words at all is
    // simply false. The sort is not part of this test — it re-orders, it never
    // excludes.
    if (_filter.source != InboxSource.all || _filter.verbsOnly) {
      return PalabraEmptyState(title: l10n.inboxFilterEmpty);
    }

    final services = _services;
    // `seed_lemmas`, NOT `lemmas`: since bundle v3, `lemmas` counts the whole
    // CEFR catalog (9000), while `_seedImportedRank` is a high-water mark
    // over the frozen textbook prefix only — the same distinction
    // `_bundleRemaining` in `capture_screen.dart` makes for the same reason.
    // This offered «Ещё 9000 слов из учебника →» to a user who had already
    // imported all 2920 of them, which named the seed import's own bundle by
    // a number belonging to a different, larger list.
    final bundleWords =
        int.tryParse(services?.dictionary.meta['seed_lemmas'] ?? '') ?? 0;
    final remaining = bundleWords - _seedImportedRank;

    return PalabraEmptyState(
      title: l10n.inboxEmptyTitle,
      body: l10n.inboxEmptyBody,
      // The one link out of an empty triage queue, and the only surviving
      // entry point to the words the seed import did not take — the starter
      // chips that used to duplicate it were cut for being a second UI for one
      // job.
      actionLabel: remaining > 0 ? l10n.inboxSeedRemaining(remaining) : null,
      onAction: remaining > 0
          ? () => unawaited(PalabraRoutes.bundleBrowse(context))
          : null,
    );
  }

  /// The two bulk verbs, over the list rather than in the app bar.
  ///
  /// Reachable by thumb, and — because it is a pair of ordinary buttons — the
  /// accessible path to both actions: `Dismissible` exposes no semantic action,
  /// so long-press plus this bar is how a screen-reader user promotes anything.
  Widget _selectionBar(AppLocalizations l10n) {
    final ids = <String>[
      for (final id in _ids)
        if (_selected.contains(id)) id,
    ];

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: PalabraColors.cream,
        border: Border(
          top: BorderSide(
            color: PalabraColors.hairline,
            width: PalabraSpacing.hairlineWidth,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: PalabraSpacing.gutter,
            vertical: PalabraSpacing.sm,
          ),
          // A `Wrap`, not a `Row`: «В словарь (496)» beside «Убрать (496)» is
          // wider than a 360pt phone once the user asks for 2x type, and a
          // `Row` answers that with an overflow stripe instead of a second line.
          child: Wrap(
            spacing: PalabraSpacing.sm,
            runSpacing: PalabraSpacing.sm,
            children: [
              FilledButton(
                // Display order, not selection order: the ids handed to
                // `promote` become the order of the introduction slots, so a
                // seed run keeps arriving in textbook frequency order.
                onPressed: _busy ? null : () => unawaited(_promote(ids)),
                child: Text(l10n.inboxPromoteSelected(ids.length)),
              ),
              TextButton(
                onPressed: _busy ? null : () => unawaited(_dismiss(ids)),
                child: Text(l10n.inboxDismissSelected(ids.length)),
              ),
              TextButton(
                // The superset action: the selected units AND their sibling
                // meanings. «В словарь» above keeps its one-sense semantics —
                // promoting exactly what was captured is the deliberate
                // default this button is the exception to.
                onPressed: _busy
                    ? null
                    : () => unawaited(_studyAllMeanings(ids)),
                child: Text(l10n.studyAllSelected(ids.length)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What sits under a row while it is being swiped.
///
/// Sage for «в словарь», terracotta-light for «убрать» — the palette's own two
/// signals, never a red/green pair. A green "correct" against a red "wrong"
/// would import the scoreboard language the brief forbids, into the one screen
/// where the user is making judgements rather than being judged.
class _SwipeAffordance extends StatelessWidget {
  const _SwipeAffordance({
    required this.alignment,
    required this.color,
    required this.iconColor,
    required this.icon,
  });

  final Alignment alignment;
  final Color color;
  final Color iconColor;
  final IconData icon;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: color,
    child: Align(
      alignment: alignment,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: PalabraSpacing.gutter),
        child: Icon(icon, color: iconColor),
      ),
    ),
  );
}

import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/vocabulary_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/promotion/triage_action.dart';
import '../../domain/text/gloss_text.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_colors.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_async.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import '../shell/home_shell.dart';
import 'bundle_browse_screen.dart';
import 'study_all_meanings_sheet.dart';
import 'widgets/keyboard_dismiss.dart';

/// «Словарь» — the user's own collection, and the door to the bundled one.
///
/// **One row per LEMMA, never per learning unit.** A user thinks «у меня 340
/// слов»; after the promotion cascade a single verb owns seven units, and a list
/// of units would show `hablar` seven times and report their collection as half
/// again as large as it is.
///
/// **Settings lives here, behind the gear.** A tab is a place you go to do
/// something and settings is not a verb — but this screen IS Palabra's library,
/// and in editorial products the library is where the preferences live.
///
/// There are no mastery bars, levels or percentages on this screen and there
/// will not be: a collection is an archive, not a scoreboard.
class DictionaryScreen extends StatefulWidget {
  const DictionaryScreen({super.key});

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  final _searchController = TextEditingController();

  /// Both segments stay alive once visited, so switching back does not lose a
  /// scroll position or re-read the bundle's exclusion set — the same reason
  /// the shell keeps its tabs alive.
  final _visited = <int>{0};

  int _segment = 0;
  String _query = '';
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    // Long enough not to re-query on every keystroke, short enough to feel
    // like the list is filtering as you type.
    _debounce = Timer(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  void _selectSegment(int index) {
    if (index == _segment) return;
    // The keyboard must not follow the user across a segment they switched to
    // with their thumb.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _segment = index;
      _visited.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraScreen(
      title: l10n.dictionaryTitle,
      gutter: false,
      actions: [
        IconButton(
          tooltip: l10n.settingsTitle,
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => unawaited(PalabraRoutes.settings(context)),
        ),
      ],
      bottom: _DictionaryBar(
        controller: _searchController,
        // The two segments search different CORPORA — the user's collection and
        // the 2920-word bundle — but both are now searchable from both sides,
        // so both hints promise the same thing. They stay two keys because the
        // bundle browser is also a pushed route with a field of its own.
        hint: _segment == 0 ? l10n.dictionarySearchHint : l10n.bundleSearchHint,
        onChanged: _onQueryChanged,
        segment: _segment,
        onSegmentChanged: _selectSegment,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      child: IndexedStack(
        index: _segment,
        children: [
          if (_visited.contains(0))
            _CollectionList(query: _query)
          else
            const SizedBox.shrink(),
          if (_visited.contains(1))
            BundleBrowseBody(query: _query)
          else
            const SizedBox.shrink(),
        ],
      ),
    );
  }
}

/// The pinned search field and the two segments.
///
/// The field is set in the SANS, deliberately: it is a control, not content,
/// and the italic serif in this product means "this is Spanish" — a hint set in
/// it would be claiming the box only takes Spanish, when searching «дом» is the
/// whole reason the collection is searchable from both sides.
class _DictionaryBar extends StatelessWidget implements PreferredSizeWidget {
  const _DictionaryBar({
    required this.controller,
    required this.hint,
    required this.onChanged,
    required this.segment,
    required this.onSegmentChanged,
    required this.textScale,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final int segment;
  final ValueChanged<int> onSegmentChanged;

  /// The user's text scale, handed in because [preferredSize] is a getter with
  /// no `BuildContext` to read `MediaQuery` from.
  final double textScale;

  /// A fixed height that GROWS with the text scale.
  ///
  /// An app-bar bottom is one of the few boxes in Flutter that cannot size
  /// itself to its child, so a constant here is a bar that overflows its own
  /// search field for anyone who has turned text size up — which is exactly the
  /// user who most needs to read it. Capped so that at an extreme scale the bar
  /// still cannot eat the list underneath, which is the point of the screen.
  @override
  Size get preferredSize =>
      Size.fromHeight((44 + 60 * textScale).clamp(104.0, 240.0));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return SingleChildScrollView(
      // Belt and braces for a scale [preferredSize] did not anticipate: the
      // content scrolls rather than throwing a layout error over the whole
      // screen. At every ordinary size it fits and nothing scrolls.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PalabraSpacing.gutter,
            ),
            child: TextField(
              controller: controller,
              style: PalabraTypography.textTheme.bodyLarge,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: hint,
                prefixIcon: const Icon(Icons.search, size: 18),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: PalabraSpacing.xxl,
                ),
              ),
              onChanged: onChanged,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PalabraSpacing.gutter,
              PalabraSpacing.sm,
              PalabraSpacing.gutter,
              PalabraSpacing.sm,
            ),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                segments: [
                  ButtonSegment(
                    value: 0,
                    label: Text(l10n.dictionarySegmentMine),
                  ),
                  ButtonSegment(
                    value: 1,
                    label: Text(l10n.dictionarySegmentAll),
                  ),
                ],
                selected: {segment},
                showSelectedIcon: false,
                onSelectionChanged: (values) => onSegmentChanged(values.first),
              ),
            ),
          ),
          const Divider(),
        ],
      ),
    );
  }
}

/// «Мои слова»: the collection, filtered, sorted and paged.
class _CollectionList extends StatefulWidget {
  const _CollectionList({required this.query});

  final String query;

  @override
  State<_CollectionList> createState() => _CollectionListState();
}

class _CollectionListState extends State<_CollectionList> {
  /// Rows added per page. `VocabularyRepository` never loads an unbounded
  /// table, and neither does this.
  static const _pageSize = 50;

  final _scroll = ScrollController();

  PalabraServices? _services;
  _CollectionFeed? _feed;

  VocabularyFilter _filter = VocabularyFilter.all;
  VocabularySort _sort = VocabularySort.recent;
  int _limit = _pageSize;

  // --- multi-select: the Инбокс pattern, keyed on LEMMA ids -----------------

  final Set<String> _selected = {};
  bool _selecting = false;

  /// Where «выбрать до сюда» measures from. A lemma id, not an index — a
  /// write on another tab can re-order the list underneath a selection.
  String? _anchorId;

  /// The page as last rendered, captured in the builder so selection gestures
  /// know the on-screen order. A plain field, no setState: it is assigned
  /// from the very build that paints it.
  List<VocabularyEntry> _entries = const [];

  /// A batch write or select-all query in flight; the bar buttons disable.
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;
    _feed?.dispose();
    _feed = _CollectionFeed(
      vocabulary: services.vocabulary,
      // Drift re-emits on every write to a table a query reads. The collection
      // is a projection of these three, so promoting a word in the Инбокс,
      // finishing a review session and editing a gloss on the word card all
      // land here with no refresh call anywhere — which is the entire reason
      // this app has no state-management package.
      updates: services.db
          .tableUpdates(
            TableUpdateQuery.onAllTables([
              services.db.learningUnits,
              services.db.lemmas,
              services.db.senses,
            ]),
          )
          .map<void>((_) {}),
    );
    _request();
  }

  @override
  void didUpdateWidget(_CollectionList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != oldWidget.query) {
      // A new query is a new list: keeping the old offset would page into
      // results the user cannot see the start of.
      _limit = _pageSize;
      // The search field lives in the parent's app bar and cannot be hidden
      // from here the way the filter chips are — so a query change under a
      // selection exits the selection, visibly, rather than letting the bar
      // promise a count the fire-time intersection would quietly shrink.
      if (_selecting) _exitSelectionState();
      _request();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _feed?.dispose();
    super.dispose();
  }

  void _request() => _feed?.request(
    query: widget.query,
    filter: _filter,
    sort: _sort,
    limit: _limit,
  );

  void _onScroll() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter >= 600) return;
    if (!(_feed?.canGrow ?? false)) return;
    _limit += _pageSize;
    _request();
  }

  void _setFilter(VocabularyFilter filter) {
    setState(() {
      _filter = filter;
      _limit = _pageSize;
    });
    _request();
  }

  void _setSort(VocabularySort sort) {
    setState(() {
      _sort = sort;
      _limit = _pageSize;
    });
    _request();
  }

  void _exitSelectionState() {
    _selecting = false;
    _selected.clear();
    _anchorId = null;
  }

  void _onRowTap(VocabularyEntry entry) {
    final lemmaId = entry.lemmaId;
    if (_selecting) {
      // A headless phrase has no meanings to take up — not selectable.
      if (lemmaId == null) return;
      setState(() {
        if (!_selected.remove(lemmaId)) {
          _selected.add(lemmaId);
          _anchorId = lemmaId;
        }
        if (_selected.isEmpty) _exitSelectionState();
      });
      return;
    }
    if (lemmaId == null) return;
    unawaited(PalabraRoutes.wordCard(context, lemmaId: lemmaId));
  }

  Future<void> _onRowLongPress(
    BuildContext rowContext,
    VocabularyEntry entry,
  ) async {
    final lemmaId = entry.lemmaId;
    if (lemmaId == null) return;
    if (!_selecting) {
      setState(() {
        _selecting = true;
        _selected.add(lemmaId);
        _anchorId = lemmaId;
      });
      return;
    }
    await _offerRangeExtension(rowContext, lemmaId);
  }

  /// «выбрать до сюда» — same offered-not-silent menu as the Инбокс, for the
  /// same reason: a long press that jumped from one selected row to forty is
  /// indistinguishable from a misfire.
  Future<void> _offerRangeExtension(
    BuildContext rowContext,
    String lemmaId,
  ) async {
    final anchorId = _anchorId;
    if (anchorId == null || anchorId == lemmaId) return;
    final ids = [for (final e in _entries) ?e.lemmaId];
    final anchor = ids.indexOf(anchorId);
    final here = ids.indexOf(lemmaId);
    if (anchor < 0 || here < 0) return;

    final position = _menuPosition(rowContext);
    if (position == null) return;

    final extend = await showMenu<bool>(
      context: context,
      position: position,
      items: [
        PopupMenuItem<bool>(
          value: true,
          child: Text(AppLocalizations.of(context).inboxSelectToHere),
        ),
      ],
    );
    if (extend != true || !mounted) return;

    setState(() {
      for (var i = math.min(anchor, here); i <= math.max(anchor, here); i++) {
        _selected.add(ids[i]);
      }
      _anchorId = lemmaId;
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

  /// «Выбрать всё» — every lemma matching the CURRENT filter and search, from
  /// the id-only query, not just the loaded pages: «всё» that silently meant
  /// «первые 50» would be a lie that bites at 400 words.
  Future<void> _selectAll() async {
    final services = _services;
    if (services == null || _busy) return;
    final l10n = AppLocalizations.of(context);
    // Captured before the await: a result computed for an outdated query must
    // not become the selection for the new one.
    final query = widget.query;
    setState(() => _busy = true);
    try {
      final all = await services.vocabulary.collectionLemmaIds(
        filter: _filter,
        sort: _sort,
        search: query,
      );
      if (!mounted) return;
      if (query != widget.query) {
        setState(() => _busy = false);
        return;
      }
      setState(() {
        _busy = false;
        if (all.isEmpty) {
          _exitSelectionState();
          return;
        }
        _selecting = true;
        _selected
          ..clear()
          ..addAll(all);
      });
    } catch (error, stack) {
      ErrorLog.installed?.record(
        error,
        stack,
        context: 'dictionary select all',
      );
      if (!mounted) return;
      setState(() => _busy = false);
      PalabraMessenger.show(context, l10n.dictionaryReadFailed);
    }
  }

  /// Fires the sheet over the selection, in DISPLAY order.
  ///
  /// The order (and the membership) is re-derived from the same query
  /// select-all uses, at fire time: it is what makes slot order match the
  /// list, and it quietly intersects the selection with the CURRENT filter
  /// and search — a query typed after selecting cannot smuggle hidden words
  /// into the batch.
  Future<void> _studySelected() async {
    final services = _services;
    if (services == null || _busy || _selected.isEmpty) return;
    final l10n = AppLocalizations.of(context);

    setState(() => _busy = true);
    List<String> ordered;
    try {
      final all = await services.vocabulary.collectionLemmaIds(
        filter: _filter,
        sort: _sort,
        search: widget.query,
      );
      ordered = [
        for (final id in all)
          if (_selected.contains(id)) id,
      ];
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'dictionary study all');
      if (mounted) {
        setState(() => _busy = false);
        PalabraMessenger.show(context, l10n.dictionaryReadFailed);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (ordered.isEmpty) {
      // Everything selected has left the list (removed on another tab): the
      // bar's count is a stale promise, so leave selection mode and say why.
      setState(_exitSelectionState);
      PalabraMessenger.show(context, l10n.dictionarySelectionGone);
      return;
    }

    final result = await StudyAllMeaningsSheet.show(context, lemmaIds: ordered);
    if (!mounted) return;
    // Backing out (or a failed attempt) keeps the selection: it is still the
    // user's, and re-selecting 400 words to retry would be the punishment.
    if (result == null) return;
    if (result.failed) {
      PalabraMessenger.show(
        context,
        result.readFailed
            ? l10n.dictionaryReadFailed
            : l10n.dictionaryWriteFailed,
      );
      return;
    }
    setState(_exitSelectionState);
    final action = result.action!;
    PalabraMessenger.undo(
      context,
      l10n.studyAllDone(l10n.sensesCount(action.unitCount)),
      onUndo: () => unawaited(_undo(action)),
    );
  }

  Future<void> _undo(TriageAction action) async {
    final services = _services;
    if (services == null) return;
    try {
      // The list refreshes itself: the feed watches `learning_units`.
      await services.promotion.undo(action);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'dictionary undo');
      if (mounted) {
        PalabraMessenger.show(
          context,
          AppLocalizations.of(context).inboxWriteFailed,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Column(
      children: [
        Expanded(
          child: PalabraAsync<_Collection>(
            stream: _feed!.stream,
            // ONLY a genuinely empty archive replaces the whole screen —
            // see the original comment on this predicate.
            isEmpty: (page) =>
                page.entries.isEmpty &&
                page.wordCount == 0 &&
                widget.query.isEmpty,
            empty: ListView(
              keyboardDismissBehavior: dismissKeyboardOnDrag,
              physics: alwaysDraggable,
              children: [
                PalabraEmptyState(
                  title: l10n.dictionaryEmptyTitle,
                  body: l10n.dictionaryEmptyBody,
                  actionLabel: l10n.bundleBrowseTitle,
                  onAction: () =>
                      unawaited(PalabraRoutes.bundleBrowse(context)),
                ),
              ],
            ),
            builder: (context, page) {
              // Captured for the selection gestures: they need the on-screen
              // order, and this build IS what puts it on screen.
              _entries = page.entries;
              return ListView.builder(
                controller: _scroll,
                keyboardDismissBehavior: dismissKeyboardOnDrag,
                physics: alwaysDraggable,
                padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
                itemCount: (page.entries.isEmpty ? 1 : page.entries.length) + 1,
                itemBuilder: (context, index) {
                  if (index == 0) return _header(context, page);
                  if (page.entries.isEmpty) return _nothingHere(context);
                  final entry = page.entries[index - 1];
                  // A Builder so long-press gets the ROW's own context: the
                  // range menu anchors on the row's rectangle.
                  return Builder(
                    builder: (rowContext) => _CollectionRow(
                      entry: entry,
                      selecting: _selecting,
                      selected:
                          entry.lemmaId != null &&
                          _selected.contains(entry.lemmaId),
                      onTap: entry.lemmaId == null
                          ? null
                          : () => _onRowTap(entry),
                      onLongPress: entry.lemmaId == null
                          ? null
                          : () => unawaited(_onRowLongPress(rowContext, entry)),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (_selecting) _selectionBar(l10n),
      ],
    );
  }

  /// The selection actions, over the list — thumb-reachable, and the
  /// accessible path (long-press plus buttons, no gesture-only action).
  Widget _selectionBar(AppLocalizations l10n) {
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
          // A Wrap, not a Row: the labels overflow a 360pt phone at 2x type.
          child: Wrap(
            spacing: PalabraSpacing.sm,
            runSpacing: PalabraSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: l10n.actionClose,
                icon: const Icon(Icons.close),
                onPressed: () => setState(_exitSelectionState),
              ),
              Text(
                l10n.dictionarySelectedCount(_selected.length),
                style: PalabraTypography.label,
              ),
              FilledButton(
                onPressed: _busy || _selected.isEmpty
                    ? null
                    : () => unawaited(_studySelected()),
                child: Text(l10n.studyAllSelected(_selected.length)),
              ),
              TextButton(
                onPressed: _busy ? null : () => unawaited(_selectAll()),
                child: Text(l10n.actionSelectAll),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The list came back empty while the archive did not.
  ///
  /// Two different facts that must not share a sentence. A query that missed is
  /// answered by catching the word; a filter that matched nothing is answered
  /// by the chips directly above this line, which is the whole reason the
  /// header is still on screen — so this branch offers no action at all rather
  /// than inventing a second way to do what «Все» already does.
  Widget _nothingHere(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (widget.query.isEmpty) {
      return PalabraEmptyState(title: l10n.dictionaryFilterEmpty);
    }
    return PalabraEmptyState(
      title: l10n.dictionaryNothingFound,
      actionLabel: l10n.dictionaryCatchThisWord,
      // Straight into the capture field with the query already in it — the same
      // seam a Share Sheet or a Siri shortcut will arrive through. A search miss
      // in your own dictionary is the single most likely moment you want to
      // catch a word.
      onAction: () =>
          HomeShellScope.maybeOf(context)?.captureText(widget.query),
    );
  }

  Widget _header(BuildContext context, _Collection page) {
    final l10n = AppLocalizations.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        PalabraSpacing.gutter,
        PalabraSpacing.md,
        PalabraSpacing.gutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PalabraSectionLabel(
            // The size of the ARCHIVE, unfiltered: a number that shrank when
            // the user tapped «Глаголы» would be reporting the lens rather than
            // the library.
            l10n.dictionaryHeader(l10n.wordsCount(page.wordCount)),
            trailing: PopupMenuButton<VocabularySort>(
              tooltip: l10n.dictionarySortTooltip,
              initialValue: _sort,
              onSelected: _setSort,
              icon: const Icon(Icons.sort, size: 18),
              itemBuilder: (context) => [
                for (final sort in VocabularySort.values)
                  PopupMenuItem(
                    value: sort,
                    child: Text(_sortLabel(l10n, sort)),
                  ),
              ],
            ),
          ),
          if (!_selecting)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final filter in VocabularyFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: PalabraSpacing.sm),
                      child: FilterChip(
                        label: Text(_filterLabel(l10n, filter)),
                        selected: _filter == filter,
                        onSelected: (_) => _setFilter(filter),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: PalabraSpacing.sm),
        ],
      ),
    );
  }

  static String _filterLabel(AppLocalizations l10n, VocabularyFilter filter) =>
      switch (filter) {
        VocabularyFilter.all => l10n.dictionaryFilterAll,
        VocabularyFilter.verbs => l10n.dictionaryFilterVerbs,
        VocabularyFilter.suspended => l10n.dictionaryFilterPostponed,
        VocabularyFilter.hard => l10n.dictionaryFilterHard,
      };

  static String _sortLabel(AppLocalizations l10n, VocabularySort sort) =>
      switch (sort) {
        VocabularySort.alphabetical => l10n.dictionarySortAlphabetical,
        VocabularySort.recent => l10n.dictionarySortRecent,
        VocabularySort.frequency => l10n.dictionarySortFrequency,
        VocabularySort.difficulty => l10n.dictionarySortDifficulty,
      };
}

/// One word: headword, its meanings, and a quiet line about its units.
class _CollectionRow extends StatelessWidget {
  const _CollectionRow({
    required this.entry,
    required this.onTap,
    this.selecting = false,
    this.selected = false,
    this.onLongPress,
  });

  final VocabularyEntry entry;
  final VoidCallback? onTap;

  /// The list is in multi-select mode; the status marker yields to a check.
  final bool selecting;

  final bool selected;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final selectable = entry.lemmaId != null;

    final row = InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          PalabraSpacing.gutter,
          PalabraSpacing.md,
          PalabraSpacing.gutter,
          PalabraSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: PalabraSpacing.xs),
              child: selecting && selectable
                  ? Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      size: 20,
                      color: selected
                          ? PalabraColors.sageDark
                          : PalabraColors.hairline,
                    )
                  : _StatusMarker(entry: entry),
            ),
            const SizedBox(width: PalabraSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SpanishText(entry.headword, size: SpanishTextSize.inline),
                  if (entry.glosses.isNotEmpty)
                    Text(
                      // Shortened with the same caps every list row and every
                      // multiple-choice option uses: raw glosses run to 187
                      // characters in the shipped bundle.
                      GlossText.display(entry.glosses.join('; ')),
                      style: PalabraTypography.gloss,
                    ),
                  Text(_meta(l10n), style: PalabraTypography.label),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // ListTile gives the inbox this for free; a bare InkWell says nothing,
    // and a screen-reader user in selection mode cannot otherwise tell
    // checked from unchecked.
    return selecting && selectable
        ? Semantics(selected: selected, child: row)
        : row;
  }

  /// «7 единиц · 2 к повторению», and just «7 единиц» when nothing is due.
  ///
  /// A zero is not information — it is a slot the eye has to read and discard —
  /// and this is emphatically NOT the overdue count, which has no API in this
  /// app and is never rendered anywhere.
  String _meta(AppLocalizations l10n) {
    final units = l10n.unitsCount(entry.unitCount);
    return entry.dueCount == 0
        ? units
        : l10n.dictionaryUnitsMeta(units, entry.dueCount);
  }
}

/// A 12px mark: is this word scheduled, paused, or merely kept.
///
/// Deliberately not a progress ring and deliberately not a percentage. It says
/// what the app is doing with the word, which is a fact; a mastery bar would be
/// a score.
class _StatusMarker extends StatelessWidget {
  const _StatusMarker({required this.entry});

  final VocabularyEntry entry;

  static const _size = 12.0;

  @override
  Widget build(BuildContext context) {
    final scheduled = entry.activeCount > 0;

    return ExcludeSemantics(
      child: Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheduled ? PalabraColors.sageDark : PalabraColors.sandTint,
          border: scheduled
              ? null
              : Border.all(
                  color: PalabraColors.hairline,
                  width: PalabraSpacing.hairlineWidth,
                ),
        ),
      ),
    );
  }
}

/// One page of the collection, plus the size of the whole archive.
class _Collection {
  const _Collection({required this.entries, required this.wordCount});

  final List<VocabularyEntry> entries;

  /// Every word in «Словарь», ignoring the filter. See the header.
  final int wordCount;
}

/// Re-runs the collection query on demand and on every write that could change
/// what it returns.
///
/// `VocabularyRepository.browse` is a Future, not a stream, because a grouped
/// paged query with four sorts is not something Drift can watch usefully. This
/// closes the gap without inventing a second cache: one long-lived stream that
/// `PalabraAsync` subscribes to once, re-queried on a table update or on a
/// filter/sort/page change.
///
/// A single stream for the screen's whole life is the load-bearing part. Handing
/// `PalabraAsync` a NEW stream per page would reset `StreamBuilder` to
/// "no data yet" on every scroll, and the list would flash its skeleton on the
/// way down.
class _CollectionFeed {
  _CollectionFeed({required this.vocabulary, required Stream<void> updates}) {
    _controller = StreamController<_Collection>(
      onListen: () {
        _subscription = updates.listen((_) => unawaited(_run()));
        unawaited(_run());
      },
      onCancel: () async {
        _closed = true;
        await _subscription?.cancel();
      },
    );
  }

  final VocabularyRepository vocabulary;

  late final StreamController<_Collection> _controller;
  StreamSubscription<void>? _subscription;
  bool _closed = false;

  /// Monotonic token per run. Two queries can be in flight when a write lands
  /// while an earlier one is still awaiting, and delivering them in completion
  /// order would let the list flicker back to a stale page.
  int _generation = 0;

  String _query = '';
  VocabularyFilter _filter = VocabularyFilter.all;
  VocabularySort _sort = VocabularySort.recent;
  int _limit = 50;

  /// Whether the last page came back full — the only honest signal that asking
  /// for more is worth a query.
  bool canGrow = false;

  Stream<_Collection> get stream => _controller.stream;

  void request({
    required String query,
    required VocabularyFilter filter,
    required VocabularySort sort,
    required int limit,
  }) {
    _query = query;
    _filter = filter;
    _sort = sort;
    _limit = limit;
    unawaited(_run());
  }

  Future<void> _run() async {
    final token = ++_generation;
    final query = _query;
    final limit = _limit;

    try {
      final entries = query.isEmpty
          ? await vocabulary.browse(filter: _filter, sort: _sort, limit: limit)
          // Search ignores the sort on purpose: `VocabularyRepository.search`
          // orders by frequency so the word a learner most likely meant is
          // first, and «по алфавиту» over four hits is a control with nothing
          // to control.
          : await vocabulary.search(query, filter: _filter, limit: limit);
      final wordCount = await vocabulary.wordCount();

      if (_closed || token != _generation) return;
      canGrow = entries.length >= limit;
      _controller.add(_Collection(entries: entries, wordCount: wordCount));
    } catch (error, stackTrace) {
      if (_closed || token != _generation) return;
      _controller.addError(error, stackTrace);
    }
  }

  void dispose() {
    _closed = true;
    unawaited(_subscription?.cancel());
    unawaited(_controller.close());
  }
}

import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/vocabulary_repository.dart';
import '../../domain/text/gloss_text.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../navigation/palabra_routes.dart';
import '../../theme/palabra_colors.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_async.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import '../shell/home_shell.dart';
import 'bundle_browse_screen.dart';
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return PalabraAsync<_Collection>(
      stream: _feed!.stream,
      // ONLY a genuinely empty archive replaces the whole screen.
      //
      // Every other empty result keeps the header, and that is not a matter of
      // taste: the filter chips and the sort menu live IN the header, so
      // replacing the list with a message deleted the only control that could
      // undo the filter that produced it. Tapping «Отложенные» on a fresh
      // 496-word collection left the user on a dead page that also told them
      // «В словаре пока пусто» — a false statement about their archive — with
      // no way back except leaving the tab.
      isEmpty: (page) =>
          page.entries.isEmpty && page.wordCount == 0 && widget.query.isEmpty,
      // Scrollable even with one sentence in it, for the reason spelled out on
      // [dismissKeyboardOnDrag]: this branch is still reachable with the
      // keyboard up, and a page with nothing to drag is a page with no way back
      // to the tab bar.
      empty: ListView(
        keyboardDismissBehavior: dismissKeyboardOnDrag,
        physics: alwaysDraggable,
        children: [
          PalabraEmptyState(
            title: l10n.dictionaryEmptyTitle,
            body: l10n.dictionaryEmptyBody,
            actionLabel: l10n.bundleBrowseTitle,
            onAction: () => unawaited(PalabraRoutes.bundleBrowse(context)),
          ),
        ],
      ),
      builder: (context, page) => ListView.builder(
        controller: _scroll,
        keyboardDismissBehavior: dismissKeyboardOnDrag,
        physics: alwaysDraggable,
        padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
        // Row 0 is always the header. An empty result becomes ONE row under it
        // rather than taking the screen over.
        itemCount: (page.entries.isEmpty ? 1 : page.entries.length) + 1,
        itemBuilder: (context, index) {
          if (index == 0) return _header(context, page);
          if (page.entries.isEmpty) return _nothingHere(context);
          final entry = page.entries[index - 1];
          return _CollectionRow(
            entry: entry,
            onTap: entry.lemmaId == null
                ? null
                : () => unawaited(
                    PalabraRoutes.wordCard(context, lemmaId: entry.lemmaId!),
                  ),
          );
        },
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
  const _CollectionRow({required this.entry, required this.onTap});

  final VocabularyEntry entry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return InkWell(
      onTap: onTap,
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
              child: _StatusMarker(entry: entry),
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

import 'dart:async';

// `show`n, because drift also exports a `Column` and this file draws them.
import 'package:drift/drift.dart' show TableUpdateQuery;
// `widgets.dart` re-exports only part of `foundation`, and not this.
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/db/tables.dart';
import '../../data/dictionary/bundled_dictionary.dart';
import '../../data/queries.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/enrichment/enrichment_provider.dart';
import '../../domain/enrichment/local_dictionary_provider.dart';
import '../../domain/level/cefr_level.dart';
import '../../domain/text/gloss_text.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_empty_state.dart';
import '../../ui/palabra_messenger.dart';
import '../../ui/palabra_scaffold.dart';
import '../../ui/spanish_text.dart';
import 'widgets/keyboard_dismiss.dart';
import 'word_card_screen.dart' show partOfSpeechLabel, showGlossPrompt;

/// «Каталог» as a pushed route.
///
/// The same list also lives behind the «Все слова» segment of «Словарь»; this
/// wrapper exists because the Инбокс and the capture empty state link straight
/// here, and a route that dropped the user into a tab would lose their place in
/// whatever they were doing.
class BundleBrowseScreen extends StatelessWidget {
  const BundleBrowseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PalabraScreen(
      title: l10n.bundleBrowseTitle,
      gutter: false,
      child: const BundleBrowseBody(showSearch: true),
    );
  }
}

/// The read-only bundle, minus everything the user already has or has put away.
///
/// **This is the whole catalog, browsable rather than imported.** Without
/// «знаю» it would be useless by week two: a B1 learner already knows most of
/// its A1–A2 words, and a list that keeps offering them is a wall of vocabulary
/// they have to scroll past forever to reach the twenty words they actually
/// want.
///
/// **Exclusion happens in memory, and it has to.** The bundle and the user
/// database are two separate SQLite handles with no `ATTACH` between them, so no
/// join can answer «does the user already have this» (correction B14). The set
/// is loaded once when the browser opens, updated on every add and every
/// dismissal, and the bundle query OVER-FETCHES — asking for 50 rows to fill a
/// page of 30 — so that a page never comes back short and paging never skips.
///
/// **Search runs from both sides**, Spanish headword by prefix and then the
/// Russian gloss. Not a nicety: a Russian speaker's phone sits in the Cyrillic
/// layout, «Словарь» has one search field across both of its segments, and the
/// Spanish-only version answered «Ничего не нашлось» for words that are in the
/// file — which made this list, the permanent path into the whole catalog,
/// reachable only by someone who could already spell it.
class BundleBrowseBody extends StatefulWidget {
  const BundleBrowseBody({this.query = '', this.showSearch = false, super.key});

  /// A search term supplied by an enclosing screen — the pinned field on
  /// «Словарь». Empty means "browse by frequency".
  final String query;

  /// Draws the browser's own search field. Off inside «Словарь», which already
  /// has one in its app bar.
  final bool showSearch;

  @override
  State<BundleBrowseBody> createState() => _BundleBrowseBodyState();
}

class _BundleBrowseBodyState extends State<BundleBrowseBody> {
  /// Visible rows added per page.
  static const _pageSize = 30;

  /// Rows asked of the bundle per round trip. Larger than [_pageSize] because
  /// an unknown share of them will be filtered out in memory.
  static const _fetchSize = 60;

  /// Search is capped rather than paged: a prefix query that matches more than
  /// this is a query the user should refine, not scroll.
  static const _searchLimit = 60;

  final _scroll = ScrollController();
  final _searchController = TextEditingController();

  PalabraServices? _services;

  /// `language|text|part_of_speech` for everything the user has or has put
  /// away. Null until the one load that fills it.
  Set<String>? _excluded;

  List<_BundleEntry> _rows = const [];

  /// How far into the bundle's own ordering the paging has read — NOT
  /// `_rows.length`, which counts only what survived the exclusion set.
  int _bundleOffset = 0;

  bool _exhausted = false;
  bool _loading = false;
  String _query = '';

  /// The v3 catalog filters. Null means "no filter" for either — the same
  /// meaning [BundledDictionary.browse] gives them.
  String? _level;
  int? _topicId;

  /// Monotonic token per reload.
  ///
  /// Both loads await — the exclusion set is a query over every learning unit,
  /// and a Russian search is a scan of 5272 glosses — while the browser's own
  /// field resets on every keystroke with no debounce. Without a token the late
  /// load appends rows for a query the user has already replaced.
  int _generation = 0;

  /// Fires when anything that could change [_excluded] is written.
  ///
  /// Without it the exclusion set was loaded exactly once — when the browser
  /// first opened — and never again for the life of the tab. «Словарь» keeps
  /// both of its segments alive on purpose, so «Все слова» went on offering «В
  /// инбокс» for words the user had caught in the «Слово» tab ten seconds
  /// earlier, and went on hiding words they had just removed. Reproduced: catch
  /// `pareja` on the capture screen, come back, and the browser still lists it.
  StreamSubscription<void>? _ownership;

  @override
  void initState() {
    super.initState();
    _query = widget.query;
    _searchController.text = widget.query;
    _scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(BundleBrowseBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != oldWidget.query && widget.query != _query) {
      _query = widget.query;
      _searchController.text = widget.query;
      unawaited(_reset());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final services = AppScope.of(context);
    if (identical(services, _services)) return;
    _services = services;

    unawaited(_ownership?.cancel());
    // The three tables `excludedLemmaKeys` is built from. Drift re-emits on any
    // write to them, which is how a capture on another tab, a removal from a
    // word card and a restore from Settings all reach this list with no refresh
    // call anywhere — the same wiring the collection list uses.
    _ownership = services.db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            services.db.learningUnits,
            services.db.lemmas,
            services.db.dismissedLemmas,
          ]),
        )
        .listen((_) => unawaited(_syncExclusions()));

    unawaited(_reset());
  }

  @override
  void dispose() {
    unawaited(_ownership?.cancel());
    _scroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Re-reads the exclusion set and drops rows the user has since taken.
  ///
  /// Deliberately NOT [_reset]: a full reload would throw away the user's place
  /// in a 2920-row list every time anything anywhere wrote to the database —
  /// including every answer of a review session. This edits the page in place
  /// and only rebuilds when the answer actually changed.
  Future<void> _syncExclusions() async {
    final services = _services;
    if (services == null || _excluded == null) return;

    final token = _generation;
    final excluded = await services.vocabulary.excludedLemmaKeys();
    if (!mounted || token != _generation) return;
    if (setEquals(excluded, _excluded)) return;

    // Something the user HAD is now free again — «Убрать» on a word card, or a
    // restore from Settings. That row belongs back in the bundle's own
    // frequency order, which is a position this list no longer knows: `casa` is
    // rank 6 and the page on screen may start at rank 900. Splicing is not
    // available, so this is the one case that re-reads — the same reasoning
    // [_undismiss] already uses.
    if (_excluded!.difference(excluded).isNotEmpty) {
      await _reset();
      return;
    }

    final rows = [
      for (final row in _rows)
        if (!excluded.contains(row.key)) row,
    ];
    setState(() {
      _excluded = excluded;
      _rows = rows;
    });

    // A page that just lost every row must not settle on «Все слова каталога
    // уже у вас» while thousands of unread words sit behind it.
    if (rows.length < _pageSize && !_exhausted) unawaited(_loadMore());
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    // One screenful of slack, so the next page is already there by the time the
    // user reaches the bottom.
    if (_scroll.position.extentAfter < 600) unawaited(_loadMore());
  }

  /// Reloads the exclusion set and the first page from scratch.
  ///
  /// Also the undo path: putting a dismissal back changes which rows belong
  /// where in the bundle's own ordering, and re-reading is both simpler and more
  /// obviously correct than splicing one row into the middle of a paged list.
  Future<void> _reset() async {
    final services = _services;
    if (services == null) return;

    final token = ++_generation;
    setState(() {
      _rows = const [];
      _bundleOffset = 0;
      _exhausted = false;
      _excluded = null;
    });

    try {
      final excluded = await services.vocabulary.excludedLemmaKeys();
      if (!mounted || token != _generation) return;
      _excluded = excluded;
      // Forced past the `_loading` guard: that guard exists to stop the scroll
      // listener asking for the same page twice, and applying it here would let
      // a load for the PREVIOUS query cancel the one for the query on screen —
      // which leaves a list that matches, empty.
      await _loadMore(force: true);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'bundle browse');
    }
  }

  /// Applies a new level and/or topic filter.
  ///
  /// Deliberately NOT [_reset]: the exclusion set has not changed — only which
  /// slice of the bundle is being paged through — so re-reading it would be an
  /// avoidable round trip on every chip tap. But the cursor and loaded rows DO
  /// belong to the previous filter, and mixing pages from two filters would
  /// show duplicates or gaps, so those reset exactly as a new search query
  /// does. Both filters are passed on every call, not just the one that
  /// changed, because `null` is itself a meaningful value ("no filter") and
  /// cannot double as "leave this one alone".
  void _refilter({required String? level, required int? topicId}) {
    setState(() {
      _level = level;
      _topicId = topicId;
      _rows = [];
      _bundleOffset = 0;
      _exhausted = false;
      _generation++;
    });
    unawaited(_loadMore(force: true));
  }

  /// Appends one page, over-fetching until [_pageSize] rows survive.
  Future<void> _loadMore({bool force = false}) async {
    final services = _services;
    final excluded = _excluded;
    if (services == null || excluded == null || _exhausted) return;
    if (_loading && !force) return;

    final token = _generation;
    setState(() => _loading = true);
    try {
      final dictionary = services.dictionary;
      final added = <_BundleEntry>[];

      if (_query.isNotEmpty) {
        // Search is one shot: `searchLemmas` is an indexed prefix range scan
        // with its own limit, and paging a query the user is still typing would
        // spend reads on results they are about to invalidate.
        _exhausted = true;
        final headwords = dictionary.searchLemmas(_query, limit: _searchLimit);
        for (final row in headwords) {
          final entry = _entryOf(dictionary, row);
          if (!excluded.contains(entry.key)) added.add(entry);
        }

        // No headword in the bundle STARTS with what was typed — which is what
        // a Russian query always produces, since a Cyrillic string can never
        // prefix a Spanish word.
        //
        // The bundle is searchable from both sides and the capture field
        // already searches it that way; here it was not, so 2920 words were
        // reachable only by someone who could already spell the Spanish — and
        // «Словарь» has ONE search field across both segments, so a Russian
        // query typed against the user's own collection followed them into this
        // one and was answered «Ничего не нашлось» about a word sitting in the
        // file. Tried only after the indexed scan misses, so the common case
        // still costs one range scan.
        if (headwords.isEmpty) {
          for (final hit in await _reverseLookup(services, _query)) {
            final entry = _entryOfHit(hit, dictionary.lang);
            if (!excluded.contains(entry.key)) added.add(entry);
          }
        }
      } else {
        while (added.length < _pageSize && !_exhausted) {
          final page = dictionary.browse(
            offset: _bundleOffset,
            limit: _fetchSize,
            level: _level,
            topicId: _topicId,
          );
          if (page.length < _fetchSize) _exhausted = true;
          if (page.isEmpty) break;
          _bundleOffset += page.length;

          for (final row in page) {
            final entry = _entryOf(dictionary, row);
            if (!excluded.contains(entry.key)) added.add(entry);
          }
        }
      }

      if (!mounted || token != _generation) return;
      setState(() => _rows = [..._rows, ...added]);
    } finally {
      if (mounted && token == _generation) setState(() => _loading = false);
    }
  }

  /// «В инбокс» — the normal capture path, not a second one.
  ///
  /// The whole lemma is copied, one sense becomes a unit, and a Source records
  /// the encounter — byte for byte what the capture screen does, because a word
  /// caught here must be indistinguishable afterwards from a word caught in the
  /// street.
  Future<void> _add(_BundleEntry entry) async {
    final services = _services;
    if (services == null) return;
    final l10n = AppLocalizations.of(context);

    try {
      final enrichment = await services.enrichment.lookup(
        entry.word,
        lang: services.dictionary.lang,
        glossLang: services.dictionary.glossLang,
      );
      if (enrichment == null || enrichment.senses.isEmpty || !mounted) return;

      // Correction B4: 121 senses ship with an unusable gloss and each is its
      // lemma's only sense. Such a word IS in the bundle — its IPA, part of
      // speech and rank are real — so the row falls through to the manual
      // translation field rather than capturing a card no exercise can ask
      // about.
      final usable = enrichment.senses
          .where((sense) => !GlossText.isEmpty(sense.gloss))
          .firstOrNull;
      String? manual;
      if (usable == null) {
        manual = await showGlossPrompt(
          context,
          title: l10n.bundleNoGloss,
          spanishWord: entry.word,
        );
        if (manual == null || !mounted) return;
      }

      final result = await services.capture.captureSense(
        enrichment: enrichment,
        sense: usable ?? enrichment.senses.first,
      );
      if (manual != null) {
        // Through `EditingRepository` rather than as a manual capture, so the
        // bundle's IPA, gender and rank survive and `originalGloss` records
        // that the dictionary had nothing to say.
        await services.editing.editGloss(
          senseId: result.senseId,
          gloss: manual,
        );
      }
      await services.capture.addSource(
        learningUnitId: result.learningUnitId,
        kind: SourceKind.manual,
      );

      if (!mounted) return;
      _remove(entry);
      PalabraMessenger.show(context, l10n.captureAdded(entry.word));
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'bundle add');
      if (mounted) PalabraMessenger.show(context, l10n.errorTitle);
    }
  }

  /// «я это уже знаю» — a dismissal, not a delete.
  ///
  /// The row leaves the browser and nothing else changes: capture still finds
  /// the word, and Settings can put the whole list back.
  Future<void> _dismiss(_BundleEntry entry) async {
    final services = _services;
    if (services == null) return;
    final l10n = AppLocalizations.of(context);

    try {
      await services.vocabulary.dismiss(
        language: entry.language,
        text: entry.word,
        partOfSpeech: entry.partOfSpeech,
      );
      if (!mounted) return;
      _remove(entry);
      PalabraMessenger.undo(
        context,
        l10n.bundleDismissed(entry.word),
        onUndo: () => unawaited(_undismiss(entry)),
      );
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'bundle dismiss');
      if (mounted) PalabraMessenger.show(context, l10n.errorTitle);
    }
  }

  Future<void> _undismiss(_BundleEntry entry) async {
    final services = _services;
    if (services == null) return;
    await services.vocabulary.undismiss(
      language: entry.language,
      text: entry.word,
      partOfSpeech: entry.partOfSpeech,
    );
    await _reset();
  }

  /// Drops one row, in memory, in both places that decide what is visible.
  void _remove(_BundleEntry entry) {
    setState(() {
      _excluded?.add(entry.key);
      _rows = [
        for (final row in _rows)
          if (row.key != entry.key) row,
      ];
    });
  }

  /// Spanish words whose Russian gloss matches [query], best match first.
  ///
  /// `PalabraServices.enrichment` is typed as the one-directional
  /// [EnrichmentProvider] seam, and reverse lookup is a property of having the
  /// whole bundle on disk rather than of that seam — so it is asked for, not
  /// assumed, exactly as the capture screen asks.
  Future<List<ReverseHit>> _reverseLookup(
    PalabraServices services,
    String query,
  ) async {
    final provider = services.enrichment;
    if (provider is! LocalDictionaryProvider) return const [];
    return provider.reverseLookup(query, limit: _searchLimit);
  }

  /// One reverse hit as a browser row.
  ///
  /// Carries the MATCHING sense only. `reverseLookup` has already picked the
  /// best sense of the word for this query — «дом» must land on `casa`'s first
  /// meaning, not on the one that merely mentions домино — and listing the rest
  /// here would bury the meaning the user typed.
  _BundleEntry _entryOfHit(ReverseHit hit, String language) => _BundleEntry(
    key: lemmaKeyOf(
      language: language,
      text: hit.word,
      partOfSpeech: hit.partOfSpeech,
    ),
    word: hit.word,
    language: language,
    partOfSpeech: hit.partOfSpeech,
    gender: hit.gender,
    ipa: hit.ipa,
    freqGlobal: hit.freqGlobal,
    glosses: GlossText.isEmpty(hit.gloss) ? const [] : [hit.gloss],
  );

  _BundleEntry _entryOf(
    BundledDictionary dictionary,
    Map<String, Object?> row,
  ) {
    final id = row['id']! as String;
    return _BundleEntry(
      key: lemmaKeyOf(
        language: row['language']! as String,
        text: row['text']! as String,
        partOfSpeech: row['part_of_speech']! as String,
      ),
      word: row['text']! as String,
      language: row['language']! as String,
      partOfSpeech: row['part_of_speech']! as String,
      gender: row['gender'] as String?,
      ipa: row['ipa'] as String?,
      freqGlobal: row['freq_global'] as int?,
      glosses: [
        for (final sense in dictionary.sensesFor(id))
          if (sense['gloss'] case final String gloss)
            if (!GlossText.isEmpty(gloss)) gloss,
      ],
    );
  }

  void _onQueryChanged(String value) {
    if (value == _query) return;
    _query = value;
    unawaited(_reset());
  }

  /// One horizontally scrollable filter row: a reset chip plus one chip per
  /// option, in the `_Choices` spirit (`settings_screen.dart`) but scrollable
  /// rather than wrapped, because the topic row does not fit 25 labels on one
  /// line. Shared by the level row and the topic row so the two stay visually
  /// identical.
  Widget _filterRow({
    required String label,
    required Key allKey,
    required String allLabel,
    required bool allSelected,
    required List<ChoiceChip> chips,
    required VoidCallback onAllSelected,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(
      PalabraSpacing.gutter,
      PalabraSpacing.sm,
      0,
      0,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: PalabraTypography.label),
        const SizedBox(height: PalabraSpacing.xs),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(right: PalabraSpacing.gutter),
          child: Row(
            children: [
              ChoiceChip(
                key: allKey,
                label: Text(allLabel),
                selected: allSelected,
                // Re-tapping the current choice does nothing: `onSelected`
                // fires with `false` on deselect, same rule as `_Choices` in
                // `settings_screen.dart`.
                onSelected: (chosen) {
                  if (chosen) onAllSelected();
                },
              ),
              for (final chip in chips) ...[
                const SizedBox(width: PalabraSpacing.xs),
                chip,
              ],
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // `lemmas`, NOT `seed_lemmas`: since bundle v3 this browser's default
    // query (`BundledDictionary.browse` with no filter) is `SELECT * FROM
    // lemma` — the whole CEFR catalog (9000), not the frozen textbook prefix
    // (2920) the level/topic chips above filter it down from. The subtitle
    // below describes THAT catalog rather than repeating the old
    // textbook-frequency claim, which stopped being true of most of these
    // rows the day the chips shipped.
    final total = int.tryParse(_services?.dictionary.meta['lemmas'] ?? '') ?? 0;
    final topics = _services?.dictionary.topics();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              PalabraSpacing.gutter,
              PalabraSpacing.sm,
              PalabraSpacing.gutter,
              0,
            ),
            child: TextField(
              controller: _searchController,
              // Sans, not the Spanish serif: this is a control, not content.
              style: PalabraTypography.textTheme.bodyLarge,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(hintText: l10n.bundleSearchHint),
              onChanged: _onQueryChanged,
            ),
          ),
        _filterRow(
          label: l10n.bundleFilterLevel,
          allKey: const ValueKey('browse-level-all'),
          allLabel: l10n.bundleFilterAll,
          allSelected: _level == null,
          chips: [
            for (final level in cefrLevels)
              ChoiceChip(
                key: ValueKey('browse-level-$level'),
                label: Text(level),
                selected: _level == level,
                onSelected: (chosen) {
                  if (chosen) _refilter(level: level, topicId: _topicId);
                },
              ),
          ],
          onAllSelected: () => _refilter(level: null, topicId: _topicId),
        ),
        if (topics != null && topics.isNotEmpty)
          _filterRow(
            label: l10n.bundleFilterTopic,
            allKey: const ValueKey('browse-topic-all'),
            allLabel: l10n.bundleFilterAll,
            allSelected: _topicId == null,
            chips: [
              for (final row in topics)
                ChoiceChip(
                  key: ValueKey('browse-topic-${row['id']}'),
                  label: Text(row['label_ru']! as String),
                  selected: _topicId == row['id'] as int,
                  onSelected: (chosen) {
                    if (chosen) {
                      _refilter(level: _level, topicId: row['id']! as int);
                    }
                  },
                ),
            ],
            onAllSelected: () => _refilter(level: _level, topicId: null),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            PalabraSpacing.gutter,
            PalabraSpacing.md,
            PalabraSpacing.gutter,
            0,
          ),
          // This list is the whole v3 catalog now, filterable by level and
          // topic — not the 2920-word retired-frequency-rank prefix it used
          // to be — so the subtitle names the catalog and the AI-assigned
          // levels rather than claiming every one of `total` words is
          // «самых частых слов испанского», which is false for most of them
          // (see `bundleBrowseSubtitle`'s own description).
          child: PalabraSectionLabel(l10n.bundleBrowseSubtitle(total)),
        ),
        Expanded(
          child: _rows.isEmpty
              ? (_loading || _excluded == null
                    ? const SizedBox.shrink()
                    // Scrollable, so the drag that hands the keyboard back
                    // still exists on the screen a search miss produces. See
                    // [dismissKeyboardOnDrag].
                    : ListView(
                        keyboardDismissBehavior: dismissKeyboardOnDrag,
                        physics: alwaysDraggable,
                        children: [
                          PalabraEmptyState(
                            title: _query.isEmpty
                                ? l10n.bundleBrowseAllSeen
                                : l10n.dictionaryNothingFound,
                          ),
                        ],
                      ))
              : ListView.builder(
                  controller: _scroll,
                  keyboardDismissBehavior: dismissKeyboardOnDrag,
                  physics: alwaysDraggable,
                  padding: const EdgeInsets.only(bottom: PalabraSpacing.xxl),
                  itemCount: _rows.length,
                  itemBuilder: (context, index) => _BundleRow(
                    entry: _rows[index],
                    onAdd: () => unawaited(_add(_rows[index])),
                    onDismiss: () => unawaited(_dismiss(_rows[index])),
                  ),
                ),
        ),
      ],
    );
  }
}

/// One bundle headword, flattened out of sqlite3 rows.
///
/// A plain Dart object rather than the raw `Row`: the row is a view onto a
/// result set that the next query invalidates, and holding a page of them across
/// an await is how a list ends up rendering another query's data.
class _BundleEntry {
  const _BundleEntry({
    required this.key,
    required this.word,
    required this.language,
    required this.partOfSpeech,
    required this.glosses,
    this.gender,
    this.ipa,
    this.freqGlobal,
  });

  /// `language|text|part_of_speech`, the key the exclusion set is built on.
  final String key;

  final String word;
  final String language;
  final String partOfSpeech;
  final String? gender;
  final String? ipa;

  /// 1 = most frequent in the global subtitle corpus.
  final int? freqGlobal;

  /// Usable glosses only. A lemma with none falls through to the manual path.
  final List<String> glosses;
}

class _BundleRow extends StatelessWidget {
  const _BundleRow({
    required this.entry,
    required this.onAdd,
    required this.onDismiss,
  });

  final _BundleEntry entry;
  final VoidCallback onAdd;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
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
          SpanishText(entry.word, size: SpanishTextSize.inline),
          if (entry.glosses.isNotEmpty)
            Text(
              // Shortened, with the same caps every list row uses: a raw gloss
              // runs to 187 characters in this bundle and would push the two
              // actions off the bottom of the row.
              GlossText.display(entry.glosses.join('; ')),
              style: PalabraTypography.gloss,
            ),
          if (entry.ipa case final ipa?)
            // Inter with the IPA fallback chain, never the serif: Literata is
            // missing 22 of the characters the bundle's IPA strings use.
            Text(ipa, style: PalabraTypography.ipa),
          if (_meta(l10n) case final meta when meta.isNotEmpty)
            Text(meta, style: PalabraTypography.label),
          Wrap(
            spacing: PalabraSpacing.sm,
            children: [
              TextButton(onPressed: onAdd, child: Text(l10n.bundleAddToInbox)),
              TextButton(
                onPressed: onDismiss,
                child: Text(l10n.bundleAlreadyKnow),
              ),
            ],
          ),
          const Divider(),
        ],
      ),
    );
  }

  String _meta(AppLocalizations l10n) => [
    // Four bundle lemmas are tagged `unknown`, which is a placeholder rather
    // than a part of speech. See `partOfSpeechLabel`.
    partOfSpeechLabel(entry.partOfSpeech),
    if (entry.gender case final gender?) l10n.wordCardGender(gender),
    if (entry.freqGlobal case final rank?) l10n.wordCardRank(rank),
  ].where((part) => part.isNotEmpty).join('   ');
}

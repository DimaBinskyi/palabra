import 'package:drift/drift.dart';

import 'db/app_database.dart';
import 'db/tables.dart';
import 'queries.dart';

/// Reads for the Инбокс — the queue of decisions.
///
/// Split into [inboxIds] and [hydrate] rather than one watched query, and that
/// split is the whole design. The Inbox can hold thousands of rows after a
/// level import — B1 alone is over 4000 — and the user's gesture rate there
/// is a swipe every ~700ms. A drift
/// `.watch()` over the three-way join would re-run and re-deserialise every one
/// of those rows on the UI isolate after each swipe: 15–30ms of work, on the
/// frame budget, to change one row. So the ordered id list is loaded ONCE
/// (~5ms), the screen removes ids optimistically, and only the ~60 rows a
/// `ListView.builder` is actually about to paint are ever turned into objects.
///
/// The nav badge is the one thing that must stay live, and it is a single
/// watched `COUNT(*)` — see [watchCounts].
class TriageRepository {
  TriageRepository(this._db);

  final AppDatabase _db;

  /// Sorts after every real subtitle-corpus rank (`freq_global`), so an
  /// unranked word falls to the bottom of a frequency tie instead of to the
  /// top, which is what a raw NULL would do.
  static const _unranked = 1000000;

  /// Every unit awaiting triage, in display order, as ids only.
  ///
  /// Returns the FULL list deliberately: it is what gives the screen stable
  /// positions, an accurate «осталось N» and a correct scrollbar without a
  /// second count query, and 2920 UUID strings is well under a megabyte.
  Future<List<String>> inboxIds([
    InboxFilter filter = const InboxFilter(),
  ]) async {
    final u = _db.learningUnits;
    final rank = coalesce([
      _db.lemmas.freqGlobal,
      const Constant(_unranked),
    ]);

    // No `kind == sense` filter. It used to be here to keep auto-created
    // conjugation units out; those are made at promotion now, so all it still
    // did was silently hide phrase units — a whole category of captured thing
    // that could never be triaged.
    final query = _db.select(u).join(_targetJoins());

    query
      ..where(
        inInbox(u) &
            _targetIsLive() &
            _sourcePredicate(filter.source) &
            _posPredicate(filter),
      )
      ..orderBy(switch (filter.sort) {
        // The default, and load-bearing in combination with the level
        // importer stamping every imported row with ONE identical
        // `createdAt`: hand-captured words sort above a level import
        // automatically, and the import orders itself by freq_global —
        // the subtitle-corpus rank every catalog lemma carries — inside
        // its own tie, with no extra column and no "is this mine" flag to
        // keep in step.
        InboxSort.newestFirst => [
          OrderingTerm.desc(u.createdAt),
          OrderingTerm.asc(rank),
          OrderingTerm.asc(u.id),
        ],
        InboxSort.byFrequency => [
          OrderingTerm.asc(rank),
          OrderingTerm.desc(u.createdAt),
          OrderingTerm.asc(u.id),
        ],
        InboxSort.oldestFirst => [
          OrderingTerm.asc(u.createdAt),
          OrderingTerm.asc(rank),
          OrderingTerm.asc(u.id),
        ],
      });

    return [for (final row in await query.get()) row.readTable(u).id];
  }

  /// Fills one window of [inboxIds] with everything a row renders.
  ///
  /// Four queries for the window, never one per row. The result is returned in
  /// the order [ids] was given in, because that order is the screen's — ids
  /// that no longer resolve (removed in another tab while this window was in
  /// flight) are simply absent rather than throwing.
  Future<List<InboxEntry>> hydrate(List<String> ids) async {
    if (ids.isEmpty) return const [];

    final u = _db.learningUnits;
    final query = _db.select(u).join(_targetJoins())
      ..where(alive(u) & _targetIsLive() & u.id.isIn(ids));

    final rows = await query.get();

    // A conjugation unit cannot reach the Inbox in schema v2 — capture does not
    // create one, the level importer does not create one, promotion creates them
    // `active`, and the migration deleted the ones the old capture path left
    // behind. It is read here anyway so that if one ever does appear it renders
    // as itself instead of as «?». Its lemma needs a second lookup because the
    // joined one arrives through `senses`, which such a unit has none of.
    final formLemmas = await _lemmasById({
      for (final row in rows)
        ?row.readTableOrNull(_db.conjugationForms)?.lemmaId,
    });

    final lemmaIds = <String>{
      for (final row in rows) ?row.readTableOrNull(_db.lemmas)?.id,
      ...formLemmas.keys,
    };
    final senseCounts = await _senseCountByLemma(lemmaIds);

    final byId = <String, InboxEntry>{};
    for (final row in rows) {
      final unit = row.readTable(u);
      final sense = row.readTableOrNull(_db.senses);
      final phrase = row.readTableOrNull(_db.phrases);
      final form = row.readTableOrNull(_db.conjugationForms);
      final lemma =
          row.readTableOrNull(_db.lemmas) ?? formLemmas[form?.lemmaId];

      final pos = lemma?.partOfSpeech ?? '';
      byId[unit.id] = InboxEntry(
        unitId: unit.id,
        kind: unit.kind,
        lemmaId: lemma?.id,
        headword: lemma?.word ?? phrase?.phrase ?? form?.form ?? '?',
        gloss: sense?.gloss ?? phrase?.translation ?? '',
        partOfSpeech: pos,
        rank: lemma?.freqGlobal,
        senseCount: senseCounts[lemma?.id] ?? (sense == null ? 0 : 1),
        dataSource:
            sense?.dataSource ??
            phrase?.dataSource ??
            lemma?.dataSource ??
            DataSource.openData,
        createdAt: unit.createdAt,
      );
    }

    return [for (final id in ids) ?byId[id]];
  }

  /// The live counts behind the nav badge.
  ///
  /// One watched query with one conditional aggregate rather than two: the
  /// badge is [InboxCounts.total]'s only consumer in `lib/`, and `fromCatalog`
  /// exists for tests to hold the complement invariant against.
  Stream<InboxCounts> watchCounts() {
    final u = _db.learningUnits;
    final total = u.id.count();
    final fromCatalog = u.id.count(filter: _hasCatalogSource());
    final query = _db.selectOnly(u)
      ..join(_targetJoins())
      ..addColumns([total, fromCatalog])
      ..where(inInbox(u) & _targetIsLive());

    return query.watchSingle().map((row) {
      final all = row.read(total) ?? 0;
      final catalog = row.read(fromCatalog) ?? 0;
      return InboxCounts(total: all, fromCatalog: catalog);
    });
  }

  /// The distinct lemmas behind [unitIds], in the order the ids were given.
  ///
  /// The selection bar's «Учить все значения» hands unit ids over in DISPLAY
  /// order, and that order has to survive into the introduction slots the
  /// same way it does for a plain promotion. Units that resolve to no lemma —
  /// a phrase, a conjugation-form unit (the inner join to `senses` drops it,
  /// though it cannot reach the Инбокс today), a removed target — are
  /// skipped: none of them has senses to take up.
  Future<List<String>> lemmaIdsForUnits(List<String> unitIds) async {
    if (unitIds.isEmpty) return const [];
    final u = _db.learningUnits;
    final query = _db.select(u).join([
      innerJoin(
        _db.senses,
        _db.senses.id.equalsExp(u.senseId) & alive(_db.senses),
      ),
      innerJoin(
        _db.lemmas,
        _db.lemmas.id.equalsExp(_db.senses.lemmaId) & alive(_db.lemmas),
      ),
    ])..where(alive(u) & u.id.isIn(unitIds));

    final byUnit = <String, String>{};
    for (final row in await query.get()) {
      byUnit[row.readTable(u).id] = row.readTable(_db.lemmas).id;
    }

    final seen = <String>{};
    return [
      for (final id in unitIds)
        if (byUnit[id] case final lemmaId? when seen.add(lemmaId)) lemmaId,
    ];
  }

  /// The four left joins every inbox read shares.
  ///
  /// `alive` sits in the ON clause rather than the WHERE, so a removed target
  /// simply fails to join and reads NULL — which is what [_targetIsLive] then
  /// tests. Putting it in the WHERE would instead drop every unit whose OTHER
  /// two target columns are null, i.e. all of them.
  List<Join> _targetJoins() => [
    leftOuterJoin(
      _db.senses,
      _db.senses.id.equalsExp(_db.learningUnits.senseId) & alive(_db.senses),
    ),
    leftOuterJoin(
      _db.lemmas,
      _db.lemmas.id.equalsExp(_db.senses.lemmaId) & alive(_db.lemmas),
    ),
    leftOuterJoin(
      _db.phrases,
      _db.phrases.id.equalsExp(_db.learningUnits.phraseId) & alive(_db.phrases),
    ),
    leftOuterJoin(
      _db.conjugationForms,
      _db.conjugationForms.id.equalsExp(_db.learningUnits.conjugationFormId) &
          alive(_db.conjugationForms),
    ),
  ];

  /// Whatever this unit points at is still there.
  ///
  /// A unit whose sense, lemma, phrase or form has been removed is an ORPHAN:
  /// there is nothing to render and nothing to decide about, so it has no
  /// business in a queue of decisions. Without this the Инбокс shows «?» rows
  /// that cannot be triaged away, because triaging them changes a status
  /// nobody is looking at.
  Expression<bool> _targetIsLive() {
    final u = _db.learningUnits;
    return (u.senseId.isNull() |
            (_db.senses.id.isNotNull() & _db.lemmas.id.isNotNull())) &
        (u.phraseId.isNull() | _db.phrases.id.isNotNull()) &
        (u.conjugationFormId.isNull() | _db.conjugationForms.id.isNotNull());
  }

  Future<Map<String, Lemma>> _lemmasById(Set<String> ids) async {
    if (ids.isEmpty) return const {};
    final rows = await (_db.select(
      _db.lemmas,
    )..where((l) => alive(l) & l.id.isIn(ids))).get();
    return {for (final lemma in rows) lemma.id: lemma};
  }

  /// `lemma_id -> live sense count`, for the «+2 значения» line.
  Future<Map<String, int>> _senseCountByLemma(Set<String> lemmaIds) async {
    if (lemmaIds.isEmpty) return const {};
    final s = _db.senses;
    final count = countAll();
    final query = _db.selectOnly(s)
      ..addColumns([s.lemmaId, count])
      ..where(alive(s) & s.lemmaId.isIn(lemmaIds))
      ..groupBy([s.lemmaId]);
    return {
      for (final row in await query.get())
        row.read(s.lemmaId)!: row.read(count) ?? 0,
    };
  }

  Expression<bool> _sourcePredicate(InboxSource source) => switch (source) {
    InboxSource.all => const Constant(true),
    InboxSource.mine => _hasCatalogSource().not(),
    InboxSource.catalog => _hasCatalogSource(),
  };

  /// «Из каталога»: the level import stamps every unit it creates with a
  /// `catalogLevel` Source, so provenance is a fact about the data rather than
  /// a flag somebody has to remember to set.
  Expression<bool> _hasCatalogSource() => existsQuery(
    _db.selectOnly(_db.sources)
      ..addColumns([_db.sources.id])
      ..where(
        alive(_db.sources) &
            _db.sources.learningUnitId.equalsExp(_db.learningUnits.id) &
            _db.sources.kind.equalsValue(SourceKind.catalogLevel),
      ),
  );

  /// «Глаголы».
  ///
  /// Pipe-delimited membership, not `LIKE '%verb%'`: `partOfSpeech` is free
  /// text and can be multi-valued (`adj|noun`), and a substring test also
  /// matches `adverb`, which is a different part of speech and a different set
  /// of words.
  Expression<bool> _posPredicate(InboxFilter filter) {
    if (!filter.verbsOnly) return const Constant(true);
    final tagged =
        const Constant('|') + _db.lemmas.partOfSpeech + const Constant('|');
    return tagged.like('%|verb|%');
  }
}

/// Which words the Инбокс is showing.
class InboxFilter {
  const InboxFilter({
    this.source = InboxSource.all,
    this.sort = InboxSort.newestFirst,
    this.verbsOnly = false,
  });

  final InboxSource source;
  final InboxSort sort;

  /// The «Глаголы» chip. Orthogonal to [source] — it is a part of speech, not a
  /// provenance — which is why it is not a fourth [InboxSource] value.
  final bool verbsOnly;

  InboxFilter copyWith({
    InboxSource? source,
    InboxSort? sort,
    bool? verbsOnly,
  }) => InboxFilter(
    source: source ?? this.source,
    sort: sort ?? this.sort,
    verbsOnly: verbsOnly ?? this.verbsOnly,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InboxFilter &&
          other.source == source &&
          other.sort == sort &&
          other.verbsOnly == verbsOnly;

  @override
  int get hashCode => Object.hash(source, sort, verbsOnly);
}

/// Where the words came from.
///
/// «Мои» is every word the user picked one at a time — captured or added
/// from the catalog browser — and «Из каталога» is what a level toggle
/// brought in bulk. A unit with both a catalog and a manual source counts as
/// catalog: the toggle put it there first.
enum InboxSource { all, mine, catalog }

/// «новые» / «по частоте» / «старые».
enum InboxSort { newestFirst, byFrequency, oldestFirst }

/// Everything one Инбокс row renders, and nothing else.
class InboxEntry {
  const InboxEntry({
    required this.unitId,
    required this.kind,
    required this.headword,
    required this.gloss,
    required this.partOfSpeech,
    required this.senseCount,
    required this.dataSource,
    required this.createdAt,
    this.lemmaId,
    this.rank,
  });

  final String unitId;
  final UnitKind kind;

  /// Null for a phrase with no head lemma. The row's tap target needs it —
  /// the word card is keyed on the lemma, not the unit.
  final String? lemmaId;

  final String headword;

  /// The RAW gloss. Shortening is `GlossText.display`'s job, in the widget,
  /// because the caps depend on how much room the row has.
  final String gloss;

  final String partOfSpeech;

  /// Subtitle-corpus rank, for the '#N' chip.
  final int? rank;

  /// Senses of this lemma, live. More than one renders «+2 значения» — the
  /// signal that promoting this row promotes ONE meaning, not the word.
  final int senseCount;

  final DataSource dataSource;
  final int createdAt;

  /// Multi-valued (`adj|noun`), so membership rather than equality.
  bool get isVerb => partOfSpeech.split('|').contains('verb');

  /// «+2 значения» — the OTHER senses, which is what the row has room to say.
  int get otherSenseCount => senseCount > 1 ? senseCount - 1 : 0;

  @override
  String toString() => 'InboxEntry($unitId, "$headword")';
}

/// The live Инбокс counts.
class InboxCounts {
  const InboxCounts({required this.total, required this.fromCatalog});

  /// The nav badge. Sage with espresso numerals, never red — the brief permits
  /// a functional notification and forbids a manipulation device.
  final int total;

  final int fromCatalog;

  /// Words picked one at a time: the complement of [fromCatalog].
  int get mine => total - fromCatalog;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InboxCounts &&
          other.total == total &&
          other.fromCatalog == fromCatalog;

  @override
  int get hashCode => Object.hash(total, fromCatalog);

  @override
  String toString() => 'InboxCounts(total: $total, catalog: $fromCatalog)';
}

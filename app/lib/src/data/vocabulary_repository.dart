import 'package:drift/drift.dart';

import '../domain/conjugation/conjugation_paradigm.dart';
import '../domain/text/text_fold.dart';
import '../domain/time/clock.dart';
import 'db/app_database.dart';
import 'db/tables.dart';
import 'queries.dart';

/// Reads for «Словарь» — the user's own collection.
///
/// Deliberately NOT `DictionaryRepository`: in this codebase `dictionary` means
/// the read-only bundle, and having two things called that is how a query
/// against 2920 immutable reference rows ends up where a query against the
/// user's 340 words belongs.
///
/// The organising rule of this file is that **the unit of display is the LEMMA,
/// not the learning unit**. A user thinks «у меня 340 слов»; after the
/// promotion cascade a single verb owns seven units, and listing units would
/// show it seven times and report their collection as half again as large as it
/// is. Every list method here groups, and every one is `limit`ed — nothing
/// calls `.get()` on an unbounded table.
class VocabularyRepository {
  VocabularyRepository(
    this._db, {
    this.clock = const SystemClock(),
    this.dayCutoffHour = 4,
  });

  final AppDatabase _db;

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;

  /// Local hour at which one review day becomes the next, from
  /// `AppSettings.dayCutoffHour`.
  final int dayCutoffHour;

  /// Lapses at which a word is «трудное».
  ///
  /// Below `AppSettings.leechThreshold` (6) on purpose: this is a FILTER the
  /// user chooses to look through, not a suggestion the app makes, so it can
  /// afford to be more inclusive than the thing that interrupts them.
  static const hardLapseThreshold = 4;

  /// Sorts after every real subtitle-corpus rank. See `TriageRepository`.
  static const _unranked = 1000000;

  /// One page of the collection, ONE ROW PER LEMMA.
  ///
  /// [offset] grows on scroll; nothing here ever loads the whole table.
  Future<List<VocabularyEntry>> browse({
    VocabularyFilter filter = VocabularyFilter.all,
    VocabularySort sort = VocabularySort.recent,
    int limit = 50,
    int offset = 0,
  }) => _entries(filter: filter, sort: sort, limit: limit, offset: offset);

  /// The collection, searched from BOTH sides.
  ///
  /// Spanish is matched as a prefix on `word_folded` and Russian as a substring
  /// on `gloss_folded`, mirroring how the bundle searches. Searching by the
  /// Russian translation is not a nicety: the user's mental index of their own
  /// vocabulary is Russian, and «дом» is what they will type when they cannot
  /// remember `casa` — which is precisely the moment they need to find it.
  ///
  /// The gloss side matches ANY sense of the lemma, not only the sense that
  /// became a unit: the word card shows all of them, so all of them are
  /// findable.
  Future<List<VocabularyEntry>> search(
    String query, {
    VocabularyFilter filter = VocabularyFilter.all,
    int limit = 50,
    int offset = 0,
  }) {
    final needle = _likeNeedle(query);
    if (needle.isEmpty) return Future.value(const []);
    return _entries(
      filter: filter,
      sort: VocabularySort.frequency,
      limit: limit,
      offset: offset,
      search: needle,
    );
  }

  /// Every lemma «Выбрать всё» should select: the whole collection under the
  /// CURRENT filter and search, as ids, in display order.
  ///
  /// Ids only and unpaged, deliberately: [browse] pages because rows are
  /// expensive to hydrate, but "all matching words" is the one question
  /// select-all asks, and answering it with the loaded page would make «всё»
  /// silently mean «первые 50». Headless phrases are excluded — they have no
  /// senses to take up.
  ///
  /// Order mirrors the visible list: [sort] when browsing, frequency when
  /// searching (the same rule [search] applies), because these ids become the
  /// introduction-slot order.
  ///
  /// A blank [search] means "no search", NOT "matches nothing": the screen
  /// trims the query before storing it and BROWSES when the result is empty,
  /// so a user who typed only spaces is looking at the whole collection —
  /// and select-all must select what they see. Only a query that survives
  /// the trim but strips to nothing (wildcards) selects nothing, because
  /// that is the one case where the visible list itself is empty.
  Future<List<String>> collectionLemmaIds({
    VocabularyFilter filter = VocabularyFilter.all,
    VocabularySort sort = VocabularySort.recent,
    String? search,
  }) async {
    final u = _db.learningUnits;
    final l = _db.lemmas;

    final query = search?.trim() ?? '';
    String? needle;
    if (query.isNotEmpty) {
      needle = _likeNeedle(query);
      // Mirrors [search]: a query that strips to nothing matches nothing, and
      // «Выбрать всё» over a list showing nothing must select nothing —
      // treating it as "no search" would grab the entire collection instead.
      if (needle.isEmpty) return const [];
    }
    final effectiveSort = needle == null ? sort : VocabularySort.frequency;

    final key = _groupKey();

    final rows = _db.selectOnly(u)
      ..join(_targetJoins())
      ..addColumns([l.id])
      ..where(_inCollection(u) & _whereFor(filter, needle) & l.id.isNotNull())
      ..groupBy([key], having: _havingFor(filter))
      ..orderBy(_sortTerms(effectiveSort));

    return [for (final row in await rows.get()) row.read(l.id)!];
  }

  /// How many words the collection holds, for «СЛОВАРЬ — 340 слов».
  ///
  /// Unfiltered by design: the header states the size of the archive, and a
  /// number that shrank when the user tapped «Глаголы» would be reporting the
  /// lens rather than the library.
  Future<int> wordCount() async {
    final u = _db.learningUnits;
    final key = _groupKey();
    final distinct = key.count(distinct: true);

    final query = _db.selectOnly(u)
      ..join(_targetJoins())
      ..addColumns([distinct])
      ..where(_inCollection(u) & _groupResolved());

    return (await query.getSingle()).read(distinct) ?? 0;
  }

  /// Level code -> how many of its lemmas are actually IN LEARNING: an active
  /// unit that has been asked at least once. Queued-but-never-shown units do
  /// not count — «изучаются X» must not exceed what the user has ever seen.
  Future<Map<String, int>> learnedPerLevel() async {
    final u = _db.learningUnits;
    final s = _db.senses;
    final l = _db.lemmas;
    final distinct = l.id.count(distinct: true);

    final query = _db.selectOnly(u)
      ..join([
        innerJoin(s, s.id.equalsExp(u.senseId) & alive(s)),
        innerJoin(l, l.id.equalsExp(s.lemmaId) & alive(l)),
      ])
      ..addColumns([l.level, distinct])
      ..where(
        inDictionary(u) & u.reps.isBiggerThanValue(0) & l.level.isNotNull(),
      )
      ..groupBy([l.level]);

    return {
      for (final row in await query.get())
        row.read(l.level)!: row.read(distinct) ?? 0,
    };
  }

  /// Level code -> how many of its lemmas sit untriaged in the Инбокс.
  ///
  /// The levels screen's receipt: right after enabling a level this number
  /// is what proves the toggle did something, because «изучаются» honestly
  /// stays 0 until a word has actually been asked.
  Future<Map<String, int>> inboxPerLevel() async {
    final u = _db.learningUnits;
    final s = _db.senses;
    final l = _db.lemmas;
    final distinct = l.id.count(distinct: true);

    final query = _db.selectOnly(u)
      ..join([
        innerJoin(s, s.id.equalsExp(u.senseId) & alive(s)),
        innerJoin(l, l.id.equalsExp(s.lemmaId) & alive(l)),
      ])
      ..addColumns([l.level, distinct])
      ..where(inInbox(u) & l.level.isNotNull())
      ..groupBy([l.level]);

    return {
      for (final row in await query.get())
        row.read(l.level)!: row.read(distinct) ?? 0,
    };
  }

  /// The full record of one lemma, live.
  ///
  /// Six queries, re-run on any write that could touch them. The trigger is a
  /// one-row `SELECT 1` declared to read from those six tables: drift re-emits a
  /// stream query on every update to a table it reads, so this gets exactly the
  /// invalidation semantics of a native `.watch()` without the cross product a
  /// single joined query over senses x forms x examples x sources would
  /// produce (a six-sense verb with a dozen encounters is thousands of rows to
  /// deliver a screenful).
  ///
  /// Emits null when the lemma is gone, rather than throwing: the card can be
  /// open while another tab removes the word, and a race is not a crash.
  Stream<WordCard?> watchWordCard(String lemmaId) => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          _db.lemmas,
          _db.senses,
          _db.exampleSentences,
          _db.conjugationForms,
          _db.learningUnits,
          _db.sources,
        },
      )
      .watch()
      .asyncMap((_) => wordCard(lemmaId));

  /// A single read of [watchWordCard].
  Future<WordCard?> wordCard(String lemmaId) async {
    final lemma = await (_db.select(
      _db.lemmas,
    )..where((l) => alive(l) & l.id.equals(lemmaId))).getSingleOrNull();
    if (lemma == null) return null;

    final senses =
        await (_db.select(_db.senses)
              ..where((s) => alive(s) & s.lemmaId.equals(lemmaId))
              ..orderBy([(s) => OrderingTerm.asc(s.orderIndex)]))
            .get();

    final forms = await (_db.select(
      _db.conjugationForms,
    )..where((f) => alive(f) & f.lemmaId.equals(lemmaId))).get();
    // Paradigm order: tense by the registry's display order, then pronoun order
    // — yo, tú, él, nosotros, vosotros, ellos — inside each tense. Sorted here
    // rather than in SQL because SQL can express neither: `ORDER BY number`
    // puts `pl` before `sg` and `ORDER BY tense` puts `condicional` before
    // `presente`, and both read as bugs on the one screen a learner studies a
    // paradigm on. `ConjugationGrid` then groups the sorted list by walking it
    // once, so this ordering IS the on-screen structure.
    forms.sort((a, b) {
      final byTense = _tenseRank(a).compareTo(_tenseRank(b));
      if (byTense != 0) return byTense;
      final byNumber = _numberRank(a.number).compareTo(_numberRank(b.number));
      if (byNumber != 0) return byNumber;
      return a.person.compareTo(b.person);
    });

    final senseIds = [for (final sense in senses) sense.id];
    final formIds = [for (final form in forms) form.id];

    final examples = <String, List<ExampleSentence>>{};
    if (senseIds.isNotEmpty) {
      final rows =
          await (_db.select(_db.exampleSentences)
                ..where((e) => alive(e) & e.senseId.isIn(senseIds))
                ..orderBy([
                  (e) => OrderingTerm.asc(e.orderIndex),
                  (e) => OrderingTerm.asc(e.id),
                ]))
              .get();
      for (final row in rows) {
        (examples[row.senseId] ??= []).add(row);
      }
    }

    final units =
        await (_db.select(_db.learningUnits)..where((u) {
              final bySense = senseIds.isEmpty
                  ? const Constant(false)
                  : u.senseId.isIn(senseIds);
              final byForm = formIds.isEmpty
                  ? const Constant(false)
                  : u.conjugationFormId.isIn(formIds);
              return alive(u) & (bySense | byForm);
            }))
            .get();

    final unitBySense = {for (final unit in units) ?unit.senseId: unit};
    final unitByForm = {
      for (final unit in units) ?unit.conjugationFormId: unit,
    };

    final unitIds = [for (final unit in units) unit.id];
    final sources = unitIds.isEmpty
        ? const <Source>[]
        : await (_db.select(_db.sources)
                ..where((s) => alive(s) & s.learningUnitId.isIn(unitIds))
                ..orderBy([(s) => OrderingTerm.desc(s.capturedAt)]))
              .get();

    return WordCard(
      lemma: lemma,
      senses: [
        for (final sense in senses)
          SenseCard(
            sense: sense,
            unit: unitBySense[sense.id],
            examples: examples[sense.id] ?? const [],
          ),
      ],
      forms: [
        for (final form in forms)
          FormCard(form: form, unit: unitByForm[form.id]),
      ],
      sources: sources,
    );
  }

  // --- «Я это уже знаю»: the bundle browser's dismiss list ------------------

  /// Bundle lemmas the user has put away, plus the ones they already own.
  ///
  /// One `Set<String>` because the bundle browser needs one answer to «should
  /// this row be here». The exclusion cannot be a join: the bundle and the user
  /// database are two separate SQLite handles with no `ATTACH` between them, so
  /// the browser over-fetches a page and filters in memory against this set,
  /// loaded once when it opens.
  Future<Set<String>> excludedLemmaKeys() async {
    final captured = await capturedLemmaKeys();
    return captured..addAll(await dismissedLemmaKeys());
  }

  /// `language|text|part_of_speech` for every lemma the user actually has.
  ///
  /// Keyed on a LIVE learning unit, not merely on the lemma row existing. A
  /// word the user removed should be offered again — and re-capturing it
  /// revives the unit it had, rather than forking its history — whereas a
  /// lemma whose only trace is a copied reference row is not something they
  /// own.
  Future<Set<String>> capturedLemmaKeys() async {
    final l = _db.lemmas;
    final u = _db.learningUnits;
    final query = _db.selectOnly(u, distinct: true)
      ..join(_targetJoins())
      ..addColumns([l.language, l.word, l.partOfSpeech])
      ..where(alive(u) & l.id.isNotNull());

    return {
      for (final row in await query.get())
        lemmaKeyOf(
          language: row.read(l.language)!,
          text: row.read(l.word)!,
          partOfSpeech: row.read(l.partOfSpeech)!,
        ),
    };
  }

  /// The keys behind «Слова, которые я знаю», newest dismissal first.
  Future<Set<String>> dismissedLemmaKeys() async {
    final rows = await (_db.select(
      _db.dismissedLemmas,
    )..orderBy([(d) => OrderingTerm.desc(d.dismissedAt)])).get();
    return {for (final row in rows) row.lemmaKey};
  }

  /// «Я это уже знаю». Not a delete: the browser hides the word, capture still
  /// finds it, and Settings can put it back.
  Future<void> dismiss({
    required String language,
    required String text,
    required String partOfSpeech,
  }) => _db
      .into(_db.dismissedLemmas)
      .insertOnConflictUpdate(
        DismissedLemmasCompanion.insert(
          lemmaKey: lemmaKeyOf(
            language: language,
            text: text,
            partOfSpeech: partOfSpeech,
          ),
          dismissedAt: clock.nowMs(),
        ),
      );

  Future<void> undismiss({
    required String language,
    required String text,
    required String partOfSpeech,
  }) async {
    final key = lemmaKeyOf(
      language: language,
      text: text,
      partOfSpeech: partOfSpeech,
    );
    await (_db.delete(
      _db.dismissedLemmas,
    )..where((d) => isDismissed(d, key))).go();
  }

  Stream<int> watchDismissedCount() {
    final count = countAll();
    final query = _db.selectOnly(_db.dismissedLemmas)..addColumns([count]);
    return query.watchSingle().map((row) => row.read(count) ?? 0);
  }

  // --- the one grouped query everything above shares ------------------------

  /// `COALESCE(sense.lemma_id, form.lemma_id, phrase.head_lemma_id, phrase_id)`
  /// — the row identity of the collection list.
  ///
  /// The plan called for a `WITH unit_lemma AS (... UNION ALL ...)` CTE. This
  /// is the same relation with one pass over `learning_units` instead of three,
  /// and — the reason it matters more than the speed — it stays inside drift's
  /// typed API, so the soft-delete predicates in `queries.dart` compose into it
  /// instead of being retyped as SQL text in three branches that must agree.
  ///
  /// The final `phrase_id` fallback is what keeps a phrase with no head lemma
  /// as its own row; without it every headless phrase would collapse into a
  /// single group keyed on NULL.
  Expression<String> _groupKey() => coalesce([
    _db.senses.lemmaId,
    _db.conjugationForms.lemmaId,
    _db.phrases.headLemmaId,
    _db.learningUnits.phraseId,
  ]);

  List<Join> _targetJoins() => [
    leftOuterJoin(
      _db.senses,
      _db.senses.id.equalsExp(_db.learningUnits.senseId) & alive(_db.senses),
    ),
    leftOuterJoin(
      _db.conjugationForms,
      _db.conjugationForms.id.equalsExp(_db.learningUnits.conjugationFormId) &
          alive(_db.conjugationForms),
    ),
    leftOuterJoin(
      _db.phrases,
      _db.phrases.id.equalsExp(_db.learningUnits.phraseId) & alive(_db.phrases),
    ),
    leftOuterJoin(
      _db.lemmas,
      _db.lemmas.id.equalsExp(_groupKey()) & alive(_db.lemmas),
    ),
  ];

  /// «Словарь» is active plus suspended. A suspended word is still the user's —
  /// it is paused, not gone — which is why «Отложенные» is a filter over this
  /// list rather than a separate place.
  Expression<bool> _inCollection($LearningUnitsTable u) =>
      inDictionary(u) | isSuspended(u);

  /// The one definition of what each [VocabularySort] means, shared by
  /// [_entries] and [collectionLemmaIds] — «Выбрать всё» must select in
  /// exactly the order the list shows, and two hand-maintained copies of
  /// this switch is how they would come to differ.
  List<OrderingTerm> _sortTerms(VocabularySort sort) {
    final u = _db.learningUnits;
    final l = _db.lemmas;
    final rank = coalesce([l.freqGlobal, const Constant(_unranked)]);
    final lastTouchedAt = u.createdAt.max();
    final maxLapses = u.lapses.max();
    // Ties are the norm, not the exception — a bulk import stamps one
    // createdAt on hundreds of rows — and the GROUP KEY (never null — it
    // falls back to the phrase id) keeps two plans over the same data from
    // disagreeing about their order.
    final byKey = OrderingTerm.asc(_groupKey());
    return switch (sort) {
      // Folded, so «árbol» files under A with «arbol» rather than after Z —
      // SQLite's own collation would put every accented headword at the end.
      VocabularySort.alphabetical => [OrderingTerm.asc(l.wordFolded), byKey],
      VocabularySort.recent => [OrderingTerm.desc(lastTouchedAt), byKey],
      VocabularySort.frequency => [OrderingTerm.asc(rank), byKey],
      VocabularySort.difficulty => [
        OrderingTerm.desc(maxLapses),
        OrderingTerm.desc(lastTouchedAt),
        byKey,
      ],
    };
  }

  Future<List<VocabularyEntry>> _entries({
    required VocabularyFilter filter,
    required VocabularySort sort,
    required int limit,
    required int offset,
    String? search,
  }) async {
    final u = _db.learningUnits;
    final l = _db.lemmas;
    final p = _db.phrases;

    final key = _groupKey();
    final unitCount = countAll();
    final activeCount = u.id.count(filter: inDictionary(u));
    final suspendedCount = u.id.count(filter: isSuspended(u));
    final dueCount = u.id.count(filter: dueBy(u, _dueBoundMs()));
    final maxLapses = u.lapses.max();
    final lastTouchedAt = u.createdAt.max();

    final query = _db.selectOnly(u)
      ..join(_targetJoins())
      ..addColumns([
        key,
        l.id,
        l.word,
        l.partOfSpeech,
        l.gender,
        l.ipa,
        l.frequencyRank,
        l.dataSource,
        p.id,
        p.phrase,
        p.translation,
        unitCount,
        activeCount,
        suspendedCount,
        dueCount,
        maxLapses,
        lastTouchedAt,
      ])
      ..where(_inCollection(u) & _whereFor(filter, search))
      ..groupBy([key], having: _havingFor(filter))
      ..orderBy(_sortTerms(sort))
      ..limit(limit, offset: offset);

    final rows = await query.get();
    final lemmaIds = <String>{for (final row in rows) ?row.read(l.id)};
    final glosses = await _glossesByLemma(lemmaIds);

    return [
      for (final row in rows)
        VocabularyEntry(
          id: row.read(key)!,
          lemmaId: row.read(l.id),
          phraseId: row.read(p.id),
          headword: row.read(l.word) ?? row.read(p.phrase) ?? '?',
          partOfSpeech: row.read(l.partOfSpeech) ?? '',
          gender: row.read(l.gender),
          ipa: row.read(l.ipa),
          frequencyRank: row.read(l.frequencyRank),
          dataSource: row.readWithConverter(l.dataSource) ?? DataSource.user,
          glosses: glosses[row.read(l.id)] ?? [?row.read(p.translation)],
          unitCount: row.read(unitCount) ?? 0,
          activeCount: row.read(activeCount) ?? 0,
          suspendedCount: row.read(suspendedCount) ?? 0,
          dueCount: row.read(dueCount) ?? 0,
          maxLapses: row.read(maxLapses) ?? 0,
          lastTouchedAt: row.read(lastTouchedAt) ?? 0,
        ),
    ];
  }

  /// Every live gloss of one page's lemmas, in sense order.
  ///
  /// A second query rather than a `group_concat`: the row renders the glosses
  /// through `GlossText.display`, which needs them separate, and joining them
  /// with a separator here would mean splitting a string that may legitimately
  /// contain the separator.
  Future<Map<String, List<String>>> _glossesByLemma(Set<String> ids) async {
    if (ids.isEmpty) return const {};

    final rows =
        await (_db.select(_db.senses)
              ..where((s) => alive(s) & s.lemmaId.isIn(ids))
              ..orderBy([(s) => OrderingTerm.asc(s.orderIndex)]))
            .get();

    final out = <String, List<String>>{};
    for (final row in rows) {
      (out[row.lemmaId] ??= []).add(row.gloss);
    }
    return out;
  }

  /// The group resolved to a row something can actually be rendered from.
  ///
  /// The joins carry `alive` in their ON clause, so a unit whose lemma or
  /// phrase has been removed joins to nothing and its id reads NULL. Without
  /// this test those orphans do not merely show as «?» — every one of them
  /// whose target chain went NULL collapses into a SINGLE group keyed on NULL,
  /// and the row identity the whole list is built on stops existing.
  Expression<bool> _groupResolved() =>
      _db.lemmas.id.isNotNull() | _db.phrases.id.isNotNull();

  Expression<bool> _whereFor(VocabularyFilter filter, String? search) {
    var predicate = _groupResolved();

    if (filter == VocabularyFilter.verbs) {
      // Pipe-delimited membership, never `LIKE '%verb%'` — that also matches
      // `adverb`, which is a different part of speech.
      final tagged =
          const Constant('|') + _db.lemmas.partOfSpeech + const Constant('|');
      predicate = predicate & tagged.like('%|verb|%');
    }

    if (search != null) {
      final s2 = _db.senses.createAlias('search_sense');
      final byGloss = existsQuery(
        _db.selectOnly(s2)
          ..addColumns([s2.id])
          ..where(
            alive(s2) &
                s2.lemmaId.equalsExp(_db.lemmas.id) &
                s2.glossFolded.like('%${foldRu(search)}%'),
          ),
      );
      predicate =
          predicate &
          (_db.lemmas.wordFolded.like('${foldEs(search)}%') | byGloss);
    }

    return predicate;
  }

  /// The two filters that are properties of the GROUP, not of a row.
  ///
  /// «Отложенные» and «Трудные» ask about the word — does any of its units sit
  /// paused, has any of them been forgotten four times — so they cannot be
  /// pushed into the WHERE without changing what the counts mean.
  Expression<bool>? _havingFor(VocabularyFilter filter) => switch (filter) {
    VocabularyFilter.all || VocabularyFilter.verbs => null,
    VocabularyFilter.suspended =>
      _db.learningUnits.id
          .count(filter: isSuspended(_db.learningUnits))
          .isBiggerThanValue(0),
    VocabularyFilter.hard =>
      _db.learningUnits.lapses.max().isBiggerOrEqualValue(hardLapseThreshold),
  };

  /// The bound «N к повторению» is counted against.
  ///
  /// Day granularity, from the one definition of a review day in
  /// `domain/time/clock.dart`. A list meta line is not the queue: a learning
  /// card due in eight minutes is due today either way, and reproducing the
  /// queue's two-predicate split here would put a third copy of it in the
  /// codebase.
  int _dueBoundMs() =>
      ReviewDay.today(clock, cutoffHour: dayCutoffHour).endMs - 1;

  static int _numberRank(String number) => number == 'sg' ? 0 : 1;

  /// Where a form's tense sits in the paradigm's display order.
  ///
  /// Unrecognised slots sort LAST rather than first: a newer bundle naming a
  /// tense this build has never heard of should append a section to the word
  /// card, not push `presente` down the screen.
  static int _tenseRank(ConjugationForm form) {
    final tense = ConjugationTense.fromDb(form.mood, form.tense);
    return tense?.index ?? ConjugationTense.values.length;
  }

  /// Strips the LIKE wildcards out of a user query.
  ///
  /// `%` and `_` mean nothing to someone searching for a Spanish word, and left
  /// in they turn a typo into a full-table scan that matches everything.
  static String _likeNeedle(String query) =>
      query.trim().replaceAll('%', '').replaceAll('_', '');
}

/// The chips above «Мои слова».
enum VocabularyFilter { all, verbs, suspended, hard }

/// по алфавиту / недавние / по частоте / по трудности.
enum VocabularySort { alphabetical, recent, frequency, difficulty }

/// One row of «Мои слова»: one lemma, however many units it owns.
class VocabularyEntry {
  const VocabularyEntry({
    required this.id,
    required this.headword,
    required this.partOfSpeech,
    required this.glosses,
    required this.dataSource,
    required this.unitCount,
    required this.activeCount,
    required this.suspendedCount,
    required this.dueCount,
    required this.maxLapses,
    required this.lastTouchedAt,
    this.lemmaId,
    this.phraseId,
    this.gender,
    this.ipa,
    this.frequencyRank,
  });

  /// The grouping key: a lemma id, or a phrase id when the phrase has no head
  /// lemma to hang off.
  final String id;

  /// Null only for a headless phrase — the one row shape that has no word card.
  final String? lemmaId;

  final String? phraseId;

  final String headword;
  final String partOfSpeech;

  /// `m`, `f`, `c` or null.
  final String? gender;

  final String? ipa;
  final int? frequencyRank;

  /// Every sense, raw. Shortening is `GlossText.display`'s job in the widget.
  final List<String> glosses;

  final DataSource dataSource;

  /// Units on this word: 1 for a noun, 7 for a promoted verb. What the «7
  /// единиц» half of the meta line reports.
  final int unitCount;

  final int activeCount;
  final int suspendedCount;

  /// «2 к повторению».
  final int dueCount;

  /// The worst any one unit has done. Drives «Трудные».
  final int maxLapses;

  /// The most recent unit creation, for «недавние».
  final int lastTouchedAt;

  bool get isVerb => partOfSpeech.split('|').contains('verb');

  bool get isDifficult => maxLapses >= VocabularyRepository.hardLapseThreshold;

  @override
  String toString() => 'VocabularyEntry("$headword", $unitCount units)';
}

/// Everything the word card shows about one lemma.
class WordCard {
  const WordCard({
    required this.lemma,
    required this.senses,
    required this.forms,
    required this.sources,
  });

  final Lemma lemma;

  /// ALL senses, in `orderIndex` order, whether or not they are being learned —
  /// the card is the word's full record, and per-sense promotion is the one
  /// place a second meaning can be taken up.
  final List<SenseCard> senses;

  /// The presente grid, `yo` through `ellos`. Empty for anything but a verb.
  final List<FormCard> forms;

  /// Every encounter, across every unit, newest first.
  final List<Source> sources;

  bool get isVerb => lemma.partOfSpeech.split('|').contains('verb');

  int get unitCount =>
      senses.where((s) => s.unit != null).length +
      forms.where((f) => f.unit != null).length;

  /// Whether the CC BY-SA notice applies to anything on this card.
  bool get hasOpenDataContent =>
      lemma.dataSource == DataSource.openData ||
      senses.any((s) => s.sense.dataSource == DataSource.openData);

  @override
  String toString() => 'WordCard("${lemma.word}", $unitCount units)';
}

/// One meaning, with whatever the user decided about it.
class SenseCard {
  const SenseCard({required this.sense, required this.examples, this.unit});

  final Sense sense;

  /// Null when this meaning was never taken up — «не изучается».
  final LearningUnit? unit;

  final List<ExampleSentence> examples;

  /// The user replaced the bundled wording; [Senses.originalGloss] holds what
  /// it was, which is what «вернуть исходное» restores.
  ///
  /// Compared rather than merely null-checked, because reverting keeps
  /// `originalGloss` — a reverted sense reads the dictionary's words again and
  /// must not still be marked «ваш перевод».
  bool get isEdited =>
      sense.originalGloss != null && sense.originalGloss != sense.gloss;
}

/// One inflected form, with its unit if the user has ever practised it.
///
/// The unit is usually null and that is the normal state, not a gap: a verb has
/// 122 forms and units are created lazily, the first time a form is actually
/// drilled. `unit == null` means «never practised», which is exactly what the
/// grid's empty status marker says.
class FormCard {
  const FormCard({required this.form, this.unit});

  final ConjugationForm form;
  final LearningUnit? unit;

  /// `yo`, `tú`, `él/ella`, ... — display order and label in one place.
  String get pronoun => switch ((form.person, form.number)) {
    (1, 'sg') => 'yo',
    (2, 'sg') => 'tú',
    (3, 'sg') => 'él/ella',
    (1, 'pl') => 'nosotros',
    (2, 'pl') => 'vosotros',
    (3, 'pl') => 'ellos/ellas',
    _ => '',
  };
}

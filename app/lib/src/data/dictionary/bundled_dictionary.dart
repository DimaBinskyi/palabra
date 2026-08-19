import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../domain/level/cefr_level.dart';
import '../../domain/text/gloss_text.dart';
import '../../domain/text/text_fold.dart';

/// Owns the lifecycle of the bundled, read-only `dictionary.sqlite`.
///
/// This file is the offline enrichment engine — 9000 es->ru lemmas, 12648
/// senses, 181617 conjugations and 9213 attested examples, built at dev time
/// by `tools/dictionary-pipeline`. It is never written to; captured words are
/// *copied* out of it into the user database (see `CaptureRepository`).
///
/// The asset has to be copied to a real file before SQLite can read it: Flutter
/// assets are packed inside the application package (inside the APK on Android)
/// and have no filesystem path.
class BundledDictionary {
  BundledDictionary._(this.db, this.path);

  final Database db;

  /// Where the bundle actually lives on disk.
  ///
  /// The seed-import isolate needs this: neither `rootBundle` nor
  /// `getApplicationSupportDirectory` exists in a spawned isolate, so the only
  /// way to reopen the bundle there is to carry a path across.
  final String path;

  static const assetPath = 'assets/dictionary/dictionary.sqlite';

  /// Bump when shipping a rebuilt bundle, to force the on-disk copy to refresh.
  ///
  /// This is now the ONLY trigger — the stamp used to carry the asset's byte
  /// length too, which cost a 1.2MB decompress on every cold start to catch a
  /// rebuild that forgot this line. A shape change is caught properly by
  /// [supportedSchemaVersion]; a same-shape content rebuild that forgets both is
  /// a stale copy on developer devices only, which is a `flutter clean` away.
  ///
  /// **3: the full conjugation paradigm.** The table shape did not change — same
  /// eight columns — so [supportedSchemaVersion] stays where it is and only the
  /// content grew, from 2850 presente forms to 58471 across 25 tenses. That is
  /// exactly the case this counter exists for: without the bump the app keeps
  /// the 1.4MB copy it extracted months ago, and the new tenses would be present
  /// in the shipped asset and invisible on every phone that had already run the
  /// app once.
  ///
  /// **4: the CEFR catalog bundle.** ~3× the lemmas, `level`/`freq_global`
  /// columns, topic tables. The shape moved too, so [supportedSchemaVersion]
  /// bumps alongside — this counter still matters because it replaces the
  /// on-disk copy proactively instead of through the open-fail-retry path.
  static const bundleVersion = 4;

  /// The bundle table shape this build knows how to read.
  ///
  /// Separate from [bundleVersion] because they fail differently: a stale
  /// *content* copy is a missing word, a stale *shape* is a crash halfway
  /// through a query. [_openVerified] refuses the second outright.
  static const supportedSchemaVersion = 3;

  Map<String, String>? _meta;

  /// Copies the asset out if needed and opens it read-only.
  static Future<BundledDictionary> open() async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'dictionary.sqlite'));
    final stamp = File(p.join(dir.path, 'dictionary.stamp'));
    final want = '$bundleVersion';

    // Read the stamp BEFORE touching `rootBundle`. Loading the asset
    // decompresses and allocates 1.2MB, and it used to happen unconditionally on
    // every cold start — on the thread that owes the user a first frame — purely
    // to put a byte length in the stamp. The byte length is gone; a rebuild that
    // forgets to bump [bundleVersion] is now caught by the schema assertion
    // below instead, which is the failure that actually costs an afternoon.
    if (!file.existsSync() ||
        !stamp.existsSync() ||
        stamp.readAsStringSync() != want) {
      await _extract(file, stamp, want);
    }

    try {
      return BundledDictionary._(_openVerified(file.path), file.path);
    } catch (_) {
      // The copy is present and stamped current, and still unreadable: a
      // truncated write, a bad sector, a developer copy from another schema.
      // The stamp says "current", so nothing above would ever replace it — and
      // that made this the one failure the app could not survive. Boot has no
      // service graph without the bundle, so every launch showed the failure
      // screen, «Попробовать снова» re-ran a boot that read the same broken
      // bytes, and the only other advice on that screen — reinstall — deletes
      // the user's archive along with it, because there is no server and the
      // phone holds the only copy.
      //
      // The asset inside the app package is the authority and it cannot rot, so
      // replace the copy and try once more. A second failure is a genuinely
      // unreadable asset and is thrown for `BootFailureScreen` to show verbatim.
      await _extract(file, stamp, want);
      return BundledDictionary._(_openVerified(file.path), file.path);
    }
  }

  /// Writes the packaged asset over the on-disk copy and stamps it.
  static Future<void> _extract(File file, File stamp, String version) async {
    final bytes = await rootBundle.load(assetPath);
    await file.writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      flush: true,
    );
    // Stamped last, so a copy interrupted mid-write is retried next launch
    // rather than recorded as complete.
    await stamp.writeAsString(version);
  }

  /// Opens a dictionary file directly, bypassing the asset copy.
  ///
  /// For tests, dev tooling and the seed-import isolate, none of which have an
  /// asset bundle or an application support directory.
  factory BundledDictionary.fromFile(String path) =>
      BundledDictionary._(_openVerified(path), path);

  /// Opens [path] read-only and refuses a bundle this build cannot read.
  ///
  /// Failing loudly here is the point. A bundle whose shape moved on produces
  /// «no such column: gender» from somewhere deep inside a lookup, three screens
  /// away from the cause; this turns that into one sentence naming the fix.
  static Database _openVerified(String path) {
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    String? found;
    try {
      final rows = db.select(
        "SELECT value FROM meta WHERE key = 'schema_version'",
      );
      found = rows.isEmpty ? null : rows.first['value'] as String?;
    } on SqliteException {
      // No `meta` table at all — a bundle old enough to predate the manifest.
      found = null;
    }

    if (found != '$supportedSchemaVersion') {
      db.close();
      throw StateError(
        'dictionary.sqlite is schema v${found ?? '?'}, this build needs '
        'v$supportedSchemaVersion. '
        'Run tools/dictionary-pipeline/build_all.sh.',
      );
    }

    _registerFolds(db);
    return db;
  }

  /// Exposes [foldEs]/[foldRu] to SQL as `fold_es`/`fold_ru`.
  ///
  /// Registering the real Dart functions rather than hand-writing a nested
  /// `replace()` chain is what keeps "accent-insensitive" to ONE definition. A
  /// SQL copy would be a second definition that nothing forces to stay in sync,
  /// and the first symptom of drift is a user being told they are wrong when the
  /// dictionary just matched them leniently.
  ///
  /// Both are `deterministic` so the planner may hoist them out of inner loops.
  static void _registerFolds(Database db) {
    db.createFunction(
      functionName: 'fold_es',
      argumentCount: const AllowedArgumentCount(1),
      deterministic: true,
      function: (args) {
        final value = args[0];
        return value is String ? foldEs(value) : null;
      },
    );
    db.createFunction(
      functionName: 'fold_ru',
      argumentCount: const AllowedArgumentCount(1),
      deterministic: true,
      function: (args) {
        final value = args[0];
        return value is String ? foldRu(value) : null;
      },
    );
  }

  /// Manifest rows: version, language pair, counts, source and licence.
  ///
  /// Cached: `lang`/`gloss_lang` are consulted on every lookup, i.e. on every
  /// keystroke of the capture field, and the table is 26 immutable rows.
  ///
  /// The licence entry is not decoration — the bundle is Wiktionary-derived and
  /// CC BY-SA, so the attribution screen reads it from here.
  Map<String, String> get meta => _meta ??= {
    for (final row in db.select('SELECT key, value FROM meta'))
      row['key'] as String: row['value'] as String,
  };

  /// The language the headwords are in.
  String get lang => meta['lang'] ?? 'es';

  /// The language the glosses are in.
  String get glossLang => meta['gloss_lang'] ?? 'ru';

  /// The headword row for [text], or null. Matching is exact, then
  /// case-insensitive, then accent-folded.
  Row? findLemma(String text, {required String language}) {
    final q = text.trim();
    if (q.isEmpty) return null;

    final exact = db.select(
      'SELECT * FROM lemma WHERE text = ? AND language = ? LIMIT 1',
      [q, language],
    );
    if (exact.isNotEmpty) return exact.first;

    final lower = db.select(
      'SELECT * FROM lemma WHERE lower(text) = ? AND language = ? LIMIT 1',
      [q.toLowerCase(), language],
    );
    if (lower.isNotEmpty) return lower.first;

    // Fallback for input typed without accents ("esta" -> "está"). Only reached
    // after the exact forms miss, so it can never shadow a real headword.
    //
    // This is a 2920-row scan through `fold_es`, which is why it is last. It
    // replaces a lazily-built Dart index of every headword: that map was built
    // on the FIRST accent-miss, i.e. a visible hitch at the exact moment the
    // user is waiting to find out whether their word exists.
    final folded = db.select(
      'SELECT * FROM lemma WHERE fold_es(text) = ? AND language = ? '
      'ORDER BY frequency_rank IS NULL, frequency_rank LIMIT 1',
      [foldEs(q), language],
    );
    return folded.isEmpty ? null : folded.first;
  }

  /// The conjugation row whose inflected form is [form] — `hablo` -> `hablar`.
  ///
  /// Callers must try [findLemma] first: 114 forms in the bundle are also
  /// headwords in their own right (`habla` is both a verb form and a noun), and
  /// the headword reading is the one the user more likely meant.
  /// AMBIGUITY IS NORMAL HERE, and the ORDER BY is what makes the answer
  /// honest rather than arbitrary. Now that the bundle carries 25 tenses, one
  /// surface form routinely fills several slots: `hablamos` is both the present
  /// and the preterite first person plural, `hablaba` is both the first and the
  /// third person imperfect. `LIMIT 1` with no ordering returned whichever row
  /// SQLite happened to reach, so capture could announce «hablamos — это
  /// nosotros, pretérito indefinido» one launch and «presente» the next.
  ///
  /// Present indicative wins, because it is what a learner typing a verb form
  /// overwhelmingly means; everything else falls back to the row id, which is
  /// stable across rebuilds. The remaining ties are genuinely ambiguous in
  /// Spanish and no ordering can resolve them — this only guarantees the app
  /// gives the same answer twice.
  Row? findByForm(String form) {
    final q = form.trim().toLowerCase();
    if (q.isEmpty) return null;
    final rows = db.select(
      'SELECT * FROM conjugation WHERE lower(form) = ? '
      "ORDER BY CASE WHEN mood = 'indicative' AND tense = 'presente' "
      'THEN 0 ELSE 1 END, id LIMIT 1',
      [q],
    );
    return rows.isEmpty ? null : rows.first;
  }

  Row? lemmaById(String id) {
    final rows = db.select('SELECT * FROM lemma WHERE id = ? LIMIT 1', [id]);
    return rows.isEmpty ? null : rows.first;
  }

  ResultSet sensesFor(String lemmaId) => db.select(
    'SELECT * FROM sense WHERE lemma_id = ? ORDER BY order_index',
    [lemmaId],
  );

  /// Every form of one verb — 123 of them for a regular verb, across 25 tenses.
  ///
  /// Ordered by SLOT, not for display. It used to promise pronoun order so «the
  /// UI can render a conjugation table without sorting it itself», and that
  /// promise died with the single-tense bundle: sorting by number and person
  /// alone leaves every tense's first-person singular tied, and SQLite is free
  /// to return them in any order. The meaningful ordering now lives in
  /// `ConjugationTense`, which `VocabularyRepository.wordCard` applies in Dart —
  /// SQL cannot express it, because it would have to know that `presente` comes
  /// before `condicional`. What this ORDER BY still guarantees is DETERMINISM,
  /// which the copy at capture time and the tests both rely on.
  ResultSet conjugationsFor(String lemmaId) => db.select(
    'SELECT * FROM conjugation WHERE lemma_id = ? '
    "ORDER BY mood, tense, CASE number WHEN 'sg' THEN 0 ELSE 1 END, person",
    [lemmaId],
  );

  /// Every example of every sense of [lemmaId], ready to be grouped in Dart.
  ///
  /// One query per word card rather than one per sense: a six-sense verb would
  /// otherwise cost six round trips to render a screen that shows all of them.
  ResultSet examplesForLemma(String lemmaId) => db.select(
    'SELECT * FROM example WHERE lemma_id = ? ORDER BY sense_id, order_index',
    [lemmaId],
  );

  ResultSet examplesFor(String senseId) => db.select(
    'SELECT * FROM example WHERE sense_id = ? ORDER BY order_index',
    [senseId],
  );

  /// The slice of the seed the first-run import copies into the user database.
  ///
  /// `(fromRankExclusive, toRankInclusive]` so a user who took the 500-word
  /// slice and later wants everything asks for `(500, 2920]` and gets exactly
  /// the words they do not have. Verified against the shipped bundle: all 2920
  /// lemmas carry `in_seed = 1` and ranks 1..2920, with no gaps.
  ///
  /// Exactly three queries regardless of slice size. The import runs inside
  /// `computeWithDatabase`, where a per-lemma round trip would turn a 2920-word
  /// import into 8760 statements.
  SeedSlice seedSlice({
    required int fromRankExclusive,
    required int toRankInclusive,
  }) {
    const range = 'in_seed = 1 AND frequency_rank > ? AND frequency_rank <= ?';
    final bounds = [fromRankExclusive, toRankInclusive];

    final senses = <String, List<Row>>{};
    for (final row in db.select(
      'SELECT s.* FROM sense s JOIN lemma l ON l.id = s.lemma_id '
      'WHERE $range ORDER BY s.lemma_id, s.order_index',
      bounds,
    )) {
      (senses[row['lemma_id'] as String] ??= []).add(row);
    }

    final conjugations = <String, List<Row>>{};
    for (final row in db.select(
      'SELECT c.* FROM conjugation c JOIN lemma l ON l.id = c.lemma_id '
      "WHERE $range ORDER BY c.lemma_id, c.mood, c.tense, "
      "CASE c.number WHEN 'sg' THEN 0 ELSE 1 END, c.person",
      bounds,
    )) {
      (conjugations[row['lemma_id'] as String] ??= []).add(row);
    }

    final lemmas = <Row>[];
    for (final row in db.select(
      'SELECT * FROM lemma WHERE $range ORDER BY frequency_rank',
      bounds,
    )) {
      // A lemma the app has no question for is not importable. 122 senses ship
      // with an unusable gloss and each is its lemma's only sense, so importing
      // them would put words in the Inbox that no exercise can ever ask about.
      // Judged with `GlossText.isEmpty`, not `gloss.isEmpty`: one of the 122 is
      // the Wiktionary artifact `[[]]`, and others are bare register labels.
      final usable = senses[row['id'] as String] ?? const <Row>[];
      if (usable.any((s) => !GlossText.isEmpty(s['gloss'] as String))) {
        lemmas.add(row);
      }
    }

    return SeedSlice(
      lemmas: lemmas,
      sensesByLemma: senses,
      conjugationsByLemma: conjugations,
    );
  }

  /// A page of headwords for the bundle browser.
  ///
  /// The caller over-fetches and filters out already-captured lemmas in memory:
  /// the bundle and the user database are two separate SQLite handles with no
  /// ATTACH between them, so the exclusion cannot be a join. See
  /// `VocabularyRepository.excludedLemmaKeys`. [level] and [topicId] are the
  /// v3 catalog filters; null means "no filter", which is bundle-v2
  /// behaviour exactly.
  ResultSet browse({
    int offset = 0,
    int limit = 50,
    BundleBrowseOrder orderBy = BundleBrowseOrder.frequency,
    String? level,
    int? topicId,
  }) {
    final where = <String>[];
    final args = <Object>[];
    if (level != null) {
      where.add('level = ?');
      args.add(level);
    }
    if (topicId != null) {
      where.add('id IN (SELECT lemma_id FROM lemma_topic WHERE topic_id = ?)');
      args.add(topicId);
    }
    final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')} ';
    return db.select(
      'SELECT * FROM lemma ${clause}ORDER BY ${orderBy._sql} LIMIT ? OFFSET ?',
      [...args, limit, offset],
    );
  }

  /// Topic filter rows for the browser: `id`, `label_ru`.
  ResultSet topics() => db.select('SELECT * FROM topic ORDER BY label_ru');

  /// Lemmas per CEFR level, read from the manifest rather than counted, so
  /// the levels screen shows the number the pipeline actually recorded.
  Map<String, int> get levelCounts => {
    for (final level in cefrLevels)
      if (meta['count_level_${level.toLowerCase()}'] != null)
        level: int.parse(meta['count_level_${level.toLowerCase()}']!),
  };

  /// The next headwords the level import should consider, most frequent
  /// first across every level in [cursorByLevel].
  ///
  /// One query: `(level = ? AND freq_global > ?)` OR-ed per level, ordered
  /// by `freq_global` ascending — which is exactly what makes «most frequent
  /// first across all enabled levels» true. A NULL `freq_global` can never
  /// satisfy its cursor comparison, so unranked lemmas are not importable
  /// through the level feed at all (they stay browsable); with the v3
  /// pipeline computing a rank for every lemma this is a guard, not policy.
  /// `id` breaks would-be ties so paging can never skip or repeat a row.
  ResultSet levelLemmas({
    required Map<String, int> cursorByLevel,
    required int limit,
  }) {
    if (cursorByLevel.isEmpty || limit <= 0) {
      return db.select('SELECT * FROM lemma WHERE 0');
    }
    final clauses = <String>[];
    final args = <Object>[];
    for (final entry in cursorByLevel.entries) {
      clauses.add('(level = ? AND freq_global > ?)');
      args
        ..add(entry.key)
        ..add(entry.value);
    }
    return db.select(
      'SELECT * FROM lemma WHERE ${clauses.join(' OR ')} '
      'ORDER BY freq_global, id LIMIT ?',
      [...args, limit],
    );
  }

  /// Reference rows for exactly [lemmas], shaped like [seedSlice].
  ///
  /// The level import picks its own lemma page first (see [levelLemmas]) and
  /// then needs the same bulk reads the seed import gets; returning a
  /// [SeedSlice] keeps `firstUsableSense` — the rule for WHICH sense becomes
  /// the learning unit — defined once. A lemma whose every gloss is unusable
  /// is dropped from `lemmas` exactly as [seedSlice] drops it; it has
  /// already advanced the caller's cursor, which is correct — it is
  /// unimportable forever, not postponed.
  SeedSlice sliceForLemmas(List<Row> lemmas) {
    if (lemmas.isEmpty) {
      return const SeedSlice(
        lemmas: [],
        sensesByLemma: {},
        conjugationsByLemma: {},
      );
    }
    final ids = [for (final lemma in lemmas) lemma['id'] as String];
    final marks = List.filled(ids.length, '?').join(', ');

    final senses = <String, List<Row>>{};
    for (final row in db.select(
      'SELECT * FROM sense WHERE lemma_id IN ($marks) '
      'ORDER BY lemma_id, order_index',
      ids,
    )) {
      (senses[row['lemma_id'] as String] ??= []).add(row);
    }

    final conjugations = <String, List<Row>>{};
    for (final row in db.select(
      'SELECT * FROM conjugation WHERE lemma_id IN ($marks) '
      "ORDER BY lemma_id, mood, tense, CASE number WHEN 'sg' THEN 0 ELSE 1 "
      'END, person',
      ids,
    )) {
      (conjugations[row['lemma_id'] as String] ??= []).add(row);
    }

    final importable = [
      for (final lemma in lemmas)
        if ((senses[lemma['id'] as String] ?? const <Row>[]).any(
          (s) => !GlossText.isEmpty(s['gloss'] as String),
        ))
          lemma,
    ];

    return SeedSlice(
      lemmas: importable,
      sensesByLemma: senses,
      conjugationsByLemma: conjugations,
    );
  }

  /// Headwords starting with [prefix], for the browser's search field.
  ///
  /// An indexed range scan, never `LIKE 'q%'`: SQLite will not use
  /// `idx_lemma_text` for LIKE unless the column is `COLLATE NOCASE` and
  /// `case_sensitive_like` is off, so a per-keystroke LIKE is a full scan of
  /// 2920 rows on the UI thread.
  ///
  /// The accent-folded pass only runs when the indexed one came up short, for
  /// the same reason [findLemma] orders its attempts that way — "cafe" must find
  /// "café", but not at the cost of scanning the table on every keystroke that
  /// did not need it.
  ResultSet searchLemmas(String prefix, {int limit = 50}) {
    final q = prefix.trim();
    if (q.isEmpty) return db.select('SELECT * FROM lemma WHERE 0');

    const order = 'ORDER BY frequency_rank IS NULL, frequency_rank LIMIT ?';
    final upper = _prefixUpperBound(q);
    final exact = upper == null
        ? db.select('SELECT * FROM lemma WHERE text >= ? $order', [q, limit])
        : db.select('SELECT * FROM lemma WHERE text >= ? AND text < ? $order', [
            q,
            upper,
            limit,
          ]);
    if (exact.length >= limit) return exact;

    final folded = foldEs(q);
    final foldedUpper = _prefixUpperBound(folded);
    return foldedUpper == null
        ? exact
        : db.select(
            'SELECT * FROM lemma WHERE fold_es(text) >= ? AND fold_es(text) < ? '
            '$order',
            [folded, foldedUpper, limit],
          );
  }

  /// Senses whose Russian gloss contains [ruQuery], most frequent lemma first.
  ///
  /// Returns *candidates*, not answers: ranking a reverse hit means splitting a
  /// gloss into its translation variants, which is `GlossText`'s job in the
  /// domain layer. `LocalDictionaryProvider.reverseLookup` does that and applies
  /// the user-visible limit; [limit] here only bounds how much crosses into
  /// Dart, and ordering by frequency means the cut falls on the words a learner
  /// is least likely to have meant.
  ///
  /// `fold_ru` on the column side is doing real work: SQLite's own `lower()` is
  /// ASCII-only, so 129 of the 5272 glosses — the proper nouns, «Мадрид»,
  /// «Испания» — would be permanently unfindable without it.
  ///
  /// The default [limit] clears the widest realistic query: measured against the
  /// shipped bundle, «во» matches 591 senses and every three-letter prefix stays
  /// under 220. Only a one-letter query truncates, and truncating that to the
  /// 600 most frequent lemmas is the right answer to a question with none.
  ResultSet searchGlosses(String ruQuery, {int limit = 600}) {
    final needle = foldRu(ruQuery.trim());
    if (needle.isEmpty) return db.select('SELECT * FROM sense WHERE 0');

    return db.select(
      'SELECT s.gloss AS gloss, s.order_index AS order_index, '
      'l.text AS text, l.part_of_speech AS part_of_speech, '
      'l.gender AS gender, l.ipa AS ipa, l.frequency_rank AS frequency_rank '
      'FROM sense s JOIN lemma l ON l.id = s.lemma_id '
      'WHERE instr(fold_ru(s.gloss), ?) > 0 '
      'ORDER BY l.frequency_rank IS NULL, l.frequency_rank LIMIT ?',
      [needle, limit],
    );
  }

  /// The [n] most frequent headwords in the bundle.
  ResultSet topByFrequency(int n) => db.select(
    'SELECT * FROM lemma WHERE frequency_rank IS NOT NULL '
    'ORDER BY frequency_rank LIMIT ?',
    [n],
  );

  void dispose() => db.close();

  /// Lowercases and strips Spanish accents.
  ///
  /// Delegates to [foldEs] — the single definition of folding in the app. Kept
  /// as a name here because callers of the dictionary already reach for it, not
  /// because it is a second implementation.
  static String foldAccents(String s) => foldEs(s);

  /// The smallest string strictly greater than every string starting with
  /// [prefix], so `text >= prefix AND text < bound` is an exact prefix match.
  ///
  /// Null when no such bound exists (empty prefix, or one ending at the top of
  /// the code space) — the caller then drops the upper bound rather than
  /// silently matching nothing.
  static String? _prefixUpperBound(String prefix) {
    if (prefix.isEmpty) return null;
    final runes = prefix.runes.toList();
    var last = runes.removeLast() + 1;
    if (last > 0x10FFFF) return null;
    // Never land inside the surrogate range: `String.fromCharCodes` cannot
    // encode a lone surrogate, and the result would not be a valid comparison
    // key even if it could.
    if (last >= 0xD800 && last <= 0xDFFF) last = 0xE000;
    return String.fromCharCodes([...runes, last]);
  }
}

/// How [BundledDictionary.browse] orders its page.
///
/// An enum rather than the raw `orderBy` string the design sketched: an ORDER BY
/// clause arriving from UI code is a typo away from a runtime SQL error on a
/// screen, and there are exactly two orders this browser will ever offer.
enum BundleBrowseOrder {
  /// Most frequent in the A1–A2 textbooks first — the useful default.
  frequency('frequency_rank IS NULL, frequency_rank'),

  /// Dictionary order, for looking something specific up.
  alphabetical('text');

  const BundleBrowseOrder(this._sql);

  final String _sql;
}

/// One bulk read of the seed, grouped by lemma.
///
/// Raw [Row]s rather than domain objects: the importer copies these straight
/// into the user database and never renders them, so mapping 2920 lemmas
/// through `LemmaEnrichment` would allocate an intermediate model nothing looks
/// at — inside an isolate whose whole job is to be fast.
class SeedSlice {
  const SeedSlice({
    required this.lemmas,
    required this.sensesByLemma,
    required this.conjugationsByLemma,
  });

  /// Importable lemmas, most frequent first. Lemmas whose every sense gloss is
  /// unusable have already been dropped.
  final List<Row> lemmas;

  /// Every sense of each lemma, in `order_index` order — including the unusable
  /// ones, which still belong on the word's reference card even though they
  /// cannot become a learning unit.
  final Map<String, List<Row>> sensesByLemma;

  /// Presente forms of each verb, `yo` through `ellos`.
  final Map<String, List<Row>> conjugationsByLemma;

  /// The sense a learning unit should be built on: the first with a usable
  /// gloss, which is not always the first overall.
  Row? firstUsableSense(String lemmaId) {
    for (final sense in sensesByLemma[lemmaId] ?? const <Row>[]) {
      if (!GlossText.isEmpty(sense['gloss'] as String)) return sense;
    }
    return null;
  }
}

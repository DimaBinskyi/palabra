# Data model

> Status: **design** (2026-06-26, revised 2026-08-13). This is MVP step #1 — the foundation
> everything rests on.
> Target: Flutter + **Drift** (SQLite) local-first store. No sync at MVP, but the schema is
> built so a sync layer can be added later without a rewrite.
> See [`PROJECT_BRIEF.md`](PROJECT_BRIEF.md) §3 for the product rationale and
> [`DECISIONS.md`](DECISIONS.md) for the platform/FSRS/sync decisions this implements.
> The 2026-08-13 revision folds in the free/bundled architecture
> ([spec](superpowers/specs/2026-07-10-free-bundled-architecture-design.md) §9): reference data
> now comes from a **bundled dictionary**, not a runtime LLM.

---

## Core idea

You learn **meanings, not words**. `hacer` = "to do" and `hacer` = "about the weather" are two
different things to learn, with independent progress. The model separates the *reference data*
(a lemma and all its senses, cheap to store in full) from the *learnable things* (`LearningUnit`,
what actually enters FSRS) and the *provenance* (`Source`, where it came from — the emotional
return).

```
Lemma ──1:N──> Sense ──┐
  │                    │
  └──1:N──> ConjugationForm ──┐
                              ├──(polymorphic)──> LearningUnit ──1:N──> Source
Phrase ───────────────────────┘                       │
                                                       └──1:N──> ReviewLog
```

A `LearningUnit` points at exactly one of: a `Sense`, a `Phrase`, or a `ConjugationForm`.
Only units enter FSRS; lemmas/senses that the user never picks just sit in the reference card.

---

## Conventions (apply to every table)

- **Primary key:** `id` = UUID (text), generated client-side. Not autoincrement — so a future
  sync layer can merge across devices without ID collisions.
- **Timestamps:** `created_at`, `updated_at` (UTC, ms epoch). `updated_at` enables last-write-wins later.
- **Soft delete:** `deleted_at` (nullable). Rows are hidden, not physically removed — sync-friendly.
- **Language:** every reference row carries a language code (`es`, ...) — the learned language is
  a parameter, never hardcoded (brief §6 i18n principle).
- Local media is referenced by **relative file path**, never stored as a blob in the DB.

---

## Entities

### Lemma — dictionary entry (reference data)
The full dictionary entry. Copied from the **bundled `dictionary.sqlite`** on capture (see
"Bundled ↔ user database" below); hand-entered by the user only when the bundle has no match.

| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| text | text | e.g. `hacer` |
| language | text | e.g. `es` |
| part_of_speech | text | `verb`, `noun`, ... — **free text, possibly multi-valued** (`adj\|noun`) |
| gender | text? | for nouns: masc / fem / common; null otherwise |
| ipa | text? | optional pronunciation |
| frequency_rank | int? | corpus frequency, 1 = most frequent |
| data_source | enum | `open-data` \| `ai-filled` \| `user` |
| created_at / updated_at / deleted_at | | |

Unique on `(language, text, part_of_speech)` to dedupe — re-capturing a word must find this
row rather than fork it.

> **Two deviations, settled during implementation (2026-08-13):**
> 1. `part_of_speech` is **not** an enum. The bundle inherits Wiktionary's tagging, which is
>    open-ended and multi-valued (`adj|noun`, 83 lemmas). A closed enum would mean discarding
>    real data.
> 2. `frequency_rank` lives **here**, not on Sense as originally written below. The pipeline
>    computes frequency per lemma from the A1/A2 textbooks; no per-sense frequency data exists
>    to fill a Sense-level column with.

### Sense — one meaning of a lemma
| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| lemma_id | uuid → Lemma | |
| gloss | text | short translation in the user's translation language, e.g. "to do/make" |
| definition | text? | longer explanation |
| ~~frequency_rank~~ | — | moved to Lemma — see the note there |
| register | enum? | neutral / formal / colloquial / vulgar / regional |
| order_index | int | display order within the lemma |
| data_source | enum | `open-data` \| `ai-filled` \| `user` — provenance (see below) |
| created_at / updated_at / deleted_at | | |

**`data_source`** tracks where a gloss came from, which matters for both licensing and trust:
`open-data` = Wiktionary-derived (CC BY-SA, must be attributed in-app), `ai-filled` = written by
a dev-time LLM gap-fill pass, `user` = the user typed it themselves. It travels with the row when
a sense is copied out of the bundle into the user DB.

`ExampleSentence` (id, sense_id, text, translation, source_kind) is a child of Sense — kept
separate so a sense can have several examples.

### Phrase — multi-word expression
A learnable expression that isn't a single lemma's sense, e.g. `echar de menos`.

| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| text | text | `echar de menos` |
| language | text | |
| translation | text | "to miss (someone)" |
| head_lemma_id | uuid? → Lemma | optional link to a head word |
| note | text? | |
| data_source | enum | `open-data` \| `ai-filled` \| `user` — same meaning as on Sense |
| created_at / updated_at / deleted_at | | |

### ConjugationForm — a single inflected verb form
Generated **algorithmically** (Spanish conjugation rules + a curated irregular/stem-change table)
at dev time and shipped in the bundle — deterministic, no LLM. Forms are auto-promoted into
learnable units when the verb is added (decision 2026-06-26).

| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| lemma_id | uuid → Lemma | the verb |
| form | text | `hablo`, `hablamos` |
| tense | enum | presente, pretérito, imperfecto, futuro, ... |
| mood | enum | indicative, subjunctive, imperative |
| person | enum | 1 / 2 / 3 |
| number | enum | singular / plural |
| is_irregular | bool | |
| created_at / updated_at / deleted_at | | |

> MVP scope: generate `presente` indicative only (brief V1); the schema already supports the rest.

### LearningUnit — the thing that enters FSRS (polymorphic)
The heart of the model. Exactly one target FK is non-null, selected by `kind`.

| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| kind | enum | `sense` \| `phrase` \| `conjugation_form` |
| sense_id | uuid? → Sense | non-null iff kind = sense |
| phrase_id | uuid? → Phrase | non-null iff kind = phrase |
| conjugation_form_id | uuid? → ConjugationForm | non-null iff kind = conjugation_form |
| status | enum | `inbox` \| `active` \| `suspended` (see lifecycle) |
| **FSRS state** | | |
| fsrs_stability | real | S |
| fsrs_difficulty | real | D |
| fsrs_state | enum | new / learning / review / relearning |
| reps | int | total successful reviews |
| lapses | int | times forgotten |
| last_reviewed_at | int? | ms epoch |
| due_at | int? | ms epoch — when it next surfaces in Daily Review |
| created_at / updated_at / deleted_at | | |

A DB `CHECK` enforces that exactly the FK matching `kind` is set. A partial unique index on the
active target prevents creating two units for the same sense/phrase/form.

### Source — provenance & emotional return (many per unit)
Why the product feels different. One unit can have several sources (you met the word more than once).

| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| learning_unit_id | uuid → LearningUnit | |
| kind | enum | manual / lesson / photo / conversation / chat / topic |
| captured_at | int | ms epoch |
| latitude / longitude | real? | geolocation (optional) |
| place_name | text? | "Valencia" |
| context_phrase | text? | "La luz era deslumbrante" |
| audio_path | text? | relative path to local recording |
| audio_clip_start_ms / audio_clip_end_ms | int? | the "4 seconds of that moment" |
| photo_path | text? | relative path to local photo |
| mood_emoji | text? | |
| note | text? | |
| created_at / updated_at / deleted_at | | |

### ReviewLog — every review event (feeds FSRS)
Append-only history; needed for FSRS and later per-user parameter optimization.

| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| learning_unit_id | uuid → LearningUnit | |
| reviewed_at | int | ms epoch |
| grade | enum | again / hard / good / easy |
| prev_stability / new_stability | real | |
| prev_difficulty / new_difficulty | real | |
| elapsed_days / scheduled_days | real | |
| duration_ms | int? | how long the answer took — feeds the fast/slow grade split |
| exercise_type | enum | which exercise was shown: `mc_recognition` \| `mc_production` \| `typed_production` \| `cloze` \| `listening` \| `conjugation_drill` |
| is_correct | bool | raw outcome, before it is mapped to a grade |

`grade` is **derived**, not self-rated (decision 2026-07-10): correct+fast → Good, correct but
slow / hinted / 2nd attempt → Hard, incorrect → Again. Storing `exercise_type` and `is_correct`
alongside the derived grade keeps the raw signal, so the derivation thresholds can be retuned
later against real history without having thrown the evidence away.

### Settings — user preferences (single-row table, user DB only)
| Field | Type | Notes |
|-------|------|-------|
| id | uuid | single row |
| review_mode | enum | `mix` (default) \| a specific `exercise_type` |
| updated_at | int | ms epoch |

> Target retention (the FSRS tuning knob) and daily limits belong here too, once they exist.
> Not MVP.

---

## Bundled ↔ user database (copy-on-capture)

There are **two** SQLite databases, and only one of them is ever written to.

| DB | Access | Holds |
|----|--------|-------|
| `app/assets/dictionary/dictionary.sqlite` | **read-only**, shipped in the app bundle | reference subset: `lemma`, `sense`, `conjugation` (+ `example`, `phrase` when added), `meta` |
| user DB (Drift) | read-write | everything above **plus** `LearningUnit`, `Source`, `ReviewLog`, `Settings` |

The bundle is a **lookup source, not the live store**. When a word is actually captured, the
matching `Lemma` / `Sense` / `ExampleSentence` / `ConjugationForm` rows are **copied** into the
user DB (fresh UUIDs, `data_source` preserved), and the `LearningUnit` points at the *copy*.

Why copy rather than reference across DBs:

- All FKs stay inside one database — the `Lemma → Sense → LearningUnit → Source` model is unchanged.
- User data is self-contained, so a future sync layer has one coherent thing to sync.
- A newer dictionary bundle can be shipped without migrating or breaking user rows.

Cost of the copy: a word the user edits will drift from the bundle version, and re-capturing the
same lemma must find the existing local copy rather than duplicating it — dedupe on
`(language, text, part_of_speech)`, as the Lemma section notes.

Lookups go through one interface so a future paid provider can slot in without touching callers:

```dart
abstract class EnrichmentProvider {
  Future<LemmaEnrichment?> lookup(String word, {required String lang, required String glossLang});
}
```

`LocalDictionaryProvider` (reads the bundle) is the only implementation being built. A miss is
not an error — the user just types their own translation (`data_source = 'user'`).

---

## Inbox → Dictionary lifecycle

`LearningUnit.status` models the two zones from the brief:

1. **`inbox`** — just captured, not yet in SRS rotation. `due_at` is null; never surfaces in
   Daily Review. The user triages here (confirm/correct translation, pick the right sense,
   add forms).
2. **`active`** — promoted to the Dictionary; FSRS schedules it; appears in Daily Review when due.
3. **`suspended`** — user paused it; kept but not scheduled.

MVP capture flow (typing): type a word → **offline lookup in the bundled dictionary** copies a
Lemma + all its Senses (+ frequency) into the user DB → the sense the user meant becomes a
`LearningUnit(kind: sense, status: inbox)` with one `Source` (kind: manual) → triage promotes it
to `active`. Other senses sit in the lemma card, unused. On a dictionary miss the user types the
translation themselves; nothing calls the network.

> **First launch** additionally loads `app/assets/dictionary/seed_inbox.tsv` (2920 textbook words) as
> Inbox candidates — `status = inbox`, never straight into SRS, so the deck is not flooded.

> **PDF / text import is in MVP** (see DECISIONS.md): upload a PDF → extract text → lemmatize →
> filter-known → review candidates → add to Inbox. This adds a small set of "import candidate"
> tables feeding the same Lemma/Sense/Unit core — it does not change the core. Audio recording
> capture (with transcription) stays in V2 and reuses this same pipeline.

---

## FSRS integration

- Each `LearningUnit` carries its own FSRS memory state (S, D, due, state) — units are scheduled
  independently, exactly as the brief requires.
- Reviews call FSRS with the unit's current state + the grade, write back the new state, and
  append a `ReviewLog` row.
- Use a Dart `fsrs` package or port the reference scheduler. Default parameters at MVP; per-user
  optimization (using `ReviewLog` history) is a later step, not MVP.

## Sync-readiness (without building sync)

We build **no** sync now, but these choices keep the door open: client-side UUID PKs,
`updated_at` on every row, soft deletes via `deleted_at`. That's enough for a later
last-write-wins or CRDT-style merge. Nothing else sync-related is implemented.

---

## Drift implementation

**Built 2026-08-13.** This model is now real code, not a sketch:
[`app/lib/src/data/db/tables.dart`](../app/lib/src/data/db/tables.dart) (schema) and
[`app/lib/src/data/capture_repository.dart`](../app/lib/src/data/capture_repository.dart)
(copy-on-capture). The code is the source of truth for column names; this document explains
the *why*.

One naming quirk worth knowing: the Dart getter for the `text` column is called `word`
(`Lemmas`), `sentence` (`ExampleSentences`) and `phrase` (`Phrases`), because a getter named
`text` shadows drift's own `text()` column builder. `.named('text')` keeps the SQL column name
as designed.

### Sketch of the polymorphic core (kept for readability)

```dart
// learning_units table — the polymorphic core
class LearningUnits extends Table {
  TextColumn get id => text()();                       // uuid
  TextColumn get kind => textEnum<UnitKind>()();        // sense | phrase | conjugationForm
  TextColumn get senseId => text().nullable().references(Senses, #id)();
  TextColumn get phraseId => text().nullable().references(Phrases, #id)();
  TextColumn get conjugationFormId =>
      text().nullable().references(ConjugationForms, #id)();
  TextColumn get status => textEnum<UnitStatus>()();    // inbox | active | suspended

  RealColumn get fsrsStability => real().withDefault(const Constant(0))();
  RealColumn get fsrsDifficulty => real().withDefault(const Constant(0))();
  TextColumn get fsrsState => textEnum<FsrsState>()();
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  IntColumn get lastReviewedAt => integer().nullable()();
  IntColumn get dueAt => integer().nullable()();

  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    // exactly the FK matching `kind` is set
    "CHECK ((kind='sense') = (sense_id IS NOT NULL))",
    "CHECK ((kind='phrase') = (phrase_id IS NOT NULL))",
    "CHECK ((kind='conjugationForm') = (conjugation_form_id IS NOT NULL))",
  ];
}
```

---

## Open questions for this model

1. **One unit ↔ one sense, always?** Could a user want a unit that bundles a sense with a
   specific example sentence as the prompt? (Lean: keep 1:1; the prompt picks an example at review.)
2. ~~**Frequency source** — which corpus drives `frequency_rank` for Spanish?~~ **RESOLVED**
   (2026-07-10): corpus frequency from the owner's *Nuevo español en marcha* A1/A2 textbooks,
   computed at dev time by the dictionary pipeline. A broader corpus (e.g. OpenSubtitles) can
   re-rank a later bundle version.
3. ~~Conjugation explosion — auto-create units or user-pick?~~ **RESOLVED: auto-create**
   (2026-06-26). MVP bounds generation to `presente` (6 forms/verb); add a cap/toggle before
   enabling more tenses so the deck doesn't flood.
4. **Examples** — store on Sense only, or also per LearningUnit? (Lean: Sense-level, shared.)

# Data model

> Status: **implemented — schema v3** (designed 2026-06-26, revised 2026-08-13, brought in
> line with the shipped code 2026-08-14, v3 on 2026-08-17 for the full conjugation paradigm).
> Target: Flutter + **Drift** (SQLite) local-first store. No sync at MVP, but the schema is
> built so a sync layer can be added later without a rewrite.
> See [`PROJECT_BRIEF.md`](PROJECT_BRIEF.md) §3 for the product rationale and
> [`DECISIONS.md`](DECISIONS.md) for the platform/FSRS/sync decisions this implements.
> The 2026-08-13 revision folds in the free/bundled architecture
> ([spec](superpowers/specs/2026-07-10-free-bundled-architecture-design.md) §9): reference data
> now comes from a **bundled dictionary**, not a runtime LLM.
>
> **[`app/lib/src/data/db/tables.dart`](../app/lib/src/data/db/tables.dart) is the source of
> truth for column names and types.** This document explains *why* each column exists. Where
> the two ever disagree, the code is right and this file is stale — every table below was
> re-checked against it on 2026-08-14, and the conjugation and settings tables again on
> 2026-08-17.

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
| text | text | e.g. `hacer` — the Dart getter is `word`; see the naming quirk below |
| **text_folded** | text | **v2.** `text` through `foldEs`: lowercased, accents stripped, `ñ` preserved |
| language | text | e.g. `es` |
| part_of_speech | text | `verb`, `noun`, ... — **free text, possibly multi-valued** (`adj\|noun`) |
| gender | text? | for nouns: masc / fem / common; null otherwise. **Filled in bundle v2** (1695 lemmas) |
| ipa | text? | optional pronunciation (1438 lemmas in the bundle) |
| frequency_rank | int? | retired A1/A2-textbook rank, 1 = most frequent; kept as data (copy/capture plumbing) but drives no sort, label or distractor — see `freq_global` below |
| data_source | enum | `open-data` \| `ai-filled` \| `user` |
| created_at / updated_at / deleted_at | | |

Unique on `(language, text, part_of_speech)` to dedupe — re-capturing a word must find this
row rather than fork it.

> **Why `text_folded` is a stored column and not an expression** (schema v2, Dart getter
> `wordFolded`, indexed as `idx_lemmas_folded`): SQLite's `lower()` is ASCII-only. It cannot
> turn `Está` into `esta`, so a search built on SQL folding would silently miss every accented
> headword — and the words a learner mistypes are exactly the accented ones. It is written on
> insert and re-derived in Dart by the v1→v2 migration; nothing ever edits it by hand.

> **Two deviations, settled during implementation (2026-08-13):**
> 1. `part_of_speech` is **not** an enum. The bundle inherits Wiktionary's tagging, which is
>    open-ended and multi-valued (`adj|noun`, 83 lemmas). A closed enum would mean discarding
>    real data.
> 2. `frequency_rank` lives **here**, not on Sense as originally written below. The pipeline
>    computes frequency per lemma from the A1/A2 textbooks; no per-sense frequency data exists
>    to fill a Sense-level column with.

> **Bundle schema v3** (2026-08-19, `tools/dictionary-pipeline/build_sqlite.py`; shipped the
> same day, atomically with the app's `bundleVersion` bump to **4** and the
> `supportedSchemaVersion` gate bump to **3** — see `DECISIONS.md` 2026-08-19) adds two more
> columns, both set on **every** lemma, old and new:
>
> | Field | Type | Notes |
> |-------|------|-------|
> | **level** | text | CEFR level, `A1`..`C2`. `NOT NULL` — AI-assigned (`ai_levels.tsv`), calibrated against frequency anchors; the build aborts if any lemma lacks one |
> | **freq_global** | int | Rank in the OpenSubtitles-derived Hermit Dave *FrequencyWords* corpus, 1 = most frequent, computed for every lemma including the frozen 2 920. Drives every sort, tiebreak, rank label and distractor window in the app; `frequency_rank` stays textbook-only, retired, and renders nowhere |
>
> **Append-only, not append-and-reorder.** The 2 920 lemmas already committed (`in_seed = 1`)
> keep their ids, `frequency_rank` and ranking byte-identical — the same lemma-id gate that
> has protected every rebuild since 2026-07-10, now made append-aware. New lemmas from
> `inventory.py` append after `lem_02920` with `in_seed = 0` and `frequency_rank NULL` (there
> is no textbook rank for a word the textbooks never had), ordered among themselves by
> `freq_global`, and are free to reorder between rebuilds — only their position *after* the
> frozen prefix is fixed.

### Sense — one meaning of a lemma
| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| lemma_id | uuid → Lemma | |
| gloss | text | short translation in the user's translation language, e.g. "to do/make" |
| **gloss_folded** | text | **v2.** `gloss` through `foldRu`: lowercased, `ё` folded to `е` |
| **original_gloss** | text? | **v2.** What the bundle shipped, kept when the user edits `gloss`. Null = untouched |
| definition | text? | longer explanation |
| ~~frequency_rank~~ | — | moved to Lemma — see the note there |
| register | text? | free text, not an enum: neutral / formal / colloquial / vulgar / regional |
| order_index | int | display order within the lemma |
| data_source | enum | `open-data` \| `ai-filled` \| `user` — provenance (see below) |
| created_at / updated_at / deleted_at | | |

> **`gloss_folded`** exists for the same reason as `text_folded`, on the Russian side:
> `lower('Счёт')` is `Счёт` in SQLite, so without it a search matches nothing a user types in
> lower case. Indexed as `idx_senses_folded`; search is a dual fold over
> `lemmas.text_folded OR senses.gloss_folded`.
>
> **`original_gloss` is not redundant.** Editing a translation is *normal* — the user's own
> wording is the one that recalls the word — but the dictionary reading is what attribution
> and any future re-import need, and once overwritten it exists nowhere else on earth.

**`data_source`** tracks where a gloss came from, which matters for both licensing and trust:
`open-data` = Wiktionary-derived (CC BY-SA, must be attributed in-app), `ai-filled` = written by
a dev-time LLM gap-fill pass, `user` = the user typed it themselves. It travels with the row when
a sense is copied out of the bundle into the user DB.

> **Spelling note that will bite whoever writes raw SQL.** Enum columns are drift `textEnum`s,
> so the **user DB stores the Dart enum name**: `openData`, `aiFilled`, `user` — while the
> **bundle** stores the hyphenated `open-data` / `ai-filled` and the provider maps between
> them. The same applies everywhere else: `kind` is `conjugationForm` (the `CHECK`s spell it
> that way), `exercise_type` is `mcRecognition`, and so on. The hyphenated forms in this
> document are the human names for these values, not the bytes on disk.

### ExampleSentence — a sentence the sense was used in
A child of **Sense**, not of Lemma: which meaning a sentence illustrates is the entire point of
a sense-level model. Bundle v2 ships 512 of them (494 senses / 360 lemmas, 498 translated).

| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| sense_id | uuid → Sense | |
| text | text | Dart getter `sentence` — see the naming quirk below |
| translation | text? | |
| **blank_start** | int? | **v2.** Character offset of the target word, **inclusive** |
| **blank_end** | int? | **v2.** Character offset one past the target word, **exclusive** |
| **attribution** | text? | **v2.** The CC BY-SA citation, carried verbatim |
| **order_index** | int | **v2.** Which example a cloze picks when a sense has several |
| data_source | enum | `open-data` \| `ai-filled` \| `user` |
| created_at / updated_at / deleted_at | | |

> **Why the blank is a span and not a pre-rendered string.** The graded answer in a cloze is
> the **surface form that appears in the sentence** (`hago`, not `hacer`), so the sentence and
> the answer have to stay joined; a stored `«Yo ___ la cena»` throws away the very token being
> graded. A span also lets the blank render as a fixed-width `_____` regardless of the
> answer's length — answer length is a free hint, and because the FSRS grade here is *derived*
> from correctness and speed rather than self-rated, a free hint does not merely flatter the
> user, it corrupts the scheduler's input.
>
> Null offsets are normal: 352 of the 512 bundled examples carry a blank. The other 160 still
> read fine on the word card, they just cannot become a cloze.

### Phrase — multi-word expression
A learnable expression that isn't a single lemma's sense, e.g. `echar de menos`.

> **Shipped but unwritten, as of 2026-08-14.** The table, the `UnitKind.phrase` branch and the
> review paths that handle a phrase unit all exist and are tested, but **no code creates a
> `Phrase` row**: the bundle has no phrase table (no open source filled one) and there is no
> capture UI for a multi-word expression yet. Keeping the branch alive costs almost nothing
> and means adding phrase capture later is a screen, not a migration plus a review-engine
> change.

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

### Topic / lemma_topic — controlled-vocabulary tags (bundle schema v3, bundle-only)

A lemma may carry 0–3 topic tags from a closed, 25-slug vocabulary
(`tools/dictionary-pipeline/topics.tsv`) — `comida`, `casa`, `familia`, … `abstracto` —
assigned by the same AI-batch process as `level` (`ai_tags.tsv`). Bundle-only reference data,
normalised as a join table rather than a denormalised column on Lemma: no app table mirrors
it yet, the same "shipped but unwritten" status as `Phrase`.

| Table | Field | Type | Notes |
|-------|-------|------|-------|
| `topic` | id | int | |
| `topic` | slug | text | unique, e.g. `comida` |
| `topic` | label_ru | text | e.g. «Еда и напитки» |
| `lemma_topic` | lemma_id | text → lemma.id | |
| `lemma_topic` | topic_id | int → topic.id | |

`(lemma_id, topic_id)` is the primary key — a lemma cannot double-tag the same topic.

> **New `meta` keys, schema v3:** `count_level_a1`..`count_level_c2` (must equal a live
> `COUNT(*) FROM lemma WHERE level = ...` — one of `build_all.sh`'s data gates), `topics`
> (row count of the `topic` table, 25), `freq_corpus`
> (`hermitdave-frequencywords-es-2018 (OpenSubtitles)`), `empty_senses_filled` (how many of
> the 121 empty-gloss senses `ai_sense_fill.tsv` repaired), `examples_ai` (how many
> examples `ai_examples.py` added on top of the ru-Wiktionary harvest, folded into the
> existing `examples` total) and `seed_lemmas` — the frozen textbook prefix's own count
> (2920), now that `lemmas` counts the whole catalog (9000) and no longer means the same
> thing it used to.

### ConjugationForm — a single inflected verb form
Generated **algorithmically** (Spanish conjugation rules + curated irregular tables) at dev time
and shipped in the bundle — deterministic, no LLM. The bundle carries **181617 forms across 1479
verbs** (bundle v3; v2 shipped 58471 across 477): all 25 tenses, 123 of them for a regular verb.

| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| lemma_id | uuid → Lemma | the verb |
| form | text | `hablo`, `hablamos` |
| tense | text | `presente`, `preterito_indefinido`, … — free text, matching the bundle's encoding. NOT unique on its own: `presente` and `futuro` each name a tense in two moods |
| mood | text | `indicative` \| `subjunctive` \| `imperative` \| `impersonal` |
| person | int | 1 / 2 / 3, or **0** for an impersonal form, which belongs to no person |
| number | text | `sg` / `pl`, or **empty** for an impersonal form |
| is_irregular | bool | **Per FORM, not per verb.** `tengo` is flagged and `tenemos` is not. Computed by generating each slot twice — once with the curated tables, once with only the regular endings and the sound-preserving spelling rules — and comparing. Sound-preserving spelling is NOT irregularity: `busqué` is unflagged, because a learner is taught `buscar` as a regular verb |
| created_at / updated_at / deleted_at | | |

> The `(mood, tense)` strings are an **interface**, not labels: `conjugate.py` owns what a slot
> is, and the app's `ConjugationTense` registry (`domain/conjugation/`) is the one place that
> knows what those strings mean, what to call them and where they belong on a screen. That split
> is what lets the generator add a tense without a schema migration; a test checks the registry
> against the shipped bundle in **both** directions so a rename fails in CI instead of silently
> hiding forms off the word card.

> **Units are created LAZILY, when a form is first practised** (decided 2026-08-17, superseding
> "at capture" (2026-06-26) and "at promotion" (2026-08-14) in turn).
>
> Capture copies the reference rows and stops there. Promotion creates nothing. A form gets a
> `LearningUnit` the first time the standalone conjugation mode asks it, through
> `CaptureRepository.ensureUnitForForm` — directly `active`, never `inbox`, because practising a
> form IS the decision. `ReviewQueue.conjugationSlots` selects the forms and
> `ReviewSessionController._conjugationUnitIds` is the one place that creates them, bounded by the
> session size: twenty forms drilled makes twenty units, never the 123 a verb owns.
>
> The reason each timing fell is arithmetic, and the same arithmetic each time. At capture, the
> full seed would have put 2799 sense rows plus every form row in the Inbox. At promotion, one
> verb cost six cards — tolerable at six forms per verb, and 123 once the paradigm was complete.
> Lazily, the deck holds only the forms the user chose to drill.
>
> `AppSettings.auto_conjugation_on_promote` is therefore dead as of v3, and so is the per-verb
> switch that used to sit on the word card. The column stays — dropping one rewrites the table —
> and nothing reads it.
>
> Two migrations touch these rows. v1→v2 hard-deletes the conjugation units the capture-time path
> wrote to the Inbox (hard rather than soft, because `deleted_at` does not exempt a row from the
> partial unique index). v2→v3 backfills the 24 tenses the presente-only bundle lacked onto
> already-captured verbs, matching on `(mood, tense, person, number)` and **inserting only what
> is missing** — existing rows keep their ids, so every unit hanging off one keeps its FSRS
> history.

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
| fsrs_stability | real | S. `NOT NULL DEFAULT 0`; **0.0 is the "not yet computed" sentinel** |
| fsrs_difficulty | real | D. Same sentinel |
| fsrs_state | enum | `fresh` \| `learning` \| `review` \| `relearning` (`fresh` = FSRS's "new"; `new` is a Dart keyword) |
| **fsrs_step** | int? | **v2.** Index into the learning/relearning step ladder; null outside those states. **NOT DERIVABLE** |
| reps | int | Scheduled reviews only — see below. **Not** "successful reviews" |
| lapses | int | Times a unit **already in `review`** was graded Again |
| **leech_flagged_at_lapses** | int? | **v2.** Non-null ⇒ flagged as a leech; the value is `lapses` at flagging. **NOT DERIVABLE** |
| last_reviewed_at | int? | ms epoch |
| due_at | int? | ms epoch — two readings, see below |
| created_at / updated_at / deleted_at | | |

Three DB `CHECK`s enforce that exactly the FK matching `kind` is set and the other two are not.

**The partial unique indexes this document has specified since the first draft are now
actually implemented** (schema v2): `idx_units_sense`, `idx_units_phrase`,
`idx_units_conjugation_form`, each `UNIQUE ... WHERE <fk> IS NOT NULL`. Without them a second
capture of the same word forks its FSRS history in two and neither copy is right. Two further
partial indexes serve the queue — `idx_units_status_due (status, due_at)` and
`idx_units_fresh (status, fsrs_state, due_at)`, both `WHERE deleted_at IS NULL`, matching the
shape of every predicate the queue actually issues.

> **`reps` counts scheduled reviews, Again included** — precisely
> `COUNT(review_logs WHERE new_stability IS NOT NULL)` for the unit. Deliberately not the
> count of all logs: an in-session re-exposure after a wrong answer writes a log with
> `new_stability = NULL` and does not call FSRS, so counting it would inflate `reps` for
> exactly the words the user is failing. And deliberately not "successful reviews", as this
> document originally said — FSRS counts every scheduling event, not the good ones.
>
> **`lapses` counts only `review → Again`.** Failing a card that is still in `learning` means
> it was never learned, not that it was forgotten; counting those would flag half the deck as
> leeches in week one.
>
> **`fsrs_step` and `leech_flagged_at_lapses` are marked NOT DERIVABLE for a reason.** Step 0
> and step 1 schedule one minute and ten minutes apart, and a `Good` on the *last* step is
> what graduates a unit to `review` — reconstructing that from `ReviewLogs` would mean
> replaying the entire history at every app start. And storing the lapse count at flagging,
> rather than a bare boolean, is what makes the anti-nag refractory possible: after the user
> dismisses a leech suggestion the unit is only raised again once it has lapsed four *more*
> times. A boolean could only ask once, or ask every single time.
>
> **`due_at` has two readings, by `fsrs_state`.** For `learning`/`relearning` it is an exact
> instant and minutes matter. For `review` it is snapped back to the day cutoff. For `fresh`
> it is a **queue position, not a schedule** — nothing has been learned yet, so the
> introduction scheduler may rewrite it freely, and undoing a promotion frees its day
> automatically.
>
> **`0.0` as the null sentinel for S and D is safe, not lossy:** FSRS clamps stability to
> ≥ 0.001 and difficulty to [1, 10], so neither can ever legitimately be zero. That is what
> lets the columns stay `NOT NULL DEFAULT 0` — as they already shipped in v1 — while the
> domain type `FsrsMemory` keeps the nullable "not yet computed" state the algorithm needs.

### Source — provenance & emotional return (many per unit)
Why the product feels different. One unit can have several sources (you met the word more than once).

| Field | Type | Notes |
|-------|------|-------|
| id | uuid | |
| learning_unit_id | uuid → LearningUnit | |
| kind | enum | manual / lesson / photo / conversation / chat / topic / pdfImport / catalogLevel |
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

`kind` is `manual` \| `lesson` \| `photo` \| `conversation` \| `chat` \| `topic` \|
`pdfImport` \| `catalogLevel`. `pdfImport` is retained although PDF import was cut — removing an
enum value would be a migration for nothing, and a future importer wants it back.
`ExerciseType.listening` survives for the same reason and is, unlike `pdfImport`, actually
reachable. **`catalogLevel` (v4)** marks a unit the CEFR level feed introduced rather than the
Inbox; `note` carries the level code verbatim (`level_import_service.dart`), and the word card
formats it through `wordCardSourceCatalog` rather than showing the bare code.

> **Honest scope note.** As shipped, only `captured_at`, `context_phrase` (the «где / от кого»
> line), `kind` and `note` are ever written. `latitude`/`longitude`, `audio_path` and its two
> clip offsets, `photo_path` and `place_name` exist in the schema and **nothing fills them**:
> media capture, geolocation and audio recording are not built (see `DECISIONS.md`
> 2026-08-14 §12). The columns stay because the model is right and adding them later is a
> migration; the consequence is that the brief's "contextual return" is currently a line of
> text where the design called for the speaker's voice.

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
| duration_ms | int? | how long the answer took, **stored raw** (clamped only for grading) |
| exercise_type | enum | which exercise was shown: `mcRecognition` \| `mcProduction` \| `typedProduction` \| `cloze` \| `listening` \| `conjugationDrill` |
| is_correct | bool | raw outcome, before it is mapped to a grade |
| created_at / updated_at / deleted_at | | from the shared convention; logs are never edited or deleted |

`grade` is **derived**, not self-rated (decision 2026-07-10): correct+fast → Good, correct but
slow / hinted / 2nd attempt → Hard, incorrect → Again. Storing `exercise_type` and `is_correct`
alongside the derived grade keeps the raw signal, so the derivation thresholds can be retuned
later against real history without having thrown the evidence away.

> **`new_stability IS NULL` means "this exposure did not schedule anything".** A card answered
> a second time in the same session writes a log — the event happened and the evidence is
> worth keeping — but does not call FSRS, because calling it twice in one session corrupts
> `elapsed_days` and inflates stability for a word the user just failed. That null is also the
> definition of `reps` (see above).
>
> **A sub-350 ms answer writes no row at all.** No human reads four Russian glosses that fast,
> so it is a mis-tap, not data; the card is requeued and nothing is recorded.
>
> `ReviewLogs` is the only record from which FSRS parameters could ever be re-optimised for
> this user, which is why every write goes through `ReviewRepository.recordAnswer` in **one
> transaction** (unit UPDATE + log INSERT, both or neither) and why no other class may call
> the scheduler.

### AppSettings — user preferences (single-row table, user DB only)
| Field | Type | Notes |
|-------|------|-------|
| id | uuid | single row |
| review_exercise_type | enum? | null = **mix mode**, the default; otherwise drill one type |
| **onboarding_seen** | bool | **v2**, renamed from `seed_imported` — it never meant the seed was imported (a user who chose «Пока ничего» also has it set) |
| **seed_imported_rank** | int | **v2.** Highest `frequency_rank` already imported, 0 = nothing. Lets a later import top up instead of duplicating |
| **daily_new_unit_limit** | int | **v2**, default **10**. Caps *introductions* per review day |
| **daily_review_limit** | int | **v2**, default **40**. Caps review-state units per session |
| **day_cutoff_hour** | int | **v2**, default **4**. Local hour where one review day becomes the next |
| **leech_threshold** | int | **v2**, default **6** lapses |
| **desired_retention** | real | **v2**, default **0.9**. Stored, deliberately not exposed in Settings |
| ~~auto_conjugation_on_promote~~ | bool | **v2**, **dead since v3.** Gated the promotion cascade; there is no cascade. Kept because dropping a column rewrites the table, and nothing reads it |
| **conjugation_tenses** | text | **v3.** Comma-separated `ConjugationTense` names for the conjugation mode. **Empty means «never chosen»** and resolves to `ConjugationDrillFilter.defaults()` at read time — deliberately not pre-filled, so a later release changing which tenses count as core reaches every user who never opened the picker |
| **conjugation_irregular_only** | bool | **v3.** Restrict the conjugation drill to forms that deviate from the pattern |
| **last_export_at** | int? | **v2.** ms epoch, null = never. Shown next to the export button |
| **enabled_levels** | text | **v4.** Comma-separated CEFR codes (`A1,B1`) feeding the level import's introduction queue. Empty is the default and the state every pre-v4 user migrates into: nothing flows until a level is enabled, which is the decision that replaces Inbox triage for catalog words |
| created_at / updated_at / deleted_at | | |

> **Supersedes the old note that daily limits and target retention were "not MVP".** They
> shipped, and they are **two independent knobs on purpose**. `daily_new_unit_limit` throttles
> introductions at promotion time, which is what stops bulk-promoting 500 words from putting
> 500 cards on one morning. `daily_review_limit` caps a session, oldest-due-first, which is
> what stops three weeks away from producing «412 просрочено». Merging them into one "session
> size" number would make the honest confirm-sheet arithmetic («по 10 в день — последнее
> 3 октября») impossible to compute. A maximum session is ~50 cards.
>
> `desired_retention` has a column but no UI: it is a real tuning knob with a real effect on
> workload and it is also the one setting a user can quietly wreck their schedule with.
> Keeping the column means exposing it later is a UI decision, not a migration.

### DismissedLemmas — «я это уже знаю» in the bundle browser
| Field | Type | Notes |
|-------|------|-------|
| lemma_key | text | **primary key**: `language\|text\|part_of_speech`, the bundle's own dedupe key |
| dismissed_at | int | ms epoch |

The one table that deliberately breaks the conventions above: no UUID, no `updated_at`, no
soft delete. The row being dismissed lives in the **read-only bundle** and was never copied
into the user DB, so there is nothing to point a foreign key at. Dismissing is not deleting —
the browser hides the word, capture still finds it, and Settings can clear the whole list.

---

## Bundled ↔ user database (copy-on-capture)

There are **two** SQLite databases, and only one of them is ever written to.

| DB | Access | Holds |
|----|--------|-------|
| `app/assets/dictionary/dictionary.sqlite` | **read-only**, shipped in the app bundle | reference subset: `lemma`, `sense`, `conjugation`, `example`, `meta` |
| user DB (Drift) | read-write | everything above **plus** `LearningUnit`, `Source`, `ReviewLog`, `AppSettings`, `DismissedLemmas`, `LevelImportCursors` |

> **v4 additions to the user DB**, alongside the bundle-side `level`/`freq_global` columns
> above: the copied `Lemmas` table gained its own **`level`** (nullable — null for a user's own
> capture the bundle never heard of) and **`freqGlobal`** columns, next to rather than replacing
> `frequencyRank`; `AppSettings` gained **`enabledLevels`**; `Source.kind` gained
> **`catalogLevel`**; and a new single-purpose table, **`LevelImportCursors`**
> (`level` text primary key, `importedFreqGlobal` int, default 0), tracks how far the level
> import has read into each enabled level's `freq_global` ordering — one row per level, so a
> later top-up never re-introduces a word it already queued.

The shipped bundle is **v4** (`BundledDictionary.bundleVersion = 4`, 29,868,032 bytes — 6.6MB
gzipped, which is what ships over the wire): 9000 lemmas — 2920 of them the frozen textbook
prefix (`seed_lemmas`), the rest the CEFR catalog addition — · 12648 senses (121 with an empty
gloss, repaired by `ai_sense_fill.tsv`) · **181617 conjugation forms across 1479 verbs**, 25
tenses and 122 forms for a regular verb · 9213 example sentences (8994 with a blank) · gender on
4842 lemmas · IPA on 2163 · 6421 open-data and 2579 ai-filled. The conjugation table is ~14.5MB
of the ~28.5MB.

`meta.schema_version` moved to **3** with this bump. The v2→v3 conjugation-paradigm rebuild grew
the table's CONTENTS only and left `BundledDictionary.supportedSchemaVersion` alone; this one adds
`level`/`freq_global` columns and the `topic`/`lemma_topic` tables, which changed the SHAPE, so
`supportedSchemaVersion` bumped to 3 alongside `bundleVersion`'s bump to 4 — without that gate a
phone on the old shape would crash on the first query touching a column that was not there,
instead of getting the one-sentence refusal `_openVerified` throws. There is no `phrase` table in the bundle: the
user DB has one, but no open source filled it. **Read every one of these numbers from
`meta`, never from a plan document** — several planning figures were wrong and were corrected
by measurement.

> **The two databases are separate handles with no `ATTACH`**, so no query can join across
> them. That is why the bundle browser excludes already-captured words *in memory*:
> `VocabularyRepository.excludedLemmaKeys()` returns a `Set<String>` of
> `language|text|part_of_speech`, loaded once when the browser opens and kept current
> afterwards, and the bundle query over-fetches so pagination stays correct.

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
3. **`suspended`** — user paused it; kept but not scheduled. FSRS history intact.

**Promotion is the one moment three things happen at once** (`PromotionService`): the unit
becomes `active`, an *introduction slot* is reserved for it, and — for a verb — its six
presente units come into existence. It writes nothing to `ReviewLogs`: promotion is not a
review, and a log with no grade in it would corrupt the only history FSRS parameters could
ever be re-optimised from.

The introduction slot is what keeps a bulk promotion from landing on one morning.
`IntroductionScheduler` derives a fresh unit's `due_at` from a live `COUNT(*)` of units still
queued — `dayOffset = (queued + i) ~/ daily_new_unit_limit` — so it needs no table of its own,
two promotions minutes apart never collide, and undoing a promotion frees its day
automatically. **The conjugation cascade consumes those slots too**: the reservation is made
once for the true total, which is why promoting the 500-word slice is 1186 units and not 496.
The review queue then enforces the same budget a second time, per day, because a skipped day
would otherwise pile fresh units up.

MVP capture flow (typing): type a word → **offline lookup in the bundled dictionary** copies a
Lemma + all its Senses (+ frequency) into the user DB → the sense the user meant becomes a
`LearningUnit(kind: sense, status: inbox)` with one `Source` (kind: manual) → triage promotes it
to `active`. Other senses sit in the lemma card, unused. On a dictionary miss the user types the
translation themselves; nothing calls the network.

> **First launch asks, and imports from the BUNDLE** (corrected 2026-08-14; this document used
> to promise that `app/assets/dictionary/seed_inbox.tsv` was loaded). Three choices: «500 самых
> частых» (default) · «Все 2920» · «Пока ничего». The import reads
> `in_seed = 1 AND frequency_rank BETWEEN ?` out of the bundle, creates **exactly one Inbox
> unit per lemma** (`status = inbox`, `due_at` null — never straight into SRS) and copies the
> other senses and any presente forms as reference rows only.
>
> Measured against the shipped bundle: ranks 1–500 yield **496** importable lemmas and the
> full range yields **2799**, because a lemma whose every sense gloss is empty is skipped —
> 121 senses ship empty and each is its lemma's only sense. Silently importing a word the app
> cannot ask about would train FSRS on a card that can only ever be graded Again.
>
> **`seed_inbox.tsv` is no longer a shipped asset.** All 2920 bundle lemmas carry `in_seed = 1`
> with ranks 1–2920, so the TSV was a strict duplicate — and lossier, because its gloss column
> is a `;`-join: `ir` reads «идти; ехать» there, where the bundle holds three distinct senses.
> The file remains in the repo as a pipeline artifact. See `DECISIONS.md` 2026-08-14 §5.
>
> `seed_imported_rank` records how far the import got, so «добавить ещё» tops up (ranks
> 501–2920) instead of duplicating.

> **PDF / text import was CUT** (2026-08-14, reversing the 2026-06-26 scope decision). The
> "import candidate" tables this document used to promise were never built and are not in the
> schema; `SourceKind.pdfImport` survives as an unused enum value. Reasons — an ODbL lemma-form
> index colliding with the bundle's CC BY-SA, `pdfrx` pulling `http`/`url_launcher` into a
> zero-network app, and the fact that the bundle was built from the very textbooks the feature
> would import — are in `DECISIONS.md` 2026-08-14 §7. Audio-recording capture with
> transcription stays in V2 and is not built either.

> **Dismissal vs removal.** Two different things, kept apart on purpose. *Dismissing* a word
> in the **bundle browser** («я это уже знаю») writes a `DismissedLemmas` row and touches no
> unit — nothing was ever captured. *Removing* a captured word («Убрать») sets `deleted_at` on
> the **LearningUnit alone and leaves `status` untouched**, which is what lets «Вернуть» put it
> back exactly where it was instead of dropping it into the Inbox; its `Source` rows and all
> the reference rows behind it stay live, because they are shared and another unit may point
> at them. Every read in every repository filters `deleted_at IS NULL`, and
> `soft_delete_test.dart` is table-driven over all of them precisely because "remember to
> filter" works right up until it doesn't, once.

---

## FSRS integration

- Each `LearningUnit` carries its own FSRS memory state (S, D, step, due, state) — units are
  scheduled independently, exactly as the brief requires.
- **The algorithm is VENDORED**, not a dependency: `app/lib/src/domain/srs/fsrs/` holds a
  marked copy of `fsrs` 2.0.1 with five patches that bring it in line with **py-fsrs 6.3.2**,
  under MIT with the notice shipped in-app. `PalabraScheduler` is the only file that may
  import it, and `ReviewRepository.recordAnswer` is the only caller of `PalabraScheduler`. See
  `DECISIONS.md` 2026-08-14 §2 and `fsrs/VENDORED.md`.
- **State mapping.** Our `fresh` is FSRS's "new": it enters the algorithm as
  `State.learning` with `step = 0` and a null stability/difficulty, which is exactly the
  first-review branch. Coming back, `learning`/`review`/`relearning` map one-to-one.
- **Null S/D are persisted as the `0.0` sentinel** (see the LearningUnit notes). Nothing else
  in the row is nullable-by-convention.
- **Two due predicates on the single `due_at` column**, and they must agree between
  `PalabraScheduler.isDue` and the queue SQL — the SQL takes its bounds from the scheduler
  rather than reimplementing the comparison:
  - `learning` / `relearning` → due by **exact instant**, with 20 minutes of learn-ahead so a
    10-minute step can still come back inside a 3–8 minute session;
  - `fresh` / `review` → due by **day**, i.e. `due_at <= end of the current review day`, where
    the day ends at `day_cutoff_hour` (04:00) local.
  - When FSRS returns a card in `review`, the stored `due_at` is **snapped back** to that day
    boundary. Without the snap a card reviewed at 09:00 and scheduled "+2 days" is due at
    09:00 two days later, an 08:00 studier sees it a day late, and the drift compounds forever.
- **Intervals.** At the default `desired_retention = 0.9`, FSRS's own interval formula makes
  the next interval in days ≈ `round(stability)` — a useful sanity check when reading a row by
  hand, not a formula the code applies. The code always asks the scheduler.
- Default parameters at MVP; per-user optimization from `ReviewLog` history is a later step,
  and keeping every log (including the ones with `new_stability = NULL`) is what keeps that
  door open.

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

### Schema versioning — v1 → v2 (2026-08-14)

`schemaVersion` is **2**. v2 is the first migration this project has ever had, and it was
written before any build left the machine, because it is the one thing that cannot be added
retroactively: with no sync and no server, a botched migration is unrecoverable data loss for
the only copy of the archive in existence. The owner was already dogfooding with real
captures, so v2 was written properly rather than by deleting the database.

What v2 adds, all of it listed above with its rationale: `lemmas.text_folded`,
`senses.gloss_folded`, `senses.original_gloss`, the four `example_sentences` columns,
`learning_units.fsrs_step` and `leech_flagged_at_lapses`, nine `app_settings` columns (one of
them a **rename** of `seed_imported` → `onboarding_seen`, not a drop-and-add — the value is
the same boolean and dropping it would re-show the first-run screen to everyone already past
it), the `dismissed_lemmas` table, and eight indexes.

Order inside the migration is load-bearing and `migration_test.dart` asserts it: schema first,
then the folded backfill **in Dart** (SQLite's `lower()` cannot fold `Está`), then the deletion
of the legacy Inbox conjugation units, then the example backfill, and the indexes **last** —
the three unique indexes on the polymorphic target cannot be created while the duplicate rows
the old capture path left behind are still in the table. The whole thing runs inside one
transaction with `PRAGMA foreign_key_check` at the end, so a violation rolls back rather than
committing damage.

The example backfill lives here rather than in a service: a new bundle only ever arrives with
a new app version, and a new app version always carries a migration. That is why there is no
`bundleDataVersion` column and no sync service to keep in step with it.

Two practical notes for whoever writes v3. Migration steps are expressed as **literal DDL**,
not `Migrator.addColumn(liveTable, liveColumn)`: a step has to keep describing the version it
produced forever, while a live table object describes whatever the current version happens to
be. And the v2 index list is pinned **by name**, so that adding an index in v3 does not make
the v1→v2 step try to create it twice.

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
  TextColumn get fsrsState =>
      textEnum<FsrsState>().withDefault(const Constant('fresh'))();
  IntColumn get fsrsStep => integer().nullable()();               // v2
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  IntColumn get leechFlaggedAtLapses => integer().nullable()();   // v2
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

1. ~~**One unit ↔ one sense, always?**~~ **RESOLVED as leaned** (2026-08-14): units stay 1:1
   with a sense, and the *exercise* picks an example at review time via
   `ExampleSentence.order_index`. Binding a unit to one sentence would have made the same
   word unreviewable the day its only example was edited.
2. ~~**Frequency source** — which corpus drives `frequency_rank` for Spanish?~~ **RESOLVED**
   (2026-07-10): corpus frequency from the owner's *Nuevo español en marcha* A1/A2 textbooks,
   computed at dev time by the dictionary pipeline. A broader corpus (e.g. OpenSubtitles) can
   re-rank a later bundle version.
3. ~~Conjugation explosion — auto-create units or user-pick?~~ **RESOLVED: LAZY**
   (2026-08-17), superseding «auto-create» (2026-06-26) and «at promotion» (2026-08-14). The
   bundle now carries the full paradigm — 25 tenses, 123 forms for a regular verb — and at that
   size every earlier answer floods the deck: a single promoted verb would have become a hundred
   cards. So **no form gets a `LearningUnit` until it is actually practised**, in the standalone
   conjugation mode, through `CaptureRepository.ensureUnitForForm`. The cap this entry asked for
   is not needed, because nothing is created to cap: promotion creates one unit per meaning and
   `ReviewQueue` filters conjugation units out of every ordinary session
   (`queries.dart isMeaningUnit`). Reference rows are still copied at capture — the word card
   needs the paradigm the moment the word exists — and reference data is cheap where a card is
   not.
4. ~~**Examples** — store on Sense only, or also per LearningUnit?~~ **RESOLVED: Sense-level,
   shared** (2026-08-14), ordered by `ExampleSentence.order_index`, which is also what decides
   which sentence a cloze uses. Per-unit examples would duplicate the same sentence across the
   seven units of one verb and leave seven copies to edit.

Nothing in this model is open any more. The two questions that remain are not modelling
questions and are recorded at the top of [`DECISIONS.md`](DECISIONS.md): the licence of the
app's own source, and the unconfigured Android toolchain.

# Palabra

> **Status:** Concept v0.3 (May 2026, Valencia) + **bundled dictionary built** (July 2026).
> No app code yet — the repository holds product & strategy documentation, the dev-time
> dictionary pipeline, and the generated `dictionary.sqlite` bundle.

**Palabra** is a mobile app for learning foreign-language vocabulary, built for
**adults who already live inside the target-language environment** (expats, immigrants,
digital nomads, exchange students, partners of native speakers). First learning language:
**Spanish**. First market: **Spain**.

It captures words from the user's real life (conversation recording, photo, voice, typing),
stores each word as a **memory episode** (the speaker's voice, place, context), and actively
brings them back through spaced repetition (SRS).

**Positioning in one line:** _"Not a course. A quiet archive of the words you live with."_

**Product formula:** the capture convenience of notes + the active return of a system.

---

## Repository map

| Path | What |
|------|------|
| [`docs/PROJECT_BRIEF.md`](docs/PROJECT_BRIEF.md) | Full product & strategy brief — **canonical**, English. |
| [`docs/brief-source-ru.md`](docs/brief-source-ru.md) | Original source brief (Russian), kept verbatim for reference. |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | Living decision log — how things changed since the brief. |
| [`docs/DATA_MODEL.md`](docs/DATA_MODEL.md) | Data model design (MVP step #1). |
| [`docs/superpowers/specs/`](docs/superpowers/specs/) | Design specs (free/bundled architecture, review subsystem). |
| [`tools/dictionary-pipeline/`](tools/dictionary-pipeline/) | Dev-time pipeline that builds the bundle. Never ships. |
| [`assets/dictionary/`](assets/dictionary/) | The shipped artifacts: `dictionary.sqlite` + `seed_inbox.tsv`. |

---

## Where we are now

- Concept is **fully specified**: positioning, hard principles, data model, 7 usage modes,
  tech-stack decisions, roadmap (V1–V5), languages, business model, design system.
- Platform committed: **Flutter**. Architecture committed: **free, fully bundled, no servers**.
- **Dictionary bundle built** (2026-07-10): 2920 lemmas / 5272 es→ru senses / 2850 presente
  conjugation forms, plus a 2920-word starter Inbox seed. Data side done.
- **No app code yet** — the Flutter scaffold is the next step.

## Decisions & open questions

See [`docs/DECISIONS.md`](docs/DECISIONS.md) for the living decision log.

All four launch blockers are now decided (2026-06-26):

- **Platform:** cross-platform, **Flutter** (Dart). iOS + Android from one codebase.
  Trade-off: deep system integrations (Siri, CarPlay, Watch, on-device STT) need native
  bridges and are harder than a native iOS build.
- **SRS algorithm:** **FSRS** (each `LearningUnit` carries stability/difficulty/due state).
- **Sync:** **none for MVP** — all data stays on the user's device (offline, single-device).
  Schema is designed so sync can be added later without a rewrite. Groups mode waits for sync.
- **Name:** **Palabra** (working title, revisit before public launch).

Still open: Groups server layer (needs sync first); auth & monetization (deferred).

## MVP build order

1. **Data model**: Lemma → Sense → LearningUnit → Source (the foundation everything rests on).
2. **Capture screen** with instant add (benchmark: faster than Apple Notes), local storage.
3. **Offline enrichment** (replaces the original "LLM proxy service"):
   - **3a. Dictionary pack** — build the bundled read-only `dictionary.sqlite` at dev time.
     ✅ **Done** (2026-07-10) — see [`tools/dictionary-pipeline/`](tools/dictionary-pipeline/).
   - **3b. `LocalDictionaryProvider`** — in-app offline lookup against the bundle, behind an
     `EnrichmentProvider` interface.
4. **SRS engine** — FSRS.
5. **Inbox → triage → Dictionary** flow.
6. **PDF import** — text extraction → lemmatize → filter-known → candidate review → Inbox
   (text-based PDFs first; scanned/OCR as a fast-follow). Dev-time OCR of the seed textbooks
   is already done.
7. **System integrations** (Siri, Share Sheet, widget) — what wins against Notes.

> **Note on the dropped LLM proxy.** The brief's runtime LLM enrichment service is **not built**:
> the app is free, offline and serverless (decision 2026-07-10). A `RemoteLlmProvider` premium
> stays possible as an interface seam only — no server, no runtime LLM. See
> [`DECISIONS.md`](docs/DECISIONS.md).

---

## Conventions

- All code, comments, and documentation are written in **English**.
- Project communication with the owner happens in **Russian**.

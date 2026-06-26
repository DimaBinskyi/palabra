# Palabra

> **Status:** Concept v0.3 (May 2026, Valencia) — **no code yet.**
> This repository currently holds product & strategy documentation only.
> Development has not started; this describes **what** to build and **why**.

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

---

## Where we are now

- Concept is **fully specified**: positioning, hard principles, data model, 7 usage modes,
  tech-stack decisions, roadmap (V1–V5), languages, business model, design system.
- **No implementation. No platform committed yet.**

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
3. **LLM proxy** service (card enrichment: senses + frequency + examples + conjugation).
4. **SRS engine** — FSRS.
5. **Inbox → triage → Dictionary** flow.
6. **PDF import** — text extraction → lemmatize → filter-known → candidate review → Inbox
   (text-based PDFs first; scanned/OCR as a fast-follow).
7. **System integrations** (Siri, Share Sheet, widget) — what wins against Notes.

---

## Conventions

- All code, comments, and documentation are written in **English**.
- Project communication with the owner happens in **Russian**.

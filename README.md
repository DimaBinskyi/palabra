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

- **Target platform — DECIDED: cross-platform** (2026-06-26). iOS + Android from one codebase.
  Framework: **Flutter recommended** (custom editorial UI, mature local-first stack), React
  Native still possible — not finalized. Trade-off: deep system integrations (Siri, CarPlay,
  Watch, on-device STT) require native bridges and are harder than on a native iOS build.
- **SRS algorithm** — open: FSRS vs SM-2 vs custom (FSRS recommended).
- **App name** — open: "Palabra" is a working title (candidates: Apunte, Bitácora, Habla, Acervo).

## MVP build order (once platform is chosen)

1. **Data model**: Lemma → Sense → LearningUnit → Source (the foundation everything rests on).
2. **Capture screen** with instant add (benchmark: faster than Apple Notes), local storage.
3. **LLM proxy** service (card enrichment: senses + frequency + examples + conjugation).
4. **Basic SRS engine** (pick the algorithm).
5. **Inbox → triage → Dictionary** flow.
6. **System integrations** (Siri, Share Sheet, widget) — what wins against Notes.

---

## Conventions

- All code, comments, and documentation are written in **English**.
- Project communication with the owner happens in **Russian**.

# Decision log

Living record of decisions made after the concept brief (v0.3). The brief
([`PROJECT_BRIEF.md`](PROJECT_BRIEF.md)) is a frozen concept snapshot; this file tracks how
things change from it. Newest first.

---

## 2026-08-13 — App scaffolded; repo layout and toolchain

**Built:** the Flutter app now exists and runs. Drift schema for the whole data model,
`LocalDictionaryProvider` (offline lookup in the bundle), copy-on-capture into the user DB,
and the capture screen. 19 tests, run against the **real shipped bundle** rather than fixtures,
so they fail if the dictionary regresses. Flutter 3.47.0, drift 2.34.

**Repo layout:** the app lives in **`app/`**, a sibling of `docs/` and `tools/` — not at the
repo root. Consequence: the dictionary artifacts moved to `app/assets/dictionary/`, because
Flutter cannot bundle assets from outside the package directory. The pipeline is unaffected
(it writes to a scratch dir and the artifacts are copied in).

**Toolchain:** Flutter installed **native arm64** via `/opt/homebrew`, not the x86_64 build the
Rosetta shell picks up by default from `/usr/local`. Also updated CocoaPods 1.9.3 → 1.17.0,
which the native plugins need. To use them: `export PATH="/opt/homebrew/bin:$PATH"`.

**Open, deliberately not decided yet:** conjugation units are created at *capture* time with
`status = inbox` (six extra Inbox rows per verb). Whether they should instead appear on
*promotion*, and whether promoting a verb should cascade to its forms, is a question for the
triage step (build order #5) — the answer depends on how triage actually feels to use.

## 2026-07-10 — Free-first, fully-bundled architecture (no servers)

**Decision:** Palabra runs at **zero recurring cost with no servers** — everything the
app needs is in the bundle, fully offline. This removes the only paid item from the
concept: the **live LLM enrichment proxy is dropped**. Full design:
[`superpowers/specs/2026-07-10-free-bundled-architecture-design.md`](superpowers/specs/2026-07-10-free-bundled-architecture-design.md).

- **Enrichment** = offline lookup in a bundled read-only `dictionary.sqlite`, behind an
  `EnrichmentProvider` interface. Only `LocalDictionaryProvider` is built; a paid
  `RemoteLlmProvider` premium is a future seam only (no server, no code now).
- **bundled↔user DBs**: copy-on-capture (reference rows copied into the user DB on
  capture) — keeps the single-DB model + sync-readiness intact.
- **Dictionary source (hybrid):** open data first — es→ru glosses from Russian
  Wiktionary via kaikki.org (Wiktextract, CC BY-SA); lemmatization via
  michmech lists; frequency from the owner's A1/A2 textbooks. Dev-time LLM only fills
  genuine gaps the open data lacks; **all output baked into the bundle, no runtime LLM.**
- **Bundle scope:** driven by the textbook vocabulary (no fixed target).
- **OCR (scope change):** the seed PDFs are scans, so **dev-time** OCR (Tesseract `spa`)
  is in scope; runtime/in-app OCR stays out.

**Built 2026-07-10:** `app/assets/dictionary/dictionary.sqlite` — 2920 lemmas (2716
open-data + 204 ai-filled), 5272 senses, es→ru, ~908KB; `seed_inbox.tsv` (2920 Inbox
candidates); plus 2850 presente conjugation forms across 475 verbs (algorithmic,
`conjugation` table). Pipeline: [`tools/dictionary-pipeline/`](../tools/dictionary-pipeline/).
Data-side build complete; app-side pending Flutter SDK install.

## 2026-07-10 — Review: grading derived from result; exercise types + mix mode

**Decision:** FSRS grade is **derived from the test result** (correct+fast → Good,
slow/hint/2nd-try → Hard, wrong → Again; 3-grade default, optional "Easy" tap), not
Anki-style self-rating. Typo/accent tolerance counts as Hard, not Again.

**Exercise types (MVP):** MC recognition (es→ru), MC production (ru→es), typed
production, cloze-in-context, listening (Source audio / on-device TTS), conjugation
drill. Plus a **mode selector** and a default **mix mode** (per due unit, pick an
eligible type; new units favor easier types, matured units harder ones). All offline,
free. Recognition is delivered as multiple-choice (auto-gradable). See the design spec.

## 2026-06-26 — MVP scope: add PDF import

**Decision:** Add **PDF upload / import** to the MVP (V1) capture sources.

**Flow:** upload a PDF → extract text → lemmatize → filter out already-known → show candidate
new words → user reviews → selected words land in the Inbox.

**Scope note (to keep MVP achievable):** start with **text-based PDFs** (direct text extraction).
**Scanned / image-only PDFs need OCR** — heavier; treat as a fast-follow, not the first cut.

**Implication:** this pulls forward the text → lemmatize → filter-known → candidate-review
pipeline that the brief (§6) tied to V2 recording capture. For PDF/text it is more tractable
than audio (no STT) and the same pipeline later serves recordings/photos. Adds a small set of
"import candidate" tables feeding the existing Lemma/Sense/Unit core (see DATA_MODEL.md).

---

## 2026-06-26 — Conjugation: auto-create learning units (supersedes brief "user pick")

**Decision:** When a verb is added, its generated conjugation forms become learning units
**automatically** — no manual per-form picking.

**Guardrail (important):** auto-creating units for *all* tenses would flood the SRS deck (dozens
of forms per verb). MVP generates **presente indicative only** (6 forms/verb), matching the brief.
When more tenses are enabled later, add a cap or a per-tense toggle so the deck stays manageable.

---

## 2026-06-26 — Platform: cross-platform (supersedes brief §7 "iOS-first")

**Decision:** Build Palabra as a **cross-platform** app (iOS + Android from one codebase),
not iOS-first native.

**Status:** Decided by owner. Framework: **Flutter** (confirmed 2026-06-26).

**Why Flutter is recommended:**
- The "Palabra Editorial System" design (warm terracotta, italic serif for Spanish words,
  calm non-native look) is custom-rendered — Flutter's pixel-perfect canvas fits it better
  than native-widget theming.
- Mature local-first storage (Drift / SQLite, `sqflite`), good offline story.
- Single rendering pipeline → consistent look across platforms.

**Trade-off accepted:** The system integrations that the brief calls critical for the
"capture ≤ Notes" positioning — Siri / App Intents, Share Sheet, home & lock-screen widgets,
CarPlay, Apple Watch, on-device STT/OCR — are **harder** cross-platform. They need native
platform channels / per-platform plugins, and some (CarPlay, Watch) are effectively native
work regardless of framework. Plan: implement the capture core in Dart; add system entry
points as thin native plugins per platform, prioritizing iOS first within the cross-platform app.

**Implications for the stack (tentative, pending framework confirmation):**
- UI/logic: Flutter (Dart) — or React Native if reversed.
- Local DB: Drift / SQLite (local-first, offline-first).
- Sync: TBD — iCloud is iOS-only, so a cross-platform app needs a different sync strategy
  (platform cloud per-OS, or a thin sync service). **Revisit brief §6 "sync via iCloud".**
- LLM proxy: Cloudflare Workers / Vercel (unchanged from brief).
- STT/OCR/TTS: on-device via platform plugins where available; cloud as premium (unchanged).

**Follow-ups opened by this decision:**
- Confirm Flutter vs React Native.
- Redesign the sync approach (iCloud assumption no longer holds across platforms).
- Decide native-integration priority order (likely iOS system features first).

---

## 2026-06-26 — Framework: Flutter (confirms cross-platform decision above)

**Decision:** Flutter (Dart). React Native dropped.

**Why:** custom editorial UI renders better on Flutter's canvas; mature local-first storage
(Drift/SQLite); single rendering pipeline for consistent look across iOS/Android.

---

## 2026-06-26 — SRS algorithm: FSRS

**Decision:** Use **FSRS** (Free Spaced Repetition Scheduler) as the review scheduler, not
SM-2 or a custom algorithm.

**Why:** modern open standard, better-calibrated intervals than SM-2, well-documented.

**Implications:** each `LearningUnit` carries FSRS memory state — **stability (S)**,
**difficulty (D)**, last review timestamp, and due date. Reviews record a grade
(again / hard / good / easy) that updates S and D. Plan to use a Dart FSRS implementation
(e.g. an `fsrs` package) or port the reference algorithm. Default parameters at first;
per-user optimization is a later optimization, not MVP.

---

## 2026-06-26 — Sync: none for MVP (supersedes brief §6 "iCloud sync")

**Decision:** **No sync at all for now.** All data lives only on the user's device.
This resolves the iCloud-is-iOS-only problem by deferring sync entirely.

**Why:** simplest path; matches local-first and privacy principles; avoids a cross-platform
sync design before there's a product to sync.

**Implications:**
- Single-device, offline-only. No accounts, no cloud, no backup at MVP.
- The Groups (shared decks) mode is therefore out of scope until sync exists — consistent
  with it being a later roadmap version.
- Design the local schema so a sync layer can be added later (stable IDs, updated-at
  timestamps, soft deletes) without a rewrite — but build none of it now.

---

## 2026-06-26 — Name: keep "Palabra" for now

**Decision:** Proceed under the working name **Palabra**. Not a final commitment; revisit
(and check domains / App Store availability) before any public launch.

---

## Open (not yet decided)

- **Groups server layer** — out of scope until sync exists (see sync decision above).
- **Auth & monetization** — deferred; MVP is local, no auth.

# Palabra

> **Status:** Concept v0.3 (May 2026, Valencia) · bundled dictionary v2 (August 2026) ·
> **MVP built** (14 August 2026) — capture, triage, promotion, the FSRS review loop with five
> exercise types in the default mix (a sixth, listening, is opt-in), the bundle browser, backup
> export/import and a Russian UI all run. 603 tests pass, `flutter analyze` is clean, and the
> app has been driven end-to-end **on macOS only**.
> See [what is NOT built](#what-is-not-built) before believing anything else.

**Palabra** is a mobile app for learning foreign-language vocabulary, built for
**adults who already live inside the target-language environment** (expats, immigrants,
digital nomads, exchange students, partners of native speakers). First learning language:
**Spanish**. First market: **Spain**.

It captures words from the user's real life, stores each word as a **memory episode** (where
you met it, who said it, the phrase it sat in), and actively brings them back through spaced
repetition (SRS).

> As built, capture is **typing only** and the episode is **text only**. Conversation
> recording, photo and voice are in the concept and in the schema, not in the app — see
> [what is NOT built](#what-is-not-built).

**Positioning in one line:** _"Not a course. A quiet archive of the words you live with."_

**Product formula:** the capture convenience of notes + the active return of a system.

---

## Repository map

| Path | What |
|------|------|
| [`docs/PROJECT_BRIEF.md`](docs/PROJECT_BRIEF.md) | Full product & strategy brief — **canonical**, English. |
| [`docs/brief-source-ru.md`](docs/brief-source-ru.md) | Original source brief (Russian), kept verbatim for reference. |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | Living decision log — how things changed since the brief. |
| [`docs/DATA_MODEL.md`](docs/DATA_MODEL.md) | The data model, as implemented (schema v2) — every column and why it exists. |
| [`docs/superpowers/specs/`](docs/superpowers/specs/) | Design specs (free/bundled architecture, review subsystem). |
| [`docs/legal/`](docs/legal/) | Bundle licence (CC BY-SA 4.0) and the privacy policy. |
| [`app/`](app/) | The Flutter app. |
| [`app/assets/dictionary/`](app/assets/dictionary/) | `dictionary.sqlite` — the one shipped data artifact. `seed_inbox.tsv` sits here too but is **not** bundled; it is a pipeline leftover. |
| [`tools/dictionary-pipeline/`](tools/dictionary-pipeline/) | Dev-time pipeline that builds the bundle. Never ships. |
| [`tools/verify_release.sh`](tools/verify_release.sh) | Release gate: proves the built artifacts really contain no network permission. Run before any upload. |

---

## Where we are now

- Concept is **fully specified**: positioning, hard principles, data model, 7 usage modes,
  tech-stack decisions, roadmap (V1–V5), languages, business model, design system.
- Platform committed: **Flutter**. Architecture committed: **free, fully bundled, no servers**.
- **Dictionary bundle v2** (rebuilt 2026-08-13, 1.35 MB): 2920 lemmas · 5272 es→ru senses ·
  2850 presente forms across 475 verbs · **512 example sentences** (352 with a cloze blank) ·
  gender on 1695 lemmas · IPA on 1438. Every number is read from the artifact's own `meta`
  table, never from a plan.
- **MVP built** (2026-08-14): schema v2 with a tested v1→v2 migration; capture with offline
  lookup; Inbox triage with undo; promotion with paced introductions and the conjugation
  cascade; a vendored FSRS-6 scheduler with derived grading; five exercise types; the bundle
  browser; backup export/import; a full Russian UI; bundled fonts. **603 tests** (1 skipped),
  run against the real shipped bundle rather than fixtures, so they fail if the dictionary
  regresses.
- **Verified where?** On **macOS only** — by running the app and by the test suite. No iOS or
  Android application binary has ever been produced (`app/build/` holds a macOS `.app` and
  nothing else). Every platform-specific claim in this repo is verified by reading, not by
  running; see the open questions below.
- **Next:** the two owner decisions below, then a real device pass.

## Decisions & open questions

See [`docs/DECISIONS.md`](docs/DECISIONS.md) for the living decision log — including every
deviation this build took from a written decision, with its reasoning.

**Two things the owner has to decide, and neither is an engineering call:**

1. **This repository has no `LICENSE` file.** The licence of Palabra's own source code is
   unset, which under default copyright means all rights reserved. It is a business decision
   (it interacts with monetization, also deferred) and the build deliberately did not invent
   one. It is *independent* of the dictionary's CC BY-SA 4.0, which is forced on the data by
   Wiktionary's share-alike and covers the data only.
2. **No Android or iOS build has ever run on a real device.** A **release APK does build**
   (66.1 MB), and its *packaged* manifest was checked directly: zero `INTERNET` permissions
   and the `TTS_SERVICE` query present, at `targetSdk 36`. What has never happened is
   installing and using it on a phone. `flutter doctor` still reports `cmdline-tools`
   missing and the SDK licences unaccepted, so `flutter doctor --android-licenses` and a
   device pass are outstanding; iOS has not been built at all (a missing Xcode platform
   component blocks `flutter build ios`). Claims that depend on a running device — the font
   fallback, whether TTS actually finds a Spanish voice, backup rules firing — remain
   verified by reading.

All four launch blockers are decided (2026-06-26):

- **Platform:** cross-platform, **Flutter** (Dart). iOS + Android from one codebase.
  Trade-off: deep system integrations (Siri, CarPlay, Watch, on-device STT) need native
  bridges and are harder than a native iOS build.
- **SRS algorithm:** **FSRS** (each `LearningUnit` carries stability/difficulty/due state).
- **Sync:** **none for MVP** — all data stays on the user's device (offline, single-device).
  Schema is designed so sync can be added later without a rewrite. Groups mode waits for sync.
- **Name:** **Palabra** (working title, revisit before public launch).

Still open: Groups server layer (needs sync first); auth & monetization (deferred); media
capture, which decides how close the product gets to the brief's "contextual return".

## MVP build order

1. ✅ **Data model**: Lemma → Sense → LearningUnit → Source (the foundation everything rests on).
   Drift schema in [`app/lib/src/data/db/tables.dart`](app/lib/src/data/db/tables.dart).
2. ✅ **Capture screen** with instant add (benchmark: faster than Apple Notes), local storage.
   Type → offline lookup → tap the meaning you met. Dictionary misses are captured by hand.
3. **Offline enrichment** (replaces the original "LLM proxy service"):
   - ✅ **3a. Dictionary pack** — build the bundled read-only `dictionary.sqlite` at dev time
     (2026-07-10) — see [`tools/dictionary-pipeline/`](tools/dictionary-pipeline/).
   - ✅ **3b. `LocalDictionaryProvider`** — in-app offline lookup against the bundle, behind an
     `EnrichmentProvider` interface. Resolves inflected forms (`hablo` → `hablar`) and tolerates
     missing accents (`cafe` → `café`).
4. ✅ **SRS engine** — FSRS-6, **vendored** into
   [`app/lib/src/domain/srs/fsrs/`](app/lib/src/domain/srs/fsrs/) rather than taken as a
   dependency, with five patches that bring the Dart port in line with py-fsrs 6.3.2 and
   conformance vectors generated by py-fsrs itself. Grades are derived from the answer
   (correctness, speed, hints, tolerance tier), never self-rated.
5. ✅ **Inbox → triage → Dictionary** flow — four triage verbs with undo, promotion with paced
   introductions (10 new units/day) and the conjugation cascade, plus the review loop itself:
   MC recognition, MC production, typed production, cloze and conjugation drill in the mix,
   listening opt-in at weight 0, and an overdue count that is never displayed.
6. ❌ **PDF import — CUT.** Reverses the 2026-06-26 scope decision; reasons and evidence in
   [`DECISIONS.md`](docs/DECISIONS.md) §7 of the 2026-08-14 entry (an ODbL lemma-form index
   would collide with the bundle's CC BY-SA; `pdfrx` pulls `http` + `url_launcher` into an app
   that claims no network; and the bundle was built *from* the owner's textbooks, so importing
   them yields almost nothing). Dev-time OCR of those textbooks is unaffected and already done.
7. **System integrations** (Siri, Share Sheet, widget) — what wins against Notes. Not built;
   the shell already has the entry point they will call (`HomeShellScope.captureText`).

## What is not built

Stated plainly, because a README that only lists what shipped is a sales page:

- **No PDF import** (see above), **no audio or photo capture, no geolocation.** The `Source`
  table has the columns and nothing writes them. **Consequence: the brief's "contextual
  return" is materially thinner than designed** — on a lapse the app shows a text-only
  «где / от кого» line, not the speaker's voice.
- **No notifications, no streaks, no dark mode, no statistics dashboard, no sync, no
  accounts.** Each was cut deliberately and each has a reason in `DECISIONS.md`.
- **Cloze coverage is thin and honest about it:** only 265 of the 2920 bundled lemmas (9.1%)
  have an example sentence with a usable blank, and 360 (12.3%) have any example at all. No
  sentence is ever invented — that would need a runtime LLM, which this app does not have and
  will not get. **The user's own captured context phrases are the mechanism that raises this
  number** over time.
- **No phrase capture.** `echar de menos` has a table, a unit kind and working review paths;
  nothing creates one, because the bundle has no phrases and there is no screen for it.
- **Only one language pair** (es→ru) and one gloss language. The schema and pipeline are
  language-agnostic; nothing else has been built.

> **Note on the dropped LLM proxy.** The brief's runtime LLM enrichment service is **not built**:
> the app is free, offline and serverless (decision 2026-07-10). A `RemoteLlmProvider` premium
> stays possible as an interface seam only — no server, no runtime LLM. See
> [`DECISIONS.md`](docs/DECISIONS.md).

---

## Running it

Flutter is installed **native arm64** via `/opt/homebrew`, not the x86_64 build a Rosetta
shell picks up from `/usr/local`:

```sh
export PATH="/opt/homebrew/bin:$PATH"
cd app
arch -arm64 flutter test          # 603 tests, against the real shipped bundle
arch -arm64 flutter run -d macos  # or -d <ios device>
```

Before any release build leaves the machine, run
[`tools/verify_release.sh`](tools/verify_release.sh): a Dart test can check the dependency
graph and the manifest *source*, but only a real build produces the merged Android manifest
where "this app makes no network calls" is finally true or false.

## Conventions

- All code, comments, and documentation are written in **English**; the app's UI is
  **Russian** (one `app_ru.arb` through gen_l10n, locale forced to `ru`).
- Project communication with the owner happens in **Russian**.
- **Nothing may reach the network at runtime.** `pubspec.yaml` is frozen against it,
  `app/test/no_network_test.dart` fails the build on a forbidden package at any depth of the
  lockfile, and `google_fonts`, `pdfrx`, `http` and `url_launcher` are rejected by name.
- **No gamification.** No streaks, no scores, and the overdue count is never rendered
  anywhere.

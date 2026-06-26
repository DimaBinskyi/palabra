# Decision log

Living record of decisions made after the concept brief (v0.3). The brief
([`PROJECT_BRIEF.md`](PROJECT_BRIEF.md)) is a frozen concept snapshot; this file tracks how
things change from it. Newest first.

---

## 2026-06-26 — Platform: cross-platform (supersedes brief §7 "iOS-first")

**Decision:** Build Palabra as a **cross-platform** app (iOS + Android from one codebase),
not iOS-first native.

**Status:** Decided by owner. Framework within cross-platform (Flutter vs React Native) is
**not yet final** — Flutter is recommended.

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

## Open (not yet decided)

- **SRS algorithm** — FSRS vs SM-2 vs custom. FSRS recommended (modern standard).
- **App name** — "Palabra" working title; candidates: Apunte, Bitácora, Habla, Acervo.
  Check domains / App Store before committing.
- **Groups server layer** — minimal, shared-words-only; not technically designed.
- **Auth & monetization** — deferred; MVP is local, no auth.

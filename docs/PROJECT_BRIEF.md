# Palabra — Project Brief & Handoff

> Concept version: **v0.3 · May 2026 · Valencia**
> This is the canonical English translation of all product and strategic decisions
> made during the concept phase. Development has **not** started — this document describes
> **what** to build and **why**. (Original Russian source: [`brief-source-ru.md`](brief-source-ru.md).)

---

## 1. What the product is (one paragraph)

Palabra is a mobile app for learning foreign-language vocabulary, built for
**adults who already live inside the target-language environment** (expats, immigrants,
digital nomads, exchange students, partners of native speakers). First language: **Spanish**;
first market: **Spain**. The product catches words from the user's real life (conversation
recording, photo, voice, typing), saves each word as a **memory episode** (with the speaker's
voice, location, context), and actively returns them via spaced repetition (SRS).

**Positioning in one line:** _"Not a course. A quiet archive of the words you live with."_

---

## 2. Core positioning and principles

### Against whom
- **Against Duolingo / Babbel** — they impose someone else's program, don't let you learn
  your own words, and push gamification.
- **Against Anki** — powerful but bare; high barrier to entry; no capture from real life.
- **The real main competitor is Apple Notes.** People already dump words into notes but
  never return to them. Palabra wins: capture is just as fast, but the return is active.

### Product formula
**The capture convenience of notes + the active return of a system.**

### Hard principles (they affect EVERY decision in code and UX)
1. **Capture ≤ Apple Notes in speed.** If adding a word is slower than in Notes, it's a
   failure. Target: 2 seconds from "I want to add" to "added".
2. **Local-first.** Everything works offline. No splash screens, no endless loaders, no
   excess animation. Open it → you're working. Optimistic UI (the word appears in the list
   immediately, translation fills in in the background).
3. **Non-intrusive.** NO streaks, NO gamification (points/leagues/badges), NO FOMO, NO
   emotional manipulation, NO feature locks ("finish the basics first"). Notifications are
   functional only ("12 words to review today").
4. **Privacy as a feature.** Audio recordings, photos, voices — stored **only** on the
   user's device. They do not go to the server. Sync is through the user's iCloud, not our server.
5. **Respect for the adult user.** All features available immediately. Minimal setup at start.
   The user decides what to learn; the app advises but does not impose.
6. **Words for your future self.** At capture time, enough context is saved so that two weeks
   later you can recall both the word and where it came from.

---

## 3. Data model (CRITICAL — this is the architectural core)

This is the single most important architectural decision. Most apps break on the
"one word = one card" model. Ours is different:

```
Lemma (dictionary entry)
  └── e.g. "hacer"
  └── part of speech, gender (for nouns)
  └── contains ALL senses in full (like a reference, cheap to store)

  Sense (meaning) — a lemma has several
    └── "hacer" = to do/make | about the weather | ago (time) | to become | to pretend...
    └── each sense has a FREQUENCY (from corpus data)
    └── the user chooses which senses to learn

    LearningUnit (the thing that actually enters SRS)
      └── either a Sense (a word meaning)
      └── or a whole Phrase ("echar de menos")
      └── or a ConjugationForm (a verb conjugation form: "hablo", "hablamos")
      └── EACH unit has its own independent SRS progress

      Source (provenance) — attached to a unit
        └── where it came from: lesson / photo / conversation recording / chat / topic
        └── date, geolocation, context phrase
        └── link to a local audio file (if from a recording) — the moment of speech
        └── link to a local photo (if from a photo)
        └── mood emoji + optional note
```

**Key consequences for the code:**
- You learn meanings, not words. `hacer`="to do" and `hacer`="about the weather" are two
  separate units with separate progress.
- When adding a word, the LLM generates the whole lemma with all senses + frequency. But only
  the sense the user wrote/selected enters SRS. The rest sit quietly in the lemma card.
- A phrase is just another `LearningUnit` type. No separate system needed. Build the unit
  polymorphism in from the start.
- Verb conjugation is also a `LearningUnit`. The table is generated automatically (LLM); forms
  become separate units at the user's choice.
- A Source stores EVERYTHING for contextual return. Local media (audio/photo) is the key
  emotional anchor.

### Inbox vs Dictionary (two zones)
- **Inbox** — freshly captured, awaiting processing. Doesn't distract. Can be accumulated and
  processed in a batch (GTD-style).
- **Dictionary** — processed, in active SRS rotation.

---

## 4. Seven usage modes (product structure)

The product is not one screen but 7 modes, each answering a different life situation:

1. **Capture** — catch a word in 2 seconds. Sources: typing, conversation recording, photo,
   Share Sheet, Siri, Apple Watch. All lead into one Inbox.
2. **Daily Review** — a ~5-min morning SRS ritual. Contextual return (shows the source, voice,
   phrase). 5 exercise types by knowledge level: recognition → recall → listening → usage → discrimination.
3. **Hands-free** — THE MAIN COMPETITIVE ADVANTAGE. Learning while your hands are busy: driving
   (CarPlay), cooking, walking, transit, before sleep. You listen and answer by voice / Bluetooth
   buttons. None of the competitors did this seriously.
4. **Drill** — short-term, massed prep before a specific situation (meeting with the _gestor_
   tomorrow). 4 cycles per word. SEPARATE from SRS.
5. **Topics** — ready-made thematic sets as mini-dialogues (not word lists): bar, pharmacy,
   gestor, transit, repairs, kids/school, etc. Regional adaptation (Valencia → Valencian on signs).
6. **Reading** — 3 levels: comprehension test (text built from learned words) → active production
   (write using the words) → translating real texts (paste text, tap an unknown word → it's added).
7. **Shared groups** — shared decks: a couple, an expat group, a teacher, a school. A viral
   mechanism without a social network. Requires a minimal server layer (only for shared words;
   personal data stays local).

---

## 5. Contextual return (the emotional core)

When a word comes back for review, the card shows NOT just word + translation, but an **episode**:
- The word (Spanish, italic serif) + translation
- Source: "from the recording with María, October 12, Valencia"
- An audio player with the REAL voice of whoever said it (from the conversation recording) —
  "4 seconds of that exact moment"
- Context phrase in quotes: _"La luz era deslumbrante"_
- Geolocation / photo of the setting (if available)
- Mood emoji + note

Emotional anchors (all stored locally): the person's voice, place/geolocation, the connection to
a person ("from María"), the emotion of the moment, a photo, your own voice recording of the
pronunciation, "a year ago" memories, a language map (dots on the city map where you caught words).

---

## 6. Technology stack and infrastructure (decisions)

### Architectural decisions
- **Local-first.** Most data on the device. Offline operation is mandatory.
- **NO own backend at launch.** Only a thin proxy for LLM calls (to avoid exposing the API key).
  Cloudflare Workers / Vercel.
- **Sync** via iCloud (iOS) / Google Drive, NOT through our server.
- **A server layer is needed only for:** shared decks (Groups mode) and a word cache. Only that
  data goes through the server.
- **i18n from the start.** Use standard localization libraries even with 3 languages at launch.
  Language must be a parameter, not a hardcode — so adding languages later = loading data, not
  rewriting code.

### External services (what costs money)
- **LLM** (translation, card enrichment, lemmatization, conjugation generation, topic generation):
  cheap models (Haiku / Gemini Flash) for most tasks. The **shared word cache** is the main
  economic lever: frequent words (hacer, llevar...) are processed once for everyone.
- **Transcription (STT):** on-device by default (Apple built-in / Gemini Nano); cloud
  (Whisper ~$0.006/min) as a premium option.
- **OCR (photo):** on-device (Apple Vision Framework / Google ML Kit) — free, excellent quality.
- **TTS (pronunciation):** on-device (system voices) by default; premium TTS (ElevenLabs/Cartesia)
  optional, with caching.

### Mandatory technical logic for capture from speech/text
Pipeline: **source → transcription/OCR → lemmatization → filter out already-known → user review → add.**
- **Lemmatization is MANDATORY** for Spanish (hablamos→hablar, hicimos→hacer). Otherwise a word
  shows up in 10 forms.
- **Filtering out the known is MANDATORY.** In a 10-min conversation, 80% of words are already
  known — show only what's new.
- **Trust in transcription:** flag low-confidence words, let the user listen.
- **NEVER add automatically** — always via user review.

### Cost (for understanding)
- ~$0.10–0.45 per active user per month (with cache and on-device processing).
- Main lever for lowering it: the shared cache of processed words.

---

## 7. Target platform

**Not finalized**, but all the system features (Siri, Share Sheet, widgets, CarPlay, Lock Screen
widgets, Apple Watch, on-device STT/OCR) point to **iOS-first** (Swift, native). This gives the
best access to the system integrations that are critical for the "capture ≤ Notes" positioning.
Android comes later.

> FOR CLAUDE CODE: confirm the platform with the user before starting. If iOS → Swift/SwiftUI.
> If cross-platform → React Native / Flutter (but then some system integrations are harder).

---

## 8. Feature roadmap by version

- **V1 — MVP (0–6 mo):** main capture screen; typing + Siri + Share Sheet; basic SRS; auto-translation;
  Inbox + Dictionary; verb conjugation; 2–3 topics. For self and close circle only.
  *(Shipped 2026-08-17: conjugation is the FULL paradigm, all 25 tenses, not `presente` only —
  the V2 «full conjugation grid» item below arrived early because the generator is rule-based
  and cost nothing to extend.)*
- **V2 — Beating Notes (6–12 mo):** conversation recording; photo capture; home-screen widget;
  contextual return; ~~full conjugation grid~~ (done, see V1); topic expansion.
- **V3 — Hands-free & topics (Year 2):** hands-free mode; CarPlay; Drill mode; Apple Watch;
  all 15+ topics; language map.
- **V4 — Reading & groups (Year 3):** text reading; unknown-word highlighting; family/teacher
  decks; Calendar integration; Lock Screen widget.
- **V5+ — Scale (Year 4+):** LatAm localization; English as a target language; B2B for schools;
  voice coaching; active production; community.

**MVP priority (what to build FIRST):** the core = fast word add + Lemma→Sense→Unit model +
basic SRS + Inbox. This is must-have; without it there is no product.

---

## 9. Languages

### Interface + translation (phased)
- **Launch:** EN (the lingua franca of expats, covers 70–80%), RU (founder advantage — he is
  Russian-speaking, zero CAC in Russian-speaking chats), ES (for App Store ranking + PR).
- **Wave 2 (3–6 mo):** DE, FR, IT.
- **Wave 3 (6–12 mo):** RO, UK, PT, NL, PL, BG.
- **On demand:** AR (needs RTL — separate layout work).

Separate "interface language" (cheap, string localization) from "translation language"
(expensive — needs quality dictionaries/examples/LLM checking per pair).

### Language being learned
- Start: Spanish only.
- Architecture is multilingual — the learned language is a parameter.
- Potential: expand to LatAm (Year 3–4), then learning English (Year 4–5, a market ~15× larger
  than Spain).

---

## 10. Business model (context, not for code)

- **Free:** unlimited manual adding; basic translation/enrichment; all of SRS; on-device TTS;
  Siri/Share/widget; 30 min of cloud transcription/mo + 20 photos/mo.
- **Premium €4.99/mo · €39/yr · €79 lifetime:** unlimited cloud transcription; premium TTS; sync;
  top LLM models; extended statistics.
- Premium margin ~92%. Break-even ~1000 active users.
- Target paying TAM for Spain ~102K (by language groups).
- Realistic 5-year scenario: ~€360K cumulative profit, €141K net in year 5.

---

## 11. Deliberately left open / undecided

1. **Platform** — iOS-first likely but not finally confirmed. Clarify.
2. **Name** — "Palabra" is a working title. Candidates: Apunte, Bitácora, Habla, Acervo. Not
   finalized. Check domains / App Store before committing.
3. **Exact SRS algorithm** — needed (SM-2 / FSRS / custom). Not chosen. FSRS is the modern
   standard, recommended for consideration.
4. **Exact LLM cost** — figures approximate (as of May 2026); refine closer to launch.
5. **Authentication and monetization** — deliberately excluded from concept-phase discussion.
   For MVP — no auth (local). Payment part — later.
6. **Server-layer structure for Groups** — conceptually decided (minimal, shared words only),
   not technically designed.
7. **Market figures** (8.8M foreigners, 47% learning, etc.) — estimates; verify against current
   statistics (INE, Cervantes, Idealista) before using in a real pitch.

---

## 12. First development step

Recommended order for the MVP:
1. Design and implement the data model (Lemma → Sense → LearningUnit → Source) — the foundation
   everything rests on.
2. Main capture screen with instant add (benchmark: faster than Notes). Local storage.
3. LLM proxy service (card enrichment: senses + frequency + examples + conjugation).
4. Basic SRS engine (choose the algorithm).
5. Inbox → triage → Dictionary flow.
6. System integrations (Siri, Share Sheet, widget) — what creates the "win over Notes".

There exist 4 concept presentations (concept, pitch, financials, features) with detail —
and a Stitch UI design (warm terracotta palette "Palabra Editorial System", serif for Spanish
words in italic, calm editorial mood, NOT a tech/gamified style).

### Design system (from Stitch) — for UI development
- Background: warm cream `#FFF8F6` (NOT white).
- Primary accent: terracotta `#98382C` / `#B85042`.
- Secondary: sandy sage `#E3E4CD`, dark sage `#485D50`.
- Dark sections: espresso `#3A2E2A` (NOT black).
- Fonts: serif (Georgia/Literata) for words and headings; Spanish words in italic serif;
  sans (Inter) for UI.
- Mood: warm, literary, calm, adult. Like Moleskine + Readwise. NOT Duolingo.
- Forbidden: streaks, mascots, XP bars, neon gradients, tech-blue, splash screens.

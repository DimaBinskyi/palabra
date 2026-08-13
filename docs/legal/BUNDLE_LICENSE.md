# Licence of the bundled dictionary

Covers `app/assets/dictionary/dictionary.sqlite` — the read-only es→ru bundle that
makes Palabra work offline. It does **not** cover the app's own source code; see
[Not covered here](#not-covered-here).

## The licence

**Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0).**
Full text: [`app/assets/legal/CC-BY-SA-4.0.txt`](../../app/assets/legal/CC-BY-SA-4.0.txt),
shipped inside the app because an app that makes no network calls cannot satisfy
attribution with a URL.

This is a consequence, not a choice. The glosses come from the Russian Wiktionary
via kaikki.org (Wiktextract), which is CC BY-SA. ShareAlike propagates to the
adapted database, so the artifact we redistribute carries the same licence. There
was never an alternative short of writing 5272 senses by hand.

Source revisions predating 2023 are CC BY-SA **3.0**; §4(b) of the 3.0 licence
permits distributing adaptations under a later version, which is why the shipped
bundle is uniformly 4.0. State the source as "CC BY-SA 3.0/4.0" wherever the
provenance is described in detail.

## What is in the artifact

Counts read from the shipped bundle's `meta` table, not from a plan:

| | |
| --- | --- |
| lemmas | 2920 |
| senses | 5272 |
| conjugation forms | 2850 across 475 verbs |
| example sentences | 512 (352 cloze-ready, 498 translated) |
| senses written by a model at build time | 204 |
| lemmas carrying open-data provenance | 2716 |

The whole file is redistributed under CC BY-SA 4.0, including the 204 ai-filled
senses and the algorithmically generated conjugations that we own outright. Mixing
licences inside one SQLite file would produce an artifact nobody downstream could
reason about; putting all of it under the strictest applicable term costs us
nothing and makes the file unambiguous.

`frequency_rank` is derived from the owner's *Nuevo español en marcha* A1–A2
textbooks. The ranks are facts about a word list, not copied expression, and the
ordering is our own contribution — released with the rest of the bundle under the
same licence. Note that this is also why no UI string may say «самых частых слов
испанского»: the ranking is textbook frequency, and `pizza` sitting near rank 1500
makes the broader claim visibly false.

## What the app must do to comply

CC BY-SA 4.0 §3(a) requires, in a manner reasonable to the medium:

1. **The creator** — «Русский Викисловарь (ru.wiktionary.org) и его участники»,
   extraction «kaikki.org / Wiktextract».
2. **The licence name, its URI, and — because the app must satisfy this offline —
   the full text**, read from `assets/legal/CC-BY-SA-4.0.txt`.
3. **A URI to the source material.** Rendered as *selectable text, never a
   tappable link*: nothing in this app may open a network connection, and a link
   that launches a browser would break that in the one screen whose whole subject
   is honesty.
4. **An indication that the material was modified, and what changed** — «Данные
   изменены: значения отобраны и переформатированы, разметка удалена, добавлены
   частотность и формы спряжения».
5. **A notice referring to the disclaimer of warranties** (§5 of the licence text).
6. **No additional restrictions.**

Two surfaces carry this, deliberately:

- `main.dart` registers it with `LicenseRegistry`, so the obligation is
  discharged by the binary even if the user never opens a settings screen.
- The attribution screen states it at length in Russian, including the separate
  disclosure that 204 of 5272 senses were written by a model at build time —
  worded so it does **not** claim they are independent original work.

## Consequences for anyone reusing the bundle

Redistributing `dictionary.sqlite`, or a database derived from it, means
ShareAlike: the derivative must also be CC BY-SA 4.0 (or a compatible later
version) with the same attribution. This applies to modified copies, extracts
large enough to be substantial, and anything built by transforming it.

## Not covered here

| Component | Licence | Text |
| --- | --- | --- |
| Literata, Inter (fonts) | SIL Open Font License 1.1 | `app/assets/fonts/OFL-*.txt` |
| FSRS algorithm, vendored into `lib/src/domain/srs/` | MIT, © 2022 open-spaced-repetition | `app/assets/legal/MIT-fsrs.txt` |
| Palabra's own source code | **not decided** | — |

The licence of the application's source code is the owner's business decision, not
an engineering one, and it is deliberately not taken here: the repository root has
no `LICENSE` file. Until one is added the code is "all rights reserved" by
default, which is a safe holding position — it forecloses nothing, whereas
inventing a licence now would be irreversible in practice. Recorded as an open
question in `docs/DECISIONS.md`.

Note that the bundle's ShareAlike does **not** reach the application code:
CC BY-SA covers the database, and shipping a database alongside a program does not
make the program an adaptation of it.

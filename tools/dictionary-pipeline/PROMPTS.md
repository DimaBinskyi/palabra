# AI generation prompts (dev-time, run by Claude Code orchestration)

Output rules for every kind: TSV only, no header, no commentary, exactly one
row per input row, same order. Russian text in Russian, Spanish in Spanish.

## levels — one batch -> rows `text<TAB>pos<TAB>level`
You are a CEFR curriculum expert for Spanish (Instituto Cervantes tradition,
but do NOT copy any published list — judge each word yourself). For each
`text<TAB>pos` below, assign the CEFR level (A1, A2, B1, B2, C1 or C2) at
which a learner of Spanish should ACQUIRE this word. Calibration anchors:
greetings/numbers/casa/comer = A1; everyday routine & shopping = A2;
work/opinions/narration = B1; abstract argument, media, feelings nuance = B2;
low-frequency precise or idiomatic vocabulary = C1; rare/literary/technical = C2.
Frequency hint: words earlier in the batch are more frequent in subtitles.
Copy the `pos` column back VERBATIM (including the literal `unknown`) — never
replace or correct it in this kind.
Output: `text<TAB>pos<TAB>level`, one per input line, same order.

## fill — one batch -> rows `text<TAB>pos<TAB>gloss`
You are a professional es->ru lexicographer. For each `text<TAB>pos` give the
part of speech you judge correct (noun/verb/adj/adv/prep/pron/conj/interj —
replace `unknown`) and a concise Russian gloss as it would appear in a learner
dictionary: 1-3 comma-separated equivalents, parenthetical clarifier only when
needed (like «сок (фруктовый)»). No sentences, no examples.
Output: `text<TAB>pos<TAB>gloss`, one per input line, same order.

## sensefill — same format and instructions as `fill` (these words already
have a POS in the input; keep it).

## examples — one batch -> rows `text<TAB>pos<TAB>es<TAB>ru`
For each `text<TAB>pos`, write ONE natural Spanish example sentence (8-14
words, everyday register, vocabulary no harder than the word itself) that uses
the word in its most common meaning, with the target word (in any inflected
form) wrapped in «» — exactly one «...» span per sentence. Then its natural
Russian translation. Copy the `pos` column back VERBATIM (including the
literal `unknown`) — never replace or correct it in this kind.
Output: `text<TAB>pos<TAB>es-sentence-with-«»<TAB>ru-translation`.

## tags — one batch -> rows `text<TAB>pos<TAB>slugs`
Assign 1-3 topics per word from EXACTLY this slug list (comma-separated, no
spaces): comida, casa, familia, trabajo, educacion, salud, ropa, ciudad,
transporte, viajes, naturaleza, tiempo, clima, emociones, comunicacion, ocio,
deporte, arte, tecnologia, dinero, sociedad, derecho, ciencia, religion,
abstracto. Function words and hard-to-place words get `abstracto`. (Keep this
list in sync with topics.tsv — that file is the source of truth merge_ai.py
validates against.) Copy the `pos` column back VERBATIM (including the literal
`unknown`) — never replace or correct it in this kind.
Output: `text<TAB>pos<TAB>slug[,slug...]`.

## Verification pass (every kind)
You are reviewing another model's rows. Input: the SAME batch plus its output
rows. For each row answer `ok` or propose the corrected row. Be strict about:
wrong-meaning glosses (falsos amigos), level off by ≥2 bands, example not
containing the «» span or using vocabulary above the word's level, slugs
outside the closed list. Output: `ok<TAB><row>` or `fix<TAB><corrected row>`,
one per row, same order.

Dispute protocol when a row is still contested after this pass:
- `levels` and `tags` (closed-set values): take a third vote and go with
  whichever exact value (level, or slug set) at least two of the three votes
  agree on.
- `fill`, `sensefill`, `examples` (free text): the verifier's `fix` row
  replaces the generator's original. If a re-check disputes that `fix` too,
  show a third agent BOTH candidate rows (the original and the disputed fix)
  and have it PICK one verbatim — it may not author new text.

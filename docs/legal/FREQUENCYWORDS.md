# Licence of the FrequencyWords list (`es_50k.txt`)

Covers `$PALABRA_BUILD/es_50k.txt`, a dev-time input to the dictionary pipeline.
It does **not** cover any shipped artifact; see [What this feeds](#what-this-feeds).

## Source

| | |
| --- | --- |
| Repository | hermitdave/FrequencyWords |
| File | `content/2018/es/es_50k.txt` — Spanish, OpenSubtitles 2018, top 50k word forms by count |
| URL | `https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/es/es_50k.txt` |
| Retrieved | 2026-08-17 |

## The licence

The repository's `LICENSE`, read at retrieval time from
`https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/LICENSE`, is
the **MIT License** (Copyright (c) 2016 Hermit Dave) — full permissive text,
"Permission is hereby granted, free of charge, ... to use, copy, modify, merge,
publish, distribute, sublicense, and/or sell copies of the Software ...". This is
**not** CC BY-SA, which is what the rest of this pipeline's open-data inputs
carry and what was expected going in.

MIT is not CC-BY-SA-incompatible — it carries no non-commercial or
no-derivatives restriction, no share-alike obligation, and explicitly permits
sublicensing under different terms — so nothing about this licence threatens the
bundle's single-licence CC BY-SA 4.0 status. See
[`docs/legal/BUNDLE_LICENSE.md`](BUNDLE_LICENSE.md) for that status. The point is
moot in practice anyway: see below.

## What this feeds

`es_50k.txt` is a dev-time input only. The raw file is never bundled, copied
into `app/assets/`, or otherwise redistributed. It feeds two dev-time
computations, both in the pipeline's inventory stage (`inventory.py`): the
`freq_global` rank column on every lemma (a derived integer, not the source
text) and which new lemmas enter the bundle's inventory at all (a selection of
Spanish words — facts, not the corpus text). Same posture as the ODbL
`lemmatization-lists` input already documented in
`tools/dictionary-pipeline/README.md`: nothing of the source material itself
reaches the shipped `dictionary.sqlite`, so the bundle stays single-licence
CC BY-SA 4.0 regardless of this input's own licence.

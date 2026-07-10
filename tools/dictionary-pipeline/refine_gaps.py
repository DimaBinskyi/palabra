#!/usr/bin/env python3
"""Isolate GENUINE new content lemmas from the clean-gap list.

Buckets each clean gap:
  - folded    : inflected form of a lemma already in the built dictionary (fold freq, not new)
  - fragment  : no real Spanish morphology (michmech unknown) -> OCR line-split junk
  - grammar   : linguistic meta-terminology from exercises
  - new       : a genuine new content lemma worth LLM translation

Outputs new_lemmas.tsv (lemma<TAB>freq) + prints bucket counts and top new lemmas.
"""
import os, json
from collections import defaultdict

BASE = "/Users/admin/Downloads/Palabra_build"
DICT = os.path.join(BASE, "dict_ru.jsonl")
LEMMA_LIST = os.path.join(BASE, "lemmatization-es.txt")
CLEAN = os.path.join(BASE, "clean_gaps.tsv")

META = set("""
pretérito preterito indefinido imperfecto imperativo imperativos subjuntivo indicativo
perfecto pluscuamperfecto masculino femenino masculinos femeninos plural singular
reflexivo reflexivos demostrativo demostrativos posesivo posesivos interrogativo interrogativos
superlativo superlativos comparativo impersonal impersonales regular regulares irregular irregulares
conj prep pron adv adj vocal vocales consonante consonantes sujeto predicado directo indirecto
gentilicio gentilicios ordinal ordinales cardinal cardinales temporal temporales marcador marcadores
sustantivo adjetivo adverbio verbo pronombre articulo determinante genero numero
esdrújula esdrújulas aguda agudas llana llanas diptongo hiato tilde acentuación
indeterminado indeterminados determinado determinados posesión concordancia perífrasis
subordinada subordinadas
""".split())

def load_michmech():
    f2l, lemset = {}, set()
    with open(LEMMA_LIST, encoding="utf-8-sig") as fh:
        for line in fh:
            p = line.rstrip("\n").split("\t")
            if len(p) == 2 and p[0] and p[1]:
                lemma, form = p[0].strip().lower(), p[1].strip().lower()
                f2l.setdefault(form, lemma); lemset.add(lemma)
    return f2l, lemset

def main():
    D = set()
    with open(DICT, encoding="utf-8") as fh:
        for line in fh:
            D.add(json.loads(line)["word"])
    f2l, lemset = load_michmech()

    buckets = defaultdict(int)
    new_freq = defaultdict(int)
    folded_freq = defaultdict(int)
    with open(CLEAN, encoding="utf-8") as fh:
        for line in fh:
            w, c = line.rstrip("\n").split("\t"); c = int(c)
            L = f2l.get(w) or (w if w in lemset else None)
            if L is None:
                buckets["fragment"] += 1
            elif L in D:
                buckets["folded"] += 1; folded_freq[L] += c
            elif L in META or w in META:
                buckets["grammar"] += 1
            else:
                buckets["new"] += 1; new_freq[L] += c

    new_sorted = sorted(new_freq.items(), key=lambda x: -x[1])
    with open(os.path.join(BASE, "new_lemmas.tsv"), "w", encoding="utf-8") as out:
        for w, c in new_sorted:
            out.write(f"{w}\t{c}\n")

    print(f"clean gaps buckets: {dict(buckets)}")
    print(f"distinct NEW lemmas: {len(new_sorted)}")
    for thr in (2,3,5):
        print(f"   new freq>={thr}: {sum(1 for _,c in new_sorted if c>=thr)}")
    print(f"folded forms map to {len(folded_freq)} existing dict lemmas (coverage bonus)")
    print(f"\ntop 60 GENUINE new lemmas to translate:")
    for w, c in new_sorted[:60]:
        print(f"  {c:4d}  {w}")

if __name__ == "__main__":
    main()

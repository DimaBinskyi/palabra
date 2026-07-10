#!/usr/bin/env python3
"""Palabra dev-time dictionary build v2 (es->ru) — accurate lemmatization.

Fixes the michmech noun->verb over-collapse by lemmatizing through ru-Wiktionary's
OWN forms first, using michmech only as a fallback and only when its result is a
real ru-Wiktionary headword. Every resolved lemma therefore has a ru gloss.

Resolution priority for each corpus surface form:
  1. form is itself a ru-Wiktionary headword         -> that headword
  2. form is listed in some headword's `forms`        -> that headword
  3. michmech lemma exists AND is a ru-Wikt headword  -> michmech lemma
  4. otherwise                                        -> unresolved (true gap/junk)

Outputs:
  dict_ru.jsonl    final glossed dictionary {word, freq, pos, glosses[], ipa}
  gaps_true.tsv    unresolved corpus words w/ freq (real OOV -> LLM fill or drop)
"""
import os, json
from collections import defaultdict

BASE = "/Users/admin/Downloads/Palabra_build"
RU = os.path.join(BASE, "ru_wikt_es.jsonl")
LEMMA_LIST = os.path.join(BASE, "lemmatization-es.txt")
CANDIDATES = os.path.join(BASE, "candidates.tsv")

def load_ru():
    by_word = defaultdict(list)
    form2head = {}
    with open(RU, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            d = json.loads(line)
            w = (d.get("word") or "").strip().lower()
            if not w:
                continue
            glosses = []
            for s in d.get("senses", []):
                for g in s.get("glosses", []) or []:
                    if g:
                        glosses.append(g)
            ipa = ""
            for snd in d.get("sounds", []) or []:
                if snd.get("ipa"):
                    ipa = snd["ipa"]; break
            by_word[w].append({"pos": d.get("pos", ""), "glosses": glosses, "ipa": ipa})
            form2head.setdefault(w, w)  # headword maps to itself
            for f in d.get("forms", []) or []:
                fv = (f.get("form") or "").strip().lower()
                if fv and fv not in form2head:
                    form2head[fv] = w
    return by_word, form2head

def load_michmech():
    form2lemma = {}
    with open(LEMMA_LIST, encoding="utf-8-sig") as fh:
        for line in fh:
            parts = line.rstrip("\n").split("\t")
            if len(parts) != 2:
                continue
            lemma, form = parts[0].strip().lower(), parts[1].strip().lower()
            if lemma and form:
                form2lemma.setdefault(form, lemma)
    return form2lemma

def main():
    ru, form2head = load_ru()
    mich = load_michmech()
    print(f"ru-Wikt headwords {len(ru)}, ru-Wikt forms indexed {len(form2head)}, michmech forms {len(mich)}")

    resolved = defaultdict(int)
    src_counts = defaultdict(int)  # how each token resolved
    gaps = defaultdict(int)

    with open(CANDIDATES, encoding="utf-8") as fh:
        for line in fh:
            w, c = line.rstrip("\n").split("\t"); c = int(c)
            if w in ru:
                resolved[w] += c; src_counts["ru-headword"] += 1
            elif w in form2head:
                resolved[form2head[w]] += c; src_counts["ru-form"] += 1
            elif w in mich and mich[w] in ru:
                resolved[mich[w]] += c; src_counts["michmech->ru"] += 1
            else:
                gaps[w] += c; src_counts["unresolved"] += 1

    final = sorted(resolved.items(), key=lambda x: -x[1])
    built = []
    for w, f in final:
        all_gloss, ipa, poss = [], "", []
        for e in ru[w]:
            all_gloss.extend(e["glosses"]); poss.append(e["pos"])
            if not ipa and e["ipa"]:
                ipa = e["ipa"]
        built.append({"word": w, "freq": f,
                      "pos": "|".join(sorted(set(p for p in poss if p))),
                      "glosses": all_gloss[:6], "ipa": ipa})

    with open(os.path.join(BASE, "dict_ru.jsonl"), "w", encoding="utf-8") as out:
        for e in built:
            out.write(json.dumps(e, ensure_ascii=False) + "\n")
    gaps_sorted = sorted(gaps.items(), key=lambda x: -x[1])
    with open(os.path.join(BASE, "gaps_true.tsv"), "w", encoding="utf-8") as out:
        for w, f in gaps_sorted:
            out.write(f"{w}\t{f}\n")

    print(f"\nresolution breakdown (token types): {dict(src_counts)}")
    print(f"DISTINCT GLOSSED LEMMAS : {len(built)}")
    print(f"unresolved corpus words : {len(gaps_sorted)}  (OOV / junk / names)")
    print(f"\ntop 20 glossed lemmas:")
    for e in built[:20]:
        print(f"  {e['freq']:5d}  {e['word']:14s} [{e['pos']:>12s}]  {'; '.join(e['glosses'][:2])}")
    print(f"\ntop 25 unresolved (LLM-fill candidates or drop):")
    for w, f in gaps_sorted[:25]:
        print(f"  {f:5d}  {w}")

if __name__ == "__main__":
    main()

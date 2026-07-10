#!/usr/bin/env python3
"""Palabra dev-time lemmatization + validation (lightweight pass).

Uses michmech/lemmatization-lists (lemmatization-es.txt, format: lemma<TAB>form)
to collapse inflected surface forms from candidates.tsv into lemmas and validate
that each token is a real Spanish word. Tokens that are neither a known form nor a
known lemma (OCR noise, proper names, merged words) are dropped.

Output:
  - lemmas.tsv    lemma<TAB>total_freq<TAB>n_forms<TAB>forms   (desc by total_freq)
  - dropped.tsv   word<TAB>freq   (tokens that did not validate)
Prints a summary + top lemmas.
"""
import os
from collections import defaultdict

BASE = "/Users/admin/Downloads/Palabra_build"
LEMMA_LIST = os.path.join(BASE, "lemmatization-es.txt")
CANDIDATES = os.path.join(BASE, "candidates.tsv")

def load_lemmatizer():
    form2lemma = {}
    lemmas = set()
    with open(LEMMA_LIST, encoding="utf-8-sig") as fh:
        for line in fh:
            parts = line.rstrip("\n").split("\t")
            if len(parts) != 2:
                continue
            lemma, form = parts[0].strip().lower(), parts[1].strip().lower()
            if not lemma or not form:
                continue
            lemmas.add(lemma)
            # first mapping wins for ambiguous forms (e.g. "fue" -> ser/ir)
            form2lemma.setdefault(form, lemma)
    return form2lemma, lemmas

def main():
    form2lemma, lemmas = load_lemmatizer()
    print(f"lemmatizer loaded: {len(form2lemma)} forms, {len(lemmas)} lemmas")

    lemma_freq = defaultdict(int)
    lemma_forms = defaultdict(set)
    dropped = []
    in_forms = 0
    validated = 0

    with open(CANDIDATES, encoding="utf-8") as fh:
        for line in fh:
            w, c = line.rstrip("\n").split("\t")
            c = int(c)
            in_forms += 1
            if w in form2lemma:
                lemma = form2lemma[w]
            elif w in lemmas:
                lemma = w
            else:
                dropped.append((w, c))
                continue
            validated += 1
            lemma_freq[lemma] += c
            lemma_forms[lemma].add(w)

    lemmas_sorted = sorted(lemma_freq.items(), key=lambda x: -x[1])

    with open(os.path.join(BASE, "lemmas.tsv"), "w", encoding="utf-8") as out:
        for lemma, freq in lemmas_sorted:
            forms = ",".join(sorted(lemma_forms[lemma]))
            out.write(f"{lemma}\t{freq}\t{len(lemma_forms[lemma])}\t{forms}\n")
    with open(os.path.join(BASE, "dropped.tsv"), "w", encoding="utf-8") as out:
        for w, c in sorted(dropped, key=lambda x: -x[1]):
            out.write(f"{w}\t{c}\n")

    print(f"candidate forms in   : {in_forms}")
    print(f"validated (real)     : {validated}")
    print(f"dropped (noise/names): {len(dropped)}  ({100*len(dropped)//max(in_forms,1)}%)")
    print(f"DISTINCT LEMMAS OUT  : {len(lemmas_sorted)}")
    print(f"\ntop 40 lemmas (lemma / total-freq / #forms):")
    for lemma, freq in lemmas_sorted[:40]:
        print(f"  {freq:5d}  {lemma:16s} [{len(lemma_forms[lemma])} forms]")
    print(f"\nsample of dropped high-freq (should be meta/OCR, inspect):")
    for w, c in sorted(dropped, key=lambda x: -x[1])[:20]:
        print(f"  {c:4d}  {w}")

if __name__ == "__main__":
    main()

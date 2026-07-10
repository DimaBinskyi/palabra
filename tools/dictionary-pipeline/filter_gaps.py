#!/usr/bin/env python3
"""Filter the true-gap list down to real words worth LLM translation.

Drops proper names (tokens that never appear lowercase in the OCR text),
OCR junk (too short / no vowel / known abbreviations). Emits a clean list.
"""
import os, re, glob
from collections import defaultdict

BASE = "/Users/admin/Downloads/Palabra_build"
OCR_DIR = os.path.join(BASE, "ocr")
GAPS = os.path.join(BASE, "gaps_true.tsv")

VOWELS = set("aeiouáéíóúü")
JUNK = {"adj","ud","uds","sr","sra","ej","pag","pág","num","núm","tel","etc",
        "com","www","http","https","vk","pdf","cd","tv"}

def case_stats():
    low = defaultdict(int); cap = defaultdict(int)
    for f in glob.glob(os.path.join(OCR_DIR, "*.txt")):
        with open(f, encoding="utf-8", errors="replace") as fh:
            txt = re.sub(r"=+\s*PAGE\s*\d+\s*=+", " ", fh.read())
        for tok in re.findall(r"[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{2,}", txt):
            lw = tok.lower()
            if tok[0].isupper():
                cap[lw] += 1
            else:
                low[lw] += 1
    return low, cap

def main():
    low, cap = case_stats()
    clean, names, junk = [], [], []
    with open(GAPS, encoding="utf-8") as fh:
        for line in fh:
            w, c = line.rstrip("\n").split("\t"); c = int(c)
            if len(w) < 3 or w in JUNK or not any(ch in VOWELS for ch in w):
                junk.append((w, c)); continue
            # proper-noun heuristic: appears in text but (almost) never lowercase
            if low.get(w, 0) == 0 and cap.get(w, 0) > 0:
                names.append((w, c)); continue
            clean.append((w, c))
    clean.sort(key=lambda x: -x[1])
    for name, lst in [("clean_gaps.tsv", clean), ("gap_names.tsv", names), ("gap_junk.tsv", junk)]:
        with open(os.path.join(BASE, name), "w", encoding="utf-8") as out:
            for w, c in sorted(lst, key=lambda x: -x[1]):
                out.write(f"{w}\t{c}\n")

    print(f"gaps in            : {sum(1 for _ in open(GAPS, encoding='utf-8'))}")
    print(f"-> dropped names   : {len(names)}")
    print(f"-> dropped junk    : {len(junk)}")
    print(f"-> CLEAN real gaps : {len(clean)}")
    for thr in (2,3,5):
        print(f"     clean freq>={thr}: {sum(1 for _,c in clean if c>=thr)}")
    print(f"\nclean gaps, freq>=3 (these get LLM-translated):")
    for w, c in [x for x in clean if x[1] >= 3]:
        print(f"  {c:4d}  {w}")

if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Palabra dev-time word extraction.

Reads OCR text (one .txt per book), tokenizes Spanish words, counts frequency
across the corpus, and emits:
  - all_words.tsv       every alphabetic token (len>=2), word<TAB>count, desc
  - candidates.tsv      same minus trivial function words (the learner candidates)
Also prints a summary (totals + top candidates).

Ranking = in-corpus frequency (how often a word appears across the textbooks),
which for A1/A2 books approximates "what a beginner meets most". Real
noise-filtering / lemmatization happens later against the dictionary pack.
"""
import sys, re, glob, os, unicodedata
from collections import Counter

OCR_DIR = "/Users/admin/Downloads/Palabra_build/ocr"
OUT_DIR = "/Users/admin/Downloads/Palabra_build"

# Trivial Spanish function words a learner already knows — filtered from candidates
# (kept in all_words.tsv so nothing is truly lost).
STOP = set("""
el la los las un una unos unas lo al del
de a en y o u que qué como cómo cuando cuándo donde dónde porque por para
se me te le les nos os su sus mi mis tu tus mí ti si sí no ni
es son era eran ser soy eres somos sois estar está están estoy
he ha han has hay muy más menos también tampoco pero sino aunque
con sin sobre entre hasta desde hacia según durante ante bajo tras
este esta estos estas ese esa esos esas aquel aquella esto eso aquello
yo tú él ella ellos ellas usted ustedes vosotros nosotros
qué cual cuál cuales cuáles quien quién quienes
uno dos tres cuatro cinco seis siete ocho nueve diez
""".split())

def tokenize(text):
    # strip our own OCR page markers ("===== PAGE 12 =====") so "page" doesn't leak
    text = re.sub(r"=+\s*page\s*\d+\s*=+", " ", text, flags=re.I)
    # keep Spanish letters only; lowercase
    text = text.lower()
    return re.findall(r"[a-záéíóúüñ]{2,}", text)

def main():
    files = sys.argv[1:] or sorted(glob.glob(os.path.join(OCR_DIR, "*.txt")))
    if not files:
        print("no OCR files found", file=sys.stderr); sys.exit(1)
    counts = Counter()
    per_book = {}
    total_tokens = 0
    for f in files:
        with open(f, encoding="utf-8", errors="replace") as fh:
            toks = tokenize(fh.read())
        total_tokens += len(toks)
        counts.update(toks)
        per_book[os.path.basename(f)] = len(set(toks))

    all_items = counts.most_common()
    candidates = [(w, c) for w, c in all_items if w not in STOP]

    with open(os.path.join(OUT_DIR, "all_words.tsv"), "w", encoding="utf-8") as out:
        for w, c in all_items:
            out.write(f"{w}\t{c}\n")
    with open(os.path.join(OUT_DIR, "candidates.tsv"), "w", encoding="utf-8") as out:
        for w, c in candidates:
            out.write(f"{w}\t{c}\n")

    print(f"books processed      : {len(files)}")
    for b, u in per_book.items():
        print(f"  - {b}: {u} unique")
    print(f"total tokens         : {total_tokens}")
    print(f"unique words (all)   : {len(all_items)}")
    print(f"unique candidates    : {len(candidates)}  (after removing {len(STOP)} function words)")
    print(f"\ntop 40 candidates (word / corpus-frequency):")
    for w, c in candidates[:40]:
        print(f"  {c:5d}  {w}")

if __name__ == "__main__":
    main()

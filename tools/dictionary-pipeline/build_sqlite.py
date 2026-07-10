#!/usr/bin/env python3
"""Package the es->ru dictionary into a read-only dictionary.sqlite bundle.

Merges open-data entries (dict_ru.jsonl) + ai-filled entries (ai_fill.tsv),
ranks by corpus frequency, and writes a schema aligned with DATA_MODEL.md
(lemma + sense), plus a meta/manifest table. Also emits seed_inbox.tsv — the
starting Inbox candidate list (every bundled lemma came from the textbooks).
"""
import os, json, sqlite3

BASE = "/Users/admin/Downloads/Palabra_build"
DICT = os.path.join(BASE, "dict_ru.jsonl")
AIFILL = os.path.join(BASE, "ai_fill.tsv")
CAND = os.path.join(BASE, "candidates.tsv")
DB = os.path.join(BASE, "dictionary.sqlite")

def corpus_freq():
    f = {}
    with open(CAND, encoding="utf-8") as fh:
        for line in fh:
            w, c = line.rstrip("\n").split("\t"); f[w] = int(c)
    return f

def main():
    cf = corpus_freq()
    entries = {}  # word -> dict

    with open(DICT, encoding="utf-8") as fh:
        for line in fh:
            e = json.loads(line)
            entries[e["word"]] = {
                "word": e["word"], "pos": e.get("pos", ""), "ipa": e.get("ipa", ""),
                "glosses": e.get("glosses", []), "freq": e.get("freq", 0),
                "data_source": "open-data",
            }

    with open(AIFILL, encoding="utf-8") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if not line:
                continue
            w, pos, gloss = line.split("\t")
            w = w.strip().lower()
            if w in entries:
                continue  # open-data wins
            entries[w] = {"word": w, "pos": pos, "ipa": "",
                          "glosses": [gloss], "freq": cf.get(w, 1),
                          "data_source": "ai-filled"}

    ordered = sorted(entries.values(), key=lambda e: -e["freq"])

    if os.path.exists(DB):
        os.remove(DB)
    con = sqlite3.connect(DB)
    cur = con.cursor()
    cur.executescript("""
    CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT);
    CREATE TABLE lemma (
      id TEXT PRIMARY KEY, text TEXT, language TEXT, part_of_speech TEXT,
      ipa TEXT, frequency_rank INTEGER, data_source TEXT, in_seed INTEGER
    );
    CREATE TABLE sense (
      id TEXT PRIMARY KEY, lemma_id TEXT, gloss TEXT, order_index INTEGER,
      data_source TEXT
    );
    CREATE INDEX idx_lemma_text ON lemma(text);
    CREATE INDEX idx_sense_lemma ON sense(lemma_id);
    """)

    n_sense = 0
    for rank, e in enumerate(ordered, 1):
        lid = f"lem_{rank:05d}"
        cur.execute("INSERT INTO lemma VALUES (?,?,?,?,?,?,?,?)",
                    (lid, e["word"], "es", e["pos"], e["ipa"], rank, e["data_source"], 1))
        for i, g in enumerate(e["glosses"] or [""]):
            cur.execute("INSERT INTO sense VALUES (?,?,?,?,?)",
                        (f"{lid}_s{i}", lid, g, i, e["data_source"]))
            n_sense += 1

    n_open = sum(1 for e in ordered if e["data_source"] == "open-data")
    n_ai = sum(1 for e in ordered if e["data_source"] == "ai-filled")
    for k, v in [
        ("schema_version", "1"), ("lang", "es"), ("gloss_lang", "ru"),
        ("lemmas", str(len(ordered))), ("senses", str(n_sense)),
        ("open_data", str(n_open)), ("ai_filled", str(n_ai)),
        ("source", "es->ru: Russian Wiktionary via kaikki.org (Wiktextract), CC BY-SA; "
                   "frequency from Nuevo/en marcha A1-A2 textbooks; ai-filled glosses by LLM"),
        ("license", "CC BY-SA 4.0 (Wiktionary-derived data)"),
    ]:
        cur.execute("INSERT INTO meta VALUES (?,?)", (k, v))

    con.commit()

    # seed inbox candidate list (word, pos, gloss, freq, rank, source)
    with open(os.path.join(BASE, "seed_inbox.tsv"), "w", encoding="utf-8") as out:
        for rank, e in enumerate(ordered, 1):
            g = "; ".join(e["glosses"][:2]) if e["glosses"] else ""
            out.write(f"{e['word']}\t{e['pos']}\t{g}\t{e['freq']}\t{rank}\t{e['data_source']}\n")

    size = os.path.getsize(DB)
    print(f"dictionary.sqlite written: {size/1024:.0f} KB")
    print(f"  lemmas {len(ordered)}  (open-data {n_open}, ai-filled {n_ai})")
    print(f"  senses {n_sense}")
    print(f"seed_inbox.tsv: {len(ordered)} candidates")
    con.close()

if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Select the new-lemma inventory for bundle v3 from the open frequency list.

Reads es_50k.txt (OpenSubtitles word forms + counts) and folds each surface
form onto a lemma, drops junk, drops everything the bundle already has, and
emits:

  new_dict_ru.jsonl — new lemmas the dump can translate (word/pos/ipa/glosses)
  new_gaps.tsv      — new lemmas the dump cannot; AI fills these (ai_fill_v3.tsv)
  freq_global.tsv   — text -> global rank for EVERY lemma, old and new;
                      build_sqlite.py v3 reads this for lemma.freq_global

Resolution priority for each surface form (build_dict2.py's own two-step,
plus two corrections real data forced — see fold_counts() for where each
lives in code):

  1. form is a ru-Wiktionary headword or one of a headword's `forms`
     (form_to_lemma) -> that headword. UNLESS the headword's ONLY part of
     speech is verb (is_verb_only_entry) AND michmech independently folds
     this exact form onto a DIFFERENT, already-bundled verb: a few
     ru-Wiktionary entries describe a conjugated FORM in its own right
     rather than an independent word — "es"/"hay"/"soy"/"somos"/"he" each
     gloss as "form of ser/haber" — and would otherwise leak in as
     standalone new lemmas instead of folding onto ser/haber.
  2. michmech's resolved fallback (resolve_michmech — see below for how it
     arbitrates the Spanish list's own ambiguous (lemma, form) pairs),
     trusted only when the target is a validated ru-Wiktionary headword OR
     itself directly attested in the corpus. michmech's Spanish list is a
     MECHANICALLY generated regular-conjugation table: for an irregular verb
     form it doesn't recognise, it invents a plausible regular stem rather
     than reporting failure, e.g. "era"/"eran" (real forms of "ser") fold
     onto an invented infinitive "erar" that is never itself used — which
     would otherwise rank as a top-100 "word" by stolen frequency mass.
     build_dict2.py's own rule ("mich[w] in ru", wikt validation alone) is
     too strict here: it would also silently drop ~1600 real gap-worthy
     verbs (vengar, meter, considerar...) ru-Wiktionary just doesn't cover.
     Corpus attestation recovers those without trusting invented stems,
     because a real infinitive gets typed on its own in subtitles sometimes
     and an invented one never does.
  3. otherwise, the bare form itself — but only if ru-Wiktionary knows the
     word at all (filter_gaps' philosophy: unknown-everywhere means
     not-a-word for us).
  4. otherwise: dropped as noise (a name, a typo, non-Spanish text).

resolve_michmech() arbitrates the Spanish lemmatization list's OWN internal
ambiguity — it lists BOTH `ve\tves` and `ver\tves` for the surface form
"ves", and file order between the two carries no linguistic signal, just
whichever pattern the generator happened to emit first. It prefers a
candidate that is already a bundle lemma, then one ru-Wiktionary validates,
over the first guess in file order — plain first-line-wins had folded 133k
counts of "ves" onto a phantom lemma "ve" instead of the real verb "ver".

The cut: new lemmas stop when the total inventory (2920 + new) reaches
TARGET_TOTAL. Ranks are per lemma TEXT (the frequency list has no POS),
summed over the lemma's own inflected forms.

The self-test's leak-regression guard re-derives, for every new lemma,
whether its single largest-count contributing form is ALSO a michmech
candidate for an already-bundled lemma — the leak class priority 1 and
priority 2 above correct for — checked against the RAW (pre-resolve_michmech)
candidate list rather than the resolved dict, so a future regression in
resolve_michmech (or in the pos-exclusively-verb check) cannot mark its own
homework.

stdlib only. Self-tested: run with --selftest.
"""
import json, re, sqlite3, sys

import paths

TARGET_TOTAL = 9000          # old 2920 + ~6k new
MIN_FORM_COUNT = 5           # subtitle noise floor: hapax junk stays out

WORD_RE = re.compile(r"^[a-záéíóúüñ]+$")
#: Subtitle-corpus artifacts that pass the regex but are not Spanish lemmas.
STOP_JUNK = {
    "ok", "eh", "ah", "oh", "uh", "um", "mm", "hm", "ja", "jaja", "jajaja",
    "si",  # bare unaccented "si" the lemmatizer cannot place is noise here
}

#: Inflected forms / an infinitive+clitic combination / an unaccented
#: misspelling / a mis-POS-tagged participle that leaked past the fold guards
#: above and stood as free-standing "lemmas" of their own — a DIFFERENT
#: failure class from STOP_JUNK (that set is subtitle-corpus noise; this is
#: real Spanish that is nonetheless not itself a lemma):
#:   comporta, porta, dobla, salio — conjugated forms (3sg present/preterite)
#:     of comportar(se)/portar/doblar/salir, each with its own ru-Wiktionary
#:     headword entry that fold_counts() had no bundle lemma to fold onto
#:   ofenda                       — subjunctive present of ofender
#:   buscarla                     — the infinitive "buscar" plus the clitic
#:                                   pronoun "la", not a lemma in its own right
#:   bienaventurado                — an adjective/participle ("blessed") that
#:                                   ru-Wiktionary's own pos field mis-tags as
#:                                   verb-only, so is_verb_only_entry() cannot
#:                                   catch it via the fold-onto-bundle path
#: Found by the Task-7 verb-paradigm gate in build_all.sh: conjugate.py
#: correctly refuses to conjugate all seven, because none is a real
#: infinitive. Kept as its own set (not folded into STOP_JUNK) so the two
#: comments stay honest about why each word is here.
LEAKED_FORMS = {
    "comporta", "porta", "ofenda", "buscarla", "dobla", "salio",
    "bienaventurado",
}


def load_wikt():
    """(form -> lemma) index and (lemma -> entry) from the ru-Wiktionary dump.

    Same source and shape as build_dict2.py: an entry's own headword is a
    "form" of itself, and its `forms` list folds inflections onto it.
    """
    form_to_lemma = {}
    entries = {}
    with open(paths.require(paths.RU_WIKT), encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            d = json.loads(line)
            w = (d.get("word") or "").strip().lower()
            if not w or " " in w:
                continue
            pos = d.get("pos") or ""
            glosses = [
                s.get("glosses", [""])[0].strip()
                for s in d.get("senses") or [] if s.get("glosses")
            ]
            glosses = [g for g in glosses if g]
            e = entries.setdefault(w, {"word": w, "pos": set(), "ipa": "", "glosses": []})
            if pos:
                e["pos"].add(pos)
            if not e["ipa"]:
                for s in d.get("sounds") or []:
                    if s.get("ipa"):
                        e["ipa"] = s["ipa"]
                        break
            for g in glosses:
                if g not in e["glosses"]:
                    e["glosses"].append(g)
            form_to_lemma.setdefault(w, w)
            for f in d.get("forms") or []:
                ff = (f.get("form") or "").strip().lower()
                if ff and " " not in ff:
                    form_to_lemma.setdefault(ff, w)
    return form_to_lemma, entries


def is_verb_only_entry(wikt, form):
    """True if `form` has a ru-Wiktionary entry whose ONLY part of speech is
    verb — i.e. ru-Wiktionary does not independently vouch for it as any
    other kind of word ("para"/"sobre"/"dos"/"nos"/"asesino" all carry a
    second, non-verb pos and fail this check).

    Shared by fold_counts() (which prefers a michmech-to-bundle fold over
    such a self-entry) and the self-test's leak guard (which must use
    exactly the same rule, or the two can drift apart and the guard stops
    meaning anything).
    """
    e = wikt.get(form)
    return bool(e) and e["pos"] == {"verb"}


def load_michmech():
    """form -> [candidate lemmas], in file order.

    A handful of forms are ambiguous in michmech's own list — e.g. "ves" is
    listed both as `ve\tves` and `ver\tves` — and the file order between them
    carries no linguistic signal, just whichever pattern the generator hit
    first. Left as candidate lists; resolve_michmech() picks one once the
    bundle and ru-Wiktionary are available to judge with.
    """
    m = {}
    with open(paths.require(paths.LEMMA_LIST), encoding="utf-8-sig") as fh:
        for line in fh:
            parts = line.strip().split("\t")
            if len(parts) == 2:
                lemma, form = parts[0].lower(), parts[1].lower()
                cands = m.setdefault(form, [])
                if lemma not in cands:
                    cands.append(lemma)
    return m


def resolve_michmech(raw, wikt, old_texts):
    """Pick one lemma per form out of load_michmech()'s candidate lists.

    Plain first-line-wins let "ve\tves" beat "ver\tves" for no reason other
    than sort order in a mechanically generated file, folding 133k counts of
    "ves" onto a phantom lemma "ve" instead of the real verb "ver". Prefer a
    candidate that is already a bundle lemma (independently verified real and
    correctly identified) over one only ru-Wiktionary validates as a
    headword, over the first guess in file order.
    """
    out = {}
    for form, cands in raw.items():
        if len(cands) == 1:
            out[form] = cands[0]
            continue
        pick = next((c for c in cands if c in old_texts), None)
        if pick is None:
            pick = next((c for c in cands if c in wikt), None)
        out[form] = pick if pick is not None else cands[0]
    return out


def existing_bundle_lemmas():
    """Text set of the committed bundle's lemmas, via a read-only connection."""
    con = sqlite3.connect(f"file:{paths.require(paths.ASSET_DB)}?mode=ro", uri=True)
    texts = {t for (t,) in con.execute("SELECT text FROM lemma")}
    con.close()
    return texts


def load_filtered_forms():
    """(form, count) pairs from es_50k.txt that survive the junk filters."""
    filtered = []
    with open(paths.require(paths.FREQ_WORDS), encoding="utf-8") as fh:
        for line in fh:
            parts = line.strip().split(" ")
            if len(parts) != 2:
                continue
            form, count = parts[0].lower(), int(parts[1])
            if (count < MIN_FORM_COUNT or not WORD_RE.match(form)
                    or form in STOP_JUNK or form in LEAKED_FORMS):
                continue
            filtered.append((form, count))
    return filtered


def fold_counts(filtered_forms, form_to_lemma, wikt, michmech, old_texts):
    """Fold each (form, count) onto a lemma — see the module docstring for
    the four-tier resolution priority this implements.

    Returns (lemma_count, dominant_form): dominant_form[lemma] is the single
    largest-count form that fed it (not the cumulative winner, just enough to
    name a suspect), kept for the self-test's leak-regression guard.
    """
    attested = {form for form, _ in filtered_forms}
    lemma_count = {}
    dominant_form, dominant_count = {}, {}
    for form, count in filtered_forms:
        lemma = form_to_lemma.get(form)
        if lemma == form and is_verb_only_entry(wikt, form):
            alt = michmech.get(form)
            if alt and alt != form and alt in old_texts:
                lemma = alt
        if lemma is None:
            m = michmech.get(form)
            if m and (m in wikt or m in attested):
                lemma = m
        if lemma is None:
            # An unknown form only counts for itself if the dump knows the
            # word at all — otherwise it is a name or noise (filter_gaps'
            # philosophy: unknown-everywhere means not-a-word for us).
            lemma = form if form in wikt else None
        if lemma is None or len(lemma) < 2:
            continue
        if lemma in LEAKED_FORMS:
            # The load_filtered_forms() denylist only blocks a word that is
            # ITSELF the attested surface form. `bienaventurado` slipped past
            # it anyway: the corpus never attests the bare word, only its
            # plural `bienaventuradas`/`bienaventurados`, which michmech folds
            # onto the `bienaventurado` LEMMA (tier 2) — a different string
            # than the one denylisted. Checking the RESOLVED lemma here as
            # well closes that gap for any inflected surface form of a
            # denylisted word, present or future, not just the bare one.
            continue
        lemma_count[lemma] = lemma_count.get(lemma, 0) + count
        if count > dominant_count.get(lemma, -1):
            dominant_count[lemma] = count
            dominant_form[lemma] = form
    return lemma_count, dominant_form


def selftest(new_lemmas, old_texts, rank_of, dominant_form, raw_michmech, wikt, form_to_lemma):
    """Verify the invariants later stages assume, collecting every failure
    before reporting (mirrors build_sqlite.py's selftest_gender / examples.py's
    selftest, rather than aborting on the first assert)."""
    bad = []
    if len(set(new_lemmas)) != len(new_lemmas):
        bad.append("duplicate new lemma")
    collisions = set(new_lemmas) & old_texts
    if collisions:
        bad.append(f"new lemma collides with bundle: {sorted(collisions)[:5]}")
    missing_old = [w for w in old_texts if w not in rank_of]
    if missing_old:
        bad.append(f"old lemma missing a global rank: {missing_old[:5]}")
    missing_new = [w for w in new_lemmas if w not in rank_of]
    if missing_new:
        bad.append(f"new lemma missing a global rank: {missing_new[:5]}")
    ranks = sorted(rank_of.values())
    if ranks != list(range(1, len(ranks) + 1)):
        bad.append("global ranks not dense")

    # Regression guard for the es/hay/soy/somos/he/ve/nueva class of bug: a
    # new lemma's dominant contributing form should not turn out to be a
    # michmech candidate for an old-bundle lemma. Skipped only when
    # ru-Wiktionary itself independently vouches for the form as its own word
    # (is_verb_only_entry is False) — "para"/"sobre"/"dos"/"nos"/"asesino" are
    # genuinely both a real word AND a coincidental conjugated form of a
    # different verb; that is real homonymy, not a leak. Checked against the
    # RAW (pre-resolve_michmech) candidate list, not the resolved `michmech`
    # dict: querying the resolved dict would just be asking resolve_michmech
    # to grade its own homework — if resolve_michmech itself regressed to
    # first-line-wins, the resolved dict would silently agree with whatever
    # the fold loop already picked, and the guard could never fire.
    leaks = []
    for w in new_lemmas:
        f = dominant_form.get(w)
        if f is None:
            continue
        wikt_lemma = form_to_lemma.get(f)
        vouched = wikt_lemma is not None and not (
            wikt_lemma == f and is_verb_only_entry(wikt, f))
        if vouched:
            continue
        others = [c for c in raw_michmech.get(f, []) if c in old_texts and c != w]
        if others:
            leaks.append((w, f, others))
    if leaks:
        bad.append(f"new lemma's dominant form leaks from an old bundle lemma: {leaks[:5]}")

    for message in bad:
        print(f"  FAIL {message}")
    return not bad


def main(selftest_only=False):
    form_to_lemma, wikt = load_wikt()
    raw_michmech = load_michmech()
    old_texts = existing_bundle_lemmas()
    michmech = resolve_michmech(raw_michmech, wikt, old_texts)

    filtered_forms = load_filtered_forms()
    lemma_count, dominant_form = fold_counts(
        filtered_forms, form_to_lemma, wikt, michmech, old_texts)

    # 2. Global rank over EVERY lemma (old ones included — freq_global.tsv is
    #    the ONE source build_sqlite reads for the new column). An old lemma
    #    the subtitle corpus never saw ranks after everything it did see.
    ranked = sorted(lemma_count.items(), key=lambda kv: -kv[1])
    rank_of = {w: i for i, (w, _) in enumerate(ranked, 1)}
    unseen_old = sorted(t for t in old_texts if t not in rank_of)
    next_rank = len(ranked) + 1
    for t in unseen_old:
        rank_of[t] = next_rank
        next_rank += 1

    # 3. New inventory: most frequent lemmas not already in the bundle, cut at
    #    TARGET_TOTAL. Only dump-known or plausible words survived step 1.
    budget = TARGET_TOTAL - len(old_texts)
    new_lemmas = [w for w, _ in ranked if w not in old_texts][:budget]

    with_gloss, gaps = [], []
    for w in new_lemmas:
        e = wikt.get(w)
        if e and e["glosses"]:
            with_gloss.append({
                "word": w,
                "pos": "|".join(sorted(e["pos"])) or "unknown",
                "ipa": e["ipa"],
                # Capped at 4, not build_dict2.py's 6 — matches the plan's
                # reference implementation for this stage; changing the cap
                # would alter new_dict_ru.jsonl's content for no behavioral
                # reason here, so it is left as-is rather than aligned.
                "glosses": e["glosses"][:4],
            })
        else:
            gaps.append(w)

    if not selftest(new_lemmas, old_texts, rank_of, dominant_form, raw_michmech, wikt, form_to_lemma):
        raise SystemExit("ABORT: self-test failed, not writing the new-lemma inventory")
    print(f"self-test ok: {len(new_lemmas)} new lemmas "
          f"({len(with_gloss)} glossed, {len(gaps)} gaps), "
          f"{len(unseen_old)} old lemmas unseen by the corpus")
    if selftest_only:
        return

    paths.ensure_base()
    with open(paths.NEW_DICT_RU, "w", encoding="utf-8") as out:
        for e in with_gloss:
            out.write(json.dumps(e, ensure_ascii=False) + "\n")
    with open(paths.NEW_GAPS, "w", encoding="utf-8") as out:
        for w in gaps:
            out.write(w + "\n")
    with open(paths.FREQ_GLOBAL, "w", encoding="utf-8") as out:
        for w, r in sorted(rank_of.items(), key=lambda kv: kv[1]):
            out.write(f"{w}\t{r}\n")
    print(f"wrote {paths.NEW_DICT_RU.name}, {paths.NEW_GAPS.name}, {paths.FREQ_GLOBAL.name}")


if __name__ == "__main__":
    main(selftest_only="--selftest" in sys.argv)

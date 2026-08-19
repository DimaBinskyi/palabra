#!/usr/bin/env bash
# Rebuild the shipped dictionary bundle and put it where the app will actually
# find it.
#
# The last step is the point of this script. Every earlier version of the
# pipeline wrote dictionary.sqlite into the scratch build directory and stopped
# there, so a "rebuilt" bundle silently never reached app/assets/ and the app
# kept shipping the previous one.
#
# Assumes the upstream stages (OCR -> extract_words -> build_dict2) have already
# produced dict_ru.jsonl and candidates.tsv; see README.md.
#
# Usage: ./build_all.sh [--no-ship]
#   --no-ship  run every stage and every gate, but do not copy the built
#              bundle into app/assets/. Everything else is identical.
set -euo pipefail

cd "$(dirname "$0")"

BUILD_DIR="${PALABRA_BUILD:-$HOME/Downloads/Palabra_build}"
BUILT_DB="$BUILD_DIR/dictionary.sqlite"
ASSET_DIR="../../app/assets/dictionary"
ASSET_DB="$ASSET_DIR/dictionary.sqlite"

command -v sqlite3 >/dev/null || { echo "sqlite3 CLI is required"; exit 1; }

# --- validate committed/AI inputs --------------------------------------------
# Runs BEFORE build_sqlite.py on purpose: merge_ai.py checks the hand-committed
# and AI-generated TSVs (topics, levels, gap fills, sense fills, examples,
# tags) for structural problems — bad column counts, duplicate keys, missing
# levels, malformed «» spans — that would otherwise surface as a cryptic
# failure (or worse, a silent gap) deep inside build_sqlite.py.
echo "== validate ai data =="
python3 merge_ai.py

echo "== build_sqlite =="
python3 build_sqlite.py

# --- lemma id gate (append-aware) --------------------------------------------
# Lemma ids are POSITIONAL (`lem_00042` is whatever ranked 42nd). Sense ids,
# conjugation ids, example ids and — crucially — the rows already captured on
# the owner's device all derive from them. If a rebuild reshuffles the ranking,
# every one of those references silently points at a different word, and there
# is no server and no sync to repair it from.
#
# Bundle v3 makes this append-aware: the frozen prefix (the committed 2920
# textbook lemmas) must still be byte-identical, but new lemmas from
# inventory.py are allowed to append after it and to reorder freely AMONG
# THEMSELVES between rebuilds. So the gate compares the committed bundle
# against only the first COMMITTED rows of the freshly built one, in id order.
echo "== lemma id gate =="
if [ ! -f "$ASSET_DB" ]; then
  echo "FAIL: no committed bundle at $ASSET_DB to check ids against"
  exit 1
fi
LEMMA_SQL='SELECT id || char(9) || text FROM lemma ORDER BY id'
COMMITTED=$(sqlite3 "$ASSET_DB" 'SELECT COUNT(*) FROM lemma')
if ! diff <(sqlite3 "$ASSET_DB" "$LEMMA_SQL") \
          <(sqlite3 "$BUILT_DB" "$LEMMA_SQL LIMIT $COMMITTED") > /tmp/palabra_lemma_gate.diff; then
  echo "FAIL: lemma ids drifted from the committed bundle. First differences:"
  head -20 /tmp/palabra_lemma_gate.diff
  echo "(full diff: /tmp/palabra_lemma_gate.diff)"
  echo "Nothing was copied. Fix the inputs, or accept the drift deliberately and"
  echo "plan the data migration for already-captured words first."
  exit 1
fi
rm -f /tmp/palabra_lemma_gate.diff
BUILT=$(sqlite3 "$BUILT_DB" 'SELECT COUNT(*) FROM lemma')
echo "ok: $COMMITTED committed lemma ids unchanged, $((BUILT - COMMITTED)) appended"

echo "== conjugate =="
python3 conjugate.py

echo "== examples =="
python3 examples.py

# Fills in AI-generated examples for lemmas the ru-Wiktionary harvest left
# bare. Must run after examples.py: it only claims lemmas with no example row
# yet, so the open-data pass always gets first claim on a lemma.
echo "== ai examples =="
python3 ai_examples.py

# --- data gates ---------------------------------------------------------------
# Structural checks on the finished bundle, run once, right before the ship
# step. Each one names the shape of bundle that must never ship, not a
# tolerance to be tuned.
echo "== data gates =="
fail() { echo "FAIL: $1"; exit 1; }

[ "$(sqlite3 "$BUILT_DB" 'SELECT COUNT(*) FROM lemma WHERE level IS NULL OR level NOT IN ("A1","A2","B1","B2","C1","C2")')" = 0 ] \
  || fail "lemma without a valid level"

[ "$(sqlite3 "$BUILT_DB" 'SELECT COUNT(*) FROM lemma WHERE freq_global IS NULL')" = 0 ] \
  || fail "lemma without freq_global"

# Verb-paradigm gate: every lemma tagged as a verb should have a conjugation
# table. It does not, for a documented, closed set of 8 lemmas — and ONLY
# those 8. Each is a participle/finite-form leak (`hablado`, `fueron`, ...)
# that conjugate.py correctly refuses to conjugate (see its `Verb.valid`
# comment), and every one of them already shipped in bundle v2 under this
# exact (text, part_of_speech): dedupe identity for the app and for rows
# already captured on the owner's device is (language, text, part_of_speech),
# so RE-TAGGING these away from "verb" now would silently orphan whatever a
# user already captured under that key. That makes the pos wrong but frozen,
# not fixable from this script — hence the explicit, narrow exception list
# below rather than a blanket tolerance.
#   lem_00441 fueron   — 3pl preterite of ser/ir, leaked in as its own lemma
#   lem_00506 hablando — gerund of hablar, leaked in as its own lemma
#   lem_00614 vivido   — participle of vivir, leaked in as its own lemma
#   lem_00649 comido   — participle of comer, leaked in as its own lemma
#   lem_01246 debe     — 3sg present of deber, leaked in as its own lemma
#   lem_01619 hablado  — participle of hablar, leaked in as its own lemma
#   lem_01640 serán    — 3pl future of ser, leaked in as its own lemma
#   lem_01752 ama      — noun|verb; the verb sense is literally glossed
#                        "форма ... повелительного наклонения глагола amar"
#                        (an imperative form of amar), leaked in as its own
#                        lemma alongside the genuine noun "ama" (housekeeper)
#
# Deliberately NOT on this list: 7 more lemmas in the APPENDED inventory
# (lem_02921+) that fail the same check today — comporta/porta/ofenda/dobla/
# salio (ai_fill_v3.tsv glosses that literally say "form of comportar(se)" /
# "form of doblar" / "form of salir"), buscarla (buscar + the clitic "la"),
# and bienaventurado (an adjective/participle mis-tagged as a verb by the
# open-data extraction). Unlike the 8 above, these are OUR data, appended
# after the frozen prefix, and free to correct — so this gate is deliberately
# left to fail on them rather than quietly growing the exception list. See
# the build_all.sh Task 7 report for the investigation; the fix belongs in
# ai_fill_v3.tsv / the open-data extraction, not in this gate.
FROZEN_VERB_POS_EXCEPTIONS="'lem_00441','lem_00506','lem_00614','lem_00649','lem_01246','lem_01619','lem_01640','lem_01752'"
[ "$(sqlite3 "$BUILT_DB" "SELECT COUNT(*) FROM lemma l WHERE part_of_speech LIKE '%verb%'
     AND l.id NOT IN ($FROZEN_VERB_POS_EXCEPTIONS)
     AND NOT EXISTS (SELECT 1 FROM conjugation c WHERE c.lemma_id = l.id)")" = 0 ] \
  || fail "verb without a paradigm (beyond the 8 documented frozen exceptions)"

[ "$(sqlite3 "$BUILT_DB" 'SELECT COUNT(*) FROM lemma l WHERE in_seed = 1 AND NOT EXISTS
     (SELECT 1 FROM sense s WHERE s.lemma_id = l.id AND LENGTH(TRIM(s.gloss)) > 0)')" = 0 ] \
  || fail "in_seed lemma with no usable gloss (the 121 must be filled now)"

[ "$(sqlite3 "$BUILT_DB" 'SELECT COUNT(*) FROM example WHERE blank_start IS NOT NULL
     AND (blank_start < 0 OR blank_end <= blank_start OR blank_end > LENGTH(text))')" = 0 ] \
  || fail "example with impossible blank offsets"

for lv in a1 a2 b1 b2 c1 c2; do
  META=$(sqlite3 "$BUILT_DB" "SELECT value FROM meta WHERE key='count_level_$lv'")
  REAL=$(sqlite3 "$BUILT_DB" "SELECT COUNT(*) FROM lemma WHERE level = UPPER('$lv')")
  [ "$META" = "$REAL" ] || fail "meta count_level_$lv=$META but table says $REAL"
done
echo "ok: all data gates green"

# dictionary.sqlite is the only shipped artifact. seed_inbox.tsv stays in the
# build directory: it is a strictly lossier duplicate of the bundle (its gloss
# column is a ';'-join, so `ir` reads "идти; ехать" where the bundle has three
# separate senses), and the first-run import reads the bundle instead.
if [ "${1:-}" = "--no-ship" ]; then
  echo "== not shipped (--no-ship) =="
  echo "built bundle left at $BUILT_DB; app/assets/dictionary/ untouched"
else
  echo "== ship =="
  mkdir -p "$ASSET_DIR"
  cp "$BUILT_DB" "$ASSET_DB"
  ls -l "$ASSET_DB"
fi

echo "== meta =="
sqlite3 -header -column "$BUILT_DB" 'SELECT key, value FROM meta ORDER BY key'

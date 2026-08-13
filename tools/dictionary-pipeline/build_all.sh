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
set -euo pipefail

cd "$(dirname "$0")"

BUILD_DIR="${PALABRA_BUILD:-$HOME/Downloads/Palabra_build}"
BUILT_DB="$BUILD_DIR/dictionary.sqlite"
ASSET_DIR="../../app/assets/dictionary"
ASSET_DB="$ASSET_DIR/dictionary.sqlite"

command -v sqlite3 >/dev/null || { echo "sqlite3 CLI is required"; exit 1; }

echo "== build_sqlite =="
python3 build_sqlite.py

# --- lemma id gate -----------------------------------------------------------
# Lemma ids are POSITIONAL (`lem_00042` is whatever ranked 42nd). Sense ids,
# conjugation ids, example ids and — crucially — the rows already captured on
# the owner's device all derive from them. If a rebuild reshuffles the ranking,
# every one of those references silently points at a different word, and there
# is no server and no sync to repair it from. So: a rebuild may add columns and
# tables, but the (id, text) pairs must be identical to the bundle that is
# currently committed. Compare BEFORE anything is copied over it.
echo "== lemma id gate =="
if [ ! -f "$ASSET_DB" ]; then
  echo "FAIL: no committed bundle at $ASSET_DB to check ids against"
  exit 1
fi
LEMMA_SQL='SELECT id || char(9) || text FROM lemma ORDER BY id'
if ! diff <(sqlite3 "$ASSET_DB" "$LEMMA_SQL") <(sqlite3 "$BUILT_DB" "$LEMMA_SQL") > /tmp/palabra_lemma_gate.diff; then
  echo "FAIL: lemma ids drifted from the committed bundle. First differences:"
  head -20 /tmp/palabra_lemma_gate.diff
  echo "(full diff: /tmp/palabra_lemma_gate.diff)"
  echo "Nothing was copied. Fix the inputs, or accept the drift deliberately and"
  echo "plan the data migration for already-captured words first."
  exit 1
fi
rm -f /tmp/palabra_lemma_gate.diff
echo "ok: $(sqlite3 "$BUILT_DB" 'SELECT COUNT(*) FROM lemma') lemma ids unchanged"

echo "== conjugate =="
python3 conjugate.py

echo "== examples =="
python3 examples.py

# dictionary.sqlite is the only shipped artifact. seed_inbox.tsv stays in the
# build directory: it is a strictly lossier duplicate of the bundle (its gloss
# column is a ';'-join, so `ir` reads "идти; ехать" where the bundle has three
# separate senses), and the first-run import reads the bundle instead.
echo "== ship =="
mkdir -p "$ASSET_DIR"
cp "$BUILT_DB" "$ASSET_DB"
ls -l "$ASSET_DB"

echo "== meta =="
sqlite3 -header -column "$ASSET_DB" 'SELECT key, value FROM meta ORDER BY key'

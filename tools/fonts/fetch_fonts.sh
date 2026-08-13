#!/usr/bin/env bash
#
# Fetch (or verify) the bundled OFL fonts.
#
# The fonts are COMMITTED to app/assets/fonts/ and the app never downloads
# anything — `google_fonts` is permanently forbidden here because it fetches
# over HTTP on first use, which would break the product's hardest promise. This
# script exists so the committed bytes have a provenance anyone can re-derive:
# it pins an exact google/fonts commit and refuses any file whose sha256 does
# not match. It is DEV-TIME tooling and is never invoked by the app.
#
# Usage:
#   tools/fonts/fetch_fonts.sh          # verify, download only what is missing
#   tools/fonts/fetch_fonts.sh --check  # verify only, never write (for CI)
#
# Both files are VARIABLE fonts (opsz + wght). Literata ships a TRUE italic
# file: without it Flutter synthesises an oblique slant, and since every Spanish
# word in this app is italic, a fake slant would be visible on every screen.

set -euo pipefail

# google/fonts is a monorepo without releases, so the pin is a commit sha.
# Verified 2026-08-13: every sha256 below reproduces from this commit.
FONTS_COMMIT="73fc2ff52147e34a74804b500cf89ca219eac55d"
BASE_URL="https://raw.githubusercontent.com/google/fonts/${FONTS_COMMIT}"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEST="${REPO_ROOT}/app/assets/fonts"

# local name | upstream path (url-encoded) | sha256
ASSETS=(
  "Literata.ttf|ofl/literata/Literata%5Bopsz%2Cwght%5D.ttf|b41138c9373112f32abb589cc22e8674b06ed4048b0c513be922bdd26f274440"
  "Literata-Italic.ttf|ofl/literata/Literata-Italic%5Bopsz%2Cwght%5D.ttf|d483dfaeba9cbf4ce71d32a52ee65df82f7e35b15fff8d1011cdb242d1fcd465"
  "Inter.ttf|ofl/inter/Inter%5Bopsz%2Cwght%5D.ttf|29160a80ff49ddcab2c97711247e08b1fab27a484a329ce8b813d820dc559031"
  "OFL-Literata.txt|ofl/literata/OFL.txt|8742963604cd89dc81437811a850018fc03b2bfad686d7422c8235967c87614e"
  "OFL-Inter.txt|ofl/inter/OFL.txt|5b9321a4298cfeb6b34354164a1c3afc3db114569984c502b9b35d988fd58c57"
)

CHECK_ONLY=0
if [[ "${1:-}" == "--check" ]]; then
  CHECK_ONLY=1
elif [[ $# -gt 0 ]]; then
  echo "usage: $(basename "$0") [--check]" >&2
  exit 2
fi

sha256_of() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d' ' -f1
  else
    sha256sum "$1" | cut -d' ' -f1
  fi
}

mkdir -p "$DEST"
status=0

for entry in "${ASSETS[@]}"; do
  IFS='|' read -r name path want <<<"$entry"
  target="${DEST}/${name}"

  if [[ -f "$target" ]]; then
    got="$(sha256_of "$target")"
    if [[ "$got" == "$want" ]]; then
      echo "ok        ${name}"
      continue
    fi
    echo "MISMATCH  ${name}" >&2
    echo "          expected ${want}" >&2
    echo "          actual   ${got}" >&2
    status=1
    # A changed font file is either an upstream re-release or a corrupted
    # checkout. Both need a human: silently overwriting would hide a licence
    # or metric change inside an unrelated commit.
    continue
  fi

  if [[ "$CHECK_ONLY" -eq 1 ]]; then
    echo "MISSING   ${name}" >&2
    status=1
    continue
  fi

  echo "fetching  ${name}"
  tmp="$(mktemp)"
  curl -sfL -o "$tmp" "${BASE_URL}/${path}"
  got="$(sha256_of "$tmp")"
  if [[ "$got" != "$want" ]]; then
    rm -f "$tmp"
    echo "MISMATCH  ${name} after download — refusing to write" >&2
    echo "          expected ${want}" >&2
    echo "          actual   ${got}" >&2
    status=1
    continue
  fi
  mv "$tmp" "$target"
  chmod 644 "$target"
  echo "ok        ${name}"
done

exit "$status"

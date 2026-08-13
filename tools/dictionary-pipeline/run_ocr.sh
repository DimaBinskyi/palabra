#!/usr/bin/env bash
# Palabra dev-time OCR pipeline.
# Renders each scanned PDF page to a 300dpi grayscale PNG and OCRs it with
# Tesseract (Spanish). Output: one .txt per book under ocr/, plus per-page markers.
# Books are processed in parallel (one subshell each); pages within a book run
# sequentially so temp images never pile up.
set -u

SRC="${PALABRA_PDFS:-$HOME/Downloads/Palabra_PDFS}"
OUT="${PALABRA_BUILD:-$HOME/Downloads/Palabra_build}/ocr"
mkdir -p "$OUT"

ocr_book() {
  local pdf="$1"
  local base
  base="$(basename "$pdf" .pdf | tr ' /' '__')"
  local out="$OUT/${base}.txt"
  local pages
  pages="$(pdfinfo "$pdf" 2>/dev/null | awk '/^Pages:/{print $2}')"
  : > "$out"
  echo "[start] $base ($pages pages)"
  local tmp
  tmp="$(mktemp -d)"
  local p
  for p in $(seq 1 "$pages"); do
    pdftoppm -f "$p" -l "$p" -gray -r 300 -png "$pdf" "$tmp/pg" >/dev/null 2>&1
    local img
    img="$(ls "$tmp"/*.png 2>/dev/null | head -1)"
    if [ -n "$img" ]; then
      printf '\n===== PAGE %s =====\n' "$p" >> "$out"
      tesseract "$img" - -l spa >> "$out" 2>/dev/null
      rm -f "$tmp"/*.png
    fi
    if [ $((p % 20)) -eq 0 ]; then echo "[..] $base page $p/$pages"; fi
  done
  rm -rf "$tmp"
  local wc
  wc="$(wc -w < "$out" | tr -d ' ')"
  echo "[done] $base -> $out ($wc words)"
}

pids=()
for pdf in "$SRC"/*.pdf; do
  ocr_book "$pdf" &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done
echo "ALL OCR DONE"
ls -la "$OUT"

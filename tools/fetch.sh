#!/usr/bin/env bash
# tools/standing-orders fetch <order dir> --url U --linked-from P [--kind K] [--case-types T] [--title T]
#                             [--issued-by IDS] [--effective YYYY-MM-DD]
#   Download one order as served into <order dir>/original.<pdf|docx|html>, write text.txt with the pinned
#   extractor (data/policy.json), and write or update the order.org header (docs/SCHEMA.md): hashes, dates,
#   TEXT_TOOL, PAGES, ORDER_ID, COURT_ID, URL, LINKED_FROM and the given fields. Body sections are never touched.
# tools/standing-orders extract-text <order dir>: regenerate text.txt and its header fields from the original.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
die() { echo "$*" >&2; exit 2; }
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
cmd=$1; shift
[ $# -ge 1 ] || die "usage: tools/standing-orders $cmd <order dir> ..."
dir=${1%/}; shift
declare -A opt=()
while [ $# -gt 0 ]; do
  case "$1" in
    --url|--linked-from|--kind|--case-types|--title|--issued-by|--effective) [ $# -ge 2 ] || die "$1 needs a value"; opt[${1#--}]=$2; shift 2 ;;
    *) die "unknown option $1" ;;
  esac
done
# the court whose path is the longest prefix of dir, and the court-relative part
read -r alias cpath < <(jq -r --arg d "$dir/" '.courts | to_entries | map(select(.value.path as $p | $d | startswith($p + "/"))) | max_by(.value.path | length) // empty | "\(.key) \(.value.path)"' data/courts.json)
[ -n "${alias:-}" ] || die "SO-E402 $dir is not under a court folder (data/courts.json)"
under=${dir#"$cpath"/}
case "$under" in
  orders/*/*|judges/*/orders/*/*) die "SO-E403 $dir: one level too deep" ;;
  orders/?*) issuer_default=court ;;
  judges/?*/orders/?*) j=${under#judges/}; issuer_default=${j%%/*} ;;
  *) die "SO-E403 $dir: an order folder is <court>/orders/<slug> or <court>/judges/<id>/orders/<slug>" ;;
esac
mkdir -p "$dir"
org="$dir/order.org"
if [ "$cmd" = fetch ]; then
  [ -n "${opt[url]:-}" ] && [ -n "${opt[linked-from]:-}" ] || die "fetch needs --url and --linked-from"
  tmp="$dir/.download"
  # Use curl's default identity first, then identify our fetcher. A site that refuses us stays not surveyed.
  ok=0
  for ua in "" "standing-orders (+https://gitlab.com/davidawad/standing-orders)"; do
    sleep "${FETCH_DELAY:-2}"
    if [ -z "$ua" ]; then curl -fsSL --retry 2 --retry-delay 5 --retry-all-errors -o "$tmp" "${opt[url]}" && { ok=1; break; }
    else curl -fsSL --retry 2 --retry-delay 5 --retry-all-errors -A "$ua" -o "$tmp" "${opt[url]}" && { ok=1; break; }; fi
  done
  [ $ok = 1 ] || { rm -f "$tmp"; die "SO-E404 download failed: ${opt[url]} -- if the site needs a browser, save the file by hand as $dir/original.<ext> and run extract-text"; }
  case "$(head -c 5 "$tmp" | od -An -c | tr -d ' \n')" in
    %PDF*) ext=pdf ;;
    PK003004*) ext=docx ;;
    *) if head -c 4096 "$tmp" | tr 'A-Z' 'a-z' | grep -q '<html\|<!doctype html'; then ext=html; else rm -f "$tmp"; die "SO-E405 ${opt[url]} is not a PDF, DOCX or HTML page"; fi ;;
  esac
  rm -f "$dir"/original.*
  mv "$tmp" "$dir/original.$ext"
fi
orig=$(ls "$dir"/original.* 2>/dev/null | head -1)
[ -n "$orig" ] || die "SO-E101 $dir: no original.*"
ocr_used=0
case "$orig" in
  *.pdf)
    pdftotext -layout -enc UTF-8 "$orig" "$dir/text.txt"
    tool="pdftotext $(pdftotext -v 2>&1 | awk 'NR==1{print $3}')"
    pages=$(pdfinfo "$orig" | awk '/^Pages:/{print $2}')
    # A scan has no text layer, or only a CM/ECF filing stamp ("Case ... Document 1 Filed ... Page 1 of 2").
    # Under 200 non-space characters a page, render each page for Tesseract, and keep the OCR text only when
    # it reads more than twice what pdftotext did, so a short genuine text order keeps its text layer.
    layer=$(tr -d '[:space:]' < "$dir/text.txt" | wc -c)
    if [ "$layer" -lt $((200 * ${pages:-1})) ]; then
      if command -v tesseract >/dev/null 2>&1 && command -v pdftoppm >/dev/null 2>&1 && [ -n "$pages" ]; then
        ocr_tmp=$(mktemp -d "$dir/.ocr.XXXXXX")
        ocr_text="$ocr_tmp/text.txt"
        : > "$ocr_text"
        page=1
        while [ "$page" -le "$pages" ]; do
          pdftoppm -f "$page" -l "$page" -singlefile -r 300 -png "$orig" "$ocr_tmp/page" >/dev/null 2>&1
          tesseract "$ocr_tmp/page.png" stdout -l eng 2>/dev/null >> "$ocr_text"
          page=$((page + 1))
        done
        if [ "$(tr -d '[:space:]' < "$ocr_text" | wc -c)" -gt $((2 * layer)) ]; then
          mv "$ocr_text" "$dir/text.txt"
          tool="tesseract $(tesseract --version 2>&1 | awk 'NR==1{print $2}') via pdftoppm"
          ocr_used=1
        fi
        rm -rf "$ocr_tmp"
      fi
    fi
    ;;
  *.html|*.htm) pandoc -f html -t plain --wrap=none "$orig" -o "$dir/text.txt"; tool="pandoc $(pandoc --version | awk 'NR==1{print $2}')"; pages= ;;
  *.docx) pandoc -f docx -t plain --wrap=none "$orig" -o "$dir/text.txt"; tool="pandoc $(pandoc --version | awk 'NR==1{print $2}')"; pages= ;;
  *.txt) cp "$orig" "$dir/text.txt"; tool=copy; pages= ;;
  *) die "SO-E103 unsupported original $orig" ;;
esac
today=$(date -u +%F)
new_sha=$(sha "$orig")
old_sha=$( [ -f "$org" ] && awk '/^\* /{exit} /^:SHA256:/{print $2}' "$org" || true)
# key=value pairs to set in the header (empty value = keep if present, else create empty)
set_kv=(
  "ORDER_ID=$alias/$under" "COURT_ID=$alias" "SHA256=$new_sha" "TEXT_SHA256=$(sha "$dir/text.txt")" "TEXT_TOOL=$tool"
  "PAGES=$pages" "CHECKED=$today"
)
[ "$old_sha" = "$new_sha" ] || set_kv+=("RETRIEVED=$today")
[ -n "${opt[url]:-}" ] && set_kv+=("URL=${opt[url]}")
[ -n "${opt[linked-from]:-}" ] && set_kv+=("LINKED_FROM=${opt[linked-from]}")
[ -n "${opt[kind]:-}" ] && set_kv+=("KIND=${opt[kind]}")
[ -n "${opt[case-types]:-}" ] && set_kv+=("CASE_TYPES=${opt[case-types]}")
[ -n "${opt[issued-by]:-}" ] && set_kv+=("ISSUED_BY=${opt[issued-by]}")
[ -n "${opt[effective]:-}" ] && set_kv+=("EFFECTIVE=${opt[effective]}")
if [ ! -f "$org" ]; then
  printf '#+TITLE: %s\n:PROPERTIES:\n:ORDER_ID:\n:KIND:\n:COURT_ID:\n:ISSUED_BY: %s\n:CASE_TYPES:\n:URL:\n:LINKED_FROM:\n:RETRIEVED: %s\n:CHECKED:\n:SHA256:\n:TEXT_SHA256:\n:TEXT_TOOL:\n:PAGES:\n:EFFECTIVE:\n:REVISED:\n:STATUS: current\n:SUPERSEDES:\n:EXTRACTED_BY:\n:VERIFIED_BY:\n:REVIEWED_BY:\n:END:\n\n* Summary\n\n* Rules\n\n* Verification\n' \
    "${opt[title]:-}" "${opt[issued-by]:-$issuer_default}" "$today" > "$org"
fi
printf '%s\n' "${set_kv[@]}" | awk -v title="${opt[title]:-}" '
  NR == FNR { i = index($0, "="); want[substr($0, 1, i - 1)] = substr($0, i + 1); order[++n] = substr($0, 1, i - 1); next }
  /^#\+TITLE:/ && title != "" && !body { print "#+TITLE: " title; next }
  /^\* / { body = 1 }
  !body && /^:END:$/ && inhead { for (k = 1; k <= n; k++) if (!(order[k] in seen)) print ":" order[k] ": " want[order[k]]; inhead = 0; print; next }
  !body && /^:PROPERTIES:$/ { inhead = 1; print; next }
  inhead && match($0, /^:[A-Z0-9_]+:/) { k = substr($0, 2, RLENGTH - 2); if (k in want) { seen[k] = 1; v = want[k]; print (v == "" ? ":" k ":" : ":" k ": " v); next } }
  { print }' - "$org" > "$org.tmp" && mv "$org.tmp" "$org"
if [ "$ocr_used" = 1 ]; then
  # Clear only the extraction placeholder that explicitly says OCR is needed.
  sed -i '/^:NO_RULES: text unreadable, needs OCR$/d' "$org"
fi
echo "$alias/$under"

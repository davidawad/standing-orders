#!/usr/bin/env bash
# tools/standing-orders verify <unit>: the gate a unit must pass before it lands (docs/SYSTEM.md "Units").
# Prints one finding per line, `SO-E<nnn> <file>: <what> -- fix: <how>`, then VERIFY OK <unit> or exits 1.
#   survey:<court> | refresh:<court>: write-set; roster.json (every sitting judge confirmed on the court's site, and
#     with orders or a confirmed none_published); sources.json; every order folder's header, hashes and text.
#   extract:<order> | verify:<order>: tools/verify-order.sh (write-set, frozen header, tools/bend/check.bend).
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
unit=${1:-}; [ -n "$unit" ] || { echo "usage: tools/standing-orders verify <unit>" >&2; exit 2; }
kind=${unit%%:*}; id=${unit#*:}
tmp=$(mktemp -d) || { echo "verify: cannot make a temp dir" >&2; exit 2; }
trap 'rm -rf "$tmp"' EXIT
n=0
f() { echo "$1"; n=$((n + 1)); }
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
isdate() { [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; }
case "$kind" in
  survey|refresh) ;;
  extract|verify) exec "$(dirname "$0")/verify-order.sh" "$kind" "$id" ;;
  *) echo "SO-E003 bad unit $unit -- fix: survey:<court>" >&2; exit 2 ;;
esac
path=$(jq -r --arg a "$id" '.courts[$a].path // empty' data/courts.json)
[ -n "$path" ] || { echo "SO-E001 unknown court $id" >&2; exit 2; }
mapfile -t child_paths < <(jq -r --arg p "$path" '.courts[]?.path | select(startswith($p + "/"))' data/courts.json)
owned_path() {
  local file=$1 child
  for child in "${child_paths[@]}"; do
    [[ "$file" == "$child/"* ]] && return 1
  done
  return 0
}

# 1. write-set
base=$(git merge-base HEAD "${SO_BASE:-origin/master}")
{ git diff --name-only --no-renames "$base"; git ls-files --others --exclude-standard; } | sort -u | while read -r file; do
  rel=${file#"$path"/}
  ok=0
  if [ "$rel" != "$file" ]; then
    # A nested court owns its subtree; a parent unit must ignore its files.
    owned_path "$file" || continue
    case "$rel" in
      roster.json|sources.json) ok=1 ;;
      orders/*/*/*|judges/*/orders/*/*/*) ok=0 ;;
      orders/*/order.org|orders/*/text.txt|orders/*/original.*) ok=1 ;;
      judges/*/orders/*/order.org|judges/*/orders/*/text.txt|judges/*/orders/*/original.*) ok=1 ;;
    esac
  fi
  [ $ok = 1 ] || echo "SO-E001 $file: $unit may not write this file -- fix: revert it (generated files such as judge.org, README.md, STATUS.md, data/* are made on master)"
done > "$tmp/writeset"
while read -r l; do f "$l"; done < "$tmp/writeset"

# 2. roster.json
roster="$path/roster.json"
if ! jq -e . "$roster" >/dev/null 2>&1; then
  f "SO-E201 $roster: missing or not JSON -- fix: restore it from master and edit by hand"
else
  order_orgs=()
  while IFS= read -r -d '' org; do
    owned_path "$org" && order_orgs+=("$org")
  done < <(find "$path" -path '*/orders/*' -name order.org -print0 2>/dev/null)
  orders_issuers=$(awk 'FNR == 1 { h = 1 } /^\* / { h = 0 } h && /^:ISSUED_BY:/ { sub(/^:ISSUED_BY:[ \t]*/, ""); print }' "${order_orgs[@]}" 2>/dev/null | tr ' ' '\n' | sort -u | jq -R -s 'split("\n") | map(select(length > 0))')
  jq -r --arg a "$id" --arg file "$roster" --argjson issuers "$orders_issuers" '
    def isdate: type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$");
    def url: type == "string" and test("^https?://");
    (if .schema != "standing-orders.roster/1" or .court_id != $a then "SO-E202 \($file): schema or court_id wrong -- fix: \"schema\": \"standing-orders.roster/1\", \"court_id\": \"\($a)\"" else empty end),
    ([.judges[].id] | group_by(.) | map(select(length > 1) | .[0]) | .[] | "SO-E203 \($file): duplicate judge id \(.) -- fix: one entry per judge"),
    ([.judges[] | .chambers.case_initials[]?] | group_by(.) | map(select(length > 1) | .[0]) | .[] | "SO-E207 \($file): case initials \(.) used twice -- fix: initials are unique within a court"),
    (.judges[] | . as $j | "judge \(.id)" as $w |
      (if (.id | test("^([0-9]+|new)-[a-z0-9]+(-[a-z0-9]+)*$")) | not then "SO-E203 \($file): \($w): id is not <person_id>-<slug> or new-<slug>" else empty end),
      (if (.name_last // "") == "" or ((.positions // []) | length) == 0 then "SO-E204 \($file): \($w): needs name_last and at least one position (CourtListener field names)" else empty end),
      (if (.service | IN("active", "senior", "recalled", "unknown")) | not then "SO-E205 \($file): \($w): service must be active|senior|recalled|unknown" else empty end),
      (if (.status | IN("sitting", "left")) | not then "SO-E205 \($file): \($w): status must be sitting|left" else empty end),
      ((.chambers.case_initials // [])[] | select(test("^[A-Z]{2,4}$") | not) | "SO-E206 \($file): \($w): case initials \(.) are not 2-4 capitals"),
      (if .chambers.none_published != null and ((.chambers.none_published.checked | isdate | not) or ((.chambers.none_published.pages // []) | length) == 0)
        then "SO-E208 \($file): \($w): none_published needs checked (YYYY-MM-DD) and the pages checked" else empty end),
      (if .chambers.unreachable != null and (((.chambers.unreachable.url | url) | not) or ((.chambers.unreachable.reason | type) != "string") or ((.chambers.unreachable.reason | length) == 0) or ((.chambers.unreachable.checked | isdate) | not))
        then "SO-E209 \($file): \($w): unreachable needs url, reason and checked (YYYY-MM-DD) -- fix: record the linked order that could not be saved" else empty end),
      (if .chambers.unreachable != null and .chambers.none_published != null then "SO-E215 \($file): \($w): unreachable and none_published conflict -- fix: remove none_published when a linked order is known" else empty end),
      (if .status == "left" then
         (if (.provenance.left_evidence | url) | not then "SO-E210 \($file): \($w): status left needs provenance.left_evidence (the URL showing it)" else empty end)
       else
         (if ((.provenance.confirmed | isdate) and (.provenance.confirmed_url | url)) | not then "SO-E211 \($file): \($w): not confirmed on the court'"'"'s site -- fix: set provenance.confirmed (today) and provenance.confirmed_url, or status left with left_evidence" else empty end),
         (if (($issuers | index($j.id)) == null) and .chambers.none_published == null and .chambers.unreachable == null then "SO-E212 \($file): \($w): no orders and no none_published or unreachable order -- fix: fetch the judge'"'"'s orders, or set chambers.none_published with every page you checked" else empty end),
         (if (($issuers | index($j.id)) != null) and .chambers.none_published != null then "SO-E214 \($file): \($w): has orders and none_published at once -- fix: none_published is only for a judge with no published orders; remove it" else empty end)
       end))' "$roster" | while read -r l; do echo "$l"; done > "$tmp/roster" || f "SO-E200 $roster: the roster checks could not run -- fix: check jq and the file"
  while read -r l; do f "$l"; done < "$tmp/roster"
  ids=$(jq -r '.judges[].id' "$roster")
  if [ -d "$path/judges" ]; then
    for jd in "$path"/judges/*/; do
      j=$(basename "$jd"); grep -qx "$j" <<<"$ids" || f "SO-E213 $jd: judge folder $j is not in roster.json -- fix: add the judge or move the folder"
    done
  fi
fi

# 3. sources.json
src="$path/sources.json"
if ! jq -e . "$src" >/dev/null 2>&1; then
  f "SO-E301 $src: missing or not JSON -- fix: write the recipe (docs/SCHEMA.md sources.json)"
else
  jq -r --arg a "$id" --arg file "$src" '
    def isdate: type == "string" and test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$");
    (if .schema != "standing-orders.sources/1" or .court_id != $a then "SO-E302 \($file): schema or court_id wrong" else empty end),
    (if ((.robots.checked | isdate) and (.robots.allows | type == "boolean") and (.robots.url | type == "string")) | not then "SO-E303 \($file): robots needs url, checked (YYYY-MM-DD) and allows" else empty end),
    (if (.needs_browser | type) != "boolean" then "SO-E304 \($file): needs_browser must be true or false" else empty end),
    (if ((.pages // []) | length) == 0 then "SO-E305 \($file): no pages -- fix: the judges page and where the orders are listed" else empty end),
    ((.pages // []) | to_entries[] | select((.value.role | IN("judges", "orders-index", "court-orders-index", "judge-page")) and (.value.url | type == "string" and test("^https?://"))
        and ((.value.read.kind == "links" and (.value.read.match | type == "string" and length > 0)) or .value.read.kind == "manual") | not)
      | "SO-E306 \($file): pages[\(.key)] needs role, url and read.kind links (with match) or manual")' "$src" > "$tmp/sources" || f "SO-E300 $src: the sources checks could not run"
  while read -r l; do f "$l"; done < "$tmp/sources"
fi

# 4. every order folder
ids_json=$(jq -c '[.judges[].id]' "$roster" 2>/dev/null || echo '[]')
for org in "${order_orgs[@]}"; do
  d=$(dirname "$org"); under=${d#"$path"/}
  hdr=$(awk '/^\* /{exit} /^:[A-Z0-9_]+:/{k=$0; sub(/^:/, "", k); v=k; sub(/:.*/, "", k); sub(/^[A-Z0-9_]+:[ \t]*/, "", v); printf "%s\t%s\n", k, v}' "$org")
  get() { awk -F'\t' -v k="$1" '$1 == k { print $2; exit }' <<<"$hdr"; }
  for k in ORDER_ID KIND COURT_ID ISSUED_BY CASE_TYPES URL LINKED_FROM RETRIEVED CHECKED SHA256 TEXT_SHA256 TEXT_TOOL STATUS; do
    [ -n "$(get $k)" ] || f "SO-E112 $org: header :$k: missing or empty -- fix: rerun tools/standing-orders fetch, or set it (docs/SCHEMA.md)"
  done
  [ "$(get ORDER_ID)" = "$id/$under" ] || f "SO-E113 $org: :ORDER_ID: should be $id/$under"
  [ "$(get COURT_ID)" = "$id" ] || f "SO-E114 $org: :COURT_ID: should be $id"
  case " chambers-rules standing-order general-order practice-standard model-order form guideline notice " in *" $(get KIND) "*) ;; *) f "SO-E115 $org: :KIND: $(get KIND) is not chambers-rules|standing-order|general-order|practice-standard|model-order|form|guideline|notice" ;; esac
  for t in $(get CASE_TYPES); do case " civil criminal bankruptcy appellate all " in *" $t "*) ;; *) f "SO-E115 $org: :CASE_TYPES: $t is not civil|criminal|bankruptcy|appellate|all" ;; esac; done
  case " current superseded withdrawn " in *" $(get STATUS) "*) ;; *) f "SO-E115 $org: :STATUS: must be current|superseded|withdrawn" ;; esac
  for t in $(get ISSUED_BY); do [ "$t" = court ] || jq -e --arg t "$t" 'index($t) != null' <<<"$ids_json" >/dev/null || f "SO-E116 $org: :ISSUED_BY: $t is not court or a roster.json id"; done
  case "$under" in judges/*) j=${under#judges/}; j=${j%%/*}; [[ " $(get ISSUED_BY) " == *" $j "* ]] || f "SO-E117 $org: the order is under judge $j but :ISSUED_BY: does not name them" ;; esac
  for k in RETRIEVED CHECKED; do v=$(get $k); [ -z "$v" ] || isdate "$v" || f "SO-E118 $org: :$k: $v is not YYYY-MM-DD"; done
  v=$(get EFFECTIVE); [ -z "$v" ] || isdate "$v" || f "SO-E118 $org: :EFFECTIVE: $v is not YYYY-MM-DD"
  for k in URL LINKED_FROM; do [[ "$(get $k)" =~ ^https?:// ]] || f "SO-E119 $org: :$k: is not an http(s) URL"; done
  orig=$(ls "$d"/original.* 2>/dev/null | head -1)
  if [ -z "$orig" ]; then f "SO-E101 $d: no original.* -- fix: tools/standing-orders fetch"; continue; fi
  [ "$(ls "$d"/original.* | wc -l)" -eq 1 ] || f "SO-E102 $d: more than one original.*"
  [ "$(sha "$orig")" = "$(get SHA256)" ] || f "SO-E120 $org: :SHA256: does not match $orig -- fix: tools/standing-orders fetch again"
  if [ ! -f "$d/text.txt" ]; then f "SO-E121 $d: text.txt missing -- fix: tools/standing-orders extract-text $d"
  else
    [ "$(sha "$d/text.txt")" = "$(get TEXT_SHA256)" ] || f "SO-E122 $org: text.txt does not match :TEXT_SHA256: -- fix: tools/standing-orders extract-text $d (never edit text.txt)"
    if [[ "$orig" == *.pdf ]] && [ "$(get TEXT_TOOL)" = "pdftotext $(pdftotext -v 2>&1 | awk 'NR==1{print $3}')" ]; then
      cmp -s <(pdftotext -layout -enc UTF-8 "$orig" -) "$d/text.txt" || f "SO-E123 $d: text.txt is not what the pinned extractor makes of the original -- fix: tools/standing-orders extract-text $d"
    fi
  fi
done

if [ $n -eq 0 ]; then echo "VERIFY OK $unit"; else echo "VERIFY FAILED $unit: $n finding(s)" >&2; exit 1; fi

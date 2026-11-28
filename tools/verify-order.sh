#!/usr/bin/env bash
# The gate of an extract:<order> or verify:<order> unit (docs/SYSTEM.md "Units"); called by tools/verify.sh.
#   extract: only <order>/order.org changes; its header is frozen except :EXTRACTED_BY:, :NO_RULES: and emptying
#            :VERIFIED_BY:; the claims pass tools/bend/check.bend extract (vocabulary, fields, verbatim quotes).
#   verify:  only <order>/order.org changes; header frozen except :VERIFIED_BY:; * Rules unchanged; check.bend verify.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
kind=$1; id=$2; unit="$kind:$id"
alias=${id%%/*}; under=${id#*/}
path=$(jq -r --arg a "$alias" '.courts[$a].path // empty' data/courts.json)
[ -n "$path" ] || { echo "SO-E002 unknown court in order id $id" >&2; exit 2; }
dir="$path/$under"; org="$dir/order.org"
[ -f "$org" ] || { echo "SO-E110 $org: no such order" >&2; exit 2; }
n=0; f() { echo "$1"; n=$((n + 1)); }
base=$(git merge-base HEAD "${SO_BASE:-origin/master}")
while read -r file; do
  [ -n "$file" ] && [ "$file" != "$org" ] && f "SO-E001 $file: $unit may write only $org -- fix: revert it"
done < <({ git diff --name-only --no-renames "$base"; git ls-files --others --exclude-standard; } | sort -u)
hdr() { awk '/^\* /{exit} /^:[A-Z0-9_]+:/' ; }
before=$(git show "$base:$org" 2>/dev/null || true)
if [ -n "$before" ]; then
  case "$kind" in
    extract) skip='^:(EXTRACTED_BY|NO_RULES|VERIFIED_BY):' ;;
    verify) skip='^:VERIFIED_BY:' ;;
  esac
  if ! diff -q <(hdr <<<"$before" | grep -Ev "$skip") <(hdr < "$org" | grep -Ev "$skip") >/dev/null; then
    f "SO-E002 $org: $unit changed header facts -- fix: revert them; a wrong header fact is a refresh:$alias unit"
  fi
  if [ "$kind" = extract ] && [ -n "$(hdr < "$org" | grep -E '^:VERIFIED_BY: *[^ ]')" ] && [ "$(hdr <<<"$before" | grep -E '^:VERIFIED_BY:')" != "$(hdr < "$org" | grep -E '^:VERIFIED_BY:')" ]; then
    f "SO-E002 $org: an extract unit may only empty :VERIFIED_BY:, not set it"
  fi
  if [ "$kind" = verify ] && ! diff -q <(awk -f tools/rules.awk <<<"$before" | grep '^R') <(awk -f tools/rules.awk "$org" | grep '^R') >/dev/null; then
    f "SO-E004 $org: a verify unit changed * Rules -- fix: record disagreements in * Verification; the fix is an extract unit"
  fi
fi
out=$(tools/standing-orders check "$kind" "$dir")
grep -E '^(SO-E|NOTE)' <<<"$out" | while read -r l; do echo "$l"; done
fails=$(grep -c '^SO-E' <<<"$out" || true)
n=$((n + fails))
if [ $n -eq 0 ]; then echo "VERIFY OK $unit"; else echo "VERIFY FAILED $unit: $n finding(s)" >&2; exit 1; fi

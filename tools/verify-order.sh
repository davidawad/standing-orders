#!/usr/bin/env bash
# The gate of an extract:<id> or verify:<id> unit (docs/SYSTEM.md "Units"); called by tools/verify.sh.
# <id> is <court>/<path>: one order folder, or a folder holding orders (a judge, judges/<id>, or a court's orders/):
# the unit then covers every order under it.
#   extract: only order.org files under <id> change; each header is frozen except :EXTRACTED_BY:, :NO_RULES: and
#            emptying :VERIFIED_BY:; each order's claims pass tools/bend/check.bend extract.
#   verify:  the same files; header frozen except :VERIFIED_BY:; * Rules unchanged; check.bend verify.
# Orders under <id> that already had rules (extract) or a verdict (verify) at the base and are untouched are skipped.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
kind=$1; id=$2; unit="$kind:$id"
alias=${id%%/*}; under=${id#*/}; [ "$under" = "$id" ] && under=
path=$(jq -r --arg a "$alias" '.courts[$a].path // empty' data/courts.json)
[ -n "$path" ] || { echo "SO-E002 unknown court in $id" >&2; exit 2; }
root="$path${under:+/$under}"
[ -d "$root" ] || { echo "SO-E110 $root: no such folder" >&2; exit 2; }
n=0; f() { echo "$1"; n=$((n + 1)); }
base=$(git merge-base HEAD "${SO_BASE:-origin/master}")
changed=$({ git diff --name-only --no-renames "$base"; git ls-files --others --exclude-standard; } | sort -u)
while read -r file; do
  [ -z "$file" ] && continue
  case "$file" in "$root"/*order.org|"$root/order.org") [[ "$file" == */order.org ]] && continue ;; esac
  f "SO-E001 $file: $unit may write only order.org files under $root -- fix: revert it"
done <<<"$changed"
hdr() { awk '/^\* /{exit} /^:[A-Z0-9_]+:/' ; }
case "$kind" in extract) skip='^:(EXTRACTED_BY|NO_RULES|VERIFIED_BY):' ;; verify) skip='^:VERIFIED_BY:' ;; esac
checked=0
while IFS= read -r org; do
  dir=$(dirname "$org")
  before=$(git show "$base:$org" 2>/dev/null || true)
  touched=0; grep -qx "$org" <<<"$changed" && touched=1
  if [ $touched = 0 ]; then
    rules=$(awk -f tools/rules.awk "$org" | grep -c '^R' || true)
    nr=$(hdr < "$org" | grep -E '^:NO_RULES: *[^ ]' || true); vb=$(hdr < "$org" | grep -E '^:VERIFIED_BY: *[^ ]' || true)
    st=$(hdr < "$org" | awk '/^:STATUS:/{print $2}')
    [ "$st" = current ] || continue
    if [ "$kind" = extract ]; then [ "$rules" -gt 0 ] || [ -n "$nr" ] && continue; fi
    if [ "$kind" = verify ]; then { { [ "$rules" -eq 0 ] && [ -z "$nr" ]; } || [ -n "$vb" ]; } && continue; fi
  fi
  checked=$((checked + 1))
  if [ -n "$before" ]; then
    diff -q <(hdr <<<"$before" | grep -Ev "$skip") <(hdr < "$org" | grep -Ev "$skip") >/dev/null \
      || f "SO-E002 $org: $unit changed header facts -- fix: revert them; a wrong header fact is a refresh:$alias unit"
    if [ "$kind" = extract ] && [ -n "$(hdr < "$org" | grep -E '^:VERIFIED_BY: *[^ ]')" ] && [ "$(hdr <<<"$before" | grep -E '^:VERIFIED_BY:')" != "$(hdr < "$org" | grep -E '^:VERIFIED_BY:')" ]; then
      f "SO-E002 $org: an extract unit may only empty :VERIFIED_BY:, not set it"
    fi
    if [ "$kind" = verify ] && ! diff -q <(awk -f tools/rules.awk <<<"$before" | grep '^R') <(awk -f tools/rules.awk "$org" | grep '^R') >/dev/null; then
      f "SO-E004 $org: a verify unit changed * Rules -- fix: record disagreements in * Verification; the fix is an extract unit"
    fi
  fi
  out=$(tools/standing-orders check "$kind" "$dir" 2>&1)
  grep -Eq '^CHECK (OK|FAILED)' <<<"$out" || f "SO-E007 $dir: the claims checker did not run -- fix: see its error: $(tail -1 <<<"$out")"
  while read -r l; do case "$l" in SO-E*) f "$l" ;; NOTE*) echo "$l" ;; esac; done <<<"$out"
done < <(if [ -f "$root/order.org" ]; then echo "$root/order.org"; else find "$root" -path '*/orders/*' -name order.org | sort; fi)
[ $checked -gt 0 ] || f "SO-E006 $root: no order under it needs this unit"
if [ $n -eq 0 ]; then echo "VERIFY OK $unit ($checked order(s))"; else echo "VERIFY FAILED $unit: $n finding(s)" >&2; exit 1; fi

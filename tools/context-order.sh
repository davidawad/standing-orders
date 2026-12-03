#!/usr/bin/env bash
# The brief of an extract:<id> or verify:<id> unit; <id> is an order folder or a folder of orders (see verify-order.sh).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
kind=$1; id=$2
alias=${id%%/*}; under=${id#*/}; [ "$under" = "$id" ] && under=
path=$(jq -r --arg a "$alias" '.courts[$a].path // empty' data/courts.json)
name=$(jq -r --arg a "$alias" '.courts[$a].name // empty' data/courts.json)
root="$path${under:+/$under}"
[ -d "$root" ] || { echo "no such folder $root" >&2; exit 2; }
today=$(date -u +%F)
hdr() { awk '/^\* /{exit} /^:[A-Z0-9_]+:/' "$1"; }
list=$(if [ -f "$root/order.org" ]; then echo "$root/order.org"; else find "$root" -path '*/orders/*' -name order.org | sort; fi | while read -r o; do
  st=$(hdr "$o" | awk '/^:STATUS:/{print $2}'); [ "$st" = current ] || continue
  rules=$(awk -f tools/rules.awk "$o" | grep -c '^R' || true); nr=$(hdr "$o" | grep -E '^:NO_RULES: *[^ ]' || true); vb=$(hdr "$o" | grep -E '^:VERIFIED_BY: *[^ ]' || true)
  if [ "$kind" = extract ] && [ "$rules" -eq 0 ] && [ -z "$nr" ]; then echo "$o"; fi
  if [ "$kind" = extract ] && { [ "$rules" -gt 0 ] || [ -n "$nr" ]; } && ! tools/standing-orders check extract "$(dirname "$o")" 2>&1 | grep -q "^CHECK OK"; then echo "$o"; fi
  if [ "$kind" = verify ] && { [ "$rules" -gt 0 ] || [ -n "$nr" ]; } && [ -z "$vb" ]; then echo "$o"; fi
done)
echo "# Unit $kind:$id"
echo
echo "Court: $name (\`$alias\`). Today is $today. Orders in this unit:"
echo
while read -r o; do [ -n "$o" ] || continue; d=$(dirname "$o"); t=$(awk '/^#\+TITLE:/{sub(/^#\+TITLE:[ \t]*/, ""); print; exit}' "$o"); pg=$(hdr "$o" | awk '/^:PAGES:/{print $2}'); k=$(hdr "$o" | awk '/^:KIND:/{print $2}'); eb=$(hdr "$o" | awk '/^:EXTRACTED_BY:/{sub(/^:EXTRACTED_BY:[ \t]*/, ""); print}')
  echo "- \`$d\`: $t ($k, ${pg:-?} pages)${eb:+; extracted by $eb}"; fx=$(tools/standing-orders check extract "$d" 2>&1 | grep "^SO-E" || true); [ -n "$fx" ] && [ "$(awk -f tools/rules.awk "$o" | grep -c "^R")" -gt 0 ] && { echo "  Already extracted; fix these findings (keep the rules that pass):"; sed "s/^/    /" <<<"$fx"; }; done <<<"$list"
if [ "$kind" = extract ]; then cat <<BRIEF

## Task

For each order above, read the whole document (\`original.*\`, and \`text.txt\` for its extracted text) and write in
its \`order.org\`:
- \`* Summary\`: 2 to 5 plain sentences on what the order requires.
- \`* Rules\`: one \`**\` heading per requirement, prohibition, permission or default the document states for
  parties or counsel, each with the rule property drawer (docs/SCHEMA.md, the rule table: RULE_ID, TOPIC,
  MODALITY, SUBJECT, APPLIES_TO, LOCATOR, and VALUE/UNIT, ANCHOR/RELATION, CONDITION, MODIFIES, CASE_TYPES when
  they apply), then a \`#+begin_quote\` block with one contiguous passage copied verbatim from \`text.txt\` (keep inline citations
  such as "6 Cir. R. 30(a)." where they appear; no ellipses, no skipped words, no stitching of separate passages: quote
  the shortest contiguous passage that states the rule), then one or two plain sentences. A passage that says two things is two rules. docs/examples/order.org is a finished example.
- Vocabulary only: TOPIC from data/topics.json (\`other\` plus \`:PROPOSED_TOPIC: <slug>\` when none fits),
  APPLIES_TO from data/doctypes.json and data/events.json (or \`*\`), ANCHOR from data/events.json.
- Set \`:EXTRACTED_BY: <harness>/<model> $today\` (for example \`codex/<model id> $today\`).
- A document with no practice requirement at all (a blank form, a fee schedule): set \`:NO_RULES: <reason>\` and
  leave \`* Rules\` empty. An unreadable \`text.txt\` (garbled characters): set \`:NO_RULES: text unreadable, needs OCR\`.
- If \`* Verification\` holds a verifier's disagreements, fix each rule, then empty \`* Verification\` (keep the heading)
  and \`:VERIFIED_BY:\` so a new verify unit reads it again.

Leave every other header property alone (a wrong header fact goes in your report). Write only these order.org files.
BRIEF
else cat <<BRIEF

## Task

Check the extraction independently: re-read each order above from scratch (read
the original document (\`original.*\`), not only \`text.txt\`. Under \`* Verification\`, write one line per rule:
\`- <RULE_ID>: agree\` when its quote, properties and explanation are right, or \`- <RULE_ID>: disagree -- <what is
wrong>\`. For each requirement the document states that no rule covers: \`- missing: <the passage, section, page>\`.
For an order marked \`:NO_RULES:\`: read the whole original and write \`- no-rules: agree\` if it truly states no practice
requirement (or is unreadable, as its reason says), else one \`- missing: ...\` line per requirement it does state.
Then set \`:VERIFIED_BY: <harness>/<model> $today\`. Do not change \`* Rules\`, \`* Summary\` or any other header property.
BRIEF
fi
cat <<BRIEF

## Gate

\`tools/standing-orders verify $kind:$id\` must print \`VERIFY OK $kind:$id\`. Then commit with the message
\`$kind($id): <n> orders, <n> rules\` and report the counts, every PROPOSED_TOPIC you used, and anything unresolved.
If a decision only a human can make blocks you, stop and end with one line \`BLOCKED: <question>\`.
BRIEF

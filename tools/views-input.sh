#!/usr/bin/env bash
# The input of tools/bend/views.bend: one stream grouped by court, in data/courts.json order. Per court a line
#   C <alias> <name> <path> <surveyed 1|0>
# then its judges (J + tools/judges.jq fields) and its orders (O + tools/orders.awk fields).
set -euo pipefail
courts=$(mktemp); trap 'rm -f "$courts"' EXIT
jq -r '.courts | to_entries | to_entries[] | [.key, .value.key, .value.value.name, .value.value.path] | @tsv' data/courts.json > "$courts"
{
  while IFS=$'\t' read -r i a n p; do
    s=0; [ -f "$p/sources.json" ] && s=1
    printf '%s\t0\tC\t%s\t%s\t%s\t%s\n' "$i" "$a" "$n" "$p" "$s"
    jq -r --arg court "$a" --arg index "$i" '.courts[]? | select(.court == $court) | $index + "\t0\tN\t" + .court + "\t" + (if .reason == "refuses datacenter IPs" then "refuses_datacenter_IPs" else "robots_txt_disallows" end)' data/not-surveyed.json 2>/dev/null || true
  done < "$courts"
  jq -r --slurpfile c data/courts.json -f tools/judges.jq $(cut -f4 "$courts" | sed 's#$#/roster.json#') \
    | awk -F'\t' -v OFS='\t' 'NR == FNR { idx[$2] = $1; next } { print idx[$1], 1, "J", $0 }' "$courts" -
  find courts -name order.org -exec awk -f tools/orders.awk {} + \
    | awk -F'\t' -v OFS='\t' 'NR == FNR { path[$1] = $4; next }
        # Assign each order to its deepest matching court path, so a parent court never owns a child court folder.
        { best = ""; bi = ""; for (i in path) if (substr($1, 1, length(path[i]) + 1) == path[i] "/" && length(path[i]) > length(best)) { best = path[i]; bi = i }
          if (best != "") print bi, 2, "O", $0 }' "$courts" -
} | sort -t$'\t' -k1,1n -k2,2n -s | cut -f3-

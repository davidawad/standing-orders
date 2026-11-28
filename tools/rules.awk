# The claims of one order.org as TSV lines, for tools/bend/check.bend.
#   H  EXTRACTED_BY  VERIFIED_BY  NO_RULES  REVIEWED_BY
#   R  line  title  RULE_ID TOPIC PROPOSED_TOPIC MODALITY SUBJECT APPLIES_TO CASE_TYPES VALUE UNIT ANCHOR RELATION LOCATOR  quote  quote_blocks
#   V  line  rule_id (or "missing")  verdict  note
#   E  line  message                     (structure the parser could not read)
function clean(s) { gsub(/\t/, " ", s); return s }
function flush() {
  if (!have) return
  printf "R\t%d\t%s", rline, clean(rtitle)
  for (i = 1; i <= nk; i++) printf "\t%s", clean(p[keys[i]])
  printf "\t%s\t%d\n", clean(q), nq
  have = 0
}
BEGIN { nk = split("RULE_ID TOPIC PROPOSED_TOPIC MODALITY SUBJECT APPLIES_TO CASE_TYPES VALUE UNIT ANCHOR RELATION LOCATOR", keys, " ") }
/^\* / { flush(); sect = substr($0, 3); sub(/[ \t]+$/, "", sect); next }
sect == "" && /^:[A-Z0-9_]+:/ { k = $0; sub(/^:/, "", k); v = k; sub(/:.*/, "", k); sub(/^[A-Z0-9_]+:[ \t]*/, "", v); h[k] = v; next }
sect == "Rules" && /^\*\* / { flush(); have = 1; rline = NR; rtitle = substr($0, 4); delete p; q = ""; nq = 0; inq = 0; indrawer = 0; next }
sect == "Rules" && have && /^[ \t]*:PROPERTIES:[ \t]*$/ { indrawer = 1; next }
sect == "Rules" && have && indrawer && /^[ \t]*:END:[ \t]*$/ { indrawer = 0; next }
sect == "Rules" && have && indrawer { l = $0; sub(/^[ \t]*/, "", l); if (match(l, /^:[A-Z0-9_]+:/)) { k = substr(l, 2, RLENGTH - 2); v = substr(l, RLENGTH + 1); sub(/^[ \t]*/, "", v); sub(/[ \t]+$/, "", v); p[k] = v } else printf "E\t%d\tnot a property line inside a rule drawer\n", NR; next }
sect == "Rules" && have && tolower($0) ~ /^[ \t]*#\+begin_quote/ { inq = 1; nq++; next }
sect == "Rules" && have && tolower($0) ~ /^[ \t]*#\+end_quote/ { inq = 0; next }
sect == "Rules" && have && inq { l = $0; sub(/^[ \t]+/, "", l); q = (q == "" ? l : q " " l); next }
sect == "Rules" && !have && NF && !/^#/ { printf "E\t%d\ttext under * Rules before the first ** rule heading\n", NR; next }
sect == "Verification" && /^- / {
  item = substr($0, 3); c = index(item, ":")
  if (!c) { printf "E\t%d\tverification line is not `<RULE_ID>: agree|disagree -- why` or `missing: passage`\n", NR; next }
  id = substr(item, 1, c - 1); rest = substr(item, c + 1); sub(/^[ \t]+/, "", rest)
  if (id == "missing") { printf "V\t%d\tmissing\tmissing\t%s\n", NR, clean(rest); next }
  verdict = rest; note = ""; d = index(rest, "--"); if (d) { verdict = substr(rest, 1, d - 1); note = substr(rest, d + 2) }
  gsub(/^[ \t]+|[ \t]+$/, "", verdict); gsub(/^[ \t]+/, "", note)
  printf "V\t%d\t%s\t%s\t%s\n", NR, id, verdict, clean(note); next
}
END { flush(); printf "H\t%s\t%s\t%s\t%s\n", h["EXTRACTED_BY"], h["VERIFIED_BY"], h["NO_RULES"], h["REVIEWED_BY"] }

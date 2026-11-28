# One TSV line per order.org (header drawer before the first heading), for the Bend tools.
# Run as: find courts -name order.org -exec awk -f tools/orders.awk {} +
# Fields: 1 order dir  2 ORDER_ID  3 ISSUED_BY  4 STATUS  5 KIND  6 CASE_TYPES  7 URL  8 LINKED_FROM
#         9 CHECKED  10 EFFECTIVE  11 title  12 rules (count of ** headings under * Rules)  13 VERIFIED_BY  14 EXTRACTED_BY  15 NO_RULES  16 PAGES
function flush() {
  if (file == "") return
  d = file; sub(/\/order\.org$/, "", d)
  printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%d\t%s\t%s\t%s\t%s\n", d, h["ORDER_ID"], h["ISSUED_BY"], h["STATUS"], h["KIND"], \
    h["CASE_TYPES"], h["URL"], h["LINKED_FROM"], h["CHECKED"], h["EFFECTIVE"], title, rules, h["VERIFIED_BY"], h["EXTRACTED_BY"], h["NO_RULES"], h["PAGES"]
}
FNR == 1 { flush(); file = FILENAME; delete h; title = ""; rules = 0; inhead = 1; sect = "" }
/^#\+TITLE:/ && inhead { t = $0; sub(/^#\+TITLE:[ \t]*/, "", t); gsub(/\t/, " ", t); title = t; next }
/^\* / { inhead = 0; sect = substr($0, 3); next }
/^\*\* / { if (sect == "Rules") rules++; next }
inhead && /^:[A-Z_]+:/ { k = $0; sub(/^:/, "", k); v = k; sub(/:.*/, "", k); sub(/^[A-Z_]+:[ \t]*/, "", v); gsub(/\t/, " ", v); h[k] = v }
END { flush() }

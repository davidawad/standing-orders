#!/usr/bin/env bash
# tools/standing-orders context <unit>: the whole brief for one unit, from the current tree. A pod's prompt is this.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
unit=${1:-}; kind=${unit%%:*}; id=${unit#*:}
case "$kind" in survey|refresh) ;; extract|verify) exec "$(dirname "$0")/context-order.sh" "$kind" "$id" ;; *) echo "context: unit kinds are survey, refresh, extract, verify" >&2; exit 2 ;; esac
path=$(jq -r --arg a "$id" '.courts[$a].path // empty' data/courts.json)
name=$(jq -r --arg a "$id" '.courts[$a].name // empty' data/courts.json)
[ -n "$path" ] || { echo "unknown court $id" >&2; exit 2; }
today=$(date -u +%F)
cat <<BRIEF
# Unit $unit

Court: $name (\`$id\`), folder \`$path\`. Today is $today.

## Task

Survey this court once, so that every sitting judge has their standing orders in the repo (or is confirmed to
have none) and later refreshes need no agent. Work from the repo root of your checkout.

0. First check that this machine can reach the court's site with plain curl and its default User-Agent: \`curl -sS -o /dev/null -w "%{http_code}" https://<host>/<judges page>\`. Never send a bare browser User-Agent such as "Mozilla/5.0": court firewalls (F5) reject it with "Request Rejected" or a 404. A 404 on the site root alone is not a block. Only if the host refuses every request (curl errors 6, 7, 28, 35 or 56, or 403 on every page with every User-Agent tools/standing-orders fetch tries), stop: change nothing and end with one line \`BLOCKED: egress <host>\`.
1. Read the court's robots.txt. If it disallows AI crawlers or agents by name (ClaudeBot, Claude-User, Claude-Web,
   anthropic-ai, GPTBot, ChatGPT-User, CCBot, PerplexityBot, Google-Extended, or similar), or disallows the pages
   you need for every user agent, stop: change nothing and end with one line \`BLOCKED: robots <host>\`. You are an AI
   agent, so a ban on AI crawlers covers you. Otherwise find, on the court's own website: the judges page (every active, senior and
   magistrate or bankruptcy judge), every page that lists judges' standing orders, chambers rules, practice
   standards, procedures or case-management requirements (often a "Judges' Procedures" / "Chambers Rules" /
   per-judge page), and the court's standing or general orders page.
2. Reconcile \`$path/roster.json\` with the court's judges page (docs/SCHEMA.md, roster.json). For each sitting
   judge: set \`provenance.confirmed\` to "$today" and \`provenance.confirmed_url\` to the page that lists them;
   fill \`chambers.url\` (a stable page for the judge, or null), \`chambers.case_initials\` (the capital letters the
   court appends to case numbers for that judge, only when you see them in the court's own documents),
   \`chambers.courtroom\`, and \`service\` when the page says senior or recalled. A roster judge the court no
   longer lists: \`"status": "left"\` with \`provenance.left_evidence\` (a URL showing it, e.g. the judges page).
   A judge the court lists who is missing: add an entry with id \`new-<first>-<last>\`, \`"person_id": null\`,
   CourtListener field names (\`name_first\`, \`name_middle\`, \`name_last\`, \`name_suffix\`, \`positions\`:
   [{"position_type": "jud" | "mag" | ...}]), \`service\`, \`"status": "sitting"\`, the \`chambers\` object, and
   \`provenance\` {"seeded_from": "court-website", "confirmed": "$today", "confirmed_url": ...}. Keep the file's
   existing formatting style (2-space JSON); never delete an entry.
3. Fetch every order each judge publishes, one folder per document, with
     tools/standing-orders fetch <folder> --url <file URL> --linked-from <page that links it> \\
       --kind <chambers-rules|standing-order|general-order|practice-standard|model-order|form|guideline|notice> \\
       --case-types "<civil criminal bankruptcy appellate all>" --title "<title as printed>" [--effective YYYY-MM-DD]
   A judge's own document goes in \`$path/judges/<judge id>/orders/<slug>/\`; a court-wide standing or general
   order that governs practice (motions, filings, sealing, e-filing, discovery, case management, courtroom
   procedure) goes in \`$path/orders/<slug>/\` (add \`--issued-by court\`, the default there); a joint order of
   several judges goes in \`$path/orders/<slug>/\` with \`--issued-by "<id> <id>"\`. Skip administrative orders
   (jury plans, CJA plans, holidays, closures, appointments, fee schedules). Slugs: short, lowercase, hyphenated,
   from the title (\`civil-procedures\`, \`criminal-chambers-rules\`, \`general-order-720\`). Set --effective only
   when the document itself states the date. A page that is itself the standing orders (HTML, no file): fetch
   the page URL; it is stored as original.html.
4. If the judge's page links an order but the order cannot be saved after trying the court's fetch method, record
   \`chambers.unreachable\` as {\"url\": the linked URL, \"reason\": why it could not be saved, \"checked\": \"$today\"}. This remains a missing order; never use it when the order was not linked.
   A sitting judge with no published orders after you checked their pages: set \`chambers.none_published\` to
   {"checked": "$today", "pages": [every URL you checked]}. This is the only way a judge is recorded as having no
   standing orders. Never set it on a guess, and never for a judge you could not check.
5. Write \`$path/sources.json\` (docs/SCHEMA.md, sources.json): robots {url, checked, allows, crawl_delay_s};
   pages with role (judges | orders-index | court-orders-index | judge-page, plus "judge": "<id>" on a
   judge-page) and url, each with \`"read": {"kind": "links", "match": "<regex over hrefs>"}\` whenever the
   orders are plain links (so the next refresh is mechanical) or \`{"kind": "manual", "urls": [...]}\`;
   \`chambers_slugs\` if the site uses per-judge path names; \`ignored\` [{url, reason}] for index pages you read
   and skipped; \`needs_browser\` (true when pages need JavaScript); \`quirks\`: anything the next agent should know.
6. Run \`tools/standing-orders verify $unit\` until it prints \`VERIFY OK $unit\`, then commit with the message
   \`survey($id): <n> judges confirmed, <n> orders, <n> confirmed none\` and report those counts plus anything
   you could not resolve.

Write-set (the gate rejects anything else): \`$path/roster.json\`, \`$path/sources.json\`, and order folders
\`$path/orders/<slug>/\` and \`$path/judges/<id>/orders/<slug>/\` holding only \`order.org\`, \`original.<ext>\` and
\`text.txt\` (all made by fetch; you may edit order.org header properties and the title). Do not write
\`* Summary\`, \`* Rules\` or \`* Verification\` (later extract and verify units), judge.org, README.md, STATUS.md
or anything under data/.

## Judges on the roster now ($(jq '.judges | length' "$path/roster.json"))

BRIEF
jq -r '.judges[] | "- `\(.id)` \([.name_first, .name_middle, .name_last] | map(select(. != null and . != "")) | join(" ")) (\([.positions[]?.position_type] | join(" ")); service \(.service); \(.status); \(if .provenance.confirmed then "confirmed " + .provenance.confirmed else "not confirmed" end))"' "$path/roster.json"
[ "$(jq '.judges | length' "$path/roster.json")" -gt 0 ] || echo "- none: CourtListener has no open judicial position here. Build the roster from the court's judges page (step 2, new- entries)."
cat <<BRIEF

The roster came from CourtListener's bulk data and is often stale: expect retired magistrate and bankruptcy
judges still listed, departed judges, and recent appointees missing. The court's own page decides.

## Existing recipe

BRIEF
if [ -f "$path/sources.json" ]; then printf '```json\n'; cat "$path/sources.json"; printf '```\n'; else echo "None yet."; fi
cat <<'BRIEF'

## Rules

- Public court websites and free dockets only; no PACER fee documents. Honor robots.txt and its crawl delay
  (fetch already waits 2 s between downloads; set FETCH_DELAY=<seconds> if robots asks for more).
- Never edit text.txt or original.*; never invent a URL, date or initials: leave a field empty or null instead.
- No new code. If a decision only a human can make blocks you, stop and end with one line `BLOCKED: <question>`.
- Formats: docs/SCHEMA.md. Design: docs/SYSTEM.md. A finished order.org (with rules, for reference only):
  docs/examples/order.org.
BRIEF

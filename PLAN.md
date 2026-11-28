# standing-orders: plan

Every standing order, chambers rule and practice standard of every judge in
every court formbook covers, each with its source URL, the original file as
served, and its text. Same shape as formbook: one folder per court (same
paths), one subfolder per judge, a worklist of small units, an atomic
branch-claim, a mechanical verify gate, and an agent skill that re-checks
the source at use time and opens a PR when it changed.

## Numbers this plan is sized on (pulled 2026-11-27)

- Courts: formbook `data/index.json`, 347 aliases (CourtListener ids):
  95 district, 94 bankruptcy, 12 circuits, 5 BAPs, 57 state supreme,
  63 state appellate, 3 state trial, 18 national/military/agency.
- Judges: CourtListener bulk `people-db-positions-2026-09-30` joined to
  those 347 aliases, positions with no termination date: 3,913 people
  (1,981 district, 372 bankruptcy, 291 circuit, 809 state appellate,
  344 state supreme, 134 national; 723 open positions are magistrate).
  44 of the 347 courts have no open position in CourtListener at all.
- Article III cross-check: FJC `federal-judicial-service.csv`, 1,470
  open commissions (1,141 district, 302 circuit). Covers no magistrate,
  bankruptcy or state judges.
- CourtListener `/api/rest/v4/positions/` throttles at 5 requests/minute
  on our key. Use the bulk CSVs, not the API, for the roster.

Phase 1 result (`so roster`, 2026-11-28): 3,477 judge folders in 303
courts after dropping 444 (327 deceased per CourtListener or FJC, 117
with no open FJC commission); 44 courts have no judge. FJC service:
483 active, 622 senior, 2,372 unknown (no FJC link: magistrate,
bankruptcy, state, and newer Article III judges CourtListener has not
linked, e.g. Todd W. Robinson, S.D. Cal.). Spot check of S.D. Cal.
shows retired magistrates still listed and recent appointees missing.

CourtListener open positions overcount (missing termination dates) and
undercount (magistrate, bankruptcy, state trial). The court's own judges
page is the authority; the bulk data only seeds the tree.

## Layout

```
courts/<same path as formbook>/            # e.g. courts/ninth-circuit/california/federal/southern-district
  court.json                               # alias, name, formbook path, status
  sources.json                             # judges page, chambers-rules page, general/standing orders page, robots.txt checked
  court-orders/<order-slug>/               # court-wide general orders and standing orders (apply to every judge)
  judges/<cl-person-id>-<last>-<first>/
    judge.json                             # CL person id, FJC nid, name, title, position type, status (sitting/senior/left), chambers URL
    orders/<order-slug>/
      SOURCE.md                            # URL, link text, page it was linked from, retrieved date, sha256, effective/revised date, supersedes
      ORIGINAL.<pdf|html|docx>             # bytes as served
      TEXT.md                              # unedited extract (pdftotext -layout / html->md), with its own sha256
    NONE.md                                # only when the judge publishes nothing: pages checked, date
data/
  index.json      # GENERATED: alias -> court path, judge id -> judge path
  roster.json     # GENERATED from CL bulk + FJC + court judge pages
  worklist.json   # GENERATED: open units
  courts.json     # vendored from formbook data/index.json (pinned commit)
tools/so/         # Rust CLI behind every just recipe. No Python.
skills/standing-orders/SKILL.md
```

Judge folder id is the CourtListener person id so a judge who moves
courts (magistrate to district, district to circuit) keeps one identity;
the folder lives under the court of each open position.

## Phases

### 0. Scaffold (one session, no fan-out)

- `git init`, GPL v3 for code like formbook; court texts are public
  records (flag below).
- Port from formbook, not rewrite: `claim.rs` (atomic remote branch via
  `--force-with-lease=<ref>:`, no lock), `contribute/` (pick, claim,
  brief, verify, submit), `fetch/source.rs` (SOURCE.md parse + sha),
  `track.rs`/tracker, justfile, AGENTS.md, CONTRIBUTING.md.
- Local br store `.beads/`, prefix `so`.
- Register in dotfiles `projects/registry.json` (id `standing-orders`,
  alias `so`, path `code:Lawyering/standing-orders`, beads local, pm
  `standing-orders-pm`) and an `agency/standing-orders-agency.json` like
  `agency/formbook-agency.json`.

### 1. Roster (deterministic, no agents)

`so roster`:
1. Download the newest `people-db-people` and `people-db-positions`
   bulk CSVs from `com-courtlistener-storage` (S3 listing, newest key),
   record key + sha256 in `data/roster.json`.
2. Download FJC `federal-judicial-service.csv` + `judges.csv`.
3. Keep positions whose `court_id` is in `data/courts.json` and
   `date_termination` is empty; join FJC on name + court for Article
   III; mark senior status from FJC.
4. Write `courts/<path>/judges/<id>-<slug>/judge.json` for each.
   Idempotent: rerun only adds/updates generated fields.
5. Emit `data/worklist.json`.

Exit: 347 court folders, ~3,900 judge folders, every judge.json valid
against `schema/judge.schema.json`.

### 2. Court units (fan-out wave 1, 347 units)

Unit id `<alias>`. The agent:
- finds the court's judges page, chambers-rules/practices page and
  general-orders page; writes `sources.json` (check robots.txt, honor
  crawl-delay);
- reconciles the roster against the judges page: adds judges CL lacks
  (magistrate, bankruptcy, recall, new appointees) as
  `judges/new-<last>-<first>/`, marks CL judges no longer listed as
  `status: left` (never deletes);
- fetches every court-wide standing/general order into `court-orders/`.

Verify gate (`so verify <alias>`): sources.json URLs all 200 at verify
time, every judge on the judges page has a folder, every folder has a
judge.json, no file outside the court folder.

### 3. Judge units (fan-out wave 2, ~3,900 units)

Unit id `<alias>.<judge-id>`. The agent fetches every standing order,
chambers rule, practice standard, case-management order template and
"judge's requirements" page that judge publishes, one `orders/<slug>/`
each, or writes NONE.md with every page checked.

Verify gate (`so verify <alias>.<judge-id>`):
- every ORIGINAL has a SOURCE.md with URL, retrieved date, sha256 that
  matches the file;
- TEXT.md reproduces from ORIGINAL with the pinned extractor (byte
  check, same idea as litgraph's PROVENANCE.md extracts);
- SOURCE.md names the page that links the order (provenance, not a
  search hit);
- no PACER-only documents (fee-bearing); public court-site or free
  docket sources only;
- judge.json status and title match the court's judges page.

### 4. Skill (ships with phase 2)

`skills/standing-orders/SKILL.md`, installed like formbook's:
1. Look up court + judge (`just find casd "Sabraw"`), read every
   order's TEXT.md plus `court-orders/`.
2. Runtime re-check: fetch each SOURCE.md URL, compare sha256; refetch
   the chambers page and diff the link list for new orders.
3. On a changed or new order: write the new ORIGINAL/TEXT/SOURCE (old
   version kept under `orders/<slug>/superseded/<date>/`), run
   `so verify`, `just contribute submit` to open a PR. The user's
   answer uses the live text, not the stored one, and says the stored
   copy was stale.
4. Hooks into formbook: a judge's page limits and formatting orders
   override the district rule formbook's rules.md cites
   (formbook rules.md files today say "judges' standing orders not
   fetched", e.g. `courts/first-circuit/massachusetts/federal/district/rules.md:107`).

### 5. Refresh (scheduled, internal)

Monthly pod job: re-hash every SOURCE URL and every chambers page link
list; each changed court becomes an open unit in the worklist. Quarterly
`so roster` rerun when CourtListener posts new bulk files.

## Fan-out with Codex pods

- After phase 1 lands on master. Each pod: `bin/newagentpod start --task
  <bead>` with codex harness, one unit per task, repo from the registry.
- Wave 1: one bead per court (347). Wave 2 is generated from wave 1
  output: one bead per judge, or per court with all its judges in one
  pod (fewer pods, same host so one crawl-delay budget). Default: per
  court for wave 2 too, 347 pods, since each court's judges share one
  website and one polite crawl rate.
- Claims are remote branches `unit/<id>`, created atomically; no queue,
  no lock, no concurrency cap (no-bottlenecks). A failed push means
  someone else has it: take the next unit.
- Each pod ends with verify green and a PR (or a direct land if the PM
  lane lands like formbook's). Merge review: the PM samples verify
  output, never merges unverified units.
- Per-host politeness is per unit, not global: each pod owns one court
  host, so concurrent pods never hit the same host.

## Open decisions (defaults taken; change if wrong)

- Name `standing-orders`, alias `so`.
- Scope: formbook's 347 courts only; state trial courts beyond the 3
  formbook has are out until formbook adds them.
- Public repo on GitLab (canonical) + GitHub mirror, like formbook.
- License: GPL v3 for code; stored court texts are government records
  (federal works are not copyrightable, 17 U.S.C. 105; state texts vary
  by state).
- Originals committed in git, like formbook's 2,223 exemplar PDFs. If
  the tree passes a few GB, move originals to content-addressed storage.

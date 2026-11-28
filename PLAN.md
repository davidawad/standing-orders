# standing-orders: build plan

The design is docs/SYSTEM.md; formats are docs/SCHEMA.md. This file is the
order of work and where it stands.

## Done

- **Phase 0, scaffold** (2026-11-28): repo `gitlab.com/davidawad/standing-orders`
  (private), GPL v3, `tools/standing-orders` (Bend logic in `tools/bend/`, shell glue), registered in dotfiles
  `projects/registry.json` (id `standing-orders`, beads prefix `standing-orders`).
- **Phase 1, roster** (2026-11-28): `standing-orders roster-fetch` + `standing-orders roster` from
  CourtListener's `people-db-people`/`people-db-positions` bulk CSVs
  (2026-09-30) and FJC's `judges.csv` + `federal-judicial-service.csv`:
  3,477 judges in 303 of formbook's 347 courts after dropping 444 (327
  deceased per CourtListener or FJC, 117 with no open FJC commission).
  FJC service: 483 active, 622 senior, 2,372 unknown (no FJC link:
  magistrate, bankruptcy, state, and newer Article III judges CourtListener
  hasn't linked). The S.D. Cal. spot check found retired magistrates still
  listed and recent appointees missing, so the court's own page has to
  confirm every entry (the survey unit).
- **Design** (2026-11-28): docs/SYSTEM.md, docs/SCHEMA.md, `schema/*.json`,
  vocabulary seed (`data/topics.json` 30 topics, `data/events.json` 23
  events, `data/doctypes.json` from formbook), `data/policy.json`, and a worked
  order (`docs/examples/order.org`: Judge Sabraw's civil procedures, 7 rules,
  every quote checked against the text and every page locator against the PDF).

- **Phase 1b, identity in roster.json** (2026-11-28): `tools/roster.sh` (duckdb over the bulk CSVs, then jq)
  writes one declarative `roster.json` per court (CourtListener field names) and merges by judge id, so a
  rebuild keeps everything a survey wrote and drops nothing. It is idempotent.
- **Survey tooling** (2026-11-28), `tools/standing-orders`, with the logic in Bend (`tools/bend/`) and the glue in shell:
  - `judge <name>`: fuzzy lookup, a staleness warning (no check in 90 days), and where to get the orders.
  - `views`: a `judge.org` for every judge, STATUS.md, the README judges table and `data/worklist.json`.
  - `fetch` and `extract-text`: one call per order.
  - `context survey:<court>`: the pod brief.
  - `verify survey:<court>`: the gate covering write-set, roster, recipe, headers, hashes and text.
  - The Bend tests are ground equations checked by the compiler (`just test`).

## Next

### Phase 2b: the rest of the tower

1. Gates and briefs for `extract:<order>` and `verify:<order>`: the order.org rules parser, the quote
   check with the normalization in `data/policy.json`, the vocabulary checks, and the cross-family check,
   all in Bend. These are needed before the first extract wave, not before the surveys.
2. For consumers: `profile` (rules for a judge, a doctype and a case type, with precedence and conflicts)
   and `check` (re-hash a judge's sources).
3. For upkeep: `refresh` (follow the recipe, diff links and hashes), extract reuse for byte-identical
   twins, and a `by topic` section in `judge.org`.

### Phases 3-5: pilot and fan-out (running since 2026-11-28)

How the work runs now:
- **Batches.** Each Codex pod takes one batch: up to 12 units or about 300 pages, cut at court
  boundaries. It does each unit in turn (`context`, the work, `verify`, one commit per unit). Batches
  replaced one pod per unit because every launch takes about 2 minutes behind agent-job's machine-wide
  launch lock (dot-b31yg). At most four launches are in flight at once, so none times out at that lock.
- **Landing.** A pod that finishes every unit lands its branch itself. A pod that ends partial leaves its
  finished units on `newbox/<job>`; `tools/land-batch.sh` (run on a pod) cherry-picks each unit commit alone
  onto master, gates it again and pushes it.
- **This machine only launches and watches.** View regeneration, the extraction audit and the landing all run
  on pods.
- **Rounds.** After each wave: land the partial branches, regenerate the views, audit every extraction with
  the real checker, then batch whatever is ready (remaining surveys, new extracts, and a fix unit for each
  order that fails the audit).

Gate defects found by running it at scale, all fixed:
- `verify` wrote its temp files under the gitignored `.cache/`, so in a fresh pod clone the roster and
  write-set checks were silently skipped. It now uses mktemp and fails closed.
- awk `exit` read the ISSUED_BY of only the first order file. It now reads every one, and a judge with
  both orders and `none_published` is flagged (SO-E214).
- The pods' Bend is 2.0.25, which has no `Process.run`. The tool now installs Bend 2.0.38 or newer under
  `.cache/bend/`, and the extract gate fails if the checker does not run.
- The reachability check sent a bare `Mozilla/5.0` User-Agent, which court F5 firewalls reject. Most
  "egress blocks" in the first wave came from that. `fetch` now tries curl's default User-Agent, then a full
  browser string, then ours.
- Quotes on pleading paper carry the margin line numbers; the normalization now drops them. Real agent
  errors (quotes stitched across a citation, vocabulary gaps) remain caught. The brief now requires one
  contiguous passage, and SUBJECT gained the party roles (petitioner, appellant, debtor, ...).

Still open:
- **Verification.** It needs a model family other than the extractor's (Codex, OpenAI). The Claude pools
  are reserved for interactive use, so the candidate is pi (DeepSeek V4.1 Flash, metered OpenRouter); its
  spend is awaiting approval.
- **Sites that refuse every pod** (for example mc.mil, courts.nh.gov, the Puerto Rico and E.D.N.Y. sites,
  nycourts.gov). They need a non-datacenter network; listed in STATUS.md as not surveyed.
- **California Superior Court and its appellate division.** They are 58 county courts each, and the split
  is awaiting a decision.

### Phase 6: skill and community

- `skills/standing-orders/SKILL.md`: the consumer loop (`where`,
  `profile`, `check`, refresh and PR on a change), installed like
  formbook's skills.
- formbook's skill calls `standing-orders profile` when the filing names a judge, so
  judge overrides (page limits, format, courtesy copies) reach the render.
  Today formbook's rules.md files say judges' standing orders were not
  fetched (e.g. `courts/first-circuit/massachusetts/federal/district/rules.md:107`).
- CONTRIBUTING.md: the same unit loop for outside agents; units are
  public in `data/worklist.json`.

### Phase 7: freshness (scheduled, mechanical)

Weekly `standing-orders refresh` over every court with a mechanical recipe; a diff
opens a `refresh:<court>` unit. Courts with `needs_browser` get a refresh
unit monthly. Quarterly `standing-orders roster-fetch && standing-orders roster` when CourtListener
posts new bulk files; the new and departed judges it finds become survey
work.

## Open decisions (defaults taken; change if wrong)

- Public release of the repo (asked of cos, #19266; default: public on
  GitLab plus a GitHub mirror, like formbook).
- Scope: formbook's 347 courts; more courts arrive when formbook adds them.
- Originals committed to git, like formbook's exemplar PDFs. If the tree
  passes a few GB, move originals to content-addressed storage keyed by
  `SHA256` (the index already keys by it).
- Licence: GPL v3 for code; federal court documents are not copyrightable
  (17 U.S.C. 105); state documents vary by state.

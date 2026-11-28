# standing-orders: build plan

The design is docs/SYSTEM.md; formats are docs/SCHEMA.md. This file is the
order of work and where it stands.

## Done

- **Phase 0, scaffold** (2026-11-28): repo `gitlab.com/davidawad/standing-orders`
  (private), GPL v3, `tools/so` Rust CLI, registered in dotfiles
  `projects/registry.json` (id `standing-orders`, beads prefix `so`).
- **Phase 1, roster** (2026-11-28): `so roster-fetch` + `so roster` from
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

## Next

### Phase 1b: move identity to roster.json (mechanical)

- `so roster` writes one `courts/<path>/roster.json` per court (schema
  `so.roster/1`, CourtListener field names: `person_id`, `slug`, `name_*`,
  `fjc_id`, positions with `id`, `position_type`, `job_title`, `date_start`,
  `how_selected`, `location_*`) instead of the 3,477 `judges/*/judge.json`
  files, and removes those files. `judge.json`'s `fjc_nid` was really the FJC
  jid; it becomes `fjc_id`.
- Judge folders stay; they will hold `orders/` and the generated `judge.org`.
- Gate: `so lint roster` on all 347 courts.

### Phase 2: the tool tower (Rust, `tools/so`), in this order

Fan-out needs the first group; the rest follow while pods run.

1. For fan-out: `so parse` (order.org -> `so.order/1` JSON; orgize, as in
   dotfiles' org-doc crate), `so extract-text`, `so fetch`, `so lint
   {vocab,roster,sources}`, `so verify <unit>` (write-set, hashes,
   reproducible text, quote check, vocabulary, cross-family check),
   `so status`, `so worklist`, `so context <unit>`, `so claim` (formbook's
   atomic branch claim, ported), `just contribute {pick,claim,brief,verify,submit}`
   (ported).
2. For consumers: `so where`, `so profile`, `so check`.
3. For upkeep: `so refresh` (follow the recipe, diff links and hashes),
   `so extract --reuse` (byte-identical twins), `so views` (judge.org,
   index, status, worklist, STATUS.md; master only), `so retopic`.

Each command has `--json`; every error is `SO-E<nnn>` with a fix line in
docs/ERRORS.md; every verify check has a mutant test (formbook's selftest
idea).

### Phase 3: reference court, S.D. Cal. (`casd`), by hand

One agent does every unit kind for `casd` (36 judges, 88 linked judge
documents on one page, plus general orders), checked by David or me
page by page. It becomes the example `so context` points to for each
unit kind, and it proves the formats on a whole court.

### Phase 4: pilot, 4 courts of different kinds

`ca9` (circuit), `cal` (state supreme), `nysb` (bankruptcy), `txsd`
(district on a different site platform). Codex pods, the real loop.
Measure tokens, wall time and verify-failure rate per unit kind into
`data/unit-costs.json`, then fix the briefs and the gates before the
fan-out.

### Phase 5: fan-out

- The PM (`standing-orders-pm`) loops: `so worklist --ready --json` ->
  for each ready, unclaimed unit, `bin/newagentpod start` with the
  codex harness, the unit id, and `so context <unit>` as the prompt.
  The pod claims, works, runs `so verify <unit>` and lands; the land
  step runs `so views`.
- No waves or barriers: a court's extract units are ready as soon as its
  survey lands; a court's verify units as soon as each extract does.
- No concurrency cap or queue (no-bottlenecks): write-sets are disjoint,
  claims are atomic branches, a survey or refresh unit owns its court's host,
  and extract and verify units are offline.
- Model tiers from `data/policy.json`; verify always on a different model
  family from the extraction.
- Size: 347 survey units, then about one extract and one verify unit per
  distinct document (thousands; the exact count comes out of the surveys).
  The pilot's observed cost per unit, times those counts, is the budget
  estimate to put in front of David before the full launch.

### Phase 6: skill and community

- `skills/standing-orders/SKILL.md`: the consumer loop (`where`,
  `profile`, `check`, refresh and PR on a change), installed like
  formbook's skills.
- formbook's skill calls `so profile` when the filing names a judge, so
  judge overrides (page limits, format, courtesy copies) reach the render.
  Today formbook's rules.md files say judges' standing orders were not
  fetched (e.g. `courts/first-circuit/massachusetts/federal/district/rules.md:107`).
- CONTRIBUTING.md: the same unit loop for outside agents; units are
  public in `data/worklist.json`.

### Phase 7: freshness (scheduled, mechanical)

Weekly `so refresh` over every court with a mechanical recipe; a diff
opens a `refresh:<court>` unit. Courts with `needs_browser` get a refresh
unit monthly. Quarterly `so roster-fetch && so roster` when CourtListener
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

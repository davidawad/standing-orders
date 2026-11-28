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

### Phase 3-4: pilot

Before all 347 surveys run, three of them go first on Codex pods, on courts of different kinds and site
platforms: `casd` (district, a static chambers-rules page), `ca9` (circuit) and `cal` (state supreme). Then
the brief and the gate are fixed from what they get wrong.

### Phase 5: fan-out

- One bead per ready unit in `data/worklist.json` (the project's br store, prefix `so`), launched with
  `bin/newagentpod start --task <bead> --agent codex`. The pod reads `tools/standing-orders context <unit>`,
  works, passes `tools/standing-orders verify <unit>` and lands. Generated views (`judge.org`, README
  table, STATUS.md, worklist) are regenerated on master after landings, never inside a unit.
- No waves or barriers: a court's extract units are ready as soon as its
  survey lands; a court's verify units as soon as each extract does.
- No concurrency cap or queue (no-bottlenecks): write-sets are disjoint,
  claims are atomic branches, a survey or refresh unit owns its court's host,
  and extract and verify units are offline.
- Model tiers from `data/policy.json`; verify always on a different model
  family from the extraction.
- Size: 347 survey units, then about one extract and one verify unit per
  distinct document (thousands; the exact count comes out of the surveys).
  The pilot's observed cost per unit, times those counts, is the cost estimate for the extract waves.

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

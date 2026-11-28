# standing-orders: the system

Read this first. It is the whole design. PLAN.md is the build order;
docs/SCHEMA.md is every file format; AGENTS.md is the operating protocol.

## What it answers

"Before Judge X, in case type Y, for filing or event Z, what does the judge
require beyond the rules, what do the words say, where is the source, and is
it still current?" One command answers it (`standing-orders profile`), with every claim
tied to a verbatim quote in a hashed original document.

## The invariants (everything else follows from these)

1. **The id is the path.** A court id is its CourtListener/courts-db id; a
   judge id is `<CourtListener person id>-<slug>`; an order id is its folder
   path under the court (`casd/judges/2821-dana-makoto-sabraw/orders/civil-procedures`).
   No lookup table is needed to go from an id to a file.
2. **One fact, one home.** Judge identity lives only in the court's
   `roster.json`. A rule lives only in its order's `order.org`. Everything
   else (judge dossiers, indexes, status, worklist) is a generated view, and
   generated files say so on line 1.
3. **Every claim carries its evidence.** A rule is admissible only with a
   verbatim quote that `standing-orders verify` finds in the order's extracted text, and
   that text is reproducible from the original, whose SHA-256 is recorded.
   An agent cannot invent a rule that passes the gate.
4. **State is computed, never declared.** Whether a court is surveyed, an
   order extracted or verified, a source stale: all are predicates over the
   files (`standing-orders status`). The only hand-set state is a human attorney review.
5. **Disjoint write-sets.** Every unit kind declares the files it may
   write, and `standing-orders verify` rejects a change outside them. Units of different
   courts never touch the same file, units of different orders in one court
   never touch the same file, and no unit writes a global file. So any
   number of pods can run at once without coordination, and merges don't
   conflict (no-bottlenecks).
6. **Free Law Project strings wherever they exist.** Court ids from
   courts-db; person and position fields use CourtListener's exact column
   names and codes (`name_first`, `position_type: "mag"`, `how_selected`).
   Our own additions are nested under named keys (`chambers`, `service`,
   `provenance`) so an FLP name never means something else here.
7. **Code for repetition, agents for judgment.** The judge list, fetching,
   text extraction, hashing, quote checks, deduplication and refresh are
   deterministic `standing-orders` commands. An agent is spent only where judgment is
   needed: finding a court's pages once, classifying links, reconciling the
   judge list, reading an order into rules, and checking another agent's
   reading.
8. **Every visit makes the next one cheaper.** A survey leaves behind a
   declarative fetch recipe (`sources.json`), so every later refresh is
   mechanical and an agent is called only for the diff. An extraction is
   reused for every byte-identical document elsewhere. Site quirks,
   vocabulary gaps and per-unit cost are written down where the next agent
   reads them.

## The tower

Each layer reads only the layers below it, and each has one validator.

| L | Layer | Files | Written by | Checked by |
|---|---|---|---|---|
| 0 | Vocabulary | `data/courts.json` (formbook, courts-db ids), `data/doctypes.json` (formbook), `data/topics.json`, `data/events.json` | vendored / maintainers | `standing-orders lint vocab` |
| 1 | Identity | `courts/<path>/court.json`, `courts/<path>/roster.json` | `standing-orders roster` (seed), survey units (reconcile) | `standing-orders lint roster` |
| 2 | Recipe | `courts/<path>/sources.json` | survey units | `standing-orders lint sources`, `standing-orders refresh --dry-run` |
| 3 | Artifact | `.../orders/<slug>/original.<ext>`, `text.txt` | `standing-orders fetch`, `standing-orders extract-text` | sha256 + reproducible extract |
| 4 | Claim | `.../orders/<slug>/order.org` (header, Summary, Rules) | survey (header), extract unit (rules) | `standing-orders verify` (quote check, vocab, required fields) |
| 5 | Judgment | `order.org` `* Verification` section | verify unit (a different model family from the extractor) | `standing-orders verify` |
| 6 | Composition | none on disk: `standing-orders profile` | computed | precedence rules below |
| 7 | Views | `judges/<id>/judge.org`, `data/index.json`, `data/status.json`, `data/worklist.json`, `STATUS.md` | `standing-orders views` on master only | `standing-orders views --check` |
| 8 | Operation | units, claims, pods, the skill, contributions | agents | `standing-orders verify <unit>` |

## Concepts

- **Court**: a courts-db id in formbook's scope (`data/courts.json`). Folder: formbook's path.
- **Judge**: a person with an open judicial position at the court. Entry in `roster.json`; folder `judges/<id>/`.
- **Order**: one document a judge or the court publishes that governs practice (chambers rules, standing order, general order, practice standard, model order, form). One folder per order. It lives with its issuer: `judges/<id>/orders/<slug>/` when one judge issued it, `orders/<slug>/` (court level) when the court or several judges did.
- **Rule**: one requirement, prohibition, permission or default stated in an order, as a heading in `order.org` with typed properties and a verbatim quote.
- **Topic**: the controlled-vocabulary subject of a rule (`page-limit`, `courtesy-copies`, `discovery-disputes`). `data/topics.json`.
- **Applies-to**: what a rule governs: a formbook doctype (`motion-brief`, `opposition-brief`) or a procedural event (`hearing`, `ene-conference`, `trial`). `data/doctypes.json` and `data/events.json`.
- **Recipe**: `sources.json`, the declarative list of pages to fetch for a court and how to read the order links off them.
- **Unit**: the smallest piece of agent work, with a declared write-set and a verify gate. Kinds: `survey`, `extract`, `verify`, `refresh`.
- **Profile**: the computed, ordered set of rules that bind one judge for one doctype or event and case type.

## Lifecycle (computed by `standing-orders status`)

Order: `fetched` (original, text, header valid) -> `extracted` (rules present, or `:NO_RULES:` with a reason) -> `quote-checked` (every quote found; mechanical) -> `cross-verified` (verification by a different model family; no open disagreements) -> `attorney-reviewed` (human, hand-set `:REVIEWED_BY:`).

Judge: `rostered` -> `confirmed` (on the court's own judges page) -> `collected` (every order the recipe links for the judge is fetched, or `chambers.none_published` with the pages checked) -> `complete` (every current order cross-verified).

Court: `seeded` -> `surveyed` (recipe valid, roster reconciled, orders fetched) -> `complete` (every judge complete).

Freshness, separate from the lifecycle: an order is `fresh` if `:CHECKED:` is within `data/policy.json` `stale_after_days` (30), else `stale`.

## Units

| Kind | Id | Ready when | Writes only | Model tier |
|---|---|---|---|---|
| survey | `survey:<court>` | court is `seeded` | `sources.json`, `roster.json`, order folders' `original.*`, `text.txt`, `order.org` header | standard (browsing, judgment about pages) |
| extract | `extract:<order id>` | order `fetched`, not extracted, no byte-identical extracted twin (else `standing-orders extract --reuse`, no agent) | that `order.org`'s `* Summary` and `* Rules`, `:EXTRACTED_BY:` | strong |
| verify | `verify:<order id>` | order `quote-checked` | that `order.org`'s `* Verification`, `:VERIFIED_BY:` | standard, different family from `:EXTRACTED_BY:` |
| refresh | `refresh:<court>` | the mechanical `standing-orders refresh <court>` found a diff | the changed order folders, `sources.json`, `roster.json` | standard |

Ready units are pipelined, not waved: a court's extract units are ready the
moment its survey lands, whatever the other 346 courts are doing.
`standing-orders context <unit>` prints everything the agent needs and nothing else:
the task, the current state, the write-set, the court's recipe and quirks,
the vocabulary subset, the reference example for the unit kind, the size of
the work (orders, pages), and the exact verify command.

## Composition (`standing-orders profile`)

For a judge, a case type and a doctype or event, collect the rules from
the judge's current orders and the court-level orders whose
`:ISSUED_BY:` is the court or includes the judge, then order them:

1. the judge's own order, newer `:EFFECTIVE:` first;
2. a court-level standing or general order;
3. the base rule each one modifies (`:MODIFIES:`): reported as a citation and
   a pointer to formbook's `rules.md` for the court, never restated.

Two rules on the same topic and scope that disagree are both printed and
marked `CONFLICT`; nothing is silently resolved. Every rule printed carries
its quote, locator, source URL, verification level and age in days.

## The consumer loop (the skill)

1. `standing-orders where "<anything>"`: court alias, judge name, CourtListener id or a
   case number with judge initials (`3:24-cv-01234-DMS-BLM` resolves both
   judges through `chambers.case_initials`) -> court, judges, paths, status.
2. `standing-orders profile <court> <judge> --doctype motion-brief --case-type civil`:
   local only, no network.
3. `standing-orders check <judge>`: re-fetches only that judge's sources and the court's
   order-listing pages (a handful of requests); exit 0 unchanged, 10
   changed or new.
4. On a change: answer from the live document, say the stored copy is
   stale, then `standing-orders refresh <court> --only <judge>`, `standing-orders verify`,
   `just contribute submit`. That PR is a refresh unit done by a consumer.

## Cost model

- Mechanical and free: roster, fetch, hash, extract text, quote check,
  dedup, refresh diff, views, profile.
- One agent pass per court, once: survey (347 total).
- One strong-model pass per distinct document: extract. Byte-identical
  documents (model orders adopted by several judges) cost nothing extra.
- One standard pass per distinct document: verify.
- Refresh: mechanical; an agent pass only for the documents that changed.
- Observed cost per unit kind (tokens, wall time, pages) is appended to
  the unit's PR and rolled into `data/unit-costs.json` by `standing-orders views`; `standing-orders
  context` shows the expected cost so a pod can pick its budget.

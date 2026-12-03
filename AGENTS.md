# Agent operating protocol

You are one of many agents working this repo at once. Read docs/SYSTEM.md
(the design) before anything else. Formats are in docs/SCHEMA.md; a
finished order is in docs/examples/order.org.

## If you are using the data (answering a question about a judge)

```sh
tools/standing-orders judge <name> [court alias]
```

It fuzzy-matches the name. It prints the judge, their standing orders with
source URLs and the date each was last checked, and where to get the orders
right now. It warns when nothing is collected yet, or when an order was last
checked more than 3 months ago. Quote the rule text and give the source URL.
When the stored copy is stale or missing, read the live document. If you can,
update it as a refresh unit (below) and open a PR.

## If you are doing a unit of work

```sh
tools/standing-orders context <unit>   # your whole task: state, write-set, judges, recipe, rules, gate
# ... do the work, inside the write-set only ...
tools/standing-orders verify <unit>    # must print VERIFY OK <unit>; findings are SO-E<nnn> <file>: what -- fix: how
```

The ready units are in `data/worklist.json`. Unit kinds: `survey:<court>` and `refresh:<court>` (same
brief and gate), `extract:<id>` (read orders into rules) and `verify:<id>` (an independent second
reading), where `<id>` is an order folder, a judge folder, `<court>/orders` or a court (docs/SYSTEM.md,
"Units"). A judge we could not get has an open `missing-judge` issue.

## Rules

- Write only inside your unit's write-set. `verify` rejects anything else.
  Generated files are never edited by hand: `judge.org`, `README.md`'s judges
  table, `STATUS.md`, `data/*` other than the vocabulary, and `text.txt`.
- Get every order with `tools/standing-orders fetch`. It stores the file as
  served and writes the hashes and the header.
- `chambers.none_published` is the only way to record that a judge has no
  standing orders. Set it only after checking the judge's pages, and list
  every page you checked.
- `EFFECTIVE` only as the document states it. Never from PDF metadata or guesswork.
- Sources: public court websites and free dockets only. No PACER fee
  documents. Honor robots.txt and the crawl delay; one court host per unit.
- A site that refuses us stays not surveyed.
- Never delete a judge or an order. A departed judge gets `status: left`
  with evidence. A replaced order gets `STATUS: superseded`, and the new
  one names it in `SUPERSEDES`.
- Leave the next agent better off: put site quirks in `sources.json`
  `quirks`, and make the recipe mechanical (`read.kind: links`) when the
  site allows it.
- Code is Bend (`tools/bend/`); shell is only process and file glue.
- Never set `REVIEWED_BY`. Only a human attorney does that.
- Blocked on a decision only a human can make: stop, and end with `BLOCKED: <question>`.

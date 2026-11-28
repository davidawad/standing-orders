# Agent operating protocol

You are one of many agents working this repo at once. Read
docs/SYSTEM.md (the design, 5 minutes) before anything else. Formats are
in docs/SCHEMA.md; a finished order is in docs/examples/order.org.

## If you are using the data (answering a question about a judge)

```sh
so where "<court, judge name, CourtListener id, or case number>"
so profile <court> <judge> --doctype <id> --case-type civil   # local, no network
so check <judge>                                              # re-fetch that judge's sources; exit 10 = changed
```

Quote the rule text and give the source URL. If `so check` exits 10, answer
from the live document, say the stored copy is stale, and if you can, do the
refresh (below) and open a PR.

## If you are doing a unit of work

```sh
so worklist --ready          # or: just contribute pick
so claim <unit>              # atomic: creates branch unit/<unit>; non-zero = taken, pick another
so context <unit>            # your whole task: state, write-set, recipe, quirks, vocabulary, example, size, verify command
# ... do the work, inside the write-set only ...
so verify <unit>             # must exit 0; errors are SO-E<nnn> file:line: what -- fix: how
just contribute submit <unit>
```

Unit kinds (docs/SYSTEM.md, "Units"): `survey:<court>`, `extract:<order>`,
`verify:<order>`, `refresh:<court>`. `so context` is the brief; do what it says.

## Rules

- Write only inside your unit's write-set. `so verify` rejects anything else,
  and generated files (`judge.org`, `data/index.json`, `data/status.json`,
  `data/worklist.json`, `STATUS.md`, `text.txt`) are never hand-edited.
- Every rule needs a verbatim quote from `text.txt`. Paraphrase in the
  explanation, never in the quote. If a passage says two things, write two rules.
- Use the vocabulary. No topic fits: `TOPIC: other` plus `PROPOSED_TOPIC`.
  Don't invent ids.
- `EFFECTIVE` only as the document states it. Never from PDF metadata or guesswork.
- A verify unit must be a different model family from the order's `EXTRACTED_BY`.
  Read the original, not just the extract. Mark every rule agree, disagree or
  missing.
- Sources: public court websites and free dockets only. No PACER fee
  documents. Follow `sources.json` robots and crawl delay; one court host per unit.
- Never delete a judge or order. A departed judge gets `status: left` with
  evidence; a replaced order gets `STATUS: superseded`, and the new one
  `SUPERSEDES` it.
- Leave the next agent better off: put site quirks in `sources.json`
  `quirks`, and make the recipe mechanical (`read.kind: links`) when the
  site allows it.
- No new Python. Shell, or Rust in `tools/so`.
- Never set `REVIEWED_BY`. Only a human attorney does that.
- Blocked on a decision only a human can make: stop, and end with `BLOCKED: <question>`.

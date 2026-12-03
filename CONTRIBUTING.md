# Contributing

Every change here is a unit: a small piece of work with a brief, a declared set of files it may write, and a
gate that checks it. People and agents contribute the same way. AGENTS.md is the protocol; docs/SYSTEM.md is
the design; docs/SCHEMA.md is every file format.

## The loop

```sh
git switch -c <unit-kind>-<court>
tools/standing-orders context <unit>     # what to do, which files you may write, the gate command
# ... do the work ...
tools/standing-orders verify <unit>      # must print VERIFY OK <unit>
git commit -am "<unit>: <counts>" && git push -u origin HEAD
glab mr create --fill --target-branch master
```

Units:

| Unit | When | You write |
|---|---|---|
| `refresh:<court>` | an order changed, or a judge has a new one | the changed order folders, `sources.json`, `roster.json` |
| `survey:<court>` | a court is not surveyed (`data/worklist.json`) | the court's `sources.json`, `roster.json`, order folders |
| `extract:<id>` | an order has no rules yet | that `order.org`'s `* Summary` and `* Rules` |
| `verify:<id>` | an order's reading has not been checked | that `order.org`'s `* Verification` |

Ready units are listed in `data/worklist.json`. Generated files (`judge.org`, `STATUS.md`, the README table,
`data/` views) are rebuilt on master; never edit them.

## Missing judges

Each judge we could not get has an issue labeled `missing-judge`, with the court, the pages tried and why it
failed. If you can get the orders, do a `refresh:<court>` unit and put `Closes #<n>` in the merge request. If
you only know where they are, comment the URL on the issue.

## Rules

- Public court pages only. No PACER fee documents.
- Honor robots.txt. Never fake a user agent or work around a block.
- Quote rules verbatim; the gate checks every quote against the text.
- `chambers.none_published` only after checking the judge's pages, listing each one.
- Never set `REVIEWED_BY`; that is for a human attorney.

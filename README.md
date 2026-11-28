# standing-orders

The standing orders, chambers rules and practice standards of every judge in every court [formbook](https://github.com/davidawad/formbook) covers: for each one, where it came from (URL and the page that links it), the original file as served, and its text.

Status: roster built (phase 1 of [PLAN.md](PLAN.md)): 3,477 judges in 303 of 347 courts, not yet reconciled against court websites; no orders fetched yet.

## Layout

```
courts/<formbook court path>/
  court.json
  judges/<courtlistener person id>-<slug>/judge.json
```

Court paths and aliases are formbook's (CourtListener court ids, `data/courts.json`). The judge list comes from CourtListener's people-db bulk export and the Federal Judicial Center's service records (`data/roster-sources.json`, `data/roster.json`); the court's own judges page is the authority and wave 1 reconciles against it.

```sh
just roster-fetch   # download inputs into .cache/roster/
just roster         # regenerate the tree
```

## License

GNU GPL v3.0 for the code: see [LICENSE](LICENSE). Stored court documents are public records.

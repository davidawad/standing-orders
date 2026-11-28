# standing-orders

The standing orders, chambers rules and practice standards of every judge in every court [formbook](https://github.com/davidawad/formbook) covers: for each one, where it came from (URL and the page that links it), the original file as served, and its text.

Status: roster built (phase 1 of [PLAN.md](PLAN.md)): 3,477 judges in 303 of 347 courts, not yet reconciled against court websites; no orders fetched yet.

## Layout

The design is [docs/SYSTEM.md](docs/SYSTEM.md); every file format is in [docs/SCHEMA.md](docs/SCHEMA.md); a finished order is [docs/examples/order.org](docs/examples/order.org).

```
courts/<formbook court path>/
  court.json  roster.json  sources.json
  orders/<slug>/                          # court-wide orders
  judges/<courtlistener person id>-<slug>/
    judge.org                             # generated dossier
    orders/<slug>/order.org original.pdf text.txt
```

Court paths and aliases are formbook's (CourtListener court ids, `data/courts.json`). The judge list comes from CourtListener's people-db bulk export and the Federal Judicial Center's service records (`data/roster-sources.json`, `data/roster.json`); the court's own judges page is the authority, and each court's survey unit reconciles against it.

```sh
just roster-fetch   # download inputs into .cache/roster/
just roster         # regenerate the tree
```

## License

GNU GPL v3.0 for the code: see [LICENSE](LICENSE). Stored court documents are public records.

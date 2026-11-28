---
name: standing-orders
description: Look up a US judge's standing orders, chambers rules and practice standards from the standing-orders repo, with source links, a warning when the stored copy has not been checked in 3 months, and where to get the orders right now. Use when a filing, hearing or question names a judge ("what are Judge X's page limits", "does Judge Y want courtesy copies", "standing orders for Judge Z"), or to contribute a changed or new order back.
---

# standing-orders: a judge's standing orders, sourced

The standing-orders repo holds every standing order, chambers rule and practice standard of every judge in
formbook's 347 courts: each as the original file, its extracted text, its source URL and the page that links
it, and the date it was last checked. There is one `judge.org` per judge.

## Look up a judge

From a checkout of the repo (clone gitlab.com/davidawad/standing-orders):

```sh
tools/standing-orders judge <name> [court alias]      # e.g. tools/standing-orders judge sabraw, or: judge robinson casd
```

It fuzzy-matches the name (typos, first or last name, initials, court alias) and prints:
- the judge, the court, the position and the path to `judge.org`;
- `WARN` lines when no standing orders are collected yet, or when any order was last checked more than 3
  months ago;
- each standing order: its title, kind, case types, source URL, the date it was last checked and its age
  in days, and its folder (`order.org` and `text.txt` hold the text);
- where to get the orders right now: the order URLs, the pages that list them, and the chambers page.
  Before the court is surveyed, it gives the court's site and the CourtListener record instead.
- the other close matches, each with its exact id.

Then:
1. Read the order's `text.txt` (verbatim text) or `order.org` (header, and rules once they are extracted).
   Quote the text and give the URL.
2. If the tool warned that the orders are stale or missing, open the source URL and read the live document
   before you rely on it. Say which one you used.
3. If the live document differs from the stored one, or the judge has a new order, contribute it (below).

## Contribute a change

The repo works in units with a brief and a gate (AGENTS.md). For a changed or new order at one court:

```sh
tools/standing-orders context refresh:<court>        # the brief
tools/standing-orders fetch <order folder> --url <URL> --linked-from <page> --kind <kind> --case-types <types> --title "<title>"
tools/standing-orders verify refresh:<court>         # must print VERIFY OK
```

Commit on a branch and open a merge request, with the URL and what changed. A replaced order keeps its
folder as `:STATUS: superseded`; the new folder names it in `:SUPERSEDES:`.

Needs `jq`, `curl`, poppler (`pdftotext`, `pdfinfo`), `pandoc` for HTML orders, and `bend` (Bend 2,
https://bend-lang.com; the tool compiles its Bend modules on first use).

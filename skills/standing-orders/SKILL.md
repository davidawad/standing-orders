---
name: standing-orders
description: Look up a US judge's standing orders, chambers rules and practice standards from the standing-orders repo, with source links, a warning when the stored copy has not been checked in 3 months, and where to get the orders right now. Use when a filing, hearing or question names a judge ("what are Judge X's page limits", "does Judge Y want courtesy copies", "standing orders for Judge Z"), or to contribute a changed or new order back.
---

# standing-orders: a judge's standing orders, sourced

The standing-orders repo holds every standing order, chambers rule and practice standard of every judge in
formbook's courts (462, including California's county superior courts): each as the original file, its
extracted text, its source URL and the page that links it, and the date it was last checked. Most orders
also carry their rules: one heading per requirement with a verbatim quote the gate has found in the text,
and a `* Verification` section from an independent second reading. There is one `judge.org` per judge.

This is a rough draft. A judge's state is one of: complete (every order read and independently
verified), collected (orders stored, verification pending), no standing orders (confirmed, with the
pages checked), or missing (we could not get them; each has an open issue). Treat anything short of
complete as unchecked and read the source.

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

The repo works in units with a brief and a gate (AGENTS.md, CONTRIBUTING.md). For a changed or new order at
one court:

```sh
git switch -c refresh-<court>
tools/standing-orders context refresh:<court>        # the brief
tools/standing-orders fetch <order folder> --url <URL> --linked-from <page> --kind <kind> --case-types <types> --title "<title>"
tools/standing-orders verify refresh:<court>         # must print VERIFY OK
git commit -am "refresh(<court>): <what changed>" && git push -u origin HEAD
glab mr create --fill --target-branch master          # or open the merge request in the GitLab UI
```

A replaced order keeps its folder as `:STATUS: superseded`; the new folder names it in `:SUPERSEDES:`.
To read an order into rules, or check another reading, take an `extract:<order>` or `verify:<order>`
unit from `data/worklist.json` the same way (`context`, the work, `verify`, commit, merge request).

A judge marked missing has an open issue (label `missing-judge`). If you can get that judge's orders,
fetch them as above and close the issue from your merge request (`Closes #<n>`). If you only know where
they are, comment the URL on the issue.

Sources: public court pages only. Honor robots.txt; do not fake a user agent or work around a block.

Needs `jq`, `curl`, poppler (`pdftotext`, `pdfinfo`), `pandoc` for HTML orders, and `bend` (Bend 2,
https://bend-lang.com; the tool compiles its Bend modules on first use).

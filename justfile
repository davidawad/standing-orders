# standing-orders task runner: each recipe calls tools/standing-orders (Bend logic in tools/bend/, shell glue).

set shell := ["bash", "-euo", "pipefail", "-c"]

# list the recipes
default:
    @{{just_executable()}} --list

# find a judge: standing orders, staleness warnings, where to get them
judge +NAME:
    tools/standing-orders judge {{NAME}}

# rebuild every roster.json from CourtListener + FJC (needs duckdb)
roster:
    tools/standing-orders roster

# regenerate judge.org files, STATUS.md, the README judges table and data/worklist.json
views:
    tools/standing-orders views

# the brief for a unit
context UNIT:
    tools/standing-orders context {{UNIT}}

# the gate for a unit
verify UNIT:
    tools/standing-orders verify {{UNIT}}

# re-vendor data/courts.json from a formbook checkout (default ../formbook)
courts FORMBOOK="../formbook":
    jq --arg c "$(git -C {{FORMBOOK}} rev-parse HEAD)" '{_comment: "VENDORED from formbook data/index.json (courts only). Do not edit; refresh with just courts.", formbook_commit: $c, courts: .courts}' {{FORMBOOK}}/data/index.json > data/courts.json

# the Bend tests (ground equations, checked by the compiler)
test:
    for f in tools/bend/*.bend; do bend "$f" --check-only | grep -q 'ALL PROOFS CHECK' || { echo "FAIL $f"; exit 1; }; done; echo "bend: all checks pass"

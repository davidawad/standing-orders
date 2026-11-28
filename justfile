# standing-orders task runner. Every recipe is a straight pipeline into `so` (tools/so, Rust).

set shell := ["bash", "-euo", "pipefail", "-c"]

export SO_ROOT := justfile_directory()

so := "cargo run -q --release --manifest-path tools/so/Cargo.toml --"

# list the recipes
default:
    @{{just_executable()}} --list

# download the newest CourtListener people-db bulk CSVs and the FJC service CSV into .cache/roster/
roster-fetch:
    {{so}} roster-fetch

# build courts/<path>/court.json, judges/<id>-<slug>/judge.json, data/roster.json, data/worklist.json
roster:
    {{so}} roster

# re-vendor data/courts.json from a formbook checkout (default ../formbook)
courts FORMBOOK="../formbook":
    jq --arg c "$(git -C {{FORMBOOK}} rev-parse HEAD)" '{_comment: "VENDORED from formbook data/index.json (courts only). Do not edit; refresh with just courts.", formbook_commit: $c, courts: .courts}' {{FORMBOOK}}/data/index.json > data/courts.json

# unit tests of tools/so
test:
    cargo test -q --manifest-path tools/so/Cargo.toml

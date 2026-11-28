//! `so`: standing-orders tooling.
//! - `so roster-fetch`: download the newest CourtListener people-db bulk CSVs and the FJC service CSV into
//!   `.cache/roster/`, and record each source URL and SHA-256 in `data/roster-sources.json`.
//! - `so roster`: build the court and judge tree from those files: `courts/<path>/court.json`,
//!   `courts/<path>/judges/<cl id>-<slug>/judge.json`, `data/roster.json`, `data/worklist.json`.
mod fetch;
mod roster;
mod util;

use std::process::ExitCode;

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let (cmd, rest) = args
        .split_first()
        .map_or(("", &[][..]), |(c, r)| (c.as_str(), r));
    let result = match cmd {
        "roster-fetch" => fetch::main(rest),
        "roster" => roster::main(rest),
        _ => Err(util::fail(2, "usage: so roster-fetch | roster [--dry-run]")),
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("{}", e.msg);
            ExitCode::from(e.code)
        }
    }
}

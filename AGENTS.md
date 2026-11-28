# Agent operating protocol

Read PLAN.md first. Phases 0-1 (scaffold, roster) are done; wave 1 (one unit per court in `data/worklist.json`) is next.

- Generated files: `data/courts.json` (vendored from formbook), `data/roster-sources.json`, `data/roster.json`, `data/worklist.json`, and the `roster` key of every `judge.json` plus the court metadata keys of every `court.json`. Do not hand-edit them; rerun `just roster`. Every other key in those files is a hand field and survives regeneration.
- Never delete a judge folder. A judge who left gets `"status": "left"` with the page that shows it in `notes`.
- Sources: public court websites and free dockets only. No PACER fee documents. Check robots.txt and honor any crawl-delay.
- No new Python. Shell, or Rust in `tools/so`.
- One court per unit: do not edit another court's folder or shared files unless the work is about them.
- If a decision is only David's, stop and end with `BLOCKED: <question>`.

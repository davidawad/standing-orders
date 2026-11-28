//! `so roster [--dry-run]`: the court and judge tree, from the files `so roster-fetch` cached.
//!
//! A judge is a CourtListener person with an open position (no `date_termination`) of a judicial type at a
//! court in `data/courts.json`. Dropped, with the reason in `data/roster.json` `excluded`: a person with a date
//! of death (CourtListener or FJC), and a person whose FJC service record (`fjc_id` is FJC's `jid`) has no
//! open commission. Rows that are
//! an alias of another person (`is_alias_of_id`) count as that person.
//!
//! Generated fields are rewritten on every run; hand fields survive: in `judge.json` everything but `roster`,
//! in `court.json` everything but the court metadata keys. Nothing is deleted: a judge folder whose person is
//! no longer on the roster gets `roster.on_roster: false`.
use crate::util::{fail, read_json, repo_root, write_json, Res};
use serde_json::{json, Map, Value};
use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::path::Path;

/// CourtListener position types that are not judges.
const NOT_JUDGE: [&str; 4] = ["clerk", "prac", "da", ""];

#[derive(Debug, Clone, Default)]
pub struct Person {
    pub slug: String,
    pub first: String,
    pub middle: String,
    pub last: String,
    pub suffix: String,
    pub fjc_id: String,
    pub dod: String,
    pub alias_of: String,
}

#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Fjc {
    pub open: bool,
    pub senior: bool,
    pub dead: bool,
}

pub fn display_name(p: &Person) -> String {
    let suffix = match p.suffix.as_str() {
        "" => String::new(),
        "jr" => ", Jr.".into(),
        "sr" => ", Sr.".into(),
        "1" => " I".into(),
        "2" => " II".into(),
        "3" => " III".into(),
        "4" => " IV".into(),
        "5" => " V".into(),
        o => format!(" {o}"),
    };
    let parts: Vec<&str> = [p.first.as_str(), p.middle.as_str(), p.last.as_str()]
        .into_iter()
        .filter(|s| !s.is_empty())
        .collect();
    parts.join(" ") + &suffix
}

/// Folder slug: lowercase ascii alphanumerics and single hyphens.
pub fn slugify(s: &str) -> String {
    let raw: String = s
        .chars()
        .map(|c| if c.is_ascii_alphanumeric() { c.to_ascii_lowercase() } else { '-' })
        .collect();
    raw.split('-').filter(|w| !w.is_empty()).collect::<Vec<_>>().join("-")
}

fn reader(p: &Path, backslash: bool) -> Res<csv::Reader<std::fs::File>> {
    let mut b = csv::ReaderBuilder::new();
    if backslash {
        // CourtListener's bulk CSVs escape quotes as \" (Postgres COPY), not "".
        b.escape(Some(b'\\')).double_quote(false);
    }
    b.from_path(p).map_err(|e| fail(1, format!("{}: {e} (run so roster-fetch)", p.display())))
}

fn col(h: &csv::StringRecord, name: &str) -> Res<usize> {
    h.iter().position(|c| c == name).ok_or_else(|| fail(1, format!("missing column {name}")))
}

fn people(p: &Path) -> Res<HashMap<String, Person>> {
    let mut r = reader(p, true)?;
    let h = r.headers().map_err(|e| fail(1, e.to_string()))?.clone();
    let ix: Vec<usize> = ["id", "slug", "name_first", "name_middle", "name_last", "name_suffix", "fjc_id", "date_dod", "is_alias_of_id"]
        .iter()
        .map(|c| col(&h, c))
        .collect::<Res<_>>()?;
    let mut out = HashMap::new();
    for rec in r.records() {
        let rec = rec.map_err(|e| fail(1, format!("{}: {e}", p.display())))?;
        let g = |i: usize| rec.get(ix[i]).unwrap_or("").trim().to_string();
        out.insert(g(0), Person {
            slug: g(1), first: g(2), middle: g(3), last: g(4), suffix: g(5),
            fjc_id: g(6), dod: g(7), alias_of: g(8),
        });
    }
    Ok(out)
}

/// FJC records keyed by `jid` (CourtListener's `fjc_id`): `judges.csv` maps jid to nid and gives the death
/// year; `federal-judicial-service.csv` (keyed by nid) gives open commissions and senior status.
fn fjc(service: &Path, judges: &Path) -> Res<HashMap<String, Fjc>> {
    let mut r = reader(service, false)?;
    let h = r.headers().map_err(|e| fail(1, e.to_string()))?.clone();
    let (nid, term, senior) = (col(&h, "nid")?, col(&h, "Termination Date")?, col(&h, "Senior Status Date")?);
    let mut by_nid: HashMap<String, Fjc> = HashMap::new();
    for rec in r.records() {
        let rec = rec.map_err(|e| fail(1, format!("{}: {e}", service.display())))?;
        let e = by_nid.entry(rec.get(nid).unwrap_or("").trim().to_string()).or_default();
        if rec.get(term).unwrap_or("").trim().is_empty() {
            e.open = true;
            e.senior |= !rec.get(senior).unwrap_or("").trim().is_empty();
        }
    }
    let mut r = reader(judges, false)?;
    let h = r.headers().map_err(|e| fail(1, e.to_string()))?.clone();
    let (nid, jid, death) = (col(&h, "nid")?, col(&h, "jid")?, col(&h, "Death Year")?);
    let mut out = HashMap::new();
    for rec in r.records() {
        let rec = rec.map_err(|e| fail(1, format!("{}: {e}", judges.display())))?;
        let mut f = by_nid.get(rec.get(nid).unwrap_or("").trim()).copied().unwrap_or_default();
        f.dead = !rec.get(death).unwrap_or("").trim().is_empty();
        out.insert(rec.get(jid).unwrap_or("").trim().to_string(), f);
    }
    Ok(out)
}

#[derive(Debug, Clone)]
pub struct Pos {
    pub id: String,
    pub court: String,
    pub person: String,
    pub kind: String,
    pub title: String,
    pub start: String,
}

fn positions(p: &Path, courts: &Map<String, Value>) -> Res<Vec<Pos>> {
    let mut r = reader(p, true)?;
    let h = r.headers().map_err(|e| fail(1, e.to_string()))?.clone();
    let ix: Vec<usize> = ["id", "court_id", "person_id", "position_type", "job_title", "date_start", "date_termination"]
        .iter()
        .map(|c| col(&h, c))
        .collect::<Res<_>>()?;
    let mut out = Vec::new();
    for rec in r.records() {
        let rec = rec.map_err(|e| fail(1, format!("{}: {e}", p.display())))?;
        let g = |i: usize| rec.get(ix[i]).unwrap_or("").trim().to_string();
        let (court, kind) = (g(1), g(3));
        if g(6).is_empty() && courts.contains_key(&court) && !NOT_JUDGE.contains(&kind.as_str()) && !g(2).is_empty() {
            out.push(Pos { id: g(0), court, person: g(2), kind, title: g(4), start: g(5) });
        }
    }
    Ok(out)
}

/// Why a person is not on the roster, or None to keep them.
pub fn exclusion(p: &Person, fjc: &HashMap<String, Fjc>) -> Option<&'static str> {
    if !p.dod.is_empty() {
        return Some("deceased (CourtListener date_dod)");
    }
    match fjc.get(&p.fjc_id).filter(|_| !p.fjc_id.is_empty()) {
        Some(f) if f.dead => Some("deceased (FJC death year)"),
        Some(f) if !f.open => Some("no open FJC commission"),
        _ => None,
    }
}

/// Merge: keep every key of `old` except `roster`, which takes `roster`; new files get the hand-field defaults.
pub fn merge_judge(old: Option<Value>, base: Value, roster: Value) -> Value {
    let mut m = match old {
        Some(Value::Object(m)) => m,
        _ => base.as_object().cloned().unwrap_or_default(),
    };
    m.insert("roster".into(), roster);
    Value::Object(m)
}

pub fn main(args: &[String]) -> Res<()> {
    let dry = match args {
        [] => false,
        [a] if a == "--dry-run" => true,
        _ => return Err(fail(2, "usage: so roster [--dry-run]")),
    };
    let root = repo_root()?;
    let cache = root.join(".cache/roster");
    let courts_doc = read_json(&root.join("data/courts.json"))?;
    let courts = courts_doc["courts"].as_object().cloned().ok_or_else(|| fail(1, "data/courts.json: no courts"))?;
    let people = people(&cache.join("people-db-people.csv"))?;
    let fjc = fjc(&cache.join("fjc-federal-judicial-service.csv"), &cache.join("fjc-judges.csv"))?;
    let pos = positions(&cache.join("people-db-positions.csv"), &courts)?;
    let sources = read_json(&root.join("data/roster-sources.json")).unwrap_or(Value::Null);

    // (court, canonical person) -> open positions
    let mut seats: BTreeMap<(String, String), Vec<Pos>> = BTreeMap::new();
    let mut excluded: BTreeMap<(String, String), &'static str> = BTreeMap::new();
    for p in pos {
        let canon = people.get(&p.person).filter(|x| !x.alias_of.is_empty()).map_or(p.person.clone(), |x| x.alias_of.clone());
        let Some(person) = people.get(&canon) else { continue };
        match exclusion(person, &fjc) {
            Some(why) => { excluded.insert((p.court.clone(), canon), why); }
            None => seats.entry((p.court.clone(), canon)).or_default().push(p),
        }
    }

    let mut judges_out = Vec::new();
    let mut per_court: BTreeMap<String, usize> = BTreeMap::new();
    let mut written = 0usize;
    let mut on_roster: BTreeSet<String> = BTreeSet::new();
    for ((court, pid), ps) in &seats {
        let person = &people[pid];
        let c = &courts[court];
        let slug = slugify(if person.slug.is_empty() { &person.last } else { &person.slug });
        let rel = format!("{}/judges/{pid}-{slug}", c["path"].as_str().unwrap_or(""));
        let service = match fjc.get(&person.fjc_id) {
            Some(f) if f.senior => "senior",
            Some(_) => "active",
            None => "unknown",
        };
        let roster = json!({
            "on_roster": true,
            "courtlistener_person_id": pid.parse::<u64>().ok(),
            "courtlistener_url": format!("https://www.courtlistener.com/person/{pid}/{}/", person.slug),
            "fjc_nid": if person.fjc_id.is_empty() { Value::Null } else { json!(person.fjc_id) },
            "service": service,
            "positions": ps.iter().map(|p| json!({"courtlistener_position_id": p.id.parse::<u64>().ok(),
                "position_type": p.kind, "job_title": p.title, "date_start": p.start})).collect::<Vec<_>>(),
        });
        let base = json!({"id": format!("{pid}-{slug}"), "name": display_name(person), "court": court,
            "status": "todo", "chambers_url": null, "notes": ""});
        let f = root.join(&rel).join("judge.json");
        let doc = merge_judge(read_json(&f).ok(), base, roster);
        if !dry && write_json(&f, &doc)? { written += 1; }
        on_roster.insert(rel.clone());
        *per_court.entry(court.clone()).or_default() += 1;
        judges_out.push(json!({"id": doc["id"], "court": court, "name": doc["name"], "service": service, "path": rel}));
    }

    // judge folders no longer on the roster: flag, never delete
    let mut stale = 0usize;
    for c in courts.values() {
        let dir = root.join(c["path"].as_str().unwrap_or("")).join("judges");
        let Ok(rd) = std::fs::read_dir(&dir) else { continue };
        for e in rd.flatten() {
            let rel = format!("{}/judges/{}", c["path"].as_str().unwrap_or(""), e.file_name().to_string_lossy());
            let f = e.path().join("judge.json");
            if on_roster.contains(&rel) || !f.is_file() { continue; }
            let mut doc = read_json(&f)?;
            if doc.pointer("/roster/courtlistener_person_id").is_some_and(|v| !v.is_null()) {
                doc["roster"]["on_roster"] = json!(false);
                stale += 1;
                if !dry { write_json(&f, &doc)?; }
            }
        }
    }

    let mut units = Vec::new();
    for (alias, c) in &courts {
        let f = root.join(c["path"].as_str().unwrap_or("")).join("court.json");
        let mut m = match read_json(&f) {
            Ok(Value::Object(m)) => m,
            _ => json!({"status": "todo", "notes": ""}).as_object().cloned().unwrap_or_default(),
        };
        for k in ["name", "level", "kind", "circuit", "state", "path"] {
            m.insert(k.into(), c[k].clone());
        }
        m.insert("alias".into(), json!(alias));
        m.insert("judges_on_roster".into(), json!(per_court.get(alias).copied().unwrap_or(0)));
        if !dry { write_json(&f, &Value::Object(m))?; }
        units.push(json!({"id": alias, "kind": "court", "court_path": c["path"], "level": c["level"],
            "judges": per_court.get(alias).copied().unwrap_or(0), "status": "open"}));
    }

    let excl: Vec<Value> = excluded.iter().filter(|(k, _)| !seats.contains_key(*k))
        .map(|((court, pid), why)| json!({"court": court, "courtlistener_person_id": pid, "name": display_name(&people[pid]), "reason": why}))
        .collect();
    let no_judges: Vec<&String> = courts.keys().filter(|a| !per_court.contains_key(*a)).collect();
    eprintln!("judges: {} in {} courts ({} courts with none); excluded: {}; stale folders: {stale}; judge.json written: {written}",
        judges_out.len(), per_court.len(), no_judges.len(), excl.len());
    if dry { return Ok(()); }
    write_json(&root.join("data/roster.json"), &json!({
        "_comment": "GENERATED by so roster from data/roster-sources.json. Do not edit.",
        "sources": sources["sources"], "fetched": sources["fetched"],
        "counts": {"judges": judges_out.len(), "courts_with_judges": per_court.len(), "courts_without_judges": no_judges.len(), "excluded": excl.len()},
        "courts_without_judges": no_judges, "excluded": excl, "judges": judges_out}))?;
    write_json(&root.join("data/worklist.json"), &json!({
        "_comment": "GENERATED by so roster. One unit per court (wave 1: sources, roster reconcile, court-wide orders).",
        "count": units.len(), "units": units}))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn person(dod: &str, fjc_id: &str) -> Person {
        Person { first: "Ann".into(), last: "Lee".into(), dod: dod.into(), fjc_id: fjc_id.into(), ..Default::default() }
    }

    #[test]
    fn names_and_slugs() {
        let p = Person { first: "Spottswood".into(), middle: "William".into(), last: "Robinson".into(), suffix: "3".into(), ..Default::default() };
        assert_eq!(display_name(&p), "Spottswood William Robinson III");
        assert_eq!(slugify("O'Neill--Smith, Jr."), "o-neill-smith-jr");
    }

    #[test]
    fn excludes_dead_and_fjc_terminated_only() {
        let fjc: HashMap<String, Fjc> = [
            ("1".into(), Fjc { open: false, ..Default::default() }),
            ("2".into(), Fjc { open: true, senior: true, dead: false }),
            ("3".into(), Fjc { open: true, senior: false, dead: true }),
        ].into();
        assert!(exclusion(&person("2001-01-01", ""), &fjc).is_some());
        assert!(exclusion(&person("", "1"), &fjc).is_some());
        assert!(exclusion(&person("", "3"), &fjc).is_some());
        assert!(exclusion(&person("", "2"), &fjc).is_none());
        assert!(exclusion(&person("", ""), &fjc).is_none());
    }

    #[test]
    fn merge_keeps_hand_fields() {
        let old = json!({"id": "x", "status": "done", "chambers_url": "https://a", "roster": {"on_roster": false}});
        let m = merge_judge(Some(old), json!({"status": "todo"}), json!({"on_roster": true}));
        assert_eq!(m["status"], "done");
        assert_eq!(m["chambers_url"], "https://a");
        assert_eq!(m["roster"]["on_roster"], true);
        let fresh = merge_judge(None, json!({"status": "todo"}), json!({"on_roster": true}));
        assert_eq!(fresh["status"], "todo");
    }
}

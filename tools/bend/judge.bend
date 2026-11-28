import Base
import ./util.bend as U

# standing-orders judge <name...>: fuzzy-find a judge, warn when the stored standing orders are stale (not checked in 90 days)
# or missing, and print where to get the judge's standing orders right now.
#
# A judge record is a tools/judges.jq line; an order record is a tools/orders.awk line (field numbers there).

# Is a within one insertion, deletion or substitution of b?
def edit1.tail(+ta: String, +tb: String, +a: String, +b: String) -> Bool:
  Bool.or(String.eq(ta, tb), Bool.or(String.eq(a, tb), String.eq(ta, b)))

def edit1(a: String, b: String) -> Bool:
  match a b:
    case SNil{} _:
      Nat.is_le(String.length(b), 1n)
    case SCon{ha, ta} SNil{}:
      String.is_empty(ta)
    case SCon{+ha, +ta} SCon{+hb, +tb}:
      U.pick(Bool, Char.is_eq(ha, hb), edit1(ta, tb), edit1.tail(ta, tb, SCon{ha, ta}, SCon{hb, tb}))

# Score of query word q against one name word n: 3 exact, 2 prefix (q of 2+ letters), 1 one edit away (q of 4+).
def tscore.edit(ok: Bool) -> U32:
  U.pick(U32, ok, 1, 0)

def tscore.prefix(+q: String, +n: String, ok: Bool) -> U32:
  match ok:
    case True{}:
      2
    case False{}:
      tscore.edit(Bool.and(Nat.is_le(4n, String.length(q)), edit1(q, n)))

def tscore.exact(+q: String, +n: String, ok: Bool) -> U32:
  match ok:
    case True{}:
      3
    case False{}:
      tscore.prefix(q, n, Bool.and(Nat.is_le(2n, String.length(q)), String.starts_with(n, q)))

def tscore(+q: String, +n: String) -> U32:
  tscore.exact(q, n, String.eq(q, n))

def max(+a: U32, +b: U32) -> U32:
  U.pick(U32, U32.is_ge(a, b), a, b)

def best(+q: String, ns: List<&2, String>) -> U32:
  match ns:
    case Nil{}:
      0
    case Con{+n, t}:
      max(tscore(q, n), best(q, t))

# Court words (alias and name) count once each, as 1: they narrow, they do not identify.
def cbest(+q: String, ns: List<&2, String>) -> U32:
  match ns:
    case Nil{}:
      0
    case Con{+n, t}:
      max(U.pick(U32, Bool.or(String.eq(q, n), Bool.and(Nat.is_le(3n, String.length(q)), String.starts_with(n, q))), 1, 0), cbest(q, t))

def score.word(+q: String, +names: List<&2, String>, +court: List<&2, String>) -> U32:
  max(best(q, names), cbest(q, court))

# Every matched query word adds 10, plus its word score; an exact judge id adds 100.
def score.go(qs: List<&2, String>, +names: List<&2, String>, +court: List<&2, String>) -> U32:
  match qs:
    case Nil{}:
      0
    case Con{q, t}:
      +s = score.word(q, names, court)
      (U.pick(U32, U32.is_gt(s, 0), 10, 0) + s + score.go(t, names, court) : U32)

def score(+query: String, +rec: List<&2, String>) -> U32:
  +names = List.append(&2, String, U.words(U.at(rec, 4n)), U.words(U.at(rec, 9n)))
  +court = {U.at(rec, 0n) <> U.words(U.at(rec, 1n)) : List<&2, String>}
  (score.go(U.words(query), names, court) + U.pick(U32, String.eq(query, U.at(rec, 3n)), 100, 0) : U32)

type Hit is Data:
  Hit{score: U32, rec: List<&2, String>}

def scored(+query: String, recs: List<&2, List<&2, String>>) -> List<&2, Hit>:
  match recs:
    case Nil{}:
      Nil{}
    case Con{+r, t}:
      Hit{score(query, r), r} <> scored(query, t)

def ge(a: Hit, b: Hit) -> Bool:
  match a b:
    case Hit{sa, ra} Hit{sb, rb}:
      U32.is_ge(sa, sb)

def hit(a: Hit) -> Bool:
  match a:
    case Hit{s, r}:
      U32.is_ge(s, 10)

def ranked(+query: String, recs: List<&2, List<&2, String>>) -> List<&2, Hit>:
  List.take(&2, Hit, List.sort(~(Hit), ~ge,
    List.filter(~(Hit), ~hit, scored(query, recs))), 6n)

# ---- the report ----

def has(+x: String, xs: List<&2, String>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{h, t}:
      Bool.or(String.eq(x, h), has(x, t))

# An order record applies to judge id when ISSUED_BY names the judge or the court.
def applies(+id: String, +o: List<&2, String>) -> Bool:
  +by = String.split(U.at(o, 2n), ' ')
  Bool.or(has(id, by), has("court", by))

def keep(k: Bool, o: List<&2, String>, rest: List<&2, List<&2, String>>) -> List<&2, List<&2, String>>:
  match k:
    case True{}:
      o <> rest
    case False{}:
      rest

def applying(+id: String, os: List<&2, List<&2, String>>) -> List<&2, List<&2, String>>:
  match os:
    case Nil{}:
      Nil{}
    case Con{+o, t}:
      keep(applies(id, o), o, applying(id, t))

def age(+today: U32, +date: String) -> U32:
  U.pick(U32, String.is_empty(date), 100000, (today - U.days(date) : U32))

def stale(+today: U32, +date: String) -> Bool:
  U32.is_gt(age(today, date), 90)

def order.line(+today: U32, +o: List<&2, String>) -> String:
  +checked = U.at(o, 8n)
  +title = U.pick(String, String.is_empty(U.at(o, 10n)), U.at(o, 1n), U.at(o, 10n))
  "- " ++ title ++ " (" ++ U.at(o, 4n) ++ ", " ++ U.at(o, 5n) ++ ", " ++ U.at(o, 3n) ++ ")\n  " ++ U.at(o, 6n)
    ++ "\n  checked " ++ checked ++ ", " ++ U32.show(age(today, checked)) ++ " days ago"
    ++ U.pick(String, stale(today, checked), " -- STALE: over 3 months, re-check the source before relying on it", "")
    ++ "\n  file: " ++ U.at(o, 0n) ++ "/order.org\n"

def orders.text(+today: U32, os: List<&2, List<&2, String>>) -> String:
  match os:
    case Nil{}:
      ""
    case Con{o, t}:
      order.line(today, o) ++ orders.text(today, t)

def any_stale(+today: U32, os: List<&2, List<&2, String>>) -> Bool:
  match os:
    case Nil{}:
      False{}
    case Con{+o, t}:
      Bool.or(Bool.and(String.eq(U.at(o, 3n), "current"), stale(today, U.at(o, 8n))), any_stale(today, t))

def keeps(k: Bool, s: String, rest: List<&2, String>) -> List<&2, String>:
  match k:
    case True{}:
      s <> rest
    case False{}:
      rest

# Distinct non-empty strings, last occurrence kept.
def uniq(xs: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{+h, +t}:
      keeps(Bool.not(Bool.or(String.is_empty(h), has(h, t))), h, uniq(t))

def col(os: List<&2, List<&2, String>>, +n: Nat) -> List<&2, String>:
  match os:
    case Nil{}:
      Nil{}
    case Con{o, t}:
      U.at(o, n) <> col(t, n)

# sources.json pages (role, judge, url lines) that list orders for this judge or the court.
def src.keep(+id: String, +p: List<&2, String>) -> Bool:
  +role = U.at(p, 0n)
  +j = U.at(p, 1n)
  Bool.and(Bool.or(String.eq(role, "orders-index"), Bool.or(String.eq(role, "court-orders-index"), String.eq(role, "judge-page"))),
    Bool.or(String.is_empty(j), String.eq(j, id)))

def src.urls(+id: String, ps: List<&2, List<&2, String>>) -> List<&2, String>:
  match ps:
    case Nil{}:
      Nil{}
    case Con{+p, t}:
      keeps(src.keep(id, p), U.at(p, 2n), src.urls(id, t))

def bullets(xs: List<&2, String>) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{h, t}:
      "- " ++ h ++ "\n" ++ bullets(t)

def federal(+rec: List<&2, String>) -> Bool:
  String.contains(U.at(rec, 2n), "/federal/")

def court_site(+rec: List<&2, String>) -> String:
  U.pick(String, Bool.or(federal(rec), String.ends_with(U.at(rec, 2n), "court-of-appeals")),
    "- https://www." ++ U.at(rec, 0n) ++ ".uscourts.gov (the court's site by the uscourts.gov naming pattern; not yet confirmed by a survey)\n", "")

def where_to(+rec: List<&2, String>, +os: List<&2, List<&2, String>>, +srcs: List<&2, List<&2, String>>) -> String:
  +found = uniq(List.append(&2, String, U.at(rec, 8n) <> col(os, 6n), List.append(&2, String, col(os, 7n), src.urls(U.at(rec, 3n), srcs))))
  +cl = U.at(rec, 13n)
  U.pick(String, List.is_empty(&2, String, found),
    "No source recorded yet: this court has not been surveyed.\n" ++ court_site(rec)
      ++ U.pick(String, String.is_empty(cl), "", "- " ++ cl ++ " (CourtListener: the judge's record, not the orders)\n"),
    bullets(found))

def warns(+today: U32, +rec: List<&2, String>, +os: List<&2, List<&2, String>>) -> String:
  +none = U.at(rec, 11n)
  +left = U.pick(String, String.eq(U.at(rec, 7n), "left"), "NOTE: the roster marks this judge as having left the court.\n", "")
  +nothing = Bool.and(List.is_empty(&2, List<&2, String>, os), String.is_empty(none))
  left
    ++ U.pick(String, nothing, "WARN: no standing orders for this judge are in the repo yet"
         ++ U.pick(String, String.is_empty(U.at(rec, 10n)), " (the court has not been surveyed).", " (surveyed, nothing found, not confirmed as none).")
         ++ " Get them from the sources below.\n", "")
    ++ U.pick(String, any_stale(today, os), "WARN: some of these standing orders were last checked over 3 months ago. Re-check the source before relying on them.\n", "")
    ++ U.pick(String, Bool.and(Bool.not(String.is_empty(none)), stale(today, none)),
         "WARN: 'no standing orders' was confirmed on " ++ none ++ ", over 3 months ago. Re-check.\n", "")

def report(+today: U32, +rec: List<&2, String>, +os: List<&2, List<&2, String>>, +srcs: List<&2, List<&2, String>>) -> String:
  +none = U.at(rec, 11n)
  U.at(rec, 4n) ++ ", " ++ U.at(rec, 1n) ++ " (" ++ U.at(rec, 0n) ++ ")\n"
    ++ "id " ++ U.at(rec, 3n) ++ "; position " ++ U.at(rec, 5n) ++ "; service " ++ U.at(rec, 6n) ++ "; " ++ U.at(rec, 7n)
    ++ U.pick(String, String.is_empty(U.at(rec, 9n)), "", "; case initials " ++ U.at(rec, 9n)) ++ "\n"
    ++ "file: " ++ U.at(rec, 2n) ++ "/judges/" ++ U.at(rec, 3n) ++ "/judge.org\n\n"
    ++ warns(today, rec, os)
    ++ "\nStanding orders:\n"
    ++ U.pick(String, List.is_empty(&2, List<&2, String>, os),
         U.pick(String, String.is_empty(none), "none in the repo\n",
           "none: the judge publishes no standing orders (confirmed " ++ none ++ ", " ++ U32.show(age(today, none)) ++ " days ago; pages checked: " ++ U.at(rec, 12n) ++ ")\n"),
         orders.text(today, os))
    ++ "\nWhere to get them now:\n" ++ where_to(rec, os, srcs)

def others(rs: List<&2, Hit>) -> String:
  match rs:
    case Nil{}:
      ""
    case Con{Hit{s, +r}, t}:
      "- " ++ U.at(r, 4n) ++ ", " ++ U.at(r, 1n) ++ " (" ++ U.at(r, 0n) ++ "): tools/standing-orders judge " ++ U.at(r, 3n) ++ "\n" ++ others(t)

def judges.cmd() -> String:
  "jq -r --slurpfile c data/courts.json -f tools/judges.jq $(jq -r '.courts[].path + \"/roster.json\"' data/courts.json)"

def orders.cmd(+rec: List<&2, String>) -> String:
  +p = U.at(rec, 2n)
  "for d in " ++ U.q(p ++ "/judges/" ++ U.at(rec, 3n) ++ "/orders") ++ " " ++ U.q(p ++ "/orders")
    ++ "; do [ -d \"$d\" ] && find \"$d\" -name order.org -exec awk -f tools/orders.awk {} +; done; true"

def sources.cmd(+rec: List<&2, String>) -> String:
  "jq -r '.pages[]? | [.role, (.judge // \"\"), .url] | @tsv' " ++ U.q(U.at(rec, 2n) ++ "/sources.json") ++ " 2>/dev/null; true"

def recs.go(ls: List<&2, String>) -> List<&2, List<&2, String>>:
  match ls:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      U.fields(h) <> recs.go(t)

def recs(s: String) -> List<&2, List<&2, String>>:
  recs.go(U.lines(s))

def top.go(+today: U32, +rec: List<&2, String>, +rest: List<&2, Hit>) -> IO(Unit):
  do IO<Unit>:
    os : String <- U.sh(orders.cmd(rec))
    ss : String <- U.sh(sources.cmd(rec))
    +mine : List<&2, List<&2, String>> = applying(U.at(rec, 3n), recs(os))
    IO.print(report(today, rec, mine, recs(ss))
      ++ U.pick(String, List.is_empty(&2, Hit, rest), "", "\nOther matches:\n" ++ others(rest)))

def top(+today: U32, +best: Hit, rest: List<&2, Hit>) -> IO(Unit):
  match best:
    case Hit{s, +rec}:
      top.go(today, rec, rest)

def run.ranked(+today: U32, +query: String, rs: List<&2, Hit>) -> IO(Unit):
  match rs:
    case Nil{}:
      IO.print("no judge matches \"" ++ query ++ "\". Try the last name alone, or add the court alias (casd, ca9, nysd).")
    case Con{h, t}:
      top(today, h, t)

def run.query(+query: String) -> IO(Unit):
  do IO<Unit>:
    js : String <- U.sh(judges.cmd())
    d : String <- U.sh("date -u +%F")
    run.ranked(U.days(String.trim(d)), query, ranked(query, recs(js)))

def join1(xs: List<String>) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{h, t}:
      h ++ " " ++ join1(t)

def main.args(args: List<String>) -> IO(Unit):
  match args:
    case Nil{}:
      IO.print("usage: tools/standing-orders judge <name> [court alias]")
    case Con{prog, rest}:
      run.query(String.trim(join1(rest)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    main.args(args)

def t.edit1() -> {Bool.and(edit1("sabrow", "sabraw"), Bool.not(edit1("sabraw", "sabrina"))) == True{} : Bool}:
  {==}

def t.score() -> {score("sabraw", ["casd", "S.D. Cal.", "p", "2821-dana-makoto-sabraw", "Dana Makoto Sabraw", "jud", "", "", "", "DMS"]) == 13 : U32}:
  {==}

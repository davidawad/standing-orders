import Base
import ./util.bend as U

# standing-orders check <extract|verify> <order dir>: the claims gate of one order (docs/SCHEMA.md, order.org).
# Reads tools/rules.awk lines, the order's text.txt and the vocabulary, and prints one finding per line:
#   SO-E<nnn> <file>:<line>: <what> -- fix: <how>      (a failure)
#   NOTE <file>:<line>: <what>                          (a verifier's disagreement: a valid outcome of a verify unit)
# then CHECK OK or CHECK FAILED <n>.

def keep(k: Bool, x: String, rest: List<&2, String>) -> List<&2, String>:
  match k:
    case True{}:
      x <> rest
    case False{}:
      rest

def keepr(k: Bool, x: List<&2, String>, rest: List<&2, List<&2, String>>) -> List<&2, List<&2, String>>:
  match k:
    case True{}:
      x <> rest
    case False{}:
      rest

# ---- quote normalization (data/policy.json quote_normalization) ----

def digits.only(s: String) -> Bool:
  match s:
    case SNil{}:
      True{}
    case SCon{h, t}:
      Bool.and(Char.is_digit(h), digits.only(t))

def page_number(+s: String) -> Bool:
  +t = String.trim(s)
  Bool.and(Bool.not(String.is_empty(t)), digits.only(t))

# pleading paper: pdftotext keeps the margin line number (1-28) at the start of each line; drop a leading one- or
# two-digit number followed by two or more spaces (a section number such as "2." or "2.1" keeps its dot and stays).
def lead_digits(s: String) -> Nat:
  match s:
    case SNil{}:
      0n
    case SCon{h, t}:
      U.pick(Nat, Char.is_digit(h), 1n+lead_digits(t), 0n)

def strip_lineno.k(+s: String, +k: Nat) -> String:
  +rest = String.drop(s, k)
  U.pick(String, Bool.and(Bool.and(Nat.is_le(1n, k), Nat.is_le(k, 2n)), String.starts_with(rest, "  ")), String.trim(rest), s)

def strip_lineno(+s: String) -> String:
  +t = String.trim(s)
  strip_lineno.k(t, lead_digits(t))

def drop_pages(ls: List<&2, String>) -> List<&2, String>:
  match ls:
    case Nil{}:
      Nil{}
    case Con{+h, t}:
      keep(Bool.not(page_number(h)), strip_lineno(h), drop_pages(t))

def starts_lower(s: String) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{h, t}:
      Char.is_lower(h)

def drop_last(s: String) -> String:
  String.reverse(String.drop(String.reverse(s), 1n))

# a line ending in "-" before a line starting lowercase is one hyphenated word
def joinl(+a: String, +rest: String) -> String:
  U.pick(String, Bool.and(String.ends_with(a, "-"), starts_lower(rest)), drop_last(a) ++ rest,
    U.pick(String, String.is_empty(rest), a, a ++ " " ++ rest))

def join_lines(ls: List<&2, String>) -> String:
  match ls:
    case Nil{}:
      ""
    case Con{h, t}:
      joinl(h, join_lines(t))

def fold(+c: Char) -> Char:
  +u = Char.to_u32(c)
  U.pick(Char, Bool.or(U32.is_eq(u, 8216), Bool.or(U32.is_eq(u, 8217), U32.is_eq(u, 8242))), '\'',
  U.pick(Char, Bool.or(U32.is_eq(u, 8220), Bool.or(U32.is_eq(u, 8221), U32.is_eq(u, 8243))), '"',
  U.pick(Char, Bool.or(Bool.and(U32.is_ge(u, 8208), U32.is_le(u, 8213)), U32.is_eq(u, 8722)), '-',
  U.pick(Char, Bool.or(U32.is_eq(u, 160), Bool.or(U32.is_eq(u, 9), Bool.or(U32.is_eq(u, 10), U32.is_eq(u, 12)))), ' ', c))))

def squash.k(drop: Bool, c: Char, rest: String) -> String:
  match drop:
    case True{}:
      rest
    case False{}:
      SCon{c, rest}

# fold characters and collapse runs of spaces; sp: the previous output was a space
def squash(s: String, sp: Bool) -> String:
  match s:
    case SNil{}:
      SNil{}
    case SCon{h, +t}:
      +c = fold(h)
      +isp = Char.is_eq(c, ' ')
      squash.k(Bool.and(isp, sp), c, squash(t, isp))

def norm(s: String) -> String:
  String.trim(squash(join_lines(drop_pages(String.lines(s))), True{}))

def t.lineno() -> {norm(" 4   time and the first\n 5   three hours. 2.1  ADR Judge") == "time and the first three hours. 2.1 ADR Judge" : String}:
  {==}

def t.norm() -> {norm("Courtesy copies of plead-\n   ings, marked\n 4 \n as \u{201C}such\u{201D}.") == "Courtesy copies of pleadings, marked as \"such\"." : String}:
  {==}

# ---- vocabulary ----

def kind_ids(+k: String, vs: List<&2, List<&2, String>>) -> List<&2, String>:
  match vs:
    case Nil{}:
      Nil{}
    case Con{+v, t}:
      keep(String.eq(U.at(v, 0n), k), U.at(v, 1n), kind_ids(k, t))

def anchors(vs: List<&2, List<&2, String>>) -> List<&2, String>:
  match vs:
    case Nil{}:
      Nil{}
    case Con{+v, t}:
      keep(Bool.and(String.eq(U.at(v, 0n), "E"), Bool.not(String.eq(U.at(v, 2n), "filing"))), U.at(v, 1n), anchors(t))

def has(+x: String, xs: List<&2, String>) -> Bool:
  match xs:
    case Nil{}:
      False{}
    case Con{h, t}:
      Bool.or(String.eq(x, h), has(x, t))

def in_set(+x: String, +set: String) -> Bool:
  has(x, String.split(set, ' '))

# ---- model families ----

def fam.of(+s: String) -> String:
  U.pick(String, Bool.or(String.starts_with(s, "gpt"), Bool.or(String.starts_with(s, "codex"), Bool.or(String.starts_with(s, "o1"), Bool.or(String.starts_with(s, "o3"), String.starts_with(s, "o4"))))), "openai",
  U.pick(String, Bool.or(String.starts_with(s, "claude"), Bool.or(String.starts_with(s, "opus"), Bool.or(String.starts_with(s, "sonnet"), Bool.or(String.starts_with(s, "haiku"), String.starts_with(s, "fable"))))), "anthropic",
  U.pick(String, String.starts_with(s, "gemini"), "google", "")))

def family(+by: String) -> String:
  +who = String.to_lower(U.at(String.split(String.trim(by), ' '), 0n))
  +parts = String.split(who, '/')
  +m = fam.of(U.at(parts, 1n))
  +h = fam.of(U.at(parts, 0n))
  U.pick(String, Bool.not(String.is_empty(m)), m, U.pick(String, Bool.not(String.is_empty(h)), h, who))

def t.family() -> {Bool.and(String.eq(family("codex/gpt-6-luna 2026-11-28"), "openai"), String.eq(family("claude/opus-5.5 x"), "anthropic")) == True{} : Bool}:
  {==}

# ---- findings ----

def slug.ch(+c: Char) -> Bool:
  Bool.or(Char.is_lower(c), Bool.or(Char.is_digit(c), Char.is_eq(c, '-')))

def slug(s: String) -> Bool:
  match s:
    case SNil{}:
      True{}
    case SCon{h, t}:
      Bool.and(slug.ch(h), slug(t))

def find(+code: String, +file: String, +line: String, +what: String, +fix: String) -> String:
  code ++ " " ++ file ++ ":" ++ line ++ ": " ++ what ++ " -- fix: " ++ fix ++ "\n"

def when(b: Bool, s: String) -> String:
  U.pick(String, b, s, "")

def need(+file: String, +r: List<&2, String>, +k: String, +n: Nat) -> String:
  when(String.is_empty(U.at(r, n)), find("SO-E132", file, U.at(r, 1n), "rule `" ++ U.at(r, 2n) ++ "` has no :" ++ k ++ ":", "add :" ++ k ++ ": (docs/SCHEMA.md rule table)"))

def enum(+file: String, +r: List<&2, String>, +k: String, +n: Nat, +allowed: String) -> String:
  +v = U.at(r, n)
  when(Bool.and(Bool.not(String.is_empty(v)), Bool.not(in_set(v, allowed))),
    find("SO-E136", file, U.at(r, 1n), ":" ++ k ++ ": " ++ v ++ " is not one of " ++ allowed, "use one of " ++ allowed))

def applies.bad(ts: List<&2, String>, +ok: List<&2, String>) -> String:
  match ts:
    case Nil{}:
      ""
    case Con{+t, rest}:
      U.pick(String, Bool.or(String.is_empty(t), Bool.or(String.eq(t, "*"), has(t, ok))), "", t ++ " ") ++ applies.bad(rest, ok)

type Ctx is Data:
  Ctx{file: String, text: String, topics: List<&2, String>, applies: List<&2, String>, anchors: List<&2, String>}

def rule(c: Ctx, +r: List<&2, String>, +seen: List<&2, String>) -> String:
  match c:
    case Ctx{+file, +text, +topics, +ok, +anc}:
      +line = U.at(r, 1n)
      +id = U.at(r, 3n)
      +topic = U.at(r, 4n)
      +anchor = U.at(r, 12n)
      +quote = U.at(r, 15n)
      +nq = U.at(r, 16n)
      +bad = applies.bad(String.split(U.at(r, 8n), ' '), ok)
      need(file, r, "RULE_ID", 3n) ++ need(file, r, "TOPIC", 4n) ++ need(file, r, "MODALITY", 6n) ++ need(file, r, "SUBJECT", 7n)
        ++ need(file, r, "APPLIES_TO", 8n) ++ need(file, r, "LOCATOR", 14n)
        ++ when(Bool.and(Bool.not(String.is_empty(id)), Bool.or(Bool.not(slug(id)), has(id, seen))),
             find("SO-E133", file, line, ":RULE_ID: " ++ id ++ " is not a unique lowercase slug", "unique slug within the order"))
        ++ when(Bool.and(Bool.not(String.is_empty(topic)), Bool.not(has(topic, topics))),
             find("SO-E134", file, line, ":TOPIC: " ++ topic ++ " is not in data/topics.json", "use a topic id, or `other` with :PROPOSED_TOPIC:"))
        ++ when(Bool.and(String.eq(topic, "other"), String.is_empty(U.at(r, 5n))),
             find("SO-E135", file, line, "TOPIC other without :PROPOSED_TOPIC:", "add :PROPOSED_TOPIC: <slug>"))
        ++ enum(file, r, "MODALITY", 6n, "requires prohibits permits default informs")
        ++ enum(file, r, "SUBJECT", 7n, "parties counsel movant respondent court chambers petitioner appellant appellee applicant plaintiff defendant debtor creditor trustee government amicus")
        ++ enum(file, r, "CASE_TYPES", 9n, "civil criminal bankruptcy appellate all")
        ++ enum(file, r, "UNIT", 11n, "pages words lines points days court-days hours minutes weeks months copies")
        ++ enum(file, r, "RELATION", 13n, "before after within")
        ++ when(Bool.not(String.is_empty(bad)),
             find("SO-E137", file, line, ":APPLIES_TO: " ++ String.trim(bad) ++ " not a doctype (data/doctypes.json) or event (data/events.json)", "use vocabulary ids or *"))
        ++ when(Bool.and(Bool.not(String.is_empty(anchor)), Bool.not(has(anchor, anc))),
             find("SO-E138", file, line, ":ANCHOR: " ++ anchor ++ " is not an anchor or event id", "use data/events.json (kind anchor or event)"))
        ++ when(Bool.and(Bool.not(String.is_empty(U.at(r, 10n))), String.is_empty(U.at(r, 11n))), find("SO-E139", file, line, ":VALUE: without :UNIT:", "add :UNIT:"))
        ++ when(Bool.and(Bool.not(String.is_empty(anchor)), String.is_empty(U.at(r, 13n))), find("SO-E140", file, line, ":ANCHOR: without :RELATION:", "add :RELATION: before|after|within"))
        ++ when(String.eq(nq, "0"), find("SO-E141", file, line, "rule `" ++ U.at(r, 2n) ++ "` has no #+begin_quote block", "quote the passage verbatim from text.txt"))
        ++ when(Bool.not(Bool.or(String.eq(nq, "0"), String.eq(nq, "1"))), find("SO-E143", file, line, "a rule has one quote block", "split the rule"))
        ++ when(Bool.and(String.eq(nq, "1"), Bool.not(String.contains(text, norm(quote)))),
             find("SO-E142", file, line, "the quote of `" ++ U.at(r, 2n) ++ "` is not in text.txt",
               "copy the passage verbatim from text.txt (whitespace, hyphenation and curly quotes may differ; words may not)"))

def rules(+c: Ctx, rs: List<&2, List<&2, String>>, +seen: List<&2, String>) -> String:
  match rs:
    case Nil{}:
      ""
    case Con{+r, t}:
      rule(c, r, seen) ++ rules(c, t, U.at(r, 3n) <> seen)

def tagged(+tag: String, rs: List<&2, List<&2, String>>) -> List<&2, List<&2, String>>:
  match rs:
    case Nil{}:
      Nil{}
    case Con{+r, t}:
      keepr(String.eq(U.at(r, 0n), tag), r, tagged(tag, t))

def ids(rs: List<&2, List<&2, String>>) -> List<&2, String>:
  match rs:
    case Nil{}:
      Nil{}
    case Con{r, t}:
      U.at(r, 3n) <> ids(t)

def verdicts(+file: String, +known: List<&2, String>, vs: List<&2, List<&2, String>>) -> String:
  match vs:
    case Nil{}:
      ""
    case Con{+v, t}:
      +id = U.at(v, 2n)
      +verdict = U.at(v, 3n)
      U.pick(String, String.eq(id, "missing"), "NOTE " ++ file ++ ":" ++ U.at(v, 1n) ++ ": the verifier found a missing rule: " ++ U.at(v, 4n) ++ "\n",
        U.pick(String, Bool.not(has(id, known)), find("SO-E151", file, U.at(v, 1n), "verdict for unknown RULE_ID " ++ id, "one line per rule in * Rules"),
        U.pick(String, String.eq(verdict, "disagree"), "NOTE " ++ file ++ ":" ++ U.at(v, 1n) ++ ": the verifier disagrees on " ++ id ++ ": " ++ U.at(v, 4n) ++ "\n",
        U.pick(String, String.eq(verdict, "agree"), "", find("SO-E155", file, U.at(v, 1n), "verdict " ++ verdict ++ " is not agree or disagree", "agree | disagree -- why")))))
        ++ verdicts(file, known, t)

def unjudged(+file: String, ks: List<&2, String>, +vs: List<&2, String>) -> String:
  match ks:
    case Nil{}:
      ""
    case Con{+k, t}:
      when(Bool.not(has(k, vs)), find("SO-E154", file, "1", "no verdict for RULE_ID " ++ k, "add `- " ++ k ++ ": agree` or `disagree -- why`")) ++ unjudged(file, t, vs)

def vids(vs: List<&2, List<&2, String>>) -> List<&2, String>:
  match vs:
    case Nil{}:
      Nil{}
    case Con{v, t}:
      U.at(v, 2n) <> vids(t)

def errors(+file: String, es: List<&2, List<&2, String>>) -> String:
  match es:
    case Nil{}:
      ""
    case Con{+e, t}:
      find("SO-E111", file, U.at(e, 1n), U.at(e, 2n), "follow docs/SCHEMA.md order.org") ++ errors(file, t)

def report(+mode: String, +file: String, +text: String, +lines: List<&2, List<&2, String>>, +vocab: List<&2, List<&2, String>>) -> String:
  +hd = List.concat(&2, String, tagged("H", lines))
  +eb = U.at(hd, 1n)
  +vb = U.at(hd, 2n)
  +nr = U.at(hd, 3n)
  +rs = tagged("R", lines)
  +vs = tagged("V", lines)
  +none = List.is_empty(&2, List<&2, String>, rs)
  +ctx = {Ctx{file, norm(text), kind_ids("T", vocab), List.append(&2, String, kind_ids("D", vocab), kind_ids("E", vocab)), anchors(vocab)} : Ctx}
  errors(file, tagged("E", lines))
    ++ when(Bool.and(none, String.is_empty(nr)), find("SO-E003", file, "1", "no rules and no :NO_RULES:", "write the rules, or :NO_RULES: <reason> when the document states no practice requirement"))
    ++ when(Bool.and(Bool.not(none), Bool.not(String.is_empty(nr))), find("SO-E130", file, "1", ":NO_RULES: is set but the order has rules", "remove one"))
    ++ when(Bool.and(Bool.not(none), String.is_empty(eb)), find("SO-E131", file, "1", "rules without :EXTRACTED_BY:", "set :EXTRACTED_BY: <harness>/<model> <date>"))
    ++ rules(ctx, rs, [])
    ++ when(String.eq(mode, "verify"),
         when(String.is_empty(vb), find("SO-E005", file, "1", ":VERIFIED_BY: empty", "set :VERIFIED_BY: <harness>/<model> <date>"))
         ++ when(Bool.and(Bool.not(String.is_empty(vb)), String.eq(family(vb), family(eb))),
              find("SO-E150", file, "1", "the verifier's model family (" ++ family(vb) ++ ") is the extractor's", "verify with a different model family"))
         ++ verdicts(file, ids(rs), vs) ++ unjudged(file, ids(rs), vids(vs)))

def count.fail(ls: List<&2, String>) -> U32:
  match ls:
    case Nil{}:
      0
    case Con{+l, t}:
      (U.pick(U32, String.starts_with(l, "SO-E"), 1, 0) + count.fail(t) : U32)

def finish(+out: String) -> String:
  +n = count.fail(U.lines(out))
  out ++ U.pick(String, U32.is_eq(n, 0), "CHECK OK", "CHECK FAILED " ++ U32.show(n))

def recs.go(ls: List<&2, String>) -> List<&2, List<&2, String>>:
  match ls:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      U.fields(h) <> recs.go(t)

def recs(s: String) -> List<&2, List<&2, String>>:
  recs.go(U.lines(s))

def run(+mode: String, +dir: String) -> IO(Unit):
  do IO<Unit>:
    ls : String <- U.sh("awk -f tools/rules.awk " ++ U.q(dir ++ "/order.org"))
    tx : String <- U.sh("cat " ++ U.q(dir ++ "/text.txt") ++ " 2>/dev/null")
    vo : String <- U.sh("jq -r '.topics[] | \"T\\t\\(.id)\"' data/topics.json; jq -r '.events[] | \"E\\t\\(.id)\\t\\(.kind)\"' data/events.json; jq -r '.doctypes | keys[] | \"D\\t\\(.)\"' data/doctypes.json")
    IO.print(finish(report(mode, dir ++ "/order.org", tx, recs(ls), recs(vo))))

def join1(xs: List<String>) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{h, t}:
      h ++ "\t" ++ join1(t)

def main.args(+a: List<&2, String>) -> IO(Unit):
  run(U.at(a, 1n), U.at(a, 2n))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    main.args(U.fields(join1(args)))

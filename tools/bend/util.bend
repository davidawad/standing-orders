import Base

# Shell, TSV, text and date helpers for the standing-orders tools. Bend reads the repo's JSON and org files through jq and awk
# (tools/judges.jq, tools/orders.awk) as tab-separated lines, and does the logic itself.

def sh.out(r: Result<&1, &1, U32 & String, U32 & (String & String)>) -> String:
  match r:
    case Fail{e}:
      ""
    case Done{v}:
      (st, oe) = v
      (o, er) = oe
      o

# Run `sh -c cmd` from the repo root and answer its stdout ("" when it cannot start).
def sh(cmd: String) -> IO(String):
  IO.bind(Result<&1, &1, U32 & String, U32 & (String & String)>, String,
    Process.run("sh", ["-c", cmd], "", 1073741824, 600000), r => IO.pure(String, sh.out(r)))

# Shell single-quote a string.
def q.ch(+h: Char, quote: Bool, rest: String) -> String:
  match quote:
    case True{}:
      "'\\''" ++ rest
    case False{}:
      SCon{h, rest}

def q.go(s: String) -> String:
  match s:
    case SNil{}:
      ""
    case SCon{+h, t}:
      q.ch(h, Char.is_eq(h, '\''), q.go(t))

def q(s: String) -> String:
  "'" ++ q.go(s) ++ "'"

def tab() -> Char:
  Char.from_u32(9)

def fields(line: String) -> List<&2, String>:
  String.split(line, tab())

def nonempty(s: String) -> Bool:
  Bool.not(String.is_empty(s))

def lines(s: String) -> List<&2, String>:
  List.filter(~String, ~nonempty, String.lines(s))

# Field n of a record, "" when missing.
def at(xs: List<&2, String>, n: Nat) -> String:
  match xs n:
    case Nil{} _:
      ""
    case Con{h, t} 0n:
      h
    case Con{h, t} 1n+p:
      at(t, p)

def pick(-A: Data, b: Bool, x: A, y: A) -> A:
  match b:
    case True{}:
      x
    case False{}:
      y

# Lowercase letters and digits; everything else becomes a space.
def clean.ch(+c: Char) -> Char:
  pick(Char, Bool.or(Char.is_alpha(c), Char.is_digit(c)), Char.to_lower(c), ' ')

def clean(s: String) -> String:
  match s:
    case SNil{}:
      SNil{}
    case SCon{h, t}:
      SCon{clean.ch(h), clean(t)}

def words(s: String) -> List<&2, String>:
  List.filter(~String, ~nonempty, String.split(clean(s), ' '))

def num.or0(m: Maybe<&2, U32>) -> U32:
  match m:
    case None{}:
      0
    case Some{n}:
      n

def num(s: String) -> U32:
  num.or0(U32.read(s))

# Days since 1970-01-01 of a YYYY-MM-DD date (Hinnant's days_from_civil; years >= 1 only); 0 for "".
def days.civil(+y: U32, +m: U32, d: U32) -> U32:
  +yy = pick(U32, U32.is_le(m, 2), (y - 1 : U32), y)
  +era = (yy / 400 : U32)
  +yoe = (yy - era * 400 : U32)
  +mp = pick(U32, U32.is_gt(m, 2), (m - 3 : U32), (m + 9 : U32))
  +doy = ((153 * mp + 2) / 5 + d - 1 : U32)
  +doe = (yoe * 365 + yoe / 4 - yoe / 100 + doy : U32)
  (era * 146097 + doe - 719468 : U32)

def days.ok(+p: List<&2, String>, ok: Bool) -> U32:
  match ok:
    case False{}:
      0
    case True{}:
      days.civil(num(at(p, 0n)), num(at(p, 1n)), num(at(p, 2n)))

def days(s: String) -> U32:
  +p = String.split(s, '-')
  days.ok(p, Nat.is_eq(List.length(&2, String, p), 3n))

def t.days() -> {days("2026-11-28") == 20785 : U32}:
  {==}

def t.days_epoch() -> {days("1970-01-01") == 0 : U32}:
  {==}

def t.words() -> {words("O'Neill, Dana  M.") == ["o", "neill", "dana", "m"] : List<&2, String>}:
  {==}

def t.at() -> {at(fields("a\tb\t\tc"), 3n) == "c" : String}:
  {==}

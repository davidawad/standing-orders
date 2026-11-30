# One TSV line per roster entry, for the Bend tools (tools/bend/*.bend). Run with --slurpfile c data/courts.json
# over every courts/<path>/roster.json. Fields (tab-separated, never containing tabs or newlines):
#  1 court  2 court name  3 court path  4 judge id  5 display name  6 position types  7 service  8 status
#  9 chambers url  10 case initials  11 confirmed  12 none_published.checked  13 none_published pages  14 CourtListener url
#  15 unreachable URL  16 unreachable reason  17 unreachable checked
def clean: tostring | gsub("[\t\n\r]"; " ");
def suffix: {"": "", "jr": ", Jr.", "sr": ", Sr.", "2": " II", "3": " III", "4": " IV", "5": " V"}[.] // (" " + .);
.court_id as $a | ($c[0].courts[$a]) as $m | .judges[]
| [ $a, $m.name, $m.path, .id,
    (([.name_first, .name_middle, .name_last] | map(select(. != null and . != "")) | join(" ")) + ((.name_suffix // "") | suffix)),
    ([.positions[]?.position_type] | join(" ")), (.service // ""), (.status // ""),
    (.chambers.url // ""), ((.chambers.case_initials // []) | join(" ")), (.provenance.confirmed // ""),
    (.chambers.none_published.checked // ""), ((.chambers.none_published.pages // []) | join(" ")),
    (if .person_id then "https://www.courtlistener.com/person/\(.person_id)/\(.slug)/" else "" end),
    (.chambers.unreachable.url // ""), (.chambers.unreachable.reason // ""), (.chambers.unreachable.checked // "") ]
| map(clean) | join("\t")

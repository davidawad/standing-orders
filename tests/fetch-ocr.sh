#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

fixture="courts/federal-circuit/trademark-trial-and-appeal-board/orders/.ocr-test-$$"
mock=$(mktemp -d)
cleanup() { rm -rf "$fixture" "$mock"; }
trap cleanup EXIT
mkdir -p "$fixture"
printf '%%PDF-fixture\n' > "$fixture/original.pdf"
cat > "$fixture/order.org" <<'EOF'
#+TITLE: OCR test
:PROPERTIES:
:STATUS: current
:TEXT_TOOL:
:NO_RULES: text unreadable, needs OCR
:END:

* Summary

* Rules

* Verification
EOF

cat > "$mock/pdftotext" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = -v ]; then echo 'pdftotext version 25.03.0'; exit; fi
printf '\f' > "${@: -1}"
EOF
cat > "$mock/pdfinfo" <<'EOF'
#!/usr/bin/env bash
echo 'Pages: 2'
EOF
cat > "$mock/pdftoppm" <<'EOF'
#!/usr/bin/env bash
prefix=${@: -1}
printf 'image' > "$prefix.png"
EOF
cat > "$mock/tesseract" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = --version ]; then echo 'tesseract 5.3.0'; exit; fi
echo 'Scanned order text'
EOF
chmod +x "$mock"/*
PATH="$mock:/usr/bin:/bin" tools/standing-orders extract-text "$fixture" >/dev/null
grep -q '^Scanned order text$' "$fixture/text.txt"
grep -q '^:TEXT_TOOL: tesseract 5.3.0 via pdftoppm$' "$fixture/order.org"
! grep -q '^:NO_RULES:' "$fixture/order.org"

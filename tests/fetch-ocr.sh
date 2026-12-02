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

# the mock pdftotext writes $LAYER as the text layer
cat > "$mock/pdftotext" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = -v ]; then echo 'pdftotext version 25.03.0'; exit; fi
printf '%s\f' "${LAYER:-}" > "${@: -1}"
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
echo 'Scanned order text: counsel shall confer before filing any motion.'
EOF
chmod +x "$mock"/*
cp "$fixture/order.org" "$mock/order.org"
extract() { cp "$mock/order.org" "$fixture/order.org"; LAYER=$1 PATH="$mock:/usr/bin:/bin" tools/standing-orders extract-text "$fixture" >/dev/null; }

# no text layer: OCR, and the needs-OCR placeholder goes
extract ''
grep -q '^Scanned order text: counsel' "$fixture/text.txt"
grep -q '^:TEXT_TOOL: tesseract 5.3.0 via pdftoppm$' "$fixture/order.org"
! grep -q '^:NO_RULES:' "$fixture/order.org"

# only a CM/ECF filing stamp: OCR
extract 'Case 1:05-mc-00011 Document 1 Filed 02/24/05 Page 1 of 2'
grep -q '^Scanned order text: counsel' "$fixture/text.txt"
grep -q '^:TEXT_TOOL: tesseract 5.3.0 via pdftoppm$' "$fixture/order.org"

# a short text order that OCR reads no better: keep the text layer
extract 'ORDER: all motions in this division are referred to the presiding magistrate judge.'
grep -q '^ORDER: all motions' "$fixture/text.txt"
grep -q '^:TEXT_TOOL: pdftotext 25.03.0$' "$fixture/order.org"
grep -q '^:NO_RULES: text unreadable, needs OCR$' "$fixture/order.org"

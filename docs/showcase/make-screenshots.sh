#!/bin/sh
# Regenerates every screenshot in docs/showcase from the repo's own data. Needs vhs.
set -eu
cd "$(dirname "$0")/../.."
vhs docs/showcase/judge.tape
rm -f docs/showcase/judge.gif

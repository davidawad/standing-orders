#!/bin/sh
# Install the standing-orders skill: sh skills/install.sh <skills-dir>   (e.g. ~/.claude/skills)
# Copies skills/standing-orders and records this checkout's path in it, so the agent runs the tool from here.
set -eu
[ $# -eq 1 ] || { echo "Usage: sh skills/install.sh <skills-dir>"; exit 1; }
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
dest="$1/standing-orders"
mkdir -p "$1"
rm -rf "$dest"
cp -R "$here/standing-orders" "$dest"
printf '\n## This install\n\nThe checkout is `%s`: run the commands above from there (`cd %s && tools/standing-orders judge <name>`).\n' "$repo" "$repo" >> "$dest/SKILL.md"
echo "Installed the standing-orders skill to $dest (checkout $repo)"

#!/usr/bin/env bash
# tools/land-batch.sh <branch>...: land each unit commit of batch branches (newbox/<job>) that passes its gate.
# A unit commit is one whose subject starts survey(<court>), refresh(<court>), extract(<id>) or verify(<id>). Each is
# cherry-picked alone onto the current origin/master, gated with tools/standing-orders verify <unit>, and pushed;
# the rest are reported. Prints one line per unit commit: LANDED, ALREADY, FAILED or CONFLICT.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
export GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-David Awad}" GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-davidawad@protonmail.com}"
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
for br in "$@"; do
  git fetch -q origin "$br" 2>/dev/null || { echo "NOBRANCH $br"; continue; }
  tip=$(git rev-parse FETCH_HEAD)
  git fetch -q origin master
  for c in $(git rev-list --reverse "origin/master..$tip"); do
    subj=$(git log -1 --format=%s "$c")
    [[ "$subj" =~ ^(survey|refresh|extract|verify)\(([^\)]+)\) ]] || continue
    kind=${BASH_REMATCH[1]}; id=${BASH_REMATCH[2]}; unit="$kind:$id"
    done=0
    for i in 1 2 3 4 5; do
      git fetch -q origin master && git checkout -q --detach origin/master && git clean -fdq
      if ! git cherry-pick -X theirs "$c" >/dev/null 2>&1; then
        if git diff --cached --quiet && git diff --quiet; then git cherry-pick --skip >/dev/null 2>&1; echo "ALREADY $unit $br"; done=1; break; fi
        git cherry-pick --abort >/dev/null 2>&1; echo "CONFLICT $unit $br"; done=1; break
      fi
      v=$(SO_BASE=origin/master tools/standing-orders verify "$unit" 2>&1 | tail -1)
      case "$v" in "VERIFY OK"*) ;; *) echo "FAILED $unit $br: $v"; done=1; break ;; esac
      git push -q origin HEAD:master 2>/dev/null && { echo "LANDED $unit $(git rev-parse --short HEAD)"; done=1; break; }
      sleep $((RANDOM % 15 + 5))
    done
    [ $done = 1 ] || echo "FAILED $unit $br: push kept losing the race"
  done
done

#!/bin/bash
# Saves completed work to GitHub and checks that the push succeeded.
# Usage: bash tools/git-sync.sh "commit message"
# Steps: run quick checks, stage all changes, commit, push, compare local and
# remote HEAD. Exits non-zero when any step fails (for example, no network or
# an expired GitHub login).
cd "$(dirname "$0")/.." || exit 1
MSG="$1"
if [ -z "$MSG" ]; then
  echo "usage: bash tools/git-sync.sh \"commit message\"" >&2
  exit 1
fi

echo "== quick check"
node tools/quick-check.mjs || { echo "RESULT: FAILED (quick check)"; exit 1; }

echo "== stage and commit"
git add -A
if git diff --cached --quiet; then
  echo "nothing to commit"
else
  git commit -q -m "$MSG" -m "Generated with Freebuff
Co-Authored-By: Freebuff <noreply@freebuff.com>" || { echo "RESULT: FAILED (commit)"; exit 1; }
fi
git log --oneline -1

echo "== push"
if ! git push origin HEAD:main 2>&1; then
  echo "RESULT: FAILED (push did not reach GitHub; the commit is local only)"
  exit 1
fi

echo "== verify remote"
LOCAL=$(git rev-parse HEAD)
REMOTE=$(git ls-remote origin refs/heads/main 2>/dev/null | cut -f1)
if [ -n "$LOCAL" ] && [ "$LOCAL" = "$REMOTE" ]; then
  echo "RESULT: OK (GitHub main = $LOCAL)"
  exit 0
fi
echo "RESULT: FAILED (local=$LOCAL remote=${REMOTE:-unknown})"
exit 1

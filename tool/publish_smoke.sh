#!/bin/bash
# Keeps the newest smoke-test pictures on a branch of their own (ci-smoke-android, ci-smoke-ios).
cd smoke 2>/dev/null || exit 0
git init -q -b "ci-smoke-$1" && git config user.name "github-actions[bot]" && git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git add -A && git commit -qm "Smoke test of $GITHUB_SHA" && git push -qf "https://x-access-token:$2@github.com/$GITHUB_REPOSITORY.git" "ci-smoke-$1"

#!/usr/bin/env bash
set -euo pipefail

read -rp "Commit message: " MESSAGE
read -rp "Version tag (for example v2.3.5): " TAG

if [[ ! "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "ERROR: Tag must look like v2.3.5" >&2
    exit 1
fi

if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    echo "ERROR: Tag $TAG already exists." >&2
    exit 1
fi

BRANCH="$(git rev-parse --abbrev-ref HEAD)"

git add -A

if git diff --cached --quiet; then
    echo "No file changes. Tagging the current commit."
else
    git commit -m "$MESSAGE"
fi

git tag -a "$TAG" -m "$MESSAGE"
git push origin "$BRANCH" "$TAG"

echo "Pushed $TAG from $BRANCH."
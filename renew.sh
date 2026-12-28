#!/usr/bin/env bash
# Apply a patch that deletes files, also when the release has changed some of those files since.
#   ./renew.sh PATCH FOLDER       FOLDER comes from ./source.sh FOLDER --edit
set -euo pipefail

[ $# -eq 2 ] && [ -f "$1" ] && [ -e "$2/.git" ] || { echo "usage: ./renew.sh PATCH FOLDER" >&2; exit 1; }

patch=$(realpath "$1")
cd "$2"
mapfile -t deleted < <(awk '/^diff --git /{file = substr($4, 3)} /^deleted file/{print file}' "$patch")
[ ${#deleted[@]} -gt 0 ] || { echo "error: $1 deletes no files" >&2; exit 1; }
git rm --quiet --force --ignore-unmatch -- "${deleted[@]}"
git apply --index --reject "${deleted[@]/#/--exclude=}" "$patch" 2>&1 |
  grep -vE '^(Skipped|Checking) patch|cleanly\.$' ||
  echo "everything fits; commit it and write the patch again"

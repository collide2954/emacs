#!/usr/bin/env bash
# Write the source of Emacs into a new folder: the untouched release, then each patch of the series.
#   ./source.sh FOLDER            the patched source
#   ./source.sh FOLDER --edit     the same as a Git repository, for work on a new patch
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
[ $# -ge 1 ] && [ $# -le 2 ] && [ "${2:---edit}" = --edit ] || die "usage: ./source.sh FOLDER [--edit]"
[ ! -e "$1" ] || die "$1 exists"

"$here/release.sh"
read -r tag commit <"$here/release"
mkdir -p "$1"
folder=$(cd "$1" && pwd)
git -C "$here" archive "$commit" | tar -x -C "$folder"

while read -r name; do
  patch --directory="$folder" -p1 --forward --silent --fuzz=0 --no-backup-if-mismatch <"$here/patches/$name" ||
    die "$name does not fit $tag"
done <"$here/patches/series"

if [ "${2:-}" = --edit ]; then
  git -C "$folder" init --quiet --initial-branch=edit
  git -C "$folder" add --all --force
  git -C "$folder" commit --quiet --message="$tag with the series"
  git -C "$folder" tag series
fi
echo "$folder: $tag with $(wc -l <"$here/patches/series") patches"

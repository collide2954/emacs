#!/usr/bin/env bash
# Make sure that the tag of the release is here, that it is the commit in the file `release`, and
# that the series lists each patch file once.
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

cd "$(dirname "$0")"
read -r tag commit <release
git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null || git fetch --quiet --depth=1 --no-tags origin "refs/tags/$tag:refs/tags/$tag"
[ "$(git rev-parse "$tag^{commit}")" = "$commit" ] || die "the tag $tag is not the commit $commit"
for folder in patches next; do
  [ ! -d "$folder" ] || diff <(sort "$folder/series") <(cd "$folder" && ls -- *.patch | sort) >&2 ||
    die "$folder/series and the files in $folder differ"
done

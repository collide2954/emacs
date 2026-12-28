#!/usr/bin/env bash
# Run the tests of Emacs in a source folder that build.sh has built: ./windows/test.sh FOLDER
# GNU Emacs itself fails some tests on Windows. The file known-failures has those, and other failures end this with 1.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
cd "$1/test"
HOME=$(mktemp -d)
export HOME
make -k -j"$(nproc)" check >"$1/check.log" 2>&1 || true
grep -E '^(Files examined|Ran [0-9]+ tests)' "$1/check.log" | tail -n 2
failed=$(find . -name '*.log' -exec grep -hE '^   FAILED +[^ ]+$' {} + | awk '{ print $2 }' | sort -u)
# A file without a result crashed or ran out of time.
failed+=$(find . -name '*.log' -exec grep -LE '^Ran [0-9]+ tests' {} + | sed 's/^/\n/; s/$/:no-result/' | sort)
new=$(comm -23 <(sort -u <<<"$failed" | grep .) <(sort -u "$here/known-failures"))
[ -z "$new" ] || { echo "These tests failed:"; echo "$new"; exit 1; }

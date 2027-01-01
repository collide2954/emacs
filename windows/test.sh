#!/usr/bin/env bash
# Run the tests of Emacs in a source folder that build.sh has built: ./windows/test.sh FOLDER
# GNU Emacs itself fails some tests on Windows. The file known-failures has those, and other failures end this with 1.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
cd "$1/test"
HOME=$(mktemp -d)
export HOME
# Some tests wait forever on Windows. Each file gets five minutes, and the log shows the file that runs.
: >"$1/check.log"
tail --pid=$$ -f "$1/check.log" | grep --line-buffered -E '^ +GEN .*\.log$|^make.*Error' &
make -k -j"$(nproc)" check EMACS_TEST_TIMEOUT='-k 10 300' >"$1/check.log" 2>&1 || true
grep -E '^(Files examined|Ran [0-9]+ tests)' "$1/check.log" | tail -n 2
# Print the tests that failed and are not in known-failures, each with its log.
new_failures() {
  {
    find . -name '*.log' -exec grep -aHE '^   FAILED +[^ ]+$' {} + | tr -d '\r' | awk '{ sub(/:$/, "", $1); print $3, $1 }' | sed 's/:$//'
    # A file without a result crashed or ran out of time.
    find . -name '*.log' -exec grep -LE '^Ran [0-9]+ tests' {} + | sed 's/.*/&:no-result &/'
  } | sort -u | while read -r name log; do
    grep -qxF -- "$name" "$here/known-failures" || echo "$name $log"
  done
}

new=$(new_failures)
if [ -n "$new" ]; then
  # Some tests wait only a short time, and fail when the computer is busy. Each file with a new failure runs once more, alone.
  echo "These tests failed, and their files run again:"
  echo "$new"
  for log in $(awk '{ print $2 }' <<<"$new" | sort -u); do
    mv "$log" "$log-first"
    make "$log" EMACS_TEST_TIMEOUT='-k 10 300' >>"$1/check.log" 2>&1 || true
  done
  new=$(new_failures)
fi
[ -z "$new" ] || { echo "These tests failed:"; echo "$new"; exit 1; }

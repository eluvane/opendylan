#!/usr/bin/env bash
set -euo pipefail

if (( $# < 3 )); then
  printf 'Usage: %s DFMC_TESTING REPORT TEST [TEST ...]\n' "${0##*/}" >&2
  exit 2
fi

runner=$1
report=$2
shift 2

run_options=()
for name; do
  run_options+=("--run=$name")
done

"$runner" "${run_options[@]}" --progress=minimal --report=full | tee "$report"

# Testworks includes skipped tests in the full report totals.
passed=$(awk '
  /^[[:space:]]*Test / {
    if (!sub(/: PASSED( .*)?$/, "")) {
      print "Expected a passing DFMC test: " $0 > "/dev/stderr"
      exit 1
    }
    sub(/^[[:space:]]*Test /, "")
    print
  }
' "$report" | LC_ALL=C sort)
expected=$(printf '%s\n' "$@" | LC_ALL=C sort)

if [[ "$passed" != "$expected" ]]; then
  printf 'Expected passing DFMC tests:\n%s\n' "$expected" >&2
  printf 'Actual passing DFMC tests:\n%s\n' "$passed" >&2
  exit 1
fi

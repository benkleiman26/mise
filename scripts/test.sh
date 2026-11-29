#!/usr/bin/env bash
#
# Run the tests and print only what went wrong.
#
#   ./scripts/test.sh                 everything
#   ./scripts/test.sh GroceryList     only GroceryListStoreTests
#   ./scripts/test.sh RecipesStoreTests/testFavouritesAndATagStack
#
# Why this exists: `xcodebuild test` reports a one line Swift error and then
# prints the three thousand character swift-frontend command that produced it,
# twice, so the error scrolls off the top. The last round trip was spent
# finding "argument 'tags' must precede argument 'favourite'" inside that dump.
#
# The other half of why: `update.sh` only pulls, and Cmd+R in Xcode builds the
# app target. Neither compiles MiseTests, so a test file that does not build
# stays broken and silent. It did, for two commits. This is the command that
# notices.

set -uo pipefail
cd "$(dirname "$0")/.."

SCHEME=Mise
# Overridable, because the installed simulators change with every Xcode.
DEST=${MISE_TEST_DEST:-platform=iOS Simulator,name=iPhone 17e}
LOG=$(mktemp "${TMPDIR:-/tmp}/mise-test-XXXXXX.log")

say() { printf "\n\033[1m%s\033[0m\n" "$*"; }

ARGS=(test -scheme "$SCHEME" -destination "$DEST")
if [ "$#" -gt 0 ]; then
  # xcodebuild wants Target/Class, with no substring matching, so a bare name
  # is resolved against the files on disk: "GroceryList" finds
  # GroceryListStoreTests. Anything that does not resolve is passed through,
  # which is how a single method is named: ClassTests/testSomething.
  CLASS=""
  for candidate in "$1" "${1}Tests" "${1}StoreTests"; do
    if [ -f "MiseTests/${candidate}.swift" ]; then
      CLASS="$candidate"
      break
    fi
  done
  if [ -n "$CLASS" ]; then
    ARGS+=("-only-testing:MiseTests/$CLASS")
    say "Running $CLASS"
  else
    ARGS+=("-only-testing:MiseTests/$1")
    say "Running MiseTests/$1"
  fi
else
  say "Running all tests"
fi

xcodebuild "${ARGS[@]}" > "$LOG" 2>&1
STATUS=$?

# Compile errors and warnings, as "file:line:col: error: message". The -F is
# what keeps the frontend command dump out: those lines contain the same words
# but not in this shape.
PROBLEMS=$(grep -E '^/[^ ]+\.swift:[0-9]+:[0-9]+: (error|warning|note): ' "$LOG" | sort -u)
if [ -n "$PROBLEMS" ]; then
  say "Compiler"
  # Paths relative to the repo, so they are short enough to read.
  printf "%s\n" "$PROBLEMS" | sed "s|^$PWD/||"
fi

FAILURES=$(grep -E "^Test Case '.*' failed|^/[^ ]+\.swift:[0-9]+: error: " "$LOG" | sort -u)
if [ -n "$FAILURES" ]; then
  say "Failing tests"
  printf "%s\n" "$FAILURES" | sed "s|^$PWD/||"
fi

SUMMARY=$(grep -E '^(Test Suite .* (passed|failed)|\s*Executed [0-9]+ test)' "$LOG" | tail -4)
if [ -n "$SUMMARY" ]; then
  say "Summary"
  printf "%s\n" "$SUMMARY"
fi

if [ "$STATUS" -eq 0 ]; then
  say "Tests passed"
  rm -f "$LOG"
  exit 0
fi

# Nothing matched the filters, which means it failed somewhere this script does
# not know how to summarise. Show the tail rather than claim it passed.
if [ -z "$PROBLEMS$FAILURES" ]; then
  say "It failed and nothing matched the usual shapes. The last of the log:"
  tail -30 "$LOG"
fi

say "Full log: $LOG"
exit "$STATUS"

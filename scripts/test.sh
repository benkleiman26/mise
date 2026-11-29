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
# twice, so the error scrolls off the top. A round trip was spent finding
# "argument 'tags' must precede argument 'favourite'" inside that dump.
#
# The other half of why: `update.sh` only pulls, and Cmd+R in Xcode builds the
# app target. Neither compiles MiseTests, so a test file that does not build
# stays broken and silent. One did, for two commits. `release.sh` does run the
# tests, before it raises the build number, but that is a release day and this
# is every day.

set -uo pipefail
cd "$(dirname "$0")/.."

SCHEME=Mise
# Overridable, because the installed simulators change with every Xcode.
DEST=${MISE_TEST_DEST:-platform=iOS Simulator,name=iPhone 17e}

say() { printf "\n\033[1m%s\033[0m\n" "$*"; }

# The Xs go at the END of the template. BSD mktemp, which is what macOS has,
# refuses a suffix after them: it fails with "mkstemp failed ... File exists",
# which says nothing about the real problem, and then every command below runs
# against an empty path and prints its own confusing error.
LOG=$(mktemp "${TMPDIR:-/tmp}/mise-test-XXXXXX") || LOG=""
if [ -z "$LOG" ] || [ ! -f "$LOG" ]; then
  echo "Could not make a log file to write to. Giving up rather than guessing." >&2
  exit 1
fi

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

"${XCODEBUILD:-xcodebuild}" "${ARGS[@]}" > "$LOG" 2>&1
STATUS=$?

FOUND=no

# xcodebuild's own summary block, which is the clearest thing in the whole log
# and is printed after the dump that buries it. Tab indented lines following
# "Testing failed:", up to the first blank line.
BLOCK=$(awk '/^Testing failed:/{on=1; next} on && NF==0{exit} on{print}' "$LOG")
if [ -n "$BLOCK" ]; then
  say "Testing failed"
  printf "%s\n" "$BLOCK" | sed 's/^[[:space:]]*/  /'
  FOUND=yes
fi

# Compile problems, as "file:line:col: error: message". Anchoring on that shape
# is what keeps the frontend command dump out: it names the same files but
# never in this form.
PROBLEMS=$(grep -E '^[[:space:]]*/[^ ]+\.(swift|h|m):[0-9]+:[0-9]+: (error|warning): ' "$LOG" | sort -u)
if [ -n "$PROBLEMS" ]; then
  say "Compiler"
  # Relative to the repo, so the lines are short enough to read.
  printf "%s\n" "$PROBLEMS" | sed "s|$PWD/||g; s|^[[:space:]]*|  |"
  FOUND=yes
fi

# A failed assertion, and the test it was in.
FAILURES=$(grep -E "Test Case '.*' failed|^[[:space:]]*/[^ ]+\.swift:[0-9]+: error: " "$LOG" | sort -u)
if [ -n "$FAILURES" ]; then
  say "Failing tests"
  printf "%s\n" "$FAILURES" | sed "s|$PWD/||g; s|^[[:space:]]*|  |"
  FOUND=yes
fi

COUNTS=$(grep -E 'Executed [0-9]+ test' "$LOG" | tail -2)
if [ -n "$COUNTS" ]; then
  say "Counted"
  printf "%s\n" "$COUNTS" | sed 's/^[[:space:]]*/  /'
fi

if [ "$STATUS" -eq 0 ]; then
  say "Tests passed"
  rm -f "$LOG"
  exit 0
fi

# Nothing matched, which means it failed in a way this script does not know how
# to summarise. Show the tail rather than claim there was nothing to say.
if [ "$FOUND" = no ]; then
  say "It failed and nothing matched the usual shapes. The last of the log:"
  tail -30 "$LOG"
fi

say "Full log: $LOG"
exit "$STATUS"

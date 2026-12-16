#!/usr/bin/env bash
# Spec Kit thinking-gate tests. One runner, no Gradle, no MetaTrader, no network.
# Bash 3.2 compatible; Python (if any) is `python3 -I`, standard library only.
#
#   bash .specify/tests/run.sh             run every test, print the summary, exit 1 on any failure
#   bash .specify/tests/run.sh --dry-run   print the gate's verdict for every real specs/ folder
#
# Every requirement is tested two-sided: a seeded failing fixture the check must catch, and a clean
# control it must accept. A check that has only one side would be reported INCOMPLETE, so each test
# below names both sides.
set -u

TESTS_DIR="$(CDPATH="" cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(CDPATH="" cd -- "$TESTS_DIR/../.." && pwd)"
GATE_SRC="$REPO/.specify/scripts/bash/thinking-gate.sh"

if [ "${1:-}" = "--dry-run" ]; then
    # Real specs/ folders, real skills roots replaced by a stub so the table is about the specs only.
    stub="$(mktemp -d "${TMPDIR:-/tmp}/tgate-stub.XXXXXX")"
    for s in invert latticework; do
        mkdir -p "$stub/$s"
        printf -- '---\nname: %s\n---\nstub\n' "$s" > "$stub/$s/SKILL.md"
    done
    printf '%-34s %-6s %s\n' "folder" "stage" "gate"
    for d in "$REPO"/specs/[0-9][0-9][0-9]-*; do
        [ -d "$d" ] || continue
        for st in plan tasks; do
            out="$(THINKING_GATE_SKILL_ROOTS="$stub" bash "$GATE_SRC" "$st" "$d" 2>&1)"; rc=$?
            if [ "$rc" -eq 0 ]; then res="PASS"; else res="REFUSED: $(printf '%s' "$out" | sed -n '2p' | sed 's/^ *- //')"; fi
            printf '%-34s %-6s %s\n' "$(basename "$d")" "$st" "$res"
        done
    done
    rm -rf "$stub"
    exit 0
fi

RESULTS="$(mktemp "${TMPDIR:-/tmp}/tgate-results.XXXXXX")"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/tgate-work.XXXXXX")"
trap 'rm -rf "$RESULTS" "$WORK"' EXIT
SECTION="-"

# shellcheck source=lib.sh
. "$TESTS_DIR/lib.sh"
. "$TESTS_DIR/test-gate.sh"
. "$TESTS_DIR/test-skills.sh"
. "$TESTS_DIR/test-docs.sh"

echo
echo "== Summary =="
awk -F'|' '
  { n[$1]++; if ($2=="PASS") p[$1]++; else f[$1]++; tot++; if ($2=="PASS") tp++; else tf++ }
  END {
    for (s in n) printf "%-10s %3d tests, %3d passed, %3d failed\n", s, n[s], p[s]+0, f[s]+0 | "sort"
    close("sort")
    printf "TOTAL      %3d tests, %3d passed, %3d failed\n", tot, tp+0, tf+0
  }' "$RESULTS"
if grep -q '|FAIL|' "$RESULTS"; then
    echo "RESULT: FAIL (test execution only)"
    exit 1
fi
echo "RESULT: PASS (test execution only: gate logic, skill text and docs; the UserPromptExpansion hook still needs the owner's live confirmation)"
exit 0

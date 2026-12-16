# Documentation and registration tests (R3 prompt, R5 step list). Sourced by run.sh.

# --- R3: the after_specify prompt must require the Verdict line --------------------------------
verdict_prompt_ok() { # verdict_prompt_ok <extensions.yml>
    [ -f "$1" ] && grep -E '^[[:space:]]*prompt:.*premortem\.md.*\*\*Verdict:' "$1" >/dev/null 2>&1
}
section R3 "after_specify prompt requires the Verdict line (D3)"
verdict_prompt_ok "$REPO/.specify/extensions.yml"; rc=$?
expect_rc "extensions.yml after_specify prompt names the **Verdict:** line" 0 "$rc"
mkdir -p "$WORK/docfix"
sed 's/ The file MUST contain a line of the form \*\*Verdict:[^"]*//' "$REPO/.specify/extensions.yml" > "$WORK/docfix/ext-old.yml"
verdict_prompt_ok "$WORK/docfix/ext-old.yml"; rc=$?
expect_rc "seeded: the original prompt (no Verdict requirement) is caught" 1 "$rc"

# --- R5: workflow.yml steps vs the CLAUDE.md line ----------------------------------------------
wf_steps() { sed -n 's/^  - id: *\([A-Za-z0-9_-]*\).*$/\1/p' "$1" | tr '\n' ' '; }
md_steps() { python3 -I -c '
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"exactly these steps[^:\n]*\):\s*(.*?)\.(?:\s|$)", t)
if not m:
    sys.exit(1)
print(" ".join(re.findall(r"`([^`]+)`", m.group(1))) + " ")
' "$1"; }
steps_match() { # steps_match <workflow.yml> <CLAUDE.md>
    a="$(wf_steps "$1")"; b="$(md_steps "$2")" || return 1
    [ -n "$a" ] && [ "$a" = "$b" ]
}
section R5 "CLAUDE.md names exactly the steps workflow.yml runs (D10)"
WF="$REPO/.specify/workflows/speckit/workflow.yml"
steps_match "$WF" "$REPO/CLAUDE.md"; rc=$?
expect_rc "control: CLAUDE.md step list equals workflow.yml step ids" 0 "$rc" "wf=[$(wf_steps "$WF")] md=[$(md_steps "$REPO/CLAUDE.md")]"
sed 's/`review-plan`, //' "$REPO/CLAUDE.md" > "$WORK/docfix/CLAUDE-missing.md"
steps_match "$WF" "$WORK/docfix/CLAUDE-missing.md"; rc=$?
expect_rc "seeded: CLAUDE.md missing a step is caught" 1 "$rc"
sed 's/`tasks`, `implement`/`tasks`, `clarify`, `implement`/' "$REPO/CLAUDE.md" > "$WORK/docfix/CLAUDE-extra.md"
steps_match "$WF" "$WORK/docfix/CLAUDE-extra.md"; rc=$?
expect_rc "seeded: CLAUDE.md listing a step the workflow lacks is caught" 1 "$rc"
awk '{ print } /^  - id: tasks$/ { print "  - id: analyze" }' "$WF" > "$WORK/docfix/wf-extra.yml"
steps_match "$WORK/docfix/wf-extra.yml" "$REPO/CLAUDE.md"; rc=$?
expect_rc "seeded: workflow.yml gaining a step CLAUDE.md lacks is caught" 1 "$rc"
hand=0
for w in '`/speckit-clarify` (optional)' '`/speckit-analyze` (optional)' '`/speckit-converge` are not workflow steps' 'typed by hand'; do
    grep -qF -- "$w" "$REPO/CLAUDE.md" || hand=1
done
expect_rc "CLAUDE.md says clarify, analyze and converge are typed by hand" 0 "$hand"
sed 's/typed by hand/run by the workflow/' "$REPO/CLAUDE.md" > "$WORK/docfix/CLAUDE-hand.md"
hand=0; grep -qF -- 'typed by hand' "$WORK/docfix/CLAUDE-hand.md" || hand=1
expect_rc "seeded: CLAUDE.md without the typed-by-hand statement is caught" 1 "$hand"

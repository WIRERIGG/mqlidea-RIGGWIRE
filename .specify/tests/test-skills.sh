# Skill-text tests (R1 rule text in all nine skills, R9 both layers). Sourced by run.sh.

SKILLS_DIR="$REPO/.claude/skills"
ALL_SKILLS="analyze checklist clarify constitution converge implement plan specify tasks"

# --- checks (each returns 0 when the file is acceptable) ---------------------------------------
# R1: a skill must carry the fail-closed rule for BOTH the before-hook and the after-hook paths,
# the mandatory-condition rule, and no fail-open sentence on the parse-failure line.
failclosed_ok() {
    f="$1"
    [ -f "$f" ] || return 1
    # fail-open phrasings (the original Spec Kit text, and any parse-failure line that lacks the rule)
    grep -qi 'continue normally' "$f" && return 1
    if grep -i 'could not be read' "$f" | grep -vq 'FAIL-CLOSED RULE (thinking gate)'; then return 1; fi
    grep -q 'FAIL-CLOSED RULE (thinking gate).*STOP before doing any of this skill' "$f" || return 1
    grep -q 'FAIL-CLOSED RULE (thinking gate).*FAIL: <output file> was not written' "$f" || return 1
    grep -q 'mandatory hook with a non-empty `condition` is never skipped' "$f" || return 1
    return 0
}
# R9: the gate call in plan and tasks (second layer).
gatecall_ok() { # gatecall_ok <file> <stage>
    [ -f "$1" ] && grep -q "bash .specify/scripts/bash/thinking-gate.sh $2 " "$1"
}
# R9: the hook layer in settings.json.
settings_layer_ok() { # settings_layer_ok <file>
    [ -f "$1" ] || return 1
    python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
e = d["hooks"]["UserPromptExpansion"]
ok = any(x.get("matcher") == "speckit-plan|speckit-tasks" and
         any("thinking-gate.sh" in h.get("command", "") for h in x.get("hooks", [])) for x in e)
sys.exit(0 if ok else 1)
' "$1" 2>/dev/null
}

# --- R1 ----------------------------------------------------------------------------------------
section R1 "fail-closed rule text in all nine skills"
for s in $ALL_SKILLS; do
    failclosed_ok "$SKILLS_DIR/speckit-$s/SKILL.md"; rc=$?
    expect_rc "speckit-$s carries the fail-closed rule, no fail-open text" 0 "$rc"
done
# Seeded failures built from a clean skill.
SRC="$SKILLS_DIR/speckit-plan/SKILL.md"
mkdir -p "$WORK/skillfix"
grep -v 'FAIL-CLOSED RULE (thinking gate)' "$SRC" > "$WORK/skillfix/rule-removed.md"
failclosed_ok "$WORK/skillfix/rule-removed.md"; rc=$?
expect_rc "seeded: skill with the rule lines removed is caught" 1 "$rc"
# The original Spec Kit fail-open sentence put back in place of the rule.
sed 's/^- \*\*FAIL-CLOSED RULE (thinking gate):\*\*.*STOP before doing any of this skill.*$/- If the YAML cannot be parsed or is invalid, do not skip silently: tell the user that `.specify\/extensions.yml` could not be read, then continue normally/' "$SRC" > "$WORK/skillfix/original-failopen.md"
failclosed_ok "$WORK/skillfix/original-failopen.md"; rc=$?
expect_rc "seeded: original 'continue normally' text is caught" 1 "$rc"
# A reworded fail-open (no 'continue normally' phrase) must also be caught: the rule text is required.
sed 's/^- \*\*FAIL-CLOSED RULE (thinking gate):\*\*.*$/- If the YAML cannot be parsed, tell the user that `.specify\/extensions.yml` could not be read and proceed with the work/' "$SRC" > "$WORK/skillfix/reworded-failopen.md"
failclosed_ok "$WORK/skillfix/reworded-failopen.md"; rc=$?
expect_rc "seeded: reworded fail-open (no stock phrase) is caught" 1 "$rc"
sed 's/never skipped, apply the FAIL-CLOSED RULE above//' "$SRC" > "$WORK/skillfix/cond-removed.md"
failclosed_ok "$WORK/skillfix/cond-removed.md"; rc=$?
expect_rc "seeded: mandatory-condition rule removed is caught" 1 "$rc"
# Count of skills present: an upgrade that adds a tenth skill without the rule is caught by the glob.
n=0; for d in "$SKILLS_DIR"/speckit-*/SKILL.md; do n=$((n + 1)); done
for d in "$SKILLS_DIR"/speckit-*/SKILL.md; do
    failclosed_ok "$d" || { bad "every speckit-* skill on disk carries the rule: $d"; }
done
expect_rc "the nine known skills are exactly the speckit-* skills on disk" 9 "$n"

# --- R9 ----------------------------------------------------------------------------------------
section R9 "gate calls survive a Spec Kit upgrade: both layers present"
gatecall_ok "$SKILLS_DIR/speckit-plan/SKILL.md" plan; rc=$?
expect_rc "speckit-plan calls the gate (plan)" 0 "$rc"
gatecall_ok "$SKILLS_DIR/speckit-tasks/SKILL.md" tasks; rc=$?
expect_rc "speckit-tasks calls the gate (tasks)" 0 "$rc"
settings_layer_ok "$REPO/.claude/settings.json"; rc=$?
expect_rc "settings.json hook layer present" 0 "$rc"
grep -v 'thinking-gate.sh plan' "$SKILLS_DIR/speckit-plan/SKILL.md" > "$WORK/skillfix/plan-nogate.md"
gatecall_ok "$WORK/skillfix/plan-nogate.md" plan; rc=$?
expect_rc "seeded: plan skill with the gate call dropped is caught" 1 "$rc"
sed 's/thinking-gate.sh tasks/some-other-script.sh tasks/' "$SKILLS_DIR/speckit-tasks/SKILL.md" > "$WORK/skillfix/tasks-nogate.md"
gatecall_ok "$WORK/skillfix/tasks-nogate.md" tasks; rc=$?
expect_rc "seeded: tasks skill calling a different script is caught" 1 "$rc"
gatecall_ok "$SKILLS_DIR/speckit-plan/SKILL.md" tasks; rc=$?
expect_rc "seeded: the plan skill does not satisfy the tasks stage" 1 "$rc"
printf '{"hooks":{}}' > "$WORK/skillfix/settings-nohook.json"
settings_layer_ok "$WORK/skillfix/settings-nohook.json"; rc=$?
expect_rc "seeded: settings.json without the hook is caught" 1 "$rc"
printf '{"hooks":{"UserPromptExpansion":[{"matcher":"speckit-plan|speckit-tasks","hooks":[{"type":"command","command":"echo hi"}]}]}}' > "$WORK/skillfix/settings-wrongcmd.json"
settings_layer_ok "$WORK/skillfix/settings-wrongcmd.json"; rc=$?
expect_rc "seeded: settings.json hook that does not run the gate is caught" 1 "$rc"
settings_layer_ok "$WORK/skillfix/missing.json"; rc=$?
expect_rc "seeded: settings.json missing is caught" 1 "$rc"

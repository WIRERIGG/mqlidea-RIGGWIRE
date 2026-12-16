# Gate behaviour tests (R1, R2, R3, R4 and the hook entry point). Sourced by run.sh.

# ---------------------------------------------------------------- R3: evidence and verdict grammar
section R3 "premortem and lattice evidence, verdict grammar (D3, D13)"

mkrepo
gate plan specs/f
expect_rc "plan refused: premortem.md and spec.md missing" 2 "$RC"
expect_in "refusal names the missing premortem" "premortem.md is missing" "$OUT"

mkplanready "GO."
gate plan specs/f
expect_rc "control: plan passes with premortem.md verdict GO" 0 "$RC" "$OUT"

# verdict_case <label> <verdict text in the bold span> <want rc>
verdict_case() {
    mkrepo
    mkplanready "$2"
    gate plan specs/f
    expect_rc "verdict '$1'" "$3" "$RC" "$OUT"
}
# The three real verdict lines (specs/001, 002, 003 premortem.md) must pass.
verdict_case "SHRINK, then go. (real 001)" "SHRINK, then go." 0
verdict_case "GO. (real 002)" "GO." 0
verdict_case "GO, narrow. (real 003)" "GO, narrow." 0
verdict_case "go. (case-insensitive)" "go." 0
# Seeded failures.
verdict_case "SHRINK. alone refuses" "SHRINK." 2
verdict_case "DIRECT PATH refuses" "DIRECT PATH." 2
verdict_case "DROP refuses" "DROP." 2
verdict_case "DROP, then go. refuses (D13)" "DROP, then go." 2
verdict_case "DIRECT PATH, then go. refuses (D13)" "DIRECT PATH, then go." 2
verdict_case "GOING is not GO" "GOING." 2
verdict_case "unknown word refuses" "MAYBE." 2

# No verdict line at all, and verdict outside the bold grammar.
mkrepo; mkplanready "GO."
wfile "$T/specs/f/premortem.md" '# pre-mortem\n\nVerdict: GO\n**Verdict:** GO but not in the grammar\n'
touch -t 202601020000 "$T/specs/f/premortem.md"
gate plan specs/f
expect_rc "no line in the grammar refuses" 2 "$RC"
# First matching line wins: a DROP line before a GO line refuses; a non-grammar line before GO is skipped.
mkrepo; mkplanready "GO."
wfile "$T/specs/f/premortem.md" '# p\n**Verdict: DROP.** first\n**Verdict: GO.** second\n'
touch -t 202601020000 "$T/specs/f/premortem.md"
gate plan specs/f
expect_rc "first grammar line wins (DROP before GO refuses)" 2 "$RC"
wfile "$T/specs/f/premortem.md" '# p\n**Verdict: maybe later**\n**Verdict: GO.** second\n'
touch -t 202601020000 "$T/specs/f/premortem.md"
gate plan specs/f
expect_rc "non-grammar line is skipped, next grammar line (GO) passes" 0 "$RC" "$OUT"

# tasks stage
mkrepo
gate tasks specs/f
expect_rc "tasks refused: plan.md and lattice.md missing" 2 "$RC"
wfile "$T/specs/f/plan.md" '# plan\n'
gate tasks specs/f
expect_in "tasks refused: lattice.md missing named" "lattice.md is missing" "$OUT"
mkrepo; mktasksready
gate tasks specs/f
expect_rc "control: tasks passes with plan.md and lattice.md" 0 "$RC" "$OUT"
mkrepo; wfile "$T/specs/f/lattice.md" '# lattice\n'
gate tasks specs/f
expect_in "tasks refused: lattice.md without plan.md names plan.md" "plan.md is missing" "$OUT"

# missing feature dir, unknown stage, no feature at all
mkrepo
gate plan specs/nonexistent
expect_rc "missing feature dir refuses" 2 "$RC"
gate bogus specs/f
expect_rc "unknown stage refuses" 2 "$RC"
gate plan
expect_rc "no feature resolvable refuses" 2 "$RC"
wfile "$T/.specify/feature.json" '{"feature_directory": "specs/f"}\n'
mkplanready "GO."
gate plan
expect_rc "control: feature resolved from .specify/feature.json passes" 0 "$RC" "$OUT"


# V1: feature resolution follows common.sh; SPECIFY_FEATURE is a label that may not redirect the gate.
mkrepo
mkdir -p "$T/specs/001-old" "$T/specs/005-new"
wfile "$T/specs/001-old/spec.md" '# spec\n'
wfile "$T/specs/001-old/premortem.md" '# p\n**Verdict: GO.**\n'
wfile "$T/specs/005-new/spec.md" '# spec\n'
touch -t 202601020000 "$T/specs/001-old/spec.md" "$T/specs/001-old/premortem.md" "$T/specs/005-new/spec.md"
wfile "$T/.specify/feature.json" '{"feature_directory": "specs/005-new"}\n'
OUT="$(SPECIFY_FEATURE=001-old THINKING_GATE_SKILL_ROOTS="$SK" bash "$T/.specify/scripts/bash/thinking-gate.sh" plan 2>&1)"; RC=$?
expect_rc "V1 seeded (CLI): feature.json -> 005-new without premortem, SPECIFY_FEATURE=001-old refuses" 2 "$RC"
expect_in "V1 refusal names the mismatch" "SPECIFY_FEATURE=001-old names" "$OUT"
OUT="$(printf '%s' '{"command_name":"speckit-plan"}' | SPECIFY_FEATURE=001-old THINKING_GATE_SKILL_ROOTS="$SK" bash "$T/.specify/scripts/bash/thinking-gate.sh" --hook 2>&1)"; RC=$?
expect_rc "V1 seeded (hook): same scenario refuses" 2 "$RC"
expect_in "V1 hook refusal names the mismatch" "SPECIFY_FEATURE=001-old names" "$OUT"
OUT="$(THINKING_GATE_SKILL_ROOTS="$SK" bash "$T/.specify/scripts/bash/thinking-gate.sh" plan 2>&1)"; RC=$?
expect_rc "V1 seeded: no label, feature.json -> 005-new (no premortem) refuses" 2 "$RC"
OUT="$(SPECIFY_FEATURE=005-new THINKING_GATE_SKILL_ROOTS="$SK" bash "$T/.specify/scripts/bash/thinking-gate.sh" plan 2>&1)"; RC=$?
expect_rc "V1 control: label agrees with feature.json, still refuses for the missing premortem (not the label)" 2 "$RC"
expect_in "V1 control reason is the premortem" "premortem.md is missing" "$OUT"
wfile "$T/.specify/feature.json" '{"feature_directory": "specs/001-old"}\n'
OUT="$(SPECIFY_FEATURE=001-old THINKING_GATE_SKILL_ROOTS="$SK" bash "$T/.specify/scripts/bash/thinking-gate.sh" plan 2>&1)"; RC=$?
expect_rc "V1 control: label agrees with a feature that has its premortem passes" 0 "$RC" "$OUT"
OUT="$(printf '%s' '{"command_name":"speckit-plan"}' | SPECIFY_FEATURE=001-old THINKING_GATE_SKILL_ROOTS="$SK" bash "$T/.specify/scripts/bash/thinking-gate.sh" --hook 2>&1)"; RC=$?
expect_rc "V1 control (hook): agreeing label passes" 0 "$RC" "$OUT"

# ---------------------------------------------------------------- R3 freshness (D4)
section R3F "freshness by git commit time, mtime when uncommitted (D4)"

# mtime path (untracked files): premortem older than spec refuses, equal and newer pass.
mkrepo; mkplanready "GO."
touch -t 202601030000 "$T/specs/f/spec.md"
gate plan specs/f
expect_rc "mtime: premortem older than spec refuses" 2 "$RC"
expect_in "stale refusal says older" "older than" "$OUT"
touch -t 202601030000 "$T/specs/f/premortem.md"
gate plan specs/f
expect_rc "mtime control: equal times pass" 0 "$RC" "$OUT"
touch -t 202601040000 "$T/specs/f/premortem.md"
gate plan specs/f
expect_rc "mtime control: premortem newer passes" 0 "$RC" "$OUT"

mkrepo; mktasksready
touch -t 202601030000 "$T/specs/f/plan.md"
gate tasks specs/f
expect_rc "mtime: lattice older than plan refuses (stale lattice)" 2 "$RC"
touch -t 202601030000 "$T/specs/f/lattice.md"
gate tasks specs/f
expect_rc "mtime control: equal plan and lattice pass" 0 "$RC" "$OUT"

# git path: commit times decide, mtime is ignored for committed clean files.
gitc() { # gitc <epoch> <message> : commit everything staged at a fixed time
    ( cd "$T" && git add -A . >/dev/null 2>&1 && \
      GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t \
      GIT_AUTHOR_DATE="$1 +0000" GIT_COMMITTER_DATE="$1 +0000" git commit -q -m "$2" >/dev/null 2>&1 )
}
mkrepo
wfile "$T/specs/f/premortem.md" '# p\n**Verdict: GO.**\n'
gitc 1700000000 premortem
wfile "$T/specs/f/spec.md" '# spec\n'
gitc 1700001000 spec
# Give the files checkout-style mtimes in the "wrong" order: premortem mtime NEWER than spec mtime.
touch -t 202601010000 "$T/specs/f/spec.md"; touch -t 202601050000 "$T/specs/f/premortem.md"
gate plan specs/f
expect_rc "git: premortem committed before spec refuses even though its mtime is newer" 2 "$RC"
expect_in "git refusal reports commit basis" "(commit)" "$OUT"

mkrepo
wfile "$T/specs/f/spec.md" '# spec\n'
gitc 1700000000 spec
wfile "$T/specs/f/premortem.md" '# p\n**Verdict: GO.**\n'
gitc 1700001000 premortem
touch -t 202601050000 "$T/specs/f/spec.md"; touch -t 202601010000 "$T/specs/f/premortem.md"
gate plan specs/f
expect_rc "git control: premortem committed after spec passes even though its mtime is older" 0 "$RC" "$OUT"

# Same commit (a fresh clone or checkout): equal commit times pass whatever the mtimes say.
mkrepo
wfile "$T/specs/f/spec.md" '# spec\n'
wfile "$T/specs/f/premortem.md" '# p\n**Verdict: GO.**\n'
gitc 1700000000 both
touch -t 202601050000 "$T/specs/f/spec.md"; touch -t 202601010000 "$T/specs/f/premortem.md"
gate plan specs/f
expect_rc "git control: same commit, equal commit times pass" 0 "$RC" "$OUT"
# Dirty spec (edited after the commit): uncommitted means mtime, so the premortem is stale.
wfile "$T/specs/f/spec.md" '# spec edited\n'
touch -t 202601060000 "$T/specs/f/spec.md"; touch -t 202601010000 "$T/specs/f/premortem.md"
gate plan specs/f
expect_rc "git: spec edited after the premortem commit (dirty, mtime) refuses" 2 "$RC"

# lattice vs plan by commit time
mkrepo
wfile "$T/specs/f/lattice.md" '# l\n'
gitc 1700000000 lattice
wfile "$T/specs/f/plan.md" '# plan\n'
gitc 1700001000 plan
gate tasks specs/f
expect_rc "git: lattice committed before plan refuses" 2 "$RC"
wfile "$T/specs/f/lattice.md" '# l2\n'
gitc 1700002000 lattice2
gate tasks specs/f
expect_rc "git control: lattice recommitted after plan passes" 0 "$RC" "$OUT"

# ---------------------------------------------------------------- R1, R2: extensions.yml
section R1R2 "fixed extensions.yml shape, mandatory hook with a condition"

mkrepo; mkplanready "GO."
gate plan specs/f
expect_rc "control: the real extensions.yml parses and passes" 0 "$RC" "$OUT"

rm -f "$T/.specify/extensions.yml"
gate plan specs/f
expect_rc "extensions.yml missing refuses" 2 "$RC"

badyml() { # badyml <label> <content>
    mkrepo; mkplanready "GO."
    wfile "$T/.specify/extensions.yml" "$2"
    gate plan specs/f
    expect_rc "$1" 2 "$RC"
    expect_in "$1: reason names the file" "extensions.yml" "$OUT"
}
HEAD='hooks:\n  after_specify:\n    - extension: x\n      command: invert\n      enabled: true\n      optional: false\n'
badyml "garbage line refuses" 'hooks:\n  after_specify:\n    this is not yaml: [\n'
badyml "unknown top-level key refuses" "${HEAD}other: 1\n"
badyml "flow-style hooks refuses" 'hooks: {after_specify: []}\n'
badyml "unknown hook key refuses" "${HEAD}      surprise: yes\n"
badyml "tab indentation refuses" 'hooks:\n\tafter_specify:\n'
badyml "unquoted free text value refuses" "${HEAD}      prompt: free text with spaces\n"
badyml "missing required key refuses" 'hooks:\n  after_specify:\n    - extension: x\n      command: invert\n'
badyml "non-boolean optional refuses" 'hooks:\n  after_specify:\n    - extension: x\n      command: invert\n      enabled: true\n      optional: maybe\n'

# mandatory hook with a condition refuses; control: the same hook optional, or without the condition
mkrepo; mkplanready "GO."
wfile "$T/.specify/extensions.yml" "${HEAD}      condition: \"always\"\n"
gate plan specs/f
expect_rc "mandatory hook with a condition refuses" 2 "$RC"
expect_in "refusal says condition" "condition" "$OUT"
mkrepo; mkplanready "GO."
wfile "$T/.specify/extensions.yml" 'hooks:\n  after_specify:\n    - extension: x\n      command: invert\n      enabled: true\n      optional: true\n      condition: "always"\n'
gate plan specs/f
expect_rc "control: an OPTIONAL hook may carry a condition" 0 "$RC" "$OUT"
mkrepo; mkplanready "GO."
wfile "$T/.specify/extensions.yml" "${HEAD}      condition: \"\"\n"
gate plan specs/f
expect_rc "control: mandatory hook with an empty condition passes" 0 "$RC" "$OUT"

# mandatory hook whose command is not an installed skill
mkrepo; mkplanready "GO."
wfile "$T/.specify/extensions.yml" 'hooks:\n  after_specify:\n    - extension: x\n      command: nonesuch\n      enabled: true\n      optional: false\n'
gate plan specs/f
expect_rc "mandatory hook command not available refuses" 2 "$RC"
expect_in "refusal names the missing command" "nonesuch" "$OUT"
mkrepo; mkplanready "GO."
wfile "$T/.specify/extensions.yml" 'hooks:\n  after_specify:\n    - extension: x\n      command: nonesuch\n      enabled: true\n      optional: true\n'
gate plan specs/f
expect_rc "control: an optional hook with a missing command passes" 0 "$RC" "$OUT"
mkrepo; mkplanready "GO."
wfile "$T/.specify/extensions.yml" 'hooks:\n  after_specify:\n    - extension: x\n      command: nonesuch\n      enabled: false\n      optional: false\n'
gate plan specs/f
expect_rc "control: a disabled mandatory hook with a missing command passes" 0 "$RC" "$OUT"

# ---------------------------------------------------------------- R4: skills preflight
section R4 "thinking skills installed: flat, nested, prefixed, absent, path list (D6)"

mkrepo; mkplanready "GO."
gate plan specs/f
expect_rc "flat install passes" 0 "$RC" "$OUT"
expect_in "gate reports the matched path" "$SK/invert/SKILL.md" "$OUT"

mkrepo; mkplanready "GO."
rm -rf "$SK"; NS="$T/home/synced/uuid-1"
mkskill "$NS/invert" invert; mkskill "$NS/latticework" latticework
ROOTS="$T/home" gate plan specs/f
expect_rc "nested install (synced/<uuid>/invert) passes" 0 "$RC" "$OUT"
ROOTS=""

mkrepo; mkplanready "GO."
rm -rf "$SK"; mkskill "$T/home/a/invert" "anthropic-skills:invert"; mkskill "$T/home/b/latticework" "anthropic-skills:latticework"
ROOTS="$T/home" gate plan specs/f
expect_rc "anthropic-skills: prefixed names pass" 0 "$RC" "$OUT"
ROOTS=""

mkrepo; mkplanready "GO."
rm -rf "$SK"; mkdir -p "$T/empty"
ROOTS="$T/empty" gate plan specs/f
expect_rc "absent skills refuse" 2 "$RC"
expect_in "refusal carries the install hint" "Install it under" "$OUT"
ROOTS=""

mkrepo; mkplanready "GO."
rm -rf "$SK"; mkskill "$T/home/invert" "invert-old"; mkskill "$T/home/latticework" latticework
ROOTS="$T/home" gate plan specs/f
expect_rc "folder named invert but frontmatter name differs refuses" 2 "$RC"
ROOTS=""

mkrepo; mkplanready "GO."
rm -rf "$SK"; mkdir -p "$T/empty"
mkskill "$T/elsewhere/invert" invert; mkskill "$T/elsewhere/latticework" latticework
ROOTS="$T/empty" gate plan specs/f
expect_rc "path list absent: skills outside the roots refuse" 2 "$RC"
wfile "$T/.specify/thinking-skills.txt" "# skills kept elsewhere\n$T/elsewhere\n"
ROOTS="$T/empty" gate plan specs/f
expect_rc "control: .specify/thinking-skills.txt override finds them" 0 "$RC" "$OUT"
ROOTS=""

# ---------------------------------------------------------------- hook entry point (R2, D5)
section HOOK "UserPromptExpansion entry point and the committed settings.json"

hook() { # hook <json> ; uses SPECIFY_FEATURE_DIRECTORY=specs/f
    OUT="$(printf '%s' "$1" | SPECIFY_FEATURE_DIRECTORY=specs/f THINKING_GATE_SKILL_ROOTS="$SK" \
          bash "$T/.specify/scripts/bash/thinking-gate.sh" --hook 2>&1)"
    RC=$?
}
mkrepo   # no premortem: plan stage must refuse
hook '{"hook_event_name":"UserPromptExpansion","expansion_type":"slash_command","command_name":"speckit-plan","command_args":"","command_source":"project","prompt":"/speckit-plan"}'
expect_rc "hook: speckit-plan with no premortem blocks (rc 2)" 2 "$RC"
hook '{"command_name":"my-plugin:speckit-tasks"}'
expect_rc "hook: prefixed speckit-tasks maps to the tasks stage and blocks" 2 "$RC"
hook '{"command_name":"speckit-specify"}'
expect_rc "hook: speckit-specify is not gated (rc 0) even though plan would refuse" 0 "$RC"
hook 'not json'
expect_rc "hook: unparseable input blocks (fail closed)" 2 "$RC"
mkplanready "GO."; mktasksready
hook '{"command_name":"speckit-plan"}'
expect_rc "hook control: speckit-plan passes with a good premortem" 0 "$RC" "$OUT"
hook '{"command_name":"/speckit-tasks"}'
expect_rc "hook control: leading slash tolerated, tasks passes" 0 "$RC" "$OUT"

# The committed .claude/settings.json: structure, then run its real command string.
SETTINGS="$REPO/.claude/settings.json"
settings_cmd() { python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
e = d["hooks"]["UserPromptExpansion"]
assert len(e) == 1 and e[0]["matcher"] == "speckit-plan|speckit-tasks", "matcher"
h = e[0]["hooks"]
assert len(h) == 1 and h[0]["type"] == "command" and "thinking-gate.sh" in h[0]["command"] and "--hook" in h[0]["command"], "command"
print(h[0]["command"])
' "$1" 2>/dev/null; }
CMD="$(settings_cmd "$SETTINGS")"; rc=$?
expect_rc "settings.json: UserPromptExpansion hook, matcher speckit-plan|speckit-tasks, runs the gate" 0 "$rc"
mkdir -p "$WORK/bad"; printf '{"hooks":{}}' > "$WORK/bad/settings.json"
settings_cmd "$WORK/bad/settings.json" >/dev/null; rc=$?
expect_rc "settings.json seeded: a file without the hook fails the structure check" 1 "$rc"
printf '{"hooks":{"UserPromptExpansion":[{"matcher":"speckit-plan","hooks":[{"type":"command","command":"thinking-gate.sh --hook"}]}]}}' > "$WORK/bad/settings.json"
settings_cmd "$WORK/bad/settings.json" >/dev/null; rc=$?
expect_rc "settings.json seeded: a matcher missing speckit-tasks fails" 1 "$rc"

mkrepo; mkplanready "GO."
RUN() { printf '%s' '{"command_name":"speckit-plan"}' | CLAUDE_PROJECT_DIR="$1" SPECIFY_FEATURE_DIRECTORY=specs/f THINKING_GATE_SKILL_ROOTS="$SK" sh -c "$CMD" 2>&1; }
OUT="$(RUN "$T")"; RC=$?
expect_rc "settings command, control: runs the gate in CLAUDE_PROJECT_DIR and passes" 0 "$RC" "$OUT"
rm -f "$T/specs/f/premortem.md"
OUT="$(RUN "$T")"; RC=$?
expect_rc "settings command, seeded: missing premortem blocks with rc 2" 2 "$RC"
mkdir -p "$WORK/noscript"
OUT="$(RUN "$WORK/noscript")"; RC=$?
expect_rc "settings command, seeded: gate script missing blocks with rc 2 (fail closed)" 2 "$RC"

# V2: payload without command_name falls back to the first word of prompt; nothing nameable refuses.
mkrepo   # no premortem: plan refuses
hook '{"hook_event_name":"UserPromptExpansion","prompt":"/speckit-plan extra args"}'
expect_rc "V2 seeded: no command_name, prompt /speckit-plan blocks" 2 "$RC"
hook '{"prompt":"my-plugin:speckit-tasks"}'
expect_rc "V2 seeded: prefixed name in prompt maps to tasks and blocks" 2 "$RC"
hook '{"hook_event_name":"UserPromptExpansion"}'
expect_rc "V2 seeded: neither command_name nor prompt blocks (schema change, fail closed)" 2 "$RC"
hook '{"command_name":"","prompt":""}'
expect_rc "V2 seeded: empty command_name and prompt block" 2 "$RC"
hook '{"prompt":"/speckit-specify some feature"}'
expect_rc "V2 control: no command_name, prompt names speckit-specify, exits 0" 0 "$RC"
mkplanready "GO."
hook '{"prompt":"/speckit-plan"}'
expect_rc "V2 control: no command_name, prompt /speckit-plan passes with a good premortem" 0 "$RC" "$OUT"

# V3: internal error and wrapper fail-closed paths.
mkrepo; mkplanready "GO."
OUT="$(THINKING_GATE_FAULT=1 THINKING_GATE_SKILL_ROOTS="$SK" bash "$T/.specify/scripts/bash/thinking-gate.sh" plan specs/f 2>&1)"; RC=$?
expect_rc "V3 seeded: forced internal error gives rc 2" 2 "$RC"
expect_in "V3 internal error is reported" "internal error" "$OUT"
gate plan specs/f
expect_rc "V3 control: same feature without the fault passes" 0 "$RC" "$OUT"
mkdir -p "$WORK/stub1" "$WORK/stub0"
printf '#!/bin/sh\nexit 1\n' > "$WORK/stub1/python3"; printf '#!/bin/sh\nexit 0\n' > "$WORK/stub0/python3"
chmod +x "$WORK/stub1/python3" "$WORK/stub0/python3"
OUT="$(PATH="$WORK/stub1:$PATH" THINKING_GATE_SKILL_ROOTS="$SK" bash "$T/.specify/scripts/bash/thinking-gate.sh" plan specs/f 2>&1)"; RC=$?
expect_rc "V3 seeded: python3 exiting 1 is mapped to rc 2 by the wrapper" 2 "$RC"
expect_in "V3 wrapper names the status" "status 1" "$OUT"
OUT="$(PATH="$WORK/stub0:$PATH" THINKING_GATE_SKILL_ROOTS="$SK" bash "$T/.specify/scripts/bash/thinking-gate.sh" plan specs/f 2>&1)"; RC=$?
expect_rc "V3 control: python3 exiting 0 passes through as rc 0" 0 "$RC"

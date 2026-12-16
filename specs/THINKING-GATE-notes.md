# Thinking gate: spike, assumptions and dry run

Recorded 2026-12-16 on branch fix/thinking-gate (base af44a00). Design: SPEC.md R1 to R9 with Revision 2, design gate PASS (review-design.md, round 3).

## 1. Spike: UserPromptExpansion hook schema (https://code.claude.com/docs/en/hooks, read 2026-12-16)

CONFIRMED from the page (WebFetch, two reads; the page is long and the tool summarised it, so each point below was asked for and quoted back):
- The event exists: "When a user-typed command expands into a prompt, before it reaches Claude. Can block the expansion."
- It fires on the direct `/skillname` path: "typing `/skillname` directly bypasses `PreToolUse`. `UserPromptExpansion` fires on that direct path."
- Matcher: "Matches on `command_name`. Leave the matcher empty to fire on every prompt-type command." The matcher table says "your skill or command names".
- Input adds `expansion_type` ("`slash_command` for skill and custom commands"), `command_name`, `command_args`, `command_source` and `prompt` to the common fields (`session_id`, `transcript_path`, `cwd`, `permission_mode`, `hook_event_name`). The example input has `command_name: "my-plugin:example-skill"` (no leading slash) and `prompt: "/my-plugin:example-skill arg1 arg2"` (with it).
- Blocking: exit code 2 ("the block message shows the stderr text to the user"), or JSON `{"decision": "block", "reason": "..."}`. Other non-zero exits are non-blocking errors (so the gate maps every failure to exit 2).
- settings.json shape: `hooks.<Event>[] = {matcher, hooks: [{type: "command", command, ...}]}`; `${CLAUDE_PROJECT_DIR}` is exported to command hooks; hooks may live in `.claude/settings.json`.

ASSUMED (not stated by the page, or not testable here):
- The `command_name` of a project skill typed as `/speckit-plan` is `speckit-plan`. The page shows only a plugin example (`my-plugin:example-skill`). The gate strips a leading `/` and any `prefix:` and compares the last part, and the matcher `speckit-plan|speckit-tasks` assumes pipe alternation and a match on the unprefixed name. If the real value differs the hook silently never fires and only the skill-text layer remains.
- Matcher alternation with `|` follows the same rule as other events' matchers (the page's matcher section for this event was not quoted back separately).
- No minimum Claude Code version is stated for the event. The owner's installed version is UNKNOWN.
- Not run live: this session cannot type a slash command into an interactive Claude Code. The hook was exercised only by feeding the documented JSON to the committed command string (tests, section HOOK). OWNER CHECK, once per Claude Code version: in a scratch feature with no premortem.md, type `/speckit-plan`; it must be refused with the gate's reason before any planning starts. If it is not, report `command_name` (add a one-line log to the hook command) and fix the matcher.
- Feature resolution (corrected after verification finding V1): the gate follows Spec Kit's common.sh `get_feature_paths`: an explicit argument, else `SPECIFY_FEATURE_DIRECTORY`, else `.specify/feature.json`. `SPECIFY_FEATURE` is only a branch label in common.sh and never selects the directory; the first version of the gate wrongly let it, so a label naming an old feature could make the hook pass on that feature's evidence while `check-prerequisites.sh` planned another. Now, if `SPECIFY_FEATURE` is set and names a different directory than the resolved one, the gate refuses. `.specify/feature.json` is gitignored local state; a stale one makes the hook check that stale feature, and a missing one refuses.
- Hook payload (V2): `command_name` is used; if missing or empty the first word of `prompt` is used (leading `/` and `prefix:` stripped). If neither names anything the hook blocks (schema change, fail closed). A present name that is not plan or tasks exits 0.
- UNKNOWN: how `specify integration upgrade` treats skill files whose hashes no longer match `.specify/integrations/claude.manifest.json`. The R9 test (`bash .specify/tests/run.sh`) is the guard: run it after every upgrade.

## 2. Gate decisions taken by the executor (not spelled out in the SPEC)
- A missing `.specify/extensions.yml` is refused by the gate (the mandatory hooks are not registered); SPEC R1 only names an unparseable one. (V6) The skills themselves still skip hooks silently when the file is absent, so for the seven skills other than plan and tasks an absent file is allowed; for plan and tasks the gate runs first and refuses, so nothing passes that should not.
- `THINKING_GATE_FAULT=1` is a test-only switch that forces an internal error so the fail-closed exit 2 can be tested (V3).
- The skills checked are `invert`, `latticework` and the command of every enabled mandatory hook (dots become hyphens). `.specify/thinking-skills.txt` entries are added to the search roots (not a replacement). `THINKING_GATE_SKILL_ROOTS` (colon-separated) replaces the default roots (`<repo>/.claude/skills`, `~/.claude/skills`, `~/.claude/plugins`); it exists for the tests.
- The gate reports every failing check, not only the first. Exit 0 pass, exit 2 refused (also for usage errors, internal errors and a missing python3).
- Freshness: committed and clean files use `git log -1 --format=%ct`; tracked-but-modified and untracked files use mtime. A shallow clone gives every file the same commit time, so freshness then passes by equality (it cannot detect staleness there).

## 3. Dry run over the real specs/ folders (`bash .specify/tests/run.sh --dry-run`)

BEFORE step 6 (R8 files absent; skills roots stubbed to the two thinking skills; first reason shown):

| folder | plan | tasks |
|---|---|---|
| 001-metaeditor-harness | PASS (SHRINK, then go.) | PASS |
| 002-template-parameters | PASS (GO.) | REFUSED: lattice.md missing |
| 003-vector-matrix-members | PASS (GO, narrow.) | REFUSED: plan.md and lattice.md missing |
| 004-compiler-error-checks | REFUSED: premortem.md missing | REFUSED: plan.md and lattice.md missing |

AFTER step 6 and the V4 change (004/premortem.md exists but its verdict line is withheld; THINKING-GAP.md files do not change the gate):

| folder | plan | tasks |
|---|---|---|
| 001-metaeditor-harness | PASS | PASS |
| 002-template-parameters | PASS | REFUSED: lattice.md is missing |
| 003-vector-matrix-members | PASS | REFUSED: plan.md is missing (and lattice.md) |
| 004-compiler-error-checks | REFUSED: no verdict line in premortem.md | REFUSED: plan.md is missing (and lattice.md) |

(Before V4 the 004 plan row was PASS on the executor's "GO, narrow." line; that line was removed.)
Caveat: this checkout is shallow (one commit), so every committed file has the same commit time and every freshness check passes by equality; 004's premortem.md is untracked, so it is compared by mtime against the committed spec.md.
004 (V4, controller decision, owner confirms later): `specs/004-compiler-error-checks/premortem.md` was written by the executor from the spec's own content; `/invert` was not run. It carries no verdict line ("Verdict: not recorded"), so `/speckit-plan` stays refused for 004 until the owner runs `/invert` or confirms the executor's reading (GO, narrow) by adding the line.

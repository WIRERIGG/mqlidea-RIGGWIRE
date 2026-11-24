# 005 design gate and state

**State (2026-11-23):** built and verified on branch `005-quick-fixes` (from `master`), on the owner's go. Not pushed.
Commits: `f82068d` D0+D4, `debc6cb` D3, `515ff2a` D1, `37fc0b6` D2 (+docs). Each was committed with its own tests passing.

**Verification:**
- `MqlTradingFixesTest`: 17/17.
- Red phase first: 15 failed before any code. Two failures were test-side text-block indentation errors, shown wrong from the actual output and corrected; no fix changed.
- Mutants:
  - continue in any loop: killed by the hang tripwire test;
  - guard for any return type: killed by the non-void test;
  - outermost loop: killed by the nested-loop test.
- G1 `./gradlew build`: 723 tests; only the 4 known Windows failures (also failing on baseline).
- G5: all 16 real fix outputs compile in MetaEditor 4 5.0.0.2415 under `#property strict` with 0 errors. Two class-only fixtures needed an empty `OnTick` (error 356 is about the missing entry point, not the fix).
- Not run: G2 corpus gate and G3 harness (MQL5-only, so they measure nothing for these MQL4 fixes); G4 verifyPlugin (release step).

**Previous state:** S7 PRE-VERIFY complete; execution waited for the owner's go.
**Baseline:** `bc21397` (branch `chore/agent-definitions-fix`; the package files are untracked, nothing committed)
**Package hash (rev 3):** sha256 over spec.md + plan.md + tasks.md + premortem.md + lattice.md, concatenated in that order =
`482261c53024480520bff802343a8dfb8b0a60d411c3505083bb3970eb60e491`

## Design gate: PASS for rev 3

| Rev | sha256 (prefix) | Reviewer and method | Result |
|---|---|---|---|
| 1 | b7c3d19c | Independent subagent (fresh context, given the charter, the package and the source; read-only), checking every plan claim against source with file:line | REVISE: 2 high (while-loop `continue` hang; guard inserted outside a one-line function), 5 med, 3 low |
| 2 | 8abdaa13 | Same subagent (it had seen rev 1, so this pass checks corrections and is not fully independent) | REVISE (minor): update-clause rule unspecified, a `for(i=0;i<n;)` negative missing, stale manifest, protected helper |
| 3 | 482261c5 | Controller, against the parser source (a different method from the reviewer's reading) | PASS. Found and fixed one defect in the reviewer's suggested rule: header `;` are `EMPTY_STATEMENT` nodes, not `SEMICOLON` tokens (StatementParsing:93-101). The error failed safe (no `continue`) |

Approved scope: plan.md change manifest only, built in order D0, D4, D3, D1, D2. A deviation that adds a new
code shape a fix rewrites, a new API, or a new return type for D2 voids this approval for that element.

Rejected assumptions: "any loop is safe for `continue`" (rev 1); "inserting at line start is inside the
function" (rev 1); "bool `return(false)` is not an invented value" (rev 1).

Closed after the gate: T0 PASSED on 2026-11-23 on this Windows machine. MT4 MetaEditor 5.0.0.2415 compiled every
rewritten shape with 0 errors, and a seeded control file failed as expected (tasks.md, "T0 result"). G5 still has to
compile the after-text the real fixes produce, once they exist.

Still open (none block the design; all block release):
- G5: MetaEditor compile of each fix's actual output (the same staging as T0).
- G2 / G3: corpus gate and harness. They need the MetaTrader install.
- Defect D1 (tasks.md): does HEAD report `Ask`/`Bid`/`TRUE`/`FALSE` as undeclared in `.mq4`? Separate, and likely higher value.

A PASS here means the design is ready to attempt. It is not permission to branch, build or commit.

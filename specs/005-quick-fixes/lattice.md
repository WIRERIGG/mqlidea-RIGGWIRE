# 005 lattice (latticework on the plan, Deep)

**Verdict:** build D4, D3, D1, D2 in that order, after T0 proves the rewritten shapes compile.
**Problem:** engineering design, reversible (each part is one revertable commit, and fixes are opt-in).

**Evidence**
- VERIFIED: suppression already exists for 85 of 86 local inspections. Only PreprocessorProperty lacks it (repo read 2026-11-23: it extends `LocalInspectionTool`; every other inspection extends `MQL5SafetyInspectionBase`).
- VERIFIED: OrderSelectUnchecked, MissingTradeContextCheck and MissingRefreshRates construct no fix (grep for `new \w+Fix`, 2026-11-23).
- VERIFIED: 742 of 826 UndeclaredIdentifier hits are FALSE/TRUE/Ask/Bid, all in `.mq4` (mql-problems.log, 2026-11-23 20:45).
- UNKNOWN: whether that log came from HEAD or an older installed build (tasks.md D1).
- ASSUMED: MetaEditor accepts the three rewritten shapes (T0 settles it).
- ESTIMATED: the size, about 3 small classes, 1 refactor, 1 base-class line and 14 tests. Roughly a day.

**First principles:** a quick-fix is only as true as its inspection. The three chosen inspections are
structural (a bare statement, a missing call in a function body, a missing call around a loop), so each
has one correct rewrite. UndeclaredIdentifier is a resolution guess with a known false-positive channel,
so a fix there would act on wrong premises. That is why it is excluded.

**Bottleneck:** MetaEditor verification (T0, G5) can only run on the owner's machine with MetaTrader idle.
Everything else is hermetic. So T0 goes first, and it is one file that checks all the shapes at once.

**Margin of safety:** on 2025.3.2 no new API is used, so the margin is the existing build. On a project 10
times larger, the fixes are per statement and run only on Alt+Enter, so there is no daemon cost. D3's
shared predicate runs once per function, as it already does.

**Leverage** (run on the guardrails): the shared-predicate guardrail (F4) and the void/bool restriction (F2)
remove the most risk for the least code. The `enclosingStatement` reuse costs nothing, because the helper exists.

**Where the models agree / conflict:** they agree on scope. They conflict on value. Opportunity cost says
defect D1 (if HEAD reproduces it) removes about 54% of the IDE log's problems with likely one fix, and is
worth more than all four quick-fixes. This spec does not hide that; it is listed first under "Next".

**Weakest assumption:** that a `for` with a non-empty update clause advances without relying on its body.
It is false if the body also moves the counter in a way the skipped code was meant to correct (rare). In that
case `continue` changes which orders are visited, but it cannot hang, because the header still advances. The
verdict survives. Rev 1 assumed every loop was safe for `continue`. The design-gate review disproved that with
the while-loop hang (premortem F1).

**Design gate history:** rev 1 (sha b7c3d19c) was REVISE: 2 high, 5 medium and 3 low defects, all taken into rev 2.
Rev 2 (sha 8abdaa13) was REVISE (minor): the update-clause rule was unspecified, a `for(i=0;i<n;)` negative test was
missing, the manifest was stale, and D3 could not reach `findBracketsBlock`. All are taken into rev 3.

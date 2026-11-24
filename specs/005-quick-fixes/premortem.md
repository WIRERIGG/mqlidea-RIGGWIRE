# 005 premortem (invert, standard depth)

**Verdict: go, as four direct-path commits.** Each design element fits in one commit. The spec exists
because the owner asked for one end to end; it does not need the full Spec Kit cycle.

**Win:** Alt+Enter on each of the four warnings gives a fix whose output compiles and does what the warning
asks, with every gate unchanged.
**Ruin line:** a fix silently changes trading behaviour in a live EA, for example by skipping trades the user
meant to place or by returning an invented value. Code that does not compile is painful but caught.
Code that compiles and trades differently is ruin.

| Failure | Before (S, L, D) | Guardrail and type | Evidence | After (S, L, D) |
|---|---|---|---|---|
| F1 (found by review) `continue` in a while or do body skips the counter advance at the end, so OnTick never returns and the EA hangs. It compiles | H (ruin), M, L | eliminate: `continue` only when the nearest loop is a `for` with a non-empty update clause; the Print variant everywhere else | T2 negative test, ASSUMED until written | H, L, H projected |
| F2 trade guard returns an invented value (`return(false)` or `return(0)` changes the caller's logic) | H, M, L | eliminate: fix offered for void only (R2, rev 2) | T7, ASSUMED until written | H, L, H projected |
| F5 guard placed between a brace-less `if` and its body, or before a `case` label, so it guards the wrong code | H, M, L | prevent: insert before the direct child of the function's own body (rev 2) | T8, ASSUMED | H, L, H projected |
| F6 (found by review) guard inserted at column 0 of a one-line function, so it lands outside the function and the code does not compile | M, M, H | eliminate: insert at the statement's own offset (rev 2) | T6, ASSUMED | low |
| F4 detector and fixer disagree after a refactor, so a fix appears where nothing is wrong, or the warning survives the fix | M, M, M | eliminate: one shared predicate (`firstStalePriceLoopBody`); detect: "warning gone" asserted in every test | ASSUMED | M, L, H projected |
| F3 RefreshRates inserted into a brace-less loop breaks the loop body | H, M, H | eliminate: no fix without `{ }` (T10) | ASSUMED | low |

Rest: preview missing (caught by R9 tests), D4 changing counts (caught by T12 and G2).

**Common cause:** F1, F5 and F6 all rest on the parser's tree shape for loop headers, brace-less bodies and statement offsets. If the
parser recovers oddly from broken code, both guards misjudge together. The fixes run only on code that
already parses into the reported shape, and T0 plus G5 check real MetaEditor output, so the residual risk
is accepted as low.

**Inverted assumption:** "a mechanical fix is what the user wants." For F2 it may not be: some EAs check
the trade context inside a retry helper the inspection cannot see, and for them the fix adds a redundant
guard. It is harmless (an extra early return when trading is disallowed), and the fix is opt-in through
Alt+Enter, so the assumption holds well enough. It rests on reading the inspection's code, not on user data.

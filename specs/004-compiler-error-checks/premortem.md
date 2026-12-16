# Pre-mortem: 004 Built-in argument counts (the remaining item)

Dated 2026-12-16. Written late, on purpose stated here: spec 004 had no `premortem.md` when its work
started and three of its four scope items shipped (PR #30, af44a00). The original inversion for the
whole spec ran inline, in the section "Premortem (inversion)" of [spec.md](spec.md#premortem-inversion);
that table stands and is not repeated here. This file covers only the one item still open: built-in
argument counts ("Next" in the spec's Status). It is not a pre-implementation gate for the finished
items, and it presents no retroactive analysis of them.

Verdict: not recorded. This file was written by the executor from the spec's own content; `/invert` was not run on it. The executor's reading is GO, narrow (gain is real, but only with MetaEditor-verified signatures and no possible false error), but a verdict line is deliberately withheld: the owner runs `/invert` on this item or confirms the reading, and only then is the verdict line added. Until then the thinking gate refuses `/speckit-plan` for 004 (no verdict line).

**Win:** a wrong argument count on a built-in call is flagged inline while a backtest blocks MetaEditor's own compile.
**Ruin line:** a false error on valid code (constitution I), for example a default argument or overload the catalog missed.

| Failure | Likelihood | Recoverable? | Guardrail or tripwire |
|---|---|---|---|
| A built-in has optional parameters or overloads, so a valid call looks wrong | high | painful | Catalog holds the accepted count range per name, each verified by a MetaEditor probe (min and max); report only when the count falls outside every verified range |
| The signature comes from MQL4 or MQL5 documentation text | med | painful | Not allowed (constitution III, spec D-1): `mql4-signatures.json` cannot drive an error; names and counts come from probes only |
| A probe compiles while a backtest or another MetaEditor runs | med | recoverable | Probes only through the referee (`tools/harness`), idle MetaTrader only; never beside `metatester64` |
| A built-in differs between MQL4 and MQL5 | med | recoverable | Catalog keyed by dialect; an unverified dialect stays silent |
| Tuned on the scored corpus | med | recoverable | Held-out sources (`MQL_HARNESS_HELDOUT=1`) before a release; false errors may not rise above the harness baseline; 0 new errors on the corpus gate's compiling code |
| Macro or `#define` wrapper hides the real call | low | recoverable | Skip statements naming a `#define` (same guard as the shipped counts) |

**Inverted assumption:** "built-in counts are as safe to flag as the program's own functions." They are not: the program's own functions are visible and exact, built-ins are known only through probes. Start as a WARNING (as the shipped own-function check did) and raise to ERROR only after the held-out run shows 0 false errors.

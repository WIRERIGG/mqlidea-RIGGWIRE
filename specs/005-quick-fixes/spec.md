# 005: Quick-fixes for the MQL4 trading-safety warnings, and suppression for #property

Written by a /crosscheck run on 2026-11-23 (baseline `bc21397`, branch `chore/agent-definitions-fix`).
The `/speckit-*` skills are user-invocable only, so this package was written by hand in Spec Kit's layout:
spec.md (this file), plan.md, tasks.md, premortem.md (invert), lattice.md (latticework), review.md (design gate).

## Why

The plugin offers about 13 quick-fixes across 86 inspections. Three MQL4 trading-safety warnings fire
often and have one mechanical, correct remedy, but no fix. Counts are from `mql-problems.log`
(2026-11-23 20:45, written by the running IDE over this repo's own test samples, so they show which
warnings are frequent, not what is wrong in the owner's EA):

| Inspection | Hits | Fix today |
|---|---|---|
| OrderSelectUnchecked | 89 | none |
| MissingTradeContextCheck | 65 | none |
| MissingRefreshRates | 29 | none |
| PreprocessorProperty | 7 | has fixes, but no `//noinspection` suppression (it is the only local inspection not on `MQL5SafetyInspectionBase`) |

## Charter

- **Objective:** each of the four rows above gets a fix that removes the warning and leaves code that
  MetaEditor compiles and that behaves as the warning asks.
- **Scope:** `src/main/java/.../inspection/` (3 new fix classes, 3 inspections that attach them, 1 base-class
  change), their tests, the README and CLAUDE.md lines that list the fixes.
- **Out of scope** (each is a reason, not an oversight):
  - "Create function/variable" for UndeclaredIdentifier (826) and UndefinedFunctionCall (46): 742 of the
    826 hits are `FALSE`, `TRUE`, `Ask`, `Bid` in `.mq4` files, which MQL4 predefines. A fix there would
    write declarations that shadow built-ins. That is a diagnostic defect, tracked as D1 in tasks.md.
  - FileOperationValidation (35): no single remedy is right (EOF test, error code or value check).
  - ArrayResizeReturnCheck (59) where the call is assigned or declared: the bare-statement fix exists;
    a fix for the captured form is a separate change.
  - The global inspection UnusedGlobalFunction: global suppression works differently.
- **Prohibitions:** Constitution I-V. No commit, push or merge without the owner's go. Nothing compiled in
  MetaEditor beside a running backtest.

## Requirements ledger

Origin: USER (the owner asked for these fixes), STANDARD (the constitution), DERIVED (follows from both),
PROPOSED (the agent's, not the owner's).

| ID | Requirement | Origin | Crit. | Acceptance (numeric where possible) | Design | Test |
|---|---|---|---|---|---|---|
| R1 | OrderSelectUnchecked offers a fix. When the nearest enclosing loop is a `for` with a non-empty update clause, "Skip the order if OrderSelect() fails" turns the bare statement into `if(!OrderSelect(args)) continue;`. In every other case (while, do, `for(;;)`, no loop), "Wrap in 'if(!OrderSelect(...))' failure check" gives the logged check (accepted limit: the code after it still reads order data). It never inserts `continue` where it could skip a loop counter | USER | high | exact text in each shape; that statement's warning gone; args byte-identical; 0 `continue` in while, do-while, `for(;;)` and while-inside-for fixtures | D1 | T1-T4 |
| R2 | MissingTradeContextCheck offers "Return before trading while the trade context is unavailable" in **void** functions only. It inserts `if(!IsTradeAllowed() \|\| IsTradeContextBusy()) return;` at the start offset of the function-body statement that holds the first trade call. No fix for any non-void function or a constructor | USER | high | exact text for multi-line, one-line, in-class and out-of-line void functions, and for a trade call in a switch case and in if/else; warning gone; 0 fixes for bool, int, constructor | D2 | T5-T8 |
| R3 | MissingRefreshRates offers "Call RefreshRates() at the start of the loop": inserts `RefreshRates();` first in the `{ }` body of the innermost loop that reads Bid/Ask/MarketInfo(MODE_BID/ASK). No fix when that loop body has no braces | USER | high | exact text; warning gone; nested-loop fixture gets it in the inner loop; 0 fixes for a brace-less loop | D3 | T9-T10 |
| R4 | PreprocessorProperty honours `//noinspection PreprocessorProperty` and offers "Suppress for file", like every other MQL inspection | USER | med | leading-comment fixture reports 0 problems; the fix is in the Alt+Enter list; problem counts on unsuppressed fixtures unchanged | D4 | T11-T12 |
| R5 | Fixer and detector agree: a fix is offered only where its inspection reports, and only on code shapes it rewrites correctly | DERIVED | high | each "no fix" case in R1-R3 has a test; detection predicates are shared code, not copies | D1-D3 | T3, T7, T8, T10 |
| R6 | No new platform API: only `LocalQuickFix`, `IntentionPreviewInfo.CustomDiff`, `Document`, `PsiDocumentManager`, which the repo already compiles against | STANDARD (II) | high | `./gradlew build` green under `-Werror`; the verifier still reports Compatible before a release | all | G1, G4 |
| R7 | Every gate stays green | STANDARD (V) | high | all existing tests pass except the 4 known Windows failures; the corpus gate shows 0 changes, because fixes don't change counts | all | G1-G3 |
| R8 | Every fix's output compiles in MetaEditor (MQL4) | STANDARD (I) | high | 0 errors compiling each fixture's after-text, with MetaTrader idle | D1-D3 | G5 |
| R9 | Every new fix shows an Alt+Enter preview | PROPOSED (repo pattern, QuickFixPreviewTest) | med | `getIntentionPreviewText` non-null and contains the inserted guard | D1-D3 | T1, T5, T9 |
| R10 | README (line 24 count, line 54 feature list, line 172 limitation), the CLAUDE.md roadmap line and the 3 inspection descriptions name the new fixes and their limits | DERIVED | low | all name all 3 new fixes | docs | review |

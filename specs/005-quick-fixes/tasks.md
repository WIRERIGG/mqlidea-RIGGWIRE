# 005 tasks (riskiest unknown first)

Every tripwire from premortem.md is a check here. Tests go in `src/test/java/inspection/MqlTradingFixesTest.java`,
following the shape of `TradingSafetyQuickFixTest.apply` (configure, enable, find the fix by text, assert the
preview, launch, assert the exact text, assert the warning is gone).

## Phase 0: retire the riskiest unknown
- [ ] T0 MetaEditor accepts the three rewritten shapes (R8, G5). Compile one scratch `.mq4` holding
      `if(!OrderSelect(i,SELECT_BY_POS,MODE_TRADES)) continue;` inside a for and a switch-in-for,
      `void OnTick(){ if(!IsTradeAllowed() || IsTradeContextBusy()) return; OrderSend(...); }` on one line,
      and `RefreshRates();` first in a loop body. Stage it outside the MetaTrader tree, with MetaTrader idle
      (check the process table first). Expect 0 errors. If any shape fails, stop and revise plan.md.

## Phase 1: D0 overload and D4 suppression
- [ ] T11 `//noinspection PreprocessorProperty` as a leading file comment: an invalid `#property` gives 0 highlights through `myFixture.doHighlighting()` (not `checkFile` directly, which skips suppression)
- [ ] T12 without the comment: same problem count as baseline, and `getBatchSuppressActions` contains "Suppress 'PreprocessorProperty' for file" (pattern: MQL5SafetyInspectionTest:1873)

## Phase 2: D3 RefreshRates
- [ ] T9  `for(...) { double p = Bid; }` gets `RefreshRates();` first in the block; warning gone; preview non-null
- [ ] T9n nested loops, both reading Bid: `RefreshRates();` goes into the inner loop only
- [ ] T10 brace-less `for(...) p = Bid;` reports the warning with 0 fixes (tripwire F3)
- [ ] T9b every existing MissingRefreshRates test in MQL5SafetyInspectionTest passes unchanged after the refactor

## Phase 3: D1 OrderSelect
- [ ] T1 `for(i=0;i<n;i++) { OrderSelect(i, SELECT_BY_POS, MODE_TRADES); ... }` gives `if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;`, args byte-identical, preview non-null
- [ ] T2 **negative** (tripwire F1, the hang): `while(i<n){ OrderSelect(i,SELECT_BY_POS); i++; }`, a do-while, `for(;;)`, `for(i=0;i<n;){ OrderSelect(i,SELECT_BY_POS); i++; }` and a while inside a for all get the Print variant. Also `for(int i=0;i<n;i++)` (declared init) and a header holding a `";"` string literal both get `continue`; assert the text holds no `continue`
- [ ] T3 no enclosing loop: the Print variant
- [ ] T4 brace-less `for(i=0;i<n;i++) OrderSelect(...);` gives `for(...) if(!OrderSelect(...)) continue;`, still a single statement
- [ ] T4s `switch` inside a qualifying `for`: `continue` used, and it compiles (also in T0)

## Phase 4: D2 trade-context guard (void only)
- [ ] T5 multi-line void OnTick: the guard on its own line before the OrderSend statement, at its indentation; preview non-null
- [ ] T6 one-line `void OnTick(){ OrderSend(...); }` and a one-line method in a class body: the guard lands inside the braces (tripwire F6, compile failure)
- [ ] T6m out-of-line `void CTrader::Open(){...}` method: the fix is offered and placed like T5
- [ ] T7 bool, int and double functions, and a class constructor: the warning stays and 0 fixes are offered (tripwire F2)
- [ ] T8 OrderSend in a brace-less `if` body, in `case 1:` of a switch, and in both arms of an if/else: one guard before the outer function-body statement, never before a `case` label or between an `if` and its body

## Phase 5: gates
- [ ] G1 `./gradlew build` green (706 + new tests; only the 4 known Windows failures)
- [ ] G2 `tools/corpus-gate.sh`: 0 changes against corpus-baseline.properties (needs a MetaTrader install; owner's machine)
- [ ] G3 `tools/harness/harness.sh`: no regression (fixes don't touch detection, so this is a sanity check)
- [ ] G4 `./gradlew verifyPlugin verifyPluginStructure`: Compatible, no new internal or experimental API (before release)
- [ ] G5 compile each fixture's after-text from T1-T9 in MetaEditor: 0 errors (covered by T0 if the fixtures are the same shapes)
- [ ] R10 README and CLAUDE.md lines updated

## T0 result (2026-11-23): PASS for MQL4
MT4 MetaEditor (FOREX.com US, metaeditor.exe 5.0.0.2415), `#property strict`, staged in the session scratchpad
outside every MetaTrader tree, with no MetaTrader process running. `t0_shapes.mq4` held `continue` in a for and a
switch-in-for, the logged OrderSelect check in a while, `RefreshRates();` first in a loop body, a one-line
`void OnTick(){ guard; OrderSend(...); }` and the guard before a switch with a `case` trade. Result: 0 errors,
0 warnings. Control `control_bad.mq4` gave 1 error (`'NotDeclaredAnywhere' - undeclared identifier`), so the
compiler does fail on a seeded error.

## Separate defect D1 (direct path, not this spec): FIXED in the working tree, uncommitted (2026-11-23)
Design gate PASS (independent reviewer, fresh context). Its D-b suggestion was taken (`__MQL4__`-only branches of
`.mq5` files); D-a (a `.mqh` included only by `.mq4` programs in a mixed repo) stays a stated limit.
Evidence: `UndeclaredIdentifierInspectionTest` 23/23 pass, with 4 new tests. A mutant with the check disabled fails the
2 positive tests, and the 2 guard tests pass as they should. `./gradlew build`: 710 tests, of which 4 fail, the known
Windows set (`Mt5MirrorTest`, 3 x `MqlCompilerServiceTest`), and they fail identically on the baseline with the
change stashed (11 run, 4 failed). `Ilan1.4.mq4`: 57 false undeclared errors before the fix, 0 after.
Not run: the corpus gate (`tools/corpus-gate.sh` is a bash script and the gate is MQL5-only, so expect no change).
**Reproduced on HEAD** (`bc21397`, temporary probe test, hermetic): a 6-line `.mq4` gets 7 false
"undeclared identifier" errors (`Ask Bid FALSE High Low TRUE Volume`), and `Ilan1.4.mq4` gets 57.
**MetaEditor verdicts:** MQL4 (5.0.0.2415) compiles `Ask Bid Open High Low Close Time Volume TRUE FALSE` with
0 errors, so these are Principle I false positives. MQL5 (MetaEditor64 5.0.0.5833) rejects `TRUE`, `FALSE` and
`Ask` as undeclared, so the `.mq5` behaviour is correct and must not change.
**Root cause:** `UndeclaredNames.isBuiltin` (UndeclaredNames:377-379) accepts a name only if a loaded catalog lists
it. MQL4's predefined variables have reference pages (`doc/en/predefined/ask.html`, ...) but no catalog entry.
`Digits`, `Point` and `Bars` escape only because they are also MQL4 functions. `TRUE` and `FALSE` are in no catalog
(only lowercase `true`/`false` in mql4-keywords.json). Why no gate caught it: the corpus gate and the harness
measure MQL5 code only, so MQL4 false positives are invisible to every gate.
**Fix design:**
- New catalog `src/main/resources/mql/doc/mql4-predefined-names.json`, names only, each verified above:
  `["Ask","Bid","Close","FALSE","High","Low","Open","Time","TRUE","Volume"]`.
- `MqlBuiltinFunctions`: load it like `MQL4_ONLY` and add `isMql4PredefinedName(String)`.
- `UndeclaredIdentifierInspection.isUndeclared`: before the resolve call, return false when
  `MqlDialect.isMql4(file) && MqlBuiltinFunctions.isMql4PredefinedName(name)`. Dialect-scoped, so `.mq5` is unchanged.
  `isBuiltin` is NOT changed: it is dialect-blind, and adding the names there would hide real MQL5 errors.
- Tests in `UndeclaredIdentifierInspectionTest`: (a) `.mq4` with all 10 names gives 0 undeclared;
  (b) `.mq5` with `Ask`, `TRUE`, `FALSE` still gives exactly those 3; (c) `.mq4` with a misspelt `Aks` is still flagged.
- Gates: `./gradlew build`; the corpus gate should be unchanged (MQL5 only); the harness has no MQL4 sources.
- Limit: an MQL5 file using these names inside `#ifdef __MQL4__` stays flagged (unchanged behaviour), and so do
  `.mqh` headers whose dialect resolves to MQL5.
- Follow-up worth a seed: no gate measures MQL4. A small MQL4 corpus entry (the repo's own `samples/opensource`
  `.mq4` files, which are already in the repo) under the corpus gate would have caught this.

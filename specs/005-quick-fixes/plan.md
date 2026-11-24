# 005 plan: design and change manifest

Baseline: `bc21397`. Java 21, the existing inspection package. Every fix follows the pattern
`WrapCallInFailureCheckFix` and `NullifyAfterDeleteFix` already use: a document-text rewrite of one
statement, `commitDocument`, and a `generatePreview` that returns `IntentionPreviewInfo.CustomDiff`.
`QuickFixPreviewTest` explains why: a document edit gets no automatic preview.

## Platform API check (Constitution II)

| API | Already used in the repo at | Status |
|---|---|---|
| `LocalQuickFix`, `ProblemDescriptor` | WrapCallInFailureCheckFix | compiles under -Werror today |
| `IntentionPreviewInfo.CustomDiff` | WrapCallInFailureCheckFix:124 | same |
| `Document.insertString/replaceString`, `PsiDocumentManager.commitDocument` | WrapCallInFailureCheckFix, MqlStatementSuppressFix | same |
| `SuppressQuickFix` (via the base class) | MQL5SafetyInspectionBase:75 | same |

No new API. No internal or experimental API.

## Design elements

**D1 `SkipOrderOnSelectFailureFix`** (new, package-private, final). Attached by
`OrderSelectUncheckedInspection` to the problem it already reports. That problem's element is the bare
`EXPRESSION_STATEMENT` (`StatementAst.anchor(offending, ...)`).
- Statement: the descriptor element if it is an `EXPRESSION_STATEMENT`, otherwise
  `StatementAst.enclosingStatement` of a bare call (the same lookup as `WrapCallInFailureCheckFix.statementFor`).
- Loop test (rev 2, review defect 1): find the **nearest** enclosing loop statement, walking up the parents
  and stopping at the function's `BRACKETS_BLOCK`. `continue` is used only when that nearest loop is a `for`
  whose update clause (the third part of its header) is non-empty. A `while` or `do` body usually advances
  its own counter at the end, so `continue` there would skip the advance and hang OnTick. An empty-update
  `for(;;)` or `for(i=0;i<n;)` has the same risk. A `for` advances in its header, so `continue` still advances.
- Finding the update clause (rev 3): the parser builds no node for it. The header is one `BRACKETS_BLOCK`
  with flat tokens, and a declared init is a `VAR_DECLARATION_STATEMENT` that holds its own `;`
  (BracketBlockParsing:48-49,73). Each header `;` outside that declaration is wrapped as an
  `EMPTY_STATEMENT` node (BracketBlockParsing:113 calls StatementParsing.parseEmptyStatement:93-101), not left as a
  bare `SEMICOLON` token. This was checked by the controller against the parser source: a rule looking only for
  `SEMICOLON` children would never match. Rule: the separator is the header's **last direct child of type
  `EMPTY_STATEMENT`**, or a bare `SEMICOLON` as a defensive fallback. The update clause is non-empty when any
  non-trivia node sits between it and the closing `)`. The rule is node-based, so a `;` inside a string
  literal cannot miscount it (unlike `heuristicText(...).split(";")`). If no separator is found, the header is
  malformed: use the Print variant. Because the miss case fails safe (no `continue`), T1 is the test that proves
  the rule matches real headers.
- `continue` case: replace the statement with `if(!<expr>) continue;`, and name the fix
  "Skip the order if OrderSelect() fails".
- Every other case: delegate to `WrapCallInFailureCheckFix("OrderSelect", true)`. Its name stays
  "Wrap in 'if(!OrderSelect(...))' failure check" and it produces
  `if(!<expr>)\n<indent>   Print(__FUNCTION__, ": OrderSelect failed, error ", GetLastError());`.
  **Accepted limit:** this variant logs the failure, but the code after it still reads order data.
  That matches the existing OrderSend fix: it turns a silent failure into a visible one for the
  developer to harden. It is stated in the fix's inspection description.
- `<expr>` is the statement text minus its trailing `;`, trimmed, as in WrapCallInFailureCheckFix.
- Inside a `switch` nested in a qualifying `for`, `continue` targets the `for`. That is C semantics, which
  MQL4 shares (ASSUMED until T0).

**D2 `TradeContextGuardFix`** (new). Attached by `MissingTradeContextCheckInspection` only when the function's
return type node (`getReturnTypeNode`) is `void`. Otherwise the inspection reports without a fix.
(Rev 2, review defect 8: `return(false)` from a bool function is also an invented value, so bool is dropped.)
- Target (rev 2, review defects 3 and 4): the first trade call (`StatementAst.findAnyCall(body, TRADE_OPERATIONS)`,
  the same call the inspection anchors on), then walk up to the statement that is a **direct child of the
  function's own body block**. Trade calls in both arms of an `if/else`, a `case` of a `switch`, or a
  brace-less `if` body are all covered by one guard placed before the outer statement. It can never land
  between an `if` and its body, or before a `case` label.
- Insert at that statement's **own start offset** (rev 2, review defect 2), never at line start. If the
  statement starts its line, insert `if(!IsTradeAllowed() || IsTradeContextBusy()) return;\n<indent>`,
  where `<indent>` is the whitespace before it. Otherwise insert the guard followed by a single space. A
  one-line `void OnTick(){ OrderSend(...); }` therefore becomes
  `void OnTick(){ if(...) return; OrderSend(...); }` and still compiles.
- Why not the top of the function: work done before the trade (logging, state updates) keeps running.
  **Accepted limit:** `return;` also skips any non-trade work after the guarded statement. The fix's name says
  so: "Return before trading while the trade context is unavailable".
- Why void only: any return value would be invented, which breaks Constitution I's "takes the safe side;
  doesn't guess".

**D3 `RefreshRatesInLoopFix`** (new). Attached by `MissingRefreshRatesInspection`.
- Refactor: move the loop scan (the `forEachDescendant(LOOP_STATEMENTS)` block plus `marketInfoBidAsk`)
  into `static ASTNode stalePriceLoopBody(ASTNode functionBody)`. The inspection calls it (non-null means
  report); the fix calls it to find where to insert. One predicate, two users (R5).
- Which loop (rev 2, review defect 5): the **innermost** price-reading loop, meaning one whose body reads
  prices and contains no loop that also does. `RefreshRates()` then runs on every inner iteration. After the
  first inner pass, the outer loop's reads are refreshed too.
- Getting to the body (rev 2, review interface gap): the descriptor element is the function's navigation
  element. Use `PsiTreeUtil.getParentOfType(element, MQL4FunctionElement.class, false)`, then
  `function.getNode().findChildByType(MQL4Elements.BRACKETS_BLOCK)` (the fix cannot call the base's
  protected instance `findBracketsBlock`), or stop if either is null.
- Offer the fix only if `StatementAst.isCodeBlock(loopBody)`. Insert `RefreshRates();` right after the `{`.
  If the `{` ends its line, it goes on a new line indented 3 spaces past the loop line. Otherwise insert
  `" RefreshRates();"` inline.

**D0 base overload** (rev 2, review defect 6). Add
`createWeakWarning(manager, element, message, boolean onTheFly, LocalQuickFix... fixes)` to
`MQL5SafetyInspectionBase`. Today the only overload that takes fixes forces `onTheFly=true`
(base:507-512), and the three inspections pass their `isOnTheFly`.

**D4 PreprocessorPropertyInspection** extends `MQL5SafetyInspectionBase` instead of `LocalInspectionTool`.
The base adds only `getBatchSuppressActions`, `isSuppressedFor` and helpers. It declares no abstract
methods and does not override `checkFile`, so reporting is unchanged. At file level the statement and
function suppression fixes are unavailable (`enclosingStatement` is null and there is no function), so the
offered fix is "Suppress for file". Recognised comments are: a leading file comment, a trailing comment on the
`#property` line, and `//noinspection` on the line above it (base:140). All three are right for a `#property` line.

## Change manifest

| Path | Change |
|---|---|
| inspection/SkipOrderOnSelectFailureFix.java | new |
| inspection/TradeContextGuardFix.java | new |
| inspection/RefreshRatesInLoopFix.java | new |
| inspection/OrderSelectUncheckedInspection.java | pass the fix (isOnTheFly variant kept for batch) |
| inspection/MissingTradeContextCheckInspection.java | pass the fix for void functions only |
| inspection/MissingRefreshRatesInspection.java | extract `stalePriceLoopBody`, pass the fix |
| inspection/PreprocessorPropertyInspection.java | change the base class only |
| inspection/MQL5SafetyInspectionBase.java | D0: one new `createWeakWarning` overload |
| resources/inspectionDescriptions/{OrderSelectUnchecked,MissingTradeContextCheck,MissingRefreshRates}.html | one sentence each naming the fix and its limit |
| src/test/java/inspection/MqlTradingFixesTest.java | new, T1-T12 |
| README.md, CLAUDE.md | one line each (R10) |

Must not touch: plugin.xml (fixes are not extensions), stub schema, the corpus and harness baselines,
`must-report.properties`.

Sequence: D0 and D4 first (smallest; they prove the base-class changes), then D3 (it needs the refactor),
D1, D2. One commit per design element, each with `./gradlew build` green. Branching and commits happen only
after the owner's go (Constitution workflow 5).

## Recovery

Each D is one commit on a branch `005-quick-fixes` cut from `master` (made by hand). Roll back with
`git revert <sha>`. Stop if: any existing test breaks (other than the 4 known Windows failures), the corpus
gate count moves, or a fix needs any API not in the table above.

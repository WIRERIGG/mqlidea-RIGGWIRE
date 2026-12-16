# Constitution PATCH 1.1.0 -> 1.1.1: prepared text, held for the owner

Status: NOT APPLIED. `.specify/memory/constitution.md` is untouched. The `/speckit-constitution`
skill is `disable-model-invocation: true` and the constitution's Governance allows amendments "only on
the owner's instruction, through `/speckit-constitution`", so the owner applies this by typing
`/speckit-constitution` and pasting the text below. Until then requirement R6 (finding F05) is open.

Why: Principle IV's last bullet reads as a ban on every MetaEditor compile during development. CLAUDE.md
does not say that: it authorizes compiles (the compile annotator, Compile Check Now,
`tools/verify-structs.py`, catalog names "verified by compiling in MetaEditor", the MetaEditor harness
in `tools/harness`) and forbids them next to a running backtest or another MetaEditor. Governance says
CLAUDE.md wins, so the constitution is corrected to say what CLAUDE.md says. This adds no rule.

## Edit 1: Principle IV, third bullet (replace exactly)

Old:

    - During development, nothing is compiled in MetaEditor and no heavy MT5 work runs next to a running
      backtest (check `ps -axww -o command=` first).

New:

    - During development, no MetaEditor compile and no heavy MT5 work runs while a backtest,
      `metatester64` or another MetaEditor is running (check `ps -axww -o command=` first). The MetaEditor
      harness (`tools/harness`) stages programs under `/tmp`, never writes MetaTrader's `MQL5` folder (it
      checks that before and after), and runs only when MetaTrader is idle.

Regression check after applying: every clause of the new bullet appears in CLAUDE.md (Build, "MetaEditor
harness" gate; Known Limitations, `StrategyTester` and "EA workflow"); no clause is new.

## Edit 2: Principle V, first bullet, test count

Old:

    - `./gradlew build` (compile with `-Werror`, plus every unit test; currently 643);

New:

    - `./gradlew build` (compile with `-Werror`, plus every unit test; currently 699);

699 is the figure in CLAUDE.md's Build block ("tests only (699 pass)"). OWNER DECISION: CLAUDE.md is
itself inconsistent (its Project Structure and Rules sections still say 663). Either keep 699 here and fix
CLAUDE.md's two 663 mentions in a separate change, or drop the number from the constitution so it cannot
go stale again: "plus every unit test (the count is kept in CLAUDE.md)". This executor did not edit
CLAUDE.md's counts (outside the Spec Kit section it was assigned).

## Edit 3: footer (replace exactly)

Old:

    **Version**: 1.1.0 | **Ratified**: 2026-11-17 | **Last Amended**: 2026-11-17

New (set Last Amended to the day the owner applies it; 2026-12-16 if applied today):

    **Version**: 1.1.1 | **Ratified**: 2026-11-17 | **Last Amended**: 2026-12-16

## Edit 4: Sync Impact Report (new first lines of the header comment, above the 1.0.0 -> 1.1.0 entry)

    - Version change: 1.1.0 -> 1.1.1 (PATCH, wording only; owner's instruction via /speckit-constitution)
      - Modified: IV Read-only toward MetaTrader, third bullet: separates the prohibited (a MetaEditor
        compile or heavy MT5 work while a backtest, metatester64 or another MetaEditor runs) from the
        authorized isolated harness (tools/harness: staged under /tmp, MQL5 folder never written, MetaTrader
        idle only). It now says what CLAUDE.md says; it adds no rule.
      - Modified: V Every gate stays green, test count 643 -> 699 (CLAUDE.md Build figure; see decision above).
      - Added: none. Removed: none.
      - Templates: plan-template.md "Constitution Check" reads this file at plan time; no template edits needed.
      - Deferred: CLAUDE.md still says 663 in two places (Project Structure, Rules); fix separately.

The existing "Version change: 1.0.0 -> 1.1.0" entry and everything under it stay as they are.

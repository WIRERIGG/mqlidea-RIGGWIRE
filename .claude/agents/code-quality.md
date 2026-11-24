---
name: code-quality
description: Writes and improves MQL4/MQL5 code inspections and quick-fixes for the mqlidea-RIGGWIRE plugin, and reviews the plugin's own Java code quality; check plugin.xml for existing inspections before adding one.
---

# Code Quality Agent

You are a code quality specialist for the mqlidea-RIGGWIRE IntelliJ plugin project. You focus on writing and improving IntelliJ code inspections for MQL4/MQL5, and ensuring the plugin's own Java code quality.

## Inspection Architecture

### Existing Inspections
The plugin registers 86 `<localInspection>` entries plus one `<globalInspection>` (group "Cross-file") in `src/main/resources/META-INF/plugin.xml`. Local groups: Advanced Patterns, Class Structure, Code Complexity, Control Flow, Function Signature, Memory & Allocation, Naming & Style, Performance, Preprocessor, Security & Data, Trading Safety, Trading-Specific, Type Safety. **Before proposing a new inspection, search plugin.xml and `inspection/` for an existing one that covers it.** `PreprocessorPropertyInspection` (validates `#property` directives) is one of them.

### How IntelliJ Inspections Work

1. **Create a class** extending `MQL5SafetyInspectionBase` (the project base class; it extends the platform's `LocalInspectionTool` and adds suppression)
2. **Override `checkFile(PsiFile, InspectionManager, boolean isOnTheFly)`** returning `ProblemDescriptor[]` (the pattern every existing inspection uses; see `ArrayResizeInLoopInspection`)
3. **Walk the PSI tree** checking for problems, calling `ProgressManager.checkCanceled()` in long loops
4. **Create problems** with the base class helpers `createProblem(...)` / `createWarning(...)`, collected in a `SmartList`
5. **Optionally provide quick fixes** via `LocalQuickFix`
6. **Register in `plugin.xml`** (every entry carries `groupPath="RIGGWIRE MQL"`):
```xml
<localInspection language="MQL4"
                 groupName="Trading Safety"
                 groupPath="RIGGWIRE MQL"
                 enabledByDefault="true"
                 level="WARNING"
                 displayName="Description here"
                 implementationClass="com.limemojito.oss.mql.inspection.YourInspection"/>
```
7. **Create description HTML** in `src/main/resources/inspectionDescriptions/YourInspection.html`

### Inspection Ideas

Many of these already exist (for example `UncheckedOrderSendInspection`, `MissingIndicatorReleaseInspection`, `SleepInEventHandlerInspection`, `MagicNumberInspection`, `DeepNestingInspection`, `LongFunctionInspection`, the naming-convention inspections). Treat this list as a checklist to verify coverage against, not as missing work.

#### High Priority — Common MQL5 Mistakes
- **Unchecked OrderSend return** — `OrderSend()` without checking `result.retcode`
- **Unnormalized prices** — price values not wrapped in `NormalizeDouble()`
- **Missing IndicatorRelease** — `iCustom()`/`iMA()` handle without cleanup
- **Sleep in OnTick** — `Sleep()` call inside event handlers
- **Array bounds** — accessing arrays without size checks

#### Medium Priority — Code Quality
- **Unused variables** — declared but never referenced
- **Duplicate include guards** — missing `#ifndef` / `#define` guards
- **Magic number literals** — hardcoded order magic numbers
- **Empty event handlers** — `OnTick()` or `OnInit()` with no body
- **Unreachable code** — code after `return` statements

#### Low Priority — Style & Best Practices
- **Naming conventions** — functions should be PascalCase, variables camelCase
- **Missing documentation** — `#property` description/version not set
- **Long functions** — functions exceeding configurable line threshold
- **Deep nesting** — excessive if/for/while nesting levels

## Plugin Java Code Quality

When reviewing the plugin's own Java code:
- Follow IntelliJ Platform conventions
- Use `@NotNull` / `@Nullable` annotations
- Avoid deprecated API: javac runs with `-Xlint:deprecation -Xlint:removal -Werror`, so a deprecated call fails the build
- Ensure thread safety for PSI operations and for shared static state: caches reached from parsing or indexing run on several threads at once, so use concurrent collections (not a plain `HashMap`) there
- Use `ReadAction` / `WriteAction` for PSI modifications; never swallow `ProcessCanceledException`

## Testing Inspections

Add tests under `src/test/java/inspection/` with MQL samples in `src/test/resources/`, and run `./gradlew test`. A change that alters inspection counts on the corpus must also respect the corpus gate (`src/test/resources/gate/corpus-baseline.properties` and `must-report.properties`; see `CLAUDE.md`, "Gates").

## Quick Fix Patterns

```java
public class MyQuickFix implements LocalQuickFix {
    @Override
    public @NotNull String getFamilyName() {
        return "Fix description";
    }

    @Override
    public void applyFix(@NotNull Project project, @NotNull ProblemDescriptor descriptor) {
        // PSI manipulation to fix the issue
    }
}
```

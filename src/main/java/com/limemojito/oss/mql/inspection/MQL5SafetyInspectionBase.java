/*
 * Copyright (c) 2026.  Lime Mojito Pty Ltd, Investflow.ru.
 * Modified 2026 by RIGGWIRE Trading Systems (fork; see git history for changes).
 * This code is copyright under GPL3.  Please refer to the LICENSE.txt file in the base of this code repository.
 */

package com.limemojito.oss.mql.inspection;

import com.intellij.codeInspection.InspectionManager;
import com.intellij.codeInspection.LocalInspectionTool;
import com.intellij.codeInspection.LocalQuickFix;
import com.intellij.codeInspection.ProblemDescriptor;
import com.intellij.codeInspection.ProblemHighlightType;
import com.intellij.codeInspection.SuppressQuickFix;
import com.intellij.codeInspection.SuppressionUtil;
import com.intellij.openapi.project.Project;
import com.intellij.psi.PsiComment;
import com.intellij.psi.util.PsiTreeUtil;
import com.intellij.lang.ASTNode;
import com.intellij.openapi.progress.ProgressManager;
import com.intellij.psi.PsiElement;
import com.intellij.psi.PsiFile;
import com.intellij.psi.tree.IElementType;
import com.intellij.util.SmartList;
import com.limemojito.oss.mql.MqlDialect;
import com.limemojito.oss.mql.psi.MQL4Elements;
import com.limemojito.oss.mql.psi.MQL4TokenSets;
import com.limemojito.oss.mql.psi.MqlEventHandlers;
import com.limemojito.oss.mql.psi.impl.MQL4ClassElement;
import com.limemojito.oss.mql.psi.impl.MQL4FunctionElement;
import com.limemojito.oss.mql.psi.impl.MQL4NamespaceElement;
import org.jetbrains.annotations.NotNull;
import org.jetbrains.annotations.Nullable;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;

public abstract class MQL5SafetyInspectionBase extends LocalInspectionTool {

    /** @see MqlEventHandlers#NAMES the shared canonical catalog this aliases. */
    public static final Set<String> MQL5_EVENT_HANDLERS = MqlEventHandlers.NAMES;

    public static final Set<String> MQL5_HANDLE_CREATORS = Set.of(
            "iCustom", "iMA", "iMACD", "iRSI", "iBands", "iATR",
            "iADX", "iCCI", "iDeMarker", "iEnvelopes", "iFractals",
            "iGator", "iIchimoku", "iMomentum", "iOBV", "iOsMA",
            "iSAR", "iStdDev", "iStochastic", "iWPR", "iVolumes",
            "iBearsPower", "iBullsPower", "iChaikin", "iForce",
            "iAlligator", "iAO", "iAC", "iFrAMA", "iAMA", "iDEMA",
            "iTEMA", "iTriX", "iVIDyA", "IndicatorCreate"
    );

    public static final Set<String> MQL5_FILE_OPEN_FUNCS = Set.of("FileOpen");
    public static final Set<String> MQL5_FILE_CLOSE_FUNCS = Set.of("FileClose");

    public static final Set<String> MQL5_COPY_FUNCS = Set.of(
            "CopyRates", "CopyTime", "CopyOpen", "CopyHigh", "CopyLow",
            "CopyClose", "CopyTickVolume", "CopyRealVolume", "CopySpread",
            "CopyBuffer", "CopyTicks", "CopyTicksRange"
    );

    /**
     * Comment-based suppression. Adds "Suppress for statement/function/file" quick-fixes and
     * recognises {@code //noinspection <InspectionId>} comments: above a statement or at the end of
     * the problem's line, above a function, or among a file's leading comments. Uses the modern {@link SuppressQuickFix}
     * API (returned from {@link #getBatchSuppressActions}) rather than the deprecated
     * {@code CustomSuppressableInspectionTool}/{@code SuppressIntentionAction} pair — a
     * {@code SuppressIntentionAction} only ever ran from the editor's intention popup, so batch
     * "Inspect Code" runs could report a problem but offered no way to suppress it; a
     * {@code SuppressQuickFix} is also a {@link LocalQuickFix} and works in both places.
     */
    @NotNull
    @Override
    public SuppressQuickFix[] getBatchSuppressActions(@Nullable PsiElement element) {
        String id = getID();
        return new SuppressQuickFix[]{
                new MqlSuppressFix(id, false),
                new MqlSuppressFix(id, true),
                new MqlStatementSuppressFix(id),
        };
    }

    /**
     * The statement {@code element} belongs to: the child of the innermost {@code { }} code block
     * that contains it, or null outside function bodies.
     */
    @Nullable
    static PsiElement enclosingStatement(@NotNull PsiElement element) {
        for (PsiElement e = element; e != null && !(e instanceof PsiFile); e = e.getParent()) {
            PsiElement parent = e.getParent();
            if (parent != null && com.limemojito.oss.mql.reference.MqlPsiUtil.isCodeBlock(parent)) {
                return e;
            }
        }
        return null;
    }

    /** Text of the line holding {@code offset}, without its line break. */
    @NotNull
    private static String lineAt(@NotNull CharSequence text, int offset) {
        int start = offset;
        while (start > 0 && text.charAt(start - 1) != '\n') {
            start--;
        }
        int end = offset;
        while (end < text.length() && text.charAt(end) != '\n') {
            end++;
        }
        return text.subSequence(start, end).toString();
    }

    /** Offset of the line before the one holding {@code offset}, or -1 on the first line. */
    private static int previousLineOffset(@NotNull CharSequence text, int offset) {
        int start = offset;
        while (start > 0 && text.charAt(start - 1) != '\n') {
            start--;
        }
        return start == 0 ? -1 : start - 1;
    }

    /**
     * Statement-level suppression: {@code //noinspection <id>} alone on the line above the
     * statement, or a trailing {@code // noinspection <id>} on the line the problem is on.
     */
    private static boolean isSuppressedAtStatement(@NotNull PsiElement element, @NotNull String id) {
        PsiFile file = element.getContainingFile();
        if (file == null) {
            return false;
        }
        CharSequence text = file.getViewProvider().getContents();
        java.util.regex.Pattern marker = suppressPattern(id);
        int at = element.getTextRange().getStartOffset();
        String line = lineAt(text, at);
        int comment = line.indexOf("//");
        if (comment >= 0 && marker.matcher(line.substring(comment)).find()) {
            return true;
        }
        PsiElement statement = enclosingStatement(element);
        int statementStart = statement == null ? at : statement.getTextRange().getStartOffset();
        int previous = previousLineOffset(text, statementStart);
        if (previous < 0) {
            return false;
        }
        String above = lineAt(text, previous).trim();
        return above.startsWith("//") && marker.matcher(above).find();
    }

    /** Inserts {@code //noinspection <id>} on its own line above the statement, at its indentation. */
    private static final class MqlStatementSuppressFix implements SuppressQuickFix {
        private final String id;

        MqlStatementSuppressFix(@NotNull String id) {
            this.id = id;
        }

        @NotNull
        @Override
        public String getName() {
            return "Suppress '" + id + "' for statement";
        }

        @NotNull
        @Override
        public String getFamilyName() {
            return "Suppress MQL inspection";
        }

        @Override
        public boolean isAvailable(@NotNull Project project, @NotNull PsiElement context) {
            return enclosingStatement(context) != null;
        }

        @Override
        public boolean isSuppressAll() {
            return "ALL".equals(id);
        }

        @Override
        public void applyFix(@NotNull Project project, @NotNull ProblemDescriptor descriptor) {
            PsiElement element = descriptor.getPsiElement();
            PsiElement statement = element == null ? null : enclosingStatement(element);
            if (statement == null) {
                return;
            }
            PsiFile file = statement.getContainingFile();
            com.intellij.psi.PsiDocumentManager documents = com.intellij.psi.PsiDocumentManager.getInstance(project);
            com.intellij.openapi.editor.Document document = documents.getDocument(file);
            if (document == null) {
                return;
            }
            documents.doPostponedOperationsAndUnblockDocument(document);
            int start = statement.getTextRange().getStartOffset();
            int lineStart = document.getLineStartOffset(document.getLineNumber(start));
            String indent = document.getText(new com.intellij.openapi.util.TextRange(lineStart, start));
            if (!indent.isBlank()) {
                indent = ""; // the statement doesn't start its line: put the comment at column 0
            }
            document.insertString(lineStart, indent + "//noinspection " + id + "\n");
            documents.commitDocument(document);
        }
    }

    /**
     * Inserts a {@code //noinspection <id>} comment above the enclosing function (or at the top of
     * the file) — a self-contained suppression fix (the platform's {@code SuppressByCommentFix} is
     * not exported in the lang-only module).
     */
    private static final class MqlSuppressFix implements SuppressQuickFix {
        private final String id;
        private final boolean fileLevel;

        MqlSuppressFix(@NotNull String id, boolean fileLevel) {
            this.id = id;
            this.fileLevel = fileLevel;
        }

        @NotNull
        @Override
        public String getName() {
            return fileLevel ? "Suppress '" + id + "' for file" : "Suppress '" + id + "' for function";
        }

        @NotNull
        @Override
        public String getFamilyName() {
            return "Suppress MQL inspection";
        }

        @Override
        public boolean isAvailable(@NotNull Project project, @NotNull PsiElement context) {
            return holderFor(context) != null;
        }

        @Override
        public boolean isSuppressAll() {
            return "ALL".equals(id);
        }

        @Override
        public void applyFix(@NotNull Project project, @NotNull ProblemDescriptor descriptor) {
            PsiElement element = descriptor.getPsiElement();
            if (element == null) {
                return;
            }
            PsiElement holder = holderFor(element);
            if (holder == null) {
                return;
            }
            PsiComment comment = SuppressionUtil.createComment(project, SuppressionUtil.SUPPRESS_INSPECTIONS_TAG_NAME + " " + id, holder.getLanguage());
            if (fileLevel) {
                PsiElement first = holder.getFirstChild();
                if (first != null) {
                    holder.addBefore(comment, first);
                } else {
                    holder.add(comment);
                }
            } else {
                PsiElement parent = holder.getParent();
                if (parent != null) {
                    parent.addBefore(comment, holder);
                }
            }
        }

        @Nullable
        private PsiElement holderFor(@NotNull PsiElement element) {
            return fileLevel
                    ? element.getContainingFile()
                    : PsiTreeUtil.getParentOfType(element, MQL4FunctionElement.class, false);
        }
    }

    @Override
    public boolean isSuppressedFor(@NotNull PsiElement element) {
        String id = getID();
        if (isSuppressedAtStatement(element, id)) {
            return true;
        }
        // Function-scoped: //noinspection <id> on the line above the enclosing function.
        MQL4FunctionElement function = PsiTreeUtil.getParentOfType(element, MQL4FunctionElement.class, false);
        if (function != null && SuppressionUtil.isSuppressedInStatement(element, id, MQL4FunctionElement.class)) {
            return true;
        }
        // File-scoped: a //noinspection <id> comment among the file's leading comments.
        return isSuppressedAtFileLevel(element.getContainingFile(), id);
    }

    private static final java.util.Map<String, java.util.regex.Pattern> SUPPRESS_PATTERNS = new java.util.concurrent.ConcurrentHashMap<>();

    @NotNull
    private static java.util.regex.Pattern suppressPattern(@NotNull String id) {
        return SUPPRESS_PATTERNS.computeIfAbsent(id, k ->
                java.util.regex.Pattern.compile("\\bnoinspection\\b.*(\\b" + java.util.regex.Pattern.quote(k) + "\\b|\\bALL\\b)"));
    }

    private static boolean isSuppressedAtFileLevel(@Nullable PsiFile file, @NotNull String id) {
        if (file == null) {
            return false;
        }
        // Cache the compiled marker per inspection id — this runs per reported problem per inspection.
        java.util.regex.Pattern marker = suppressPattern(id);
        for (PsiElement child : file.getChildren()) {
            if (child instanceof com.intellij.psi.PsiComment comment) {
                if (marker.matcher(comment.getText()).find()) {
                    return true;
                }
                continue;
            }
            // Keep scanning across leading whitespace; stop once we reach real code.
            if (child instanceof com.intellij.psi.PsiWhiteSpace) {
                continue;
            }
            break;
        }
        return false;
    }

    /**
     * True when {@code file} should be treated as MQL4. Delegates to the central {@link MqlDialect}
     * resolver so {@code .mqh} headers inherit their project's dialect instead of matching neither
     * (which used to let MQL4-only advice leak onto MQL5 headers).
     */
    protected boolean isMql4Source(@NotNull PsiFile file) {
        return MqlDialect.isMql4(file);
    }

    /** True when {@code file} should be treated as MQL5 (includes {@code .mqh} unless the project is MQL4-only). */
    protected boolean isMql5Source(@NotNull PsiFile file) {
        return MqlDialect.isMql5(file);
    }

    /**
     * The file's top-level children followed by every function defined or declared inside a class or
     * struct body, nested classes included. Inspections that check function bodies iterate this
     * instead of {@code file.getChildren()} so a method written in the class body is checked like
     * a top-level function or an out-of-line {@code CFoo::Method}. Only functions are added: member
     * fields stay out, so global-variable checks are unaffected.
     */
    @NotNull
    protected static List<PsiElement> childrenAndClassMethods(@NotNull PsiFile file) {
        List<PsiElement> result = new ArrayList<>();
        addDeclarations(file.getChildren(), result);
        return result;
    }

    /** File-level declarations plus class methods, descending into namespace bodies. */
    private static void addDeclarations(@NotNull PsiElement[] children, @NotNull List<PsiElement> result) {
        for (PsiElement child : children) {
            if (child instanceof MQL4NamespaceElement namespace) {
                addDeclarations(namespace.getDeclarations(), result);
                continue;
            }
            result.add(child);
            if (child instanceof MQL4ClassElement) {
                addClassMethods(child.getNode(), result);
            }
        }
    }

    private static void addClassMethods(@NotNull ASTNode cls, @NotNull List<PsiElement> result) {
        ASTNode inner = cls.findChildByType(MQL4Elements.CLASS_INNER_BLOCK);
        if (inner == null) return;
        for (ASTNode n = inner.getFirstChildNode(); n != null; n = n.getTreeNext()) {
            if (n.getPsi() instanceof MQL4FunctionElement) {
                result.add(n.getPsi());
            } else if (n.getElementType() == MQL4Elements.CLASS) {
                addClassMethods(n, result);
            }
        }
    }

    /** True for a function written at file level (including an out-of-line {@code CFoo::Method}). */
    protected static boolean isTopLevel(@NotNull MQL4FunctionElement function) {
        return function.getParent() instanceof PsiFile;
    }

    @NotNull
    protected List<MQL4FunctionElement> findFunctions(@NotNull PsiFile file) {
        List<MQL4FunctionElement> result = new ArrayList<>();
        for (PsiElement child : file.getChildren()) {
            if (child instanceof MQL4FunctionElement func) {
                result.add(func);
            }
        }
        return result;
    }

    @NotNull
    protected List<MQL4FunctionElement> findFunctionsByName(@NotNull PsiFile file, @NotNull String name) {
        List<MQL4FunctionElement> result = new ArrayList<>();
        for (PsiElement child : file.getChildren()) {
            if (child instanceof MQL4FunctionElement func && name.equals(func.getFunctionName())) {
                result.add(func);
            }
        }
        return result;
    }

    @NotNull
    protected List<MQL4ClassElement> findClassElements(@NotNull PsiFile file) {
        List<MQL4ClassElement> result = new ArrayList<>();
        for (PsiElement child : file.getChildren()) {
            if (child instanceof MQL4ClassElement cls) {
                result.add(cls);
            }
        }
        return result;
    }

    @NotNull
    protected List<PsiElement> findTopLevelVarDeclarations(@NotNull PsiFile file) {
        List<PsiElement> result = new ArrayList<>();
        for (PsiElement child : file.getChildren()) {
            ProgressManager.checkCanceled();
            if (child.getNode().getElementType() == MQL4Elements.VAR_DECLARATION_STATEMENT) {
                result.add(child);
            }
        }
        return result;
    }

    @Nullable
    protected ASTNode findBracketsBlock(@NotNull PsiElement function) {
        return function.getNode().findChildByType(MQL4Elements.BRACKETS_BLOCK);
    }

    @NotNull
    protected ProblemDescriptor createProblem(@NotNull InspectionManager manager,
                                              @NotNull PsiElement element,
                                              @NotNull String message) {
        return createProblem(manager, element, message, true);
    }

    @NotNull
    protected ProblemDescriptor createProblem(@NotNull InspectionManager manager,
                                              @NotNull PsiElement element,
                                              @NotNull String message,
                                              boolean onTheFly) {
        return manager.createProblemDescriptor(element, element, message,
                ProblemHighlightType.GENERIC_ERROR_OR_WARNING, onTheFly);
    }

    /**
     * Error-or-warning variant carrying one or more {@link LocalQuickFix}es (onTheFly always true —
     * the fixes are only meaningful for the interactive/editor case).
     */
    @NotNull
    protected ProblemDescriptor createProblem(@NotNull InspectionManager manager,
                                              @NotNull PsiElement element,
                                              @NotNull String message,
                                              @NotNull LocalQuickFix... fixes) {
        return manager.createProblemDescriptor(element, element, message,
                ProblemHighlightType.GENERIC_ERROR_OR_WARNING, true, fixes);
    }

    @NotNull
    protected ProblemDescriptor createWarning(@NotNull InspectionManager manager,
                                              @NotNull PsiElement element,
                                              @NotNull String message) {
        return createWarning(manager, element, message, true);
    }

    @NotNull
    protected ProblemDescriptor createWarning(@NotNull InspectionManager manager,
                                              @NotNull PsiElement element,
                                              @NotNull String message,
                                              boolean onTheFly) {
        return manager.createProblemDescriptor(element, element, message,
                ProblemHighlightType.WARNING, onTheFly);
    }

    /**
     * Warning variant carrying one or more {@link LocalQuickFix}es (onTheFly always true — the
     * fixes are only meaningful for the interactive/editor case).
     */
    @NotNull
    protected ProblemDescriptor createWarning(@NotNull InspectionManager manager,
                                              @NotNull PsiElement element,
                                              @NotNull String message,
                                              @NotNull LocalQuickFix... fixes) {
        return manager.createProblemDescriptor(element, element, message,
                ProblemHighlightType.WARNING, true, fixes);
    }

    @NotNull
    protected ProblemDescriptor createWeakWarning(@NotNull InspectionManager manager,
                                                  @NotNull PsiElement element,
                                                  @NotNull String message) {
        return createWeakWarning(manager, element, message, true);
    }

    @NotNull
    protected ProblemDescriptor createWeakWarning(@NotNull InspectionManager manager,
                                                  @NotNull PsiElement element,
                                                  @NotNull String message,
                                                  boolean onTheFly) {
        return manager.createProblemDescriptor(element, element, message,
                ProblemHighlightType.WEAK_WARNING, onTheFly);
    }

    /**
     * Weak-warning variant carrying one or more {@link LocalQuickFix}es (onTheFly always true —
     * the fixes are only meaningful for the interactive/editor case).
     */
    @NotNull
    protected ProblemDescriptor createWeakWarning(@NotNull InspectionManager manager,
                                                  @NotNull PsiElement element,
                                                  @NotNull String message,
                                                  @NotNull LocalQuickFix... fixes) {
        return manager.createProblemDescriptor(element, element, message,
                ProblemHighlightType.WEAK_WARNING, true, fixes);
    }

    /** Weak-warning variant carrying {@link LocalQuickFix}es that keeps the caller's {@code onTheFly}. */
    @NotNull
    protected ProblemDescriptor createWeakWarning(@NotNull InspectionManager manager,
                                                  @NotNull PsiElement element,
                                                  @NotNull String message,
                                                  boolean onTheFly,
                                                  @NotNull LocalQuickFix... fixes) {
        return manager.createProblemDescriptor(element, element, message,
                ProblemHighlightType.WEAK_WARNING, onTheFly, fixes);
    }

    protected boolean isEventHandler(@NotNull MQL4FunctionElement function) {
        // a method named OnTick in a class body is not the terminal's event handler
        return isTopLevel(function) && MQL5_EVENT_HANDLERS.contains(function.getFunctionName());
    }

    @Nullable
    protected ASTNode getReturnTypeNode(@NotNull MQL4FunctionElement function) {
        ASTNode node = function.getNode();
        ASTNode lParen = node.findChildByType(MQL4Elements.L_ROUND_BRACKET);
        if (lParen == null) return null;
        ASTNode current = node.getFirstChildNode();
        while (current != null && current != lParen) {
            if (MQL4TokenSets.DATA_TYPES.contains(current.getElementType())) {
                return current;
            }
            current = current.getTreeNext();
        }
        return null;
    }

    @NotNull
    protected List<ASTNode> getFunctionArgs(@NotNull MQL4FunctionElement function) {
        List<ASTNode> args = new ArrayList<>();
        ASTNode argsList = function.getNode().findChildByType(MQL4Elements.FUNCTION_ARGS_LIST);
        if (argsList == null) return args;
        ASTNode child = argsList.getFirstChildNode();
        while (child != null) {
            if (child.getElementType() == MQL4Elements.FUNCTION_ARG) {
                args.add(child);
            }
            child = child.getTreeNext();
        }
        return args;
    }

    protected boolean hasChildOfType(@NotNull ASTNode parent, @NotNull IElementType type) {
        return parent.findChildByType(type) != null;
    }

    protected boolean isInputVariable(@NotNull PsiElement varDecl) {
        ASTNode node = varDecl.getNode();
        ASTNode child = node.getFirstChildNode();
        while (child != null) {
            if (child.getElementType() == MQL4Elements.INPUT_KEYWORD) {
                return true;
            }
            child = child.getTreeNext();
        }
        return false;
    }

    protected boolean isStaticVariable(@NotNull PsiElement varDecl) {
        ASTNode node = varDecl.getNode();
        ASTNode child = node.getFirstChildNode();
        while (child != null) {
            if (child.getElementType() == MQL4Elements.STATIC_KEYWORD) {
                return true;
            }
            child = child.getTreeNext();
        }
        return false;
    }

    protected boolean isExternVariable(@NotNull PsiElement varDecl) {
        ASTNode node = varDecl.getNode();
        ASTNode child = node.getFirstChildNode();
        while (child != null) {
            if (child.getElementType() == MQL4Elements.EXTERN_KEYWORD) {
                return true;
            }
            child = child.getTreeNext();
        }
        return false;
    }

    /**
     * Every declared name of a {@code VAR_DECLARATION_STATEMENT}, in order: {@code int a, b=1, *c;}
     * gives a, b, c. Empty when the statement has no definition list.
     */
    @NotNull
    protected List<String> getVariableNames(@NotNull PsiElement varDecl) {
        List<String> names = new ArrayList<>();
        ASTNode defList = varDecl.getNode().findChildByType(MQL4Elements.VAR_DEFINITION_LIST);
        if (defList == null) return names;
        for (ASTNode def = defList.getFirstChildNode(); def != null; def = def.getTreeNext()) {
            if (def.getElementType() != MQL4Elements.VAR_DEFINITION) continue;
            ASTNode id = def.findChildByType(MQL4Elements.IDENTIFIER);
            if (id != null) names.add(id.getText());
        }
        return names;
    }

    @Nullable
    protected String getVariableName(@NotNull PsiElement varDecl) {
        ASTNode defList = varDecl.getNode().findChildByType(MQL4Elements.VAR_DEFINITION_LIST);
        if (defList == null) return null;
        ASTNode def = defList.findChildByType(MQL4Elements.VAR_DEFINITION);
        if (def == null) return null;
        ASTNode id = def.findChildByType(MQL4Elements.IDENTIFIER);
        return id != null ? id.getText() : null;
    }

    protected boolean hasPreprocessorProperty(@NotNull PsiFile file, @NotNull String propertyName) {
        for (PsiElement child : file.getChildren()) {
            if (child.getNode().getElementType() == MQL4Elements.PREPROCESSOR_PROPERTY_BLOCK) {
                String text = child.getText();
                if (text.contains(propertyName)) {
                    return true;
                }
            }
        }
        return false;
    }

    protected boolean bracketBlockIsEmpty(@NotNull ASTNode bracketsBlock) {
        // Token-based check (no full-block getText() copy). A block with only comments counts as
        // empty — appropriate for "the handler does no real work".
        return StatementAst.codeBlockIsEmpty(bracketsBlock);
    }
}

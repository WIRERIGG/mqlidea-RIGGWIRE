/*
 * Copyright (c) 2026.  Lime Mojito Pty Ltd, Investflow.ru.
 * Modified 2026 by RIGGWIRE Trading Systems (fork; see git history for changes).
 * This code is copyright under GPL3.  Please refer to the LICENSE.txt file in the base of this code repository.
 */

package com.limemojito.oss.mql.inspection;

import com.intellij.codeInsight.intention.preview.IntentionPreviewInfo;
import com.intellij.codeInspection.LocalQuickFix;
import com.intellij.codeInspection.ProblemDescriptor;
import com.intellij.lang.ASTNode;
import com.intellij.openapi.editor.Document;
import com.intellij.openapi.project.Project;
import com.intellij.psi.PsiDocumentManager;
import com.intellij.psi.PsiElement;
import com.intellij.psi.util.PsiTreeUtil;
import com.limemojito.oss.mql.MQL4FileType;
import com.limemojito.oss.mql.psi.MQL4Elements;
import com.limemojito.oss.mql.psi.impl.MQL4FunctionElement;
import org.jetbrains.annotations.NotNull;
import org.jetbrains.annotations.Nullable;

/**
 * Quick fix for {@link MissingTradeContextCheckInspection} (spec 005, D2): inserts
 * {@code if(!IsTradeAllowed() || IsTradeContextBusy()) return;} before the statement of the function's own
 * body that holds the first trade call. Placing it before that outer statement, never inside it, keeps it
 * out from between an {@code if} and its body and from before a {@code case} label, and one guard covers
 * trade calls in every branch below it. It is inserted at the statement's own offset, so on a one-line
 * function it stays inside the braces.
 * <p>
 * Attached only to {@code void} functions: any other return would need an invented value. The guard
 * returns early, so work after it in the function is skipped while trading is unavailable.
 */
final class TradeContextGuardFix implements LocalQuickFix {

    static final String GUARD = "if(!IsTradeAllowed() || IsTradeContextBusy()) return;";

    @NotNull
    @Override
    public String getName() {
        return "Return before trading while the trade context is unavailable";
    }

    @NotNull
    @Override
    public String getFamilyName() {
        return getName();
    }

    /** The child of the function's own body block that contains {@code element}, or null. */
    @Nullable
    private static ASTNode outerStatement(@Nullable PsiElement element) {
        if (element == null || !element.isValid()) return null;
        MQL4FunctionElement function = PsiTreeUtil.getParentOfType(element, MQL4FunctionElement.class, false);
        if (function == null) return null;
        ASTNode body = function.getNode().findChildByType(MQL4Elements.BRACKETS_BLOCK);
        if (body == null) return null;
        for (ASTNode n = element.getNode(); n != null; n = n.getTreeParent()) {
            if (n.getTreeParent() == body) return n;
        }
        return null;
    }

    /** What goes at the statement's start: the guard on its own line when the statement starts its line. */
    @NotNull
    private static String insertion(@NotNull CharSequence text, int statementStart) {
        int lineStart = statementStart;
        while (lineStart > 0 && text.charAt(lineStart - 1) != '\n') lineStart--;
        String before = text.subSequence(lineStart, statementStart).toString();
        return before.isBlank() ? GUARD + "\n" + before : GUARD + " ";
    }

    @Override
    public void applyFix(@NotNull Project project, @NotNull ProblemDescriptor descriptor) {
        PsiElement element = descriptor.getPsiElement();
        ASTNode statement = outerStatement(element);
        if (statement == null) return;
        Document doc = PsiDocumentManager.getInstance(project).getDocument(element.getContainingFile());
        if (doc == null) return;
        int at = statement.getStartOffset();
        doc.insertString(at, insertion(doc.getCharsSequence(), at));
        PsiDocumentManager.getInstance(project).commitDocument(doc);
    }

    @NotNull
    @Override
    public IntentionPreviewInfo generatePreview(@NotNull Project project, @NotNull ProblemDescriptor descriptor) {
        PsiElement element = descriptor.getPsiElement();
        ASTNode statement = outerStatement(element);
        if (statement == null) return IntentionPreviewInfo.EMPTY;
        CharSequence text = element.getContainingFile().getViewProvider().getContents();
        String original = statement.getText();
        return new IntentionPreviewInfo.CustomDiff(MQL4FileType.INSTANCE, original,
                insertion(text, statement.getStartOffset()) + original);
    }
}

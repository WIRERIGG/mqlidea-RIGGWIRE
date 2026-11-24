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
import com.limemojito.oss.mql.MQL4FileType;
import com.limemojito.oss.mql.psi.MQL4Elements;
import org.jetbrains.annotations.NotNull;
import org.jetbrains.annotations.Nullable;

/**
 * Quick fix for {@link OrderSelectUncheckedInspection} (spec 005, D1): turns the bare
 * {@code OrderSelect(...);} into {@code if(!OrderSelect(...)) continue;}, so a failed selection skips the
 * order instead of reading stale order data.
 * <p>
 * Offered only when {@link #canContinue} holds: the nearest enclosing loop is a {@code for} whose header
 * has an update clause. A {@code while}/{@code do} body (or a {@code for(;;)}) usually advances its own
 * counter at the end, and {@code continue} would skip that advance and hang the event handler. Every other
 * shape gets {@link WrapCallInFailureCheckFix}'s logged check instead.
 */
final class SkipOrderOnSelectFailureFix implements LocalQuickFix {

    @NotNull
    @Override
    public String getName() {
        return "Skip the order if OrderSelect() fails";
    }

    @NotNull
    @Override
    public String getFamilyName() {
        return getName();
    }

    /**
     * True when {@code continue} is safe for {@code statement}: its nearest enclosing loop, searched no further
     * than {@code functionBody}, is a {@code for} with a non-empty update clause.
     */
    static boolean canContinue(@NotNull ASTNode statement, @NotNull ASTNode functionBody) {
        for (ASTNode n = statement.getTreeParent(); n != null && n != functionBody; n = n.getTreeParent()) {
            if (StatementAst.LOOP_STATEMENTS.contains(n.getElementType())) {
                return n.getElementType() == MQL4Elements.FOR_STATEMENT && hasUpdateClause(n);
            }
        }
        return false;
    }

    /**
     * True when a {@code for} header has something after its second separator. The parser wraps each header
     * {@code ;} outside a declared init as an {@code EMPTY_STATEMENT} (a declared init holds its own {@code ;}),
     * so the separator is the last such child. Node-based, so a {@code ";"} string literal can't miscount it.
     */
    static boolean hasUpdateClause(@NotNull ASTNode forStatement) {
        ASTNode header = StatementAst.findConditionBlock(forStatement);
        if (header == null) return false;
        ASTNode separator = null;
        for (ASTNode child = header.getFirstChildNode(); child != null; child = child.getTreeNext()) {
            if (child.getElementType() == MQL4Elements.EMPTY_STATEMENT || child.getElementType() == MQL4Elements.SEMICOLON) {
                separator = child;
            }
        }
        if (separator == null) return false; // malformed header: not safe to assume it advances
        for (ASTNode n = separator.getTreeNext(); n != null; n = n.getTreeNext()) {
            if (n.getElementType() == MQL4Elements.R_ROUND_BRACKET) return false;
            if (!StatementAst.isTrivia(n)) return true;
        }
        return false;
    }

    @Nullable
    private static ASTNode statementFor(@Nullable PsiElement element) {
        if (element == null || !element.isValid()) return null;
        ASTNode node = element.getNode();
        return node != null && node.getElementType() == MQL4Elements.EXPRESSION_STATEMENT ? node : null;
    }

    @NotNull
    private static String rewrite(@NotNull String statementText) {
        String expr = statementText.endsWith(";") ? statementText.substring(0, statementText.length() - 1).trim() : statementText.trim();
        return "if(!" + expr + ") continue;";
    }

    @Override
    public void applyFix(@NotNull Project project, @NotNull ProblemDescriptor descriptor) {
        PsiElement element = descriptor.getPsiElement();
        ASTNode statement = statementFor(element);
        if (statement == null) return;
        Document doc = PsiDocumentManager.getInstance(project).getDocument(element.getContainingFile());
        if (doc == null) return;
        doc.replaceString(statement.getStartOffset(), statement.getTextRange().getEndOffset(), rewrite(statement.getText()));
        PsiDocumentManager.getInstance(project).commitDocument(doc);
    }

    @NotNull
    @Override
    public IntentionPreviewInfo generatePreview(@NotNull Project project, @NotNull ProblemDescriptor descriptor) {
        ASTNode statement = statementFor(descriptor.getPsiElement());
        if (statement == null) return IntentionPreviewInfo.EMPTY;
        return new IntentionPreviewInfo.CustomDiff(MQL4FileType.INSTANCE, statement.getText(), rewrite(statement.getText()));
    }
}

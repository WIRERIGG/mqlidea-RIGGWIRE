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
 * Quick fix for {@link MissingRefreshRatesInspection} (spec 005, D3): inserts {@code RefreshRates();} as the
 * first statement of the innermost loop that reads Bid/Ask, found by the inspection's own
 * {@link MissingRefreshRatesInspection#stalePriceLoopBody}. Offered only when that loop body is a braced
 * block: inserting into a brace-less body would change what the loop repeats.
 */
final class RefreshRatesInLoopFix implements LocalQuickFix {

    private static final String CALL = "RefreshRates();";

    @NotNull
    @Override
    public String getName() {
        return "Call RefreshRates() at the start of the loop";
    }

    @NotNull
    @Override
    public String getFamilyName() {
        return getName();
    }

    /** The braced loop body to insert into, or null when the code no longer has that shape. */
    @Nullable
    private static ASTNode targetBlock(@Nullable PsiElement element) {
        if (element == null || !element.isValid()) return null;
        MQL4FunctionElement function = PsiTreeUtil.getParentOfType(element, MQL4FunctionElement.class, false);
        if (function == null) return null;
        ASTNode body = function.getNode().findChildByType(MQL4Elements.BRACKETS_BLOCK);
        if (body == null) return null;
        ASTNode loopBody = MissingRefreshRatesInspection.stalePriceLoopBody(body);
        return StatementAst.isCodeBlock(loopBody) ? loopBody : null;
    }

    /** Text to insert right after the block's opening brace: on its own line when the brace ends its line. */
    @NotNull
    private static String insertion(@NotNull CharSequence text, @NotNull ASTNode block) {
        ASTNode brace = block.getFirstChildNode();
        int afterBrace = brace.getTextRange().getEndOffset();
        int i = afterBrace;
        while (i < text.length() && (text.charAt(i) == ' ' || text.charAt(i) == '\t')) i++;
        boolean braceEndsLine = i >= text.length() || text.charAt(i) == '\n' || text.charAt(i) == '\r';
        if (!braceEndsLine) {
            return " " + CALL;
        }
        return "\n" + bodyIndent(text, block, brace) + CALL;
    }

    /** Indent of the block's first statement when it starts its own line, else the brace line's indent + 3. */
    @NotNull
    private static String bodyIndent(@NotNull CharSequence text, @NotNull ASTNode block, @NotNull ASTNode brace) {
        for (ASTNode child = brace.getTreeNext(); child != null; child = child.getTreeNext()) {
            if (StatementAst.isTrivia(child)) continue;
            if (child.getElementType() == MQL4Elements.R_CURLY_BRACKET) break;
            String before = lineBefore(text, child.getTextRange().getStartOffset());
            if (before.isBlank()) return before;
            break;
        }
        return leadingWhitespace(lineBefore(text, brace.getTextRange().getStartOffset())) + "   ";
    }

    @NotNull
    private static String lineBefore(@NotNull CharSequence text, int offset) {
        int start = offset;
        while (start > 0 && text.charAt(start - 1) != '\n') start--;
        return text.subSequence(start, offset).toString();
    }

    @NotNull
    private static String leadingWhitespace(@NotNull String s) {
        int i = 0;
        while (i < s.length() && (s.charAt(i) == ' ' || s.charAt(i) == '\t')) i++;
        return s.substring(0, i);
    }

    @Override
    public void applyFix(@NotNull Project project, @NotNull ProblemDescriptor descriptor) {
        PsiElement element = descriptor.getPsiElement();
        ASTNode block = targetBlock(element);
        if (block == null) return;
        Document doc = PsiDocumentManager.getInstance(project).getDocument(element.getContainingFile());
        if (doc == null) return;
        int at = block.getFirstChildNode().getTextRange().getEndOffset();
        doc.insertString(at, insertion(doc.getCharsSequence(), block));
        PsiDocumentManager.getInstance(project).commitDocument(doc);
    }

    /** Document edit, so the preview is an explicit before/after of the loop body (see QuickFixPreviewTest). */
    @NotNull
    @Override
    public IntentionPreviewInfo generatePreview(@NotNull Project project, @NotNull ProblemDescriptor descriptor) {
        PsiElement element = descriptor.getPsiElement();
        ASTNode block = targetBlock(element);
        if (block == null) return IntentionPreviewInfo.EMPTY;
        CharSequence text = element.getContainingFile().getViewProvider().getContents();
        String original = block.getText();
        String modified = "{" + insertion(text, block) + original.substring(1);
        return new IntentionPreviewInfo.CustomDiff(MQL4FileType.INSTANCE, original, modified);
    }
}

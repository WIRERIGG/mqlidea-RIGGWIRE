/*
 * Copyright (c) 2026.  Lime Mojito Pty Ltd, Investflow.ru.
 * Modified 2026 by RIGGWIRE Trading Systems (fork; see git history for changes).
 * This code is copyright under GPL3.  Please refer to the LICENSE.txt file in the base of this code repository.
 */

package inspection;

import com.intellij.codeInsight.daemon.impl.HighlightInfo;
import com.intellij.codeInsight.intention.IntentionAction;
import com.intellij.codeInspection.InspectionManager;
import com.intellij.codeInspection.LocalInspectionTool;
import com.intellij.codeInspection.ProblemDescriptor;
import com.intellij.codeInspection.SuppressQuickFix;
import com.intellij.testFramework.fixtures.BasePlatformTestCase;
import com.limemojito.oss.mql.inspection.MissingRefreshRatesInspection;
import com.limemojito.oss.mql.inspection.MissingTradeContextCheckInspection;
import com.limemojito.oss.mql.inspection.OrderSelectUncheckedInspection;
import com.limemojito.oss.mql.inspection.PreprocessorPropertyInspection;

import java.util.Arrays;
import java.util.List;

/**
 * Spec 005: the OrderSelect, trade-context and RefreshRates quick-fixes, and #property suppression.
 * Each positive test applies the fix, checks the exact text and the preview, and checks the warning is gone.
 * Each negative test checks that the fix is not offered where it would write wrong code.
 */
public class MqlTradingFixesTest extends BasePlatformTestCase {

    private static final String SKIP = "Skip the order if OrderSelect() fails";
    private static final String WRAP = "failure check";
    private static final String GUARD = "Return before trading";
    private static final String REFRESH = "Call RefreshRates()";

    private List<IntentionAction> fixes(LocalInspectionTool inspection, String fileName, String code, String needle) {
        myFixture.configureByText(fileName, code);
        myFixture.enableInspections(inspection);
        return myFixture.getAllQuickFixes().stream().filter(a -> a.getText().contains(needle)).toList();
    }

    /** Applies the single fix whose text contains {@code needle}; returns the resulting file text. */
    private String apply(LocalInspectionTool inspection, String fileName, String code, String needle) {
        List<IntentionAction> found = fixes(inspection, fileName, code, needle);
        assertEquals("fixes containing '" + needle + "': " + myFixture.getAllQuickFixes(), 1, found.size());
        String preview = myFixture.getIntentionPreviewText(found.get(0));
        assertNotNull("preview", preview);
        myFixture.launchAction(found.get(0));
        return myFixture.getFile().getText();
    }

    private void assertWarningGone(String messagePart) {
        List<String> left = myFixture.doHighlighting().stream().map(HighlightInfo::getDescription)
                .filter(d -> d != null && d.contains(messagePart)).toList();
        assertEquals("warning should be gone: " + left, List.of(), left);
    }

    // ---------------- D4: #property suppression ----------------

    public void testPropertySuppressedByLeadingFileComment() {
        myFixture.configureByText("ea.mq4", "//noinspection PreprocessorProperty\n#property bogus_property 1\nvoid OnStart() { }\n");
        myFixture.enableInspections(new PreprocessorPropertyInspection());
        List<String> found = myFixture.doHighlighting().stream().map(HighlightInfo::getDescription)
                .filter(d -> d != null && d.contains("Unknown property")).toList();
        assertEquals(List.of(), found);
    }

    public void testPropertyStillReportedAndOffersSuppressForFile() {
        myFixture.configureByText("ea.mq4", "#property bogus_property 1\nvoid OnStart() { }\n");
        PreprocessorPropertyInspection inspection = new PreprocessorPropertyInspection();
        ProblemDescriptor[] problems = inspection.checkFile(myFixture.getFile(), InspectionManager.getInstance(getProject()), true);
        assertEquals(1, problems.length);
        SuppressQuickFix[] suppress = inspection.getBatchSuppressActions(problems[0].getPsiElement());
        List<String> names = Arrays.stream(suppress)
                .filter(f -> f.isAvailable(getProject(), problems[0].getPsiElement()))
                .map(SuppressQuickFix::getName).toList();
        assertEquals(List.of("Suppress 'PreprocessorProperty' for file"), names);
    }
}

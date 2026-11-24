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
    // ---------------- D3: RefreshRates ----------------

    public void testRefreshRatesFirstInTheLoopBlock() {
        String text = apply(new MissingRefreshRatesInspection(), "ea.mq4", """
                void OnTick()
                  {
                   for(int i = 0; i < 3; i++)
                     {
                      double p = Bid;
                      Print(p);
                     }
                  }
                """, REFRESH);
        assertTrue(text, text.contains("     {\n      RefreshRates();\n      double p = Bid;"));
        assertWarningGone("RefreshRates()");
    }

    public void testRefreshRatesInlineBlockAndInnermostLoop() {
        String inline = apply(new MissingRefreshRatesInspection(), "ea.mq4",
                "void OnTick() { while(true) { double p = Ask; if(p > 1) break; } }\n", REFRESH);
        assertTrue(inline, inline.contains("while(true) { RefreshRates(); double p = Ask;"));

        String nested = apply(new MissingRefreshRatesInspection(), "ea.mq4", """
                void OnTick()
                  {
                   for(int i = 0; i < 3; i++)
                     {
                      double a = Ask;
                      for(int j = 0; j < 3; j++)
                        {
                         double b = Bid;
                        }
                     }
                  }
                """, REFRESH);
        assertTrue(nested, nested.contains("        {\n         RefreshRates();\n         double b = Bid;"));
        assertEquals(nested, 1, nested.split("RefreshRates", -1).length - 1);
    }

    /** Tripwire F3: a brace-less loop body is reported but gets no fix. */
    public void testNoRefreshRatesFixForBracelessLoop() {
        myFixture.configureByText("ea.mq4", "void OnTick() { double p; for(int i = 0; i < 3; i++) p = Bid; Print(p); }\n");
        myFixture.enableInspections(new MissingRefreshRatesInspection());
        List<String> warnings = myFixture.doHighlighting().stream().map(HighlightInfo::getDescription)
                .filter(d -> d != null && d.contains("RefreshRates()")).toList();
        assertEquals(1, warnings.size());
        assertEquals(List.of(), myFixture.getAllQuickFixes().stream().filter(a -> a.getText().contains(REFRESH)).toList());
    }

    // ---------------- D1: OrderSelect ----------------

    public void testOrderSelectInForLoopSkipsTheOrder() {
        String text = apply(new OrderSelectUncheckedInspection(), "ea.mq4", """
                void OnTick()
                  {
                   for(int i = OrdersTotal() - 1; i >= 0; i--)
                     {
                      OrderSelect(i, SELECT_BY_POS, MODE_TRADES);
                      Print(OrderTicket());
                     }
                  }
                """, SKIP);
        assertTrue(text, text.contains("      if(!OrderSelect(i, SELECT_BY_POS, MODE_TRADES)) continue;\n      Print(OrderTicket());"));
        assertWarningGone("OrderSelect() result ignored");
    }

    public void testOrderSelectWithExpressionInitAndCallUpdateSkips() {
        String text = apply(new OrderSelectUncheckedInspection(), "ea.mq4", """
                int i;
                void Next(int &k) { k++; }
                void OnTick() { for(i = 0; i < OrdersTotal(); Next(i)) { OrderSelect(i, SELECT_BY_POS); } }
                """, SKIP);
        assertTrue(text, text.contains("{ if(!OrderSelect(i, SELECT_BY_POS)) continue; }"));
    }

    public void testOrderSelectInForWithSemicolonStringInHeaderSkips() {
        String text = apply(new OrderSelectUncheckedInspection(), "ea.mq4", """
                void OnTick() { for(string s = ";"; StringLen(s) < 3; s = s + ";") { OrderSelect(0, SELECT_BY_POS); } }
                """, SKIP);
        assertTrue(text, text.contains("if(!OrderSelect(0, SELECT_BY_POS)) continue;"));
    }

    public void testOrderSelectInBracelessForStaysOneStatement() {
        String text = apply(new OrderSelectUncheckedInspection(), "ea.mq4",
                "void OnTick() { for(int i = 0; i < 3; i++) OrderSelect(i, SELECT_BY_POS); }\n", SKIP);
        assertTrue(text, text.contains("for(int i = 0; i < 3; i++) if(!OrderSelect(i, SELECT_BY_POS)) continue; }"));
    }

    public void testOrderSelectInSwitchInsideForSkips() {
        String text = apply(new OrderSelectUncheckedInspection(), "ea.mq4", """
                void OnTick()
                  {
                   for(int i = 0; i < 3; i++)
                      switch(i)
                        {
                         case 1:
                            OrderSelect(i, SELECT_BY_POS);
                            break;
                        }
                  }
                """, SKIP);
        assertTrue(text, text.contains("case 1:\n            if(!OrderSelect(i, SELECT_BY_POS)) continue;\n            break;"));
    }

    /** Tripwire F1: continue in these loops would skip the counter advance and hang OnTick. */
    public void testOrderSelectNeverUsesContinueWhereItCouldHang() {
        String[] loops = {
                "void OnTick() { int i = 0; while(i < 3) { OrderSelect(i, SELECT_BY_POS); i++; } }\n",
                "void OnTick() { int i = 0; do { OrderSelect(i, SELECT_BY_POS); i++; } while(i < 3); }\n",
                "void OnTick() { for(;;) { OrderSelect(0, SELECT_BY_POS); break; } }\n",
                "void OnTick() { int i; for(i = 0; i < 3;) { OrderSelect(i, SELECT_BY_POS); i++; } }\n",
                "void OnTick() { for(int j = 0; j < 2; j++) { int i = 0; while(i < 3) { OrderSelect(i, SELECT_BY_POS); i++; } } }\n",
        };
        for (String code : loops) {
            assertEquals(code, List.of(), fixes(new OrderSelectUncheckedInspection(), "ea.mq4", code, SKIP));
            String text = apply(new OrderSelectUncheckedInspection(), "ea.mq4", code, WRAP);
            assertFalse(code + " -> " + text, text.contains("continue"));
            assertTrue(text, text.contains("if(!OrderSelect("));
        }
    }

    public void testOrderSelectOutsideAnyLoopIsLogged() {
        String text = apply(new OrderSelectUncheckedInspection(), "ea.mq4", """
                void OnTick()
                  {
                   OrderSelect(12345, SELECT_BY_TICKET);
                   Print(OrderLots());
                  }
                """, WRAP);
        assertTrue(text, text.contains("   if(!OrderSelect(12345, SELECT_BY_TICKET))\n      Print(__FUNCTION__, \": OrderSelect failed, error \", GetLastError());\n   Print(OrderLots());"));
        assertWarningGone("OrderSelect() result ignored");
    }

    // ---------------- D2: trade-context guard ----------------

    public void testGuardBeforeTheTradeStatementInVoidHandler() {
        String text = apply(new MissingTradeContextCheckInspection(), "ea.mq4", """
                void OnTick()
                  {
                   Print("tick");
                   int t = OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0);
                  }
                """, GUARD);
        assertTrue(text, text.contains("   Print(\"tick\");\n   if(!IsTradeAllowed() || IsTradeContextBusy()) return;\n   int t = OrderSend("));
        assertWarningGone("trade context may be busy");
    }

    /** Tripwire F6: on a one-line function the guard must land inside the braces. */
    public void testGuardInsideOneLineFunctionAndOneLineMethod() {
        String text = apply(new MissingTradeContextCheckInspection(), "ea.mq4",
                "void OnTick(){ OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0); }\n", GUARD);
        assertEquals("void OnTick(){ if(!IsTradeAllowed() || IsTradeContextBusy()) return; OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0); }\n", text);

        String method = apply(new MissingTradeContextCheckInspection(), "ea.mq4",
                "class CTrader\n  {\npublic:\n   void Close() { OrderClose(1, 0.1, Bid, 3); }\n  };\n", GUARD);
        assertTrue(method, method.contains("void Close() { if(!IsTradeAllowed() || IsTradeContextBusy()) return; OrderClose(1, 0.1, Bid, 3); }"));
    }

    public void testGuardInOutOfLineMethod() {
        String text = apply(new MissingTradeContextCheckInspection(), "ea.mq4", """
                class CTrader { public: void Open(); };
                void CTrader::Open()
                  {
                   OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0);
                  }
                """, GUARD);
        assertTrue(text, text.contains("  {\n   if(!IsTradeAllowed() || IsTradeContextBusy()) return;\n   OrderSend("));
    }

    /** Tripwire F2: any non-void return would need an invented value. */
    public void testNoGuardForNonVoidFunctionsOrConstructors() {
        String[] codes = {
                "bool Buy() { return OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0) > 0; }\n",
                "int Buy() { return OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0); }\n",
                "double Buy() { OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0); return 0; }\n",
                "class CBuy { public: CBuy() { OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0); } };\n",
        };
        for (String code : codes) {
            assertEquals(code, List.of(), fixes(new MissingTradeContextCheckInspection(), "ea.mq4", code, GUARD));
        }
    }

    /** Tripwire F5: never between an if and its body, never before a case label; one guard covers both arms. */
    public void testGuardGoesBeforeTheOuterFunctionBodyStatement() {
        String bracelessIf = apply(new MissingTradeContextCheckInspection(), "ea.mq4", """
                void OnTick()
                  {
                   if(Bars > 10)
                      OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0);
                  }
                """, GUARD);
        assertTrue(bracelessIf, bracelessIf.contains("   if(!IsTradeAllowed() || IsTradeContextBusy()) return;\n   if(Bars > 10)\n      OrderSend("));

        String switchCase = apply(new MissingTradeContextCheckInspection(), "ea.mq4", """
                void OnTick()
                  {
                   int s = 1;
                   switch(s)
                     {
                      case 1: OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0); break;
                     }
                  }
                """, GUARD);
        assertTrue(switchCase, switchCase.contains("   int s = 1;\n   if(!IsTradeAllowed() || IsTradeContextBusy()) return;\n   switch(s)"));

        String ifElse = apply(new MissingTradeContextCheckInspection(), "ea.mq4", """
                void OnTick()
                  {
                   if(Bars > 10) { OrderSend(Symbol(), OP_BUY, 0.1, Ask, 3, 0, 0); }
                   else { OrderClose(1, 0.1, Bid, 3); }
                  }
                """, GUARD);
        assertTrue(ifElse, ifElse.contains("   if(!IsTradeAllowed() || IsTradeContextBusy()) return;\n   if(Bars > 10) {"));
    }
}

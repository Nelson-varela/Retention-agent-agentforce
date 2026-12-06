/** Tests the rule engine with rules built in memory, so editing the org's rules cannot break them. */
@isTest
private class RetentionRules_Test {
    private static Retention_Rule__mdt rule(String name, Integer priority, String plan, String reason,
            Integer tenure, String type, Integer pct, Integer months) {
        return new Retention_Rule__mdt(
            DeveloperName = name, Priority__c = priority, Plan__c = plan, Reason__c = reason,
            Min_Tenure_Months__c = tenure, Offer_Type__c = type, Discount_Pct__c = pct, Duration_Months__c = months
        );
    }

    private static void useStandardRules() {
        RetentionRules.rulesOverride = new List<Retention_Rule__mdt>{
            rule('Default_Any', 90, 'Any', 'Any', 0, 'Discount', 10, 1),
            rule('Price', 20, 'Monthly', 'Price', 0, 'Discount', 30, 3),
            rule('Price_Loyal', 10, 'Monthly', 'Price', 12, 'Discount', 50, 3)
        };
    }

    @isTest
    static void picksByPriorityAndTenure() {
        useStandardRules();
        Assert.areEqual('Price', RetentionRules.choose('Monthly', 'Price', 11).ruleName);
        Assert.areEqual('Price_Loyal', RetentionRules.choose('Monthly', 'Price', 12).ruleName);
    }

    @isTest
    static void filtersByPlanAndReason() {
        useStandardRules();
        Assert.areEqual('Default_Any', RetentionRules.choose('Annual', 'Price', 24).ruleName);
        Assert.areEqual('Default_Any', RetentionRules.choose('Monthly', 'No Time', 24).ruleName);
    }

    @isTest
    static void ignoresRulesOutsideTheGuardrails() {
        RetentionRules.rulesOverride = new List<Retention_Rule__mdt>{
            rule('Too_Generous', 1, 'Any', 'Any', 0, 'Discount', 90, 3),
            rule('Long_Pause', 2, 'Any', 'Any', 0, 'Pause', null, 12),
            rule('Long_Discount', 3, 'Any', 'Any', 0, 'Discount', 20, 24),
            rule('No_Duration', 4, 'Any', 'Any', 0, 'Discount', 20, null),
            rule('No_Percent', 5, 'Any', 'Any', 0, 'Discount', null, 3),
            rule('Valid', 6, 'Any', 'Any', 0, 'Pause', null, 2)
        };
        Assert.areEqual('Valid', RetentionRules.choose('Monthly', 'Other', 0).ruleName);
    }

    @isTest
    static void alwaysHasAnOfferWithoutRules() {
        RetentionRules.rulesOverride = new List<Retention_Rule__mdt>();
        Assert.areEqual('Discount', RetentionRules.choose('Monthly', 'Other', 0).type);
        Assert.areEqual('Pause', RetentionRules.choose('Annual', 'Other', 0).type);
    }

    @isTest
    static void tiesAreDeterministic() {
        RetentionRules.rulesOverride = new List<Retention_Rule__mdt>{
            rule('B_Rule', 5, 'Any', 'Any', 0, 'Pause', null, 1),
            rule('A_Rule', 5, 'Any', 'Any', 0, 'Pause', null, 1)
        };
        Assert.areEqual('A_Rule', RetentionRules.choose('Monthly', 'Other', 0).ruleName);
    }

    @isTest
    static void normalizesReasons() {
        Assert.areEqual('Price', RetentionRules.normalizeReason(' price '));
        Assert.areEqual('No Time', RetentionRules.normalizeReason('no_time'));
        Assert.areEqual('Other', RetentionRules.normalizeReason('because'));
        Assert.areEqual('Other', RetentionRules.normalizeReason(null));
    }

    @isTest
    static void countsOnlyCompleteMonths() {
        Subscription__c sub = new Subscription__c(Start_Date__c = System.today().addMonths(-12));
        Assert.areEqual(12, RetentionEligibility.tenureMonths(sub));
        sub.Start_Date__c = System.today().addMonths(-12).addDays(1);
        Assert.areEqual(11, RetentionEligibility.tenureMonths(sub));
    }

    @isTest
    static void describesTheOffer() {
        Assert.areEqual('30% off your next 3 months', RetentionRules.describe('Discount', 30, 3));
        Assert.areEqual('Pause your plan for 1 month at no cost', RetentionRules.describe('Pause', null, 1));
    }
}

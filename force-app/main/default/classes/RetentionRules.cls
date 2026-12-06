/**
 * Chooses WHICH offer a customer gets. WHETHER they get one is decided by RetentionEligibility,
 * so a missing or broken rule can never let an eligible customer skip the offer.
 */
public with sharing class RetentionRules {
    public static final Set<String> REASONS = new Set<String>{ 'Price', 'No Time', 'Not Using', 'Technical', 'Other' };

    // Guardrails: a rule outside these limits is ignored, whoever edited it.
    private static final Integer MAX_DISCOUNT_PCT = 50;
    private static final Integer MAX_DISCOUNT_MONTHS = 12;
    private static final Integer MAX_PAUSE_MONTHS = 3;

    @TestVisible private static List<Retention_Rule__mdt> rulesOverride;

    public class Offer {
        public String ruleName;
        public String type;
        public Integer discountPct;
        public Integer months;
    }

    /** Maps free text to a known reason. Anything unknown is Other. */
    public static String normalizeReason(String raw) {
        for (String reason : REASONS) {
            if (reason.equalsIgnoreCase(raw?.trim()?.replace('_', ' '))) {
                return reason;
            }
        }
        return 'Other';
    }

    /** First valid matching rule by priority, or the default offer for the plan. */
    public static Offer choose(String plan, String reason, Integer tenureMonths) {
        Retention_Rule__mdt best;
        for (Retention_Rule__mdt rule : rules()) {
            if (matches(rule, plan, reason, tenureMonths) && isSafe(rule) && (best == null || comesFirst(rule, best))) {
                best = rule;
            }
        }
        return best == null ? fallback(plan) : toOffer(best);
    }

    /** The text is built from the numbers, so it cannot disagree with what is recorded. */
    public static String describe(String type, Integer discountPct, Integer months) {
        String period = months + (months == 1 ? ' month' : ' months');
        return type == 'Pause'
            ? 'Pause your plan for ' + period + ' at no cost'
            : discountPct + '% off your next ' + period;
    }

    private static List<Retention_Rule__mdt> rules() {
        if (rulesOverride != null) {
            return rulesOverride;
        }
        return [
            SELECT DeveloperName, Priority__c, Plan__c, Reason__c, Min_Tenure_Months__c,
                Offer_Type__c, Discount_Pct__c, Duration_Months__c
            FROM Retention_Rule__mdt
            WHERE Active__c = TRUE
            WITH SYSTEM_MODE
        ];
    }

    private static Boolean matches(Retention_Rule__mdt rule, String plan, String reason, Integer tenureMonths) {
        return (rule.Plan__c == 'Any' || rule.Plan__c == plan)
            && (rule.Reason__c == 'Any' || rule.Reason__c == reason)
            && (rule.Min_Tenure_Months__c == null || tenureMonths >= rule.Min_Tenure_Months__c);
    }

    private static Boolean isSafe(Retention_Rule__mdt rule) {
        if (rule.Duration_Months__c == null || rule.Duration_Months__c < 1) {
            return false;
        }
        if (rule.Offer_Type__c == 'Pause') {
            return rule.Duration_Months__c <= MAX_PAUSE_MONTHS;
        }
        return rule.Offer_Type__c == 'Discount'
            && rule.Discount_Pct__c > 0
            && rule.Discount_Pct__c <= MAX_DISCOUNT_PCT
            && rule.Duration_Months__c <= MAX_DISCOUNT_MONTHS;
    }

    /** Lower priority number wins. Ties are broken by name so the result is always the same. */
    private static Boolean comesFirst(Retention_Rule__mdt a, Retention_Rule__mdt b) {
        Decimal left = a.Priority__c == null ? 999 : a.Priority__c;
        Decimal right = b.Priority__c == null ? 999 : b.Priority__c;
        return left == right ? a.DeveloperName.compareTo(b.DeveloperName) < 0 : left < right;
    }

    private static Offer toOffer(Retention_Rule__mdt rule) {
        Offer offer = new Offer();
        offer.ruleName = rule.DeveloperName;
        offer.type = rule.Offer_Type__c;
        offer.discountPct = rule.Offer_Type__c == 'Discount' ? rule.Discount_Pct__c.intValue() : null;
        offer.months = rule.Duration_Months__c.intValue();
        return offer;
    }

    private static Offer fallback(String plan) {
        Offer offer = new Offer();
        offer.ruleName = 'Fallback';
        offer.type = plan == 'Annual' ? 'Pause' : 'Discount';
        offer.discountPct = plan == 'Annual' ? null : 30;
        offer.months = plan == 'Annual' ? 1 : 3;
        return offer;
    }
}

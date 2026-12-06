/** Single source of truth for who can cancel and who must get an offer first. */
public with sharing class RetentionEligibility {
    public static final Integer OFFER_VALID_HOURS = 24;
    public static final Integer ACCEPTED_COOLDOWN_DAYS = 365;

    /** Active or paused subscription per contact. An active one wins over a paused one. */
    public static Map<Id, Subscription__c> currentSubscriptions(Set<Id> contactIds) {
        Map<Id, Subscription__c> result = new Map<Id, Subscription__c>();
        for (Subscription__c s : [
            SELECT Id, Contact__c, Plan__c, Status__c, Start_Date__c, CreatedDate FROM Subscription__c
            WHERE Contact__c IN :contactIds AND Status__c IN ('Active', 'Paused')
            WITH USER_MODE
            ORDER BY CreatedDate
        ]) {
            Subscription__c known = result.get(s.Contact__c);
            if (known == null || known.Status__c != 'Active' || s.Status__c == 'Active') {
                result.put(s.Contact__c, s);
            }
        }
        return result;
    }

    /** Contacts that already accepted an offer inside the cooldown window. */
    public static Set<Id> recentlyAccepted(Set<Id> contactIds) {
        Datetime since = System.now().addDays(-ACCEPTED_COOLDOWN_DAYS);
        Set<Id> result = new Set<Id>();
        for (Retention_Offer__c o : [
            SELECT Subscription__r.Contact__c FROM Retention_Offer__c
            WHERE Subscription__r.Contact__c IN :contactIds
            AND Accepted__c = TRUE AND Presented_At__c >= :since
            WITH USER_MODE
        ]) {
            result.add(o.Subscription__r.Contact__c);
        }
        return result;
    }

    /** The rule "offer before cancel" applies only to active subscriptions outside the cooldown. */
    public static Boolean mustReceiveOffer(Subscription__c sub, Set<Id> acceptedContactIds) {
        return sub != null && sub.Status__c == 'Active' && !acceptedContactIds.contains(sub.Contact__c);
    }

    public static Integer tenureMonths(Subscription__c sub) {
        Date start = sub.Start_Date__c == null ? sub.CreatedDate.date() : sub.Start_Date__c;
        Integer months = start.monthsBetween(System.today());
        // monthsBetween ignores the day of month, so drop the month that is not complete yet.
        if (months > 0 && start.addMonths(months) > System.today()) {
            months--;
        }
        return Math.max(0, months);
    }

    /** Latest not-yet-accepted offer presented in the validity window, keyed by subscription Id. */
    public static Map<Id, Retention_Offer__c> openOffers(Set<Id> subscriptionIds) {
        Datetime since = System.now().addHours(-OFFER_VALID_HOURS);
        Map<Id, Retention_Offer__c> result = new Map<Id, Retention_Offer__c>();
        for (Retention_Offer__c o : [
            SELECT Id, Subscription__c, Type__c, Discount_Pct__c, Duration_Months__c FROM Retention_Offer__c
            WHERE Subscription__c IN :subscriptionIds
            AND Accepted__c = FALSE AND Presented_At__c >= :since
            WITH USER_MODE
            ORDER BY Presented_At__c
        ]) {
            result.put(o.Subscription__c, o);
        }
        return result;
    }
}

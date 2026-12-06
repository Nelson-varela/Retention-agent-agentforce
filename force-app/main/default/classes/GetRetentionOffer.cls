public with sharing class GetRetentionOffer {
    public class Request {
        @InvocableVariable(required=true description='Id of the verified customer Contact')
        public Id contactId;
        @InvocableVariable(description='Why the customer wants to cancel: Price, No Time, Not Using, Technical or Other')
        public String reason;
    }
    public class Result {
        @InvocableVariable(description='True if the customer has an active or paused subscription')
        public Boolean hasActiveSubscription;
        @InvocableVariable(description='True if the customer must receive a retention offer before cancelling')
        public Boolean eligible;
        @InvocableVariable(description='Offer to present to the customer, in plain words')
        public String offerDescription;
        @InvocableVariable(description='Id of the Retention_Offer__c record that was registered')
        public Id offerId;
    }

    @InvocableMethod(label='Get Retention Offer' description='For a verified customer who wants to cancel: applies the retention rules and registers the offer presented.')
    public static List<Result> run(List<Request> requests) {
        Set<Id> contactIds = new Set<Id>();
        Map<Id, String> reasons = new Map<Id, String>();
        for (Request r : requests) {
            contactIds.add(r.contactId);
            reasons.put(r.contactId, RetentionRules.normalizeReason(r.reason));
        }

        Map<Id, Subscription__c> subscriptions = RetentionEligibility.currentSubscriptions(contactIds);
        Set<Id> accepted = RetentionEligibility.recentlyAccepted(contactIds);
        Set<Id> subscriptionIds = new Set<Id>();
        for (Subscription__c s : subscriptions.values()) {
            subscriptionIds.add(s.Id);
        }
        // The first offer of the day stands: changing the reason cannot be used to shop for a better one.
        Map<Id, Retention_Offer__c> offersBySubscription = RetentionEligibility.openOffers(subscriptionIds);

        List<Retention_Offer__c> newOffers = new List<Retention_Offer__c>();
        for (Id contactId : contactIds) {
            Subscription__c sub = subscriptions.get(contactId);
            if (!RetentionEligibility.mustReceiveOffer(sub, accepted) || offersBySubscription.containsKey(sub.Id)) {
                continue;
            }
            RetentionRules.Offer chosen = RetentionRules.choose(
                sub.Plan__c, reasons.get(contactId), RetentionEligibility.tenureMonths(sub));
            Retention_Offer__c offer = new Retention_Offer__c(
                Subscription__c = sub.Id,
                Type__c = chosen.type,
                Discount_Pct__c = chosen.discountPct,
                Duration_Months__c = chosen.months,
                Reason__c = reasons.get(contactId),
                Rule__c = chosen.ruleName,
                Accepted__c = false,
                Presented_At__c = System.now()
            );
            newOffers.add(offer);
            offersBySubscription.put(sub.Id, offer);
        }
        insert as user newOffers;

        List<Result> results = new List<Result>();
        for (Request r : requests) {
            Subscription__c sub = subscriptions.get(r.contactId);
            Result res = new Result();
            res.hasActiveSubscription = sub != null;
            res.eligible = RetentionEligibility.mustReceiveOffer(sub, accepted);
            if (res.eligible) {
                Retention_Offer__c offer = offersBySubscription.get(sub.Id);
                res.offerId = offer.Id;
                res.offerDescription = RetentionRules.describe(
                    offer.Type__c, offer.Discount_Pct__c?.intValue(), offer.Duration_Months__c.intValue());
            }
            results.add(res);
        }
        return results;
    }
}

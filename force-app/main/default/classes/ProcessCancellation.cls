public with sharing class ProcessCancellation {
    public class Request {
        @InvocableVariable(required=true description='Id of the verified customer Contact')
        public Id contactId;
    }
    public class Result {
        @InvocableVariable public Boolean success;
        @InvocableVariable public String message;
    }

    @InvocableMethod(label='Process Cancellation' description='Moves the subscription to Pending Cancellation. Refused if no retention offer was presented to an eligible customer.')
    public static List<Result> run(List<Request> requests) {
        Set<Id> contactIds = new Set<Id>();
        for (Request r : requests) {
            contactIds.add(r.contactId);
        }
        // Everything is recomputed here. Nothing the LLM says about offers is trusted.
        Map<Id, Subscription__c> subscriptions = RetentionEligibility.currentSubscriptions(contactIds);
        Set<Id> accepted = RetentionEligibility.recentlyAccepted(contactIds);
        Set<Id> subscriptionIds = new Set<Id>();
        for (Subscription__c s : subscriptions.values()) {
            subscriptionIds.add(s.Id);
        }
        Map<Id, Retention_Offer__c> offers = RetentionEligibility.openOffers(subscriptionIds);

        Map<Id, Subscription__c> updates = new Map<Id, Subscription__c>();
        List<Result> results = new List<Result>();
        for (Request r : requests) {
            Result res = new Result();
            res.success = false;
            Subscription__c sub = subscriptions.get(r.contactId);
            if (sub == null) {
                res.message = 'There is no active subscription to cancel.';
            } else if (RetentionEligibility.mustReceiveOffer(sub, accepted) && !offers.containsKey(sub.Id)) {
                res.message = 'Refused: a retention offer must be presented before cancelling.';
            } else {
                updates.put(sub.Id, new Subscription__c(Id = sub.Id, Status__c = 'Pending Cancellation'));
                res.success = true;
                res.message = 'The subscription is now pending cancellation.';
            }
            results.add(res);
        }
        update as user updates.values();
        return results;
    }
}

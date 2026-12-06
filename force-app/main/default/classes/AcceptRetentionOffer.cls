public with sharing class AcceptRetentionOffer {
    public class Request {
        @InvocableVariable(required=true description='Id of the verified customer Contact')
        public Id contactId;
        @InvocableVariable(required=true description='Id of the offer that was presented')
        public Id offerId;
    }
    public class Result {
        @InvocableVariable public Boolean success;
        @InvocableVariable public String message;
    }

    @InvocableMethod(label='Accept Retention Offer' description='Records that the verified customer accepted the retention offer.')
    public static List<Result> run(List<Request> requests) {
        Set<Id> contactIds = new Set<Id>();
        Set<Id> offerIds = new Set<Id>();
        for (Request r : requests) {
            contactIds.add(r.contactId);
            offerIds.add(r.offerId);
        }
        Datetime since = System.now().addHours(-RetentionEligibility.OFFER_VALID_HOURS);
        Map<Id, Retention_Offer__c> offers = new Map<Id, Retention_Offer__c>([
            SELECT Id, Type__c, Accepted__c, Subscription__c, Subscription__r.Contact__c, Subscription__r.Status__c
            FROM Retention_Offer__c
            WHERE Id IN :offerIds AND Presented_At__c >= :since
            WITH USER_MODE
        ]);
        Set<Id> alreadyAccepted = RetentionEligibility.recentlyAccepted(contactIds);

        Map<Id, Retention_Offer__c> offerUpdates = new Map<Id, Retention_Offer__c>();
        Map<Id, Subscription__c> subscriptionUpdates = new Map<Id, Subscription__c>();
        List<Result> results = new List<Result>();
        for (Request r : requests) {
            Result res = new Result();
            Retention_Offer__c offer = offers.get(r.offerId);
            res.success = offer != null
                && offer.Subscription__r.Contact__c == r.contactId
                && offer.Subscription__r.Status__c == 'Active'
                && !offer.Accepted__c
                && !alreadyAccepted.contains(r.contactId);
            if (res.success) {
                alreadyAccepted.add(r.contactId);
                offerUpdates.put(offer.Id, new Retention_Offer__c(Id = offer.Id, Accepted__c = true));
                if (offer.Type__c == 'Pause') {
                    subscriptionUpdates.put(offer.Subscription__c,
                        new Subscription__c(Id = offer.Subscription__c, Status__c = 'Paused'));
                }
                res.message = 'Offer applied.';
            } else {
                res.message = 'There is no valid offer to accept.';
            }
            results.add(res);
        }
        update as user offerUpdates.values();
        update as user subscriptionUpdates.values();
        return results;
    }
}

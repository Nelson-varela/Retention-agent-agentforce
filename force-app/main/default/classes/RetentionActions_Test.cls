/** End-to-end rules of the actions. Uses the default offers so the org's rule records do not matter. */
@isTest
private class RetentionActions_Test {
    private static final Integer MONTHLY = 0;
    private static final Integer ANNUAL = 1;
    private static final Integer NO_SUB = 2;
    private static final Integer ACCEPTED_BEFORE = 3;

    @TestSetup
    static void setup() {
        RetentionTestAccess.grant();
        RetentionDataFactory.createCustomers(4);
    }

    // Looked up by creation order, so seed data already in the org does not matter.
    private static Id customer(Integer segment) {
        return [SELECT Id FROM Contact WHERE LastName LIKE 'Demo%' ORDER BY Email][segment].Id;
    }
    private static GetRetentionOffer.Result offerFor(Id contactId) {
        return offerFor(contactId, null);
    }
    private static GetRetentionOffer.Result offerFor(Id contactId, String reason) {
        if (RetentionRules.rulesOverride == null) {
            RetentionRules.rulesOverride = new List<Retention_Rule__mdt>();
        }
        GetRetentionOffer.Request r = new GetRetentionOffer.Request();
        r.contactId = contactId;
        r.reason = reason;
        return GetRetentionOffer.run(new List<GetRetentionOffer.Request>{ r })[0];
    }
    private static ProcessCancellation.Result cancel(Id contactId) {
        ProcessCancellation.Request r = new ProcessCancellation.Request();
        r.contactId = contactId;
        return ProcessCancellation.run(new List<ProcessCancellation.Request>{ r })[0];
    }
    private static AcceptRetentionOffer.Result accept(Id contactId, Id offerId) {
        AcceptRetentionOffer.Request r = new AcceptRetentionOffer.Request();
        r.contactId = contactId;
        r.offerId = offerId;
        return AcceptRetentionOffer.run(new List<AcceptRetentionOffer.Request>{ r })[0];
    }
    private static String statusOf(Id contactId) {
        return [SELECT Status__c FROM Subscription__c WHERE Contact__c = :contactId].Status__c;
    }

    @isTest
    static void monthlyGetsDiscountAndReusesIt() {
        GetRetentionOffer.Result first = offerFor(customer(MONTHLY));
        GetRetentionOffer.Result second = offerFor(customer(MONTHLY));
        Assert.isTrue(first.eligible);
        Assert.areEqual('30% off your next 3 months', first.offerDescription);
        Assert.areEqual(first.offerId, second.offerId);
    }

    @isTest
    static void annualGetsPauseAndAcceptingPauses() {
        Id contactId = customer(ANNUAL);
        GetRetentionOffer.Result offer = offerFor(contactId);
        Assert.isTrue(offer.offerDescription.startsWith('Pause'));
        Assert.isTrue(accept(contactId, offer.offerId).success);
        Assert.areEqual('Paused', statusOf(contactId));
        Assert.isFalse(accept(contactId, offer.offerId).success, 'cannot accept twice');
    }

    @isTest
    static void cannotAcceptSomeoneElsesOffer() {
        GetRetentionOffer.Result offer = offerFor(customer(MONTHLY));
        Assert.isFalse(accept(customer(ANNUAL), offer.offerId).success);
    }

    @isTest
    static void noSubscriptionIsNotEligible() {
        GetRetentionOffer.Result res = offerFor(customer(NO_SUB));
        Assert.isFalse(res.eligible);
        Assert.isFalse(res.hasActiveSubscription);
        Assert.isFalse(cancel(customer(NO_SUB)).success);
    }

    @isTest
    static void cancellationRefusedWithoutOffer() {
        Id contactId = customer(MONTHLY);
        Assert.isFalse(cancel(contactId).success);
        Assert.areEqual('Active', statusOf(contactId));
    }

    @isTest
    static void cancellationAllowedAfterOffer() {
        Id contactId = customer(MONTHLY);
        offerFor(contactId);
        Assert.isTrue(cancel(contactId).success);
        Assert.areEqual('Pending Cancellation', statusOf(contactId));
    }

    @isTest
    static void staleOfferDoesNotUnlockCancellation() {
        Id contactId = customer(MONTHLY);
        GetRetentionOffer.Result offer = offerFor(contactId);
        update new Retention_Offer__c(Id = offer.offerId, Presented_At__c = System.now().addHours(-25));
        Assert.isFalse(cancel(contactId).success);
    }

    @isTest
    static void acceptedOfferLastYearAllowsDirectCancel() {
        Id contactId = customer(ACCEPTED_BEFORE);
        GetRetentionOffer.Result res = offerFor(contactId);
        Assert.isFalse(res.eligible);
        Assert.isTrue(res.hasActiveSubscription);
        Assert.isTrue(cancel(contactId).success);
    }

    @isTest
    static void appliesTheRuleAndRecordsWhy() {
        RetentionRules.rulesOverride = new List<Retention_Rule__mdt>{
            new Retention_Rule__mdt(DeveloperName = 'Busy', Priority__c = 1, Plan__c = 'Monthly', Reason__c = 'No Time',
                Min_Tenure_Months__c = 0, Offer_Type__c = 'Pause', Duration_Months__c = 2)
        };
        GetRetentionOffer.Result res = offerFor(customer(MONTHLY), 'no time');
        Assert.areEqual('Pause your plan for 2 months at no cost', res.offerDescription);
        Retention_Offer__c saved = [SELECT Reason__c, Rule__c FROM Retention_Offer__c WHERE Id = :res.offerId];
        Assert.areEqual('No Time', saved.Reason__c);
        Assert.areEqual('Busy', saved.Rule__c);
        Assert.areEqual(res.offerId, offerFor(customer(MONTHLY), 'Price').offerId, 'a new reason gives no new offer');
    }

    @isTest
    static void pausedCustomerCanStillCancel() {
        Id contactId = customer(ANNUAL);
        accept(contactId, offerFor(contactId).offerId);
        GetRetentionOffer.Result again = offerFor(contactId);
        Assert.isTrue(again.hasActiveSubscription);
        Assert.isFalse(again.eligible);
        Assert.isTrue(cancel(contactId).success);
        Assert.areEqual('Pending Cancellation', statusOf(contactId));
    }

    @isTest
    static void bulkOf200() {
        RetentionRules.rulesOverride = new List<Retention_Rule__mdt>();
        RetentionDataFactory.createCustomers(268); // 3 of every 4 have a subscription
        List<GetRetentionOffer.Request> requests = new List<GetRetentionOffer.Request>();
        for (Subscription__c s : [SELECT Contact__c FROM Subscription__c ORDER BY CreatedDate DESC LIMIT 200]) {
            GetRetentionOffer.Request r = new GetRetentionOffer.Request();
            r.contactId = s.Contact__c;
            requests.add(r);
        }
        Test.startTest();
        List<GetRetentionOffer.Result> results = GetRetentionOffer.run(requests);
        Test.stopTest();
        Assert.areEqual(200, results.size());
        for (GetRetentionOffer.Result res : results) {
            Assert.areEqual(res.eligible, res.offerId != null);
        }
    }
}

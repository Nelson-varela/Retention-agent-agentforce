// Puts the learnerN demo customers back to their initial state after testing.
// Only touches contacts with an @example.com "learner" email and their non-seed offers.
Set<Id> contactIds = new Map<Id, Contact>([SELECT Id FROM Contact WHERE Email LIKE 'learner%@example.com']).keySet();

delete [SELECT Id FROM Retention_Offer__c WHERE Subscription__r.Contact__c IN :contactIds AND Rule__c != 'Seed'];

List<Subscription__c> subscriptions = [
    SELECT Id FROM Subscription__c WHERE Contact__c IN :contactIds AND Status__c != 'Active'
];
for (Subscription__c s : subscriptions) {
    s.Status__c = 'Active';
}
update subscriptions;

List<Contact> contacts = [SELECT Id FROM Contact WHERE Id IN :contactIds];
for (Contact c : contacts) {
    c.Verification_Failures__c = 0;
    c.Verification_Locked_Until__c = null;
}
update contacts;
System.debug('RESET subscriptions=' + subscriptions.size());

/**
 * Demo and test data. Customers cycle through: Monthly, Annual, no subscription, offer accepted 6 months ago.
 * Tenure alternates every 4 customers: 3 months, then 18 months.
 */
public with sharing class RetentionDataFactory {
    public static List<Contact> createCustomers(Integer howMany) {
        Database.DMLOptions options = new Database.DMLOptions();
        options.DuplicateRuleHeader.allowSave = true;

        Account household = new Account(Name = 'Language Learners (demo)');
        insert as system household;

        // Offset keeps emails and phones unique when the factory runs more than once.
        Integer offset = [SELECT COUNT() FROM Contact WHERE Email LIKE 'learner%@example.com' WITH SYSTEM_MODE];
        List<Contact> contacts = new List<Contact>();
        for (Integer i = offset; i < offset + howMany; i++) {
            contacts.add(new Contact(
                AccountId = household.Id,
                FirstName = 'Learner' + i,
                LastName = 'Demo' + i,
                Email = 'learner' + i + '@example.com',
                MobilePhone = '+5730000' + String.valueOf(10000 + i)
            ));
        }
        Database.insert(contacts, options, AccessLevel.SYSTEM_MODE);

        List<Subscription__c> subs = new List<Subscription__c>();
        List<Subscription__c> withAcceptedOffer = new List<Subscription__c>();
        for (Integer i = 0; i < howMany; i++) {
            Integer segment = Math.mod(i, 4);
            if (segment == 2) {
                continue;
            }
            Subscription__c sub = new Subscription__c(
                Contact__c = contacts[i].Id,
                Plan__c = segment == 1 ? 'Annual' : 'Monthly',
                Status__c = 'Active',
                Renewal_Date__c = System.today().addDays(20),
                Start_Date__c = System.today().addMonths(Math.mod(i / 4, 2) == 0 ? -3 : -18)
            );
            subs.add(sub);
            if (segment == 3) {
                withAcceptedOffer.add(sub);
            }
        }
        insert as system subs;

        List<Retention_Offer__c> offers = new List<Retention_Offer__c>();
        for (Subscription__c sub : withAcceptedOffer) {
            offers.add(new Retention_Offer__c(
                Subscription__c = sub.Id,
                Type__c = 'Discount',
                Discount_Pct__c = 30,
                Duration_Months__c = 3,
                Rule__c = 'Seed',
                Accepted__c = true,
                Presented_At__c = System.now().addDays(-180)
            ));
        }
        insert as system offers;
        return contacts;
    }
}

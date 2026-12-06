public with sharing class VerifyIdentity {
    private static final Integer MAX_ATTEMPTS = 3;
    private static final Integer LOCK_MINUTES = 30;

    public class Request {
        @InvocableVariable(required=true description='Contact found for this conversation')
        public Id contactId;
        @InvocableVariable(required=true description='Email address the customer typed')
        public String email;
    }
    public class Result {
        @InvocableVariable(description='True if the email matches')
        public Boolean verified;
        @InvocableVariable(description='True if verification is temporarily blocked')
        public Boolean locked;
        @InvocableVariable(description='Attempts left before the block')
        public Integer attemptsRemaining;
    }

    @InvocableMethod(label='Verify Identity' description='Compares the email given by the customer with the Contact email. Never returns the stored email.')
    public static List<Result> run(List<Request> requests) {
        Set<Id> contactIds = new Set<Id>();
        for (Request r : requests) {
            contactIds.add(r.contactId);
        }
        Map<Id, Contact> contacts = new Map<Id, Contact>([
            SELECT Id, Email, Verification_Failures__c, Verification_Locked_Until__c
            FROM Contact WHERE Id IN :contactIds
            WITH USER_MODE
        ]);

        List<Result> results = new List<Result>();
        for (Request r : requests) {
            Result res = new Result();
            res.verified = false;
            res.locked = false;
            res.attemptsRemaining = 0;
            results.add(res);

            Contact c = contacts.get(r.contactId);
            if (c == null) {
                continue;
            }
            // The counter lives on the Contact, so restarting the chat does not reset it.
            if (c.Verification_Locked_Until__c > System.now()) {
                res.locked = true;
                continue;
            }
            if (c.Verification_Locked_Until__c != null) {
                c.Verification_Locked_Until__c = null;
                c.Verification_Failures__c = 0;
            }

            if (String.isNotBlank(c.Email) && String.isNotBlank(r.email) && c.Email.equalsIgnoreCase(r.email.trim())) {
                res.verified = true;
                res.attemptsRemaining = MAX_ATTEMPTS;
                c.Verification_Failures__c = 0;
            } else {
                Integer failures = (c.Verification_Failures__c == null ? 0 : c.Verification_Failures__c.intValue()) + 1;
                c.Verification_Failures__c = failures;
                res.attemptsRemaining = Math.max(0, MAX_ATTEMPTS - failures);
                if (failures >= MAX_ATTEMPTS) {
                    res.locked = true;
                    c.Verification_Locked_Until__c = System.now().addMinutes(LOCK_MINUTES);
                }
            }
        }

        // System mode on purpose: the agent user must not need edit access to Contacts.
        // Only the two verification counters are written.
        List<Contact> updates = new List<Contact>();
        for (Contact c : contacts.values()) {
            updates.add(new Contact(
                Id = c.Id,
                Verification_Failures__c = c.Verification_Failures__c,
                Verification_Locked_Until__c = c.Verification_Locked_Until__c
            ));
        }
        update as system updates;
        return results;
    }
}

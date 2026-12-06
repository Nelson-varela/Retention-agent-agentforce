public with sharing class FindCustomerByPhone {
    public class Request {
        @InvocableVariable(required=true description='Customer phone number, with country code')
        public String phone;
    }
    public class Result {
        @InvocableVariable(description='Contact, Lead, Multiple or None')
        public String matchType;
        @InvocableVariable(description='Contact Id, only when exactly one Contact matched')
        public Id contactId;
        @InvocableVariable(description='Lead Id, only when exactly one Lead matched')
        public Id leadId;
        @InvocableVariable(description='First name of the matched person')
        public String firstName;
    }

    /** Returns the number as + followed by 8 to 15 digits, or null if it cannot be one. */
    private static String toE164(String raw) {
        if (raw == null) {
            return null;
        }
        String digits = raw.replaceAll('[^0-9]', '');
        return digits.length() >= 8 && digits.length() <= 15 ? '+' + digits : null;
    }

    @InvocableMethod(label='Find Customer By Phone' description='Finds a Contact, or else a Lead, by E.164 phone number. Never guesses between several matches.')
    public static List<Result> run(List<Request> requests) {
        Set<String> phones = new Set<String>();
        for (Request r : requests) {
            String phone = toE164(r.phone);
            if (phone != null) {
                phones.add(phone);
            }
        }

        Map<String, List<SObject>> contacts = groupByPhone(phones, [
            SELECT Id, FirstName, Phone, MobilePhone FROM Contact
            WHERE Phone IN :phones OR MobilePhone IN :phones
            WITH USER_MODE
        ]);
        Map<String, List<SObject>> leads = groupByPhone(phones, [
            SELECT Id, FirstName, Phone, MobilePhone FROM Lead
            WHERE (Phone IN :phones OR MobilePhone IN :phones) AND IsConverted = FALSE
            WITH USER_MODE
        ]);

        List<Result> results = new List<Result>();
        for (Request r : requests) {
            String phone = toE164(r.phone);
            Boolean isContact = contacts.containsKey(phone);
            List<SObject> found = isContact ? contacts.get(phone) : leads.get(phone);

            Result res = new Result();
            if (found == null) {
                res.matchType = 'None';
            } else if (found.size() > 1) {
                res.matchType = 'Multiple';
            } else {
                res.matchType = isContact ? 'Contact' : 'Lead';
                res.firstName = (String) found[0].get('FirstName');
                if (isContact) {
                    res.contactId = found[0].Id;
                } else {
                    res.leadId = found[0].Id;
                }
            }
            results.add(res);
        }
        return results;
    }

    private static Map<String, List<SObject>> groupByPhone(Set<String> phones, List<SObject> records) {
        Map<String, List<SObject>> result = new Map<String, List<SObject>>();
        for (SObject record : records) {
            // A set, so a record with the same number in both fields counts once.
            for (String phone : new Set<String>{ (String) record.get('Phone'), (String) record.get('MobilePhone') }) {
                if (phones.contains(phone)) {
                    if (!result.containsKey(phone)) {
                        result.put(phone, new List<SObject>());
                    }
                    result.get(phone).add(record);
                }
            }
        }
        return result;
    }
}

/** Records the hand-off summary in a Case and says whether a human can take the chat right now. */
public with sharing class RequestHumanHelp {
    private static final String HOURS_NAME = 'Retention Support';
    @TestVisible private static Boolean withinHoursOverride;

    public class Request {
        @InvocableVariable(required=true description='Summary for the human: what the customer wants and what was already done')
        public String summary;
        @InvocableVariable(description='Language of the conversation')
        public String customerLanguage;
        @InvocableVariable(description='Contact Id, if the conversation found one')
        public String contactId;
        @InvocableVariable(description='True if the customer passed verification')
        public Boolean verified;
    }
    public class Result {
        @InvocableVariable(description='True if a human can take the chat now')
        public Boolean withinHours;
        @InvocableVariable(description='Case number to give to the customer')
        public String caseNumber;
        @InvocableVariable(description='Next time the team is available, only when outside business hours')
        public String nextAvailable;
    }

    @InvocableMethod(label='Request Human Help' description='Creates a Case with the conversation summary and checks business hours.')
    public static List<Result> run(List<Request> requests) {
        // Uses the "Retention Support" business hours, or the org default if they do not exist.
        BusinessHours support;
        for (BusinessHours h : [
            SELECT Id, Name, TimeZoneSidKey FROM BusinessHours
            WHERE IsActive = TRUE AND (Name = :HOURS_NAME OR IsDefault = TRUE)
            WITH SYSTEM_MODE
        ]) {
            if (support == null || h.Name == HOURS_NAME) {
                support = h;
            }
        }
        Datetime now = System.now();
        Boolean open = withinHoursOverride != null ? withinHoursOverride : BusinessHours.isWithin(support.Id, now);

        List<Case> cases = new List<Case>();
        for (Request r : requests) {
            cases.add(new Case(
                Subject = open ? 'Chat escalation from retention agent' : 'Callback requested (out of hours)',
                Origin = 'Web',
                ContactId = String.isBlank(r.contactId) ? null : Id.valueOf(r.contactId),
                Description = 'Verified: ' + (r.verified == true ? 'yes' : 'NO') +
                    '\nLanguage: ' + (String.isBlank(r.customerLanguage) ? 'unknown' : r.customerLanguage) +
                    '\n\n' + r.summary
            ));
        }
        // System mode on purpose: the agent user does not need general access to Cases.
        insert as system cases;

        Map<Id, Case> saved = new Map<Id, Case>(
            [SELECT Id, CaseNumber FROM Case WHERE Id IN :cases WITH SYSTEM_MODE]
        );
        String nextAvailable;
        if (!open) {
            nextAvailable = BusinessHours.nextStartDate(support.Id, now)
                .format('yyyy-MM-dd HH:mm', support.TimeZoneSidKey) + ' (' + support.TimeZoneSidKey + ')';
        }

        List<Result> results = new List<Result>();
        for (Case c : cases) {
            Result res = new Result();
            res.withinHours = open;
            res.caseNumber = saved.get(c.Id).CaseNumber;
            res.nextAvailable = nextAvailable;
            results.add(res);
        }
        return results;
    }
}

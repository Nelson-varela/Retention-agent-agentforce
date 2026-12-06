@isTest
private class RetentionSupport_Test {
    private static final String PHONE = '+15550001111';
    private static final String EMAIL = 'support.test@example.com';

    @TestSetup
    static void setup() {
        RetentionTestAccess.grant();
        Database.DMLOptions options = new Database.DMLOptions();
        options.DuplicateRuleHeader.allowSave = true;
        Database.insert(new Contact(FirstName = 'Ana', LastName = 'Test', Email = EMAIL, MobilePhone = PHONE), options);
    }

    private static Id contactId() {
        return [SELECT Id FROM Contact WHERE Email = :EMAIL].Id;
    }
    private static FindCustomerByPhone.Result find(String phone) {
        FindCustomerByPhone.Request r = new FindCustomerByPhone.Request();
        r.phone = phone;
        return FindCustomerByPhone.run(new List<FindCustomerByPhone.Request>{ r })[0];
    }
    private static VerifyIdentity.Result verify(String email) {
        VerifyIdentity.Request r = new VerifyIdentity.Request();
        r.contactId = contactId();
        r.email = email;
        return VerifyIdentity.run(new List<VerifyIdentity.Request>{ r })[0];
    }
    private static RequestHumanHelp.Result askForHelp(Boolean open) {
        RequestHumanHelp.withinHoursOverride = open;
        RequestHumanHelp.Request r = new RequestHumanHelp.Request();
        r.summary = 'Wants to talk to a person';
        r.customerLanguage = 'es';
        return RequestHumanHelp.run(new List<RequestHumanHelp.Request>{ r })[0];
    }

    @isTest
    static void findsContactWhateverTheFormat() {
        FindCustomerByPhone.Result res = find('1 (555) 000-1111');
        Assert.areEqual('Contact', res.matchType);
        Assert.areEqual('Ana', res.firstName);
        Assert.areEqual(contactId(), res.contactId);
    }

    @isTest
    static void fallsBackToLeadAndHandlesNoMatch() {
        insert new Lead(LastName = 'Prospect', Company = 'Individual', MobilePhone = '+15550002222');
        Assert.areEqual('Lead', find('+15550002222').matchType);
        Assert.areEqual('None', find('+19999999999').matchType);
        Assert.areEqual('None', find('abc').matchType);
    }

    @isTest
    static void doesNotGuessBetweenSharedPhones() {
        Database.DMLOptions options = new Database.DMLOptions();
        options.DuplicateRuleHeader.allowSave = true;
        Database.insert(new Contact(LastName = 'Other', MobilePhone = PHONE), options);
        FindCustomerByPhone.Result res = find(PHONE);
        Assert.areEqual('Multiple', res.matchType);
        Assert.isNull(res.contactId);
    }

    @isTest
    static void verifiesIgnoringCaseAndSpaces() {
        Assert.isTrue(verify(' SUPPORT.TEST@example.com ').verified);
    }

    @isTest
    static void locksAfterThreeFailures() {
        Assert.areEqual(2, verify('a@x.com').attemptsRemaining);
        verify('b@x.com');
        Assert.isTrue(verify('c@x.com').locked);
        Assert.isFalse(verify(EMAIL).verified, 'locked even with the right email');

        update new Contact(Id = contactId(), Verification_Locked_Until__c = System.now().addMinutes(-1));
        Assert.isTrue(verify(EMAIL).verified);
    }

    @isTest
    static void escalationCreatesCaseInAndOutOfHours() {
        RequestHumanHelp.Result open = askForHelp(true);
        RequestHumanHelp.Result closed = askForHelp(false);

        Assert.isTrue(open.withinHours);
        Assert.isNull(open.nextAvailable);
        Assert.isFalse(closed.withinHours);
        Assert.isNotNull(closed.nextAvailable);
        Assert.areNotEqual(open.caseNumber, closed.caseNumber);
    }
}

// Realistic sample data: customers with offer history, to browse in the Retention app and compare offers.
// Safe to run twice: it does nothing if the sample customers already exist.
if ([SELECT COUNT() FROM Contact WHERE Email LIKE '%@sample.example.com'] > 0) {
    System.debug('Sample data already loaded.');
    return;
}

Database.DMLOptions options = new Database.DMLOptions();
options.DuplicateRuleHeader.allowSave = true;

List<String> names = new List<String>{
    'Camila Rojas', 'Mateo Herrera', 'Valentina Gomez', 'Santiago Diaz', 'Isabella Moreno', 'Sebastian Castro',
    'Mariana Lopez', 'Daniel Ortiz', 'Beatriz Almeida', 'Joao Ferreira', 'Larissa Souza', 'Rafael Carvalho',
    'Fernanda Lima', 'Thiago Ribeiro', 'Juliana Costa', 'Gabriel Martins', 'Emily Carter', 'James Walker',
    'Olivia Bennett', 'Liam Foster', 'Sophie Turner', 'Noah Parker', 'Grace Mitchell', 'Ethan Brooks'
};
// plan | months as customer | status | reason | rule | offer type | discount | months | accepted | days ago
List<String> history = new List<String>{
    'Monthly|20|Active|Price|Monthly_Price_Loyal|Discount|50|3|true|40',
    'Monthly|4|Active|Price|Monthly_Price|Discount|30|3|true|75',
    'Monthly|7|Pending Cancellation|Price|Monthly_Price|Discount|30|3|false|12',
    'Monthly|9|Paused|No Time|Monthly_No_Time|Pause||2|true|20',
    'Monthly|3|Cancelled|Not Using|Monthly_Not_Using|Pause||1|false|90',
    'Annual|15|Active|Price|Annual_Price_Loyal|Discount|40|12|true|55',
    'Annual|6|Paused|No Time|Annual_No_Time|Pause||3|true|33',
    'Annual|11|Pending Cancellation|Other|Annual_Default|Pause||1|false|8',
    'Monthly|14|Active|Technical|Monthly_Default|Discount|30|3|true|101',
    'Monthly|26|Cancelled|Price|Monthly_Price_Loyal|Discount|50|3|false|130',
    'Monthly|5|Active||||||false|0',
    'Annual|18|Active||||||false|0'
};

List<Contact> contacts = new List<Contact>();
for (Integer i = 0; i < names.size(); i++) {
    List<String> parts = names[i].split(' ');
    String prefix = i < 8 ? '+573015550' : (i < 16 ? '+551199550' : '+120255501');
    contacts.add(new Contact(
        FirstName = parts[0],
        LastName = parts[1],
        Email = (parts[0] + '.' + parts[1]).toLowerCase() + '@sample.example.com',
        MobilePhone = prefix + String.valueOf(100 + i)
    ));
}
Account account = new Account(Name = 'Language Learners (sample)');
insert account;
for (Contact c : contacts) {
    c.AccountId = account.Id;
}
Database.insert(contacts, options);

List<Subscription__c> subscriptions = new List<Subscription__c>();
for (Integer i = 0; i < contacts.size(); i++) {
    List<String> row = history[Math.mod(i, history.size())].split('\\|', -1);
    Integer tenure = Integer.valueOf(row[1]);
    subscriptions.add(new Subscription__c(
        Contact__c = contacts[i].Id,
        Plan__c = row[0],
        Status__c = row[2],
        Start_Date__c = System.today().addMonths(-tenure),
        Renewal_Date__c = System.today().addDays(5 + Math.mod(i, 25))
    ));
}
insert subscriptions;

List<Retention_Offer__c> offers = new List<Retention_Offer__c>();
for (Integer i = 0; i < subscriptions.size(); i++) {
    List<String> row = history[Math.mod(i, history.size())].split('\\|', -1);
    if (String.isBlank(row[5])) {
        continue;
    }
    offers.add(new Retention_Offer__c(
        Subscription__c = subscriptions[i].Id,
        Reason__c = row[3],
        Rule__c = row[4],
        Type__c = row[5],
        Discount_Pct__c = String.isBlank(row[6]) ? null : Integer.valueOf(row[6]),
        Duration_Months__c = Integer.valueOf(row[7]),
        Accepted__c = row[8] == 'true',
        Presented_At__c = System.now().addDays(-Integer.valueOf(row[9]))
    ));
}
insert offers;
System.debug('SAMPLE contacts=' + contacts.size() + ' offers=' + offers.size());

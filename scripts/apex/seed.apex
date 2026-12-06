// Run once. 50 customers, plus two edge cases: a shared phone number and a Lead.
RetentionDataFactory.createCustomers(50);
Database.DMLOptions options = new Database.DMLOptions();
options.DuplicateRuleHeader.allowSave = true;
Database.insert(new List<Contact>{
    new Contact(LastName = 'Shared One', MobilePhone = '+573009999999', Email = 'shared1@example.com'),
    new Contact(LastName = 'Shared Two', MobilePhone = '+573009999999', Email = 'shared2@example.com')
}, options);
Database.insert(new Lead(LastName = 'Prospect', Company = 'Individual', MobilePhone = '+573008888888'), options);

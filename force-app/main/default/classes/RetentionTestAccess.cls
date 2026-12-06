/** Gives the test user the permission set, because the actions run in user mode. */
@isTest
public class RetentionTestAccess {
    public static void grant() {
        Id permissionSetId = [SELECT Id FROM PermissionSet WHERE Name = 'Retention_Agent'].Id;
        Id userId = UserInfo.getUserId();
        if ([SELECT COUNT() FROM PermissionSetAssignment WHERE PermissionSetId = :permissionSetId AND AssigneeId = :userId] > 0) {
            return;
        }
        // runAs keeps this setup-object insert apart from the data inserts (mixed DML).
        System.runAs(new User(Id = userId)) {
            insert new PermissionSetAssignment(PermissionSetId = permissionSetId, AssigneeId = userId);
        }
    }
}

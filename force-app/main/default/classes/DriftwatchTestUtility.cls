@isTest
public class DriftwatchTestUtility {

    public static List<Driftwatch_Compliance_Rule__c> createTestRules() {
        return new List<Driftwatch_Compliance_Rule__c>{
            new Driftwatch_Compliance_Rule__c(
                Rule_Display_Name__c      = 'Test ManageUsers Rule',
                Rule_Code__c               = 'Test_ManageUsers_Rule',
                Forbidden_Permission__c   = 'ManageUsers',
                Severity__c               = 'Critical',
                Framework__c              = 'Salesforce Baseline',
                Is_Active__c              = true,
                Rule_Description__c       = 'Test rule: ManageUsers restricted'
            ),
            new Driftwatch_Compliance_Rule__c(
                Rule_Display_Name__c      = 'Test MaxPermSets Rule',
                Rule_Code__c               = 'Test_MaxPermSets_Rule',
                Forbidden_Permission__c   = 'MAX_PERMISSION_SETS:2',
                Severity__c               = 'Warning',
                Framework__c              = 'Internal',
                Is_Active__c              = true,
                Rule_Description__c       = 'Test rule: max 2 permission sets per user'
            )
        };
    }

    public static Driftwatch_Compliance_Rule__c makeSystemRule(
        String devName, String permission, String allowed, String severity, String framework
    ) {
        return new Driftwatch_Compliance_Rule__c(
            Rule_Display_Name__c        = devName.replace('_', ' '),
            Rule_Code__c                = devName,
            Forbidden_Permission__c      = permission,
            Allowed_Permission_Sets__c  = blankToNull(allowed),
            Severity__c                 = severity,
            Framework__c                = framework,
            Is_Active__c                = true,
            Rule_Description__c          = 'Test rule for ' + permission
        );
    }

    public static Driftwatch_Compliance_Rule__c makeObjectRule(
        String obj, String permission, String allowed, String severity
    ) {
        return new Driftwatch_Compliance_Rule__c(
            Rule_Display_Name__c        = obj + ' ' + permission,
            Rule_Code__c                = obj + '_' + permission,
            Object_API_Name__c           = obj,
            Forbidden_Permission__c      = permission,
            Allowed_Permission_Sets__c   = blankToNull(allowed),
            Severity__c                  = severity,
            Framework__c                 = 'SOC2',
            Is_Active__c                 = true,
            Rule_Description__c          = 'Test rule: ' + obj + ' ' + permission
        );
    }

    public static Driftwatch_Compliance_Rule__c makeFieldRule(
        String obj, String field, String permission, String allowed, String severity
    ) {
        return new Driftwatch_Compliance_Rule__c(
            Rule_Display_Name__c        = obj + ' ' + field + ' ' + permission,
            Rule_Code__c                = obj + '_' + field + '_' + permission,
            Object_API_Name__c           = obj,
            Field_API_Name__c            = field,
            Forbidden_Permission__c      = permission,
            Allowed_Permission_Sets__c   = blankToNull(allowed),
            Severity__c                  = severity,
            Framework__c                 = 'Internal',
            Is_Active__c                 = true,
            Rule_Description__c          = 'Test field rule: ' + obj + '.' + field + ' ' + permission
        );
    }

    public static Driftwatch_Compliance_Rule__c makeThresholdRule(Integer max) {
        return new Driftwatch_Compliance_Rule__c(
            Rule_Display_Name__c       = 'Max PermSets ' + max,
            Rule_Code__c               = 'Max_PermSets_' + max,
            Forbidden_Permission__c    = 'MAX_PERMISSION_SETS:' + max,
            Severity__c                = 'Warning',
            Framework__c               = 'Internal',
            Is_Active__c               = true,
            Rule_Description__c         = 'Test threshold: max ' + max + ' permission sets'
        );
    }

    private static String blankToNull(String v) {
        if (v == null || v == '') {
            return null;
        }
        return v;
    }

    public static User createTestUser() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        User u = new User(
            LastName            = 'DriftwatchTest',
            FirstName           = 'DW',
            Email               = 'dw@test.example.com',
            Username            = 'dw_' + System.currentTimeMillis() + '@test.example.com',
            Alias               = 'dwtst',
            TimeZoneSidKey      = 'America/Los_Angeles',
            LocaleSidKey        = 'en_US',
            EmailEncodingKey    = 'UTF-8',
            LanguageLocaleKey   = 'en_US',
            ProfileId           = p.Id
        );
        insert u;
        return u;
    }

    public static PermissionSet createPermissionSet(String name) {
        PermissionSet ps = new PermissionSet(
            Name  = name,
            Label = name.replace('_', ' ')
        );
        insert ps;
        return ps;
    }
}
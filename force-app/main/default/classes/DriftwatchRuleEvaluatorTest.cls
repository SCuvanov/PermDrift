@isTest(SeeAllData=false)
private class DriftwatchRuleEvaluatorTest {

    @isTest
    static void testEvaluateSystemPermission_violation() {
        PermissionSet ps = new PermissionSet(
            Name = 'DW_Test_ManageUsers_PS',
            Label = 'DW Test ManageUsers PS',
            PermissionsManageUsers = true
        );
        insert ps;

        Driftwatch_Compliance_Rule__c rule = DriftwatchTestUtility.makeSystemRule(
            'Test_ManageUsers', 'ManageUsers', '', 'Critical', 'Salesforce Baseline'
        );

        Test.startTest();
        List<Compliance_Violation__c> violations = DriftwatchRuleEvaluator.evaluate(rule, 'test-run-01');
        Test.stopTest();

        System.assert(!violations.isEmpty(), 'Expected at least one violation');
        Boolean found = false;
        for (Compliance_Violation__c v : violations) {
            if (v.Offending_Principal__c == 'DW_Test_ManageUsers_PS') {
                found = true;
            }
        }
        System.assert(found, 'Expected violation for DW_Test_ManageUsers_PS');
    }

    @isTest
    static void testEvaluateSystemPermission_fullApiName_equivalentToSuffix() {
        PermissionSet ps = new PermissionSet(
            Name = 'DW_Test_FullApi_PS',
            Label = 'DW Test Full Api PS',
            PermissionsManageUsers = true
        );
        insert ps;

        Driftwatch_Compliance_Rule__c rule = DriftwatchTestUtility.makeSystemRule(
            'Test_ManageUsers_FullApi', 'PermissionsManageUsers', '', 'Critical', 'Salesforce Baseline'
        );

        Test.startTest();
        List<Compliance_Violation__c> violations = DriftwatchRuleEvaluator.evaluate(rule, 'test-run-fullapi');
        Test.stopTest();

        Boolean found = false;
        for (Compliance_Violation__c v : violations) {
            if (v.Offending_Principal__c == 'DW_Test_FullApi_PS') {
                found = true;
            }
        }
        System.assert(found, 'Full PermissionsManageUsers value should match PermissionSet.ManageUsers');
    }

    @isTest
    static void testEvaluateSystemPermission_allowed() {
        PermissionSet ps = new PermissionSet(
            Name = 'DW_Allowed_ManageUsers_PS',
            Label = 'DW Allowed ManageUsers PS',
            PermissionsManageUsers = true
        );
        insert ps;

        Driftwatch_Compliance_Rule__c rule = DriftwatchTestUtility.makeSystemRule(
            'Test_ManageUsers_Allowed', 'ManageUsers',
            'DW_Allowed_ManageUsers_PS', 'Critical', 'Salesforce Baseline'
        );

        Test.startTest();
        List<Compliance_Violation__c> violations = DriftwatchRuleEvaluator.evaluate(rule, 'test-run-02');
        Test.stopTest();

        Boolean found = false;
        for (Compliance_Violation__c v : violations) {
            if (v.Offending_Principal__c == 'DW_Allowed_ManageUsers_PS') {
                found = true;
            }
        }
        System.assert(!found, 'Allowed permission set should not generate a violation');
    }

    @isTest
    static void testEvaluateSystemPermission_blockedOverridesAllowed() {
        PermissionSet ps = new PermissionSet(
            Name = 'DW_Block_Wins_PS',
            Label = 'DW Block Wins PS',
            PermissionsManageUsers = true
        );
        insert ps;

        Driftwatch_Compliance_Rule__c rule = new Driftwatch_Compliance_Rule__c(
            Rule_Display_Name__c       = 'Blocked Wins ManageUsers',
            Rule_Code__c                = 'Blocked_Wins_ManageUsers',
            Forbidden_Permission__c  = 'ManageUsers',
            Allowed_Permission_Sets__c = 'DW_Block_Wins_PS',
            Blocked_Permission_Sets__c = 'DW_Block_Wins_PS',
            Severity__c              = 'Critical',
            Framework__c             = 'Salesforce Baseline',
            Is_Active__c             = true,
            Rule_Description__c      = 'Blocked list overrides allow list'
        );

        Test.startTest();
        List<Compliance_Violation__c> violations = DriftwatchRuleEvaluator.evaluate(rule, 'test-run-blocked');
        Test.stopTest();

        Boolean found = false;
        for (Compliance_Violation__c v : violations) {
            if (v.Offending_Principal__c == 'DW_Block_Wins_PS') {
                found = true;
            }
        }
        System.assert(found, 'Blocked permission set must still generate a violation when also listed as allowed');
    }

    @isTest
    static void testEvaluateObjectPermission_violation() {
        PermissionSet ps = new PermissionSet(Name = 'DW_Opp_Admin_Test', Label = 'DW Opp Admin Test');
        insert ps;

        ObjectPermissions op = new ObjectPermissions(
            ParentId                  = ps.Id,
            SObjectType               = 'Opportunity',
            PermissionsRead           = true,
            PermissionsCreate         = true,
            PermissionsEdit           = true,
            PermissionsModifyAllRecords = true,
            PermissionsViewAllRecords = true
        );
        insert op;

        Driftwatch_Compliance_Rule__c rule = DriftwatchTestUtility.makeObjectRule(
            'Opportunity', 'ModifyAllRecords', '', 'Critical'
        );

        Test.startTest();
        List<Compliance_Violation__c> violations = DriftwatchRuleEvaluator.evaluate(rule, 'test-run-03');
        Test.stopTest();

        Boolean found = false;
        for (Compliance_Violation__c v : violations) {
            if (v.Offending_Principal__c == 'DW_Opp_Admin_Test') {
                found = true;
            }
        }
        System.assert(found, 'Expected violation for DW_Opp_Admin_Test on Opportunity.ModifyAllRecords');
    }

    @isTest
    static void testEvaluateFieldPermission_violation() {
        PermissionSet ps = new PermissionSet(Name = 'DW_FieldRead_Test', Label = 'DW FieldRead Test');
        insert ps;

        ObjectPermissions op = new ObjectPermissions(
            ParentId      = ps.Id,
            SObjectType   = 'Account',
            PermissionsRead = true
        );
        insert op;

        FieldPermissions fp = new FieldPermissions(
            ParentId         = ps.Id,
            SObjectType      = 'Account',
            Field            = 'Account.Annual_Revenue__c',
            PermissionsRead  = true,
            PermissionsEdit  = false
        );
        insert fp;

        Driftwatch_Compliance_Rule__c rule = DriftwatchTestUtility.makeFieldRule(
            'Account', 'Annual_Revenue__c', 'Read', '', 'Warning'
        );

        Test.startTest();
        List<Compliance_Violation__c> violations = DriftwatchRuleEvaluator.evaluate(rule, 'test-run-04');
        Test.stopTest();

        Boolean found = false;
        for (Compliance_Violation__c v : violations) {
            if (v.Offending_Principal__c == 'DW_FieldRead_Test') {
                found = true;
            }
        }
        System.assert(found, 'Expected violation for DW_FieldRead_Test on Account.Annual_Revenue__c Read');
    }

    @isTest
    static void testEvaluateThreshold_violation() {
        User u = DriftwatchTestUtility.createTestUser();

        PermissionSet ps1 = DriftwatchTestUtility.createPermissionSet('DW_Threshold_PS1');
        PermissionSet ps2 = DriftwatchTestUtility.createPermissionSet('DW_Threshold_PS2');
        PermissionSet ps3 = DriftwatchTestUtility.createPermissionSet('DW_Threshold_PS3');

        insert new List<PermissionSetAssignment>{
            new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps1.Id),
            new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps2.Id),
            new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps3.Id)
        };

        Driftwatch_Compliance_Rule__c rule = DriftwatchTestUtility.makeThresholdRule(2);

        Test.startTest();
        List<Compliance_Violation__c> violations = DriftwatchRuleEvaluator.evaluate(rule, 'test-run-05');
        Test.stopTest();

        System.assert(!violations.isEmpty(), 'Expected threshold violation');
        System.assert(
            (Integer) violations[0].Offending_User_Count__c >= 3,
            'Offending user count should be at least 3'
        );
    }

    @isTest
    static void testEvaluateNullPermission() {
        Driftwatch_Compliance_Rule__c rule = new Driftwatch_Compliance_Rule__c(
            Rule_Display_Name__c = 'Null Rule', Rule_Code__c = 'Null_Rule',
            Forbidden_Permission__c = null, Is_Active__c = true,
            Severity__c = 'Warning', Framework__c = 'Internal'
        );
        Test.startTest();
        List<Compliance_Violation__c> violations = DriftwatchRuleEvaluator.evaluate(rule, 'test-run-06');
        Test.stopTest();
        System.assertEquals(0, violations.size(), 'Null permission should produce no violations');
    }
}
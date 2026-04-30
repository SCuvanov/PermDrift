@isTest(SeeAllData=false)
private class DriftwatchRuleEngineTest {

    @isTest
    static void testRunScanNoRules() {
        Test.startTest();
        String runId = DriftwatchRuleEngine.runScan('Manual', new List<Driftwatch_Compliance_Rule__c>());
        Test.stopTest();

        System.assertNotEquals(null, runId, 'Run ID should not be null');

        List<Scan_Run__c> runs = [SELECT Status__c, Critical_Violations__c, Warning_Violations__c
                                  FROM Scan_Run__c WHERE Run_Id__c = :runId];
        System.assertEquals(1, runs.size(), 'Exactly one Scan_Run__c should be created');
        System.assertEquals('Completed', runs[0].Status__c);
        System.assertEquals(0, (Integer) runs[0].Critical_Violations__c);
        System.assertEquals(0, (Integer) runs[0].Warning_Violations__c);
    }

    @isTest
    static void testRunScanWithViolations() {
        PermissionSet ps = new PermissionSet(
            Name = 'DW_Engine_Test_PS',
            Label = 'DW Engine Test PS',
            PermissionsManageUsers = true
        );
        insert ps;

        List<Driftwatch_Compliance_Rule__c> rules = new List<Driftwatch_Compliance_Rule__c>{
            DriftwatchTestUtility.makeSystemRule(
                'Engine_ManageUsers', 'ManageUsers', '', 'Critical', 'Salesforce Baseline'
            )
        };

        Test.startTest();
        String runId = DriftwatchRuleEngine.runScan('Manual', rules);
        Test.stopTest();

        List<Scan_Run__c> runs = [SELECT Status__c, Critical_Violations__c
                                  FROM Scan_Run__c WHERE Run_Id__c = :runId];
        System.assertEquals('Completed', runs[0].Status__c);
        System.assert(runs[0].Critical_Violations__c >= 1, 'Should have at least 1 critical violation');

        List<Compliance_Violation__c> violations = [
            SELECT Rule_Name__c, Rule__c, Severity__c, Status__c
            FROM Compliance_Violation__c
            WHERE Scan_Run_Id__c = :runId
        ];
        System.assert(!violations.isEmpty(), 'Violations should be persisted');
        System.assertEquals('Open', violations[0].Status__c);
    }

    @isTest
    static void testRunScanTriggeredByScheduled() {
        Test.startTest();
        String runId = DriftwatchRuleEngine.runScan('Scheduled', new List<Driftwatch_Compliance_Rule__c>());
        Test.stopTest();

        List<Scan_Run__c> runs = [SELECT Triggered_By__c FROM Scan_Run__c WHERE Run_Id__c = :runId];
        System.assertEquals('Scheduled', runs[0].Triggered_By__c);
    }

    @isTest
    static void testRunScanSetsRunId() {
        Test.startTest();
        String runId1 = DriftwatchRuleEngine.runScan('Manual', new List<Driftwatch_Compliance_Rule__c>());
        String runId2 = DriftwatchRuleEngine.runScan('Manual', new List<Driftwatch_Compliance_Rule__c>());
        Test.stopTest();

        System.assertNotEquals(runId1, runId2, 'Each scan should get a unique run ID');
        System.assertEquals(32, runId1.length(), 'Run ID should be 32 hex characters');
    }

    @isTest
    static void testRunScanWithAllRuleTypes() {
        // Object permission rule
        PermissionSet ps = new PermissionSet(Name = 'DW_AllTypes_PS', Label = 'DW AllTypes PS');
        insert ps;

        ObjectPermissions op = new ObjectPermissions(
            ParentId = ps.Id, SObjectType = 'Account',
            PermissionsRead = true, PermissionsViewAllRecords = true
        );
        insert op;

        List<Driftwatch_Compliance_Rule__c> rules = new List<Driftwatch_Compliance_Rule__c>{
            DriftwatchTestUtility.makeObjectRule('Account', 'ViewAllRecords', '', 'Warning'),
            DriftwatchTestUtility.makeThresholdRule(100)
        };

        Test.startTest();
        String runId = DriftwatchRuleEngine.runScan('API', rules);
        Test.stopTest();

        Scan_Run__c run = [SELECT Status__c, Warning_Violations__c FROM Scan_Run__c WHERE Run_Id__c = :runId];
        System.assertEquals('Completed', run.Status__c);
    }
}
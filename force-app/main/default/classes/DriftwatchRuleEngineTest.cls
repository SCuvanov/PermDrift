@isTest(SeeAllData=false)
private class DriftwatchRuleEngineTest {

    @TestSetup
    static void setupSharedPermissionArtifacts() {
        PermissionSet ps = new PermissionSet(
            Name = 'DW_RuleEngine_AccountPS',
            Label = 'DW Rule Engine Account PS'
        );
        insert ps;
        insert new ObjectPermissions(
            ParentId = ps.Id,
            SObjectType = 'Account',
            PermissionsRead = true,
            PermissionsViewAllRecords = true
        );
    }

    @isTest
    static void testRunScanNoRules() {
        Test.startTest();
        String runId = DriftwatchRuleEngine.runScan('Manual', new List<Driftwatch_Compliance_Rule__c>());
        Test.stopTest();

        System.assertNotEquals(null, runId, 'Run ID should not be null');

        List<Driftwatch_Compliance_Scan__c> runs = [
            SELECT Status__c, Critical_Violations__c, Warning_Violations__c
            FROM Driftwatch_Compliance_Scan__c WHERE Run_Id__c = :runId
        ];
        System.assertEquals(1, runs.size(), 'Exactly one Driftwatch_Compliance_Scan__c should be created');
        System.assertEquals('Completed', runs[0].Status__c);
        System.assertEquals(0, (Integer) runs[0].Critical_Violations__c);
        System.assertEquals(0, (Integer) runs[0].Warning_Violations__c);
    }

    @isTest
    static void testRunScanWithViolations() {
        List<Driftwatch_Compliance_Rule__c> rules = new List<Driftwatch_Compliance_Rule__c>{
            DriftwatchTestUtility.makeObjectRule(
                'Account', 'ViewAllRecords', '', 'Critical'
            )
        };

        Test.startTest();
        String runId = DriftwatchRuleEngine.runScan('Manual', rules);
        Test.stopTest();

        List<Driftwatch_Compliance_Scan__c> runs = [SELECT Status__c, Critical_Violations__c FROM Driftwatch_Compliance_Scan__c WHERE Run_Id__c = :runId];
        System.assertEquals('Completed', runs[0].Status__c);
        System.assert(runs[0].Critical_Violations__c >= 1, 'Should have at least 1 critical violation');

        List<Driftwatch_Compliance_Violation__c> violations = [
            SELECT Compliance_Rule_Name__c, Compliance_Rule__c, Severity__c, Status__c, Compliance_Scan__c
            FROM Driftwatch_Compliance_Violation__c
            WHERE Compliance_Scan_Run_Id__c = :runId
        ];
        System.assert(!violations.isEmpty(), 'Violations should be persisted');
        System.assertEquals('Open', violations[0].Status__c);
        System.assertNotEquals(null, violations[0].Compliance_Scan__c, 'Violation should reference compliance scan record');
    }

    @isTest
    static void testRunScanTriggeredByScheduled() {
        Test.startTest();
        String runId = DriftwatchRuleEngine.runScan('Scheduled', new List<Driftwatch_Compliance_Rule__c>());
        Test.stopTest();

        List<Driftwatch_Compliance_Scan__c> runs = [SELECT Triggered_By__c FROM Driftwatch_Compliance_Scan__c WHERE Run_Id__c = :runId];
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
        List<Driftwatch_Compliance_Rule__c> rules = new List<Driftwatch_Compliance_Rule__c>{
            DriftwatchTestUtility.makeObjectRule('Account', 'ViewAllRecords', '', 'Warning'),
            DriftwatchTestUtility.makeThresholdRule(100)
        };

        Test.startTest();
        String runId = DriftwatchRuleEngine.runScan('API', rules);
        Test.stopTest();

        Driftwatch_Compliance_Scan__c run = [SELECT Status__c, Warning_Violations__c FROM Driftwatch_Compliance_Scan__c WHERE Run_Id__c = :runId];
        System.assertEquals('Completed', run.Status__c);
    }

    @isTest
    static void scanSendsEmailWhenHierarchySettingEnabled() {
        upsert new Driftwatch_Settings__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Send_Scan_Summary_Email__c = true,
            Notification_Emails__c = 'compliance@example.com'
        );

        Integer beforeSent = DriftwatchScanNotification.scanSummaryEmailSentCountForTests;
        Test.startTest();
        DriftwatchRuleEngine.runScan('Manual', new List<Driftwatch_Compliance_Rule__c>());
        Test.stopTest();

        System.assert(
            DriftwatchScanNotification.scanSummaryEmailSentCountForTests > beforeSent,
            'Completed scan must dispatch configured summary messaging'
        );
    }
}
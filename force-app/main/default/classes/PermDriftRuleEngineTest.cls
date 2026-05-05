@isTest(SeeAllData=false)
private class PermDriftRuleEngineTest {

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
        String runId = PermDriftRuleEngine.runScan('Manual', new List<PermDrift_Compliance_Rule__c>());
        Test.stopTest();

        System.assertNotEquals(null, runId, 'Run ID should not be null');

        List<PermDrift_Compliance_Scan__c> runs = [
            SELECT Status__c, Critical_Violations__c, Warning_Violations__c
            FROM PermDrift_Compliance_Scan__c WHERE Run_Id__c = :runId
        ];
        System.assertEquals(1, runs.size(), 'Exactly one PermDrift_Compliance_Scan__c should be created');
        System.assertEquals('Completed', runs[0].Status__c);
        System.assertEquals(0, (Integer) runs[0].Critical_Violations__c);
        System.assertEquals(0, (Integer) runs[0].Warning_Violations__c);
    }

    @isTest
    static void testRunScanWithViolations() {
        List<PermDrift_Compliance_Rule__c> rules = new List<PermDrift_Compliance_Rule__c>{
            PermDriftTestUtility.makeObjectRule(
                'Account', 'ViewAllRecords', '', 'Critical'
            )
        };

        Test.startTest();
        String runId = PermDriftRuleEngine.runScan('Manual', rules);
        Test.stopTest();

        List<PermDrift_Compliance_Scan__c> runs = [SELECT Status__c, Critical_Violations__c FROM PermDrift_Compliance_Scan__c WHERE Run_Id__c = :runId];
        System.assertEquals('Completed', runs[0].Status__c);
        System.assert(runs[0].Critical_Violations__c >= 1, 'Should have at least 1 critical violation');

        List<PermDrift_Compliance_Violation__c> violations = [
            SELECT Compliance_Rule_Name__c, Compliance_Rule__c, Severity__c, Status__c, Compliance_Scan__c
            FROM PermDrift_Compliance_Violation__c
            WHERE Compliance_Scan_Run_Id__c = :runId
        ];
        System.assert(!violations.isEmpty(), 'Violations should be persisted');
        System.assertEquals('Open', violations[0].Status__c);
        System.assertNotEquals(null, violations[0].Compliance_Scan__c, 'Violation should reference compliance scan record');
    }

    @isTest
    static void testRunScanTriggeredByScheduled() {
        Test.startTest();
        String runId = PermDriftRuleEngine.runScan('Scheduled', new List<PermDrift_Compliance_Rule__c>());
        Test.stopTest();

        List<PermDrift_Compliance_Scan__c> runs = [SELECT Triggered_By__c FROM PermDrift_Compliance_Scan__c WHERE Run_Id__c = :runId];
        System.assertEquals('Scheduled', runs[0].Triggered_By__c);
    }

    @isTest
    static void testRunScanSetsRunId() {
        Test.startTest();
        String runId1 = PermDriftRuleEngine.runScan('Manual', new List<PermDrift_Compliance_Rule__c>());
        String runId2 = PermDriftRuleEngine.runScan('Manual', new List<PermDrift_Compliance_Rule__c>());
        Test.stopTest();

        System.assertNotEquals(runId1, runId2, 'Each scan should get a unique run ID');
        System.assertEquals(32, runId1.length(), 'Run ID should be 32 hex characters');
    }

    @isTest
    static void testRunScanWithAllRuleTypes() {
        List<PermDrift_Compliance_Rule__c> rules = new List<PermDrift_Compliance_Rule__c>{
            PermDriftTestUtility.makeObjectRule('Account', 'ViewAllRecords', '', 'Warning'),
            PermDriftTestUtility.makeThresholdRule(100)
        };

        Test.startTest();
        String runId = PermDriftRuleEngine.runScan('API', rules);
        Test.stopTest();

        PermDrift_Compliance_Scan__c run = [SELECT Status__c, Warning_Violations__c FROM PermDrift_Compliance_Scan__c WHERE Run_Id__c = :runId];
        System.assertEquals('Completed', run.Status__c);
    }

    @isTest
    static void scanSendsEmailWhenHierarchySettingEnabled() {
        upsert new PermDrift_Settings__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Send_Scan_Summary_Email__c = true,
            Notification_Emails__c = 'compliance@example.com'
        );

        Integer beforeSent = PermDriftScanNotification.scanSummaryEmailSentCountForTests;
        Test.startTest();
        PermDriftRuleEngine.runScan('Manual', new List<PermDrift_Compliance_Rule__c>());
        Test.stopTest();

        System.assert(
            PermDriftScanNotification.scanSummaryEmailSentCountForTests > beforeSent,
            'Completed scan must dispatch configured summary messaging'
        );
    }
}
@isTest(SeeAllData=false)
private class DriftwatchLWCControllerTest {

    @TestSetup
    static void makeData() {
        List<Driftwatch_Compliance_Scan__c> runs = new List<Driftwatch_Compliance_Scan__c>();
        runs.add(new Driftwatch_Compliance_Scan__c(
            Run_Id__c = 'lwc-run-1', Status__c = 'Completed', Triggered_By__c = 'Manual',
            Started_At__c = System.now().addHours(-3), Completed_At__c = System.now().addHours(-2),
            Total_Rules_Evaluated__c = 20, Critical_Violations__c = 2, Warning_Violations__c = 5
        ));
        runs.add(new Driftwatch_Compliance_Scan__c(
            Run_Id__c = 'lwc-run-2', Status__c = 'Completed', Triggered_By__c = 'Scheduled',
            Started_At__c = System.now().addHours(-1), Completed_At__c = System.now().addMinutes(-30),
            Total_Rules_Evaluated__c = 20, Critical_Violations__c = 0, Warning_Violations__c = 1
        ));
        runs.add(new Driftwatch_Compliance_Scan__c(
            Run_Id__c = 'lwc-run-3', Status__c = 'Failed', Triggered_By__c = 'API',
            Started_At__c = System.now().addMinutes(-5)
        ));
        insert runs;

        Map<String, Id> correlationToScanId = new Map<String, Id>();
        for (Driftwatch_Compliance_Scan__c r : runs) {
            correlationToScanId.put(r.Run_Id__c, r.Id);
        }

        List<Driftwatch_Compliance_Violation__c> violations = new List<Driftwatch_Compliance_Violation__c>{
            new Driftwatch_Compliance_Violation__c(
                Rule_Name__c = 'SOC2 Opp Modify', Severity__c = 'Critical',
                Framework__c = 'SOC2', Status__c = 'Open',
                Compliance_Scan__c = correlationToScanId.get('lwc-run-1'),
                Scan_Run_Id__c = 'lwc-run-1', Detected_At__c = System.now(),
                Offending_Principal__c = 'BadPS',
                Offending_User_Count__c = 1
            ),
            new Driftwatch_Compliance_Violation__c(
                Rule_Name__c = 'Internal MaxPS', Severity__c = 'Warning',
                Framework__c = 'Internal', Status__c = 'Open',
                Compliance_Scan__c = correlationToScanId.get('lwc-run-1'),
                Scan_Run_Id__c = 'lwc-run-1', Detected_At__c = System.now(),
                Offending_Principal__c = 'User A',
                Offending_User_Count__c = 1
            ),
            new Driftwatch_Compliance_Violation__c(
                Rule_Name__c = 'HIPAA Keys', Severity__c = 'Critical',
                Framework__c = 'HIPAA', Status__c = 'Open',
                Compliance_Scan__c = correlationToScanId.get('lwc-run-2'),
                Scan_Run_Id__c = 'lwc-run-2', Detected_At__c = System.now(),
                Offending_Principal__c = 'UnsafePS',
                Offending_User_Count__c = 1
            )
        };
        insert violations;
    }

    @isTest
    static void testGetScanHistory_returnsLatest20() {
        Test.startTest();
        List<Driftwatch_Compliance_Scan__c> history = DriftwatchLWCController.getScanHistory();
        Test.stopTest();

        System.assertEquals(3, history.size(), 'Should return 3 scan runs');
        System.assertEquals('lwc-run-3', history[0].Run_Id__c, 'Most recent run should be first');
    }

    @isTest
    static void testGetViolations_noFilter() {
        Test.startTest();
        List<Driftwatch_Compliance_Violation__c> violations = DriftwatchLWCController.getViolations(null, null, null);
        Test.stopTest();

        System.assertEquals(3, violations.size(), 'Should return all 3 open violations');
    }

    @isTest
    static void testGetUserIdByUsername() {
        User me = [SELECT Username FROM User WHERE Id = :UserInfo.getUserId()];

        Test.startTest();
        Id found = DriftwatchLWCController.getUserIdByUsername(me.Username);
        Id blank = DriftwatchLWCController.getUserIdByUsername('');
        Id missing = DriftwatchLWCController.getUserIdByUsername('definitely_not_a_user_12345@example.com');
        Test.stopTest();

        System.assertEquals(UserInfo.getUserId(), found, 'Should resolve the running user by username');
        System.assertEquals(null, blank, 'Blank username returns null');
        System.assertEquals(null, missing, 'Unknown username returns null');
    }

    @isTest
    static void testGetViolations_filterByScanRun() {
        Test.startTest();
        List<Driftwatch_Compliance_Violation__c> violations = DriftwatchLWCController.getViolations('lwc-run-1', null, null);
        Test.stopTest();

        System.assertEquals(2, violations.size(), 'Should return 2 violations for lwc-run-1');
    }

    @isTest
    static void testGetViolations_filterByComplianceScanRecordId() {
        Id scan1Id = [
            SELECT Id FROM Driftwatch_Compliance_Scan__c WHERE Run_Id__c = 'lwc-run-1' LIMIT 1
        ]
        .Id;

        Test.startTest();
        List<Driftwatch_Compliance_Violation__c> violations = DriftwatchLWCController.getViolations(
            (String) scan1Id,
            null,
            null
        );
        Test.stopTest();

        System.assertEquals(2, violations.size(), 'Filtering by compliance scan Id should match violations for that run');
    }

    @isTest
    static void testGetViolations_filterBySeverity() {
        Test.startTest();
        List<Driftwatch_Compliance_Violation__c> violations = DriftwatchLWCController.getViolations(null, 'Critical', null);
        Test.stopTest();

        System.assertEquals(2, violations.size(), 'Should return 2 Critical violations');
        for (Driftwatch_Compliance_Violation__c v : violations) {
            System.assertEquals('Critical', v.Severity__c);
        }
    }

    @isTest
    static void testGetViolations_filterByFramework() {
        Test.startTest();
        List<Driftwatch_Compliance_Violation__c> violations = DriftwatchLWCController.getViolations(null, null, 'HIPAA');
        Test.stopTest();

        System.assertEquals(1, violations.size(), 'Should return 1 HIPAA violation');
        System.assertEquals('HIPAA Keys', violations[0].Rule_Name__c);
    }

    @isTest
    static void testAcknowledgeViolation() {
        Driftwatch_Compliance_Violation__c v = [SELECT Id FROM Driftwatch_Compliance_Violation__c WHERE Rule_Name__c = 'SOC2 Opp Modify' LIMIT 1];

        Test.startTest();
        DriftwatchLWCController.acknowledgeViolation(v.Id, 'Reviewed and accepted risk');
        Test.stopTest();

        Driftwatch_Compliance_Violation__c updated = [SELECT Status__c, Resolution_Notes__c FROM Driftwatch_Compliance_Violation__c WHERE Id = :v.Id];
        System.assertEquals('Acknowledged', updated.Status__c);
        System.assertEquals('Reviewed and accepted risk', updated.Resolution_Notes__c);

        System.assertEquals(
            2,
            DriftwatchLWCController.getViolations(null, null, null).size(),
            'Acknowledged violations must not appear in the dashboard list'
        );
    }

    @isTest
    static void testRunManualScan() {
        Test.startTest();
        String runId = DriftwatchLWCController.runManualScan();
        Test.stopTest();

        System.assertNotEquals(null, runId, 'Run ID should not be null');
        List<Driftwatch_Compliance_Scan__c> runs = [SELECT Triggered_By__c FROM Driftwatch_Compliance_Scan__c WHERE Run_Id__c = :runId];
        System.assertEquals(1, runs.size());
        System.assertEquals('Manual', runs[0].Triggered_By__c);
    }

    @isTest
    static void testGetActiveRules() {
        Test.startTest();
        List<Driftwatch_Compliance_Rule__c> rules = DriftwatchLWCController.getActiveRules();
        Test.stopTest();

        System.assertNotEquals(null, rules, 'Should return a list (may be empty in test context)');
    }

    @isTest
    static void testGetPermissionCatalog_containsSystemAndThreshold() {
        Test.startTest();
        List<DriftwatchLWCController.PermissionCatalogRow> rows = DriftwatchLWCController.getPermissionCatalog();
        Test.stopTest();

        System.assert(rows.size() > 5, 'Catalog should include system PermissionSet fields plus object/field rows');

        Integer globalCount = 0;
        Integer userAccessCount = 0;
        Boolean foundThreshold = false;
        Boolean viewAllDataGloballyGrouped = false;
        Boolean modifyAllRecordsObjectTab = false;
        for (DriftwatchLWCController.PermissionCatalogRow r : rows) {
            if (r.configValue == 'MAX_PERMISSION_SETS:N') {
                foundThreshold = true;
                System.assertEquals('threshold', r.catalogTab);
            }
            if ('globalData'.equals(r.catalogTab)) {
                globalCount++;
            }
            if ('userAccess'.equals(r.catalogTab)) {
                userAccessCount++;
            }
            if (r.ruleCategory == 'System permission' && r.configValue == 'PermissionsViewAllData') {
                viewAllDataGloballyGrouped = true;
                System.assertEquals('globalData', r.catalogTab);
                System.assert(String.isNotBlank(r.displayLabel), 'Explorer should expose describe labels');
                System.assertEquals('PermissionsViewAllData', r.apexFieldApi);
            }
            if (r.configValue == 'PermissionsModifyAllRecords' && r.ruleCategory == 'Object or field permission') {
                modifyAllRecordsObjectTab = true;
                System.assertEquals('objectField', r.catalogTab);
            }
        }
        System.assert(foundThreshold, 'Should document MAX_PERMISSION_SETS:N threshold pattern');
        System.assert(globalCount > 0, 'Global data tab must list at least one org-wide privilege from PermissionSet schema');
        System.assert(userAccessCount > 0, 'User access tab must list curated user/admin privileges present in schema');
        System.assert(modifyAllRecordsObjectTab, 'Object-level Modify All Records belongs on object-field tab');
        System.assert(viewAllDataGloballyGrouped, 'Org should expose PermissionsViewAllData on PermissionSet schema');
    }
}
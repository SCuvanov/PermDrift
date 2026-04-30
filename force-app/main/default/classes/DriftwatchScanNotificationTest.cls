@isTest(SeeAllData=false)
private class DriftwatchScanNotificationTest {

    @isTest
    static void parseEmailsSplitsAndDedupes() {
        Test.startTest();
        List<String> o = DriftwatchScanNotification.parseEmails(
            'One@Corp.test; two@corp.test ; One@corp.test\nTHREE@corp.test'
        );
        Test.stopTest();

        System.assertEquals(3, o.size(), 'Should keep three distinct addresses preserving first casing token');
        System.assertEquals('One@Corp.test', o[0]);
    }

    @isTest
    static void sendsWhenSettingsEnabled() {
        upsert new Driftwatch_Settings__c(
            SetupOwnerId = UserInfo.getOrganizationId(),
            Send_Scan_Summary_Email__c = true,
            Notification_Emails__c = 'compliance@example.com'
        );

        Driftwatch_Compliance_Scan__c run = new Driftwatch_Compliance_Scan__c(
            Run_Id__c = 'notif-scan-1',
            Status__c = 'Completed',
            Triggered_By__c = 'Manual',
            Started_At__c = System.now(),
            Completed_At__c = System.now(),
            Total_Rules_Evaluated__c = 5,
            Critical_Violations__c = 1,
            Warning_Violations__c = 2
        );
        insert run;

        Integer beforeSent = DriftwatchScanNotification.scanSummaryEmailSentCountForTests;

        Test.startTest();
        DriftwatchScanNotification.sendAfterScan(run);
        Test.stopTest();

        System.assertEquals(
            beforeSent + 1,
            DriftwatchScanNotification.scanSummaryEmailSentCountForTests,
            'Configured recipients should dispatch one summary mail when send succeeds'
        );
    }
}

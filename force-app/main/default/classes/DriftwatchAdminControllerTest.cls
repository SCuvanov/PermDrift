@isTest(SeeAllData=false)
private class DriftwatchAdminControllerTest {

    @isTest
    static void saveEmailSettingsWritesHierarchy() {
        Test.startTest();
        DriftwatchAdminController.saveEmailSettings(true, 'a@test.org; b@test.org');
        Test.stopTest();

        Driftwatch_Settings__c s = Driftwatch_Settings__c.getOrgDefaults();
        System.assertEquals(true, s.Send_Scan_Summary_Email__c);
        System.assert(String.isNotBlank(s.Notification_Emails__c));
    }

    @isTest
    static void scheduleDailyScanCreatesCronJob() {
        Test.startTest();
        DriftwatchAdminController.AdminSettingsDTO dto =
            DriftwatchAdminController.scheduleDailyScan(9, 30);
        Test.stopTest();

        System.assertEquals(true, dto.hasScheduledJob, 'Tracked job row should resolve');
        System.assertEquals('0 30 9 * * ?', dto.cronExpression);

        String jobId = Driftwatch_Settings__c.getOrgDefaults().Scheduled_Job_Id__c;
        System.assertNotEquals(null, jobId);

        CronTrigger trig = [
            SELECT CronExpression, CronJobDetail.Name
            FROM CronTrigger
            WHERE Id = :jobId
            LIMIT 1
        ];
        System.assertEquals('0 30 9 * * ?', trig.CronExpression);
        System.assertEquals(
            DriftwatchSchedulingService.SCHEDULE_JOB_NAME,
            trig.CronJobDetail.Name
        );
    }

    @isTest
    static void clearScheduledScanAbortAndClearsSettings() {
        DriftwatchAdminController.scheduleDailyScan(11, 0);

        Test.startTest();
        DriftwatchAdminController.AdminSettingsDTO cleared = DriftwatchAdminController.clearScheduledScan();
        Test.stopTest();

        System.assertEquals(false, cleared.hasScheduledJob);

        Driftwatch_Settings__c s = Driftwatch_Settings__c.getOrgDefaults();
        System.assertEquals(null, s.Scheduled_Job_Id__c);
        System.assertEquals(null, s.Schedule_Cron_Expression__c);
    }

    @isTest
    static void invalidCronThrowsHandledException() {
        Boolean thrown = false;
        Test.startTest();
        try {
            DriftwatchSchedulingService.scheduleTracked('not-valid-cron');
        } catch (AuraHandledException e) {
            thrown = true;
        }
        Test.stopTest();
        System.assert(thrown, 'Invalid cron must surface Apex error');
    }
}

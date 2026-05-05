@isTest(SeeAllData=false)
private class PermDriftSchedulerTest {

    @isTest
    static void testSchedulerExecutesTriggersScan() {
        Test.startTest();
        String jobId = System.schedule(
            'DW Test Scheduler',
            '0 0 2 * * ?',
            new PermDriftScheduler()
        );
        Test.stopTest();

        System.assertNotEquals(null, jobId, 'Scheduled job ID should not be null');

        List<PermDrift_Compliance_Scan__c> runs = [
            SELECT Triggered_By__c FROM PermDrift_Compliance_Scan__c ORDER BY CreatedDate DESC LIMIT 1
        ];
        System.assert(!runs.isEmpty(), 'At least one Compliance Scan should have been created');
        System.assertEquals('Scheduled', runs[0].Triggered_By__c);
    }

    @isTest
    static void testScheduleDailyAt2amHelper() {
        Test.startTest();
        String jobId = PermDriftScheduler.scheduleDailyAt2am();
        Test.stopTest();

        System.assertNotEquals(null, jobId, 'scheduleDailyAt2am() should return a job ID');
    }
}
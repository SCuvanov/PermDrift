public inherited sharing class DriftwatchSchedulingService {
    public static final String SCHEDULE_JOB_NAME = 'Driftwatch Scheduled Scan';

    private static Driftwatch_Settings__c orgStub() {
        Driftwatch_Settings__c s = Driftwatch_Settings__c.getOrgDefaults();
        if (s == null || s.Id == null) {
            return new Driftwatch_Settings__c(SetupOwnerId = UserInfo.getOrganizationId());
        }
        return s;
    }

    public static String buildDailyCron(Integer hourOfDay, Integer minuteOfHour) {
        if (hourOfDay == null || minuteOfHour == null
            || hourOfDay < 0 || hourOfDay > 23 || minuteOfHour < 0 || minuteOfHour > 59) {
            throw new AuraHandledException('Invalid Time: Use Hour 0–23 And Minute 0–59.');
        }
        return '0 ' + minuteOfHour + ' ' + hourOfDay + ' * * ?';
    }

    public static String scheduleTracked(String cronExpression) {
        if (String.isBlank(cronExpression)) {
            throw new AuraHandledException('Cron Expression Is Required.');
        }
        String cron = cronExpression.trim();
        if (cron.length() > 80) {
            throw new AuraHandledException('Cron Expression Is Too Long (Max 80 Characters).');
        }

        Driftwatch_Settings__c cfg = orgStub();
        if (String.isNotBlank(cfg.Scheduled_Job_Id__c)) {
            try {
                System.abortJob(cfg.Scheduled_Job_Id__c);
            } catch (Exception e) {
                // Completed, deleted, or invalid id
            }
        }

        String jobId;
        try {
            jobId = System.schedule(SCHEDULE_JOB_NAME, cron, new DriftwatchScheduler());
        } catch (Exception e) {
            throw new AuraHandledException(
                'Salesforce Could Not Schedule This Expression. '
                + 'Expected A Valid Schedulable Cron (Example: "0 0 2 * * ?" Daily At 02:00).'
            );
        }

        cfg.Scheduled_Job_Id__c = jobId;
        cfg.Schedule_Cron_Expression__c = cron;
        upsert cfg;
        return jobId;
    }

    public static void clearSchedule() {
        Driftwatch_Settings__c cfg = orgStub();
        if (String.isNotBlank(cfg.Scheduled_Job_Id__c)) {
            try {
                System.abortJob(cfg.Scheduled_Job_Id__c);
            } catch (Exception e) {
                // idle
            }
        }
        cfg.Scheduled_Job_Id__c = null;
        cfg.Schedule_Cron_Expression__c = null;
        upsert cfg;
    }
}

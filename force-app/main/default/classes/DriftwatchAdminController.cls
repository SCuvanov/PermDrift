public without sharing class DriftwatchAdminController {

    public class AdminSettingsDTO {
        @AuraEnabled public Boolean sendScanSummaryEmail { get; set; }
        @AuraEnabled public String notificationEmails { get; set; }
        @AuraEnabled public Boolean hasScheduledJob { get; set; }
        @AuraEnabled public String cronExpression { get; set; }
        @AuraEnabled public Datetime nextFireTime { get; set; }
        @AuraEnabled public String scheduleState { get; set; }
        @AuraEnabled public Integer parsedDailyHour { get; set; }
        @AuraEnabled public Integer parsedDailyMinute { get; set; }
        @AuraEnabled public String scheduleJobName { get; set; }
        @AuraEnabled public String userTimeZoneLabel { get; set; }
        @AuraEnabled public String slackWebhookUrl { get; set; }
        @AuraEnabled public String jiraApiUrl { get; set; }
        @AuraEnabled public String jiraProjectKey { get; set; }
    }

    public class ScheduledScanEntry {
        @AuraEnabled public String cronExpression { get; set; }
        @AuraEnabled public Datetime nextFireTime { get; set; }
        @AuraEnabled public String state { get; set; }
        @AuraEnabled public String jobName { get; set; }
    }

    @AuraEnabled
    public static AdminSettingsDTO getAdminSettings() {
        AdminSettingsDTO dto = new AdminSettingsDTO();
        dto.userTimeZoneLabel = UserInfo.getTimeZone().getDisplayName();
        dto.scheduleJobName = DriftwatchSchedulingService.SCHEDULE_JOB_NAME;
        dto.notificationEmails = '';
        dto.sendScanSummaryEmail = false;
        dto.hasScheduledJob = false;

        Driftwatch_Settings__c cfg = Driftwatch_Settings__c.getOrgDefaults();
        if (cfg != null) {
            dto.sendScanSummaryEmail = cfg.Send_Scan_Summary_Email__c == true;
            dto.notificationEmails = cfg.Notification_Emails__c != null ? cfg.Notification_Emails__c : '';
            dto.slackWebhookUrl   = cfg.Slack_Webhook_URL__c != null ? cfg.Slack_Webhook_URL__c : '';
            dto.jiraApiUrl        = cfg.Jira_Webhook_URL__c != null ? cfg.Jira_Webhook_URL__c : '';
            dto.jiraProjectKey    = cfg.Jira_Project_Key__c != null ? cfg.Jira_Project_Key__c : '';
        }

        String cronStored = '';
        String jobId;
        if (cfg != null) {
            cronStored = cfg.Schedule_Cron_Expression__c != null ? cfg.Schedule_Cron_Expression__c : '';
            jobId = cfg.Scheduled_Job_Id__c;
        }

        if (String.isNotBlank(jobId)) {
            List<CronTrigger> ctr = [
                SELECT CronExpression, NextFireTime, State
                FROM CronTrigger
                WHERE Id = :jobId
                LIMIT 1
            ];
            if (!ctr.isEmpty()) {
                dto.hasScheduledJob = true;
                dto.cronExpression = ctr[0].CronExpression;
                dto.nextFireTime = ctr[0].NextFireTime;
                dto.scheduleState = ctr[0].State;
            } else if (!String.isBlank(cronStored)) {
                dto.cronExpression = cronStored;
                dto.scheduleState = 'NOT_FOUND_OR_COMPLETED';
            }
        } else if (!String.isBlank(cronStored)) {
            dto.cronExpression = cronStored;
        }

        List<Integer> hm = parseSimpleDailyCron(dto.cronExpression);
        if (!hm.isEmpty()) {
            dto.parsedDailyHour = hm[0];
            dto.parsedDailyMinute = hm[1];
        }
        return dto;
    }

    private static List<Integer> parseSimpleDailyCron(String cronExpr) {
        List<Integer> empty = new List<Integer>();
        if (String.isBlank(cronExpr)) {
            return empty;
        }
        List<String> p = cronExpr.trim().split('\\s+');
        if (p.size() < 6) {
            return empty;
        }
        if (!'0'.equals(p[0]) || !'*'.equals(p[3]) || !'*'.equals(p[4]) || !'?'.equals(p[5])) {
            return empty;
        }
        try {
            Integer minuteOfHour = Integer.valueOf(p[1]);
            Integer hourOfDay = Integer.valueOf(p[2]);
            return new List<Integer>{ hourOfDay, minuteOfHour };
        } catch (Exception e) {
            return empty;
        }
    }

    @AuraEnabled
    public static void saveEmailSettings(Boolean sendScanSummaryEmail, String notificationEmails) {
        Driftwatch_Settings__c s = Driftwatch_Settings__c.getOrgDefaults();
        if (s == null || s.Id == null) {
            s = new Driftwatch_Settings__c(SetupOwnerId = UserInfo.getOrganizationId());
        }
        s.Send_Scan_Summary_Email__c = sendScanSummaryEmail == true;
        s.Notification_Emails__c = notificationEmails != null ? notificationEmails : '';
        upsert s;
    }

    @AuraEnabled
    public static AdminSettingsDTO scheduleDailyScan(Integer hourOfDay, Integer minuteOfHour) {
        String cron = DriftwatchSchedulingService.buildDailyCron(hourOfDay, minuteOfHour);
        DriftwatchSchedulingService.scheduleTracked(cron);
        return getAdminSettings();
    }

    @AuraEnabled
    public static AdminSettingsDTO scheduleWithCron(String cronExpression) {
        DriftwatchSchedulingService.scheduleTracked(cronExpression);
        return getAdminSettings();
    }

    @AuraEnabled
    public static AdminSettingsDTO clearScheduledScan() {
        DriftwatchSchedulingService.clearSchedule();
        return getAdminSettings();
    }

    @AuraEnabled
    public static void saveWebhookSettings(String slackWebhookUrl, String jiraApiUrl, String jiraProjectKey, String jiraToken) {
        Driftwatch_Settings__c s = Driftwatch_Settings__c.getOrgDefaults();
        if (s == null || s.Id == null) {
            s = new Driftwatch_Settings__c(SetupOwnerId = UserInfo.getOrganizationId());
        }
        s.Slack_Webhook_URL__c = slackWebhookUrl != null ? slackWebhookUrl.trim() : '';
        s.Jira_Webhook_URL__c  = jiraApiUrl != null ? jiraApiUrl.trim() : '';
        s.Jira_Project_Key__c  = jiraProjectKey != null ? jiraProjectKey.trim() : '';
        if (String.isNotBlank(jiraToken)) {
            s.Jira_Token__c = jiraToken.trim();
        }
        upsert s;
    }

    @AuraEnabled
    public static Integer scheduleSnoozeExpirer() {
        String cronExpr = '0 0 * * * ?';
        System.schedule('Driftwatch Snooze Expirer', cronExpr, new DriftwatchSnoozeExpirer());
        return DriftwatchSnoozeExpirer.expireSnoozes();
    }

    @AuraEnabled(cacheable=true)
    public static List<ScheduledScanEntry> getScheduledJobs() {
        List<ScheduledScanEntry> entries = new List<ScheduledScanEntry>();
        for (CronTrigger ct : [
            SELECT CronJobDetail.Name, CronExpression, NextFireTime, State
            FROM CronTrigger
            WHERE CronJobDetail.Name LIKE 'Driftwatch%'
            ORDER BY NextFireTime ASC
            LIMIT 20
        ]) {
            ScheduledScanEntry e = new ScheduledScanEntry();
            e.jobName       = ct.CronJobDetail.Name;
            e.cronExpression = ct.CronExpression;
            e.nextFireTime  = ct.NextFireTime;
            e.state         = ct.State;
            entries.add(e);
        }
        return entries;
    }
}
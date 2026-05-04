public with sharing class DriftwatchSnoozeExpirer implements Schedulable {

    public void execute(SchedulableContext sc) {
        expireSnoozes();
    }

    /**
     * Re-opens violations whose Snoozed_Until__c has passed.
     * Safe to call from triggers, scheduled jobs, or admin UI.
     */
    public static Integer expireSnoozes() {
        List<Driftwatch_Compliance_Violation__c> expired = [
            SELECT Id, Status__c, Snoozed_Until__c
            FROM Driftwatch_Compliance_Violation__c
            WHERE Status__c = 'Snoozed'
            AND Snoozed_Until__c <= :System.now()
        ];

        if (expired.isEmpty()) return 0;

        for (Driftwatch_Compliance_Violation__c v : expired) {
            v.Status__c         = 'Open';
            v.Snoozed_Until__c  = null;
            v.Snooze_Reason__c  = null;
        }

        update expired;
        return expired.size();
    }
}
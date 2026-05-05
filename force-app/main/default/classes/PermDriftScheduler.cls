global with sharing class PermDriftScheduler implements Schedulable {

    global void execute(SchedulableContext sc) {
        PermDriftRuleEngine.runScan('Scheduled');
    }

    // Developer shortcut: same as Admin tab daily 02:00 or PermDriftSchedulingService.scheduleTracked('0 0 2 * * ?').
    public static String scheduleDailyAt2am() {
        return PermDriftSchedulingService.scheduleTracked('0 0 2 * * ?');
    }
}
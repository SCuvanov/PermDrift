global with sharing class DriftwatchScheduler implements Schedulable {

    global void execute(SchedulableContext sc) {
        DriftwatchRuleEngine.runScan('Scheduled');
    }

    // Developer shortcut: same as Admin tab daily 02:00 or DriftwatchSchedulingService.scheduleTracked('0 0 2 * * ?').
    public static String scheduleDailyAt2am() {
        return DriftwatchSchedulingService.scheduleTracked('0 0 2 * * ?');
    }
}
global with sharing class DriftwatchScheduler implements Schedulable {

    global void execute(SchedulableContext sc) {
        DriftwatchRuleEngine.runScan('Scheduled');
    }

    // Call this from anonymous Apex to activate the daily 2am schedule:
    //   System.schedule('Driftwatch Daily Scan', '0 0 2 * * ?', new DriftwatchScheduler());
    public static String scheduleDailyAt2am() {
        return System.schedule(
            'Driftwatch Daily Scan',
            '0 0 2 * * ?',
            new DriftwatchScheduler()
        );
    }
}
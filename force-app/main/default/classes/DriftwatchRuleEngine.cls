public with sharing class DriftwatchRuleEngine {

    public static String runScan(String triggeredBy) {
        List<Driftwatch_Compliance_Rule__c> rules = [
            SELECT Id, Rule_Display_Name__c, Rule_Code__c,
                   Object_API_Name__c, Field_API_Name__c,
                   Forbidden_Permission__c,
                   Allowed_Permission_Sets__c, Allowed_Profiles__c, Allowed_Roles__c,
                   Allowed_Users__c,
                   Blocked_Permission_Sets__c, Blocked_Profiles__c, Blocked_Roles__c,
                   Blocked_Users__c,
                   Severity__c, Framework__c, Rule_Description__c, Is_Active__c
            FROM Driftwatch_Compliance_Rule__c
            WHERE Is_Active__c = true
        ];
        return runScan(triggeredBy, rules);
    }

    public static String runScan(String triggeredBy, List<Driftwatch_Compliance_Rule__c> rules) {
        String runId = EncodingUtil.convertToHex(Crypto.generateAesKey(128)).substring(0, 32);

        Driftwatch_Compliance_Scan__c scanRun = new Driftwatch_Compliance_Scan__c(
            Run_Id__c      = runId,
            Started_At__c  = System.now(),
            Status__c      = 'Running',
            Triggered_By__c = triggeredBy,
            Total_Rules_Evaluated__c = rules.size()
        );
        insert scanRun;

        List<Driftwatch_Compliance_Violation__c> allViolations = new List<Driftwatch_Compliance_Violation__c>();
        Exception caughtEx;

        try {
            for (Driftwatch_Compliance_Rule__c rule : rules) {
                List<Driftwatch_Compliance_Violation__c> ruleViolations =
                    DriftwatchRuleEvaluator.evaluate(rule, scanRun.Id, runId);
                allViolations.addAll(ruleViolations);
            }

            if (!allViolations.isEmpty()) {
                insert allViolations;
                DriftwatchRemediationService.processAutoRemediation(allViolations);
            }

            Integer criticalCount = 0;
            Integer warningCount  = 0;
            for (Driftwatch_Compliance_Violation__c v : allViolations) {
                if (v.Severity__c == 'Critical') {
                    criticalCount++;
                } else {
                    warningCount++;
                }
            }

            scanRun.Status__c              = 'Completed';
            scanRun.Completed_At__c        = System.now();
            scanRun.Critical_Violations__c = criticalCount;
            scanRun.Warning_Violations__c  = warningCount;

        } catch (Exception e) {
            caughtEx = e;
            scanRun.Status__c       = 'Failed';
            scanRun.Completed_At__c = System.now();
        } finally {
            update scanRun;
        }

        DriftwatchScanNotification.sendAfterScan(scanRun);
        DriftwatchWebhookService.notifyAfterScan(
            runId,
            (Integer) scanRun.Critical_Violations__c,
            (Integer) scanRun.Warning_Violations__c
        );

        if (caughtEx != null) {
            throw caughtEx;
        }
        return runId;
    }
}
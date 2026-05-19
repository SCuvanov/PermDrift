public inherited sharing class PermDriftScanNotification {

    private static final Integer MAX_RECIPIENTS = 25;

    @TestVisible
    public static Integer scanSummaryEmailSentCountForTests = 0;

    public static void sendAfterScan(PermDrift_Compliance_Scan__c scanRun) {
        try {
            if (scanRun == null || scanRun.Id == null) {
                System.debug(LoggingLevel.WARN, 'PermDriftScanNotification: skipping — scanRun is null or has no Id');
                return;
            }
            PermDrift_Settings__c cfg = PermDrift_Settings__c.getOrgDefaults();
            if (cfg == null) {
                System.debug(LoggingLevel.WARN, 'PermDriftScanNotification: skipping — no PermDrift_Settings__c org defaults found');
                return;
            }
            if (cfg.Send_Scan_Summary_Email__c != true) {
                System.debug(LoggingLevel.WARN, 'PermDriftScanNotification: skipping — Send_Scan_Summary_Email__c is false');
                return;
            }
            if (String.isBlank(cfg.Notification_Emails__c)) {
                System.debug(LoggingLevel.WARN, 'PermDriftScanNotification: skipping — Notification_Emails__c is blank');
                return;
            }
            List<String> to = parseEmails(cfg.Notification_Emails__c);
            if (to.isEmpty()) {
                System.debug(LoggingLevel.WARN, 'PermDriftScanNotification: skipping — no valid email addresses parsed from: ' + cfg.Notification_Emails__c);
                return;
            }
            if (to.size() > MAX_RECIPIENTS) {
                List<String> trimmed = new List<String>();
                for (Integer i = 0; i < MAX_RECIPIENTS; i++) {
                    trimmed.add(to[i]);
                }
                to = trimmed;
            }

            Organization org = [SELECT Name FROM Organization LIMIT 1];
            String base = Url.getOrgDomainUrl().toExternalForm();
            String scanUrl = base + '/lightning/r/PermDrift_Compliance_Scan__c/' + scanRun.Id + '/view';

            Integer crit = scanRun.Critical_Violations__c != null ? scanRun.Critical_Violations__c.intValue() : 0;
            Integer warn = scanRun.Warning_Violations__c != null ? scanRun.Warning_Violations__c.intValue() : 0;
            Boolean failed = scanRun.Status__c == 'Failed';

            Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
            mail.setToAddresses(to);
            mail.setSubject(
                '[PermDrift] Scan ' + (failed ? 'Failed' : 'Completed') + ' — ' + org.Name + ' — '
                + System.now().format('MMMM d, yyyy')
            );
            mail.setPlainTextBody(
                buildBody(scanRun, org.Name, scanUrl, crit, warn, failed)
            );
            mail.setSenderDisplayName('PermDrift');
            mail.setSaveAsActivity(false);
            List<OrgWideEmailAddress> owea = [
                SELECT Id FROM OrgWideEmailAddress
                WHERE IsAllowAllProfiles = true OR DisplayName != null
                LIMIT 1
            ];
            if (!owea.isEmpty()) {
                mail.setOrgWideEmailAddressId(owea[0].Id);
            }
            if (Test.isRunningTest()) {
                scanSummaryEmailSentCountForTests++;
            }
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ mail });
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'PermDriftScanNotification: ' + e.getMessage());
        }
    }

    @TestVisible
    static List<String> parseEmails(String raw) {
        List<String> out = new List<String>();
        if (String.isBlank(raw)) {
            return out;
        }
        for (String part : raw.split('[;,\\n\\r]+')) {
            if (part == null) {
                continue;
            }
            String trimmed = part.trim();
            if (trimmed.length() > 0 && plausibleEmail(trimmed.toLowerCase())) {
                out.add(trimmed);
            }
        }
        return dedupePreserveOrder(out);
    }

    private static List<String> dedupePreserveOrder(List<String> inList) {
        Set<String> seen = new Set<String>();
        List<String> outList = new List<String>();
        for (String e : inList) {
            String key = e.toLowerCase();
            if (!seen.contains(key)) {
                seen.add(key);
                outList.add(e);
            }
        }
        return outList;
    }

    private static Boolean plausibleEmail(String lower) {
        return Pattern.matches(
            '^[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z]{2,}$',
            lower
        );
    }

    private static String buildBody(
        PermDrift_Compliance_Scan__c scanRun,
        String orgName,
        String scanUrl,
        Integer criticalCount,
        Integer warningCount,
        Boolean failed
    ) {
        String lines =
            'Organization: ' + orgName + '\n' +
            'Run Id: ' + scanRun.Run_Id__c + '\n' +
            'Triggered By: ' + scanRun.Triggered_By__c + '\n' +
            'Status: ' + scanRun.Status__c + '\n' +
            'Rules Evaluated: ' + (scanRun.Total_Rules_Evaluated__c != null
                ? String.valueOf(scanRun.Total_Rules_Evaluated__c.intValue())
                : '—') +
            '\n';
        if (!failed) {
            lines +=
                'Critical Violations: ' + criticalCount + '\n' +
                'Warning Violations: ' + warningCount + '\n';
        }
        lines += '\nOpen the scan record in Salesforce:\n' + scanUrl + '\n';
        return lines;
    }
}
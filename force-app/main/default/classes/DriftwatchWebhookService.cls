public with sharing class DriftwatchWebhookService {

    /**
     * Called after a scan completes. Fires Slack and Jira notifications
     * based on org settings and violation severity thresholds.
     */
    @future(callout=true)
    public static void notifyAfterScan(String scanRunId, Integer criticalCount, Integer warningCount) {
        Driftwatch_Settings__c cfg = Driftwatch_Settings__c.getOrgDefaults();
        if (cfg == null) return;

        String slackUrl = cfg.Slack_Webhook_URL__c;
        String jiraUrl  = cfg.Jira_Webhook_URL__c;
        String jiraKey  = cfg.Jira_Project_Key__c;
        String jiraToken = cfg.Jira_Token__c;

        if (String.isBlank(slackUrl) && String.isBlank(jiraUrl)) return;

        Integer total = (criticalCount != null ? criticalCount : 0) +
                        (warningCount != null ? warningCount : 0);

        if (total == 0) return;

        if (String.isNotBlank(slackUrl)) {
            sendSlackNotification(slackUrl, scanRunId, criticalCount, warningCount);
        }

        if (String.isNotBlank(jiraUrl) && String.isNotBlank(jiraKey) && criticalCount != null && criticalCount > 0) {
            createJiraTicket(jiraUrl, jiraKey, jiraToken, scanRunId, criticalCount, warningCount);
        }
    }

    private static void sendSlackNotification(
        String webhookUrl,
        String scanRunId,
        Integer criticalCount,
        Integer warningCount
    ) {
        String emoji = criticalCount != null && criticalCount > 0 ? ':rotating_light:' : ':warning:';
        String critLine = criticalCount != null && criticalCount > 0
            ? '*Critical:* ' + criticalCount + '\n'
            : '';
        String warnLine = warningCount != null && warningCount > 0
            ? '*Warning:* ' + warningCount + '\n'
            : '';

        String payload =
            '{' +
            '"text": "' + emoji + ' *Driftwatch Scan Complete* — Scan ID: `' + scanRunId + '`",' +
            '"blocks": [' +
              '{' +
                '"type": "section",' +
                '"text": {' +
                  '"type": "mrkdwn",' +
                  '"text": "' + emoji + ' *Driftwatch Compliance Scan Alert*\\n' +
                  'Scan run `' + escapeJson(scanRunId) + '` detected violations:\\n' +
                  escapeJson(critLine) +
                  escapeJson(warnLine) +
                  'Review violations in your Salesforce org."' +
                '}' +
              '}' +
            ']}';

        HttpRequest req = new HttpRequest();
        req.setEndpoint(webhookUrl);
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setBody(payload);
        req.setTimeout(10000);

        try {
            Http http = new Http();
            HttpResponse res = http.send(req);
            if (res.getStatusCode() != 200) {
                System.debug(LoggingLevel.WARN, 'Driftwatch Slack notification returned: ' + res.getStatusCode());
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Driftwatch Slack notification failed: ' + e.getMessage());
        }
    }

    private static void createJiraTicket(
        String jiraBaseUrl,
        String projectKey,
        String apiToken,
        String scanRunId,
        Integer criticalCount,
        Integer warningCount
    ) {
        String summary = 'Driftwatch: ' + criticalCount + ' critical violation(s) detected — scan ' + scanRunId;
        String description =
            'Driftwatch compliance scan ' + scanRunId + ' detected:\\n' +
            '- Critical violations: ' + criticalCount + '\\n' +
            '- Warning violations: ' + (warningCount != null ? warningCount : 0) + '\\n\\n' +
            'Review and remediate these violations in Salesforce Driftwatch.';

        String payload =
            '{"fields": {' +
              '"project": {"key": "' + escapeJson(projectKey) + '"},' +
              '"summary": "' + escapeJson(summary) + '",' +
              '"description": "' + escapeJson(description) + '",' +
              '"issuetype": {"name": "Bug"},' +
              '"priority": {"name": "High"}' +
            '}}';

        HttpRequest req = new HttpRequest();
        req.setEndpoint(jiraBaseUrl.removeEnd('/') + '/rest/api/2/issue');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        if (String.isNotBlank(apiToken)) {
            req.setHeader('Authorization', 'Basic ' + apiToken);
        }
        req.setBody(payload);
        req.setTimeout(15000);

        try {
            Http http = new Http();
            HttpResponse res = http.send(req);
            if (res.getStatusCode() < 200 || res.getStatusCode() >= 300) {
                System.debug(LoggingLevel.WARN, 'Driftwatch Jira ticket creation returned: ' + res.getStatusCode() + ' ' + res.getBody());
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.ERROR, 'Driftwatch Jira notification failed: ' + e.getMessage());
        }
    }

    private static String escapeJson(String s) {
        if (s == null) return '';
        return s.replace('\\', '\\\\')
                .replace('"', '\\"')
                .replace('\n', '\\n')
                .replace('\r', '\\r')
                .replace('\t', '\\t');
    }
}
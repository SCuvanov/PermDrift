public with sharing class DriftwatchRemediationService {

    /**
     * Attempts to auto-remediate a violation by revoking the offending permission set assignment.
     * Only applies to Permission Set violations (not profile-backed or threshold violations).
     * Returns a log entry describing the outcome.
     */
    public static String remediate(Driftwatch_Compliance_Violation__c violation) {
        String principal = violation.Offending_Principal__c;
        String technicalCause = violation.Technical_Cause__c;

        if (String.isBlank(principal)) {
            return 'Cannot remediate: no offending principal identified.';
        }

        if (technicalCause != null && technicalCause.contains('via Profile:')) {
            return 'Cannot auto-remediate profile-backed permission: manual admin action required.';
        }

        if (violation.Compliance_Rule__r != null
                && violation.Compliance_Rule__r.Forbidden_Permission__c != null
                && violation.Compliance_Rule__r.Forbidden_Permission__c.startsWith('MAX_PERMISSION_SETS:')) {
            return 'Cannot auto-remediate threshold violations: identify and remove specific permission sets manually.';
        }

        // Find the named permission set
        List<PermissionSet> psList = [
            SELECT Id, Name FROM PermissionSet
            WHERE Name = :principal AND IsOwnedByProfile = false
            LIMIT 1
        ];

        if (psList.isEmpty()) {
            return 'Cannot remediate: permission set "' + principal + '" not found or is profile-backed.';
        }
        Id psId = psList[0].Id;

        // Determine impacted users from the violation's Impacted_Users__c field
        List<String> usernames = new List<String>();
        if (String.isNotBlank(violation.Impacted_Users__c)) {
            for (String entry : violation.Impacted_Users__c.split(';')) {
                String trimmed = entry.trim();
                if (String.isBlank(trimmed)) continue;
                // Format: "Full Name (username@org.com)"
                Pattern p = Pattern.compile('\\(([^)]+)\\)\\s*$');
                Matcher m = p.matcher(trimmed);
                if (m.find()) {
                    usernames.add(m.group(1).trim());
                }
            }
        }

        if (usernames.isEmpty()) {
            return 'Cannot remediate: no impacted user usernames found in violation record.';
        }

        List<User> users = [
            SELECT Id, Username, Name, Email FROM User
            WHERE Username IN :usernames AND IsActive = true
        ];

        if (users.isEmpty()) {
            return 'Cannot remediate: no active users matched the impacted user list.';
        }

        Set<Id> userIds = new Set<Id>();
        Map<Id, User> userById = new Map<Id, User>();
        for (User u : users) {
            userIds.add(u.Id);
            userById.put(u.Id, u);
        }

        List<PermissionSetAssignment> assignments = [
            SELECT Id, AssigneeId, Assignee.Username, Assignee.Name, Assignee.Email
            FROM PermissionSetAssignment
            WHERE PermissionSetId = :psId AND AssigneeId IN :userIds
        ];

        if (assignments.isEmpty()) {
            return 'No active permission set assignments found to revoke.';
        }

        List<String> revokedUsers = new List<String>();
        List<String> errors = new List<String>();

        Database.DeleteResult[] results = Database.delete(assignments, false);
        for (Integer i = 0; i < results.size(); i++) {
            Database.DeleteResult dr = results[i];
            PermissionSetAssignment psa = assignments[i];
            if (dr.isSuccess()) {
                // Format: "User Name (email)"
                String userName = psa.Assignee != null && psa.Assignee.Name != null 
                    ? psa.Assignee.Name 
                    : 'Unknown User';
                String userEmail = psa.Assignee != null && psa.Assignee.Email != null 
                    ? psa.Assignee.Email 
                    : (psa.Assignee != null ? psa.Assignee.Username : 'unknown');
                revokedUsers.add(userName + ' (' + userEmail + ')');
            } else {
                String errMsg = dr.getErrors().isEmpty() ? 'Unknown error' : dr.getErrors()[0].getMessage();
                User u = userById.get(psa.AssigneeId);
                String userDisplay = u != null ? u.Name + ' (' + u.Email + ')' : String.valueOf(psa.AssigneeId);
                errors.add('Failed for ' + userDisplay + ': ' + errMsg);
            }
        }

        String log = '';
        if (!revokedUsers.isEmpty()) {
            log += 'Revoked Permission Set: ' + principal + ' from: ' + String.join(revokedUsers, ', ') + '.';
        }
        if (!errors.isEmpty()) {
            log += (log != '' ? ' ' : '') + 'Errors: ' + String.join(errors, '; ');
        }
        return log;
    }

    /**
     * Called from DriftwatchRuleEngine after violations are inserted.
     * Processes all violations for rules with Auto_Remediate__c = true.
     */
    public static void processAutoRemediation(List<Driftwatch_Compliance_Violation__c> violations) {
        if (violations == null || violations.isEmpty()) return;

        Set<Id> ruleIds = new Set<Id>();
        for (Driftwatch_Compliance_Violation__c v : violations) {
            if (v.Compliance_Rule__c != null) ruleIds.add(v.Compliance_Rule__c);
        }

        Map<Id, Driftwatch_Compliance_Rule__c> autoRules = new Map<Id, Driftwatch_Compliance_Rule__c>([
            SELECT Id, Auto_Remediate__c, Forbidden_Permission__c
            FROM Driftwatch_Compliance_Rule__c
            WHERE Id IN :ruleIds AND Auto_Remediate__c = true
        ]);

        if (autoRules.isEmpty()) return;

        List<Id> violationIds = new List<Id>();
        for (Driftwatch_Compliance_Violation__c v : violations) {
            if (autoRules.containsKey(v.Compliance_Rule__c)) {
                violationIds.add(v.Id);
            }
        }

        if (violationIds.isEmpty()) return;

        List<Driftwatch_Compliance_Violation__c> fullViolations = [
            SELECT Id, Compliance_Rule__c, Offending_Principal__c, Impacted_Users__c,
                   Technical_Cause__c,
                   Compliance_Rule__r.Forbidden_Permission__c, Compliance_Rule__r.Auto_Remediate__c
            FROM Driftwatch_Compliance_Violation__c
            WHERE Id IN :violationIds
        ];

        List<Driftwatch_Compliance_Violation__c> toUpdate = new List<Driftwatch_Compliance_Violation__c>();
        for (Driftwatch_Compliance_Violation__c v : fullViolations) {
            if (!autoRules.containsKey(v.Compliance_Rule__c)) continue;

            String log = remediate(v);
            Boolean success = log.startsWith('Revoked');

            toUpdate.add(new Driftwatch_Compliance_Violation__c(
                Id = v.Id,
                Remediation_Status__c = success ? 'Completed' : 'Failed',
                Remediated_At__c = System.now(),
                Remediation_Log__c = log,
                Status__c = success ? 'Auto-Remediated' : 'Open'
            ));
        }

        if (!toUpdate.isEmpty()) {
            update toUpdate;
        }
    }
}
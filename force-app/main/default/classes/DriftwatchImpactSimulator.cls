public with sharing class DriftwatchImpactSimulator {

    public class SimulationResult {
        @AuraEnabled public String ruleName { get; set; }
        @AuraEnabled public String ruleCode { get; set; }
        @AuraEnabled public String severity { get; set; }
        @AuraEnabled public String framework { get; set; }
        @AuraEnabled public String reason { get; set; }
        @AuraEnabled public Boolean wouldViolate { get; set; }
    }

    /**
     * Evaluates which active compliance rules would be violated if the given
     * permission set were assigned to the given user.
     *
     * This is a read-only simulation — no data is written.
     */
    public static List<SimulationResult> simulate(String permissionSetName, String username) {
        List<SimulationResult> results = new List<SimulationResult>();

        if (String.isBlank(permissionSetName) || String.isBlank(username)) {
            return results;
        }

        // Resolve the permission set
        List<PermissionSet> psList = [
            SELECT Id, Name, IsOwnedByProfile
            FROM PermissionSet
            WHERE Name = :permissionSetName
            LIMIT 1
        ];
        if (psList.isEmpty()) return results;
        PermissionSet ps = psList[0];

        // Resolve the user
        List<User> userList = [
            SELECT Id, Username, Name, ProfileId, Profile.Name, UserRoleId, UserRole.Name
            FROM User
            WHERE Username = :username AND IsActive = true
            LIMIT 1
        ];
        if (userList.isEmpty()) return results;
        User u = userList[0];

        // Load active rules
        List<Driftwatch_Compliance_Rule__c> rules = [
            SELECT Id, Rule_Display_Name__c, Rule_Code__c,
                   Object_API_Name__c, Field_API_Name__c,
                   Forbidden_Permission__c,
                   Allowed_Permission_Sets__c, Allowed_Profiles__c, Allowed_Roles__c, Allowed_Users__c,
                   Blocked_Permission_Sets__c, Blocked_Profiles__c, Blocked_Roles__c, Blocked_Users__c,
                   Severity__c, Framework__c, Rule_Description__c
            FROM Driftwatch_Compliance_Rule__c
            WHERE Is_Active__c = true
        ];

        String profileName = u.Profile != null ? u.Profile.Name : null;
        String roleName    = u.UserRole != null ? u.UserRole.Name : null;

        for (Driftwatch_Compliance_Rule__c rule : rules) {
            SimulationResult result = evaluateRuleForAssignment(rule, ps, u, permissionSetName, profileName, roleName);
            if (result != null) {
                results.add(result);
            }
        }

        return results;
    }

    private static SimulationResult evaluateRuleForAssignment(
        Driftwatch_Compliance_Rule__c rule,
        PermissionSet ps,
        User u,
        String psName,
        String profileName,
        String roleName
    ) {
        String forbidden = rule.Forbidden_Permission__c;
        if (String.isBlank(forbidden)) return null;

        Set<String> allowedPS       = parseCSV(rule.Allowed_Permission_Sets__c);
        Set<String> allowedProfiles = parseCSV(rule.Allowed_Profiles__c);
        Set<String> allowedRoles    = parseCSV(rule.Allowed_Roles__c);
        Set<String> allowedUsers    = parseCSV(rule.Allowed_Users__c);
        Set<String> blockedPS       = parseCSV(rule.Blocked_Permission_Sets__c);
        Set<String> blockedProfiles = parseCSV(rule.Blocked_Profiles__c);
        Set<String> blockedRoles    = parseCSV(rule.Blocked_Roles__c);
        Set<String> blockedUsers    = parseCSV(rule.Blocked_Users__c);

        // Check if this permission set is exempt (allowed)
        if (!blockedPS.contains(psName) && allowedPS.contains(psName)) {
            return buildResult(rule, false, 'Permission set "' + psName + '" is on the allow list for this rule.');
        }

        // Check if user is exempt
        if (!blockedUsers.contains(u.Username)) {
            if (allowedUsers.contains(u.Username)) {
                return buildResult(rule, false, 'User "' + u.Username + '" is on the allow list for this rule.');
            }
            if (roleName != null && allowedRoles.contains(roleName) && !blockedRoles.contains(roleName)) {
                return buildResult(rule, false, 'User role "' + roleName + '" is on the allow list for this rule.');
            }
            if (profileName != null && allowedProfiles.contains(profileName) && !blockedProfiles.contains(profileName)) {
                return buildResult(rule, false, 'Profile "' + profileName + '" is on the allow list for this rule.');
            }
        }

        // Threshold check
        if (forbidden.startsWith('MAX_PERMISSION_SETS:')) {
            String raw = forbidden.substringAfter('MAX_PERMISSION_SETS:');
            if (!raw.isNumeric()) return null;
            Integer threshold = Integer.valueOf(raw);

            Integer current = [
                SELECT COUNT() FROM PermissionSetAssignment
                WHERE AssigneeId = :u.Id AND PermissionSet.IsOwnedByProfile = false
            ];

            if (current + 1 > threshold) {
                return buildResult(rule, true,
                    'Assigning this PS would give ' + u.Username + ' ' + (current + 1) +
                    ' custom PS assignments, exceeding the limit of ' + threshold + '.');
            }
            return buildResult(rule, false, 'User currently has ' + current +
                ' custom PS assignments; limit is ' + threshold + '. No violation after assignment.');
        }

        // Check if the permission set actually has this forbidden permission
        Boolean hasForbiddenPerm = checkPermissionSetHasPermission(ps.Id, rule);
        if (hasForbiddenPerm) {
            return buildResult(rule, true,
                'Permission set "' + psName + '" grants "' + forbidden + '"' +
                (String.isNotBlank(rule.Object_API_Name__c) ? ' on ' + rule.Object_API_Name__c : '') +
                '. Assigning it to ' + u.Username + ' would violate this rule.');
        }

        return null;
    }

    private static Boolean checkPermissionSetHasPermission(Id psId, Driftwatch_Compliance_Rule__c rule) {
        String forbidden = rule.Forbidden_Permission__c;
        if (String.isBlank(forbidden)) return false;

        try {
            if (String.isNotBlank(rule.Field_API_Name__c) && String.isNotBlank(rule.Object_API_Name__c)) {
                String fieldRef = rule.Object_API_Name__c + '.' + rule.Field_API_Name__c;
                String permField = forbidden.startsWith('Permissions') ? forbidden : 'Permissions' + forbidden;
                String soql = 'SELECT ' + permField + ' FROM FieldPermissions' +
                              ' WHERE ParentId = :psId AND SObjectType = :obj AND Field = :fieldRef LIMIT 1';
                Map<String, Object> binds = new Map<String, Object>{
                    'psId' => psId,
                    'obj' => rule.Object_API_Name__c,
                    'fieldRef' => fieldRef
                };
                List<SObject> rows = Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
                return !rows.isEmpty() && rows[0].get(permField) == true;

            } else if (String.isNotBlank(rule.Object_API_Name__c)) {
                String permField = forbidden.startsWith('Permissions') ? forbidden : 'Permissions' + forbidden;
                String soql = 'SELECT ' + permField + ' FROM ObjectPermissions' +
                              ' WHERE ParentId = :psId AND SObjectType = :obj LIMIT 1';
                Map<String, Object> binds = new Map<String, Object>{
                    'psId' => psId,
                    'obj' => rule.Object_API_Name__c
                };
                List<SObject> rows = Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
                return !rows.isEmpty() && rows[0].get(permField) == true;

            } else {
                String permField = forbidden.startsWith('Permissions') ? forbidden : 'Permissions' + forbidden;
                String soql = 'SELECT ' + permField + ' FROM PermissionSet WHERE Id = :psId LIMIT 1';
                Map<String, Object> binds = new Map<String, Object>{ 'psId' => psId };
                List<SObject> rows = Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
                return !rows.isEmpty() && rows[0].get(permField) == true;
            }
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'DriftwatchImpactSimulator: could not evaluate permission ' + forbidden + ': ' + e.getMessage());
            return false;
        }
    }

    private static SimulationResult buildResult(Driftwatch_Compliance_Rule__c rule, Boolean wouldViolate, String reason) {
        SimulationResult r = new SimulationResult();
        r.ruleName    = rule.Rule_Display_Name__c;
        r.ruleCode    = rule.Rule_Code__c;
        r.severity    = rule.Severity__c;
        r.framework   = rule.Framework__c;
        r.reason      = reason;
        r.wouldViolate = wouldViolate;
        return r;
    }

    private static Set<String> parseCSV(String csv) {
        Set<String> result = new Set<String>();
        if (csv != null && csv.trim() != '') {
            for (String s : csv.split(',')) {
                result.add(s.trim());
            }
        }
        return result;
    }
}
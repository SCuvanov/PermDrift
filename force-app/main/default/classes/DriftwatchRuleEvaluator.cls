public with sharing class DriftwatchRuleEvaluator {

    private static final String PREFIX = 'Permissions';

    /** SOQL-safe PermissionSet / ObjectPermissions / FieldPermissions boolean column name. */
    private static String permissionSoqlApiName(String forbidden) {
        if (forbidden == null) {
            return null;
        }
        String trimmed = forbidden.trim();
        Integer pl = PREFIX.length();
        if (trimmed.length() >= pl && trimmed.substring(0, pl).equalsIgnoreCase(PREFIX)) {
            return trimmed;
        }
        return PREFIX + trimmed;
    }

    private static final String ENTITY_FIELD_PERMISSIONS = 'FieldPermissions';
    private static final String ENTITY_OBJECT_PERMISSIONS = 'ObjectPermissions';
    private static final String ENTITY_PERMISSION_SET = 'PermissionSet';

    /** Resolve entity + permission column via describe map (lowercase keys). */
    private static String canonicalFieldApi(String entityApiName, String apiCandidate) {
        if (String.isBlank(apiCandidate) || String.isBlank(entityApiName)) {
            return null;
        }
        Schema.SObjectType typ = Schema.getGlobalDescribe().get(entityApiName);
        if (typ == null) {
            return null;
        }
        Schema.SObjectField f = typ.getDescribe().fields.getMap().get(apiCandidate.trim().toLowerCase());
        return f != null ? f.getDescribe().getName() : null;
    }

    private static List<Compliance_Violation__c> skipUnavailablePermissionField(
        Driftwatch_Compliance_Rule__c rule,
        String entityKind,
        String permFieldRequested
    ) {
        System.debug(
            LoggingLevel.WARN,
            'DriftwatchRuleEvaluator[' +
                rule.Rule_Code__c +
                ']: Forbidden field not available on this org (' +
                entityKind +
                '): ' +
                permFieldRequested +
                '. Rule skipped — deactivate this rule or change edition.'
        );
        return new List<Compliance_Violation__c>();
    }

    public static List<Compliance_Violation__c> evaluate(Driftwatch_Compliance_Rule__c rule, String scanRunId) {
        String forbidden = rule.Forbidden_Permission__c;
        if (forbidden == null) {
            return new List<Compliance_Violation__c>();
        }
        if (forbidden.startsWith('MAX_PERMISSION_SETS:')) {
            return evaluateThreshold(rule, scanRunId);
        }
        if (rule.Field_API_Name__c != null && rule.Field_API_Name__c != '') {
            return evaluateFieldPermission(rule, scanRunId);
        }
        if (rule.Object_API_Name__c != null && rule.Object_API_Name__c != '') {
            return evaluateObjectPermission(rule, scanRunId);
        }
        return evaluateSystemPermission(rule, scanRunId);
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

    // Returns the subset of psIds whose every active assigned user is covered
    // by an allowed role or allowed username. PSes with no active users are not covered.
    private static Set<Id> getCoveredPsIds(
        Set<Id> psIds,
        Set<String> allowedRoles,
        Set<String> allowedUsers,
        Set<String> blockedRoles,
        Set<String> blockedUsers
    ) {
        if (psIds.isEmpty() || (allowedRoles.isEmpty() && allowedUsers.isEmpty())) {
            return new Set<Id>();
        }

        Map<Id, Boolean> hasUncoveredUser = new Map<Id, Boolean>();
        Map<Id, Boolean> hasAssignment    = new Map<Id, Boolean>();
        for (Id psId : psIds) {
            hasUncoveredUser.put(psId, false);
            hasAssignment.put(psId, false);
        }

        for (PermissionSetAssignment psa : [
            SELECT PermissionSetId, Assignee.Username, Assignee.UserRole.Name
            FROM PermissionSetAssignment
            WHERE PermissionSetId IN :psIds
            AND Assignee.IsActive = true
        ]) {
            Id psId = psa.PermissionSetId;
            hasAssignment.put(psId, true);
            String roleName = psa.Assignee.UserRole != null ? psa.Assignee.UserRole.Name : null;
            Boolean blockedAssignee = blockedUsers.contains(psa.Assignee.Username)
                || (roleName != null && blockedRoles.contains(roleName));
            if (blockedAssignee) {
                hasUncoveredUser.put(psId, true);
                continue;
            }
            Boolean covered = allowedUsers.contains(psa.Assignee.Username)
                || (roleName != null && allowedRoles.contains(roleName));
            if (!covered) {
                hasUncoveredUser.put(psId, true);
            }
        }

        Set<Id> fulllyCovered = new Set<Id>();
        for (Id psId : psIds) {
            if (hasAssignment.get(psId) && !hasUncoveredUser.get(psId)) {
                fulllyCovered.add(psId);
            }
        }
        return fulllyCovered;
    }

    private static Compliance_Violation__c makeViolation(
        Driftwatch_Compliance_Rule__c rule,
        String scanRunId,
        String principal,
        Integer userCount
    ) {
        return new Compliance_Violation__c(
            Rule__c                   = rule.Id,
            Rule_Name__c             = rule.Rule_Display_Name__c,
            Severity__c              = rule.Severity__c,
            Framework__c             = rule.Framework__c,
            Offending_Principal__c   = principal,
            Offending_User_Count__c  = userCount,
            Object_API_Name__c       = rule.Object_API_Name__c,
            Field_API_Name__c        = rule.Field_API_Name__c,
            Detected_At__c           = System.now(),
            Scan_Run_Id__c           = scanRunId,
            Status__c                = 'Open'
        );
    }

    // Field-level permission check
    private static List<Compliance_Violation__c> evaluateFieldPermission(
        Driftwatch_Compliance_Rule__c rule, String scanRunId
    ) {
        List<Compliance_Violation__c> violations = new List<Compliance_Violation__c>();
        Set<String> allowedPS       = parseCSV(rule.Allowed_Permission_Sets__c);
        Set<String> allowedProfiles = parseCSV(rule.Allowed_Profiles__c);
        Set<String> allowedRoles    = parseCSV(rule.Allowed_Roles__c);
        Set<String> allowedUsers    = parseCSV(rule.Allowed_Users__c);
        Set<String> blockedPS       = parseCSV(rule.Blocked_Permission_Sets__c);
        Set<String> blockedProfiles = parseCSV(rule.Blocked_Profiles__c);
        Set<String> blockedRoles    = parseCSV(rule.Blocked_Roles__c);
        Set<String> blockedUsers    = parseCSV(rule.Blocked_Users__c);
        String fieldRef  = rule.Object_API_Name__c + '.' + rule.Field_API_Name__c;
        String requested = permissionSoqlApiName(rule.Forbidden_Permission__c);
        String permField = canonicalFieldApi(ENTITY_FIELD_PERMISSIONS, requested);
        if (permField == null) {
            return skipUnavailablePermissionField(rule, 'FieldPermissions', requested);
        }

        String soql =
            'SELECT ParentId, Parent.Name, Parent.IsOwnedByProfile, Parent.Profile.Name,' +
            ' SObjectType, Field, ' + permField +
            ' FROM FieldPermissions' +
            ' WHERE SObjectType = :obj AND Field = :fieldRef';

        Map<String, Object> bindVars = new Map<String, Object>{
            'obj'      => rule.Object_API_Name__c,
            'fieldRef' => fieldRef
        };

        Map<Id, String> violatingPsIdToName = new Map<Id, String>();
        for (SObject row : Database.queryWithBinds(soql, bindVars, AccessLevel.SYSTEM_MODE)) {
            if (row.get(permField) != true) continue;
            SObject parent = row.getSObject('Parent');
            if (parent == null) continue;

            if (parent.get('IsOwnedByProfile') == true) {
                SObject profile = parent.getSObject('Profile');
                String profileName = profile != null ? (String) profile.get('Name') : null;
                Boolean blocked = profileName != null && blockedProfiles.contains(profileName);
                if (!blocked && profileName != null && allowedProfiles.contains(profileName)) continue;
                violatingPsIdToName.put((Id) row.get('ParentId'), profileName != null ? profileName : (String) parent.get('Name'));
            } else {
                String psName = (String) parent.get('Name');
                Boolean blocked = blockedPS.contains(psName);
                if (!blocked && allowedPS.contains(psName)) continue;
                violatingPsIdToName.put((Id) row.get('ParentId'), psName);
            }
        }

        Set<Id> covered = getCoveredPsIds(
            violatingPsIdToName.keySet(), allowedRoles, allowedUsers, blockedRoles, blockedUsers
        );
        for (Id psId : violatingPsIdToName.keySet()) {
            if (!covered.contains(psId)) {
                violations.add(makeViolation(rule, scanRunId, violatingPsIdToName.get(psId), 1));
            }
        }
        return violations;
    }

    // Object-level permission check
    private static List<Compliance_Violation__c> evaluateObjectPermission(
        Driftwatch_Compliance_Rule__c rule, String scanRunId
    ) {
        List<Compliance_Violation__c> violations = new List<Compliance_Violation__c>();
        Set<String> allowedPS       = parseCSV(rule.Allowed_Permission_Sets__c);
        Set<String> allowedProfiles = parseCSV(rule.Allowed_Profiles__c);
        Set<String> allowedRoles    = parseCSV(rule.Allowed_Roles__c);
        Set<String> allowedUsers    = parseCSV(rule.Allowed_Users__c);
        Set<String> blockedPS       = parseCSV(rule.Blocked_Permission_Sets__c);
        Set<String> blockedProfiles = parseCSV(rule.Blocked_Profiles__c);
        Set<String> blockedRoles    = parseCSV(rule.Blocked_Roles__c);
        Set<String> blockedUsers    = parseCSV(rule.Blocked_Users__c);
        String requested = permissionSoqlApiName(rule.Forbidden_Permission__c);
        String permField = canonicalFieldApi(ENTITY_OBJECT_PERMISSIONS, requested);
        if (permField == null) {
            return skipUnavailablePermissionField(rule, 'ObjectPermissions', requested);
        }

        String soql =
            'SELECT ParentId, Parent.Name, Parent.IsOwnedByProfile, Parent.Profile.Name,' +
            ' SObjectType, ' + permField +
            ' FROM ObjectPermissions' +
            ' WHERE SObjectType = :obj';

        Map<String, Object> bindVars = new Map<String, Object>{ 'obj' => rule.Object_API_Name__c };

        Map<Id, String> violatingPsIdToName = new Map<Id, String>();
        for (SObject row : Database.queryWithBinds(soql, bindVars, AccessLevel.SYSTEM_MODE)) {
            if (row.get(permField) != true) continue;
            SObject parent = row.getSObject('Parent');
            if (parent == null) continue;

            if (parent.get('IsOwnedByProfile') == true) {
                SObject profile = parent.getSObject('Profile');
                String profileName = profile != null ? (String) profile.get('Name') : null;
                Boolean blocked = profileName != null && blockedProfiles.contains(profileName);
                if (!blocked && profileName != null && allowedProfiles.contains(profileName)) continue;
                violatingPsIdToName.put((Id) row.get('ParentId'), profileName != null ? profileName : (String) parent.get('Name'));
            } else {
                String psName = (String) parent.get('Name');
                Boolean blocked = blockedPS.contains(psName);
                if (!blocked && allowedPS.contains(psName)) continue;
                violatingPsIdToName.put((Id) row.get('ParentId'), psName);
            }
        }

        Set<Id> covered = getCoveredPsIds(
            violatingPsIdToName.keySet(), allowedRoles, allowedUsers, blockedRoles, blockedUsers
        );
        for (Id psId : violatingPsIdToName.keySet()) {
            if (!covered.contains(psId)) {
                violations.add(makeViolation(rule, scanRunId, violatingPsIdToName.get(psId), 1));
            }
        }
        return violations;
    }

    // System permission check — includes profile-backed permission sets
    private static List<Compliance_Violation__c> evaluateSystemPermission(
        Driftwatch_Compliance_Rule__c rule, String scanRunId
    ) {
        List<Compliance_Violation__c> violations = new List<Compliance_Violation__c>();
        Set<String> allowedPS       = parseCSV(rule.Allowed_Permission_Sets__c);
        Set<String> allowedProfiles = parseCSV(rule.Allowed_Profiles__c);
        Set<String> allowedRoles    = parseCSV(rule.Allowed_Roles__c);
        Set<String> allowedUsers    = parseCSV(rule.Allowed_Users__c);
        Set<String> blockedPS       = parseCSV(rule.Blocked_Permission_Sets__c);
        Set<String> blockedProfiles = parseCSV(rule.Blocked_Profiles__c);
        Set<String> blockedRoles    = parseCSV(rule.Blocked_Roles__c);
        Set<String> blockedUsers    = parseCSV(rule.Blocked_Users__c);
        String requested = permissionSoqlApiName(rule.Forbidden_Permission__c);
        String permField = canonicalFieldApi(ENTITY_PERMISSION_SET, requested);
        if (permField == null) {
            return skipUnavailablePermissionField(rule, 'PermissionSet', requested);
        }

        String soql =
            'SELECT Id, Name, IsOwnedByProfile, Profile.Name' +
            ' FROM PermissionSet' +
            ' WHERE ' + permField + ' = true';

        Map<Id, String> violatingPsIdToName = new Map<Id, String>();
        for (SObject row : Database.query(soql)) {
            if (row.get('IsOwnedByProfile') == true) {
                SObject profile = row.getSObject('Profile');
                String profileName = profile != null ? (String) profile.get('Name') : null;
                Boolean blocked = profileName != null && blockedProfiles.contains(profileName);
                if (!blocked && profileName != null && allowedProfiles.contains(profileName)) continue;
                violatingPsIdToName.put((Id) row.get('Id'), profileName != null ? profileName : (String) row.get('Name'));
            } else {
                String psName = (String) row.get('Name');
                Boolean blocked = blockedPS.contains(psName);
                if (!blocked && allowedPS.contains(psName)) continue;
                violatingPsIdToName.put((Id) row.get('Id'), psName);
            }
        }

        Set<Id> covered = getCoveredPsIds(
            violatingPsIdToName.keySet(), allowedRoles, allowedUsers, blockedRoles, blockedUsers
        );
        for (Id psId : violatingPsIdToName.keySet()) {
            if (!covered.contains(psId)) {
                violations.add(makeViolation(rule, scanRunId, violatingPsIdToName.get(psId), 1));
            }
        }
        return violations;
    }

    // Threshold check: MAX_PERMISSION_SETS:N
    private static List<Compliance_Violation__c> evaluateThreshold(
        Driftwatch_Compliance_Rule__c rule, String scanRunId
    ) {
        List<Compliance_Violation__c> violations = new List<Compliance_Violation__c>();
        String raw = rule.Forbidden_Permission__c.substringAfter('MAX_PERMISSION_SETS:');
        if (!raw.isNumeric()) {
            return violations;
        }
        Integer threshold = Integer.valueOf(raw);

        List<AggregateResult> results = [
            SELECT AssigneeId, Assignee.Name assigneeName, Assignee.Username assigneeUsername,
                   COUNT(Id) cnt
            FROM PermissionSetAssignment
            WHERE Assignee.IsActive = true
            AND PermissionSet.IsOwnedByProfile = false
            GROUP BY AssigneeId, Assignee.Name, Assignee.Username
            HAVING COUNT(Id) > :threshold
        ];

        Set<String> allowedUsers = parseCSV(rule.Allowed_Users__c);
        Set<String> allowedRoles = parseCSV(rule.Allowed_Roles__c);
        Set<String> blockedUsers = parseCSV(rule.Blocked_Users__c);
        Set<String> blockedRoles = parseCSV(rule.Blocked_Roles__c);

        for (AggregateResult ar : results) {
            String userName = (String) ar.get('assigneeName');
            String assigneeUsername = (String) ar.get('assigneeUsername');
            if (!blockedUsers.contains(assigneeUsername) && allowedUsers.contains(userName)) continue;
            Integer count = ((Decimal) ar.get('cnt')).intValue();
            violations.add(makeViolation(rule, scanRunId, userName, count));
        }

        // Role-based exemption for threshold: re-query with role info if needed
        if (!allowedRoles.isEmpty() && !violations.isEmpty()) {
            Set<String> violatingUserNames = new Set<String>();
            for (Compliance_Violation__c v : violations) {
                violatingUserNames.add(v.Offending_Principal__c);
            }
            Set<String> roleExemptNames = new Set<String>();
            for (User u : [
                SELECT Name, Username, UserRole.Name
                FROM User
                WHERE Name IN :violatingUserNames
                AND UserRole.Name IN :allowedRoles
                AND IsActive = true
            ]) {
                Boolean blocked = blockedUsers.contains(u.Username)
                    || (u.UserRole != null && blockedRoles.contains(u.UserRole.Name));
                if (!blocked) {
                    roleExemptNames.add(u.Name);
                }
            }
            List<Compliance_Violation__c> filtered = new List<Compliance_Violation__c>();
            for (Compliance_Violation__c v : violations) {
                if (!roleExemptNames.contains(v.Offending_Principal__c)) {
                    filtered.add(v);
                }
            }
            return filtered;
        }

        return violations;
    }
}
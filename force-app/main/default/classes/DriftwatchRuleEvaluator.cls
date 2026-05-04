public with sharing class DriftwatchRuleEvaluator {

    private static final String PREFIX = 'Permissions';

    /** Long text truncation for Impacted_Users__c payloads. */
    private static final Integer IMPACT_USERS_MAX_CHARS = 32000;

    /** Principal display name plus whether PermissionSet.Parent is owned by profile. */
    private class ViolatingPrincipalMeta {
        final String displayLabel;
        final Boolean ownedByProfile;
        ViolatingPrincipalMeta(String lbl, Boolean prof) {
            displayLabel = lbl;
            ownedByProfile = prof;
        }
    }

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

    private static List<Driftwatch_Compliance_Violation__c> skipUnavailablePermissionField(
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
        return new List<Driftwatch_Compliance_Violation__c>();
    }

    public static List<Driftwatch_Compliance_Violation__c> evaluate(
        Driftwatch_Compliance_Rule__c rule,
        Id complianceScanId,
        String runCorrelationId
    ) {
        String forbidden = rule.Forbidden_Permission__c;
        if (forbidden == null) {
            return new List<Driftwatch_Compliance_Violation__c>();
        }
        if (forbidden.startsWith('MAX_PERMISSION_SETS:')) {
            return evaluateThreshold(rule, complianceScanId, runCorrelationId);
        }
        if (rule.Field_API_Name__c != null && rule.Field_API_Name__c != '') {
            return evaluateFieldPermission(rule, complianceScanId, runCorrelationId);
        }
        if (rule.Object_API_Name__c != null && rule.Object_API_Name__c != '') {
            return evaluateObjectPermission(rule, complianceScanId, runCorrelationId);
        }
        return evaluateSystemPermission(rule, complianceScanId, runCorrelationId);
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
        Map<Id, Boolean> hasAssignment = new Map<Id, Boolean>();
        for (Id psId : psIds) {
            hasUncoveredUser.put(psId, false);
            hasAssignment.put(psId, false);
        }

        for (PermissionSetAssignment psa : [
            SELECT PermissionSetId, Assignee.Username, Assignee.Name, Assignee.Email, Assignee.UserRole.Name
            FROM PermissionSetAssignment
            WHERE PermissionSetId IN :psIds
            AND Assignee.IsActive = true
        ]) {
            Id psId = psa.PermissionSetId;
            hasAssignment.put(psId, true);
            String roleName = psa.Assignee.UserRole != null ? psa.Assignee.UserRole.Name : null;
            Boolean blockedAssignee = blockedUsers.contains(psa.Assignee.Username)
                || blockedUsers.contains(psa.Assignee.Name)
                || blockedUsers.contains(psa.Assignee.Email)
                || (roleName != null && blockedRoles.contains(roleName));
            if (blockedAssignee) {
                hasUncoveredUser.put(psId, true);
                continue;
            }
            Boolean covered = allowedUsers.contains(psa.Assignee.Username)
                || allowedUsers.contains(psa.Assignee.Name)
                || allowedUsers.contains(psa.Assignee.Email)
                || (roleName != null && allowedRoles.contains(roleName));
            if (!covered) {
                hasUncoveredUser.put(psId, true);
            }
        }

        Set<Id> fullyCovered = new Set<Id>();
        for (Id psId : psIds) {
            if (hasAssignment.get(psId) && !hasUncoveredUser.get(psId)) {
                fullyCovered.add(psId);
            }
        }
        return fullyCovered;
    }

    /**
     * For each violating PermissionSet.Id, collects active assignees that are blocked or outside the
     * allowed user/role exemptions (matching getCoveredPsIds semantics).
     */
    private static Map<Id, List<String>> impactingUserLabelsByPermissionSetIds(
        Set<Id> psIds,
        Set<String> allowedRoles,
        Set<String> allowedUsers,
        Set<String> blockedRoles,
        Set<String> blockedUsers
    ) {
        Map<Id, List<String>> linesByPs = new Map<Id, List<String>>();
        for (Id psId : psIds) {
            linesByPs.put(psId, new List<String>());
        }
        if (psIds.isEmpty()) {
            return linesByPs;
        }

        // Blocklist-only mode: no allowed* lists set, but at least one blocked* list set.
        // In this mode only the explicitly blocked users are impacted; all others are out of scope.
        Boolean impactBlocklistOnly = allowedUsers.isEmpty() && allowedRoles.isEmpty()
            && (!blockedUsers.isEmpty() || !blockedRoles.isEmpty());

        for (PermissionSetAssignment psa : [
            SELECT PermissionSetId, Assignee.Username, Assignee.Name, Assignee.Email, Assignee.UserRole.Name
            FROM PermissionSetAssignment
            WHERE PermissionSetId IN :psIds
            AND Assignee.IsActive = true
        ]) {
            Id psId = psa.PermissionSetId;
            if (!linesByPs.containsKey(psId)) {
                continue;
            }
            String roleName = psa.Assignee.UserRole != null ? psa.Assignee.UserRole.Name : null;
            Boolean blockedAssignee = blockedUsers.contains(psa.Assignee.Username)
                || blockedUsers.contains(psa.Assignee.Name)
                || blockedUsers.contains(psa.Assignee.Email)
                || (roleName != null && blockedRoles.contains(roleName));
            Boolean exempt = allowedUsers.contains(psa.Assignee.Username)
                || allowedUsers.contains(psa.Assignee.Name)
                || allowedUsers.contains(psa.Assignee.Email)
                || (roleName != null && allowedRoles.contains(roleName));
            Boolean shouldInclude = impactBlocklistOnly ? blockedAssignee : (blockedAssignee || !exempt);
            if (shouldInclude) {
                String nm = psa.Assignee.Name;
                linesByPs.get(psId).add(nm + ' (' + psa.Assignee.Username + ')');
            }
        }
        return linesByPs;
    }

    private static String truncateImpactBody(String joined) {
        if (joined == null || joined == '') {
            return '';
        }
        if (joined.length() <= IMPACT_USERS_MAX_CHARS) {
            return joined;
        }
        return joined.substring(0, IMPACT_USERS_MAX_CHARS - 24) + ' … (truncated)';
    }

    private static String permissionScopeSentence(Driftwatch_Compliance_Rule__c rule) {
        String obj = rule.Object_API_Name__c;
        String fld = rule.Field_API_Name__c;
        if (!String.isBlank(obj) && !String.isBlank(fld)) {
            return ' for field ' + obj + '.' + fld;
        }
        if (!String.isBlank(obj)) {
            return ' on object type ' + obj;
        }
        return ' at the org/system level';
    }

    private static String buildTechnicalCauseForPrincipal(
        Driftwatch_Compliance_Rule__c rule,
        String principalLabel,
        Boolean ownedByProfile
    ) {
        String perm = rule.Forbidden_Permission__c != null ? rule.Forbidden_Permission__c.trim() : 'Unknown';
        String via = ownedByProfile ? 'Profile: ' : 'Permission Set: ';
        return perm + ' is enabled via ' + via + principalLabel + '.';
    }

    private static String buildTechnicalCauseThreshold(
        Driftwatch_Compliance_Rule__c rule,
        Integer threshold,
        Integer assignmentCount
    ) {
        return 'What: "' + rule.Forbidden_Permission__c.trim() + '" — this user exceeds the maximum of ' +
            threshold +
            ' active custom permission set assignment(s); current count ' +
            assignmentCount +
            ' (counts exclude profile-backed permission sets).';
    }

    private static Driftwatch_Compliance_Violation__c makeViolation(
        Driftwatch_Compliance_Rule__c rule,
        Id complianceScanId,
        String runCorrelationId,
        String principal,
        Integer userCount,
        String impactedUsersList,
        String technicalCause
    ) {
        return new Driftwatch_Compliance_Violation__c(
            Compliance_Rule__c = rule.Id,
            Compliance_Rule_Name__c = rule.Rule_Display_Name__c,
            Severity__c = rule.Severity__c,
            Framework__c = rule.Framework__c,
            Offending_Principal__c = principal,
            Offending_User_Count__c = userCount,
            Impacted_Users__c = truncateImpactBody(impactedUsersList),
            Technical_Cause__c = technicalCause,
            Object_API_Name__c = rule.Object_API_Name__c,
            Field_API_Name__c = rule.Field_API_Name__c,
            Detected_At__c = System.now(),
            Compliance_Scan__c = complianceScanId,
            Compliance_Scan_Run_Id__c = runCorrelationId,
            Status__c = 'Open'
        );
    }

    /**
     * Returns the set of PermissionSet IDs that have at least one active assignee
     * matching a blocked username or blocked role name. Used to prevent allowed
     * profiles/PSes from being silently skipped when a blocked user is assigned.
     */
    private static Set<Id> psIdsForBlockedAssignees(Set<String> blockedUsers, Set<String> blockedRoles) {
        Set<Id> result = new Set<Id>();
        if (blockedUsers.isEmpty() && blockedRoles.isEmpty()) return result;
        List<PermissionSetAssignment> psas;
        if (!blockedUsers.isEmpty() && !blockedRoles.isEmpty()) {
            psas = [SELECT PermissionSetId FROM PermissionSetAssignment
                    WHERE Assignee.IsActive = true
                      AND (Assignee.Username IN :blockedUsers
                           OR Assignee.Name IN :blockedUsers
                           OR Assignee.Email IN :blockedUsers
                           OR Assignee.UserRole.Name IN :blockedRoles)];
        } else if (!blockedUsers.isEmpty()) {
            psas = [SELECT PermissionSetId FROM PermissionSetAssignment
                    WHERE Assignee.IsActive = true
                      AND (Assignee.Username IN :blockedUsers
                           OR Assignee.Name IN :blockedUsers
                           OR Assignee.Email IN :blockedUsers)];
        } else {
            psas = [SELECT PermissionSetId FROM PermissionSetAssignment
                    WHERE Assignee.IsActive = true
                      AND Assignee.UserRole.Name IN :blockedRoles];
        }
        for (PermissionSetAssignment psa : psas) {
            result.add(psa.PermissionSetId);
        }
        return result;
    }

    private static List<Driftwatch_Compliance_Violation__c> finalizePermissionSetViolations(
        Driftwatch_Compliance_Rule__c rule,
        Id complianceScanId,
        String runCorrelationId,
        Map<Id, ViolatingPrincipalMeta> violatingMetaByPsId,
        Set<String> allowedRoles,
        Set<String> allowedUsers,
        Set<String> blockedRoles,
        Set<String> blockedUsers
    ) {
        List<Driftwatch_Compliance_Violation__c> violations = new List<Driftwatch_Compliance_Violation__c>();
        if (violatingMetaByPsId.isEmpty()) {
            return violations;
        }

        Set<Id> covered = getCoveredPsIds(
            violatingMetaByPsId.keySet(),
            allowedRoles,
            allowedUsers,
            blockedRoles,
            blockedUsers
        );

        Set<Id> uncoveredIds = new Set<Id>();
        for (Id psId : violatingMetaByPsId.keySet()) {
            if (!covered.contains(psId)) {
                uncoveredIds.add(psId);
            }
        }

        Map<Id, List<String>> impactedBulk = impactingUserLabelsByPermissionSetIds(
            uncoveredIds,
            allowedRoles,
            allowedUsers,
            blockedRoles,
            blockedUsers
        );

        for (Id psId : violatingMetaByPsId.keySet()) {
            if (covered.contains(psId)) {
                continue;
            }
            ViolatingPrincipalMeta meta = violatingMetaByPsId.get(psId);
            List<String> linesList = impactedBulk.containsKey(psId) ? impactedBulk.get(psId) : new List<String>();
            linesList.sort();
            String joined = linesList.isEmpty() ? '' : String.join(linesList, '; ');
            Integer cnt = linesList.size();

            violations.add(
                makeViolation(
                    rule,
                    complianceScanId,
                    runCorrelationId,
                    meta.displayLabel,
                    cnt,
                    joined,
                    buildTechnicalCauseForPrincipal(rule, meta.displayLabel, meta.ownedByProfile)
                )
            );
        }
        return violations;
    }

    // Field-level permission check
    private static List<Driftwatch_Compliance_Violation__c> evaluateFieldPermission(
        Driftwatch_Compliance_Rule__c rule,
        Id complianceScanId,
        String runCorrelationId
    ) {
        Set<String> allowedPS = parseCSV(rule.Allowed_Permission_Sets__c);
        Set<String> allowedProfiles = parseCSV(rule.Allowed_Profiles__c);
        Set<String> allowedRoles = parseCSV(rule.Allowed_Roles__c);
        Set<String> allowedUsers = parseCSV(rule.Allowed_Users__c);
        Set<String> blockedPS = parseCSV(rule.Blocked_Permission_Sets__c);
        Set<String> blockedProfiles = parseCSV(rule.Blocked_Profiles__c);
        Set<String> blockedRoles = parseCSV(rule.Blocked_Roles__c);
        Set<String> blockedUsers = parseCSV(rule.Blocked_Users__c);
        // Blocklist-only mode: when no allowed* fields are populated but blocked* fields are,
        // only principals explicitly targeted by blocked* lists should be flagged.
        Boolean hasAnyAllowed = !allowedPS.isEmpty() || !allowedProfiles.isEmpty()
            || !allowedRoles.isEmpty() || !allowedUsers.isEmpty();
        Boolean hasAnyBlockedPrincipal = !blockedPS.isEmpty() || !blockedProfiles.isEmpty()
            || !blockedRoles.isEmpty() || !blockedUsers.isEmpty();
        Boolean blocklistOnlyMode = !hasAnyAllowed && hasAnyBlockedPrincipal;
        String fieldRef = rule.Object_API_Name__c + '.' + rule.Field_API_Name__c;
        String requested = permissionSoqlApiName(rule.Forbidden_Permission__c);
        String permField = canonicalFieldApi(ENTITY_FIELD_PERMISSIONS, requested);
        if (permField == null) {
            return skipUnavailablePermissionField(rule, 'FieldPermissions', requested);
        }

        // Pre-fetch PS IDs that have a blocked user/role assigned so that an
        // "allowed" profile or PS is not silently skipped when a blocked assignee
        // is also present.
        Set<Id> blockedAssigneePsIds = psIdsForBlockedAssignees(blockedUsers, blockedRoles);

        String soql =
            'SELECT ParentId, Parent.Name, Parent.IsOwnedByProfile, Parent.Profile.Name,' +
            ' SObjectType, Field, ' +
            permField +
            ' FROM FieldPermissions' +
            ' WHERE SObjectType = :obj AND Field = :fieldRef';

        Map<String, Object> bindVars = new Map<String, Object>{
            'obj' => rule.Object_API_Name__c,
            'fieldRef' => fieldRef
        };

        Map<Id, ViolatingPrincipalMeta> violatingMetaByPsId = new Map<Id, ViolatingPrincipalMeta>();
        for (SObject row : Database.queryWithBinds(soql, bindVars, AccessLevel.SYSTEM_MODE)) {
            if (row.get(permField) != true)
                continue;
            SObject parent = row.getSObject('Parent');
            if (parent == null)
                continue;

            Id psId = (Id) row.get('ParentId');
            if (parent.get('IsOwnedByProfile') == true) {
                SObject profile = parent.getSObject('Profile');
                String profileName = profile != null ? (String) profile.get('Name') : null;
                Boolean blocked = profileName != null && blockedProfiles.contains(profileName);
                Boolean hasBlockedAssignee = blockedAssigneePsIds.contains(psId);
                if (!blocked && !hasBlockedAssignee && profileName != null && allowedProfiles.contains(profileName))
                    continue;
                if (blocklistOnlyMode && !blocked && !hasBlockedAssignee)
                    continue;
                violatingMetaByPsId.put(
                    psId,
                    new ViolatingPrincipalMeta(profileName != null ? profileName : (String) parent.get('Name'), true)
                );
            } else {
                String psName = (String) parent.get('Name');
                Boolean blocked = blockedPS.contains(psName);
                Boolean hasBlockedAssignee = blockedAssigneePsIds.contains(psId);
                if (!blocked && !hasBlockedAssignee && allowedPS.contains(psName))
                    continue;
                if (blocklistOnlyMode && !blocked && !hasBlockedAssignee)
                    continue;
                violatingMetaByPsId.put(psId, new ViolatingPrincipalMeta(psName, false));
            }
        }

        return finalizePermissionSetViolations(
            rule,
            complianceScanId,
            runCorrelationId,
            violatingMetaByPsId,
            allowedRoles,
            allowedUsers,
            blockedRoles,
            blockedUsers
        );
    }

    // Object-level permission check
    private static List<Driftwatch_Compliance_Violation__c> evaluateObjectPermission(
        Driftwatch_Compliance_Rule__c rule,
        Id complianceScanId,
        String runCorrelationId
    ) {
        Set<String> allowedPS = parseCSV(rule.Allowed_Permission_Sets__c);
        Set<String> allowedProfiles = parseCSV(rule.Allowed_Profiles__c);
        Set<String> allowedRoles = parseCSV(rule.Allowed_Roles__c);
        Set<String> allowedUsers = parseCSV(rule.Allowed_Users__c);
        Set<String> blockedPS = parseCSV(rule.Blocked_Permission_Sets__c);
        Set<String> blockedProfiles = parseCSV(rule.Blocked_Profiles__c);
        Set<String> blockedRoles = parseCSV(rule.Blocked_Roles__c);
        Set<String> blockedUsers = parseCSV(rule.Blocked_Users__c);
        Boolean hasAnyAllowed = !allowedPS.isEmpty() || !allowedProfiles.isEmpty()
            || !allowedRoles.isEmpty() || !allowedUsers.isEmpty();
        Boolean hasAnyBlockedPrincipal = !blockedPS.isEmpty() || !blockedProfiles.isEmpty()
            || !blockedRoles.isEmpty() || !blockedUsers.isEmpty();
        Boolean blocklistOnlyMode = !hasAnyAllowed && hasAnyBlockedPrincipal;
        String requested = permissionSoqlApiName(rule.Forbidden_Permission__c);
        String permField = canonicalFieldApi(ENTITY_OBJECT_PERMISSIONS, requested);
        if (permField == null) {
            return skipUnavailablePermissionField(rule, 'ObjectPermissions', requested);
        }

        Set<Id> blockedAssigneePsIds = psIdsForBlockedAssignees(blockedUsers, blockedRoles);

        String soql =
            'SELECT ParentId, Parent.Name, Parent.IsOwnedByProfile, Parent.Profile.Name,' +
            ' SObjectType, ' +
            permField +
            ' FROM ObjectPermissions' +
            ' WHERE SObjectType = :obj';

        Map<String, Object> bindVars = new Map<String, Object>{ 'obj' => rule.Object_API_Name__c };

        Map<Id, ViolatingPrincipalMeta> violatingMetaByPsId = new Map<Id, ViolatingPrincipalMeta>();
        for (SObject row : Database.queryWithBinds(soql, bindVars, AccessLevel.SYSTEM_MODE)) {
            if (row.get(permField) != true)
                continue;
            SObject parent = row.getSObject('Parent');
            if (parent == null)
                continue;

            Id psId = (Id) row.get('ParentId');
            if (parent.get('IsOwnedByProfile') == true) {
                SObject profile = parent.getSObject('Profile');
                String profileName = profile != null ? (String) profile.get('Name') : null;
                Boolean blocked = profileName != null && blockedProfiles.contains(profileName);
                Boolean hasBlockedAssignee = blockedAssigneePsIds.contains(psId);
                if (!blocked && !hasBlockedAssignee && profileName != null && allowedProfiles.contains(profileName))
                    continue;
                if (blocklistOnlyMode && !blocked && !hasBlockedAssignee)
                    continue;
                violatingMetaByPsId.put(
                    psId,
                    new ViolatingPrincipalMeta(profileName != null ? profileName : (String) parent.get('Name'), true)
                );
            } else {
                String psName = (String) parent.get('Name');
                Boolean blocked = blockedPS.contains(psName);
                Boolean hasBlockedAssignee = blockedAssigneePsIds.contains(psId);
                if (!blocked && !hasBlockedAssignee && allowedPS.contains(psName))
                    continue;
                if (blocklistOnlyMode && !blocked && !hasBlockedAssignee)
                    continue;
                violatingMetaByPsId.put(psId, new ViolatingPrincipalMeta(psName, false));
            }
        }

        return finalizePermissionSetViolations(
            rule,
            complianceScanId,
            runCorrelationId,
            violatingMetaByPsId,
            allowedRoles,
            allowedUsers,
            blockedRoles,
            blockedUsers
        );
    }

    // System permission check — includes profile-backed permission sets
    private static List<Driftwatch_Compliance_Violation__c> evaluateSystemPermission(
        Driftwatch_Compliance_Rule__c rule,
        Id complianceScanId,
        String runCorrelationId
    ) {
        Set<String> allowedPS = parseCSV(rule.Allowed_Permission_Sets__c);
        Set<String> allowedProfiles = parseCSV(rule.Allowed_Profiles__c);
        Set<String> allowedRoles = parseCSV(rule.Allowed_Roles__c);
        Set<String> allowedUsers = parseCSV(rule.Allowed_Users__c);
        Set<String> blockedPS = parseCSV(rule.Blocked_Permission_Sets__c);
        Set<String> blockedProfiles = parseCSV(rule.Blocked_Profiles__c);
        Set<String> blockedRoles = parseCSV(rule.Blocked_Roles__c);
        Set<String> blockedUsers = parseCSV(rule.Blocked_Users__c);
        Boolean hasAnyAllowed = !allowedPS.isEmpty() || !allowedProfiles.isEmpty()
            || !allowedRoles.isEmpty() || !allowedUsers.isEmpty();
        Boolean hasAnyBlockedPrincipal = !blockedPS.isEmpty() || !blockedProfiles.isEmpty()
            || !blockedRoles.isEmpty() || !blockedUsers.isEmpty();
        Boolean blocklistOnlyMode = !hasAnyAllowed && hasAnyBlockedPrincipal;
        String requested = permissionSoqlApiName(rule.Forbidden_Permission__c);
        String permField = canonicalFieldApi(ENTITY_PERMISSION_SET, requested);
        if (permField == null) {
            return skipUnavailablePermissionField(rule, 'PermissionSet', requested);
        }

        Set<Id> blockedAssigneePsIds = psIdsForBlockedAssignees(blockedUsers, blockedRoles);

        String soql = 'SELECT Id, Name, IsOwnedByProfile, Profile.Name FROM PermissionSet WHERE ' + permField + ' = true';

        Map<Id, ViolatingPrincipalMeta> violatingMetaByPsId = new Map<Id, ViolatingPrincipalMeta>();
        for (SObject row : Database.query(soql)) {
            Id psId = (Id) row.get('Id');
            if (row.get('IsOwnedByProfile') == true) {
                SObject profile = row.getSObject('Profile');
                String profileName = profile != null ? (String) profile.get('Name') : null;
                Boolean blocked = profileName != null && blockedProfiles.contains(profileName);
                Boolean hasBlockedAssignee = blockedAssigneePsIds.contains(psId);
                if (!blocked && !hasBlockedAssignee && profileName != null && allowedProfiles.contains(profileName))
                    continue;
                if (blocklistOnlyMode && !blocked && !hasBlockedAssignee)
                    continue;
                violatingMetaByPsId.put(
                    psId,
                    new ViolatingPrincipalMeta(profileName != null ? profileName : (String) row.get('Name'), true)
                );
            } else {
                String psName = (String) row.get('Name');
                Boolean blocked = blockedPS.contains(psName);
                Boolean hasBlockedAssignee = blockedAssigneePsIds.contains(psId);
                if (!blocked && !hasBlockedAssignee && allowedPS.contains(psName))
                    continue;
                if (blocklistOnlyMode && !blocked && !hasBlockedAssignee)
                    continue;
                violatingMetaByPsId.put(psId, new ViolatingPrincipalMeta(psName, false));
            }
        }

        return finalizePermissionSetViolations(
            rule,
            complianceScanId,
            runCorrelationId,
            violatingMetaByPsId,
            allowedRoles,
            allowedUsers,
            blockedRoles,
            blockedUsers
        );
    }

    // Threshold check: MAX_PERMISSION_SETS:N
    private static List<Driftwatch_Compliance_Violation__c> evaluateThreshold(
        Driftwatch_Compliance_Rule__c rule,
        Id complianceScanId,
        String runCorrelationId
    ) {
        List<Driftwatch_Compliance_Violation__c> violations = new List<Driftwatch_Compliance_Violation__c>();
        String raw = rule.Forbidden_Permission__c.substringAfter('MAX_PERMISSION_SETS:');
        if (!raw.isNumeric()) {
            return violations;
        }
        Integer threshold = Integer.valueOf(raw);

        List<AggregateResult> results = [
            SELECT AssigneeId, Assignee.Name assigneeName, Assignee.Username assigneeUsername,
                   Assignee.Email assigneeEmail, COUNT(Id) cnt
            FROM PermissionSetAssignment
            WHERE
                Assignee.IsActive = TRUE
                AND PermissionSet.IsOwnedByProfile = FALSE
            GROUP BY AssigneeId, Assignee.Name, Assignee.Username, Assignee.Email
            HAVING COUNT(Id) > :threshold
        ];

        Set<String> allowedUsers = parseCSV(rule.Allowed_Users__c);
        Set<String> allowedRoles = parseCSV(rule.Allowed_Roles__c);
        Set<String> blockedUsers = parseCSV(rule.Blocked_Users__c);
        Set<String> blockedRoles = parseCSV(rule.Blocked_Roles__c);
        Boolean thresholdBlocklistOnly = allowedUsers.isEmpty() && allowedRoles.isEmpty()
            && (!blockedUsers.isEmpty() || !blockedRoles.isEmpty());

        for (AggregateResult ar : results) {
            String userDispName = (String) ar.get('assigneeName');
            String assigneeUsername = (String) ar.get('assigneeUsername');
            String assigneeEmail = (String) ar.get('assigneeEmail');
            Boolean isBlocked = blockedUsers.contains(assigneeUsername)
                || blockedUsers.contains(userDispName)
                || blockedUsers.contains(assigneeEmail);
            if (!isBlocked && (allowedUsers.contains(assigneeUsername)
                    || allowedUsers.contains(userDispName)
                    || allowedUsers.contains(assigneeEmail)))
                continue;
            if (thresholdBlocklistOnly && !isBlocked)
                continue;
            Integer count = ((Decimal) ar.get('cnt')).intValue();

            String impactedLine = '';
            if (userDispName != null) {
                impactedLine = userDispName + ' (' + assigneeUsername + ')';
            } else if (assigneeUsername != null) {
                impactedLine = assigneeUsername;
            }

            violations.add(
                makeViolation(
                    rule,
                    complianceScanId,
                    runCorrelationId,
                    userDispName != null ? userDispName : assigneeUsername,
                    count,
                    impactedLine,
                    buildTechnicalCauseThreshold(rule, threshold, count)
                )
            );
        }

        // Role-based exemption for threshold: re-query with role info if needed
        if (!allowedRoles.isEmpty() && !violations.isEmpty()) {
            Set<String> violatingUserNames = new Set<String>();
            for (Driftwatch_Compliance_Violation__c v : violations) {
                violatingUserNames.add(v.Offending_Principal__c);
            }
            Set<String> roleExemptNames = new Set<String>();
            for (User u : [
                SELECT Name, Username, UserRole.Name
                FROM User
                WHERE Name IN :violatingUserNames AND UserRole.Name IN :allowedRoles AND IsActive = TRUE
            ]) {
                Boolean blocked = blockedUsers.contains(u.Username)
                    || (u.UserRole != null && blockedRoles.contains(u.UserRole.Name));
                if (!blocked) {
                    roleExemptNames.add(u.Name);
                }
            }
            List<Driftwatch_Compliance_Violation__c> filtered = new List<Driftwatch_Compliance_Violation__c>();
            for (Driftwatch_Compliance_Violation__c v : violations) {
                if (!roleExemptNames.contains(v.Offending_Principal__c)) {
                    filtered.add(v);
                }
            }
            return filtered;
        }

        return violations;
    }
}
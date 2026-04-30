public with sharing class DriftwatchComplianceRuleSeed {

    /**
     * Inserts bundled Driftwatch_Compliance_Rule__c rows from StaticResource Default_Compliance_Rules
     * only when the org has no compliance rule records yet. Upsert key: Rule_Code__c (External Id).
     */
    public static Integer seedBundledDefaultsIfOrgEmpty() {
        if ([SELECT COUNT() FROM Driftwatch_Compliance_Rule__c LIMIT 1] > 0) {
            return 0;
        }
        if (!Schema.sObjectType.Driftwatch_Compliance_Rule__c.isCreateable()) {
            throw new AuraHandledException('You do not have permission to create compliance rules.');
        }
        StaticResource sr = [
            SELECT Body
            FROM StaticResource
            WHERE Name = 'Default_Compliance_Rules'
            LIMIT 1
        ];

        Object rawParsed = JSON.deserializeUntyped(sr.Body.toString());
        if (!(rawParsed instanceof List<Object>)) {
            return 0;
        }

        List<Driftwatch_Compliance_Rule__c> rows = new List<Driftwatch_Compliance_Rule__c>();
        for (Object elem : (List<Object>) rawParsed) {
            if (!(elem instanceof Map<String, Object>)) {
                continue;
            }
            Map<String, Object> m = (Map<String, Object>) elem;

            Boolean isActiveVal = extractBoolean(m.get('isActive'));

            Driftwatch_Compliance_Rule__c r = new Driftwatch_Compliance_Rule__c(
                Rule_Code__c              = extractString(m.get('ruleCode')),
                Rule_Display_Name__c      = extractString(m.get('ruleDisplayName')),
                Forbidden_Permission__c = extractString(m.get('forbiddenPermission')),
                Framework__c             = extractString(m.get('framework')),
                Severity__c              = extractString(m.get('severity')),
                Rule_Description__c      = extractString(m.get('ruleDescription')),
                Is_Active__c             = isActiveVal != null ? isActiveVal : false
            );
            r.Object_API_Name__c           = nullableString(m.get('objectApiName'));
            r.Field_API_Name__c            = nullableString(m.get('fieldApiName'));
            r.Allowed_Permission_Sets__c   = nullableString(m.get('allowedPermissionSets'));
            r.Allowed_Profiles__c          = nullableString(m.get('allowedProfiles'));
            r.Allowed_Roles__c             = nullableString(m.get('allowedRoles'));
            r.Allowed_Users__c             = nullableString(m.get('allowedUsers'));
            r.Blocked_Permission_Sets__c    = nullableString(m.get('blockedPermissionSets'));
            r.Blocked_Profiles__c          = nullableString(m.get('blockedProfiles'));
            r.Blocked_Roles__c             = nullableString(m.get('blockedRoles'));
            r.Blocked_Users__c             = nullableString(m.get('blockedUsers'));
            rows.add(r);
        }

        Database.upsert(rows, Driftwatch_Compliance_Rule__c.Fields.Rule_Code__c, false);
        return rows.size();
    }

    private static String extractString(Object v) {
        return v != null ? String.valueOf(v) : null;
    }

    private static Boolean extractBoolean(Object v) {
        if (v instanceof Boolean) {
            return (Boolean) v;
        }
        String s = extractString(v);
        if (s == null || s == '') {
            return false;
        }
        return Boolean.valueOf(s);
    }

    private static String nullableString(Object v) {
        String s = extractString(v);
        return (s == null || s.trim() == '') ? null : s;
    }
}
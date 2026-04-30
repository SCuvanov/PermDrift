public with sharing class DriftwatchLWCController {

    @AuraEnabled(cacheable=true)
    public static List<Scan_Run__c> getScanHistory() {
        return [
            SELECT Id, Name, Run_Id__c, Started_At__c, Completed_At__c,
                   Total_Rules_Evaluated__c, Critical_Violations__c,
                   Warning_Violations__c, Status__c, Triggered_By__c
            FROM Scan_Run__c
            ORDER BY Started_At__c DESC
            LIMIT 20
        ];
    }

    @AuraEnabled(cacheable=true)
    public static List<Compliance_Violation__c> getViolations(
        String scanRunId,
        String severity,
        String framework
    ) {
        String baseQuery =
            'SELECT Id, Name, Rule_Name__c, Severity__c, Framework__c,' +
            ' Rule__c, Offending_Principal__c, Offending_User_Count__c,' +
            ' Object_API_Name__c, Field_API_Name__c,' +
            ' Detected_At__c, Scan_Run_Id__c, Status__c, Resolution_Notes__c' +
            ' FROM Compliance_Violation__c';

        List<String> conditions = new List<String>();
        if (scanRunId != null && scanRunId != '') {
            conditions.add('Scan_Run_Id__c = \'' + String.escapeSingleQuotes(scanRunId) + '\'');
        }
        if (severity != null && severity != '') {
            conditions.add('Severity__c = \'' + String.escapeSingleQuotes(severity) + '\'');
        }
        if (framework != null && framework != '') {
            conditions.add('Framework__c = \'' + String.escapeSingleQuotes(framework) + '\'');
        }

        String soql = baseQuery;
        if (!conditions.isEmpty()) {
            soql += ' WHERE ' + String.join(conditions, ' AND ');
        }
        soql += ' ORDER BY Detected_At__c DESC LIMIT 500';

        return Database.query(soql);
    }

    @AuraEnabled
    public static void acknowledgeViolation(String violationId, String notes) {
        Compliance_Violation__c v = new Compliance_Violation__c(
            Id                 = violationId,
            Status__c          = 'Acknowledged',
            Resolution_Notes__c = notes
        );
        update v;
    }

    @AuraEnabled
    public static String runManualScan() {
        return DriftwatchRuleEngine.runScan('Manual');
    }

    @AuraEnabled(cacheable=true)
    public static List<Driftwatch_Compliance_Rule__c> getActiveRules() {
        return [
            SELECT Id, Rule_Code__c, Rule_Display_Name__c, Object_API_Name__c,
                   Field_API_Name__c, Forbidden_Permission__c,
                   Allowed_Permission_Sets__c, Allowed_Profiles__c,
                   Allowed_Roles__c, Allowed_Users__c,
                   Blocked_Permission_Sets__c, Blocked_Profiles__c,
                   Blocked_Roles__c, Blocked_Users__c,
                   Severity__c, Framework__c, Rule_Description__c
            FROM Driftwatch_Compliance_Rule__c
            WHERE Is_Active__c = true
            ORDER BY Framework__c, Severity__c, Rule_Display_Name__c
        ];
    }

    /**
     * One-time bootstrap: inserts bundled Driftwatch_Compliance_Rule__c rows from StaticResource when the org has none.
     * Returns rows inserted count, or 0 if rules already exist.
     */
    @AuraEnabled
    public static Integer seedBundledComplianceRulesIfEmpty() {
        return DriftwatchComplianceRuleSeed.seedBundledDefaultsIfOrgEmpty();
    }

    /**
     * Reference rows for Compliance Rule &quot;Forbidden Permission&quot; field: system flags from PermissionSet,
     * standard object/field permission suffixes, and the threshold pattern.
     */
    @AuraEnabled(cacheable=true)
    public static List<PermissionCatalogRow> getPermissionCatalog() {
        List<PermissionCatalogRow> rows = new List<PermissionCatalogRow>();

        Map<String, Schema.SObjectField> psFields = Schema.SObjectType.PermissionSet.fields.getMap();
        for (String api : psFields.keySet()) {
            if (!api.startsWith('Permissions')) {
                continue;
            }
            Schema.DescribeFieldResult d = psFields.get(api).getDescribe();
            if (d.getSoapType() != Schema.SoapType.BOOLEAN) {
                continue;
            }
            String suffix = api.substring('Permissions'.length());
            rows.add(new PermissionCatalogRow(
                'System permission',
                suffix,
                api,
                'Leave Object API Name and Field API Name empty. Evaluated on PermissionSet.' + systemPermNote(suffix)
            ));
        }

        for (String objPerm : new List<String>{
            'Read', 'Create', 'Edit', 'Delete', 'ViewAllRecords', 'ModifyAllRecords', 'ViewAllFields'
        }) {
            rows.add(new PermissionCatalogRow(
                'Object or field permission',
                objPerm,
                'Permissions' + objPerm,
                'Set Object API Name on the rule. For field-level rules, also set Field API Name. Evaluated on ObjectPermissions / FieldPermissions.'
            ));
        }

        rows.add(new PermissionCatalogRow(
            'Threshold',
            'MAX_PERMISSION_SETS:N',
            '',
            'Replace N with a positive integer (e.g. MAX_PERMISSION_SETS:5). Counts custom permission sets per active user. Leave object/field empty.'
        ));

        rows.sort();
        return rows;
    }

    private static String systemPermNote(String suffix) {
        if (suffix == 'ViewAllData' || suffix == 'ModifyAllData') {
            return ' Broader than object-level ViewAllRecords / ModifyAllRecords.';
        }
        return '';
    }

    public class PermissionCatalogRow implements Comparable {
        @AuraEnabled public String ruleCategory { get; set; }
        @AuraEnabled public String configValue { get; set; }
        @AuraEnabled public String apexFieldApi { get; set; }
        @AuraEnabled public String notes { get; set; }

        public PermissionCatalogRow(
            String ruleCategory,
            String configValue,
            String apexFieldApi,
            String notes
        ) {
            this.ruleCategory = ruleCategory;
            this.configValue = configValue;
            this.apexFieldApi = apexFieldApi;
            this.notes = notes;
        }

        public Integer compareTo(Object otherObj) {
            PermissionCatalogRow other = (PermissionCatalogRow) otherObj;
            Integer r = categoryRank() - other.categoryRank();
            if (r != 0) {
                return r;
            }
            return configValue.toLowerCase().compareTo(other.configValue.toLowerCase());
        }

        private Integer categoryRank() {
            if (ruleCategory == 'System permission') {
                return 0;
            }
            if (ruleCategory == 'Object or field permission') {
                return 1;
            }
            return 2;
        }
    }
}
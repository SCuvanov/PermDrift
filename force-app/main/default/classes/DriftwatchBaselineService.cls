public with sharing class DriftwatchBaselineService {

    public class BaselineDTO {
        @AuraEnabled public String id { get; set; }
        @AuraEnabled public String name { get; set; }
        @AuraEnabled public String description { get; set; }
        @AuraEnabled public Datetime snapshotDate { get; set; }
        @AuraEnabled public Boolean isActive { get; set; }
        @AuraEnabled public Integer violationCount { get; set; }
        @AuraEnabled public String createdByName { get; set; }
    }

    public class BaselineDiffResult {
        @AuraEnabled public List<ViolationDiffRow> newViolations { get; set; }
        @AuraEnabled public List<ViolationDiffRow> resolvedViolations { get; set; }
        @AuraEnabled public Integer newCount { get; set; }
        @AuraEnabled public Integer resolvedCount { get; set; }
        @AuraEnabled public String baselineName { get; set; }
        @AuraEnabled public Datetime baselineDate { get; set; }
    }

    public class ViolationDiffRow {
        @AuraEnabled public String ruleName { get; set; }
        @AuraEnabled public String principal { get; set; }
        @AuraEnabled public String severity { get; set; }
        @AuraEnabled public String framework { get; set; }
        @AuraEnabled public String fingerprint { get; set; }
    }

    /** Snapshot current open violations as a new baseline. */
    public static BaselineDTO createBaseline(String name, String description) {
        List<Driftwatch_Compliance_Violation__c> openViolations = [
            SELECT Id, Compliance_Rule_Name__c, Offending_Principal__c,
                   Severity__c, Framework__c, Compliance_Rule__r.Rule_Code__c
            FROM Driftwatch_Compliance_Violation__c
            WHERE Status__c = 'Open'
            ORDER BY Compliance_Rule_Name__c, Offending_Principal__c
        ];

        List<Object> fingerprints = new List<Object>();
        for (Driftwatch_Compliance_Violation__c v : openViolations) {
            String ruleCode = v.Compliance_Rule__r != null ? v.Compliance_Rule__r.Rule_Code__c : '';
            Map<String, Object> fp = new Map<String, Object>{
                'ruleCode'  => ruleCode,
                'ruleName'  => v.Compliance_Rule_Name__c,
                'principal' => v.Offending_Principal__c,
                'severity'  => v.Severity__c,
                'framework' => v.Framework__c
            };
            fingerprints.add(fp);
        }

        String fingerprintJson = JSON.serialize(fingerprints);

        // Deactivate previous active baselines
        List<Driftwatch_Baseline__c> previous = [
            SELECT Id FROM Driftwatch_Baseline__c WHERE Is_Active__c = true
        ];
        for (Driftwatch_Baseline__c b : previous) {
            b.Is_Active__c = false;
        }
        if (!previous.isEmpty()) update previous;

        Driftwatch_Baseline__c baseline = new Driftwatch_Baseline__c(
            Name = name,
            Description__c = description,
            Snapshot_Date__c = System.now(),
            Is_Active__c = true,
            Violation_Count__c = openViolations.size(),
            Violation_Fingerprints__c = fingerprintJson,
            Created_By_Name__c = UserInfo.getName()
        );
        insert baseline;

        return toDTO(baseline);
    }

    /** Returns the list of all baselines ordered by most recent. */
    public static List<BaselineDTO> getBaselines() {
        List<BaselineDTO> result = new List<BaselineDTO>();
        for (Driftwatch_Baseline__c b : [
            SELECT Id, Name, Description__c, Snapshot_Date__c, Is_Active__c,
                   Violation_Count__c, Created_By_Name__c
            FROM Driftwatch_Baseline__c
            ORDER BY Snapshot_Date__c DESC
            LIMIT 50
        ]) {
            result.add(toDTO(b));
        }
        return result;
    }

    /** Compares current open violations to the named baseline. */
    public static BaselineDiffResult compareWithBaseline(String baselineId) {
        Driftwatch_Baseline__c baseline = [
            SELECT Id, Name, Snapshot_Date__c, Violation_Fingerprints__c
            FROM Driftwatch_Baseline__c
            WHERE Id = :baselineId
            LIMIT 1
        ];

        Set<String> baselineFingerprints = new Set<String>();
        List<ViolationDiffRow> baselineRows = new List<ViolationDiffRow>();

        if (String.isNotBlank(baseline.Violation_Fingerprints__c)) {
            List<Object> parsed = (List<Object>) JSON.deserializeUntyped(baseline.Violation_Fingerprints__c);
            for (Object item : parsed) {
                Map<String, Object> fp = (Map<String, Object>) item;
                String ruleCode  = String.valueOf(fp.get('ruleCode') != null ? fp.get('ruleCode') : '');
                String principal = String.valueOf(fp.get('principal') != null ? fp.get('principal') : '');
                String key = ruleCode + '||' + principal;
                baselineFingerprints.add(key);

                ViolationDiffRow row = new ViolationDiffRow();
                row.ruleName    = String.valueOf(fp.get('ruleName') != null ? fp.get('ruleName') : '');
                row.principal   = principal;
                row.severity    = String.valueOf(fp.get('severity') != null ? fp.get('severity') : '');
                row.framework   = String.valueOf(fp.get('framework') != null ? fp.get('framework') : '');
                row.fingerprint = key;
                baselineRows.add(row);
            }
        }

        List<Driftwatch_Compliance_Violation__c> current = [
            SELECT Id, Compliance_Rule_Name__c, Offending_Principal__c,
                   Severity__c, Framework__c, Compliance_Rule__r.Rule_Code__c
            FROM Driftwatch_Compliance_Violation__c
            WHERE Status__c = 'Open'
        ];

        Set<String> currentFingerprints = new Set<String>();
        List<ViolationDiffRow> newRows = new List<ViolationDiffRow>();

        for (Driftwatch_Compliance_Violation__c v : current) {
            String ruleCode  = v.Compliance_Rule__r != null ? v.Compliance_Rule__r.Rule_Code__c : '';
            String principal = v.Offending_Principal__c != null ? v.Offending_Principal__c : '';
            String key = ruleCode + '||' + principal;
            currentFingerprints.add(key);

            if (!baselineFingerprints.contains(key)) {
                ViolationDiffRow row = new ViolationDiffRow();
                row.ruleName    = v.Compliance_Rule_Name__c;
                row.principal   = principal;
                row.severity    = v.Severity__c;
                row.framework   = v.Framework__c;
                row.fingerprint = key;
                newRows.add(row);
            }
        }

        List<ViolationDiffRow> resolvedRows = new List<ViolationDiffRow>();
        for (ViolationDiffRow bRow : baselineRows) {
            if (!currentFingerprints.contains(bRow.fingerprint)) {
                resolvedRows.add(bRow);
            }
        }

        BaselineDiffResult result = new BaselineDiffResult();
        result.newViolations      = newRows;
        result.resolvedViolations = resolvedRows;
        result.newCount           = newRows.size();
        result.resolvedCount      = resolvedRows.size();
        result.baselineName       = baseline.Name;
        result.baselineDate       = baseline.Snapshot_Date__c;
        return result;
    }

    public static void deleteBaseline(String baselineId) {
        delete [SELECT Id FROM Driftwatch_Baseline__c WHERE Id = :baselineId LIMIT 1];
    }

    private static BaselineDTO toDTO(Driftwatch_Baseline__c b) {
        BaselineDTO dto = new BaselineDTO();
        dto.id            = b.Id;
        dto.name          = b.Name;
        dto.description   = b.Description__c;
        dto.snapshotDate  = b.Snapshot_Date__c;
        dto.isActive      = b.Is_Active__c;
        dto.violationCount = b.Violation_Count__c != null ? Integer.valueOf(b.Violation_Count__c) : 0;
        dto.createdByName = b.Created_By_Name__c;
        return dto;
    }
}
@RestResource(urlMapping='/driftwatch/*')
global with sharing class DriftwatchAPIController {

    private static Boolean violationHasImpactedUsersSignal(Driftwatch_Compliance_Violation__c v) {
        return (v.Offending_User_Count__c != null && v.Offending_User_Count__c > 0)
            || String.isNotBlank(v.Impacted_Users__c);
    }

    private static List<Driftwatch_Compliance_Violation__c> filterViolationsWithImpactedUsers(
        List<Driftwatch_Compliance_Violation__c> rows
    ) {
        List<Driftwatch_Compliance_Violation__c> out = new List<Driftwatch_Compliance_Violation__c>();
        for (Driftwatch_Compliance_Violation__c v : rows) {
            if (violationHasImpactedUsersSignal(v)) {
                out.add(v);
            }
        }
        return out;
    }

    @HttpPost
    global static void triggerScan() {
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');
        try {
            String runId = DriftwatchRuleEngine.runScan('API');
            res.statusCode    = 200;
            res.responseBody  = Blob.valueOf('{"scanRunId":"' + runId + '"}');
        } catch (Exception e) {
            res.statusCode   = 500;
            res.responseBody = Blob.valueOf(
                '{"error":"' + e.getMessage().replace('"', '\\"') + '"}'
            );
        }
    }

    @HttpGet
    global static void getViolations() {
        RestRequest  req = RestContext.request;
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');

        try {
            String severity  = req.params.get('severity');
            String framework = req.params.get('framework');

            String soql =
                'SELECT Id, Rule_Name__c, Severity__c, Framework__c,' +
                ' Rule__c, Offending_Principal__c, Offending_User_Count__c,' +
                ' Impacted_Users__c, Technical_Cause__c,' +
                ' Object_API_Name__c, Field_API_Name__c,' +
                ' Detected_At__c, Scan_Run_Id__c, Compliance_Scan__c, Status__c' +
                ' FROM Driftwatch_Compliance_Violation__c' +
                ' WHERE Status__c = \'Open\'';

            if (severity != null && severity != '') {
                soql += ' AND Severity__c = \'' + String.escapeSingleQuotes(severity) + '\'';
            }
            if (framework != null && framework != '') {
                soql += ' AND Framework__c = \'' + String.escapeSingleQuotes(framework) + '\'';
            }
            soql += ' ORDER BY Detected_At__c DESC LIMIT 500';

            List<Driftwatch_Compliance_Violation__c> violations = filterViolationsWithImpactedUsers(
                Database.query(soql)
            );
            res.statusCode   = 200;
            res.responseBody = Blob.valueOf(JSON.serialize(violations));
        } catch (Exception e) {
            res.statusCode   = 500;
            res.responseBody = Blob.valueOf(
                '{"error":"' + e.getMessage().replace('"', '\\"') + '"}'
            );
        }
    }
}
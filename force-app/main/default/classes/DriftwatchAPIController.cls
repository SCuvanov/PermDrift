@RestResource(urlMapping='/driftwatch/*')
global with sharing class DriftwatchAPIController {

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
                'SELECT Id, Compliance_Rule_Name__c, Severity__c, Framework__c,' +
                ' Compliance_Rule__c, Offending_Principal__c, Offending_User_Count__c,' +
                ' Impacted_Users__c, Technical_Cause__c,' +
                ' Object_API_Name__c, Field_API_Name__c,' +
                ' Detected_At__c, Compliance_Scan_Run_Id__c, Compliance_Scan__c, Status__c' +
                ' FROM Driftwatch_Compliance_Violation__c' +
                ' WHERE Status__c = \'Open\'';

            if (severity != null && severity != '') {
                soql += ' AND Severity__c = \'' + String.escapeSingleQuotes(severity) + '\'';
            }
            if (framework != null && framework != '') {
                soql += ' AND Framework__c = \'' + String.escapeSingleQuotes(framework) + '\'';
            }
            soql += ' ORDER BY Detected_At__c DESC LIMIT 500';

            List<Driftwatch_Compliance_Violation__c> violations = Database.query(soql);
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
@isTest(SeeAllData=false)
private class DriftwatchAPIControllerTest {

    private static void setupRestContext(String method, Map<String, String> params) {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/driftwatch/scan';
        req.httpMethod = method;
        if (params != null) {
            req.params.putAll(params);
        }
        RestContext.request  = req;
        RestContext.response = new RestResponse();
    }

    @isTest
    static void testTriggerScan_returnsRunId() {
        setupRestContext('POST', null);

        Test.startTest();
        DriftwatchAPIController.triggerScan();
        Test.stopTest();

        System.assertEquals(200, RestContext.response.statusCode);
        String body = RestContext.response.responseBody.toString();
        System.assert(body.contains('scanRunId'), 'Response should contain scanRunId');
    }

    @isTest
    static void testGetViolations_noFilter() {
        Driftwatch_Compliance_Scan__c run = new Driftwatch_Compliance_Scan__c(
            Run_Id__c = 'test-api-run-1', Status__c = 'Completed',
            Started_At__c = System.now(), Triggered_By__c = 'Manual'
        );
        insert run;
        insert new Driftwatch_Compliance_Violation__c(
            Rule_Name__c = 'Test Rule', Severity__c = 'Critical',
            Framework__c = 'SOC2', Status__c = 'Open',
            Compliance_Scan__c = run.Id,
            Scan_Run_Id__c = 'test-api-run-1', Detected_At__c = System.now(),
            Offending_Principal__c = 'TestPS',
            Offending_User_Count__c = 1
        );

        setupRestContext('GET', null);

        Test.startTest();
        DriftwatchAPIController.getViolations();
        Test.stopTest();

        System.assertEquals(200, RestContext.response.statusCode);
        String body = RestContext.response.responseBody.toString();
        System.assert(body.contains('Test Rule'), 'Response should contain the violation');
    }

    @isTest
    static void testGetViolations_filterBySeverity() {
        insert new List<Driftwatch_Compliance_Violation__c>{
            new Driftwatch_Compliance_Violation__c(
                Rule_Name__c = 'Critical Rule', Severity__c = 'Critical',
                Framework__c = 'SOC2', Status__c = 'Open',
                Scan_Run_Id__c = 'api-run-2', Detected_At__c = System.now(),
                Offending_Principal__c = 'PS1',
                Offending_User_Count__c = 1
            ),
            new Driftwatch_Compliance_Violation__c(
                Rule_Name__c = 'Warning Rule', Severity__c = 'Warning',
                Framework__c = 'Internal', Status__c = 'Open',
                Scan_Run_Id__c = 'api-run-2', Detected_At__c = System.now(),
                Offending_Principal__c = 'PS2',
                Offending_User_Count__c = 1
            )
        };

        setupRestContext('GET', new Map<String, String>{ 'severity' => 'Critical' });

        Test.startTest();
        DriftwatchAPIController.getViolations();
        Test.stopTest();

        System.assertEquals(200, RestContext.response.statusCode);
        String body = RestContext.response.responseBody.toString();
        System.assert(body.contains('Critical Rule'), 'Should include Critical violation');
        System.assert(!body.contains('Warning Rule'), 'Should exclude Warning violation');
    }

    @isTest
    static void testGetViolations_filterByFramework() {
        insert new List<Driftwatch_Compliance_Violation__c>{
            new Driftwatch_Compliance_Violation__c(
                Rule_Name__c = 'SOC2 Rule', Severity__c = 'Critical',
                Framework__c = 'SOC2', Status__c = 'Open',
                Scan_Run_Id__c = 'api-run-3', Detected_At__c = System.now(),
                Offending_Principal__c = 'PS1',
                Offending_User_Count__c = 1
            ),
            new Driftwatch_Compliance_Violation__c(
                Rule_Name__c = 'HIPAA Rule', Severity__c = 'Critical',
                Framework__c = 'HIPAA', Status__c = 'Open',
                Scan_Run_Id__c = 'api-run-3', Detected_At__c = System.now(),
                Offending_Principal__c = 'PS2',
                Offending_User_Count__c = 1
            )
        };

        setupRestContext('GET', new Map<String, String>{ 'framework' => 'SOC2' });

        Test.startTest();
        DriftwatchAPIController.getViolations();
        Test.stopTest();

        String body = RestContext.response.responseBody.toString();
        System.assert(body.contains('SOC2 Rule'), 'Should include SOC2 violation');
        System.assert(!body.contains('HIPAA Rule'), 'Should exclude HIPAA violation');
    }
}
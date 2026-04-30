@isTest(SeeAllData=false)
private class DriftwatchComplianceRuleSeedTest {

    @isTest
    static void testSkipsWhenOrgHasRule() {
        insert new Driftwatch_Compliance_Rule__c(
            Rule_Code__c              = 'Existing_Seed_Test',
            Rule_Display_Name__c      = 'Existing',
            Forbidden_Permission__c  = 'Read',
            Severity__c               = 'Warning',
            Framework__c              = 'Internal',
            Is_Active__c              = true,
            Object_API_Name__c        = 'Account',
            Rule_Description__c       = 'stub'
        );

        Test.startTest();
        Integer inserted = DriftwatchComplianceRuleSeed.seedBundledDefaultsIfOrgEmpty();
        Test.stopTest();

        System.assertEquals(0, inserted, 'Seed should no-op when rules already exist');
    }

    @isTest
    static void testSeedsBundledJsonWhenOrgEmpty() {
        Test.startTest();
        Integer inserted = DriftwatchComplianceRuleSeed.seedBundledDefaultsIfOrgEmpty();
        Test.stopTest();

        System.assert(inserted > 0, 'Bundled static resource should populate rules on empty org');
        System.assertEquals(inserted, [SELECT COUNT() FROM Driftwatch_Compliance_Rule__c]);
    }
}
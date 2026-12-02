@IsTest
private class FraudCaseControllerTest {
    private static User createInvestigatorUser() {
        String uniqueName = String.valueOf(DateTime.now().getTime()) + '.' + UserInfo.getUserId();
        User investigator = new User(
            Alias = 'frdtest',
            Email = uniqueName + '@example.test',
            EmailEncodingKey = 'UTF-8',
            LastName = 'Fraud Test',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_US',
            ProfileId = UserInfo.getProfileId(),
            TimeZoneSidKey = 'America/Los_Angeles',
            Username = uniqueName + '@example.test'
        );
        insert investigator;

        PermissionSet investigatorPermissions = [
            SELECT Id FROM PermissionSet WHERE Name = 'Fraud_Desk_Investigator' LIMIT 1
        ];
        insert new PermissionSetAssignment(
            AssigneeId = investigator.Id,
            PermissionSetId = investigatorPermissions.Id
        );
        return investigator;
    }

    @IsTest
    static void retrievesRiskAndCreatesRelatedEvidence() {
        User investigator = createInvestigatorUser();
        System.runAs(investigator) {
            Id recordTypeId = Schema.SObjectType.Case.getRecordTypeInfosByDeveloperName()
                .get('Fraud_Investigation').getRecordTypeId();
            Case fraudCase = new Case(
                RecordTypeId = recordTypeId,
                Subject = 'Controller test case',
                Origin = 'Phone',
                Status = 'New',
                Fraud_Category__c = 'Unauthorized Card Transaction',
                Disputed_Amount__c = 200
            );
            insert fraudCase;

            Test.startTest();
            FraudCaseRiskDetails risk = FraudCaseController.getCaseRiskDetails(fraudCase.Id);
            Id evidenceId = FraudCaseController.createEvidence(
                fraudCase.Id,
                'Suspicious Transaction',
                'CTRL-TEST-1',
                200,
                'Customer disputes this transaction.'
            );
            List<Fraud_Evidence__c> evidence = FraudCaseController.getEvidence(fraudCase.Id);
            Boolean duplicateRejected = false;
            try {
                FraudCaseController.createEvidence(
                    fraudCase.Id,
                    'Suspicious Transaction',
                    'CTRL-TEST-1',
                    200,
                    'Duplicate transaction reference.'
                );
            } catch (AuraHandledException exceptionValue) {
                duplicateRejected = true;
            }
            Test.stopTest();

            System.assertEquals(fraudCase.Id, risk.caseId);
            System.assertEquals('Low', risk.riskLevel);
            System.assertEquals(20, risk.riskScore);
            System.assertEquals(false, risk.accountFrozen);
            System.assertEquals(1, evidence.size());
            System.assertEquals(evidenceId, evidence[0].Id);
            System.assertEquals('Suspicious Transaction', evidence[0].Evidence_Type__c);
            System.assertEquals(true, duplicateRejected);
        }
    }

    @IsTest
    static void rejectsMissingCaseIdentifiers() {
        Boolean riskRejected = false;
        Boolean evidenceRejected = false;
        try {
            FraudCaseController.getCaseRiskDetails(null);
        } catch (AuraHandledException exceptionValue) {
            riskRejected = true;
        }
        try {
            FraudCaseController.getEvidence(null);
        } catch (AuraHandledException exceptionValue) {
            evidenceRejected = true;
        }
        Boolean creationRejected = false;
        try {
            FraudCaseController.createEvidence(null, null, null, null, null);
        } catch (AuraHandledException exceptionValue) {
            creationRejected = true;
        }
        System.assertEquals(true, riskRejected);
        System.assertEquals(true, evidenceRejected);
        System.assertEquals(true, creationRejected);
    }
}

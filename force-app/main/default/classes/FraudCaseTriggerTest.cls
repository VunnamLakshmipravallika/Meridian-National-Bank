@IsTest
private class FraudCaseTriggerTest {
    private static Id fraudRecordTypeId() {
        return Schema.SObjectType.Case.getRecordTypeInfosByDeveloperName()
            .get('Fraud_Investigation').getRecordTypeId();
    }

    private static Case newFraudCase(Decimal amount, String category) {
        return new Case(
            RecordTypeId = fraudRecordTypeId(),
            Subject = 'Fraud test case',
            Origin = 'Phone',
            Status = 'New',
            Fraud_Category__c = category,
            Disputed_Amount__c = amount
        );
    }

    @IsTest
    static void calculatesRiskAndRoutesNewCriticalCase() {
        Case fraudCase = newFraudCase(5000, 'Unauthorized Card Transaction');
        Test.startTest();
        insert fraudCase;
        Test.stopTest();

        Case savedCase = [
            SELECT Risk_Score__c, Risk_Level__c, Account_Frozen__c, OwnerId, Status
            FROM Case WHERE Id = :fraudCase.Id
        ];
        Group escalationQueue = [
            SELECT Id FROM Group WHERE Type = 'Queue' AND DeveloperName = 'High_Risk_Escalation_Queue'
            LIMIT 1
        ];
        System.assertEquals(90, savedCase.Risk_Score__c);
        System.assertEquals('Critical', savedCase.Risk_Level__c);
        System.assertEquals(true, savedCase.Account_Frozen__c);
        System.assertEquals(escalationQueue.Id, savedCase.OwnerId);
        System.assertEquals('Escalated - High Risk', savedCase.Status);
        System.assertEquals(1, [SELECT count() FROM Task WHERE WhatId = :fraudCase.Id]);
    }

    @IsTest
    static void leavesLowRiskAndNonFraudCasesUnchanged() {
        Case lowRisk = newFraudCase(100, 'Unauthorized Card Transaction');
        Case standardCase = new Case(Subject = 'General inquiry', Origin = 'Phone', Status = 'New');
        insert new List<Case>{ lowRisk, standardCase };

        Set<Id> caseIds = new Set<Id>{ lowRisk.Id, standardCase.Id };
        Map<Id, Case> savedCases = new Map<Id, Case>([
            SELECT Risk_Score__c, Risk_Level__c, Account_Frozen__c
            FROM Case WHERE Id IN :caseIds
        ]);
        System.assertEquals(20, savedCases.get(lowRisk.Id).Risk_Score__c);
        System.assertEquals('Low', savedCases.get(lowRisk.Id).Risk_Level__c);
        System.assertEquals(false, savedCases.get(lowRisk.Id).Account_Frozen__c);
        System.assertEquals(0, savedCases.get(standardCase.Id).Risk_Score__c);
        System.assertEquals(0, [SELECT count() FROM Task WHERE WhatId IN :savedCases.keySet()]);
    }

    @IsTest
    static void escalatesOnUpdateAndProcessesTwoHundredCases() {
        Case mediumCase = newFraudCase(700, 'Unauthorized Card Transaction');
        insert mediumCase;
        mediumCase.Disputed_Amount__c = 1500;
        update mediumCase;
        Case escalated = [SELECT Risk_Level__c, Status FROM Case WHERE Id = :mediumCase.Id];
        System.assertEquals('High', escalated.Risk_Level__c);
        System.assertEquals('Escalated - High Risk', escalated.Status);

        List<Case> bulkCases = new List<Case>();
        Integer riskBucket = 0;
        for (Integer index = 0; index < 200; index++) {
            Decimal amount = riskBucket == 0 ? 100 : (riskBucket == 1 ? 1500 : 5000);
            bulkCases.add(newFraudCase(amount, 'Unauthorized Card Transaction'));
            riskBucket++;
            if (riskBucket == 3) {
                riskBucket = 0;
            }
        }
        Test.startTest();
        insert bulkCases;
        Test.stopTest();

        Set<Id> bulkCaseIds = new Set<Id>();
        for (Case bulkCase : bulkCases) {
            bulkCaseIds.add(bulkCase.Id);
        }
        Integer highRiskCount = 0;
        for (Case bulkCase : [
            SELECT Risk_Level__c, OwnerId, Status
            FROM Case WHERE Id IN :bulkCaseIds
        ]) {
            if (bulkCase.Risk_Level__c == 'High' || bulkCase.Risk_Level__c == 'Critical') {
                highRiskCount++;
                System.assertEquals('Escalated - High Risk', bulkCase.Status);
                System.assertEquals('00G', String.valueOf(bulkCase.OwnerId).left(3));
            } else {
                System.assertEquals('Low', bulkCase.Risk_Level__c);
            }
        }
        System.assertEquals(133, highRiskCount);
        Set<Id> taskCaseIds = new Set<Id>(bulkCaseIds);
        taskCaseIds.add(mediumCase.Id);
        System.assertEquals(134, [SELECT count() FROM Task WHERE WhatId IN :taskCaseIds]);
    }

    @IsTest
    static void escalatesByFraudCategoryAndHandlesPhishingThreshold() {
        List<Case> fraudCases = new List<Case>{
            newFraudCase(1, 'Wire Transfer Fraud'),
            newFraudCase(1, 'Phishing / Account Takeover'),
            newFraudCase(500, 'Identity Theft')
        };
        insert fraudCases;
        Set<Id> fraudCaseIds = new Set<Id>();
        for (Case fraudCase : fraudCases) {
            fraudCaseIds.add(fraudCase.Id);
        }
        Map<Id, Case> outcomes = new Map<Id, Case>([
            SELECT Risk_Score__c, Risk_Level__c, Account_Frozen__c
            FROM Case WHERE Id IN :fraudCaseIds
        ]);
        System.assertEquals('Critical', outcomes.get(fraudCases[0].Id).Risk_Level__c);
        System.assertEquals(true, outcomes.get(fraudCases[0].Id).Account_Frozen__c);
        System.assertEquals('High', outcomes.get(fraudCases[1].Id).Risk_Level__c);
        System.assertEquals(45, outcomes.get(fraudCases[2].Id).Risk_Score__c);
    }
}

public with sharing class FraudCaseController {
    @AuraEnabled(cacheable=true)
    public static FraudCaseRiskDetails getCaseRiskDetails(Id caseId) {
        if (caseId == null) {
            throw new AuraHandledException('A Case record ID is required.');
        }
        Case fraudCase = [
            SELECT Id, Risk_Level__c, Risk_Score__c, Disputed_Amount__c, Account_Frozen__c, Status
            FROM Case
            WHERE Id = :caseId
            WITH USER_MODE
            LIMIT 1
        ];
        FraudCaseRiskDetails details = new FraudCaseRiskDetails();
        details.caseId = fraudCase.Id;
        details.riskLevel = fraudCase.Risk_Level__c;
        details.riskScore = fraudCase.Risk_Score__c;
        details.disputedAmount = fraudCase.Disputed_Amount__c;
        details.accountFrozen = fraudCase.Account_Frozen__c;
        details.status = fraudCase.Status;
        return details;
    }

    @AuraEnabled(cacheable=true)
    public static List<Fraud_Evidence__c> getEvidence(Id caseId) {
        if (caseId == null) {
            throw new AuraHandledException('A Case record ID is required.');
        }
        return [
            SELECT Id, Name, Evidence_Type__c, Transaction_Reference_ID__c,
                Transaction_Amount__c, Evidence_Details__c, CreatedDate
            FROM Fraud_Evidence__c
            WHERE Fraud_Case__c = :caseId
            WITH USER_MODE
            ORDER BY CreatedDate DESC
        ];
    }

    @AuraEnabled
    public static Id createEvidence(
        Id caseId,
        String evidenceType,
        String transactionReferenceId,
        Decimal transactionAmount,
        String evidenceDetails
    ) {
        if (caseId == null || String.isBlank(evidenceType)) {
            throw new AuraHandledException('A Case and evidence type are required.');
        }

        Fraud_Evidence__c evidence = new Fraud_Evidence__c(
            Fraud_Case__c = caseId,
            Evidence_Type__c = evidenceType,
            Transaction_Reference_ID__c = transactionReferenceId,
            Transaction_Amount__c = transactionAmount,
            Evidence_Details__c = evidenceDetails
        );
        Database.SaveResult result = Database.insert(evidence, false, AccessLevel.USER_MODE);
        if (!result.isSuccess()) {
            throw new AuraHandledException(result.getErrors()[0].getMessage());
        }
        return result.getId();
    }
}

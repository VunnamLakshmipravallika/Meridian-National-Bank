public without sharing class FraudCaseTriggerHandler {
    private static final String FRAUD_RECORD_TYPE = 'Fraud_Investigation';
    private static final String FRAUD_INVESTIGATION_QUEUE = 'Fraud_Investigation_Queue';
    private static Boolean processingEscalations = false;

    public static void beforeSave(List<Case> casesToProcess) {
        Id fraudRecordTypeId = getFraudRecordTypeId();
        for (Case fraudCase : casesToProcess) {
            if (fraudRecordTypeId == null || fraudCase.RecordTypeId != fraudRecordTypeId) {
                continue;
            }

            Decimal amount = fraudCase.Disputed_Amount__c == null ? 0 : fraudCase.Disputed_Amount__c;
            if (amount >= 5000 || fraudCase.Fraud_Category__c == 'Wire Transfer Fraud') {
                fraudCase.Risk_Score__c = 90;
                fraudCase.Risk_Level__c = 'Critical';
                fraudCase.Account_Frozen__c = true;
            } else if (amount >= 1500 || fraudCase.Fraud_Category__c == 'Phishing / Account Takeover') {
                fraudCase.Risk_Score__c = 70;
                fraudCase.Risk_Level__c = 'High';
            } else if (amount >= 500) {
                fraudCase.Risk_Score__c = 45;
                fraudCase.Risk_Level__c = 'Medium';
            } else {
                fraudCase.Risk_Score__c = 20;
                fraudCase.Risk_Level__c = 'Low';
            }
        }
    }

    public static void afterSave(List<Case> currentCases, Map<Id, Case> priorCases) {
        if (processingEscalations) {
            return;
        }

        Id fraudRecordTypeId = getFraudRecordTypeId();
        List<Case> casesToRoute = new List<Case>();
        for (Case fraudCase : currentCases) {
            if (fraudRecordTypeId == null || fraudCase.RecordTypeId != fraudRecordTypeId ||
                (fraudCase.Risk_Level__c != 'High' && fraudCase.Risk_Level__c != 'Critical')) {
                continue;
            }
            Case priorCase = priorCases == null ? null : priorCases.get(fraudCase.Id);
            Boolean newlyHighRisk = priorCase == null ||
                (priorCase.Risk_Level__c != 'High' && priorCase.Risk_Level__c != 'Critical');
            if (newlyHighRisk) {
                casesToRoute.add(fraudCase);
            }
        }
        if (casesToRoute.isEmpty()) {
            return;
        }

        List<Group> queues = [
            SELECT Id
            FROM Group
            WHERE Type = 'Queue' AND DeveloperName = :FRAUD_INVESTIGATION_QUEUE
            LIMIT 1
        ];
        if (queues.isEmpty()) {
            throw new FraudCaseTriggerException('The Fraud Investigation Queue is missing.');
        }

        List<Case> updates = new List<Case>();
        List<Task> followUpTasks = new List<Task>();
        for (Case fraudCase : casesToRoute) {
            if (fraudCase.OwnerId != queues[0].Id || fraudCase.Status != 'Escalated - High Risk') {
                updates.add(new Case(
                    Id = fraudCase.Id,
                    OwnerId = queues[0].Id,
                    Status = 'Escalated - High Risk'
                ));
            }
            followUpTasks.add(new Task(
                WhatId = fraudCase.Id,
                OwnerId = UserInfo.getUserId(),
                Subject = 'URGENT: High-Risk Fraud Review Required',
                Priority = 'High',
                Status = 'Not Started'
            ));
        }

        processingEscalations = true;
        try {
            if (!updates.isEmpty()) {
                update updates;
            }
            insert followUpTasks;
        } finally {
            processingEscalations = false;
        }
    }

    private static Id getFraudRecordTypeId() {
        Schema.RecordTypeInfo recordTypeInfo =
            Schema.SObjectType.Case.getRecordTypeInfosByDeveloperName().get(FRAUD_RECORD_TYPE);
        return recordTypeInfo == null ? null : recordTypeInfo.getRecordTypeId();
    }

    public class FraudCaseTriggerException extends Exception {}
}

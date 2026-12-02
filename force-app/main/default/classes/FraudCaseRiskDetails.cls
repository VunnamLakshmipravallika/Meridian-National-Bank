public class FraudCaseRiskDetails {
    @AuraEnabled public Id caseId { get; set; }
    @AuraEnabled public String riskLevel { get; set; }
    @AuraEnabled public Decimal riskScore { get; set; }
    @AuraEnabled public Decimal disputedAmount { get; set; }
    @AuraEnabled public Boolean accountFrozen { get; set; }
    @AuraEnabled public String status { get; set; }
}

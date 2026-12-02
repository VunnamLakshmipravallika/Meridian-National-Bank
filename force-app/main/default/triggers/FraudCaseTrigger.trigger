trigger FraudCaseTrigger on Case (before insert, before update, after insert, after update) {
    if (Trigger.isBefore) {
        FraudCaseTriggerHandler.beforeSave(Trigger.new);
    } else {
        FraudCaseTriggerHandler.afterSave(Trigger.new, Trigger.isUpdate ? Trigger.oldMap : null);
    }
}

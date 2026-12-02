import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getCaseRiskDetails from '@salesforce/apex/FraudCaseController.getCaseRiskDetails';
import getEvidence from '@salesforce/apex/FraudCaseController.getEvidence';
import createEvidence from '@salesforce/apex/FraudCaseController.createEvidence';

const COLUMNS = [
    { label: 'Evidence ID', fieldName: 'Name' },
    { label: 'Type', fieldName: 'Evidence_Type__c' },
    { label: 'Transaction reference', fieldName: 'Transaction_Reference_ID__c' },
    { label: 'Amount', fieldName: 'Transaction_Amount__c', type: 'currency' },
    { label: 'Details', fieldName: 'Evidence_Details__c', wrapText: true },
    { label: 'Added', fieldName: 'CreatedDate', type: 'date' }
];

export default class FraudInvestigationPanel extends LightningElement {
    _recordId;
    details;
    evidence = [];
    columns = COLUMNS;
    evidenceType = '';
    loadError = '';
    isLoading = false;
    isSaving = false;

    @api
    get recordId() {
        return this._recordId;
    }

    set recordId(value) {
        this._recordId = value;
        if (value) {
            this.loadData();
        }
    }

    get evidenceTypeOptions() {
        return [
            { label: 'Suspicious Transaction', value: 'Suspicious Transaction' },
            { label: 'IP Address Log', value: 'IP Address Log' },
            { label: 'Device Fingerprint', value: 'Device Fingerprint' },
            { label: 'Customer Statement', value: 'Customer Statement' },
            { label: 'Merchant Dispute Doc', value: 'Merchant Dispute Doc' }
        ];
    }

    get riskBadgeClass() {
        const styles = {
            Critical: 'slds-theme_error',
            High: 'risk-high',
            Medium: 'slds-theme_warning',
            Low: 'slds-theme_success'
        };
        return `slds-badge risk-badge ${styles[this.details?.riskLevel] || 'slds-theme_info'}`;
    }

    get frozenLabel() {
        return this.details?.accountFrozen ? 'Frozen' : 'Not frozen';
    }

    get frozenBadgeClass() {
        return `slds-badge ${this.details?.accountFrozen ? 'slds-theme_error' : 'slds-theme_success'}`;
    }

    get hasNoEvidence() {
        return !this.isLoading && this.evidence.length === 0;
    }

    async loadData() {
        this.isLoading = true;
        this.loadError = '';
        try {
            const [details, evidence] = await Promise.all([
                getCaseRiskDetails({ caseId: this._recordId }),
                getEvidence({ caseId: this._recordId })
            ]);
            this.details = details;
            this.evidence = evidence;
        } catch (error) {
            this.loadError = this.errorMessage(error);
        } finally {
            this.isLoading = false;
        }
    }

    handleEvidenceTypeChange(event) {
        this.evidenceType = event.detail.value;
    }

    async handleAddEvidence() {
        const inputs = [...this.template.querySelectorAll('lightning-input, lightning-textarea, lightning-combobox')];
        if (!inputs.every((input) => input.reportValidity())) {
            return;
        }

        const value = (name) => this.template.querySelector(`[data-field="${name}"]`).value;
        this.isSaving = true;
        try {
            await createEvidence({
                caseId: this._recordId,
                evidenceType: this.evidenceType,
                transactionReferenceId: value('referenceId') || null,
                transactionAmount: value('amount') ? Number(value('amount')) : null,
                evidenceDetails: value('details') || null
            });
            this.dispatchEvent(new ShowToastEvent({
                title: 'Evidence added',
                message: 'The evidence record is attached to this Case.',
                variant: 'success'
            }));
            this.evidenceType = '';
            inputs.forEach((input) => {
                if (input.dataset.field !== 'evidenceType') {
                    input.value = '';
                }
            });
            await this.loadData();
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Unable to add evidence',
                message: this.errorMessage(error),
                variant: 'error'
            }));
        } finally {
            this.isSaving = false;
        }
    }

    errorMessage(error) {
        return error?.body?.message || error?.message || 'An unexpected error occurred.';
    }
}

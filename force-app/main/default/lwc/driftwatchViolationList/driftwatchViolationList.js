import { LightningElement, api, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getViolations from '@salesforce/apex/DriftwatchLWCController.getViolations';
import acknowledgeViolation from '@salesforce/apex/DriftwatchLWCController.acknowledgeViolation';

export default class DriftwatchViolationList extends NavigationMixin(LightningElement) {
    @api scanRunId;
    @track severityFilter = '';
    @track frameworkFilter = '';
    @track isModalOpen = false;
    @track selectedViolation = null;
    @track acknowledgeNotes = '';
    @track isAcknowledging = false;
    @track sortedBy = 'Detected_At__c';
    @track sortedDirection = 'desc';

    wiredViolationsResult;

    /**
     * Wire skips the server request when any reactive param is undefined.
     * Parent may omit scan-run-id until a history row is chosen — normalize to '' so getViolations always runs.
     */
    get normalizedScanRunId() {
        return this.scanRunId == null || this.scanRunId === '' ? '' : this.scanRunId;
    }

    @wire(getViolations, {
        scanRunId: '$normalizedScanRunId',
        severity: '$severityFilter',
        framework: '$frameworkFilter'
    })
    wiredViolations(result) {
        this.wiredViolationsResult = result;
    }

    /** Parent may call after Run Scan so the list reloads (same wire params keep old data otherwise). */
    @api
    refreshViolations() {
        if (this.wiredViolationsResult) {
            return refreshApex(this.wiredViolationsResult);
        }
        return Promise.resolve();
    }

    get violations() {
        const data = this.wiredViolationsResult && this.wiredViolationsResult.data;
        if (!data) return [];
        return data.map((v) => ({
            ...v,
            severityBadgeClass:
                v.Severity__c === 'Critical'
                    ? 'violation-severity violation-severity_critical'
                    : 'violation-severity violation-severity_warning'
        }));
    }

    get sortedViolations() {
        const list = [...this.violations];
        const field = this.sortedBy;
        const multiplier = this.sortedDirection === 'asc' ? 1 : -1;

        list.sort((a, b) => {
            let va = a[field];
            let vb = b[field];

            if (field === 'Detected_At__c') {
                va = va ? Date.parse(va) : 0;
                vb = vb ? Date.parse(vb) : 0;
            } else if (field === 'Offending_User_Count__c') {
                va = Number(va != null ? va : 0);
                vb = Number(vb != null ? vb : 0);
            } else {
                va = (va != null ? String(va) : '').toLowerCase();
                vb = (vb != null ? String(vb) : '').toLowerCase();
            }

            if (va < vb) {
                return -1 * multiplier;
            }
            if (va > vb) {
                return 1 * multiplier;
            }
            return 0;
        });

        return list;
    }

    get sortFieldOptions() {
        return [
            { label: 'Detected At', value: 'Detected_At__c' },
            { label: 'Rule Name', value: 'Rule_Name__c' },
            { label: 'Violation Number', value: 'Name' },
            { label: 'Severity', value: 'Severity__c' },
            { label: 'Framework', value: 'Framework__c' },
            { label: 'Offending Principal', value: 'Offending_Principal__c' },
            { label: 'Affected Users', value: 'Offending_User_Count__c' },
            { label: 'Status', value: 'Status__c' }
        ];
    }

    get sortDirectionOptions() {
        return [
            { label: 'Ascending', value: 'asc' },
            { label: 'Descending', value: 'desc' }
        ];
    }

    get isLoading() {
        const r = this.wiredViolationsResult;
        if (!r) {
            return true;
        }
        if (r.error) {
            return false;
        }
        return r.data === undefined;
    }

    get hasError() {
        return this.wiredViolationsResult && this.wiredViolationsResult.error;
    }

    get error() {
        return this.wiredViolationsResult && this.wiredViolationsResult.error;
    }

    get hasViolations() {
        return this.violations.length > 0;
    }

    get hasActiveFilters() {
        return !!(
            this.severityFilter ||
            this.frameworkFilter ||
            (this.scanRunId != null && this.scanRunId !== '')
        );
    }

    get severityOptions() {
        return [
            { label: 'All Severities', value: '' },
            { label: 'Critical', value: 'Critical' },
            { label: 'Warning', value: 'Warning' }
        ];
    }

    get frameworkOptions() {
        return [
            { label: 'All Frameworks', value: '' },
            { label: 'SOC2', value: 'SOC2' },
            { label: 'HIPAA', value: 'HIPAA' },
            { label: 'Internal', value: 'Internal' },
            { label: 'Salesforce Baseline', value: 'Salesforce Baseline' }
        ];
    }

    handleSeverityChange(event) {
        this.severityFilter = event.detail.value;
    }

    handleFrameworkChange(event) {
        this.frameworkFilter = event.detail.value;
    }

    handleClearFilters() {
        this.severityFilter = '';
        this.frameworkFilter = '';
    }

    handleSortFieldChange(event) {
        this.sortedBy = event.detail.value;
    }

    handleSortDirectionChange(event) {
        this.sortedDirection = event.detail.value;
    }

    handleOpenViolationRecord(event) {
        event.preventDefault();
        const recordId = event.currentTarget.dataset.recordId;
        if (!recordId) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId,
                actionName: 'view'
            }
        });
    }

    handleAcknowledgeClick(event) {
        const id = event.currentTarget.dataset.violationId;
        const row = this.violations.find((v) => v.Id === id);
        if (!row) {
            return;
        }
        this.selectedViolation = row;
        this.acknowledgeNotes = '';
        this.isModalOpen = true;
    }

    handleModalClose() {
        this.isModalOpen = false;
        this.selectedViolation = null;
        this.acknowledgeNotes = '';
    }

    handleNotesChange(event) {
        this.acknowledgeNotes = event.detail.value;
    }

    handleAcknowledge() {
        this.isAcknowledging = true;
        acknowledgeViolation({
            violationId: this.selectedViolation.Id,
            notes: this.acknowledgeNotes
        })
            .then(() => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Violation Acknowledged',
                        message: `"${this.selectedViolation.Rule_Name__c}" Has Been Acknowledged.`,
                        variant: 'success'
                    })
                );
                this.handleModalClose();
                refreshApex(this.wiredViolationsResult);
                this.dispatchEvent(new CustomEvent('violationupdated'));
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Error',
                        message: error.body ? error.body.message : 'Failed To Acknowledge Violation.',
                        variant: 'error'
                    })
                );
            })
            .finally(() => {
                this.isAcknowledging = false;
            });
    }
}
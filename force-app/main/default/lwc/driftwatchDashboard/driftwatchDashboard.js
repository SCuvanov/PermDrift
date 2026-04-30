import { LightningElement, track, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getScanHistory from '@salesforce/apex/DriftwatchLWCController.getScanHistory';
import runManualScan from '@salesforce/apex/DriftwatchLWCController.runManualScan';

export default class DriftwatchDashboard extends LightningElement {
    @track isScanning = false;
    @track selectedScanRunId = null;

    wiredScansResult;

    @wire(getScanHistory)
    wiredScans(result) {
        this.wiredScansResult = result;
    }

    get latestScan() {
        const data = this.wiredScansResult && this.wiredScansResult.data;
        return data && data.length > 0 ? data[0] : null;
    }

    get criticalCount() {
        const scan = this.latestScan;
        return scan ? (scan.Critical_Violations__c || 0) : 0;
    }

    get warningCount() {
        const scan = this.latestScan;
        return scan ? (scan.Warning_Violations__c || 0) : 0;
    }

    get formattedLastScanTime() {
        const scan = this.latestScan;
        if (!scan || !scan.Started_At__c) return '';
        return new Date(scan.Started_At__c).toLocaleString();
    }

    get scanStatusClass() {
        const scan = this.latestScan;
        if (!scan) return '';
        const statusMap = {
            Completed: 'slds-badge slds-theme_success',
            Failed: 'slds-badge slds-theme_error',
            Running: 'slds-badge slds-theme_warning'
        };
        return statusMap[scan.Status__c] || 'slds-badge';
    }

    handleRunScan() {
        this.isScanning = true;
        runManualScan()
            .then((runId) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Scan Complete',
                        message: `Scan ${runId} Completed Successfully.`,
                        variant: 'success'
                    })
                );
                return refreshApex(this.wiredScansResult);
            })
            .then(() => {
                const v = this.template.querySelector('c-driftwatch-violation-list');
                if (v && typeof v.refreshViolations === 'function') {
                    return v.refreshViolations();
                }
                return Promise.resolve();
            })
            .catch((error) => {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Scan Failed',
                        message: error.body ? error.body.message : 'An Error Occurred.',
                        variant: 'error'
                    })
                );
            })
            .finally(() => {
                this.isScanning = false;
            });
    }

    handleScanSelect(event) {
        this.selectedScanRunId = event.detail.scanRunId;
    }

    handleViolationUpdated() {
        refreshApex(this.wiredScansResult);
        const v = this.template.querySelector('c-driftwatch-violation-list');
        if (v && typeof v.refreshViolations === 'function') {
            void v.refreshViolations();
        }
    }
}
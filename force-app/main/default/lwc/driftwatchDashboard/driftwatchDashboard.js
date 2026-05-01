import { LightningElement, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getScanHistory from '@salesforce/apex/DriftwatchLWCController.getScanHistory';
import runManualScan from '@salesforce/apex/DriftwatchLWCController.runManualScan';

const RECENT_LIMIT = 5;

function enrichScan(scan) {
    const trigger = (scan.Triggered_By__c || 'Manual');
    const tl = trigger.toLowerCase();
    const triggerChipClass = [
        tl === 'scheduled' ? 'trigger-chip trigger-chip--scheduled' :
        tl === 'api'       ? 'trigger-chip trigger-chip--api' :
                             'trigger-chip',
        'mini-scan__cell-c'
    ].join(' ');

    const crit = scan.Critical_Violations__c || 0;
    const warn = scan.Warning_Violations__c  || 0;
    const criticalValClass = crit > 0 ? 'mini-val mini-val--critical' : 'mini-val mini-val--zero';
    const warningValClass  = warn > 0 ? 'mini-val mini-val--warning'  : 'mini-val mini-val--zero';

    const status = scan.Status__c || '';
    const statusBadgeClass = [
        status === 'Completed' ? 'status-badge status-badge--completed' :
        status === 'Failed'    ? 'status-badge status-badge--failed'    :
                                 'status-badge status-badge--running',
        'mini-scan__cell-c'
    ].join(' ');

    return { ...scan, triggerChipClass, criticalValClass, warningValClass, statusBadgeClass };
}

export default class DriftwatchDashboard extends NavigationMixin(LightningElement) {
    @track isScanning = false;

    wiredScansResult;

    @wire(getScanHistory)
    wiredScans(result) {
        this.wiredScansResult = result;
    }

    get scanData() {
        return (this.wiredScansResult && this.wiredScansResult.data) || [];
    }

    get latestScan() {
        return this.scanData.length > 0 ? this.scanData[0] : null;
    }

    get criticalCount() {
        return this.latestScan ? (this.latestScan.Critical_Violations__c || 0) : 0;
    }

    get warningCount() {
        return this.latestScan ? (this.latestScan.Warning_Violations__c || 0) : 0;
    }

    get headerMeta() {
        const scan = this.latestScan;
        if (!scan) return 'Permission Compliance Monitor';
        return `Permission Compliance Monitor · Last Scan: ${this.formattedLastScanTime} · Triggered By: ${scan.Triggered_By__c}`;
    }

    get formattedLastScanTime() {
        const scan = this.latestScan;
        if (!scan || !scan.Started_At__c) return '';
        return new Date(scan.Started_At__c).toLocaleString();
    }

    get latestScanStatusBadgeClass() {
        const status = this.latestScan ? this.latestScan.Status__c : '';
        if (status === 'Completed') return 'status-badge status-badge--completed';
        if (status === 'Failed')    return 'status-badge status-badge--failed';
        return 'status-badge status-badge--running';
    }

    get hasScans() {
        return this.scanData.length > 0;
    }

    get recentScans() {
        return this.scanData.slice(0, RECENT_LIMIT).map(enrichScan);
    }

    handleRunScan() {
        this.isScanning = true;
        runManualScan()
            .then((runId) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Scan Complete',
                    message: `Scan ${runId} completed successfully.`,
                    variant: 'success'
                }));
                return refreshApex(this.wiredScansResult);
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Scan Failed',
                    message: error.body ? error.body.message : 'An error occurred.',
                    variant: 'error'
                }));
            })
            .finally(() => {
                this.isScanning = false;
            });
    }

    handleCriticalTileClick() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'Driftwatch_Violations' },
            state: { c__severity: 'Critical' }
        });
    }

    handleWarningTileClick() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'Driftwatch_Violations' },
            state: { c__severity: 'Warning' }
        });
    }

    handleViewAllScans() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'Driftwatch_Scan_History' }
        });
    }

    handleOpenScanRecord(event) {
        const recordId = event.currentTarget.dataset.recordId;
        if (!recordId) return;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId, actionName: 'view' }
        });
    }
}

import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getScanHistory from '@salesforce/apex/DriftwatchLWCController.getScanHistory';

function enrichScan(scan) {
    const trigger = scan.Triggered_By__c || 'Manual';
    const tl = trigger.toLowerCase();
    const triggerChipClass =
        tl === 'scheduled' ? 'trigger-chip trigger-chip--scheduled' :
        tl === 'api'       ? 'trigger-chip trigger-chip--api' :
                             'trigger-chip';

    const status = scan.Status__c || '';
    const statusBadgeClass =
        status === 'Completed' ? 'status-badge status-badge--completed' :
        status === 'Failed'    ? 'status-badge status-badge--failed' :
                                 'status-badge status-badge--running';

    const crit = scan.Critical_Violations__c || 0;
    const warn = scan.Warning_Violations__c  || 0;
    const criticalValClass = 'val' + (crit > 0 ? ' val--critical' : ' val--zero');
    const warningValClass  = 'val' + (warn > 0 ? ' val--warning'  : ' val--zero');

    return { ...scan, triggerChipClass, statusBadgeClass, criticalValClass, warningValClass };
}

export default class DriftwatchScanHistory extends NavigationMixin(LightningElement) {
    wiredHistoryResult;

    @wire(getScanHistory)
    wiredHistory(result) {
        this.wiredHistoryResult = result;
    }

    get scanHistory() {
        return (this.wiredHistoryResult && this.wiredHistoryResult.data) || [];
    }

    get enrichedHistory() {
        return this.scanHistory.map(enrichScan);
    }

    get isLoading() {
        return !this.wiredHistoryResult;
    }

    get hasError() {
        return !!(this.wiredHistoryResult && this.wiredHistoryResult.error);
    }

    get wireErrorMessage() {
        const e = this.wiredHistoryResult && this.wiredHistoryResult.error;
        if (!e) return '';
        if (typeof e.body === 'string') return e.body;
        if (e.body && e.body.message != null) return String(e.body.message);
        if (Array.isArray(e.body) && e.body.length > 0) {
            const first = e.body[0];
            if (first && first.message != null) return String(first.message);
        }
        return e.message != null ? String(e.message) : 'Failed to load scan history.';
    }

    get hasHistory() {
        return this.scanHistory.length > 0;
    }

    handleOpenScanRecord(event) {
        event.preventDefault();
        const recordId = event.currentTarget.dataset.recordId;
        if (!recordId) return;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId, actionName: 'view' }
        });
    }

    handleViewViolations(event) {
        const scanRecordId = event.currentTarget.dataset.scanId;
        if (!scanRecordId) return;
        this.dispatchEvent(new CustomEvent('scanselect', {
            detail: { scanRunId: scanRecordId },
            bubbles: true,
            composed: true
        }));
    }
}

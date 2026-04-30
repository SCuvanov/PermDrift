import { LightningElement, wire } from 'lwc';
import getScanHistory from '@salesforce/apex/DriftwatchLWCController.getScanHistory';

export default class DriftwatchScanHistory extends LightningElement {
    wiredHistoryResult;

    @wire(getScanHistory)
    wiredHistory(result) {
        this.wiredHistoryResult = result;
    }

    get scanHistory() {
        return (this.wiredHistoryResult && this.wiredHistoryResult.data) || [];
    }

    get isLoading() {
        return !this.wiredHistoryResult;
    }

    get hasError() {
        return this.wiredHistoryResult && this.wiredHistoryResult.error;
    }

    get error() {
        return this.wiredHistoryResult && this.wiredHistoryResult.error;
    }

    get hasHistory() {
        return this.scanHistory.length > 0;
    }

    handleViewViolations(event) {
        const runId = event.currentTarget.dataset.runId;
        if (!runId) {
            return;
        }
        this.dispatchEvent(
            new CustomEvent('scanselect', {
                detail: { scanRunId: runId },
                bubbles: true,
                composed: true
            })
        );
    }
}
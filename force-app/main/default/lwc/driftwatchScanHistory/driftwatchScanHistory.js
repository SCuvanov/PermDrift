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

    get wireErrorMessage() {
        const e = this.error;
        if (!e) {
            return '';
        }
        if (typeof e.body === 'string') {
            return e.body;
        }
        if (e.body && e.body.message != null) {
            return String(e.body.message);
        }
        if (Array.isArray(e.body) && e.body.length > 0) {
            const first = e.body[0];
            if (first && first.message != null) {
                return String(first.message);
            }
        }
        return e.message != null ? String(e.message) : 'Failed to load scan history.';
    }

    get hasHistory() {
        return this.scanHistory.length > 0;
    }

    handleViewViolations(event) {
        const scanRecordId = event.currentTarget.dataset.scanId;
        if (!scanRecordId) {
            return;
        }
        this.dispatchEvent(
            new CustomEvent('scanselect', {
                detail: { scanRunId: scanRecordId },
                bubbles: true,
                composed: true
            })
        );
    }
}
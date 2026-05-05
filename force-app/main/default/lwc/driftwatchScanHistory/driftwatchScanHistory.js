import { LightningElement, wire, track, api } from 'lwc';
import { NavigationMixin, CurrentPageReference } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import getScanHistory from '@salesforce/apex/DriftwatchLWCController.getScanHistory';

function localDateKey(iso) {
    if (!iso) return '_nodate';
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return '_nodate';
    const y = d.getFullYear();
    const mo = String(d.getMonth() + 1).padStart(2, '0');
    const day = String(d.getDate()).padStart(2, '0');
    return `${y}-${mo}-${day}`;
}

function dateGroupLabel(dateKey) {
    if (dateKey === '_nodate') {
        return 'Start date unknown';
    }
    const d = new Date(`${dateKey}T12:00:00`);
    if (Number.isNaN(d.getTime())) {
        return dateKey;
    }
    return d.toLocaleDateString(undefined, {
        weekday: 'long',
        year: 'numeric',
        month: 'long',
        day: 'numeric'
    });
}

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

    const crit = Number(scan.Critical_Violations__c != null ? scan.Critical_Violations__c : 0);
    const warn = Number(scan.Warning_Violations__c != null ? scan.Warning_Violations__c : 0);
    const criticalValClass = 'val' + (crit > 0 ? ' val--critical' : ' val--zero');
    const warningValClass  = 'val' + (warn > 0 ? ' val--warning'  : ' val--zero');

    return {
        ...scan,
        triggerDisplay: trigger,
        triggerChipClass,
        statusBadgeClass,
        criticalValClass,
        warningValClass
    };
}

export default class DriftwatchScanHistory extends NavigationMixin(LightningElement) {
    wiredHistoryResult;
    _pageRefFired = false;

    @track statusFilter       = '';
    @track triggerFilter      = '';
    @track violationsFilter   = '';
    @track sortedBy           = 'Started_At__c';
    @track sortedDirection    = 'desc';

    @wire(getScanHistory)
    wiredHistory(result) {
        this.wiredHistoryResult = result;
    }

    @wire(CurrentPageReference)
    wiredPageRef() {
        if (!this._pageRefFired) {
            this._pageRefFired = true;
            return;
        }
        if (this.wiredHistoryResult) refreshApex(this.wiredHistoryResult);
    }

    get scanHistory() {
        return (this.wiredHistoryResult && this.wiredHistoryResult.data) || [];
    }

    get isLoading() {
        const r = this.wiredHistoryResult;
        if (!r) return true;
        if (r.error) return false;
        return r.data === undefined;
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

    get hasActiveFilters() {
        return !!(this.statusFilter || this.triggerFilter || this.violationsFilter);
    }

    get statusOptions() {
        const active = this.statusFilter;
        return [
            { label: 'All statuses', value: '', selected: active === '' },
            { label: 'Running', value: 'Running', selected: active === 'Running' },
            { label: 'Completed', value: 'Completed', selected: active === 'Completed' },
            { label: 'Failed', value: 'Failed', selected: active === 'Failed' }
        ];
    }

    get triggerOptions() {
        const active = this.triggerFilter;
        return [
            { label: 'All triggers', value: '', selected: active === '' },
            { label: 'Manual', value: 'Manual', selected: active === 'Manual' },
            { label: 'Scheduled', value: 'Scheduled', selected: active === 'Scheduled' },
            { label: 'API', value: 'API', selected: active === 'API' }
        ];
    }

    get violationsOptions() {
        const active = this.violationsFilter;
        return [
            { label: 'All scans', value: '', selected: active === '' },
            { label: 'With violations', value: 'any', selected: active === 'any' },
            { label: 'No violations', value: 'clean', selected: active === 'clean' }
        ];
    }

    get sortFieldOptions() {
        const active = this.sortedBy;
        return [
            { label: 'Started At', value: 'Started_At__c', selected: active === 'Started_At__c' },
            { label: 'Scan Number', value: 'Name', selected: active === 'Name' }
        ];
    }

    get sortDirectionOptions() {
        const active = this.sortedDirection;
        return [
            { label: 'Ascending', value: 'asc', selected: active === 'asc' },
            { label: 'Descending', value: 'desc', selected: active === 'desc' }
        ];
    }

    get filteredScans() {
        let rows = this.scanHistory.map(enrichScan);
        if (this.statusFilter) {
            rows = rows.filter(r => (r.Status__c || '') === this.statusFilter);
        }
        if (this.triggerFilter) {
            const want = this.triggerFilter.toLowerCase();
            rows = rows.filter(r => ((r.Triggered_By__c || 'Manual')).toLowerCase() === want);
        }
        if (this.violationsFilter === 'any') {
            rows = rows.filter(r => {
                const c = Number(r.Critical_Violations__c != null ? r.Critical_Violations__c : 0);
                const w = Number(r.Warning_Violations__c != null ? r.Warning_Violations__c : 0);
                return c > 0 || w > 0;
            });
        } else if (this.violationsFilter === 'clean') {
            rows = rows.filter(r => {
                const c = Number(r.Critical_Violations__c != null ? r.Critical_Violations__c : 0);
                const w = Number(r.Warning_Violations__c != null ? r.Warning_Violations__c : 0);
                return c === 0 && w === 0;
            });
        }
        return rows;
    }

    get sortedScans() {
        const list = [...this.filteredScans];
        const field = this.sortedBy;
        const mult  = this.sortedDirection === 'asc' ? 1 : -1;
        list.sort((a, b) => {
            let va = a[field];
            let vb = b[field];
            if (field === 'Started_At__c') {
                va = va ? Date.parse(va) : 0;
                vb = vb ? Date.parse(vb) : 0;
            } else {
                va = (va != null ? String(va) : '').toLowerCase();
                vb = (vb != null ? String(vb) : '').toLowerCase();
            }
            return va < vb ? -mult : va > vb ? mult : 0;
        });
        return list;
    }

    get groupedScanHistory() {
        const list = this.sortedScans;
        const bucketOrder = [];
        const buckets = new Map();
        for (const row of list) {
            const dateKey = localDateKey(row.Started_At__c);
            if (!buckets.has(dateKey)) {
                buckets.set(dateKey, []);
                bucketOrder.push(dateKey);
            }
            buckets.get(dateKey).push(row);
        }
        return bucketOrder.map(dateKey => ({
            dateKey,
            dateLabel: dateGroupLabel(dateKey),
            rows: buckets.get(dateKey)
        }));
    }

    get hasFilteredScans() {
        return this.sortedScans.length > 0;
    }

    get hasHistoryButNoFilterMatches() {
        return this.hasHistory && !this.hasFilteredScans && this.hasActiveFilters;
    }

    get scansWithCritical() {
        return this.scanHistory.filter(s => Number(s.Critical_Violations__c || 0) > 0).length;
    }

    get scansWithWarning() {
        return this.scanHistory.filter(s => Number(s.Warning_Violations__c || 0) > 0).length;
    }

    get lastScanMeta() {
        const history = this.scanHistory;
        if (!history.length) return '';
        const latest = history.reduce((a, b) =>
            (a.Started_At__c || '') > (b.Started_At__c || '') ? a : b
        );
        if (!latest.Started_At__c) return '';
        const d = new Date(latest.Started_At__c);
        if (Number.isNaN(d.getTime())) return '';
        return 'Last run: ' + d.toLocaleString(undefined, {
            month: 'short', day: 'numeric', year: 'numeric',
            hour: '2-digit', minute: '2-digit'
        });
    }

    handleStatusChange(event)      { this.statusFilter = event.target.value; }
    handleTriggerChange(event)     { this.triggerFilter = event.target.value; }
    handleViolationsFilterChange(event) { this.violationsFilter = event.target.value; }
    handleSortFieldChange(event)   { this.sortedBy = event.target.value; }
    handleSortDirectionChange(event) { this.sortedDirection = event.target.value; }

    handleClearFilters() {
        this.statusFilter     = '';
        this.triggerFilter    = '';
        this.violationsFilter = '';
        ['#sh-status', '#sh-trigger', '#sh-violations'].forEach(id => {
            const el = this.template.querySelector(id);
            if (el) el.value = '';
        });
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
        event.stopPropagation();
        const scanId = event.currentTarget.dataset.scanId;
        if (!scanId) return;
        // Navigate to violations page with scan filter applied
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: {
                apiName: 'Driftwatch_Violations'
            },
            state: {
                c__scanId: scanId
            }
        });
    }

    /**
     * Public API method to refresh scan history data.
     * Can be called by parent components or after CRUD operations.
     */
    @api
    refreshScanHistory() {
        return refreshApex(this.wiredHistoryResult);
    }

    /**
     * Refresh data when component becomes visible (e.g., tab switch)
     */
    connectedCallback() {
        // Set up visibility change listener to refresh when tab becomes active
        this._visibilityHandler = () => {
            if (!document.hidden) {
                this.refreshScanHistory();
            }
        };
        document.addEventListener('visibilitychange', this._visibilityHandler);

        // Listen for scan created/updated events
        this._scanCreatedHandler = this.handleScanCreated.bind(this);
        this.template.addEventListener('scancreated', this._scanCreatedHandler);
        window.addEventListener('scancreated', this._scanCreatedHandler);
    }

    disconnectedCallback() {
        if (this._visibilityHandler) {
            document.removeEventListener('visibilitychange', this._visibilityHandler);
        }
        if (this._scanCreatedHandler) {
            this.template.removeEventListener('scancreated', this._scanCreatedHandler);
            window.removeEventListener('scancreated', this._scanCreatedHandler);
        }
    }

    handleScanCreated() {
        this.refreshScanHistory();
    }
}
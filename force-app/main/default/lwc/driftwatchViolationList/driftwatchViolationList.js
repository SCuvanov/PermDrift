import { LightningElement, api, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { CurrentPageReference } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getViolations from '@salesforce/apex/DriftwatchLWCController.getViolations';
import getUserIdByUsername from '@salesforce/apex/DriftwatchLWCController.getUserIdByUsername';
import lookupPrincipalId from '@salesforce/apex/DriftwatchLWCController.lookupPrincipalId';
import acknowledgeViolation from '@salesforce/apex/DriftwatchLWCController.acknowledgeViolation';
import snoozeViolation from '@salesforce/apex/DriftwatchLWCController.snoozeViolation';
import remediateViolation from '@salesforce/apex/DriftwatchLWCController.remediateViolation';
import generateViolationsCSV from '@salesforce/apex/DriftwatchLWCController.generateViolationsCSV';
import getComplianceScans from '@salesforce/apex/DriftwatchLWCController.getComplianceScans';

const WHY_MAX = 220;
const CHIP_MAX = 4;

function nz(s) {
    if (s == null) return '';
    const t = String(s).trim();
    return t === '' ? '' : t;
}

function truncate(s, maxLen) {
    if (!s || s.length <= maxLen) return s;
    return s.slice(0, Math.max(0, maxLen - 1)).trimEnd() + '…';
}

function makeChips(raw, delimiter = /[,;|]/) {
    const p = nz(raw);
    if (!p) return { chips: [], overflow: 0 };
    const parts = p.split(delimiter).map(t => t.trim()).filter(Boolean);
    const list = parts.length > 1 ? parts : [p];
    return {
        chips: list.slice(0, CHIP_MAX),
        overflow: Math.max(0, list.length - CHIP_MAX)
    };
}

function makeUserChips(impactedField) {
    const im = nz(impactedField);
    if (!im) return { chips: [], overflow: 0 };
    const list = im.split(';').map(t => t.trim()).filter(Boolean);
    return {
        chips: list.slice(0, CHIP_MAX),
        overflow: Math.max(0, list.length - CHIP_MAX)
    };
}

function usernameFromImpactedUserLabel(label) {
    const m = nz(label).match(/\(([^)]+)\)\s*$/);
    return m ? m[1].trim() : '';
}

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
    if (dateKey === '_nodate') return 'Detection date unknown';
    const d = new Date(`${dateKey}T12:00:00`);
    if (Number.isNaN(d.getTime())) return dateKey;
    return d.toLocaleDateString(undefined, {
        weekday: 'long', year: 'numeric', month: 'long', day: 'numeric'
    });
}

function enrichViolation(v) {
    const rule       = v.Compliance_Rule__r || {};
    const forbidden  = nz(rule.Forbidden_Permission__c);
    const principal  = nz(v.Offending_Principal__c);
    const obj        = nz(v.Object_API_Name__c);
    const fld        = nz(v.Field_API_Name__c);
    const userCount  = v.Offending_User_Count__c;
    const rawWhy     = nz(rule.Rule_Description__c);

    let scopePart = '';
    if (obj && fld)  scopePart = `${obj}.${fld}`;
    else if (obj)    scopePart = `${obj} (object)`;
    else             scopePart = 'Org-wide / system';

    // Determine principal type from Technical_Cause__c
    const cause = nz(v.Technical_Cause__c);
    let principalType = null;
    let principalPrefix = '';
    
    if (cause.includes('via Profile:')) {
        principalType = 'Profile';
        principalPrefix = 'Profile: ';
    } else if (cause.includes('via Permission Set:')) {
        principalType = 'PermissionSet';
        principalPrefix = 'Permission Set: ';
    }

    let cardWhatLine = '';
    if (forbidden && forbidden.toUpperCase().startsWith('MAX_PERMISSION_SETS:')) {
        const cap = forbidden.slice('MAX_PERMISSION_SETS:'.length).trim() || '?';
        const uc  = userCount != null ? String(userCount) : '?';
        cardWhatLine = `${principal} exceeds the limit of ${cap} permission set assignment(s) — currently has ${uc}.`;
    } else if (forbidden && principal) {
        cardWhatLine = `${forbidden} is enabled via ${principalPrefix}${principal}`;
        if (obj && fld) {
            cardWhatLine += ` for ${obj} and ${fld}`;
        } else if (obj) {
            cardWhatLine += ` for ${obj}`;
        }
        cardWhatLine += '.';
    } else {
        cardWhatLine = principal
            ? `Access policy violated on principal ${principal}.`
            : 'Compliance check produced this violation.';
    }

    const cardScopeChips = [];
    if (forbidden && forbidden.toUpperCase().startsWith('MAX_PERMISSION_SETS:')) {
        const cap = forbidden.slice('MAX_PERMISSION_SETS:'.length).trim() || '?';
        cardScopeChips.push({ key: 'perm', label: `Limit: ${cap} PS/user`, cssClass: 'vio-chip vio-chip--perm' });
    } else if (forbidden) {
        cardScopeChips.push({ key: 'perm', label: forbidden, cssClass: 'vio-chip vio-chip--perm' });
        if (obj && fld) {
            cardScopeChips.push({ key: 'obj', label: obj,  cssClass: 'vio-chip vio-chip--scope' });
            cardScopeChips.push({ key: 'fld', label: fld,  cssClass: 'vio-chip vio-chip--scope' });
        } else if (obj) {
            cardScopeChips.push({ key: 'obj', label: obj,  cssClass: 'vio-chip vio-chip--scope' });
        } else {
            cardScopeChips.push({ key: 'sys', label: 'System-wide', cssClass: 'vio-chip vio-chip--scope' });
        }
    }

    let detectedDisplay = '';
    let openForDays = '';
    if (v.Detected_At__c) {
        try {
            const d = new Date(v.Detected_At__c);
            if (!Number.isNaN(d.getTime())) {
                detectedDisplay = d.toLocaleString(undefined, {
                    month: 'short', day: 'numeric', year: 'numeric',
                    hour: '2-digit', minute: '2-digit'
                });
                const days = Math.floor((Date.now() - d.getTime()) / 86400000);
                openForDays = days < 1 ? 'Less than 1 day' : days === 1 ? '1 day' : `${days} days`;
            }
        } catch { /* ignore */ }
    }

    const userChipResult  = makeUserChips(v.Impacted_Users__c);
    const cardUserChipItems = userChipResult.chips.map((label, idx) => ({
        key: `${v.Id}-uc-${idx}`,
        label,
        userUsername: usernameFromImpactedUserLabel(label)
    }));
    const cardUserChipOverflow = userChipResult.overflow;

    const profileChipResult = makeChips(principal);
    let cardPrincipalLabel = 'Offending Principal';

    const cardProfileChipItems = profileChipResult.chips.map((label, idx) => ({
        key: `${v.Id}-pc-${idx}`, label, principalType
    }));
    const cardProfileCount = profileChipResult.chips.length + profileChipResult.overflow || 1;

    if (forbidden.toUpperCase().startsWith('MAX_PERMISSION_SETS:')) {
        cardPrincipalLabel = 'Offending User';
    } else {
        const cause = nz(v.Technical_Cause__c);
        if (cause.includes('via Profile:')) {
            cardPrincipalLabel = 'Offending Profile';
            principalType = 'Profile';
        } else if (cause.includes('via Permission Set:')) {
            cardPrincipalLabel = 'Offending Permission Set';
            principalType = 'PermissionSet';
        }
    }

    const showUsersImpactedStat = userCount != null && nz(String(userCount)) !== '';
    const cardHasUsersRow  = showUsersImpactedStat || cardUserChipItems.length > 0 || cardUserChipOverflow > 0;
    const cardHasProfileRow = cardProfileChipItems.length > 0;

    const status = nz(v.Status__c).toLowerCase();
    const isAcknowledged    = status === 'acknowledged';
    const isSnoozed         = status === 'snoozed';
    const isAutoRemediated  = status === 'auto-remediated';

    // Only PS-based violations can be auto-remediated
    const canRemediate = !isAcknowledged && !isSnoozed && !isAutoRemediated &&
        !forbidden.toUpperCase().startsWith('MAX_PERMISSION_SETS:') &&
        nz(v.Technical_Cause__c).includes('via Permission Set:');

    let snoozedUntilDisplay = '';
    if (v.Snoozed_Until__c) {
        try {
            const d = new Date(v.Snoozed_Until__c);
            if (!Number.isNaN(d.getTime())) {
                snoozedUntilDisplay = d.toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' });
            }
        } catch { /* ignore */ }
    }

    const isCritical = v.Severity__c === 'Critical';
    const baseCardClass = isAutoRemediated ? 'vio-card vio-card--remediated' :
                          isSnoozed        ? 'vio-card vio-card--snoozed' :
                          isAcknowledged   ? 'vio-card vio-card--acked' :
                                             'vio-card';
    
    const scanRecord = v.Compliance_Scan__r || {};
    const cardScanId   = nz(v.Compliance_Scan__c);
    const cardScanName = nz(scanRecord.Name);

    return {
        ...v,
        cardScanId,
        cardScanName,
        isCritical,
        isAcknowledged,
        isSnoozed,
        isAutoRemediated,
        canRemediate,
        snoozedUntilDisplay,
        severityIconName:         isCritical ? 'utility:priority' : 'utility:warning',
        severityIconWrapperClass: isCritical
            ? 'vio-sev-icon-wrap vio-sev-icon-wrap--critical'
            : 'vio-sev-icon-wrap vio-sev-icon-wrap--warning',
        severityBarClass:  isCritical ? 'vio-card__bar vio-card__bar--critical' : 'vio-card__bar vio-card__bar--warning',
        severityLabelClass: isCritical ? 'vio-card__sev-label vio-card__sev-label--critical' : 'vio-card__sev-label vio-card__sev-label--warning',
        cardClass: baseCardClass,
        cardClassWithClickable: baseCardClass + ' vio-card--clickable',
        cardWhatLine,
        cardScopeChips,
        hasScopeChips: cardScopeChips.length > 0,
        cardDetectedDisplay:  detectedDisplay,
        openForDays,
        cardHasRuleLink:      Boolean(v.Compliance_Rule__c),
        ruleLinkLabel:        v.Compliance_Rule__c ? nz(v.Compliance_Rule_Name__c) || 'View rule' : '',
        displayRuleNamePlain: nz(v.Compliance_Rule_Name__c) || '—',
        cardUserChipItems,
        cardUserChipOverflow,
        cardHasUsersRow,
        cardProfileChipItems,
        cardProfileCount,
        cardHasProfileRow,
        cardPrincipalLabel,
        showUsersImpactedStat,
        cardUserCountDisplay: showUsersImpactedStat ? String(userCount) : '',
        cardWhyFull:  rawWhy || null,
        cardWhyLine:  rawWhy ? truncate(rawWhy, WHY_MAX) : null
    };
}

export default class DriftwatchViolationList extends NavigationMixin(LightningElement) {
    @api scanRunId;

    @track severityFilter   = '';
    @track frameworkFilter  = '';
    @track scanFilter       = '';
    @track isModalOpen      = false;
    @track isSnoozeModalOpen    = false;
    @track isRemediateModalOpen = false;
    @track selectedViolation = null;
    @track acknowledgeNotes = '';
    @track snoozeDate       = '';
    @track snoozeReason     = '';
    @track isAcknowledging  = false;
    @track isSnoozeSaving   = false;
    @track isRemediating    = false;
    @track isExporting      = false;
    @track sortedBy         = 'Detected_At__c';
    @track sortedDirection  = 'desc';
    @track complianceScans  = [];

    wiredViolationsResult;
    wiredScansResult;
    _pageRefFired = false;

    @wire(CurrentPageReference)
    handlePageRef(pageRef) {
        if (!pageRef) return;
        if (pageRef.state && pageRef.state.c__severity) {
            this.severityFilter = pageRef.state.c__severity;
        }
        if (pageRef.state && pageRef.state.c__scanId) {
            this.scanFilter = pageRef.state.c__scanId;
        }
        if (!this._pageRefFired) {
            this._pageRefFired = true;
            return;
        }
        if (this.wiredViolationsResult) refreshApex(this.wiredViolationsResult);
    }

    get normalizedScanRunId() {
        // If we have a scan filter from page state, use that; otherwise use the scanRunId property
        if (this.scanFilter) {
            return this.scanFilter;
        }
        return this.scanRunId == null || this.scanRunId === '' ? '' : this.scanRunId;
    }

    @wire(getViolations, {
        scanRunId: '$normalizedScanRunId',
        severity:  '$severityFilter',
        framework: '$frameworkFilter'
    })
    wiredViolations(result) {
        this.wiredViolationsResult = result;
    }

    @wire(getComplianceScans)
    wiredScans(result) {
        this.wiredScansResult = result;
        if (result.data) {
            this.complianceScans = [
                { label: 'All Scans', value: '', selected: this.scanFilter === '' },
                ...result.data.map(scan => {
                    const dateStr = scan.CreatedDate ? new Date(scan.CreatedDate).toLocaleString(undefined, {
                        month: 'short', day: 'numeric', year: 'numeric',
                        hour: '2-digit', minute: '2-digit'
                    }) : '';
                    return {
                        label: `${scan.Name} - ${dateStr}`,
                        value: scan.Id,
                        selected: this.scanFilter === scan.Id
                    };
                })
            ];
        }
    }

    @api
    refreshViolations() {
        return this.wiredViolationsResult ? refreshApex(this.wiredViolationsResult) : Promise.resolve();
    }

    get violations() {
        const data = this.wiredViolationsResult && this.wiredViolationsResult.data;
        if (!data) return [];
        return data.map(v => enrichViolation(v));
    }

    get sortedViolations() {
        const list = [...this.violations];
        const field = this.sortedBy;
        const mult  = this.sortedDirection === 'asc' ? 1 : -1;
        list.sort((a, b) => {
            let va = a[field], vb = b[field];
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
            return va < vb ? -mult : va > vb ? mult : 0;
        });
        return list;
    }

    get groupedViolations() {
        const list = this.sortedViolations;
        const bucketOrder = [];
        const buckets = new Map();
        for (const row of list) {
            const dateKey = localDateKey(row.Detected_At__c);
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

    get totalViolationsMeta() {
        if (this.isLoading) return '';
        const n = this.violations.length;
        return n ? `${n} open violation${n !== 1 ? 's' : ''}` : '';
    }

    get criticalCount() { return this.violations.filter(v => v.Severity__c === 'Critical').length; }
    get warningCount()  { return this.violations.filter(v => v.Severity__c === 'Warning').length; }

    get isLoading() {
        const r = this.wiredViolationsResult;
        if (!r) return true;
        if (r.error) return false;
        return r.data === undefined;
    }

    get hasError()      { return !!(this.wiredViolationsResult && this.wiredViolationsResult.error); }
    get hasViolations() { return this.violations.length > 0; }

    get wireErrorMessage() {
        const e = this.wiredViolationsResult && this.wiredViolationsResult.error;
        if (!e) return '';
        if (typeof e.body === 'string') return e.body;
        if (e.body && e.body.message != null) return String(e.body.message);
        if (Array.isArray(e.body) && e.body.length > 0) {
            const first = e.body[0];
            if (first && first.message != null) return String(first.message);
        }
        return e.message != null ? String(e.message) : 'Failed to load violations.';
    }

    get scanOptions() {
        return this.complianceScans.map(opt => ({
            ...opt,
            selected: opt.value === this.scanFilter
        }));
    }

    get hasActiveFilters() {
        return !!(this.severityFilter || this.frameworkFilter || this.scanFilter ||
                  (this.scanRunId != null && this.scanRunId !== ''));
    }

    get severityOptions() {
        const active = this.severityFilter;
        return [
            { label: 'All Severities', value: '',         selected: active === '' },
            { label: 'Critical',       value: 'Critical', selected: active === 'Critical' },
            { label: 'Warning',        value: 'Warning',  selected: active === 'Warning' }
        ];
    }

    get sortFieldOptions() {
        const active = this.sortedBy;
        return [
            { label: 'Detected At',         value: 'Detected_At__c',          selected: active === 'Detected_At__c' },
            { label: 'Rule Name',            value: 'Compliance_Rule_Name__c', selected: active === 'Compliance_Rule_Name__c' },
            { label: 'Violation Number',     value: 'Name',                    selected: active === 'Name' },
            { label: 'Severity',             value: 'Severity__c',             selected: active === 'Severity__c' },
            { label: 'Framework',            value: 'Framework__c',            selected: active === 'Framework__c' },
            { label: 'Offending Principal',  value: 'Offending_Principal__c',  selected: active === 'Offending_Principal__c' },
            { label: 'Affected Users',       value: 'Offending_User_Count__c', selected: active === 'Offending_User_Count__c' },
            { label: 'Status',               value: 'Status__c',               selected: active === 'Status__c' }
        ];
    }

    get sortDirectionOptions() {
        const active = this.sortedDirection;
        return [
            { label: 'Ascending',  value: 'asc',  selected: active === 'asc' },
            { label: 'Descending', value: 'desc', selected: active === 'desc' }
        ];
    }

    get snoozeMinDate() {
        const d = new Date();
        d.setDate(d.getDate() + 1);
        return d.toISOString().split('T')[0];
    }

    handleScanFilterChange(event)     { this.scanFilter      = event.target.value; }
    handleSeverityChange(event)       { this.severityFilter  = event.target.value; }
    handleFrameworkChange(event)      { this.frameworkFilter = event.target.value; }
    handleSortFieldChange(event)      { this.sortedBy        = event.target.value; }
    handleSortDirectionChange(event)  { this.sortedDirection = event.target.value; }

    handleClearFilters() {
        this.scanFilter      = '';
        this.severityFilter  = '';
        this.frameworkFilter = '';
        ['#vl-scan', '#vl-severity'].forEach(id => {
            const el = this.template.querySelector(id);
            if (el) el.value = '';
        });
    }

    // ─── User / Principal navigation ─────────────────────────────────────────

    handleUserChipClick(event) {
        event.preventDefault();
        event.stopPropagation();
        const username = event.currentTarget.dataset.username;
        if (!username) return;
        getUserIdByUsername({ username })
            .then((userId) => {
                if (!userId) {
                    this.dispatchEvent(new ShowToastEvent({ title: 'User not found', message: 'Could not open a user record for this login.', variant: 'warning' }));
                    return;
                }
                this[NavigationMixin.Navigate]({ type: 'standard__recordPage', attributes: { recordId: userId, actionName: 'view' } });
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: (error.body && error.body.message) ? error.body.message : 'Unable to look up user.', variant: 'error' }));
            });
    }

    handlePrincipalChipClick(event) {
        event.preventDefault();
        event.stopPropagation();
        const name = event.currentTarget.dataset.name;
        const type = event.currentTarget.dataset.type;
        if (!name || !type) return;
        lookupPrincipalId({ principalType: type, name })
            .then((recordId) => {
                if (!recordId) {
                    this.dispatchEvent(new ShowToastEvent({ title: 'Record not found', message: `Could not find a ${type} record for "${name}".`, variant: 'warning' }));
                    return;
                }
                this[NavigationMixin.Navigate]({ type: 'standard__recordPage', attributes: { recordId, actionName: 'view' } });
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: (error.body && error.body.message) ? error.body.message : 'Unable to look up record.', variant: 'error' }));
            });
    }

    handleOpenViolationRecord(event) {
        event.preventDefault();
        event.stopPropagation(); // Prevent double navigation when clicking links inside the card
        const recordId = event.currentTarget.dataset.recordId;
        if (!recordId) return;
        this[NavigationMixin.Navigate]({ type: 'standard__recordPage', attributes: { recordId, actionName: 'view' } });
    }

    handleCardKeydown(event) {
        // Support Enter and Space for accessibility
        if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            const recordId = event.currentTarget.dataset.recordId;
            if (!recordId) return;
            this[NavigationMixin.Navigate]({ type: 'standard__recordPage', attributes: { recordId, actionName: 'view' } });
        }
    }

    handleOpenComplianceRule(event) {
        event.preventDefault();
        event.stopPropagation();
        const ruleId = event.currentTarget.dataset.ruleId;
        if (!ruleId) return;
        this[NavigationMixin.Navigate]({ type: 'standard__recordPage', attributes: { recordId: ruleId, actionName: 'view' } });
    }

    handleOpenScanRecord(event) {
        event.preventDefault();
        event.stopPropagation();
        const scanId = event.currentTarget.dataset.scanId;
        if (!scanId) return;
        this[NavigationMixin.Navigate]({ type: 'standard__recordPage', attributes: { recordId: scanId, actionName: 'view' } });
    }

    // ─── Acknowledge ──────────────────────────────────────────────────────────

    handleAcknowledgeClick(event) {
        event.stopPropagation(); // Prevent card click when clicking button
        const id  = event.currentTarget.dataset.violationId;
        const row = this.violations.find(v => v.Id === id);
        if (!row) return;
        this.selectedViolation = row;
        this.acknowledgeNotes  = '';
        this.isModalOpen       = true;
    }

    handleModalClose()  { this.isModalOpen = false; this.selectedViolation = null; this.acknowledgeNotes = ''; }
    handleModalContentClick(event) { event.stopPropagation(); }
    handleNotesChange(event) { this.acknowledgeNotes = event.target.value; }

    handleAcknowledge() {
        this.isAcknowledging = true;
        acknowledgeViolation({ violationId: this.selectedViolation.Id, notes: this.acknowledgeNotes })
            .then(() => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Violation acknowledged', message: `${this.selectedViolation.Name} acknowledged.`, variant: 'success' }));
                this.handleModalClose();
                refreshApex(this.wiredViolationsResult);
                this.dispatchEvent(new CustomEvent('violationupdated'));
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: error.body ? error.body.message : 'Failed to acknowledge violation.', variant: 'error' }));
            })
            .finally(() => { this.isAcknowledging = false; });
    }

    // ─── Feature 9: Snooze ────────────────────────────────────────────────────

    handleSnoozeClick(event) {
        event.stopPropagation(); // Prevent card click when clicking button
        const id  = event.currentTarget.dataset.violationId;
        const row = this.violations.find(v => v.Id === id);
        if (!row) return;
        this.selectedViolation  = row;
        this.snoozeDate         = '';
        this.snoozeReason       = '';
        this.isSnoozeModalOpen  = true;
    }

    handleSnoozeModalClose() { this.isSnoozeModalOpen = false; this.selectedViolation = null; this.snoozeDate = ''; this.snoozeReason = ''; }
    handleSnoozeDateChange(event)   { this.snoozeDate   = event.target.value; }
    handleSnoozeReasonChange(event) { this.snoozeReason = event.target.value; }

    handleSnoozeConfirm() {
        if (!this.snoozeDate) {
            this.dispatchEvent(new ShowToastEvent({ title: 'Date required', message: 'Please select a snooze expiry date.', variant: 'warning' }));
            return;
        }
        this.isSnoozeSaving = true;
        const snoozeUntilIso = this.snoozeDate + 'T23:59:59.000Z';
        snoozeViolation({ violationId: this.selectedViolation.Id, snoozeUntilIso, reason: this.snoozeReason })
            .then(() => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Violation snoozed', message: `${this.selectedViolation.Name} snoozed until ${this.snoozeDate}.`, variant: 'success' }));
                this.handleSnoozeModalClose();
                refreshApex(this.wiredViolationsResult);
                this.dispatchEvent(new CustomEvent('violationupdated'));
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: error.body ? error.body.message : 'Failed to snooze violation.', variant: 'error' }));
            })
            .finally(() => { this.isSnoozeSaving = false; });
    }

    // ─── Feature 1: Remediate ─────────────────────────────────────────────────

    handleRemediateClick(event) {
        event.stopPropagation(); // Prevent card click when clicking button
        const id  = event.currentTarget.dataset.violationId;
        const row = this.violations.find(v => v.Id === id);
        if (!row) return;
        this.selectedViolation    = row;
        this.isRemediateModalOpen = true;
    }

    handleRemediateModalClose() { this.isRemediateModalOpen = false; this.selectedViolation = null; }

    handleRemediateConfirm() {
        this.isRemediating = true;
        remediateViolation({ violationId: this.selectedViolation.Id })
            .then((message) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Remediation Started',
                    message: message || 'Remediation is being applied. Refresh the page in a few moments to see the results.',
                    variant: 'info'
                }));
                this.handleRemediateModalClose();
                // Refresh after a short delay to give the async process time to complete
                setTimeout(() => {
                    refreshApex(this.wiredViolationsResult);
                    this.dispatchEvent(new CustomEvent('violationupdated'));
                }, 3000);
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Remediation failed', message: error.body ? error.body.message : 'An error occurred.', variant: 'error' }));
            })
            .finally(() => { this.isRemediating = false; });
    }

    // ─── Feature 6: CSV Export ────────────────────────────────────────────────

    handleExportCSV() {
        this.isExporting = true;
        generateViolationsCSV({
            scanRunId: this.normalizedScanRunId,
            severity:  this.severityFilter,
            framework: this.frameworkFilter
        })
            .then((csv) => {
                const a = this.template.querySelector('.vl-csv-anchor');
                a.setAttribute('href', 'data:text/csv;charset=utf-8,' + encodeURIComponent(csv));
                a.setAttribute('download', `driftwatch-violations-${new Date().toISOString().slice(0, 10)}.csv`);
                a.click();
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Export failed', message: error.body ? error.body.message : 'Failed to generate CSV.', variant: 'error' }));
            })
            .finally(() => { this.isExporting = false; });
    }
}
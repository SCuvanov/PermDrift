import { LightningElement, api, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getViolations from '@salesforce/apex/DriftwatchLWCController.getViolations';
import acknowledgeViolation from '@salesforce/apex/DriftwatchLWCController.acknowledgeViolation';

const WHY_MAX = 220;

function nz(s) {
    if (s == null) {
        return '';
    }
    const t = String(s).trim();
    return t === '' ? '' : t;
}

function truncate(s, maxLen) {
    if (!s || s.length <= maxLen) {
        return s;
    }
    return s.slice(0, Math.max(0, maxLen - 1)).trimEnd() + '\u2026';
}

/** Design handoff: max 4 chips, remainder as +N (Compact Row). */
const PRINCIPAL_CHIP_MAX = 4;

function principalChips(principal) {
    const p = nz(principal);
    if (!p) {
        return { chips: [], overflow: 0 };
    }
    const rawParts = p.split(/[,;|]/).map((t) => t.trim()).filter(Boolean);
    const list = rawParts.length > 1 ? rawParts : [p];
    const chips = list.slice(0, PRINCIPAL_CHIP_MAX);
    const overflow = Math.max(0, list.length - PRINCIPAL_CHIP_MAX);
    return { chips, overflow };
}

/** Prefer semicolon-delimited Impacted_Users__c from server; else Offending_Principal__c. */
function violatedUserChips(impactedField, fallbackPrincipal) {
    const im = nz(impactedField);
    if (im) {
        const list = im
            .split(';')
            .map((t) => t.trim())
            .filter(Boolean);
        const chips = list.slice(0, PRINCIPAL_CHIP_MAX);
        const overflow = Math.max(0, list.length - PRINCIPAL_CHIP_MAX);
        return { chips, overflow };
    }
    return principalChips(fallbackPrincipal);
}

function enrichViolation(v) {
    const rule = v.Rule__r || {};
    const forbidden = nz(rule.Forbidden_Permission__c);
    const principal = nz(v.Offending_Principal__c);
    const obj = nz(v.Object_API_Name__c);
    const fld = nz(v.Field_API_Name__c);
    const framework = nz(v.Framework__c);
    const userCount = v.Offending_User_Count__c;
    const ruleCode = nz(rule.Rule_Code__c);
    const rawWhy = nz(rule.Rule_Description__c);

    let scopePart = '';
    if (obj && fld) {
        scopePart = `${obj}.${fld}`;
    } else if (obj) {
        scopePart = `${obj} (object)`;
    } else {
        scopePart = 'Org-wide / system';
    }

    let causeLine = '';
    if (forbidden && forbidden.toUpperCase().startsWith('MAX_PERMISSION_SETS:')) {
        const cap = forbidden.slice('MAX_PERMISSION_SETS:'.length).trim() || '?';
        const uc = userCount != null ? String(userCount) : '?';
        causeLine = `${principal} exceeds limit (${cap} max custom PS / user) — ${uc} assignment(s) on this user.`;
    } else if (forbidden && obj && fld) {
        causeLine = `${forbidden} applies to ${scopePart}; granted via ${principal}.`;
    } else if (forbidden && obj) {
        causeLine = `${forbidden} on ${obj} (object-level); granted via ${principal}.`;
    } else if (forbidden) {
        causeLine = `${forbidden} enabled on ${principal}.`;
    } else if (principal) {
        causeLine = `Access policy violated on principal ${principal}.`;
    } else {
        causeLine = 'Compliance check produced this violation.';
    }

    const technical = nz(v.Technical_Cause__c);
    const cardWhatLine = technical || causeLine;

    const metaParts = [];
    if (ruleCode) {
        metaParts.push(ruleCode);
    }
    metaParts.push(scopePart);
    if (framework) {
        metaParts.push(framework);
    }
    const usersLabel =
        userCount != null && userCount !== '' ? `${userCount} affected user${Number(userCount) === 1 ? '' : 's'}` : null;
    if (usersLabel) {
        metaParts.push(usersLabel);
    }
    if (v.Detected_At__c) {
        try {
            const d = new Date(v.Detected_At__c);
            if (!Number.isNaN(d.getTime())) {
                metaParts.push(
                    d.toLocaleString(undefined, {
                        month: 'short',
                        day: 'numeric',
                        year: 'numeric',
                        hour: '2-digit',
                        minute: '2-digit'
                    })
                );
            }
        } catch {
            /* ignore */
        }
    }
    metaParts.push(nz(v.Status__c) || 'Open');

    let ctxLine = '';
    if (forbidden && forbidden.toUpperCase().startsWith('MAX_PERMISSION_SETS:')) {
        const cap = forbidden.slice('MAX_PERMISSION_SETS:'.length).trim() || '?';
        const uc = userCount != null ? String(userCount) : '?';
        ctxLine = `${uc} custom PS assignment(s); policy limits to ${cap} per user`;
    } else if (forbidden && (obj || fld)) {
        ctxLine = `${forbidden} · ${scopePart}`;
    } else if (forbidden) {
        ctxLine = `${forbidden} · Org-wide/system`;
    } else if (obj || fld) {
        ctxLine = scopePart;
    } else {
        ctxLine = principal ? `${principal}` : 'See summary';
    }

    let detectedDisplay = '';
    if (v.Detected_At__c) {
        try {
            const d = new Date(v.Detected_At__c);
            if (!Number.isNaN(d.getTime())) {
                detectedDisplay = d.toLocaleString(undefined, {
                    month: 'short',
                    day: 'numeric',
                    year: 'numeric',
                    hour: '2-digit',
                    minute: '2-digit'
                });
            }
        } catch {
            detectedDisplay = '';
        }
    }

    const violatedChipResult = violatedUserChips(v.Impacted_Users__c, principal);
    const cardPrincipalChips = violatedChipResult.chips;
    const cardPrincipalChipOverflow = violatedChipResult.overflow;
    const cardPrincipalChipItems = cardPrincipalChips.map((label, idx) => ({
        key: `${v.Id}-pchip-${idx}`,
        label
    }));

    const cardHasChips =
        cardPrincipalChipItems.length > 0 || cardPrincipalChipOverflow > 0;
    const showUsersImpactedStat =
        v.Offending_User_Count__c != null && nz(String(v.Offending_User_Count__c)) !== '';
    const cardHasStatsRow = showUsersImpactedStat || cardHasChips;

    return {
        ...v,
        severityIconName: v.Severity__c === 'Critical' ? 'utility:error' : 'utility:warning',
        severityBarClass:
            v.Severity__c === 'Critical'
                ? 'violation-card__severity-bar violation-card__severity-bar_critical'
                : 'violation-card__severity-bar violation-card__severity-bar_warning',
        severityLabelClass:
            v.Severity__c === 'Critical'
                ? 'violation-card__sev-label violation-card__sev-label_critical'
                : 'violation-card__sev-label violation-card__sev-label_warning',
        severityIconSlotClass:
            v.Severity__c === 'Critical'
                ? 'violation-card__sev-icon-slot violation-card__sev-icon-slot_critical'
                : 'violation-card__sev-icon-slot violation-card__sev-icon-slot_warning',
        severityLitClass:
            v.Severity__c === 'Critical'
                ? 'violation-card__severity-lit'
                : 'violation-card__severity-lit violation-card__severity-lit_warn',
        cardWhatLine,
        cardCauseLine: causeLine,
        cardMetaLine: metaParts.filter(Boolean).join(' \u2022 '),
        cardViolationContext: ctxLine,
        cardDetectedDisplay: detectedDisplay,
        cardHasRuleLink: Boolean(v.Rule__c),
        ruleLinkLabel: v.Rule__c ? nz(v.Rule_Name__c) || 'View rule' : '',
        displayRuleNamePlain: nz(v.Rule_Name__c) || '\u2014',
        cardPrincipalChipItems,
        cardPrincipalChipOverflow,
        cardHasChips,
        showUsersImpactedStat,
        cardHasStatsRow,
        cardUserCountDisplay:
            v.Offending_User_Count__c != null && nz(String(v.Offending_User_Count__c)) !== ''
                ? String(v.Offending_User_Count__c)
                : '',
        cardWhyLine: rawWhy ? truncate(rawWhy, WHY_MAX) : null,
        cardHasWhy: Boolean(rawWhy),
        cardWhyFull: rawWhy || null
    };
}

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
        return data.map((v) => enrichViolation(v));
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
        return e.message != null ? String(e.message) : 'Failed to load violations.';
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

    handleOpenComplianceRule(event) {
        event.preventDefault();
        event.stopPropagation();
        const ruleId = event.currentTarget.dataset.ruleId;
        if (!ruleId) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: ruleId,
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
                        title: 'Violation acknowledged',
                        message: `"${this.selectedViolation.Name}" has been acknowledged.`,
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
import { LightningElement, track } from 'lwc';
import { deleteRecord } from 'lightning/uiRecordApi';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getActiveRules from '@salesforce/apex/DriftwatchLWCController.getActiveRules';
import lookupPrincipalId from '@salesforce/apex/DriftwatchLWCController.lookupPrincipalId';

const FW_COLORS = {
    Internal: '#0176d3',
    SOC2:     '#7526e3',
    CIS:      '#dd7a01',
    NIST:     '#2e844a',
    ISO27001: '#ba0517'
};
const FW_COLOR_DEFAULT = '#5e6b7a';

function toChips(val, type) {
    if (!val || !String(val).trim()) return [];
    return String(val).trim().split(',')
        .map(s => s.trim())
        .filter(Boolean)
        .map((label, i) => ({ key: `${i}-${label}`, label, type: type || null }));
}

function bypassSummary(blockedTotal, allowedTotal) {
    const parts = [];
    if (blockedTotal > 0) parts.push(`${blockedTotal} blocked`);
    if (allowedTotal > 0) parts.push(`${allowedTotal} allowed`);
    return 'Bypass · ' + parts.join(' · ');
}

export default class DriftwatchRuleManager extends NavigationMixin(LightningElement) {
    @track showHelp = false;
    @track expandedRuleIds = {};
    @track showNewRuleForm = false;
    @track editingRuleId = null;
    @track pendingDeleteRule = null;
    @track rules = [];
    @track isLoading = true;
    @track _error = null;

    connectedCallback() {
        this._loadRules();
    }

    _loadRules() {
        this.isLoading = true;
        this._error = null;
        getActiveRules()
            .then(data => {
                this.rules = data;
                this.isLoading = false;
            })
            .catch(error => {
                this._error = error;
                this.isLoading = false;
            });
    }

    get hasError()  { return !!this._error; }

    get wireErrorMessage() {
        const e = this._error;
        if (!e) return '';
        if (typeof e.body === 'string') return e.body;
        if (e.body && e.body.message != null) return String(e.body.message);
        if (Array.isArray(e.body) && e.body.length > 0) {
            const first = e.body[0];
            if (first && first.message != null) return String(first.message);
        }
        return e.message != null ? String(e.message) : 'Failed to load compliance rules.';
    }

    get hasRules()      { return this.rules.length > 0; }
    get totalRuleCount(){ return this.rules.length; }
    get frameworkCount(){ return this.rulesByFramework.length; }

    get rulesByFramework() {
        const grouped = {};
        for (const rule of this.rules) {
            const fw = rule.Framework__c || 'Uncategorized';
            if (!grouped[fw]) grouped[fw] = [];

            const blockedUsersChips    = toChips(rule.Blocked_Users__c,            'User');
            const blockedRolesChips    = toChips(rule.Blocked_Roles__c,            'UserRole');
            const blockedProfilesChips = toChips(rule.Blocked_Profiles__c,         'Profile');
            const blockedPermSetsChips = toChips(rule.Blocked_Permission_Sets__c,  'PermissionSet');
            const allowedUsersChips    = toChips(rule.Allowed_Users__c,            'User');
            const allowedRolesChips    = toChips(rule.Allowed_Roles__c,            'UserRole');
            const allowedProfilesChips = toChips(rule.Allowed_Profiles__c,         'Profile');
            const allowedPermSetsChips = toChips(rule.Allowed_Permission_Sets__c,  'PermissionSet');

            const blockedTotal = blockedUsersChips.length + blockedRolesChips.length +
                                 blockedProfilesChips.length + blockedPermSetsChips.length;
            const allowedTotal = allowedUsersChips.length + allowedRolesChips.length +
                                 allowedProfilesChips.length + allowedPermSetsChips.length;
            const hasBypassRules = blockedTotal > 0 || allowedTotal > 0;
            const isExpanded = Boolean(this.expandedRuleIds[rule.Id]);

            grouped[fw].push({
                ...rule,
                blockedUsersChips,    blockedRolesChips,
                blockedProfilesChips, blockedPermSetsChips,
                allowedUsersChips,    allowedRolesChips,
                allowedProfilesChips, allowedPermSetsChips,
                hasBlockedUsers:    blockedUsersChips.length > 0,
                hasBlockedRoles:    blockedRolesChips.length > 0,
                hasBlockedProfiles: blockedProfilesChips.length > 0,
                hasBlockedPermSets: blockedPermSetsChips.length > 0,
                hasAllowedUsers:    allowedUsersChips.length > 0,
                hasAllowedRoles:    allowedRolesChips.length > 0,
                hasAllowedProfiles: allowedProfilesChips.length > 0,
                hasAllowedPermSets: allowedPermSetsChips.length > 0,
                hasAnyBlocked: blockedTotal > 0,
                hasAnyAllowed: allowedTotal > 0,
                hasBypassRules,
                bypassSummaryText:  hasBypassRules ? bypassSummary(blockedTotal, allowedTotal) : '',
                isExpanded,
                bypassExpandedAttr: isExpanded ? 'true' : 'false',
                bypassChevronIcon:  isExpanded ? 'utility:chevronup' : 'utility:chevrondown',
                sevBadgeClass: rule.Severity__c === 'Critical'
                    ? 'sev-badge sev-badge--critical'
                    : 'sev-badge sev-badge--warning'
            });
        }
        return Object.keys(grouped)
            .sort()
            .map(fw => {
                const color = FW_COLORS[fw] || FW_COLOR_DEFAULT;
                return {
                    framework: fw,
                    rules: grouped[fw],
                    ruleCountLabel: `${grouped[fw].length} rule${grouped[fw].length === 1 ? '' : 's'}`,
                    headerBorderStyle: `border-left: 4px solid ${color}; padding: 6px 0 6px 14px;`
                };
            });
    }

    handleToggleHelp() {
        this.showHelp = !this.showHelp;
    }

    handleToggleBypass(event) {
        const ruleId = event.currentTarget.dataset.ruleId;
        this.expandedRuleIds = { ...this.expandedRuleIds, [ruleId]: !this.expandedRuleIds[ruleId] };
    }

    async handleCopyRule(event) {
        const code = event.currentTarget.dataset.ruleCode;
        if (!code) return;
        try {
            await navigator.clipboard.writeText(code);
            this.dispatchEvent(new ShowToastEvent({ title: 'Copied', message: `Rule code: ${code}`, variant: 'success' }));
        } catch {
            this.dispatchEvent(new ShowToastEvent({ title: 'Rule Code', message: code, variant: 'info' }));
        }
    }

    handleOpenRule(event) {
        event.preventDefault();
        const recordId = event.currentTarget.dataset.recordId;
        if (!recordId) return;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId, actionName: 'view' }
        });
    }

    handleChipClick(event) {
        event.preventDefault();
        event.stopPropagation();
        const name = event.currentTarget.dataset.name;
        const type = event.currentTarget.dataset.type;
        if (!name || !type) return;
        lookupPrincipalId({ principalType: type, name })
            .then((recordId) => {
                if (!recordId) {
                    this.dispatchEvent(new ShowToastEvent({
                        title: 'Record not found',
                        message: `Could not find a ${type} record for "${name}".`,
                        variant: 'warning'
                    }));
                    return;
                }
                this[NavigationMixin.Navigate]({
                    type: 'standard__recordPage',
                    attributes: { recordId, actionName: 'view' }
                });
            })
            .catch((error) => {
                const msg = (error.body && error.body.message) ? error.body.message : 'Unable to look up record.';
                this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: msg, variant: 'error' }));
            });
    }

    get ruleModalTitle() {
        return this.editingRuleId ? 'Edit Compliance Rule' : 'New Compliance Rule';
    }

    handleAddNewRule() {
        this.editingRuleId = null;
        this.showNewRuleForm = true;
    }

    handleEditRule(event) {
        this.editingRuleId = event.currentTarget.dataset.recordId;
        this.showNewRuleForm = true;
    }

    handleCancelNewRule() {
        this.showNewRuleForm = false;
        this.editingRuleId = null;
    }

    handleNewRuleSaved() {
        this.showNewRuleForm = false;
        this.editingRuleId = null;
        this._loadRules();
    }

    handleFormError(event) {
        this.dispatchEvent(new ShowToastEvent({
            title: 'Error saving rule',
            message: event.detail.detail || 'An unexpected error occurred.',
            variant: 'error'
        }));
    }

    handleDeleteRule(event) {
        const recordId = event.currentTarget.dataset.recordId;
        const ruleName = event.currentTarget.dataset.ruleName;
        this.pendingDeleteRule = { Id: recordId, Name: ruleName };
    }

    handleCancelDelete() {
        this.pendingDeleteRule = null;
    }

    handleConfirmDelete() {
        const { Id, Name } = this.pendingDeleteRule;
        this.pendingDeleteRule = null;
        deleteRecord(Id)
            .then(() => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Deleted',
                    message: `${Name} was deleted.`,
                    variant: 'success'
                }));
                this._loadRules();
            })
            .catch(error => {
                const msg = (error.body && error.body.message) ? error.body.message : 'Delete failed.';
                this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: msg, variant: 'error' }));
            });
    }

    navigateToComplianceRuleList() {
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: 'Driftwatch_Compliance_Rule__c', actionName: 'list' }
        });
    }
}
import { LightningElement, track, wire } from 'lwc';
import { deleteRecord } from 'lightning/uiRecordApi';
import { NavigationMixin, CurrentPageReference } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getActiveRules from '@salesforce/apex/DriftwatchLWCController.getActiveRules';
import lookupPrincipalId from '@salesforce/apex/DriftwatchLWCController.lookupPrincipalId';
import cloneRule from '@salesforce/apex/DriftwatchLWCController.cloneRule';

const FW_ACCENT_CLASS = {
    Internal: 'fw-accent-internal',
    SOC2:     'fw-accent-soc2',
    CIS:      'fw-accent-cis',
    NIST:     'fw-accent-nist',
    ISO27001: 'fw-accent-iso27001'
};

function toChips(val, type) {
    if (!val || !String(val).trim()) return [];
    return String(val).trim().split(',')
        .map(s => s.trim())
        .filter(Boolean)
        .map((label, i) => ({ key: `${i}-${label}`, label, type: type || null }));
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

    _pageRefFired = false;

    connectedCallback() {
        this._loadRules();
    }

    @wire(CurrentPageReference)
    wiredPageRef() {
        if (!this._pageRefFired) {
            this._pageRefFired = true;
            return;
        }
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

    get hasRules()       { return this.rules.length > 0; }
    get totalRuleCount() { return this.rules.length; }
    get activeRuleCount(){ return this.rules.filter(r => r.Is_Active__c).length; }
    get frameworkCount() { return this.rulesByFramework.length; }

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

            const forbidden = rule.Forbidden_Permission__c;
            const obj       = rule.Object_API_Name__c;
            const fld       = rule.Field_API_Name__c;
            const scopeChips = [];
            if (forbidden && forbidden.toUpperCase().startsWith('MAX_PERMISSION_SETS:')) {
                const cap = forbidden.slice('MAX_PERMISSION_SETS:'.length).trim() || '?';
                scopeChips.push({ key: 'perm', label: `Limit: ${cap} PS/user`, cssClass: 'rc-chip rc-chip--perm' });
            } else if (forbidden) {
                scopeChips.push({ key: 'perm', label: forbidden, cssClass: 'rc-chip rc-chip--perm' });
                if (obj && fld) {
                    scopeChips.push({ key: 'obj', label: obj, cssClass: 'rc-chip rc-chip--scope' });
                    scopeChips.push({ key: 'fld', label: fld, cssClass: 'rc-chip rc-chip--scope' });
                } else if (obj) {
                    scopeChips.push({ key: 'obj', label: obj, cssClass: 'rc-chip rc-chip--scope' });
                } else {
                    scopeChips.push({ key: 'sys', label: 'System-wide', cssClass: 'rc-chip rc-chip--scope' });
                }
            }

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
                scopeChips,
                hasScopeChips: scopeChips.length > 0,
                isExpanded,
                bypassExpandedAttr: isExpanded ? 'true' : 'false',
                bypassToggleLabel:  isExpanded ? 'Hide Bypass' : 'View Bypass',
                sevBadgeClass: rule.Severity__c === 'Critical'
                    ? 'sev-badge sev-badge--critical'
                    : 'sev-badge sev-badge--warning',
                isActive: rule.Is_Active__c,
                statusBadgeClass: rule.Is_Active__c ? 'rule-status-badge rule-status-badge--active' : 'rule-status-badge rule-status-badge--inactive',
                cardClass: rule.Is_Active__c ? 'rule-card' : 'rule-card rule-card--inactive',
                cardClassWithClickable: rule.Is_Active__c ? 'rule-card rule-card--clickable' : 'rule-card rule-card--inactive rule-card--clickable'
            });
        }
        return Object.keys(grouped)
            .sort()
            .map(fw => {
                const accent = FW_ACCENT_CLASS[fw] || 'fw-accent-default';
                return {
                    framework: fw,
                    rules: grouped[fw],
                    ruleCountLabel: `${grouped[fw].length} rule${grouped[fw].length === 1 ? '' : 's'}`,
                    headerAccentClass: `fw-header ${accent}`
                };
            });
    }

    handleToggleHelp() {
        this.showHelp = !this.showHelp;
    }

    handleToggleBypass(event) {
        event.stopPropagation(); // Prevent card click when clicking toggle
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
        // If the click came from a chip, button, or any <a> inside the card, let that
        // element's own handler run instead — don't override it with card navigation.
        if (event.target !== event.currentTarget && event.target.closest('a, button')) {
            return;
        }
        event.preventDefault();
        event.stopPropagation();
        const recordId = event.currentTarget.dataset.recordId;
        if (!recordId) return;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId, actionName: 'view' }
        });
    }

    handleCardKeydown(event) {
        // Support Enter and Space for accessibility
        if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            const recordId = event.currentTarget.dataset.recordId;
            if (!recordId) return;
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: { recordId, actionName: 'view' }
            });
        }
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
        event.stopPropagation(); // Prevent card click when clicking button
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
        event.stopPropagation(); // Prevent card click when clicking button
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

    // ─── Feature 10: Rule Cloning ─────────────────────────────────────────────

    handleCloneRule(event) {
        event.stopPropagation(); // Prevent card click when clicking button
        const recordId   = event.currentTarget.dataset.recordId;
        const ruleName   = event.currentTarget.dataset.ruleName;
        cloneRule({ ruleId: recordId })
            .then((newId) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Rule cloned',
                    message: `"Copy of ${ruleName}" created as inactive. Edit it before activating.`,
                    variant: 'success'
                }));
                this._loadRules();
                // Open the new clone for editing immediately
                this.editingRuleId  = newId;
                this.showNewRuleForm = true;
            })
            .catch((error) => {
                const msg = (error.body && error.body.message) ? error.body.message : 'Clone failed.';
                this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: msg, variant: 'error' }));
            });
    }
}
import { LightningElement, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getActiveRules from '@salesforce/apex/DriftwatchLWCController.getActiveRules';

const FW_COLORS = {
    Internal: '#0176d3',
    SOC2:     '#7526e3',
    CIS:      '#dd7a01',
    NIST:     '#2e844a',
    ISO27001: '#ba0517'
};
const FW_COLOR_DEFAULT = '#5e6b7a';

const ALLOWED_BYPASS_FIELDS = [
    'Allowed_Permission_Sets__c', 'Allowed_Profiles__c',
    'Allowed_Roles__c', 'Allowed_Users__c'
];
const BLOCKED_BYPASS_FIELDS = [
    'Blocked_Permission_Sets__c', 'Blocked_Profiles__c',
    'Blocked_Roles__c', 'Blocked_Users__c'
];

function summarizeBypass(rule, fields) {
    return fields
        .map(f => rule[f])
        .filter(v => v != null && String(v).trim() !== '')
        .map(v => String(v).trim())
        .join('; ');
}

export default class DriftwatchRuleManager extends NavigationMixin(LightningElement) {
    @track showHelp = false;

    wiredRulesResult;

    @wire(getActiveRules)
    wiredRules(result) {
        this.wiredRulesResult = result;
    }

    get rules() {
        return (this.wiredRulesResult && this.wiredRulesResult.data) || [];
    }

    get isLoading() { return !this.wiredRulesResult; }
    get hasError()  { return !!(this.wiredRulesResult && this.wiredRulesResult.error); }

    get wireErrorMessage() {
        const e = this.wiredRulesResult && this.wiredRulesResult.error;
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
            const bypassAllowedLine = summarizeBypass(rule, ALLOWED_BYPASS_FIELDS);
            const bypassBlockedLine = summarizeBypass(rule, BLOCKED_BYPASS_FIELDS);
            grouped[fw].push({
                ...rule,
                bypassAllowedLine,
                bypassBlockedLine,
                hasBypassSummary: Boolean(bypassAllowedLine || bypassBlockedLine),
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

    handleAddNewRule() {
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: 'Driftwatch_Compliance_Rule__c', actionName: 'new' }
        });
    }

    navigateToComplianceRuleList() {
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: 'Driftwatch_Compliance_Rule__c', actionName: 'list' }
        });
    }
}

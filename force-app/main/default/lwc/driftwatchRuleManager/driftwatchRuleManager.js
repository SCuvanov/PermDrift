import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getActiveRules from '@salesforce/apex/DriftwatchLWCController.getActiveRules';
import seedBundledComplianceRulesIfEmpty from '@salesforce/apex/DriftwatchLWCController.seedBundledComplianceRulesIfEmpty';

const ALLOWED_BYPASS_FIELDS = [
    'Allowed_Permission_Sets__c',
    'Allowed_Profiles__c',
    'Allowed_Roles__c',
    'Allowed_Users__c'
];

const BLOCKED_BYPASS_FIELDS = [
    'Blocked_Permission_Sets__c',
    'Blocked_Profiles__c',
    'Blocked_Roles__c',
    'Blocked_Users__c'
];

function summarizeBypassFields(rule, fieldApiNames) {
    const parts = [];
    for (const fn of fieldApiNames) {
        const v = rule[fn];
        if (v != null && String(v).trim() !== '') {
            parts.push(String(v).trim());
        }
    }
    return parts.join('; ');
}

export default class DriftwatchRuleManager extends NavigationMixin(LightningElement) {
    wiredRulesResult;
    isSeeding = false;

    @wire(getActiveRules)
    wiredRules(result) {
        this.wiredRulesResult = result;
    }

    get rules() {
        return (this.wiredRulesResult && this.wiredRulesResult.data) || [];
    }

    get isLoading() {
        return !this.wiredRulesResult;
    }

    get hasError() {
        return this.wiredRulesResult && this.wiredRulesResult.error;
    }

    get error() {
        return this.wiredRulesResult && this.wiredRulesResult.error;
    }

    get hasRules() {
        return this.rules.length > 0;
    }

    get totalRuleCount() {
        return this.rules.length;
    }

    get frameworkCount() {
        return this.rulesByFramework.length;
    }

    get rulesByFramework() {
        const grouped = {};
        for (const rule of this.rules) {
            const fw = rule.Framework__c || 'Uncategorized';
            if (!grouped[fw]) {
                grouped[fw] = [];
            }
            const bypassAllowedLine = summarizeBypassFields(rule, ALLOWED_BYPASS_FIELDS);
            const bypassBlockedLine = summarizeBypassFields(rule, BLOCKED_BYPASS_FIELDS);
            grouped[fw].push({
                ...rule,
                bypassAllowedLine,
                bypassBlockedLine,
                hasBypassSummary: Boolean(bypassAllowedLine || bypassBlockedLine),
                severityBadgeClass:
                    rule.Severity__c === 'Critical'
                        ? 'slds-badge slds-theme_error'
                        : 'slds-badge slds-theme_warning'
            });
        }
        return Object.keys(grouped)
            .sort()
            .map(fw => ({
                framework: fw,
                sectionLabel: `${fw} (${grouped[fw].length})`,
                rules: grouped[fw]
            }));
    }

    async handleInstallBundled() {
        if (this.isSeeding) {
            return;
        }
        this.isSeeding = true;
        try {
            const inserted = await seedBundledComplianceRulesIfEmpty();
            if (inserted > 0) {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'Defaults Installed',
                        message: `${inserted} Compliance Rule(s) Loaded From Package.`,
                        variant: 'success'
                    })
                );
                await refreshApex(this.wiredRulesResult);
            } else {
                this.dispatchEvent(
                    new ShowToastEvent({
                        title: 'No Changes',
                        message:
                            'Your Org Already Has Compliance Rule Records, Or Bundled JSON Is Unavailable.',
                        variant: 'info'
                    })
                );
            }
        } catch (e) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Install Failed',
                    message: e.body && e.body.message ? e.body.message : e.message,
                    variant: 'error'
                })
            );
        } finally {
            this.isSeeding = false;
        }
    }

    async handleCopyRule(event) {
        const code = event.currentTarget.dataset.ruleCode;
        if (!code) {
            return;
        }
        try {
            await navigator.clipboard.writeText(code);
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Copied',
                    message: `Rule Code: ${code}`,
                    variant: 'success'
                })
            );
        } catch {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Rule Code',
                    message: code,
                    variant: 'info'
                })
            );
        }
    }

    handleOpenRule(event) {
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

    handleAddNewRule() {
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: {
                objectApiName: 'Driftwatch_Compliance_Rule__c',
                actionName: 'new'
            }
        });
    }

    navigateToComplianceRuleList() {
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: {
                objectApiName: 'Driftwatch_Compliance_Rule__c',
                actionName: 'list'
            }
        });
    }
}
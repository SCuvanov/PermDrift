import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import simulatePermissionSetAssignment from '@salesforce/apex/DriftwatchLWCController.simulatePermissionSetAssignment';

function enrichRow(row) {
    return {
        ...row,
        sevClass: row.severity === 'Critical'
            ? 'sim-sev sim-sev--critical'
            : 'sim-sev sim-sev--warning'
    };
}

export default class DriftwatchImpactSimulator extends LightningElement {
    @track permissionSetName = '';
    @track username = '';
    @track results = null;
    @track isSimulating = false;
    @track showSafeRows = false;
    @track hasRun = false;

    handlePsChange(event)   { this.permissionSetName = event.target.value; }
    handleUserChange(event) { this.username = event.target.value; }
    handleToggleSafe()      { this.showSafeRows = !this.showSafeRows; }

    get safeToggleLabel() { return this.showSafeRows ? 'Hide' : 'Show'; }

    get hasResults()   { return this.results !== null && this.results.length > 0; }
    get showEmptyState() { return !this.isSimulating && !this.hasResults && !this.hasRun; }

    get violatingResults() {
        if (!this.results) return [];
        return this.results.filter(r => r.wouldViolate).map(enrichRow);
    }

    get safeResults() {
        if (!this.results) return [];
        return this.results.filter(r => !r.wouldViolate).map(enrichRow);
    }

    get violationCount() { return this.violatingResults.length; }
    get safeCount()      { return this.safeResults.length; }

    get hasViolations()   { return this.violationCount > 0; }
    get showSafeSection() { return this.safeCount > 0; }
    get isAllClear()      { return this.hasRun && this.results !== null && this.violationCount === 0; }

    handleSimulate() {
        if (!this.permissionSetName.trim() || !this.username.trim()) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Input required',
                message: 'Enter both a Permission Set API Name and a User Username.',
                variant: 'warning'
            }));
            return;
        }

        this.isSimulating = true;
        this.results      = null;
        this.showSafeRows = false;

        simulatePermissionSetAssignment({
            permissionSetName: this.permissionSetName.trim(),
            username:          this.username.trim()
        })
            .then(data => {
                this.results = data || [];
                this.hasRun  = true;

                if (this.results.length === 0) {
                    this.dispatchEvent(new ShowToastEvent({
                        title: 'No rules checked',
                        message: 'The permission set or user was not found, or no active rules apply.',
                        variant: 'warning'
                    }));
                } else if (this.violationCount > 0) {
                    this.dispatchEvent(new ShowToastEvent({
                        title: `${this.violationCount} rule(s) would be violated`,
                        message: `Assigning ${this.permissionSetName} to ${this.username} would trigger ${this.violationCount} compliance violation(s).`,
                        variant: 'warning'
                    }));
                } else {
                    this.dispatchEvent(new ShowToastEvent({
                        title: 'All clear',
                        message: 'No compliance violations would result from this assignment.',
                        variant: 'success'
                    }));
                }
            })
            .catch(e => {
                const msg = e && e.body && e.body.message ? e.body.message : 'Simulation failed.';
                this.dispatchEvent(new ShowToastEvent({ title: 'Error', message: msg, variant: 'error' }));
                this.hasRun = true;
            })
            .finally(() => { this.isSimulating = false; });
    }
}
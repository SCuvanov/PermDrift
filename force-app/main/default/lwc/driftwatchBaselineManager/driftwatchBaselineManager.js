import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getBaselines from '@salesforce/apex/DriftwatchLWCController.getBaselines';
import createBaseline from '@salesforce/apex/DriftwatchLWCController.createBaseline';
import compareWithBaseline from '@salesforce/apex/DriftwatchLWCController.compareWithBaseline';
import deleteBaseline from '@salesforce/apex/DriftwatchLWCController.deleteBaseline';

function enrichDiffRow(row) {
    return {
        ...row,
        sevClass: row.severity === 'Critical'
            ? 'bl-sev bl-sev--critical'
            : 'bl-sev bl-sev--warning'
    };
}

export default class DriftwatchBaselineManager extends LightningElement {
    @track baselines = [];
    @track diffResult = null;
    @track activeDiffId = null;
    @track isLoading = false;
    @track isModalOpen = false;
    @track isSaving = false;
    @track newBaselineName = '';
    @track newBaselineDesc = '';

    connectedCallback() {
        this.loadBaselines();
    }

    loadBaselines() {
        this.isLoading = true;
        getBaselines()
            .then(data => {
                this.baselines = (data || []).map(bl => ({
                    ...bl,
                    rowClass: bl.isActive
                        ? 'bl-row bl-row--active'
                        : 'bl-row'
                }));
            })
            .catch(e => this.showError('Failed to load baselines', e))
            .finally(() => { this.isLoading = false; });
    }

    get hasBaselines() { return this.baselines.length > 0; }
    get hasNewViolations()      { return this.diffResult && this.diffResult.newCount > 0; }
    get hasResolvedViolations() { return this.diffResult && this.diffResult.resolvedCount > 0; }
    get diffIsClean() {
        return this.diffResult &&
               this.diffResult.newCount === 0 &&
               this.diffResult.resolvedCount === 0;
    }

    handleOpenNewModal() { this.isModalOpen = true; }
    handleModalClose()   { this.isModalOpen = false; this.newBaselineName = ''; this.newBaselineDesc = ''; }
    stopProp(event)      { event.stopPropagation(); }
    handleNameChange(event) { this.newBaselineName = event.target.value; }
    handleDescChange(event) { this.newBaselineDesc = event.target.value; }

    handleCreateBaseline() {
        if (!this.newBaselineName.trim()) {
            this.dispatchEvent(new ShowToastEvent({ title: 'Name required', message: 'Enter a name for this baseline.', variant: 'warning' }));
            return;
        }
        this.isSaving = true;
        createBaseline({ name: this.newBaselineName.trim(), description: this.newBaselineDesc.trim() })
            .then(dto => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Baseline created',
                    message: `"${dto.name}" saved with ${dto.violationCount} violation(s).`,
                    variant: 'success'
                }));
                this.handleModalClose();
                this.loadBaselines();
            })
            .catch(e => this.showError('Failed to create baseline', e))
            .finally(() => { this.isSaving = false; });
    }

    handleCompare(event) {
        const id   = event.currentTarget.dataset.id;
        const name = event.currentTarget.dataset.name;
        this.activeDiffId = id;
        this.diffResult   = null;
        this.isLoading    = true;

        compareWithBaseline({ baselineId: id })
            .then(result => {
                this.diffResult = {
                    ...result,
                    newViolations:      (result.newViolations || []).map(enrichDiffRow),
                    resolvedViolations: (result.resolvedViolations || []).map(enrichDiffRow)
                };
            })
            .catch(e => this.showError(`Failed to compare with "${name}"`, e))
            .finally(() => { this.isLoading = false; });
    }

    handleClearDiff() {
        this.diffResult   = null;
        this.activeDiffId = null;
    }

    handleDelete(event) {
        const id   = event.currentTarget.dataset.id;
        const name = event.currentTarget.dataset.name;
        // eslint-disable-next-line no-alert
        if (!window.confirm(`Delete baseline "${name}"? This cannot be undone.`)) return;

        deleteBaseline({ baselineId: id })
            .then(() => {
                this.dispatchEvent(new ShowToastEvent({ title: 'Deleted', message: `Baseline "${name}" deleted.`, variant: 'success' }));
                if (this.activeDiffId === id) {
                    this.diffResult   = null;
                    this.activeDiffId = null;
                }
                this.loadBaselines();
            })
            .catch(e => this.showError('Failed to delete baseline', e));
    }

    showError(title, e) {
        const msg = e && e.body && e.body.message ? e.body.message : (e && e.message ? e.message : 'An error occurred.');
        this.dispatchEvent(new ShowToastEvent({ title, message: msg, variant: 'error' }));
    }
}
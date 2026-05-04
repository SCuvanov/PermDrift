import { LightningElement, track, wire } from 'lwc';
import { NavigationMixin, CurrentPageReference } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getScanHistory from '@salesforce/apex/DriftwatchLWCController.getScanHistory';
import runManualScan from '@salesforce/apex/DriftwatchLWCController.runManualScan';
import getUserRiskScores from '@salesforce/apex/DriftwatchLWCController.getUserRiskScores';
import getScheduledJobs from '@salesforce/apex/DriftwatchAdminController.getScheduledJobs';

const RECENT_LIMIT = 5;
const TREND_CHART_HEIGHT = 120;

function enrichScan(scan) {
    const trigger = (scan.Triggered_By__c || 'Manual');
    const tl = trigger.toLowerCase();
    const triggerChipClass = [
        tl === 'scheduled' ? 'trigger-chip trigger-chip--scheduled' :
        tl === 'api'       ? 'trigger-chip trigger-chip--api' :
                             'trigger-chip',
        'mini-scan__cell-c'
    ].join(' ');

    const crit = scan.Critical_Violations__c || 0;
    const warn = scan.Warning_Violations__c  || 0;
    const criticalValClass = crit > 0 ? 'mini-val mini-val--critical' : 'mini-val mini-val--zero';
    const warningValClass  = warn > 0 ? 'mini-val mini-val--warning'  : 'mini-val mini-val--zero';

    const status = scan.Status__c || '';
    const statusBadgeClass = [
        status === 'Completed' ? 'status-badge status-badge--completed' :
        status === 'Failed'    ? 'status-badge status-badge--failed'    :
                                 'status-badge status-badge--running',
        'mini-scan__cell-c'
    ].join(' ');

    return { ...scan, triggerChipClass, criticalValClass, warningValClass, statusBadgeClass };
}

export default class DriftwatchDashboard extends NavigationMixin(LightningElement) {
    @track isScanning = false;
    @track hoveredKey = null;
    @track scheduledJobs = [];

    wiredScansResult;
    wiredRiskResult;
    _pageRefFired = false;

    @wire(getScanHistory)
    wiredScans(result) {
        this.wiredScansResult = result;
    }

    @wire(getUserRiskScores)
    wiredRisk(result) {
        this.wiredRiskResult = result;
    }

    @wire(CurrentPageReference)
    wiredPageRef() {
        if (!this._pageRefFired) {
            this._pageRefFired = true;
            return;
        }
        if (this.wiredScansResult) refreshApex(this.wiredScansResult);
        if (this.wiredRiskResult)  refreshApex(this.wiredRiskResult);
        getScheduledJobs()
            .then(jobs => { this.scheduledJobs = jobs || []; })
            .catch(() => {});
    }

    get scanData() {
        return (this.wiredScansResult && this.wiredScansResult.data) || [];
    }

    get latestScan() {
        return this.scanData.length > 0 ? this.scanData[0] : null;
    }

    get criticalCount() {
        return this.latestScan ? (this.latestScan.Critical_Violations__c || 0) : 0;
    }

    get warningCount() {
        return this.latestScan ? (this.latestScan.Warning_Violations__c || 0) : 0;
    }

    get headerMeta() {
        const scan = this.latestScan;
        if (!scan) return 'Permission Compliance Monitor';
        return `Permission Compliance Monitor · Last Scan: ${this.formattedLastScanTime} · Triggered By: ${scan.Triggered_By__c}`;
    }

    get formattedLastScanTime() {
        const scan = this.latestScan;
        if (!scan || !scan.Started_At__c) return '';
        return new Date(scan.Started_At__c).toLocaleString();
    }

    get latestScanStatusBadgeClass() {
        const status = this.latestScan ? this.latestScan.Status__c : '';
        if (status === 'Completed') return 'status-badge status-badge--completed';
        if (status === 'Failed')    return 'status-badge status-badge--failed';
        return 'status-badge status-badge--running';
    }

    get hasScans() {
        return this.scanData.length > 0;
    }

    get nextScheduledScan() {
        const jobs = this.scheduledJobs;
        if (!jobs || !jobs.length) return null;
        const upcoming = jobs
            .filter(j => j.nextFireTime)
            .sort((a, b) => new Date(a.nextFireTime) - new Date(b.nextFireTime));
        if (!upcoming.length) return null;
        const job = upcoming[0];
        const d = new Date(job.nextFireTime);
        return {
            display: d.toLocaleString(undefined, {
                month: 'short', day: 'numeric', year: 'numeric',
                hour: '2-digit', minute: '2-digit'
            }),
            stateClass: job.state === 'WAITING' ? 'dw-next-scan__state dw-next-scan__state--active' :
                        job.state === 'PAUSED'  ? 'dw-next-scan__state dw-next-scan__state--paused' :
                                                  'dw-next-scan__state'
        };
    }

    connectedCallback() {
        getScheduledJobs()
            .then(jobs => { this.scheduledJobs = jobs || []; })
            .catch(() => {});
    }

    get recentScans() {
        return this.scanData.slice(0, RECENT_LIMIT).map(enrichScan);
    }

    // ─── Feature 2: Drift Velocity Trend Chart ────────────────────────────────

    get completedScans() {
        return this.scanData
            .filter(s => s.Status__c === 'Completed')
            .slice(0, 10)
            .reverse();
    }

    get hasTrendData() {
        return this.completedScans.length >= 2;
    }

    get trendSubtitle() {
        return `Last ${this.completedScans.length} completed scans`;
    }

    get trendBars() {
        const scans = this.completedScans;
        if (!scans.length) return [];
        const maxTotal = Math.max(
            1,
            ...scans.map(s => (s.Critical_Violations__c || 0) + (s.Warning_Violations__c || 0))
        );

        const hovKey = this.hoveredKey;
        return scans.map((s, i) => {
            const crit = s.Critical_Violations__c || 0;
            const warn = s.Warning_Violations__c || 0;
            const total = crit + warn;
            const critPct = Math.round((crit / maxTotal) * TREND_CHART_HEIGHT);
            const warnPct = Math.round((warn / maxTotal) * TREND_CHART_HEIGHT);
            const d = s.Started_At__c ? new Date(s.Started_At__c) : null;
            const label = d ? d.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) : `#${i + 1}`;
            const key = s.Id || String(i);
            const isHovered = hovKey === key;
            const groupClass = hovKey == null
                ? 'dw-trend-bar-group'
                : isHovered
                    ? 'dw-trend-bar-group dw-trend-bar-group--active'
                    : 'dw-trend-bar-group dw-trend-bar-group--dimmed';
            return {
                key,
                critStyle: `height:${critPct}px`,
                warnStyle: `height:${warnPct}px`,
                label,
                scanName: s.Name || `#${i + 1}`,
                crit,
                warn,
                total,
                isHovered,
                groupClass
            };
        });
    }

    get trendYLabels() {
        const scans = this.completedScans;
        if (!scans.length) return [];
        const maxTotal = Math.max(
            1,
            ...scans.map(s => (s.Critical_Violations__c || 0) + (s.Warning_Violations__c || 0))
        );
        const mid = Math.round(maxTotal / 2);
        return [String(maxTotal), String(mid), '0'].reverse();
    }

    // ─── Feature 7: User Risk Scores ─────────────────────────────────────────

    get riskScores() {
        const data = this.wiredRiskResult && this.wiredRiskResult.data;
        if (!data) return [];
        return data.slice(0, 10).map(r => ({
            ...r,
            userName:   r.displayName,
            username:   r.loginName,
            userId:     r.userId || null,
            critClass:  r.criticalCount > 0 ? 'risk-num risk-num--critical' : 'risk-num risk-num--zero',
            warnClass:  r.warningCount > 0  ? 'risk-num risk-num--warning'  : 'risk-num risk-num--zero',
            levelClass: r.riskLevel === 'High'   ? 'risk-level risk-level--high'   :
                        r.riskLevel === 'Medium' ? 'risk-level risk-level--medium' :
                                                   'risk-level risk-level--low'
        }));
    }

    get hasRiskScores() {
        return this.riskScores.length > 0;
    }

    // ─── User Risk Score navigation ───────────────────────────────────────────

    handleRiskUserClick(event) {
        event.preventDefault();
        const userId = event.currentTarget.dataset.userId;
        if (!userId) return;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: userId, actionName: 'view' }
        });
    }

    // ─── Drift Velocity hover ─────────────────────────────────────────────────

    handleBarEnter(event) {
        this.hoveredKey = event.currentTarget.dataset.key;
    }

    handleBarLeave() {
        this.hoveredKey = null;
    }

    // ─── Actions ──────────────────────────────────────────────────────────────

    handleRunScan() {
        this.isScanning = true;
        runManualScan()
            .then((runId) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Scan Complete',
                    message: `Scan ${runId} completed successfully.`,
                    variant: 'success'
                }));
                return Promise.all([
                    refreshApex(this.wiredScansResult),
                    refreshApex(this.wiredRiskResult)
                ]);
            })
            .catch((error) => {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Scan Failed',
                    message: error.body ? error.body.message : 'An error occurred.',
                    variant: 'error'
                }));
            })
            .finally(() => {
                this.isScanning = false;
            });
    }

    handleCriticalTileClick() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'Driftwatch_Violations' },
            state: { c__severity: 'Critical' }
        });
    }

    handleWarningTileClick() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'Driftwatch_Violations' },
            state: { c__severity: 'Warning' }
        });
    }

    handleViewAllScans() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'Driftwatch_Scan_History' }
        });
    }

    handleOpenScanRecord(event) {
        const recordId = event.currentTarget.dataset.recordId;
        if (!recordId) return;
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId, actionName: 'view' }
        });
    }
}
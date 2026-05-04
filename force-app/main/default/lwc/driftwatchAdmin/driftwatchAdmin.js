import { LightningElement, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import getAdminSettings from '@salesforce/apex/DriftwatchAdminController.getAdminSettings';
import saveEmailSettings from '@salesforce/apex/DriftwatchAdminController.saveEmailSettings';
import scheduleDailyScan from '@salesforce/apex/DriftwatchAdminController.scheduleDailyScan';
import scheduleWithCron from '@salesforce/apex/DriftwatchAdminController.scheduleWithCron';
import clearScheduledScan from '@salesforce/apex/DriftwatchAdminController.clearScheduledScan';
import saveWebhookSettings from '@salesforce/apex/DriftwatchAdminController.saveWebhookSettings';
import getScheduledJobs from '@salesforce/apex/DriftwatchAdminController.getScheduledJobs';

const DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

function reduceErrors(errors) {
    if (!errors) return 'Unexpected error.';
    if (Array.isArray(errors)) {
        return errors.map((e) => e.message || e.statusText || JSON.stringify(e)).join(', ');
    }
    const body = errors.body && errors.body.message ? errors.body.message : errors.message;
    return body ? String(body) : String(errors);
}

export default class DriftwatchAdmin extends LightningElement {
    loading = true;
    savingEmails = false;
    savingDaily = false;
    savingCron = false;
    clearingCron = false;
    savingWebhooks = false;
    dto;
    notifyEnabled = false;
    emailRecipients = '';
    dailyHourInput = '';
    dailyMinuteInput = '';
    cronOverride = '';

    // Feature 3: Webhook config
    slackWebhookUrl = '';
    jiraApiUrl = '';
    jiraProjectKey = '';
    jiraToken = '';

    // Feature 8: Scheduled jobs list
    scheduledJobs = [];

    _pageRefFired = false;

    connectedCallback() {
        this.reload();
    }

    @wire(CurrentPageReference)
    wiredPageRef() {
        if (!this._pageRefFired) {
            this._pageRefFired = true;
            return;
        }
        this.reload();
    }

    applyDto(data) {
        this.dto = data;
        if (!data) return;
        this.notifyEnabled   = !!data.sendScanSummaryEmail;
        this.emailRecipients = data.notificationEmails || '';
        const h = data.parsedDailyHour;
        const m = data.parsedDailyMinute;
        if (typeof h === 'number' && typeof m === 'number') {
            this.dailyHourInput   = String(h);
            this.dailyMinuteInput = String(m);
        } else if (!this.dailyHourInput && !this.dailyMinuteInput) {
            this.dailyHourInput   = '2';
            this.dailyMinuteInput = '0';
        }
        this.cronOverride    = data.cronExpression || '';
        this.slackWebhookUrl = data.slackWebhookUrl || '';
        this.jiraApiUrl      = data.jiraApiUrl || '';
        this.jiraProjectKey  = data.jiraProjectKey || '';
    }

    async reload() {
        this.loading = true;
        try {
            const [data, jobs] = await Promise.all([
                getAdminSettings(),
                getScheduledJobs()
            ]);
            this.applyDto(data);
            this.scheduledJobs = jobs || [];
        } catch (e) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Could Not Load Admin Settings',
                message: reduceErrors(e),
                variant: 'error'
            }));
        } finally {
            this.loading = false;
        }
    }

    get userTimeZoneLine() {
        return this.dto && this.dto.userTimeZoneLabel
            ? `Daily schedule uses your Salesforce user time zone: ${this.dto.userTimeZoneLabel}.`
            : '';
    }

    get scheduleSummary() {
        if (!this.dto || !this.dto.hasScheduledJob) return 'No Scheduled Scan.';
        let line = `${this.dto.scheduleJobName} Is Active`;
        if (this.dto.scheduleState) line += ` (${this.dto.scheduleState})`;
        return line + '.';
    }

    // ─── Feature 8: Scheduled Scan Calendar ──────────────────────────────────

    get hasScheduledJobs() {
        return this.scheduledJobs && this.scheduledJobs.length > 0;
    }

    get calendarWeeks() {
        // Build a 5-week calendar showing which days have upcoming scheduled fires
        const today = new Date();
        today.setHours(0, 0, 0, 0);
        const startOfWeek = new Date(today);
        startOfWeek.setDate(today.getDate() - today.getDay());

        // Collect next fire dates from scheduled jobs
        const fireDates = new Set();
        for (const job of this.scheduledJobs) {
            if (job.nextFireTime) {
                const d = new Date(job.nextFireTime);
                fireDates.add(`${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`);
            }
        }

        const weeks = [];
        for (let w = 0; w < 5; w++) {
            const days = [];
            for (let d = 0; d < 7; d++) {
                const date = new Date(startOfWeek);
                date.setDate(startOfWeek.getDate() + w * 7 + d);
                const key = `${date.getFullYear()}-${date.getMonth()}-${date.getDate()}`;
                const isToday   = date.getTime() === today.getTime();
                const hasFire   = fireDates.has(key);
                const isPast    = date < today;
                days.push({
                    key,
                    label: String(date.getDate()),
                    dayName: DAYS[d],
                    isToday,
                    hasFire,
                    isPast,
                    cellClass: [
                        'cal-day',
                        isToday  ? 'cal-day--today'   : '',
                        hasFire  ? 'cal-day--fire'    : '',
                        isPast   ? 'cal-day--past'    : ''
                    ].filter(Boolean).join(' ')
                });
            }
            weeks.push({ key: `week-${w}`, days });
        }
        return weeks;
    }

    get calendarDayHeaders() {
        return DAYS.map(d => ({ key: d, label: d }));
    }

    get enrichedScheduledJobs() {
        return (this.scheduledJobs || []).map(j => {
            const next = j.nextFireTime ? new Date(j.nextFireTime) : null;
            return {
                ...j,
                nextFireDisplay: next ? next.toLocaleString(undefined, {
                    month: 'short', day: 'numeric', year: 'numeric',
                    hour: '2-digit', minute: '2-digit'
                }) : 'Unknown',
                stateClass: j.state === 'WAITING' ? 'job-state job-state--active' :
                            j.state === 'PAUSED'  ? 'job-state job-state--paused' :
                                                    'job-state'
            };
        });
    }

    // ─── Handlers ─────────────────────────────────────────────────────────────

    handleNotifyToggle(event)    { this.notifyEnabled   = event.target.checked; }
    handleRecipientsChange(event){ this.emailRecipients  = event.target.value; }
    handleDailyHour(event)       { this.dailyHourInput   = event.target.value; }
    handleDailyMinute(event)     { this.dailyMinuteInput = event.target.value; }
    handleCronChange(event)      { this.cronOverride     = event.target.value; }

    // Feature 3: Webhook handlers
    handleSlackUrlChange(event)   { this.slackWebhookUrl = event.target.value; }
    handleJiraUrlChange(event)    { this.jiraApiUrl      = event.target.value; }
    handleJiraKeyChange(event)    { this.jiraProjectKey  = event.target.value; }
    handleJiraTokenChange(event)  { this.jiraToken       = event.target.value; }

    toast(title, msg, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message: msg, variant }));
    }

    async handleSaveEmails() {
        this.savingEmails = true;
        try {
            await saveEmailSettings({
                sendScanSummaryEmail: this.notifyEnabled,
                notificationEmails: this.emailRecipients
            });
            await this.reload();
            this.toast('Saved', 'Email Notification Preferences Updated.', 'success');
        } catch (e) {
            this.toast('Save Failed', reduceErrors(e), 'error');
        } finally {
            this.savingEmails = false;
        }
    }

    async handleApplyDailySchedule() {
        const h = parseInt(this.dailyHourInput, 10);
        const m = parseInt(this.dailyMinuteInput, 10);
        if (Number.isNaN(h) || Number.isNaN(m)) {
            this.toast('Invalid Time', 'Enter Numeric Hour And Minute Values.', 'error');
            return;
        }
        this.savingDaily = true;
        try {
            const dto = await scheduleDailyScan({ hourOfDay: h, minuteOfHour: m });
            this.applyDto(dto);
            await this.reloadJobs();
            this.toast('Scheduled', `Daily Cron: ${dto.cronExpression}`, 'success');
        } catch (e) {
            this.toast('Schedule Failed', reduceErrors(e), 'error');
        } finally {
            this.savingDaily = false;
        }
    }

    async handleApplyCron() {
        if (!String(this.cronOverride || '').trim()) {
            this.toast('Cron Required', 'Enter A Salesforce Schedulable Cron Expression.', 'error');
            return;
        }
        this.savingCron = true;
        try {
            const dto = await scheduleWithCron({ cronExpression: String(this.cronOverride).trim() });
            this.applyDto(dto);
            await this.reloadJobs();
            this.toast('Scheduled', 'Custom Cron Saved.', 'success');
        } catch (e) {
            this.toast('Schedule Failed', reduceErrors(e), 'error');
        } finally {
            this.savingCron = false;
        }
    }

    async handleClearSchedule() {
        this.clearingCron = true;
        try {
            const dto = await clearScheduledScan();
            this.applyDto(dto);
            await this.reloadJobs();
            this.toast('Cleared', 'Scheduled Scan Removed.', 'success');
        } catch (e) {
            this.toast('Error', reduceErrors(e), 'error');
        } finally {
            this.clearingCron = false;
        }
    }

    // Feature 3: Save webhook settings
    async handleSaveWebhooks() {
        this.savingWebhooks = true;
        try {
            await saveWebhookSettings({
                slackWebhookUrl: this.slackWebhookUrl,
                jiraApiUrl:      this.jiraApiUrl,
                jiraProjectKey:  this.jiraProjectKey,
                jiraToken:       this.jiraToken
            });
            this.toast('Saved', 'Webhook settings updated.', 'success');
        } catch (e) {
            this.toast('Save Failed', reduceErrors(e), 'error');
        } finally {
            this.savingWebhooks = false;
        }
    }

    async reloadJobs() {
        try {
            this.scheduledJobs = await getScheduledJobs() || [];
        } catch (e) { /* non-critical */ }
    }
}
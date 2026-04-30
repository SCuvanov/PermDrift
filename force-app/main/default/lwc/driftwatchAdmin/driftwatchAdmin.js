import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

import getAdminSettings from '@salesforce/apex/DriftwatchAdminController.getAdminSettings';
import saveEmailSettings from '@salesforce/apex/DriftwatchAdminController.saveEmailSettings';
import scheduleDailyScan from '@salesforce/apex/DriftwatchAdminController.scheduleDailyScan';
import scheduleWithCron from '@salesforce/apex/DriftwatchAdminController.scheduleWithCron';
import clearScheduledScan from '@salesforce/apex/DriftwatchAdminController.clearScheduledScan';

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
    dto;
    notifyEnabled = false;
    emailRecipients = '';
    dailyHourInput = '';
    dailyMinuteInput = '';
    cronOverride = '';

    connectedCallback() {
        this.reload();
    }

    applyDto(data) {
        this.dto = data;
        if (!data) {
            return;
        }
        this.notifyEnabled = !!data.sendScanSummaryEmail;
        this.emailRecipients = data.notificationEmails || '';
        const h = data.parsedDailyHour;
        const m = data.parsedDailyMinute;
        if (typeof h === 'number' && typeof m === 'number') {
            this.dailyHourInput = String(h);
            this.dailyMinuteInput = String(m);
        } else if (!this.dailyHourInput && !this.dailyMinuteInput) {
            this.dailyHourInput = '2';
            this.dailyMinuteInput = '0';
        }
        this.cronOverride = data.cronExpression || '';
    }

    async reload() {
        this.loading = true;
        try {
            const data = await getAdminSettings();
            this.applyDto(data);
        } catch (e) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Could Not Load Admin Settings',
                    message: reduceErrors(e),
                    variant: 'error'
                })
            );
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
        if (!this.dto || !this.dto.hasScheduledJob) {
            return 'No Scheduled Scan.';
        }
        let line = `${this.dto.scheduleJobName} Is Active`;
        if (this.dto.scheduleState) {
            line += ` (${this.dto.scheduleState})`;
        }
        return line + '.';
    }

    handleNotifyToggle(event) {
        this.notifyEnabled = event.target.checked;
    }

    handleRecipientsChange(event) {
        this.emailRecipients = event.target.value;
    }

    handleDailyHour(event) {
        this.dailyHourInput = event.target.value;
    }

    handleDailyMinute(event) {
        this.dailyMinuteInput = event.target.value;
    }

    handleCronChange(event) {
        this.cronOverride = event.target.value;
    }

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
        let h = parseInt(this.dailyHourInput, 10);
        let m = parseInt(this.dailyMinuteInput, 10);
        if (Number.isNaN(h) || Number.isNaN(m)) {
            this.toast('Invalid Time', 'Enter Numeric Hour And Minute Values.', 'error');
            return;
        }

        this.savingDaily = true;
        try {
            const dto = await scheduleDailyScan({ hourOfDay: h, minuteOfHour: m });
            this.applyDto(dto);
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
            this.toast('Cleared', 'Scheduled Scan Removed.', 'success');
        } catch (e) {
            this.toast('Error', reduceErrors(e), 'error');
        } finally {
            this.clearingCron = false;
        }
    }
}

# Project Status

## Current State (as of 2026-05-19)

- Application recently renamed from **Driftwatch** to **PermDrift** — all metadata, class names, and permission sets updated.
- Webhook functionality (Slack/Jira) was removed; those fields no longer exist on `PermDrift_Settings__c`.
- `Account` test object and `Test_Checkbox__c` field removed from the repo.
- Remediation is async (Queueable) to avoid mixed DML — do not revert this.

## Active / In-Progress Work

- `PermDriftLWCController.cls` — modified (unstaged)
- `PermDriftScanNotification.cls` — modified (unstaged)
- `PermDrift_Settings__c/fields/Send_Scan_Summary_Email__c.field-meta.xml` — modified (unstaged)
- `README.md` — modified (unstaged)

## Known Decisions

- No webhook integration — removed intentionally.
- Email notifications gated by `Send_Scan_Summary_Email__c` setting field.

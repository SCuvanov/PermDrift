# PermDrift — Claude Code Guide

## Project Overview

**PermDrift** is a Salesforce managed-package-style application that monitors permission drift and compliance violations inside a Salesforce org. It is built with Salesforce DX (SFDX) metadata format and deployed via `sf` CLI v2.

## Key Technology

| Layer | Stack |
|---|---|
| Backend | Apex classes (`force-app/main/default/classes/`) |
| Frontend | Lightning Web Components (`force-app/main/default/lwc/`) |
| Data model | Custom objects (`PermDrift_*__c`) |
| Config | Custom settings (`PermDrift_Settings__c`) |
| Tests | Apex test classes (`*Test.cls`) |
| CI deploy | `sf project deploy start` |

## Custom Objects

| Object | Purpose |
|---|---|
| `PermDrift_Baseline__c` | Approved permission snapshots |
| `PermDrift_Compliance_Rule__c` | Rules that define what is/isn't allowed |
| `PermDrift_Compliance_Scan__c` | Records of each scan run |
| `PermDrift_Compliance_Violation__c` | Individual violations detected |
| `PermDrift_Settings__c` | Org-wide configuration (custom setting) |

## Core Apex Classes

| Class | Role |
|---|---|
| `PermDriftLWCController` | LWC-facing controller (AuraEnabled methods) |
| `PermDriftAdminController` | Admin UI controller |
| `PermDriftAPIController` | REST API surface |
| `PermDriftRuleEngine` | Orchestrates compliance scan |
| `PermDriftRuleEvaluator` | Evaluates individual rules |
| `PermDriftRemediationService` | Async remediation (Queueable) to avoid mixed DML |
| `PermDriftBaselineService` | Snapshot/baseline management |
| `PermDriftImpactSimulator` | What-if impact analysis |
| `PermDriftScanNotification` | Email notification on scan results |
| `PermDriftScheduler` / `PermDriftSchedulingService` | Scheduled scan jobs |
| `PermDriftSnoozeExpirer` | Expires snoozed violations |

## LWC Components

- `permdriftDashboard` — main compliance dashboard
- `permdriftViolationList` — violation table with remediation actions
- `permdriftScanHistory` — scan history view
- `permdriftRuleManager` — rule CRUD UI
- `permdriftBaselineManager` — baseline snapshot UI
- `permdriftPermissionExplorer` — browse permission assignments
- `permdriftImpactSimulator` — what-if simulator UI
- `permdriftAdmin` — admin settings page
- `permdriftPageHeader` — shared page header

## Common Commands

```bash
# Deploy to default org
sf project deploy start --source-dir force-app

# Run all Apex tests
sf apex run test --test-level RunLocalTests --result-format human

# Open org
sf org open

# Check org info
sf org display
```

## Conventions

- All Apex classes are prefixed `PermDrift`.
- All LWC components are prefixed `permdrift` (camelCase).
- All custom objects and fields use `PermDrift_` namespace with `__c` suffix.
- Remediation runs as a Queueable (async) to avoid mixed DML errors.
- Permission set for admins: `PermDrift_Admin`.

## Context & Memory

Project-specific context notes live in `.claude/context/`. Read those files when picking up work mid-session or returning after a break.

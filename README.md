# Driftwatch

A Salesforce AppExchange permission compliance monitor. Driftwatch continuously audits your org's permission configuration against a configurable ruleset stored in Custom Metadata, detects drift from policy, surfaces violations into custom objects, and lets admins review, acknowledge, and report on compliance posture — all within Lightning Experience.

---

## Architecture Overview

```
┌──────────────────────────────────────────────────────────────┐
│                    Lightning App: Driftwatch                  │
│  ┌────────────┐  ┌────────────┐  ┌───────────┐  ┌────────┐  │
│  │ Dashboard  │  │ Violations │  │  History  │  │ Rules  │  │
│  └──────┬─────┘  └─────┬──────┘  └─────┬─────┘  └───┬────┘  │
│         │              │               │             │        │
│    LWC Components (driftwatchDashboard composes children)     │
└──────────────────────────────────────────────────────────────┘
         │
         ▼
┌────────────────────────────┐
│   DriftwatchLWCController  │  @AuraEnabled methods
└────────────┬───────────────┘
             │
     ┌───────┴────────┐
     ▼                ▼
┌─────────────┐  ┌──────────────────┐
│ Driftwatch  │  │ Compliance_       │
│ RuleEngine  │  │ Violation__c      │
│             │  │ Scan_Run__c       │
│  runScan()  │  └──────────────────┘
└──────┬──────┘
       │ evaluates each rule
       ▼
┌──────────────────────┐
│ DriftwatchRule       │
│ Evaluator            │
│                      │
│ • Field permissions  │
│ • Object permissions │
│ • System permissions │
│ • Threshold checks   │
└──────────────────────┘
       ▲
       │ rules loaded from
┌──────┴──────────────┐
│ Compliance_Rule__mdt│  Custom Metadata Type
│ (20 seed records)   │
└─────────────────────┘

Scheduled:  DriftwatchScheduler  →  runs daily at 2am
REST API:   DriftwatchAPIController  →  /services/apexrest/driftwatch/*
```

### Data Model

| Object | Purpose |
|--------|---------|
| `Compliance_Rule__mdt` | Custom Metadata — one record per compliance rule |
| `Compliance_Violation__c` | One record per violation detected in a scan run |
| `Scan_Run__c` | One record per full scan execution |
| `Account.Annual_Revenue__c` | Custom currency field used in a demonstration Internal rule |

### Rule Types

Rules are evaluated based on which fields are populated on `Compliance_Rule__mdt`:

| Type | Trigger condition | Queries |
|------|------------------|---------|
| Field permission | `Field_API_Name__c` is set | `FieldPermissions` |
| Object permission | `Object_API_Name__c` set, no field | `ObjectPermissions` |
| System permission | Neither object nor field set | `PermissionSet` |
| Threshold | `Forbidden_Permission__c` starts with `MAX_PERMISSION_SETS:N` | `PermissionSetAssignment` |

---

## Scratch Org Setup

### Prerequisites

- [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf` v2)
- Dev Hub org enabled
- Node.js 18+ (for lint/test tooling)

### 1. Authenticate to your Dev Hub

```bash
sf org login web --set-default-dev-hub --alias DevHub
```

### 2. Create a scratch org

```bash
sf org create scratch \
  --definition-file config/project-scratch-def.json \
  --alias driftwatch-dev \
  --set-default \
  --duration-days 30
```

### 3. Deploy all metadata

```bash
sf project deploy start --source-dir force-app --wait 15
```

### 4. Assign permission sets

```bash
# Assign the admin permission set to yourself
sf org assign permset --name Driftwatch_Admin

# Or the user permission set for read-only access
# sf org assign permset --name Driftwatch_User
```

### 5. Open the org

```bash
sf org open --path /lightning/n/Driftwatch_Dashboard
```

### 6. Activate the daily scheduled scan (run in Developer Console → Execute Anonymous)

```apex
DriftwatchScheduler.scheduleDailyAt2am();
```

Or schedule via Setup → Scheduled Jobs → Schedule Apex.

---

## Running Apex Tests

```bash
# Run all Driftwatch tests
sf apex run test \
  --class-names DriftwatchRuleEngineTest \
  --class-names DriftwatchRuleEvaluatorTest \
  --class-names DriftwatchSchedulerTest \
  --class-names DriftwatchAPIControllerTest \
  --class-names DriftwatchLWCControllerTest \
  --test-level RunSpecifiedTests \
  --result-format human \
  --wait 10

# Or run all local tests with coverage report
sf apex run test --test-level RunLocalTests --wait 10 --code-coverage
```

---

## REST API Usage

### Trigger a Manual Scan

```bash
# Get credentials
ACCESS_TOKEN=$(sf org display --json | jq -r '.result.accessToken')
INSTANCE_URL=$(sf org display --json | jq -r '.result.instanceUrl')

# POST to trigger scan
curl -s -X POST \
  "$INSTANCE_URL/services/apexrest/driftwatch/scan" \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -H "Content-Type: application/json"

# Response: {"scanRunId":"a1b2c3d4..."}
```

### Get Open Violations

```bash
# All open violations
curl -s "$INSTANCE_URL/services/apexrest/driftwatch/violations" \
  -H "Authorization: Bearer $ACCESS_TOKEN"

# Filter by severity
curl -s "$INSTANCE_URL/services/apexrest/driftwatch/violations?severity=Critical" \
  -H "Authorization: Bearer $ACCESS_TOKEN"

# Filter by framework
curl -s "$INSTANCE_URL/services/apexrest/driftwatch/violations?framework=SOC2" \
  -H "Authorization: Bearer $ACCESS_TOKEN"

# Combined filter
curl -s "$INSTANCE_URL/services/apexrest/driftwatch/violations?severity=Critical&framework=HIPAA" \
  -H "Authorization: Bearer $ACCESS_TOKEN"
```

---

## Seeded Compliance Rules (20)

### SOC2 (5 rules)
| Rule | Object | Permission | Severity |
|------|--------|-----------|---------|
| SOC2_Opp_ModifyAllRecords | Opportunity | ModifyAllRecords | Critical |
| SOC2_Opp_ViewAllRecords | Opportunity | ViewAllRecords | Warning |
| SOC2_Acc_ModifyAllRecords | Account | ModifyAllRecords | Critical |
| SOC2_Acc_ViewAllRecords | Account | ViewAllRecords | Warning |
| SOC2_Case_ModifyAllRecords | Case | ModifyAllRecords | Critical |

### Salesforce Baseline (8 rules)
| Rule | Permission | Severity |
|------|-----------|---------|
| BASE_DataExport | DataExport | Critical |
| BASE_ViewAllData | ViewAllData | Critical |
| BASE_ModifyAllData | ModifyAllData | Critical |
| BASE_ManageUsers | ManageUsers | Critical |
| BASE_AuthorApex | AuthorApex | Warning |
| BASE_ManageSandboxes | ManageSandboxes | Warning |
| BASE_GuestCreate_Contact | Contact — Create | Critical |
| BASE_GuestEdit_Contact | Contact — Edit | Critical |

### Internal (5 rules)
| Rule | Type | Permission | Severity |
|------|------|-----------|---------|
| INT_AnnualRevenue_Read | Field | Account.Annual_Revenue__c Read | Warning |
| INT_AnnualRevenue_Edit | Field | Account.Annual_Revenue__c Edit | Critical |
| INT_MaxPermSets | Threshold | MAX_PERMISSION_SETS:5 | Warning |
| INT_ViewSetup | System | ViewSetup | Warning |
| INT_CustomizeApp | System | CustomizeApplication | Warning |

### HIPAA (2 rules)
| Rule | Permission | Severity |
|------|-----------|---------|
| HIPAA_ManageEncryptionKeys | ManageEncryptionKeys | Critical |
| HIPAA_ViewEncryptedData | ViewEncryptedData | Critical |

---

## Adding a Custom Rule

1. In Salesforce Setup, navigate to **Custom Metadata Types** → **Compliance Rule** → **Manage Records** → **New**.

2. Fill in the fields:

   | Field | Description |
   |-------|-------------|
   | Label | Human-readable rule name |
   | Forbidden Permission | The permission to flag (e.g. `ModifyAllRecords`, `ManageUsers`, `MAX_PERMISSION_SETS:3`) |
   | Object API Name | Object the rule applies to (leave blank for system/threshold rules) |
   | Field API Name | Field the rule applies to (leave blank for non-field rules) |
   | Allowed Permission Sets | Comma-separated DeveloperNames of exempt permission sets |
   | Severity | `Critical` or `Warning` |
   | Framework | `SOC2`, `HIPAA`, `Internal`, or `Salesforce Baseline` |
   | Rule Description | Explanation for the compliance team |
   | Is Active | Uncheck to disable without deleting |

3. Save, then run a scan from the Dashboard. The new rule will be evaluated immediately.

**Rule type reference:**

```
Field_API_Name__c populated          → Field-level permission check
Object_API_Name__c populated only    → Object-level permission check
Neither object nor field populated   → System permission check
Forbidden_Permission__c = MAX_PERMISSION_SETS:N → User threshold check
```

---

## Permission Sets

| Permission Set | Purpose |
|---------------|---------|
| `Driftwatch_User` | Read-only access to violations and scan history; tab visibility |
| `Driftwatch_Admin` | Full access to all Driftwatch records; can trigger scans and call REST API |

---

## Project Structure

```
force-app/main/default/
├── applications/           Driftwatch Lightning App
├── classes/                Apex classes (5 production + utility + 5 tests)
├── customMetadata/         20 seed Compliance_Rule__mdt records
├── flexipages/             4 Lightning App pages
├── layouts/                Record layouts for Violation and Scan Run
├── lwc/
│   ├── driftwatchDashboard/      Main shell: summary tiles + tabbed sub-views
│   ├── driftwatchViolationList/  Filterable violations table with acknowledge modal
│   ├── driftwatchScanHistory/    Scan run timeline; click row to filter violations
│   └── driftwatchRuleManager/    Read-only rule browser grouped by framework
├── objects/
│   ├── Compliance_Rule__mdt/     Custom Metadata Type + 8 fields
│   ├── Compliance_Violation__c/  Custom Object + 11 fields
│   ├── Scan_Run__c/              Custom Object + 8 fields
│   └── Account/fields/           Annual_Revenue__c custom currency field
├── permissionsets/         Driftwatch_User, Driftwatch_Admin
├── staticresources/        SVG tab icon (shield + eye motif)
└── tabs/                   4 custom Lightning tabs
```

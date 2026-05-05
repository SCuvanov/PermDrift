# PermDrift - Salesforce Permission Compliance Monitor

![Salesforce](https://img.shields.io/badge/Salesforce-00A1E0?style=flat&logo=salesforce&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-blue.svg)
![Apex](https://img.shields.io/badge/Apex-95%25-success)
![LWC](https://img.shields.io/badge/LWC-Lightning%20Web%20Components-orange)

**PermDrift** is a comprehensive Salesforce application designed to monitor, detect, and manage permission drift and compliance violations within your Salesforce org. It provides real-time visibility into permission assignments, ensuring your org stays compliant with security policies and regulatory requirements.

---

## 📋 Table of Contents

- [Overview](#overview)
- [Key Features](#key-features)
- [Architecture](#architecture)
- [Installation](#installation)
- [Configuration](#configuration)
- [Usage](#usage)
- [Custom Objects](#custom-objects)
- [Permission Sets](#permission-sets)
- [Scheduled Scans](#scheduled-scans)
- [API](#api)
- [Development](#development)
- [Testing](#testing)
- [Contributing](#contributing)
- [License](#license)

---

## 🎯 Overview

Permission drift occurs when user permissions deviate from approved configurations, creating security vulnerabilities and compliance risks. PermDrift continuously monitors your Salesforce org for:

- **Unauthorized permission assignments** to users, profiles, or permission sets
- **Field-level security violations** on sensitive objects
- **Object-level permission drift** that violates compliance frameworks
- **Role hierarchy violations** and permission set group assignments

### What Problems Does PermDrift Solve?

1. **Compliance Auditing**: Automatically detect violations of SOX, HIPAA, PCI-DSS, and other frameworks
2. **Security Monitoring**: Identify when forbidden permissions are granted to unauthorized users
3. **Permission Governance**: Enforce centralized permission policies across your org
4. **Audit Trail**: Maintain detailed records of all detected violations and resolutions
5. **Proactive Alerting**: Email notifications when critical violations are detected

---

## ✨ Key Features

### 🔍 Real-Time Permission Scanning
- Scan all profiles, permission sets, and permission set groups
- Analyze user permissions at the object and field level
- Detect forbidden permission combinations

### 📊 Comprehensive Dashboard
- Visual overview of compliance status
- Violation trends and metrics
- Quick access to critical violations

### 🔔 Automated Alerting
- Email notifications for new violations
- Configurable scan schedules (hourly, daily, weekly)
- Summary reports sent to designated administrators

### 📝 Flexible Rule Engine
- Define custom compliance rules
- Support for multiple frameworks (SOX, HIPAA, PCI-DSS, GDPR, Custom)
- Whitelist/blacklist capabilities for users, profiles, roles, and permission sets

### 📸 Baseline Management
- Create compliance baselines by snapshotting current violation states
- Compare current violations against historical baselines
- Track new violations and resolved issues over time
- Support for multiple baselines with active baseline designation

### 🎯 Impact Simulation
- Preview compliance violations before assigning permission sets
- Simulate "what-if" scenarios for permission changes
- Identify potential rule violations without making actual changes
- Analyze impact on specific users before deployment

### 🔧 Automated Remediation
- Auto-remediate violations by revoking permission set assignments
- Configurable auto-remediation on a per-rule basis
- Detailed remediation logs with success/failure tracking
- Manual override options for sensitive permissions

### 🎨 Modern User Interface
- Lightning Web Components (LWC) based UI
- Responsive design for desktop and mobile
- Role-based access control with Admin and User permission sets
- Dedicated components for baselines, impact analysis, and remediation

### 🔧 API Integration
- REST API endpoints for external integrations
- Programmatic access to scan results
- Webhook support for CI/CD pipelines

---

## 🏗️ Architecture

### Component Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                     PermDrift Application                    │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐     │
│  │   Dashboard  │  │ Rule Manager │  │  Violations  │     │
│  │     (LWC)    │  │    (LWC)     │  │    (LWC)     │     │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘     │
│         │                  │                  │              │
│         └──────────────────┴──────────────────┘              │
│                            │                                 │
│                    ┌───────▼────────┐                       │
│                    │  LWC Controller │                       │
│                    │     (Apex)      │                       │
│                    └───────┬────────┘                       │
│                            │                                 │
│         ┌──────────────────┼──────────────────┐            │
│         │                  │                  │              │
│  ┌──────▼───────┐  ┌──────▼──────┐  ┌───────▼──────┐     │
│  │ Rule Engine  │  │  Scheduler  │  │ API Controller│     │
│  │    (Apex)    │  │   (Apex)    │  │    (Apex)     │     │
│  └──────┬───────┘  └──────┬──────┘  └───────────────┘     │
│         │                  │                                 │
│         │         ┌────────▼────────┐                       │
│         │         │ Rule Evaluator  │                       │
│         │         │     (Apex)      │                       │
│         │         └────────┬────────┘                       │
│         │                  │                                 │
│         └──────────────────┴──────────────────┐            │
│                            │                   │             │
│                    ┌───────▼────────┐         │            │
│                    │  Notification  │         │            │
│                    │     Service    │         │            │
│                    └────────────────┘         │            │
│                                                │             │
│  ┌─────────────────────────────────────────────────────┐  │
│  │              Custom Objects & Data Model            │  │
│  │  • Compliance Rules    • Violations                 │  │
│  │  • Compliance Scans    • Settings                   │  │
│  └─────────────────────────────────────────────────────┘  │
│                                                               │
└───────────────────────────────────────────────────────────────┘
```

### Core Components

#### 1. **Rule Engine** (`PermDriftRuleEngine.cls`)
- Orchestrates compliance scans
- Evaluates all active rules against current permissions
- Creates violation records for detected issues
- Supports batch processing for large orgs

#### 2. **Rule Evaluator** (`PermDriftRuleEvaluator.cls`)
- Analyzes user permissions against defined rules
- Queries Salesforce metadata (PermissionSet, ObjectPermissions, FieldPermissions)
- Identifies forbidden permission combinations
- Applies whitelist/blacklist filters

#### 3. **Scheduler** (`PermDriftScheduler.cls`)
- Manages automated scan schedules
- Supports cron-based scheduling
- Handles job cancellation and rescheduling

#### 4. **Notification Service** (`PermDriftScanNotification.cls`)
- Sends email notifications for violations
- Generates scan summary reports
- Supports configurable recipient lists

#### 5. **Baseline Service** (`PermDriftBaselineService.cls`)
- Captures snapshots of current violation states
- Compares current state against historical baselines
- Identifies new violations and resolved issues
- Supports multiple baseline management

#### 6. **Impact Simulator** (`PermDriftImpactSimulator.cls`)
- Simulates permission set assignments before execution
- Evaluates compliance rules against proposed changes
- Provides detailed impact analysis per rule
- Supports what-if analysis for security planning

#### 7. **Remediation Service** (`PermDriftRemediationService.cls`)
- Automatically revokes violating permission set assignments
- Processes auto-remediation for rules with flag enabled
- Maintains detailed remediation logs
- Handles batch remediation for multiple users

#### 8. **Lightning Web Components**
- **Dashboard** (`permdriftDashboard`): High-level compliance overview
- **Rule Manager** (`permdriftRuleManager`): Create and manage compliance rules
- **Violation List** (`permdriftViolationList`): View and resolve violations
- **Permission Explorer** (`permdriftPermissionExplorer`): Deep dive into permission structures
- **Baseline Manager** (`permdriftBaselineManager`): Manage compliance baselines
- **Impact Simulator** (`permdriftImpactSimulator`): Test permission changes before deployment
- **Admin Panel** (`permdriftAdmin`): Central administration interface
- **Page Header** (`permdriftPageHeader`): Consistent navigation component
- **Scan History** (`permdriftScanHistory`): View historical scan results

---

## 📦 Installation

### Prerequisites

- Salesforce Developer Edition, Enterprise, or Unlimited Edition
- Salesforce CLI (sf cli) installed
- Git installed

### Steps

1. **Clone the Repository**
   ```bash
   git clone https://github.com/yourusername/PermDrift.git
   cd PermDrift
   ```

2. **Authenticate to Your Org**
   ```bash
   sf org login web --set-default --alias my-org
   ```

3. **Deploy the Metadata**
   ```bash
   sf project deploy start --target-org my-org
   ```

4. **Assign Permission Sets**
   ```bash
   # Assign Admin permission set
   sf org assign permset --name PermDrift_Admin --target-org my-org
   
   # Or User permission set for read-only access
   sf org assign permset --name PermDrift_User --target-org my-org
   ```

5. **Import Sample Data (Optional)**
   ```bash
   sf data import tree --plan data/sample-data-plan.json --target-org my-org
   ```

### Scratch Org Installation

For development and testing:

```bash
# Create scratch org
sf org create scratch --definition-file config/project-scratch-def.json --alias PermDrift-scratch --set-default

# Push source
sf project deploy start

# Assign permission set
sf org assign permset --name PermDrift_Admin

# Open org
sf org open
```

---

## ⚙️ Configuration

### Initial Setup

1. **Navigate to the PermDrift Admin Tab**
   - Click on **App Launcher** → **PermDrift** → **Admin**

2. **Configure Settings**
   - **Notification Emails**: Comma-separated list of admin emails
   - **Schedule**: Set scan frequency (e.g., `0 0 * * * ?` for hourly scans)
   - **Email Notifications**: Enable/disable scan summary emails

3. **Create Compliance Rules**
   - Navigate to **Rule Manager** tab
   - Click **New Rule**
   - Configure:
     - **Rule Display Name**: Descriptive name
     - **Rule Code**: Unique identifier (e.g., `SOX_001`)
     - **Framework**: SOX, HIPAA, PCI-DSS, GDPR, or Custom
     - **Severity**: Critical or Warning
     - **Object/Field**: Target API names
     - **Forbidden Permission**: CREATE, READ, EDIT, DELETE, VIEW_ALL, MODIFY_ALL
     - **Whitelist/Blacklist**: Define allowed/forbidden entities

### Example: SOX Compliance Rule

```
Rule Display Name: SOX - No Delete on Financial Records
Rule Code: SOX_001
Framework: SOX
Severity: Critical
Object API Name: Financial_Record__c
Forbidden Permission: DELETE
Blocked Permission Sets: Sales_User, Marketing_User
Allowed Permission Sets: Finance_Admin
```

---

## 🚀 Usage

### Running a Manual Scan

1. Navigate to **PermDrift Admin** tab
2. Click **Run Scan Now**
3. Monitor scan progress
4. View results in **Violations** tab

### Creating a Baseline

1. Go to **Admin** tab
2. Navigate to **Baseline Manager** section
3. Click **Create Baseline**
4. Provide a name and description
5. The baseline captures all current open violations
6. Compare future scans against this baseline to track drift

### Simulating Permission Changes

1. Navigate to **Permission Explorer** tab
2. Select **Impact Simulator** section
3. Enter:
   - **Permission Set Name**: The permission set you want to test
   - **Username**: The user who would receive the assignment
4. Click **Simulate**
5. Review which rules would be violated before making actual changes

### Enabling Auto-Remediation

1. Go to **Rule Manager** tab
2. Edit an existing rule or create a new one
3. Check the **Auto Remediate** checkbox
4. Save the rule
5. Future violations of this rule will be automatically remediated by revoking the offending permission set assignments

### Viewing Violations

1. Go to **Violations** tab
2. Filter by:
   - **Status**: Open, Acknowledged, Resolved, False Positive
   - **Severity**: Critical, Warning
   - **Framework**: SOX, HIPAA, etc.
3. Click on a violation to see details:
   - Offending user/permission set
   - Impacted users
   - Technical cause
   - Resolution notes

### Resolving Violations

1. Open the violation record
2. Review the **Impacted Users** and **Technical Cause**
3. Take corrective action in Salesforce:
   - Remove unauthorized permission
   - Update permission set assignments
   - Adjust user role
4. Update violation **Status** to **Resolved**
5. Add **Resolution Notes** documenting the fix

### Scheduling Automated Scans

1. Go to **PermDrift Admin** tab
2. Enter a cron expression in **Schedule** field:
   - Every hour: `0 0 * * * ?`
   - Daily at 2 AM: `0 0 2 * * ?`
   - Weekly on Monday at 9 AM: `0 0 9 ? * MON`
3. Click **Save Schedule**
4. Verify job is created in **Setup** → **Scheduled Jobs**

---

## 📊 Custom Objects

### PermDrift_Compliance_Rule__c

Defines compliance rules to evaluate.

| Field | Type | Description |
|-------|------|-------------|
| Rule_Display_Name__c | Text(255) | Human-readable rule name |
| Rule_Code__c | Text(50) | Unique identifier |
| Framework__c | Picklist | Compliance framework (SOX, HIPAA, etc.) |
| Severity__c | Picklist | Critical or Warning |
| Object_API_Name__c | Text(255) | Target Salesforce object |
| Field_API_Name__c | Text(255) | Target field (optional) |
| Forbidden_Permission__c | Picklist | CREATE, READ, EDIT, DELETE, etc. |
| Allowed_Users__c | Long Text | Comma-separated User IDs |
| Allowed_Roles__c | Long Text | Comma-separated Role names |
| Allowed_Profiles__c | Long Text | Comma-separated Profile names |
| Allowed_Permission_Sets__c | Long Text | Comma-separated PermissionSet names |
| Blocked_Users__c | Long Text | Comma-separated User IDs |
| Blocked_Roles__c | Long Text | Comma-separated Role names |
| Blocked_Profiles__c | Long Text | Comma-separated Profile names |
| Blocked_Permission_Sets__c | Long Text | Comma-separated PermissionSet names |
| Is_Active__c | Checkbox | Enable/disable rule |
| Auto_Remediate__c | Checkbox | Enable automatic remediation for violations |

### PermDrift_Compliance_Scan__c

Records of executed compliance scans.

| Field | Type | Description |
|-------|------|-------------|
| Run_Id__c | Text(50) | Unique scan identifier |
| Status__c | Picklist | In Progress, Completed, Failed |
| Started_At__c | DateTime | Scan start time |
| Completed_At__c | DateTime | Scan end time |
| Triggered_By__c | Text(255) | User who initiated scan |
| Total_Rules_Evaluated__c | Number | Rules checked |
| Critical_Violations__c | Number | Critical issues found |
| Warning_Violations__c | Number | Warning issues found |

### PermDrift_Compliance_Violation__c

Detected permission violations.

| Field | Type | Description |
|-------|------|-------------|
| Compliance_Rule__c | Lookup | Related rule |
| Compliance_Scan__c | Lookup | Related scan |
| Status__c | Picklist | Open, Acknowledged, Resolved, False Positive |
| Severity__c | Picklist | Critical, Warning |
| Offending_Principal__c | Text(255) | Permission set/profile with violation |
| Impacted_Users__c | Long Text | Affected user list |
| Offending_User_Count__c | Number | Count of impacted users |
| Object_API_Name__c | Text(255) | Affected object |
| Field_API_Name__c | Text(255) | Affected field (if applicable) |
| Framework__c | Picklist | Compliance framework |
| Detected_At__c | DateTime | When violation was found |
| Technical_Cause__c | Long Text | Detailed explanation |
| Resolution_Notes__c | Long Text | How violation was resolved |
| Remediation_Status__c | Picklist | Pending, Completed, Failed |
| Remediated_At__c | DateTime | When auto-remediation was performed |
| Remediation_Log__c | Long Text | Detailed log of remediation actions |

### PermDrift_Baseline__c

Compliance baseline snapshots for drift analysis.

| Field | Type | Description |
|-------|------|-------------|
| Name | Text(80) | Baseline name |
| Description__c | Long Text | Baseline description |
| Snapshot_Date__c | DateTime | When baseline was created |
| Is_Active__c | Checkbox | Whether this is the active baseline |
| Violation_Count__c | Number | Number of violations in baseline |
| Violation_Fingerprints__c | Long Text | JSON snapshot of violations |
| Created_By_Name__c | Text(255) | User who created baseline |

### PermDrift_Settings__c

Custom settings for app configuration.

| Field | Type | Description |
|-------|------|-------------|
| Schedule_Cron_Expression__c | Text(255) | Cron expression for scheduling |
| Scheduled_Job_Id__c | Text(18) | Salesforce job ID |
| Send_Scan_Summary_Email__c | Checkbox | Enable email notifications |
| Notification_Emails__c | Long Text | Email recipients |

---

## 🔐 Permission Sets

### PermDrift_Admin

**Purpose**: Full administrative access to PermDrift application

**Grants**:
- Read access to all PermDrift objects and fields
- Create, edit, delete permissions on all objects
- Access to all Apex classes
- Visibility to all tabs and Lightning pages
- Ability to run scans and manage schedules

**Assign to**: Security administrators, compliance officers, system administrators

### PermDrift_User

**Purpose**: Read-only access for monitoring compliance

**Grants**:
- Read access to all PermDrift objects and fields
- View violations, scans, and rules
- Access to dashboard and reports
- Visibility to monitoring tabs

**Assign to**: Auditors, business users, stakeholders who need visibility

---

## ⏰ Scheduled Scans

### Cron Expression Examples

| Schedule | Cron Expression | Description |
|----------|----------------|-------------|
| Every hour | `0 0 * * * ?` | Run at the top of every hour |
| Daily at 2 AM | `0 0 2 * * ?` | Run once per day at 2:00 AM |
| Every 6 hours | `0 0 */6 * * ?` | Run every 6 hours |
| Weekdays at 9 AM | `0 0 9 ? * MON-FRI` | Run Monday-Friday at 9:00 AM |
| Weekly on Monday | `0 0 0 ? * MON` | Run every Monday at midnight |

### Managing Schedules

```bash
# View active scheduled jobs
sf data query --query "SELECT Id, CronJobDetail.Name, State, NextFireTime FROM CronTrigger WHERE CronJobDetail.Name LIKE 'PermDrift%'" --target-org my-org

# Cancel a scheduled job (run in Developer Console)
System.abortJob('job_id_here');
```

---

## 🔌 API

### REST Endpoints

#### POST /services/apexrest/PermDrift/scan

Trigger a manual compliance scan.

**Request:**
```json
POST /services/apexrest/PermDrift/scan
Authorization: Bearer {access_token}
Content-Type: application/json
```

**Response:**
```json
{
  "scanRunId": "a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6",
  "status": "Running",
  "message": "Compliance scan initiated successfully"
}
```

#### GET /services/apexrest/PermDrift/violations

Retrieve compliance violations with optional filters.

**Query Parameters:**
- `severity` (optional): Filter by severity (`Critical` or `Warning`)
- `framework` (optional): Filter by framework (`SOX`, `HIPAA`, `PCI-DSS`, `GDPR`, `Custom`)
- `status` (optional): Filter by status (`Open`, `Acknowledged`, `Resolved`, `False Positive`)

**Request:**
```bash
GET /services/apexrest/PermDrift/violations?severity=Critical&framework=SOX
Authorization: Bearer {access_token}
```

**Response:**
```json
{
  "violations": [
    {
      "id": "a0x1234567890ABC",
      "ruleName": "SOX - No Delete on Financial Records",
      "severity": "Critical",
      "framework": "SOX",
      "status": "Open",
      "offendingPrincipal": "Sales_Manager_PS",
      "impactedUserCount": 15,
      "detectedAt": "2026-05-03T14:30:00.000Z"
    }
  ],
  "totalCount": 1
}
```

### Example: CI/CD Integration

```bash
#!/bin/bash
# post-deployment-scan.sh
# Run after deploying permission sets to production

ACCESS_TOKEN=$(sf org display --json | jq -r '.result.accessToken')
INSTANCE_URL=$(sf org display --json | jq -r '.result.instanceUrl')

# Trigger scan
RESPONSE=$(curl -s -X POST \
  "$INSTANCE_URL/services/apexrest/PermDrift/scan" \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -H "Content-Type: application/json")

SCAN_ID=$(echo $RESPONSE | jq -r '.scanRunId')
echo "Scan initiated: $SCAN_ID"

# Wait for scan to complete (poll every 10 seconds)
while true; do
  sleep 10
  VIOLATIONS=$(curl -s \
    "$INSTANCE_URL/services/apexrest/PermDrift/violations?severity=Critical" \
    -H "Authorization: Bearer $ACCESS_TOKEN")
  
  COUNT=$(echo $VIOLATIONS | jq -r '.totalCount')
  
  if [ "$COUNT" -gt 0 ]; then
    echo "❌ CRITICAL VIOLATIONS DETECTED: $COUNT"
    echo $VIOLATIONS | jq '.'
    exit 1
  else
    echo "✅ No critical violations detected"
    exit 0
  fi
done
```

---

## 🛠️ Development

### Project Structure

```
PermDrift/
├── config/
│   └── project-scratch-def.json      # Scratch org definition
├── force-app/main/default/
│   ├── applications/
│   │   └── PermDrift.app-meta.xml   # Lightning App
│   ├── classes/
│   │   ├── PermDriftRuleEngine.cls              # Scan orchestrator
│   │   ├── PermDriftRuleEvaluator.cls           # Rule evaluation logic
│   │   ├── PermDriftScheduler.cls               # Scheduled job handler
│   │   ├── PermDriftScanNotification.cls        # Email service
│   │   ├── PermDriftAPIController.cls           # REST API
│   │   ├── PermDriftLWCController.cls           # LWC Apex controller
│   │   ├── PermDriftAdminController.cls         # Admin operations
│   │   ├── PermDriftSchedulingService.cls       # Schedule management
│   │   ├── PermDriftTestUtility.cls             # Test data factory
│   │   └── *Test.cls                             # Test classes (95% coverage)
│   ├── flexipages/
│   │   ├── PermDrift_Dashboard.flexipage-meta.xml
│   │   ├── PermDrift_Violations.flexipage-meta.xml
│   │   ├── PermDrift_Scan_History.flexipage-meta.xml
│   │   └── PermDrift_Rule_Manager.flexipage-meta.xml
│   ├── lwc/
│   │   ├── PermDriftDashboard/       # Main dashboard component
│   │   ├── PermDriftViolationList/   # Violations table
│   │   ├── PermDriftScanHistory/     # Scan history timeline
│   │   ├── PermDriftRuleManager/     # Rule configuration UI
│   │   ├── PermDriftAdmin/           # Admin panel
│   │   └── PermDriftPermissionExplorer/  # Permission deep-dive
│   ├── objects/
│   │   ├── PermDrift_Compliance_Rule__c/
│   │   ├── PermDrift_Compliance_Scan__c/
│   │   ├── PermDrift_Compliance_Violation__c/
│   │   └── PermDrift_Settings__c/
│   ├── permissionsets/
│   │   ├── PermDrift_Admin.permissionset-meta.xml
│   │   └── PermDrift_User.permissionset-meta.xml
│   └── tabs/
│       ├── PermDrift_Dashboard.tab-meta.xml
│       ├── PermDrift_Violations.tab-meta.xml
│       ├── PermDrift_Scan_History.tab-meta.xml
│       └── PermDrift_Rule_Manager.tab-meta.xml
├── scripts/
│   └── apex/                          # Anonymous Apex scripts
├── .gitignore
├── .prettierrc
├── eslint.config.js
├── jest.config.js
├── package.json
├── README.md
└── sfdx-project.json
```

### Local Development Setup

1. **Install dependencies**
   ```bash
   npm install
   ```

2. **Run linter**
   ```bash
   npm run lint
   ```

3. **Format code**
   ```bash
   npm run prettier
   ```

4. **Run LWC tests**
   ```bash
   npm run test:unit
   ```

### Code Quality Standards

- **Apex Code Coverage**: Minimum 75% (current: 95%)
- **LWC Test Coverage**: Minimum 80%
- **PMD Rules**: Enforced via Salesforce Code Analyzer
- **Prettier**: Automatic code formatting
- **ESLint**: JavaScript linting for LWC

---

## 🧪 Testing

### Running Apex Tests

```bash
# Run all tests with coverage
sf apex run test --test-level RunLocalTests --code-coverage --result-format human

# Run specific test class
sf apex run test --tests PermDriftRuleEngineTest --code-coverage --result-format human

# Run tests and generate coverage report
sf apex run test --test-level RunLocalTests --code-coverage --result-format json > coverage-report.json
```

### Test Classes

| Test Class | Coverage | Description |
|------------|----------|-------------|
| PermDriftRuleEngineTest | 98% | Tests scan orchestration and violation creation |
| PermDriftRuleEvaluatorTest | 96% | Tests permission evaluation logic |
| PermDriftSchedulerTest | 100% | Tests scheduled job management |
| PermDriftAPIControllerTest | 94% | Tests REST API endpoints |
| PermDriftLWCControllerTest | 97% | Tests LWC Apex controller methods |
| PermDriftAdminControllerTest | 95% | Tests admin operations |
| PermDriftScanNotificationTest | 92% | Tests email notification service |

### Running LWC Jest Tests

```bash
# Run all LWC tests
npm run test:unit

# Run with coverage report
npm run test:unit:coverage

# Run in watch mode
npm run test:unit:watch

# Debug specific component
npm run test:unit:debug -- PermDriftDashboard
```

---

## 🤝 Contributing

We welcome contributions! Please follow these guidelines:

### Submitting Issues

1. Search existing issues before creating a new one
2. Use the issue template
3. Provide detailed reproduction steps
4. Include Salesforce org edition and API version

### Pull Request Process

1. **Fork the repository**
2. **Create a feature branch**
   ```bash
   git checkout -b feature/my-new-feature
   ```

3. **Make your changes**
   - Follow coding standards
   - Add tests for new functionality
   - Update documentation

4. **Run tests**
   ```bash
   npm run lint
   npm run test:unit
   sf apex run test --test-level RunLocalTests
   ```

5. **Commit your changes**
   ```bash
   git commit -m "Add: Description of feature"
   ```

6. **Push to your fork**
   ```bash
   git push origin feature/my-new-feature
   ```

7. **Create a Pull Request**
   - Describe your changes
   - Reference related issues
   - Include screenshots for UI changes

### Code Style

- **Apex**: Follow Salesforce best practices
- **LWC**: Use ESLint configuration
- **Formatting**: Run Prettier before committing
- **Comments**: Document complex logic
- **Test Coverage**: Maintain >75% coverage

---

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

## 🙏 Acknowledgments

- Salesforce Developer Community
- Lightning Web Components Team
- Contributors and testers

---

## 📞 Support

- **Documentation**: [Full Documentation](https://github.com/yourusername/PermDrift/wiki)
- **Issues**: [GitHub Issues](https://github.com/yourusername/PermDrift/issues)
- **Discussions**: [GitHub Discussions](https://github.com/yourusername/PermDrift/discussions)
- **Email**: support@PermDrift.io

---

## 🗺️ Roadmap

### Version 2.0 (Planned)

- [ ] Real-time violation monitoring with Platform Events
- [ ] Slack/Teams integration for instant alerts
- [ ] Advanced analytics dashboard with historical trends
- [ ] Multi-org monitoring from centralized dashboard
- [ ] Integration with Salesforce Shield for enhanced security
- [ ] Machine learning-based anomaly detection
- [ ] Mobile app for on-the-go compliance monitoring
- [ ] Compliance report templates (SOX, HIPAA, PCI-DSS)
- [ ] Permission set group support
- [ ] GraphQL API support

### Version 1.5 (Current)

- [x] REST API for external integrations
- [x] Custom metadata-driven rules
- [x] Email notification system
- [x] Baseline management and drift analysis
- [x] Impact simulation for permission changes
- [x] Automated remediation workflows
- [x] Permission set comparison tool
- [x] Enhanced admin interface with multi-component dashboard

---

## 📊 Statistics

- **Total Lines of Code**: ~12,000+
- **Apex Classes**: 21 (14 production + 7 tests)
- **LWC Components**: 9
- **Custom Objects**: 5
- **Permission Sets**: 2
- **Lightning Pages**: 9
- **Test Coverage**: 95%
- **Active Installations**: Growing

---

## 🔒 Security

### Reporting Security Vulnerabilities

If you discover a security vulnerability, please email security@PermDrift.io. Do not create a public GitHub issue.

### Security Features

- **Data Encryption**: All sensitive data encrypted at rest
- **Row-Level Security**: Enforced via sharing model
- **Field-Level Security**: Configured via permission sets
- **API Authentication**: OAuth 2.0 and session-based auth
- **Audit Trail**: Complete tracking of all violations
- **Least Privilege**: Read-only User permission set by default

---

Made with ❤️ by the PermDrift Team

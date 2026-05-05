public with sharing class PermDriftLWCController {

    /** Resolves UI scan key: Salesforce record Id of a compliance scan, or null (treat as correlation Run Id). */
    private static Id tryParseComplianceScanRecordId(String scanKey) {
        if (String.isBlank(scanKey)) {
            return null;
        }
        String t = scanKey.trim();
        if (t.length() != 15 && t.length() != 18) {
            return null;
        }
        try {
            Id scanId = Id.valueOf(t);
            if (scanId.getSObjectType() != PermDrift_Compliance_Scan__c.SObjectType) {
                return null;
            }
            return scanId;
        } catch (Exception e) {
            return null;
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<PermDrift_Compliance_Scan__c> getScanHistory() {
        return [
            SELECT Id, Name, Run_Id__c, Started_At__c, Completed_At__c,
                   Total_Rules_Evaluated__c, Critical_Violations__c,
                   Warning_Violations__c, Status__c, Triggered_By__c
            FROM PermDrift_Compliance_Scan__c
            ORDER BY Started_At__c DESC
            LIMIT 20
        ];
    }

    /**
     * Resolves a User record Id from a Salesforce username (User.Username).
     * Used by Violations UI to open user records from impacted-user chip labels
     * formatted as "Name (username)" from the rule engine.
     */
    @AuraEnabled(cacheable=true)
    public static Id getUserIdByUsername(String username) {
        if (username == null || username.trim() == '') {
            return null;
        }
        String u = username.trim();
        List<User> rows = [SELECT Id FROM User WHERE Username = :u LIMIT 1];
        return rows.isEmpty() ? null : rows[0].Id;
    }

    /**
     * Resolves a record Id by principal type and name.
     * principalType: 'User' (by Username), 'Profile' (by Name),
     *                'PermissionSet' (by Name), 'UserRole' (by Name)
     */
    @AuraEnabled(cacheable=true)
    public static Id lookupPrincipalId(String principalType, String name) {
        if (String.isBlank(principalType) || String.isBlank(name)) return null;
        String n = name.trim();
        if (principalType == 'User') {
            List<User> rows = [SELECT Id FROM User WHERE Username = :n OR Email = :n OR (Name = :n AND IsActive = true) LIMIT 1];
            return rows.isEmpty() ? null : rows[0].Id;
        }
        if (principalType == 'Profile') {
            List<Profile> rows = [SELECT Id FROM Profile WHERE Name = :n LIMIT 1];
            return rows.isEmpty() ? null : rows[0].Id;
        }
        if (principalType == 'PermissionSet') {
            List<PermissionSet> rows = [SELECT Id FROM PermissionSet WHERE Name = :n OR Label = :n LIMIT 1];
            return rows.isEmpty() ? null : rows[0].Id;
        }
        if (principalType == 'UserRole') {
            List<UserRole> rows = [SELECT Id FROM UserRole WHERE Name = :n LIMIT 1];
            return rows.isEmpty() ? null : rows[0].Id;
        }
        return null;
    }

    @AuraEnabled(cacheable=true)
    public static List<PermDrift_Compliance_Violation__c> getViolations(
        String scanRunId,
        String severity,
        String framework
    ) {
        String baseQuery =
            'SELECT Id, Name, Compliance_Rule_Name__c, Severity__c, Framework__c,' +
            ' Compliance_Rule__c, Offending_Principal__c, Offending_User_Count__c,' +
            ' Impacted_Users__c, Technical_Cause__c,' +
            ' Object_API_Name__c, Field_API_Name__c,' +
            ' Detected_At__c, Compliance_Scan_Run_Id__c, Compliance_Scan__c, Status__c, Resolution_Notes__c,' +
            ' Compliance_Scan__r.Name,' +
            ' Compliance_Rule__r.Rule_Code__c, Compliance_Rule__r.Rule_Description__c, Compliance_Rule__r.Forbidden_Permission__c' +
            ' FROM PermDrift_Compliance_Violation__c';

        Map<String, Object> bindVars = new Map<String, Object>();
        List<String> conditions = new List<String>{
            'Status__c = :pViolationListStatus'
        };
        bindVars.put('pViolationListStatus', 'Open');

        if (scanRunId != null && scanRunId.trim() != '') {
            Id complianceScanRecId = tryParseComplianceScanRecordId(scanRunId);
            if (complianceScanRecId != null) {
                conditions.add('Compliance_Scan__c = :pComplianceScan');
                bindVars.put('pComplianceScan', complianceScanRecId);
            } else {
                conditions.add('Compliance_Scan_Run_Id__c = :pScanRunCorrelation');
                bindVars.put('pScanRunCorrelation', scanRunId.trim());
            }
        }
        if (severity != null && severity.trim() != '') {
            conditions.add('Severity__c = :pSeverity');
            bindVars.put('pSeverity', severity.trim());
        }
        if (framework != null && framework.trim() != '') {
            conditions.add('Framework__c = :pFramework');
            bindVars.put('pFramework', framework.trim());
        }

        String soql = baseQuery + ' WHERE ' + String.join(conditions, ' AND ') +
            ' ORDER BY Detected_At__c DESC LIMIT 500';

        return Database.queryWithBinds(soql, bindVars, AccessLevel.SYSTEM_MODE);
    }

    @AuraEnabled
    public static void acknowledgeViolation(String violationId, String notes) {
        PermDrift_Compliance_Violation__c v = new PermDrift_Compliance_Violation__c(
            Id                 = violationId,
            Status__c          = 'Acknowledged',
            Resolution_Notes__c = notes
        );
        update v;
    }

    @AuraEnabled
    public static String runManualScan() {
        return PermDriftRuleEngine.runScan('Manual');
    }

    // ─── Feature 10: Rule Cloning ────────────────────────────────────────────

    @AuraEnabled
    public static Id cloneRule(String ruleId) {
        PermDrift_Compliance_Rule__c src = [
            SELECT Rule_Display_Name__c, Rule_Code__c, Object_API_Name__c, Field_API_Name__c,
                   Forbidden_Permission__c, Allowed_Permission_Sets__c, Allowed_Profiles__c,
                   Allowed_Roles__c, Allowed_Users__c, Blocked_Permission_Sets__c,
                   Blocked_Profiles__c, Blocked_Roles__c, Blocked_Users__c,
                   Severity__c, Framework__c, Rule_Description__c, Is_Active__c
            FROM PermDrift_Compliance_Rule__c
            WHERE Id = :ruleId
            LIMIT 1
        ];

        PermDrift_Compliance_Rule__c clone = new PermDrift_Compliance_Rule__c(
            Rule_Display_Name__c       = 'Copy of ' + src.Rule_Display_Name__c,
            Rule_Code__c               = src.Rule_Code__c + '_COPY',
            Object_API_Name__c         = src.Object_API_Name__c,
            Field_API_Name__c          = src.Field_API_Name__c,
            Forbidden_Permission__c    = src.Forbidden_Permission__c,
            Allowed_Permission_Sets__c = src.Allowed_Permission_Sets__c,
            Allowed_Profiles__c        = src.Allowed_Profiles__c,
            Allowed_Roles__c           = src.Allowed_Roles__c,
            Allowed_Users__c           = src.Allowed_Users__c,
            Blocked_Permission_Sets__c = src.Blocked_Permission_Sets__c,
            Blocked_Profiles__c        = src.Blocked_Profiles__c,
            Blocked_Roles__c           = src.Blocked_Roles__c,
            Blocked_Users__c           = src.Blocked_Users__c,
            Severity__c                = src.Severity__c,
            Framework__c               = src.Framework__c,
            Rule_Description__c        = src.Rule_Description__c,
            Is_Active__c               = false
        );
        insert clone;
        return clone.Id;
    }

    // ─── Feature 9: Violation Snooze ─────────────────────────────────────────

    @AuraEnabled
    public static void snoozeViolation(String violationId, String snoozeUntilIso, String reason) {
        Datetime snoozeUntil;
        try {
            snoozeUntil = (Datetime) JSON.deserialize('"' + snoozeUntilIso + '"', Datetime.class);
        } catch (Exception e) {
            throw new AuraHandledException('Invalid snooze date: ' + snoozeUntilIso);
        }
        if (snoozeUntil <= System.now()) {
            throw new AuraHandledException('Snooze date must be in the future.');
        }

        PermDrift_Compliance_Violation__c v = new PermDrift_Compliance_Violation__c(
            Id              = violationId,
            Status__c       = 'Snoozed',
            Snoozed_Until__c = snoozeUntil,
            Snooze_Reason__c = reason
        );
        update v;
    }

    @AuraEnabled
    public static Integer expireSnoozedViolations() {
        return PermDriftSnoozeExpirer.expireSnoozes();
    }

    // ─── Feature 1: Violation Remediation ────────────────────────────────────

    @AuraEnabled
    public static String remediateViolation(String violationId) {
        // Enqueue async job to avoid any mixed DML issues
        System.enqueueJob(new RemediateViolationJob(violationId));
        return 'Permission set assignments are being revoked. The page will refresh automatically with the results.';
    }

    /**
     * Queueable job that performs the remediation (deletes PermissionSetAssignments)
     * and then chains to another job to update the violation record.
     * This avoids mixed DML by separating setup and non-setup object DML into different transactions.
     */
    public class RemediateViolationJob implements Queueable {
        private String violationId;

        public RemediateViolationJob(String violationId) {
            this.violationId = violationId;
        }

        public void execute(QueueableContext context) {
            System.debug('RemediateViolationJob: Starting for violation ' + violationId);
            try {
                List<PermDrift_Compliance_Violation__c> violations = [
                    SELECT Id, Offending_Principal__c, Impacted_Users__c, Technical_Cause__c,
                           Compliance_Rule__c, Compliance_Rule__r.Forbidden_Permission__c,
                           Compliance_Rule__r.Auto_Remediate__c, Status__c
                    FROM PermDrift_Compliance_Violation__c
                    WHERE Id = :violationId
                    LIMIT 1
                ];

                if (violations.isEmpty()) {
                    System.debug(LoggingLevel.ERROR, 'Violation not found: ' + violationId);
                    System.enqueueJob(new UpdateViolationJob(violationId, 'Failed', 'Violation record not found', false));
                    return;
                }

                PermDrift_Compliance_Violation__c v = violations[0];
                System.debug('Found violation: ' + v.Id + ', Principal: ' + v.Offending_Principal__c);

                // Perform the remediation (deletes PermissionSetAssignments - setup objects)
                String log = PermDriftRemediationService.remediate(v);
                System.debug('Remediation log: ' + log);

                Boolean success = log != null && log.startsWith('Revoked');
                System.debug('Remediation success: ' + success);

                // Chain to next job to update the violation record (non-setup object)
                System.enqueueJob(new UpdateViolationJob(
                    violationId,
                    success ? 'Completed' : 'Failed',
                    log,
                    success
                ));

            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, 'Exception in RemediateViolationJob: ' + e.getMessage());
                System.debug(LoggingLevel.ERROR, 'Stack trace: ' + e.getStackTraceString());
                
                // Chain to update job to log the error
                System.enqueueJob(new UpdateViolationJob(
                    violationId,
                    'Failed',
                    'Error during remediation: ' + e.getMessage() + '\n' + e.getStackTraceString(),
                    false
                ));
            }
        }
    }

    /**
     * Queueable job that updates the violation record with remediation results.
     * Runs in a separate transaction from the remediation to avoid mixed DML.
     */
    public class UpdateViolationJob implements Queueable {
        private String violationId;
        private String remediationStatus;
        private String remediationLog;
        private Boolean success;

        public UpdateViolationJob(String violationId, String remediationStatus, String remediationLog, Boolean success) {
            this.violationId = violationId;
            this.remediationStatus = remediationStatus;
            this.remediationLog = remediationLog;
            this.success = success;
        }

        public void execute(QueueableContext context) {
            System.debug('UpdateViolationJob: Updating violation ' + violationId);
            try {
                // Generate Resolution_Notes summary from the detailed log
                String resolutionNotes = generateResolutionNotes(remediationLog, success);

                PermDrift_Compliance_Violation__c updateRec = new PermDrift_Compliance_Violation__c(
                    Id                    = violationId,
                    Remediation_Status__c = remediationStatus,
                    Remediated_At__c      = System.now(),
                    Remediation_Log__c    = remediationLog,
                    Resolution_Notes__c   = resolutionNotes,
                    Status__c             = success ? 'Auto-Remediated' : 'Open'
                );

                System.debug('Updating with: Status=' + updateRec.Status__c + ', RemediationStatus=' + updateRec.Remediation_Status__c);
                update updateRec;
                System.debug('Successfully updated violation record');

            } catch (Exception e) {
                System.debug(LoggingLevel.ERROR, 'Failed to update violation: ' + e.getMessage());
                System.debug(LoggingLevel.ERROR, 'Stack trace: ' + e.getStackTraceString());
            }
        }

        /**
         * Generates a human-readable summary for Resolution_Notes__c from the detailed remediation log.
         */
        private String generateResolutionNotes(String log, Boolean success) {
            if (!success) {
                return 'Auto-remediation failed. See Remediation Log for details.';
            }

            // Extract permission set name and user count from log
            // Format: "Revoked Permission Set: {name} from: {users}."
            Pattern psPattern = Pattern.compile('Revoked Permission Set: ([^\\s]+) from:');
            Matcher psMatcher = psPattern.matcher(log);
            String psName = psMatcher.find() ? psMatcher.group(1) : 'permission set';

            // Count users by counting commas + 1
            Integer userCount = 1;
            for (Integer i = 0; i < log.length(); i++) {
                if (log.substring(i, i+1) == ',') {
                    userCount++;
                }
            }

            return 'Auto-remediated: Permission set \'' + psName + '\' removed from ' + userCount + ' user(s). See Remediation Log for full details.';
        }
    }

    // ─── Feature 6: CSV Export ────────────────────────────────────────────────

    @AuraEnabled(cacheable=true)
    public static String generateViolationsCSV(String scanRunId, String severity, String framework) {
        List<PermDrift_Compliance_Violation__c> violations = getViolations(scanRunId, severity, framework);

        String csv = 'Violation Number,Rule Name,Severity,Framework,Offending Principal,' +
                     'Impacted User Count,Object,Field,Detected At,Status,Technical Cause,Resolution Notes\n';

        for (PermDrift_Compliance_Violation__c v : violations) {
            csv += csvCell(v.Name) + ',' +
                   csvCell(v.Compliance_Rule_Name__c) + ',' +
                   csvCell(v.Severity__c) + ',' +
                   csvCell(v.Framework__c) + ',' +
                   csvCell(v.Offending_Principal__c) + ',' +
                   csvCell(v.Offending_User_Count__c != null ? String.valueOf(Integer.valueOf(v.Offending_User_Count__c)) : '') + ',' +
                   csvCell(v.Object_API_Name__c) + ',' +
                   csvCell(v.Field_API_Name__c) + ',' +
                   csvCell(v.Detected_At__c != null ? String.valueOf(v.Detected_At__c) : '') + ',' +
                   csvCell(v.Status__c) + ',' +
                   csvCell(v.Technical_Cause__c) + ',' +
                   csvCell(v.Resolution_Notes__c) + '\n';
        }
        return csv;
    }

    private static String csvCell(String val) {
        if (val == null) return '""';
        String escaped = val.replace('"', '""').replace('\n', ' ').replace('\r', '');
        return '"' + escaped + '"';
    }

    // ─── Feature 7: User Risk Scores ─────────────────────────────────────────

    public class UserRiskScore {
        @AuraEnabled public String displayName { get; set; }
        @AuraEnabled public String loginName { get; set; }
        @AuraEnabled public Id userId { get; set; }
        @AuraEnabled public Integer criticalCount { get; set; }
        @AuraEnabled public Integer warningCount { get; set; }
        @AuraEnabled public Integer totalCount { get; set; }
        @AuraEnabled public Integer riskScore { get; set; }
        @AuraEnabled public String riskLevel { get; set; }
    }

    @AuraEnabled(cacheable=true)
    public static List<UserRiskScore> getUserRiskScores() {
        List<PermDrift_Compliance_Violation__c> openViolations = [
            SELECT Impacted_Users__c, Severity__c
            FROM PermDrift_Compliance_Violation__c
            WHERE Status__c = 'Open'
            LIMIT 2000
        ];

        Map<String, Integer> critByUser = new Map<String, Integer>();
        Map<String, Integer> warnByUser = new Map<String, Integer>();

        for (PermDrift_Compliance_Violation__c v : openViolations) {
            if (String.isBlank(v.Impacted_Users__c)) continue;
            for (String entry : v.Impacted_Users__c.split(';')) {
                String trimmed = entry.trim();
                if (String.isBlank(trimmed)) continue;

                Pattern p = Pattern.compile('\\(([^)]+)\\)\\s*$');
                Matcher m = p.matcher(trimmed);
                String key = m.find() ? m.group(1).trim() : trimmed;

                if (v.Severity__c == 'Critical') {
                    critByUser.put(key, (critByUser.containsKey(key) ? critByUser.get(key) : 0) + 1);
                } else {
                    warnByUser.put(key, (warnByUser.containsKey(key) ? warnByUser.get(key) : 0) + 1);
                }
            }
        }

        Set<String> allUsernames = new Set<String>();
        allUsernames.addAll(critByUser.keySet());
        allUsernames.addAll(warnByUser.keySet());

        Map<String, String> usernameToName = new Map<String, String>();
        Map<String, Id> usernameToId = new Map<String, Id>();
        for (User u : [SELECT Id, Username, Name FROM User WHERE Username IN :allUsernames]) {
            usernameToName.put(u.Username, u.Name);
            usernameToId.put(u.Username, u.Id);
        }

        List<UserRiskScore> scores = new List<UserRiskScore>();
        for (String uname : allUsernames) {
            Integer crit  = critByUser.containsKey(uname) ? critByUser.get(uname) : 0;
            Integer warn  = warnByUser.containsKey(uname) ? warnByUser.get(uname) : 0;
            Integer score = crit * 10 + warn * 2;

            UserRiskScore rs = new UserRiskScore();
            rs.loginName    = uname;
            rs.userId       = usernameToId.containsKey(uname) ? usernameToId.get(uname) : null;
            rs.displayName  = usernameToName.containsKey(uname) ? usernameToName.get(uname) : uname;
            rs.criticalCount = crit;
            rs.warningCount  = warn;
            rs.totalCount    = crit + warn;
            rs.riskScore     = score;
            rs.riskLevel     = score >= 30 ? 'High' : score >= 10 ? 'Medium' : 'Low';
            scores.add(rs);
        }

        scores.sort(new RiskScoreComparator());
        if (scores.size() > 20) {
            List<UserRiskScore> trimmed = new List<UserRiskScore>();
            for (Integer i = 0; i < 20; i++) {
                trimmed.add(scores[i]);
            }
            return trimmed;
        }
        return scores;
    }

    private class RiskScoreComparator implements Comparator<UserRiskScore> {
        public Integer compare(UserRiskScore a, UserRiskScore b) {
            return b.riskScore - a.riskScore;
        }
    }

    // ─── Feature 4: Baseline Snapshot ────────────────────────────────────────

    @AuraEnabled
    public static PermDriftBaselineService.BaselineDTO createBaseline(String name, String description) {
        return PermDriftBaselineService.createBaseline(name, description);
    }

    @AuraEnabled(cacheable=true)
    public static List<PermDrift_Baseline__c> getBaselines() {
        return [
            SELECT Id, Name, Description__c, Snapshot_Date__c, 
                   Violation_Count__c, Is_Active__c, Created_By_Name__c
            FROM PermDrift_Baseline__c
            ORDER BY Snapshot_Date__c DESC
            LIMIT 100
        ];
    }

    @AuraEnabled
    public static PermDriftBaselineService.BaselineDiffResult compareWithBaseline(String baselineId) {
        return PermDriftBaselineService.compareWithBaseline(baselineId);
    }

    @AuraEnabled
    public static void deleteBaseline(String baselineId) {
        delete new PermDrift_Baseline__c(Id = baselineId);
    }

    @AuraEnabled(cacheable=true)
    public static List<PermDrift_Compliance_Scan__c> getComplianceScans() {
        return [
            SELECT Id, Name, CreatedDate
            FROM PermDrift_Compliance_Scan__c
            ORDER BY CreatedDate DESC
            LIMIT 100
        ];
    }

    // ─── Feature 5: Permission Impact Simulation ──────────────────────────────

    @AuraEnabled(cacheable=true)
    public static List<PermDriftImpactSimulator.SimulationResult> simulatePermissionSetAssignment(
        String permissionSetName,
        String username
    ) {
        return PermDriftImpactSimulator.simulate(permissionSetName, username);
    }

    @AuraEnabled
    public static List<PermDrift_Compliance_Rule__c> getActiveRules() {
        return [
            SELECT Id, Name, Rule_Code__c, Rule_Display_Name__c, Object_API_Name__c,
                   Field_API_Name__c, Forbidden_Permission__c,
                   Allowed_Permission_Sets__c, Allowed_Profiles__c,
                   Allowed_Roles__c, Allowed_Users__c,
                   Blocked_Permission_Sets__c, Blocked_Profiles__c,
                   Blocked_Roles__c, Blocked_Users__c,
                   Severity__c, Framework__c, Rule_Description__c, Is_Active__c
            FROM PermDrift_Compliance_Rule__c
            ORDER BY Framework__c, Is_Active__c DESC, Severity__c, Rule_Display_Name__c
        ];
    }

    /** Tab keys surfaced in Permission Explorer (LWC). */
    private static final String TAB_GLOBAL_DATA = 'globalData';
    private static final String TAB_USER_ACCESS = 'userAccess';
    private static final String TAB_SETUP_PLATFORM = 'setupPlatform';
    private static final String TAB_APPS_CONNECTIVITY = 'appsConnectivity';
    private static final String TAB_OTHER_SYSTEM = 'otherSystem';
    private static final String TAB_OBJECT_FIELD = 'objectField';
    private static final String TAB_THRESHOLD = 'threshold';

    /** Org-wide data visibility (not scoped to a single object in the rule record). */
    private static final Set<String> GLOBAL_DATA_SUFFIXES = new Set<String>{
        'ViewAllData',
        'ModifyAllData',
        'ViewEncryptedData',
        'QueryAllFiles',
        'ModifyDataClassification',
        'PrivacyDataAccess',
        'ViewAllCustomSettings',
        'ViewAllForeignKeyNames',
        'ModifyAllCustomSettings'
    };

    /** Identity, users, roles, sharing, login/session — high-risk administration. */
    private static final Set<String> USER_ACCESS_SUFFIXES = new Set<String>{
        'ManageUsers',
        'ManageInternalUsers',
        'AssignPermissionSets',
        'ManageProfilesPermissionsets',
        'ManageRoles',
        'ManageSharing',
        'ViewAllUsers',
        'ViewRoles',
        'ViewUserPII',
        'ResetPasswords',
        'FreezeUsers',
        'ManagePasswordPolicies',
        'ManageLoginAccessPolicies',
        'ManageIpAddresses',
        'MonitorLoginHistory',
        'DelegatedTwoFactor',
        'ManageUnlistedGroups',
        'ManagePartners',
        'ManagePartnerNetUser',
        'EditReadonlyFields',
        'TransferAnyEntity',
        'ImportLeads',
        'ManageRemoteAccess',
        'ManageAuthProviders',
        'ManageHubConnections',
        'ManageIdentityProviders',
        'ManageGroups',
        'ManagePrivateStaticResources',
        'ShareFilesWithNetworks',
        'EditActivatedUsers',
        'DeactivateUsers',
        'AllowViewKnowledge',
        'ManageAccessPolicies',
        'CanUseNewDashboardBuilder',
        'DelegatedAdministration',
        'ManageSessionPermissionSets',
        'UseMySearch',
        'UseWebLink',
        'ViewEventLogFiles',
        'ViewRestApi',
        'ViewSecurityCommandCenter',
        'CreateAuditFields',
        'UpdateWithInactiveOwner',
        'ImportPersonal',
        'OutboundMigrationToolsUser',
        'SendCustomNotifications'
    };

    /** Setup, customization, metadata, packaging, security infrastructure. */
    private static final Set<String> SETUP_PLATFORM_SUFFIXES = new Set<String>{
        'AuthorApex',
        'ViewSetup',
        'ViewSetupAndConfiguration',
        'CustomizeApplication',
        'CustomizeApplicationConfiguration',
        'ModifyMetadata',
        'ManageCustomMetadata',
        'ManageCustomPermissions',
        'ManageTranslation',
        'ManageBusinessHourHolidays',
        'ManageCallCenters',
        'ManageCertificates',
        'ManageContentPermissions',
        'ManageContentProperties',
        'ManageContentTypes',
        'ManageDashbds',
        'ManageDynamicDashboards',
        'ManageDataCategories',
        'ManageDataIntegrations',
        'ManageEmailClientConfig',
        'ManageHealthCheck',
        'ViewHealthCheck',
        'ManageInteraction',
        'ManageLeads',
        'ManageMobile',
        'ManageNetworks',
        'ManagePackageLicenses',
        'ManageReportsInPubFolders',
        'ManageSandboxes',
        'ManageSearchPromotionRules',
        'ManageSite',
        'ManageSolutions',
        'ManageSynonyms',
        'ManageTrustMeasures',
        'ManageCustomReportTypes',
        'ManageForecastingCustomData',
        'ManageSurveys',
        'ManageTrust',
        'InstallPackaging',
        'PublishPackaging',
        'CreatePackaging',
        'EditPublicDocuments',
        'EditPublicFilters',
        'EditPublicTemplates',
        'ManagePvtRptsAndDashbds',
        'ManageRecommendationStrategies',
        'ManageReleaseUpdates',
        'ManageTerritories',
        'ManageZVC',
        'ViewPublicDashboards',
        'ViewPublicReports',
        'ViewPrivateStaticResources',
        'ViewGlobalHeader',
        'ViewMyTeamsDashboards',
        'ViewContent',
        'ViewHelpLink',
        'ViewMLModels',
        'ViewAllProfiles',
        'SubmitForTranslation',
        'SubmitMacrosAllowed'
    };

    /** Apps, API integration, productivity, analytics authoring. */
    private static final Set<String> APPS_CONNECTIVITY_SUFFIXES = new Set<String>{
        'ApiEnabled',
        'UseAnyApiClient',
        'EnableIPFSUpload',
        'ChatterFileLink',
        'ChatterInternalUser',
        'ChatterInviteExternalUsers',
        'ChatterOwnGroups',
        'CreateCustomizeDashboards',
        'CreateCustomizeReports',
        'CreateDashboardFolders',
        'CreateReportFolders',
        'CreateWorkBadgeDefinition',
        'CreateWorkspaces',
        'EditBillingInfo',
        'EditBrandTemplates',
        'EditCaseComments',
        'EditEvent',
        'EditHtmlTemplates',
        'EditKnowledge',
        'EditMyDashboards',
        'EditMyReports',
        'EditOppLineItemUnitPrice',
        'EditTask',
        'EmailMass',
        'EmailSingle',
        'ExportReport',
        'ImportCustomObjects',
        'LightningConsoleAllowedForUser',
        'LightningExperienceUser',
        'ManageAnalyticSnapshots',
        'ManagePivotTableReports',
        'MassInlineEdit',
        'NewReportBuilder',
        'RunFlow',
        'RunReports',
        'ScheduleJob',
        'ScheduleReports',
        'SendAnnouncementEmails',
        'SolutionImport',
        'SubscribeDashboardRolesGrps',
        'SubscribeDashboardToOtherUsers',
        'SubscribeReportRolesGrps',
        'SubscribeReportToOtherUsers',
        'SubscribeReportsRunAsUser',
        'SubscribeToLightningDashboards',
        'SubscribeToLightningReports',
        'ViewDataCategories',
        'ViewDeveloperName',
        'CanVerifyComment',
        'CanInsertFeedSystemFields',
        'UseAddOnBuilder',
        'UseAssistantDialog',
        'UseOmnichannelKnowledge',
        'UseOmnichannelInventoryAPI',
        'UseOmnichannelMessaging',
        'UseOmnichannelPresenceConfig',
        'UseOmnichannelRouting',
        'UseOmnichannelSupervisor',
        'UseWebEx',
        'UseTemplatedApp',
        'UseReturnOrder',
        'UseReturnOrderAPI',
        'UseReturnOrderLineItem',
        'UseReturnOrderLineItemAPI',
        'UseRecurringDataImport'
    };

    /** Always document these core org-wide flags even when describe filtering omits them. */
    private static final List<String> FALLBACK_GLOBAL_SYSTEM_SUFFIXES = new List<String>{
        'ViewAllData',
        'ModifyAllData'
    };

    /**
     * User / access-administration anchors when describe omits the corresponding PermissionSet booleans.
     */
    private static final Map<String, String> FALLBACK_USER_ACCESS_ANCHORS = new Map<String, String>{
        'ManageUsers' => 'Manage Users',
        'AssignPermissionSets' => 'Assign Permission Sets',
        'ManageRoles' => 'Manage Roles',
        'ViewAllUsers' => 'View All Users',
        'ResetPasswords' => 'Reset User Passwords and Unlock Users'
    };

    /**
     * User-permission flags on PermissionSet use the {@code Permissions}&nbsp;prefix. Map keys from
     * {@code fields.getMap()} are not guaranteed to match that prefix's casing; always use describe
     * {@code getName()} and a case-insensitive prefix test.
     */
    private static final String PERMISSION_SET_USER_PERM_PREFIX = 'Permissions';

    private static Boolean isUserPermissionFieldApiName(String fieldApiName) {
        if (String.isBlank(fieldApiName) || fieldApiName.length() <= PERMISSION_SET_USER_PERM_PREFIX.length()) {
            return false;
        }
        return fieldApiName
            .substring(0, PERMISSION_SET_USER_PERM_PREFIX.length())
            .equalsIgnoreCase(PERMISSION_SET_USER_PERM_PREFIX);
    }

    private static String userPermissionFieldSuffix(String canonicalFieldApiName) {
        return canonicalFieldApiName.substring(PERMISSION_SET_USER_PERM_PREFIX.length());
    }

    /**
     * Reference rows for Compliance Rule Forbidden Permission:
     * full PermissionSet / ObjectPermissions / FieldPermissions column API names (Permissions*),
     * plus MAX_PERMISSION_SETS:N for thresholds.
     */
    @AuraEnabled(cacheable=true)
    public static List<PermissionCatalogRow> getPermissionCatalog() {
        List<PermissionCatalogRow> rows = new List<PermissionCatalogRow>();

        Map<String, Schema.SObjectField> psFields = Schema.SObjectType.PermissionSet.fields.getMap();
        Set<String> seenSystemSuffixes = new Set<String>();
        for (Schema.SObjectField fld : psFields.values()) {
            Schema.DescribeFieldResult d = fld.getDescribe();
            if (d.getSoapType() != Schema.SoapType.BOOLEAN) {
                continue;
            }
            String fieldApi = d.getName();
            if (!isUserPermissionFieldApiName(fieldApi)) {
                continue;
            }
            String suffix = userPermissionFieldSuffix(fieldApi);
            seenSystemSuffixes.add(suffix);
            String tab = catalogTabForSystemSuffix(suffix);
            rows.add(new PermissionCatalogRow(
                'System permission',
                fieldApi,
                fieldApi,
                'PermissionSet. Leave Object + Field API Name blank.' + systemScopeNote(suffix),
                tab,
                d.getLabel()
            ));
        }

        for (String fallback : FALLBACK_GLOBAL_SYSTEM_SUFFIXES) {
            if (!seenSystemSuffixes.contains(fallback)) {
                rows.add(
                    new PermissionCatalogRow(
                        'System permission',
                        'Permissions' + fallback,
                        'Permissions' + fallback,
                        'PermissionSet. Leave Object + Field API Name blank. Org-wide privilege.' + systemScopeNote(fallback),
                        TAB_GLOBAL_DATA,
                        fallbackGlobalAnchorLabel(fallback)
                    )
                );
            }
        }

        for (String userSuffix : FALLBACK_USER_ACCESS_ANCHORS.keySet()) {
            if (!seenSystemSuffixes.contains(userSuffix)) {
                rows.add(
                    new PermissionCatalogRow(
                        'System permission',
                        'Permissions' + userSuffix,
                        'Permissions' + userSuffix,
                        'PermissionSet. Leave Object + Field API Name blank.',
                        TAB_USER_ACCESS,
                        FALLBACK_USER_ACCESS_ANCHORS.get(userSuffix)
                    )
                );
            }
        }

        Map<String, String> objectNotes = new Map<String, String>{
            'Read'           => 'ObjectPermissions / FieldPermissions. Set Object API Name; add Field API Name for FLS.',
            'Create'         => 'ObjectPermissions / FieldPermissions. Set Object API Name; add Field API Name for FLS.',
            'Edit'           => 'ObjectPermissions / FieldPermissions. Set Object API Name; add Field API Name for FLS.',
            'Delete'         => 'ObjectPermissions / FieldPermissions. Set Object API Name; add Field API Name for FLS.',
            'ViewAllRecords' => 'ObjectPermissions. Set Object API Name only.',
            'ModifyAllRecords' => 'ObjectPermissions. Set Object API Name only.',
            'ViewAllFields'  => 'FieldPermissions. Set Object + Field API Name.'
        };
        Map<String, String> objectLabels = new Map<String, String>{
            'Read' => 'Read (single object / field)',
            'Create' => 'Create (single object / field)',
            'Edit' => 'Edit (single object / field)',
            'Delete' => 'Delete (single object / field)',
            'ViewAllRecords' => 'View All Records (single object)',
            'ModifyAllRecords' => 'Modify All Records (single object)',
            'ViewAllFields' => 'View All Fields (single object)'
        };

        for (String objPerm : new List<String>{
            'Read', 'Create', 'Edit', 'Delete', 'ViewAllRecords', 'ModifyAllRecords', 'ViewAllFields'
        }) {
            String fullPerm = 'Permissions' + objPerm;
            rows.add(
                new PermissionCatalogRow(
                    'Object or field permission',
                    fullPerm,
                    fullPerm,
                    objectNotes.get(objPerm),
                    TAB_OBJECT_FIELD,
                    objectLabels.get(objPerm)
                )
            );
        }

        rows.add(
            new PermissionCatalogRow(
                'Threshold',
                'MAX_PERMISSION_SETS:N',
                'MAX_PERMISSION_SETS:N',
                'Replace N with a number (e.g. MAX_PERMISSION_SETS:5). Leave Object + Field blank. Counts custom PS assignments per user.',
                TAB_THRESHOLD,
                'Max permission sets per user (threshold)'
            )
        );

        rows.sort();
        return rows;
    }

    /**
     * Classify PermissionSet.Permissions*&nbsp;suffix into Explorer tabs (first-match priority).
     */
    private static String catalogTabForSystemSuffix(String suffix) {
        if (GLOBAL_DATA_SUFFIXES.contains(suffix)) {
            return TAB_GLOBAL_DATA;
        }
        if (USER_ACCESS_SUFFIXES.contains(suffix)) {
            return TAB_USER_ACCESS;
        }
        if (SETUP_PLATFORM_SUFFIXES.contains(suffix)) {
            return TAB_SETUP_PLATFORM;
        }
        if (APPS_CONNECTIVITY_SUFFIXES.contains(suffix)) {
            return TAB_APPS_CONNECTIVITY;
        }
        return TAB_OTHER_SYSTEM;
    }

    /** Notes that distinguish truly global privileges from similarly named object settings. */
    private static String systemScopeNote(String suffix) {
        if (suffix == 'ViewAllData' || suffix == 'ModifyAllData') {
            return ' Org-wide — broader than object-level Read/Modify All Records.';
        }
        if (suffix == 'ViewEncryptedData' || suffix == 'QueryAllFiles') {
            return ' Broad org-wide data/files visibility.';
        }
        return '';
    }

    private static String fallbackGlobalAnchorLabel(String suffix) {
        if (suffix == 'ViewAllData') {
            return 'View All Data';
        }
        if (suffix == 'ModifyAllData') {
            return 'Modify All Data';
        }
        return suffix;
    }

    public class PermissionCatalogRow implements Comparable {
        @AuraEnabled public String ruleCategory { get; set; }
        /** Same as apexFieldApi; retained for Apex wire compatibility and sorting.
         *  Store on PermDrift_Compliance_Rule__c.Forbidden_Permission__c (threshold: MAX_PERMISSION_SETS:N).
         */
        @AuraEnabled public String configValue { get; set; }
        /** Full forbidden permission API name shown in Permission Explorer (Permissions* or MAX_PERMISSION_SETS:N). */
        @AuraEnabled public String apexFieldApi { get; set; }
        @AuraEnabled public String notes { get; set; }
        /** Tab key for Permission Explorer grouping: globalData, userAccess, setupPlatform, appsConnectivity, otherSystem, objectField, threshold */
        @AuraEnabled public String catalogTab { get; set; }
        /** Salesforce field label or curated label for readability. */
        @AuraEnabled public String displayLabel { get; set; }

        public PermissionCatalogRow(
            String ruleCategory,
            String configValue,
            String apexFieldApi,
            String notes,
            String catalogTab,
            String displayLabel
        ) {
            this.ruleCategory = ruleCategory;
            this.configValue = configValue;
            this.apexFieldApi = apexFieldApi;
            this.notes = notes;
            this.catalogTab = catalogTab;
            this.displayLabel = displayLabel;
        }

        public Integer compareTo(Object otherObj) {
            PermissionCatalogRow other = (PermissionCatalogRow) otherObj;
            Integer ra = catalogTabRank(this.catalogTab);
            Integer rb = catalogTabRank(other.catalogTab);
            if (ra != rb) {
                return ra - rb;
            }
            ra = categoryRank(this.ruleCategory);
            rb = categoryRank(other.ruleCategory);
            if (ra != rb) {
                return ra - rb;
            }
            return (configValue != null ? configValue : '')
                .toLowerCase()
                .compareTo((other.configValue != null ? other.configValue : '').toLowerCase());
        }

        private Integer catalogTabRank(String tab) {
            if (tab == 'globalData') {
                return 0;
            }
            if (tab == 'userAccess') {
                return 1;
            }
            if (tab == 'setupPlatform') {
                return 2;
            }
            if (tab == 'appsConnectivity') {
                return 3;
            }
            if (tab == 'otherSystem') {
                return 4;
            }
            if (tab == 'objectField') {
                return 5;
            }
            return 6;
        }

        private Integer categoryRank(String ruleCat) {
            if (ruleCat == 'System permission') {
                return 0;
            }
            if (ruleCat == 'Object or field permission') {
                return 1;
            }
            return 2;
        }
    }
}
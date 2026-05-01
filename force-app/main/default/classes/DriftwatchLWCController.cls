public with sharing class DriftwatchLWCController {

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
            if (scanId.getSObjectType() != Driftwatch_Compliance_Scan__c.SObjectType) {
                return null;
            }
            return scanId;
        } catch (Exception e) {
            return null;
        }
    }

    /**
     * Impacted_Users__c is Long Text and cannot appear in SOQL WHERE — filter in memory after query.
     */
    private static Boolean violationHasImpactedUsersSignal(Driftwatch_Compliance_Violation__c v) {
        return (v.Offending_User_Count__c != null && v.Offending_User_Count__c > 0)
            || String.isNotBlank(v.Impacted_Users__c);
    }

    private static List<Driftwatch_Compliance_Violation__c> filterViolationsWithImpactedUsers(
        List<Driftwatch_Compliance_Violation__c> rows
    ) {
        List<Driftwatch_Compliance_Violation__c> out = new List<Driftwatch_Compliance_Violation__c>();
        for (Driftwatch_Compliance_Violation__c v : rows) {
            if (violationHasImpactedUsersSignal(v)) {
                out.add(v);
            }
        }
        return out;
    }

    @AuraEnabled(cacheable=true)
    public static List<Driftwatch_Compliance_Scan__c> getScanHistory() {
        return [
            SELECT Id, Name, Run_Id__c, Started_At__c, Completed_At__c,
                   Total_Rules_Evaluated__c, Critical_Violations__c,
                   Warning_Violations__c, Status__c, Triggered_By__c
            FROM Driftwatch_Compliance_Scan__c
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

    @AuraEnabled(cacheable=true)
    public static List<Driftwatch_Compliance_Violation__c> getViolations(
        String scanRunId,
        String severity,
        String framework
    ) {
        String baseQuery =
            'SELECT Id, Name, Rule_Name__c, Severity__c, Framework__c,' +
            ' Rule__c, Offending_Principal__c, Offending_User_Count__c,' +
            ' Impacted_Users__c, Technical_Cause__c,' +
            ' Object_API_Name__c, Field_API_Name__c,' +
            ' Detected_At__c, Scan_Run_Id__c, Compliance_Scan__c, Status__c, Resolution_Notes__c,' +
            ' Rule__r.Rule_Code__c, Rule__r.Rule_Description__c, Rule__r.Forbidden_Permission__c' +
            ' FROM Driftwatch_Compliance_Violation__c';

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
                conditions.add('Scan_Run_Id__c = :pScanRunCorrelation');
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

        return filterViolationsWithImpactedUsers(
            Database.queryWithBinds(soql, bindVars, AccessLevel.SYSTEM_MODE)
        );
    }

    @AuraEnabled
    public static void acknowledgeViolation(String violationId, String notes) {
        Driftwatch_Compliance_Violation__c v = new Driftwatch_Compliance_Violation__c(
            Id                 = violationId,
            Status__c          = 'Acknowledged',
            Resolution_Notes__c = notes
        );
        update v;
    }

    @AuraEnabled
    public static String runManualScan() {
        return DriftwatchRuleEngine.runScan('Manual');
    }

    @AuraEnabled(cacheable=true)
    public static List<Driftwatch_Compliance_Rule__c> getActiveRules() {
        return [
            SELECT Id, Rule_Code__c, Rule_Display_Name__c, Object_API_Name__c,
                   Field_API_Name__c, Forbidden_Permission__c,
                   Allowed_Permission_Sets__c, Allowed_Profiles__c,
                   Allowed_Roles__c, Allowed_Users__c,
                   Blocked_Permission_Sets__c, Blocked_Profiles__c,
                   Blocked_Roles__c, Blocked_Users__c,
                   Severity__c, Framework__c, Rule_Description__c
            FROM Driftwatch_Compliance_Rule__c
            WHERE Is_Active__c = true
            ORDER BY Framework__c, Severity__c, Rule_Display_Name__c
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
                'Leave Object API Name and Field API Name empty. Evaluated on PermissionSet.' +
                    systemScopeNote(suffix) +
                    '\nOrg-specific: some permissions appear only when the feature is licensed.',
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
                        'Reference row: core org-wide privilege. Leave Object API Name and Field API Name empty. Evaluated on PermissionSet.'
                            +
                            systemScopeNote(fallback) +
                            '\nIf this flag is not deployed in your org edition, omit rules that reference it.',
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
                        'Reference row: user and access administration. Leave Object API Name and Field API Name empty. Evaluated on PermissionSet.'
                            +
                            '\nIf this flag is not deployed in your org edition, omit rules that reference it.',
                        TAB_USER_ACCESS,
                        FALLBACK_USER_ACCESS_ANCHORS.get(userSuffix)
                    )
                );
            }
        }

        Map<String, String> objectNotes = new Map<String, String>{
            'Read' =>
            'Scoped to Object API Name (and optionally Field API Name). This is CRUD/FLS on one object—not org-wide View All Data (see Global data access tab).',
            'Create' =>
            'Scoped to one object / field creation. Different from administering all metadata or all users.',
            'Edit' => 'Scoped to one object / field. Not Modify All Data at the organization level.',
            'Delete' => 'Scoped to one object / field deletion.',
            'ViewAllRecords' =>
            'Object or field visibility for all rows of one object—not the global View All Data permission.',
            'ModifyAllRecords' =>
            'Object-level modify-all for one object—not org-wide Modify All Data.',
            'ViewAllFields' => 'Visibility of all fields for one object in field-level security evaluations.'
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
                    objectNotes.get(objPerm) +
                        ' Set Object API Name on the rule. For field-level rules, also set Field API Name. Compared against ObjectPermissions / FieldPermissions.',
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
                'Replace N with a positive integer (e.g. MAX_PERMISSION_SETS:5). Counts assigned custom permission sets per active user. Leave Object and Field API names empty. Allowed/Blocked Permission Set and Profile columns are not evaluated for threshold rules.',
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
            return ' Org-wide privilege: broader than View All Records / Modify All Records configured on one object.';
        }
        if (suffix == 'ViewEncryptedData' || suffix == 'QueryAllFiles') {
            return ' Broad data/files visibility at the organization level.';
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
         *  Store on Driftwatch_Compliance_Rule__c.Forbidden_Permission__c (threshold: MAX_PERMISSION_SETS:N).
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
import { LightningElement, wire, track } from 'lwc';
import getPermissionCatalog from '@salesforce/apex/DriftwatchLWCController.getPermissionCatalog';

/** Must match catalogTab strings from DriftwatchLWCController. */
const TAB_DEFS = [
    {
        value: 'globalData',
        label: 'Global Data Access',
        help: 'Org-wide visibility beyond a single object (e.g. View All Data, Modify All Data). Use these when the risk is breadth of access, not one object\'s CRUD.'
    },
    {
        value: 'userAccess',
        label: 'Users, Roles & Access',
        help: 'User administration, permission sets/profiles linkage, roles, sharing, passwords, login, monitoring, delegation.'
    },
    {
        value: 'setupPlatform',
        label: 'Setup & Platform',
        help: 'Customization, Apex, metadata, packaging, sandboxes, certificates, org configuration surfaces.'
    },
    {
        value: 'appsConnectivity',
        label: 'Apps & Integration',
        help: 'API usage, dashboards/reports authoring, Lightning, Omnichannel tooling, messaging, broader app behavior.'
    },
    {
        value: 'otherSystem',
        label: 'Other System',
        help: 'Boolean PermissionSet toggles present in your org that are not in the curated groups above.'
    },
    {
        value: 'objectField',
        label: 'Object & Field (CRUD/FLS)',
        help: 'Read / Edit / Delete / View All Records scoped to Object API Name (and optionally Field API Name)—not global View All Data.'
    },
    {
        value: 'threshold',
        label: 'Threshold',
        help: 'MAX_PERMISSION_SETS:N counting custom permission-set assignments per user.'
    }
];

const COLUMNS = [
    {
        label: 'Permission (Salesforce)',
        fieldName: 'displayLabel',
        type: 'text',
        wrapText: true,
        initialWidth: 220
    },
    { label: 'Category', fieldName: 'ruleCategory', type: 'text', initialWidth: 160 },
    {
        label: 'Forbidden Permission Value',
        fieldName: 'apexFieldApi',
        type: 'text',
        wrapText: true,
        initialWidth: 260
    },
    { label: 'How To Configure', fieldName: 'notes', type: 'text', wrapText: true }
];

export default class DriftwatchPermissionExplorer extends LightningElement {
    columns = COLUMNS;

    wiredCatalogResponse;
    catalog = [];
    @track searchKey = '';
    /** Active catalogTab key — see TAB_DEFS. */
    selectedTab = 'globalData';

    @wire(getPermissionCatalog)
    wiredCatalog(result) {
        this.wiredCatalogResponse = result;
        if (Array.isArray(result.data)) {
            this.catalog = result.data.map((raw, idx) => {
                const row = raw || {};
                return {
                    ...row,
                    ruleCategory: row.ruleCategory ?? '',
                    configValue: row.configValue ?? '',
                    apexFieldApi: row.apexFieldApi ?? '',
                    notes: row.notes ?? '',
                    catalogTab: row.catalogTab ?? 'otherSystem',
                    displayLabel: row.displayLabel ?? '',
                    _rowKey: `${row.catalogTab ?? ''}_${row.apexFieldApi ?? ''}_${idx}`
                };
            });
        } else if (result.error) {
            this.catalog = [];
        }
    }

    handleSearch(event) {
        this.searchKey = (event.target.value || '').trim().toLowerCase();
    }

    handleTabClick(event) {
        const v = event.currentTarget?.dataset?.value;
        if (v) {
            this.selectedTab = v;
        }
    }

    get tabButtons() {
        return TAB_DEFS.map((t) => {
            const tabCount = this.catalog.filter((r) => r.catalogTab === t.value).length;
            return {
                ...t,
                tabCount,
                tabCountFormatted: `${t.label} (${tabCount})`,
                variant: this.selectedTab === t.value ? 'brand' : 'neutral'
            };
        });
    }

    get activeTabHelp() {
        const def = TAB_DEFS.find((t) => t.value === this.selectedTab);
        return def ? def.help : '';
    }

    get scopedRows() {
        return this.catalog.filter((r) => r.catalogTab === this.selectedTab);
    }

    /**
     * Rows for the lightning-datatable: current tab plus optional global search filter.
     */
    get filteredRows() {
        const scoped = this.scopedRows;
        if (!this.searchKey) {
            return scoped;
        }
        return scoped.filter((row) => {
            const blob =
                `${row.ruleCategory ?? ''} ${row.configValue ?? ''} ${row.displayLabel ?? ''} ${row.apexFieldApi ?? ''} ${row.notes ?? ''}`
                    .toLowerCase();
            return blob.includes(this.searchKey);
        });
    }

    get isLoading() {
        const r = this.wiredCatalogResponse;
        if (!r) {
            return true;
        }
        return r.data === undefined && r.error === undefined;
    }

    get catalogError() {
        return this.wiredCatalogResponse && this.wiredCatalogResponse.error;
    }

    get hasRows() {
        return this.filteredRows && this.filteredRows.length > 0;
    }

    get totalCountLabel() {
        const total = this.catalog.length;
        const inTab = this.scopedRows.length;
        const shown = this.filteredRows.length;
        if (this.searchKey) {
            return `${shown} Of ${inTab} In This Tab · ${total} Total`;
        }
        return `${inTab} Row(s) In Tab · ${total} Total`;
    }
}

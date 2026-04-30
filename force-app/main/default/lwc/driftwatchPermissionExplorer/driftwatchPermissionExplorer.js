import { LightningElement, wire, track } from 'lwc';
import getPermissionCatalog from '@salesforce/apex/DriftwatchLWCController.getPermissionCatalog';

const COLUMNS = [
    { label: 'Category', fieldName: 'ruleCategory', type: 'text', initialWidth: 200 },
    {
        label: 'Forbidden permission value',
        fieldName: 'configValue',
        type: 'text',
        wrapText: true,
        initialWidth: 220
    },
    { label: 'Salesforce field API', fieldName: 'apexFieldApi', type: 'text', initialWidth: 220 },
    { label: 'How to configure', fieldName: 'notes', type: 'text', wrapText: true }
];

export default class DriftwatchPermissionExplorer extends LightningElement {
    columns = COLUMNS;
    wiredCatalogResponse;
    catalog = [];
    @track searchKey = '';

    @wire(getPermissionCatalog)
    wiredCatalog(result) {
        this.wiredCatalogResponse = result;
        if (Array.isArray(result.data)) {
            this.catalog = result.data.map((row, idx) => ({
                ...row,
                _rowKey: `${row.ruleCategory}_${row.configValue}_${idx}`
            }));
        } else if (result.error) {
            this.catalog = [];
        }
    }

    handleSearch(event) {
        this.searchKey = (event.target.value || '').trim().toLowerCase();
    }

    get filteredRows() {
        if (!this.catalog.length || !this.searchKey) {
            return this.catalog;
        }
        return this.catalog.filter((row) => {
            const blob = `${row.ruleCategory} ${row.configValue} ${row.apexFieldApi} ${row.notes}`.toLowerCase();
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
        const n = this.catalog.length;
        if (this.searchKey && this.filteredRows.length !== n) {
            return `${this.filteredRows.length} of ${n} row(s)`;
        }
        return `${n} row(s)`;
    }
}
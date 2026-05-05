import { LightningElement, api } from 'lwc';
import { loadStyle } from 'lightning/platformResourceLoader';
import PERMDRIFT_LOGO_WHITE from '@salesforce/resourceUrl/PermDrift_logo_white';

export default class PermDriftPageHeader extends LightningElement {
    @api iconName = 'utility:settings';
    @api label = '';
    @api meta = '';
    @api iconColor = '';
    @api useCustomLogo = false;

    get iconStyle() {
        return this.iconColor ? `background: ${this.iconColor}` : '';
    }

    get shouldShowCustomLogo() {
        return this.useCustomLogo === true || this.useCustomLogo === 'true';
    }

    get shouldShowIcon() {
        return !this.shouldShowCustomLogo;
    }

    get logoUrl() {
        return PERMDRIFT_LOGO_WHITE;
    }
}

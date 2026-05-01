import { LightningElement, api } from 'lwc';

export default class DriftwatchPageHeader extends LightningElement {
    @api iconName = 'utility:settings';
    @api label = '';
    @api meta = '';
}

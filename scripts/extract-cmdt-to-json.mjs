import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const d = path.join(__dirname, '../force-app/main/default/customMetadata');
const files = fs.readdirSync(d).filter((f) => /^Compliance_Rule\./.test(f) && f.endsWith('.md-meta.xml'));

function getField(xml, fieldName) {
  const re = new RegExp(
    `<values>\\s*<field>${fieldName}</field>\\s*((?:<value[^/]*/>)|(?:<value(?:[^>]*)>([^<]*)</value>))\\s*</values>`,
    'm'
  );
  const m = xml.match(re);
  if (!m) return undefined;
  const block = m[1];
  if (block.includes('xsi:nil="true"') || /^<value[^>]*\/>$/.test(block.trim())) {
    return null;
  }
  return m[2] != null ? m[2] : null;
}

function label(xml) {
  const m = xml.match(/<label>([^<]*)<\/label>/);
  return m ? m[1] : '';
}

const rows = [];
for (const f of files.sort()) {
  const xml = fs.readFileSync(path.join(d, f), 'utf8');
  const code = f.replace('Compliance_Rule.', '').replace('.md-meta.xml', '');
  rows.push({
    ruleCode: code,
    ruleDisplayName: label(xml),
    forbiddenPermission: getField(xml, 'Forbidden_Permission__c'),
    framework: getField(xml, 'Framework__c'),
    severity: getField(xml, 'Severity__c'),
    ruleDescription: getField(xml, 'Rule_Description__c'),
    objectApiName: getField(xml, 'Object_API_Name__c'),
    fieldApiName: getField(xml, 'Field_API_Name__c'),
    allowedPermissionSets: getField(xml, 'Allowed_Permission_Sets__c'),
    allowedProfiles: getField(xml, 'Allowed_Profiles__c'),
    allowedRoles: getField(xml, 'Allowed_Roles__c'),
    allowedUsers: getField(xml, 'Allowed_Users__c'),
    blockedPermissionSets: getField(xml, 'Blocked_Permission_Sets__c'),
    blockedProfiles: getField(xml, 'Blocked_Profiles__c'),
    blockedRoles: getField(xml, 'Blocked_Roles__c'),
    blockedUsers: getField(xml, 'Blocked_Users__c'),
    isActive: getField(xml, 'Is_Active__c') === 'true'
  });
}

// Optional dev export beside this script (not deployed as bundled package data).
const outPath = path.join(__dirname, 'compliance-rules-export.json');
fs.mkdirSync(path.dirname(outPath), { recursive: true });
fs.writeFileSync(outPath, JSON.stringify(rows, null, 2), 'utf8');
console.log('Wrote', rows.length, 'rules to', outPath);

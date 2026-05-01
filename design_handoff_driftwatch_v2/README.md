# Handoff: Driftwatch UI Redesign — SLDS 2 / Cosmos

## Overview
A full UI overhaul of the Driftwatch permission compliance app, targeting **Salesforce Lightning Design System 2 (SLDS 2 / Cosmos)**. All six tabs were redesigned. This document gives you everything needed to implement the changes in the existing LWC codebase.

## About the Design Files
The files in this bundle are **HTML design references** — interactive prototypes showing intended look, layout, and behavior. They are **not** production code. Your task is to **recreate these designs inside the existing LWC components** using SLDS 2 conventions, existing Apex controllers, and the wire adapters already in place.

## Fidelity
**High-fidelity.** Colors, typography, spacing, chip styles, interaction flows, and state management are all final. Implement pixel-closely.

---

## Tab Consolidation
The original app had 8 navigation tabs. The redesign consolidates to **6 tabs** by absorbing standard SF list views into the custom LWC pages:

| Before | After |
|---|---|
| Dashboard | **Dashboard** |
| Admin | **Admin** |
| Compliance Rules *(standard list view)* | → absorbed into **Rule Manager** |
| Compliance Violations *(standard list view)* | → absorbed into **Violations** |
| Violations | **Violations** |
| Scan History | **Scan History** |
| Rule Manager | **Rule Manager** |
| Permission Explorer | **Permission Explorer** |

Update `Driftwatch.app-meta.xml` and the flexipage tab order accordingly.

---

## SLDS 2 / Cosmos Design Tokens

Apply these values as CSS custom properties in each component's `.css` file. Where SLDS 2 is enabled at the org level, many of these will resolve automatically through `--slds-*` hooks.

### Colors
| Token | Value | Usage |
|---|---|---|
| `--c-bg-page` | `#f4f6f9` | Page background |
| `--c-bg-card` | `#ffffff` | Card / section backgrounds |
| `--c-bg-hover` | `#f8fafc` | Table row hover |
| `--c-border` | `#e1e4e8` | Default border |
| `--c-border-strong` | `#c9cdd2` | Input / strong border |
| `--c-brand` | `#0176d3` | Brand blue — links, active states |
| `--c-brand-dark` | `#014486` | Brand hover |
| `--c-brand-tint` | `#e8f4fd` | Brand-tinted backgrounds |
| `--c-critical` | `#ba0517` | Critical severity |
| `--c-critical-tint` | `#fdecea` | Critical background tint |
| `--c-warning` | `#dd7a01` | Warning severity |
| `--c-warning-tint` | `#fff4e5` | Warning background tint |
| `--c-success` | `#2e844a` | Success / acknowledged |
| `--c-success-bg` | `#eaf5ea` | Success background |
| `--c-purple` | `#7526e3` | SOC2 framework / profile chips |
| `--c-text-primary` | `#181818` | Primary text |
| `--c-text-secondary` | `#444` | Secondary text |
| `--c-text-weak` | `#5e6b7a` | Muted labels, meta text |
| `--c-text-weakest` | `#9aa5b4` | Placeholder, divider text |

### Radii (Cosmos rounded aesthetic)
| Token | Value | Usage |
|---|---|---|
| `--r-card` | `10px` | Cards, modals, section containers |
| `--r-btn` | `24px` | All buttons (pill shape) |
| `--r-input` | `6px` | Text inputs, selects, textareas |
| `--r-chip` | `20px` | All chip / badge pills |
| `--r-badge` | `6px` | Severity badges |
| `--r-icon` | `8px` | Icon background containers |

### Shadows
```css
--shadow-card:  0 1px 4px rgba(0,0,0,.07), 0 4px 12px rgba(0,0,0,.05);
--shadow-modal: 0 8px 32px rgba(0,0,0,.22), 0 2px 8px rgba(0,0,0,.12);
--shadow-focus: 0 0 0 3px rgba(1,118,211,.3);
```

### Typography
- Font stack: `"Salesforce Sans", system-ui, -apple-system, Arial, sans-serif`
- Base size: `14px`
- All `font-size` values in the spec are in `px`

---

## App Navigation Bar

**File:** `Driftwatch.app-meta.xml` + Salesforce App Manager

| Property | Value |
|---|---|
| Background | `#032d60` (navy) |
| Height | `56px` |
| App name | `Driftwatch` with shield SVG logo |
| Tab text color | `rgba(255,255,255,.72)` inactive · `#fff` active |
| Active tab indicator | `3px solid #fff` bottom border |
| Tab hover | `rgba(255,255,255,.08)` background |

The app bar is controlled by Salesforce Lightning App Builder. Set the theme color to `#032d60` in App Manager. The tab strip follows automatically.

---

## Component Specs

---

### 1. `driftwatchDashboard`

#### Page Header
```
[40px blue icon box: shield] Driftwatch
                              Permission Compliance Monitor · Last Scan: {date} · Triggered By: {trigger}
                                                                        [Run Scan Now — brand pill button]
```
- Icon box: `40×40px`, `border-radius: 8px`, `background: #0176d3`
- Title: `20px`, `font-weight: 700`, `letter-spacing: -.02em`
- Meta: `12px`, `color: #5e6b7a`
- Button: pill style (`border-radius: 24px`), `height: 34px`, brand variant

#### Metric Tiles (`dw-tiles`)
3-column CSS grid, `gap: 16px`. Each tile:
- `background: #fff`, `border: 1px solid #e1e4e8`, `border-radius: 10px`
- `padding: 22px 24px`
- `box-shadow: 0 1px 4px rgba(0,0,0,.07), 0 4px 12px rgba(0,0,0,.05)`
- `transition: box-shadow .2s, transform .2s` + on hover: `box-shadow` increases, `translateY(-1px)`

**Critical tile:** `border-left: 4px solid #ba0517`
- Label: `11px`, uppercase, `#5e6b7a`
- Icon background: `#fdecea`, `border-radius: 8px`, `36×36px`
- Number: `44px`, `font-weight: 800`, `color: #ba0517`
- Click → navigate to Violations tab **with `Critical` severity filter pre-applied**

**Warning tile:** `border-left: 4px solid #dd7a01`
- Same structure, `color: #dd7a01`, icon bg `#fff4e5`
- Click → navigate to Violations tab **with `Warning` severity filter pre-applied**

**Last Scan Status tile:** no left border
- Shows `<StatusBadge>` component (see below)
- Shows rules evaluated count + scan number

#### Recent Scan History Table
6-column grid: `Scan # | Run Date | Trigger | Critical | Warning | Status`

**Scan Number** (`SCAN-####`):
- Render as a link (`<a>`) navigating to the `Driftwatch_Compliance_Scan__c` record
- Style: `font-size: 11px`, `font-weight: 700`, `color: #0176d3`, `background: #e8f4fd`, `border-radius: 4px`, `padding: 1px 6px`

**Critical / Warning counts:**
- Zero: `color: #9aa5b4`
- Non-zero critical: `color: #ba0517`, `font-weight: 700`
- Non-zero warning: `color: #dd7a01`, `font-weight: 700`

**Trigger chip:**
- Manual: `background: #f0f2f5`, `border: 1.5px solid #e1e4e8`, `color: #444`
- Scheduled: `background: #e8f4fd`, `border-color: #b3d9f7`, `color: #0176d3`
- API: `background: #f3ecff`, `border-color: #c9a5f7`, `color: #7526e3`
- All: `border-radius: 20px`, `font-size: 11px`, `font-weight: 600`, `padding: 2px 10px`

**Status badge:** see shared components below.

**"View All" button** navigates to Scan History tab. Neutral pill style.

---

### 2. `driftwatchViolationList`

#### Dashboard-to-Violations Filter Navigation
When the user clicks a severity tile on the Dashboard, the Violations tab must open with the corresponding severity filter **pre-applied**. 

Implementation options:
- **Recommended:** Fire a custom event from `driftwatchDashboard` (e.g. `navigatetoviolations` with `detail: { severity: 'Critical' }`), catch it in the parent page, and pass a `severity-filter` public property to `driftwatchViolationList`.
- Alternative: Use a Pub/Sub or LMS message to set the filter state.

#### Toolbar (filter + sort bar)
Wrap in a `lightning-card` or plain `div` with `border-radius: 10px`, `box-shadow`.

Two groups:
- **Left group:** Sort By combobox + Order combobox  
- **Right group:** Severity combobox + Clear Filter button (shown only when filter is active)

Inputs: `height: 34px`, `border: 1.5px solid #c9cdd2`, `border-radius: 6px`

#### Summary Bar
Flex row below toolbar:
```
● 2 Critical  ·  ● 1 Warning  ·  3 total open        [Filtered by: Critical ×]
```
- Critical count: `font-size: 15px`, `font-weight: 800`, `color: #ba0517`
- Warning count: `font-size: 15px`, `font-weight: 800`, `color: #dd7a01`
- Background: `#fff`, border, `border-radius: 10px`, card shadow

#### Violation Card — Compact Row (updated structure)

```
│ [5px bar] │ [icon+label col] │ [main content]                        │
│                                                                       │
│  ─────────────────────────────────────────────────────────────────   │
│  [actions row: View Details | Acknowledge]                            │
```

**Main content — updated layout:**
```
[VIO-ID badge]  [Rule Name]                      [Detected label]  [date]
[Summary text]
[14 Users Impacted]  [chip] [chip] [chip] [+N more]
[1 Offending Profile]  [profile chip — purple]  [permission chip — monospace slate]
[PERMISSION SCOPE label]  [scope value]
```

**"Detected" (top-right of main content):**
- Position: flex row, `justify-content: space-between` on the header row
- Label: `"DETECTED"` — `10px`, uppercase, `letter-spacing: .05em`, `color: #9aa5b4`
- Value: `11px`, `color: #5e6b7a`
- `white-space: nowrap`, `flex-shrink: 0`

**User chips** (Users Impacted):
- Render as `<a>` tags linking to the User record
- Style: `background: #f0f2f5`, `border: 1.5px solid #e1e4e8`, `border-radius: 20px`, `font-size: 11px`, `padding: 2px 10px`
- Hover: `background: #e8f4fd`, `border-color: #0176d3`, `color: #0176d3`
- Show max 4; remainder as `+N more` chip (brand blue, bold)

**Offending Profile chips:**
- Render as `<a>` tags linking to the Profile/PermissionSet record
- Style: `background: #f5f0ff`, `border: 1.5px solid #d4b8f7`, `border-radius: 20px`, `font-size: 11px`, `color: #5e0ec0`, `padding: 2px 10px`
- Hover: `background: #ede0ff`, `border-color: #7526e3`, `color: #7526e3`

**Permission chip** (the API value, e.g. `PermissionsModifyAllData`):
- NOT a link — display only
- Style: `font-family: monospace`, `font-size: 10px`, `background: #f0f4f8`, `border: 1.5px solid #c0cad4`, `border-radius: 20px`, `color: #344860`, `padding: 2px 10px`

**Data needed from Apex/wire:**
- `Violation__c.Forbidden_Permission__c` → permission chip value
- `Violation__c.Principal_Name__c` (or equivalent) → profile chip label + record ID for link
- Keep existing `cardPrincipalChipItems` logic for user chips

**Actions row:**
- `border-top: 1px solid #e1e4e8`, `padding: 12px 18px 14px`, `justify-content: flex-end`
- View Details: neutral pill button → navigate to violation record
- Acknowledge: brand pill button → open modal

**Acknowledged state:** card opacity `0.6`, Acknowledge button replaced by green "✓ Acknowledged" badge

**Acknowledge Modal:**
- Overlay: `rgba(3,45,96,.45)` (navy tint, not plain black)
- Modal: `border-radius: 14px`, `width: 520px`
- Includes: violation ID, rule name, summary, Resolution Notes textarea
- Footer: Cancel (neutral) | Confirm Acknowledge (brand)

---

### 3. `driftwatchScanHistory`

#### Scan Card Structure
```
[SCAN-####  link]  [Apr 30, 2026, 1:11 PM]  [Manual chip]  [Completed badge]
Rules Evaluated: 1     Critical: 2     Warning: 1
                                                           [View Violations button]
```

**Scan Number:**
- `<a>` link → navigate to `Driftwatch_Compliance_Scan__c` record
- Style: `font-size: 12px`, `font-weight: 700`, `color: #0176d3`, `background: #e8f4fd`, `border-radius: 4px`, `padding: 2px 8px`

**Metric numbers:**
- Zero: `font-size: 22px`, `font-weight: 800`, `color: #9aa5b4`
- Critical non-zero: `color: #ba0517`
- Warning non-zero: `color: #dd7a01`

**Card container:** `background: #fff`, `border: 1.5px solid #e1e4e8`, `border-radius: 10px`, `padding: 18px 22px`, card shadow

---

### 4. `driftwatchRuleManager`

#### Framework Section Headers
Replace the current `lightning-accordion-section` label with a custom header element:

```css
/* Left border only — no background fill */
border-left: 4px solid {frameworkColor};
padding: 6px 0 6px 14px;
margin-bottom: 12px;
display: flex;
align-items: baseline;
justify-content: space-between;
```

**Framework accent colors:**
| Framework | Color |
|---|---|
| Internal | `#0176d3` |
| SOC2 | `#7526e3` |
| CIS | `#dd7a01` |
| NIST | `#2e844a` |
| ISO27001 | `#ba0517` |
| (other) | `#5e6b7a` |

**Header content:**
- Framework name: `14px`, `font-weight: 700`, `color: #181818`
- Description: `12px`, `color: #5e6b7a` (inline beside name, gap `10px`)
- Rule count: `11px`, `font-weight: 600`, `color: #5e6b7a` — plain text, no badge background

**Rule cards:** 2-column grid, `gap: 12px`
- `border-radius: 10px`, `padding: 18px`, card shadow
- Top row: `<SevBadge>` left + copy icon button right
- Rule name: `14px`, `font-weight: 700`, `color: #0176d3` (link)
- Rule code: `11px`, monospace, `color: #5e6b7a`
- Description: `12px`, `color: #444`, `line-height: 1.5`
- Permission: monospace chip — `background: #e8f4fd`, `color: #0176d3`, `border-radius: 5px`, `padding: 4px 9px`

**"How To Configure" button:** neutral pill, toggles a help banner. Do not show the accordion by default.

**Help banner:** `background: #f0f7ff`, `border: 1.5px solid #b3d9f7`, `border-radius: 10px`, `padding: 16px 20px`

---

### 5. `driftwatchPermissionExplorer`

#### Tab Strip
Replace `lightning-button-group` with a custom tab strip:
```css
.perm-tabs {
  display: flex;
  border-bottom: 1.5px solid #e1e4e8;
  padding: 0 22px;
  overflow-x: auto;
}
.perm-tab {
  padding: 10px 18px;
  font-size: 12px; font-weight: 600;
  color: #5e6b7a;
  border-bottom: 3px solid transparent;
  margin-bottom: -1.5px;
}
.perm-tab.active { color: #0176d3; border-bottom-color: #0176d3; }
```

**Count badge on each tab:**
- Inactive: `background: #e8f4fd`, `color: #0176d3`
- Active: `background: #0176d3`, `color: #fff`
- `border-radius: 10px`, `padding: 1px 7px`, `font-size: 10px`, `font-weight: 700`

#### Search Input
Borderless input inside a bordered container:
```html
<div style="display:flex; align-items:center; border:1.5px solid #c9cdd2; border-radius:8px; padding:0 12px;">
  <lightning-icon icon-name="utility:search" size="x-small"/>
  <input type="search" placeholder="Filter this tab…"/>
</div>
```

#### Data Table (`lightning-datatable`)
Keep `lightning-datatable` — it handles sorting/resizing. Apply `hide-checkbox-column` and `show-row-number-column`.

**Forbidden Permission Value column:** use a custom cell type or `typeAttributes` to render the value as a copy-to-clipboard pill: `background: #e8f4fd`, `color: #0176d3`, monospace, `border-radius: 5px`.

---

### 6. `driftwatchAdmin`

**Overall layout:** `lightning-layout` with two `lightning-layout-item` columns (6+6 on large, 12+12 on small). Wrap each in a card with custom header row:

```html
<div class="admin-section">
  <div class="admin-section__header">
    <div class="admin-icon-box"> <!-- 34×34px, #f0f2f5 bg, border-radius: 8px --> 
      <lightning-icon icon-name="utility:email" size="small"/>
    </div>
    <span class="admin-section__title">Scan Summary Email</span>
  </div>
  <div class="admin-section__body"> ... </div>
</div>
```

**Active schedule status bar** (above Daily inputs):
- `background: #f8fafc`, `border: 1.5px solid #e1e4e8`, `border-radius: 6px`, `padding: 12px 16px`
- Shows: status badge + "Next scheduled run" label + date/time value + timezone (right-aligned)

**Inputs:** `border: 1.5px solid #c9cdd2`, `border-radius: 6px`, `padding: 8px 12px`

**Button variants:**
- Save / Apply: brand pill (`background: #0176d3`, `border-radius: 24px`)
- Clear Schedule: destructive text (`color: #ba0517`, `border-color: #ba0517`)
- Apply Cron: neutral pill

---

## Shared Components

### StatusBadge
```
Completed → green bg (#eaf5ea) + ✓ icon + text, color #2e844a
Failed    → red bg (#fdecea), color #ba0517
Running   → blue bg (#e8f4fd), color #0176d3
```
`border-radius: 6px`, `font-size: 11px`, `font-weight: 700`, `padding: 3px 11px`

### SeverityBadge  
```
Critical → background #fdecea, color #ba0517, border 1px solid #f7b9b6
Warning  → background #fff4e5, color #dd7a01, border 1px solid #fcd59a
```
`border-radius: 6px`, `font-size: 10px`, `font-weight: 700`, uppercase, `padding: 2px 10px`

### Toast / Notification
Use `lightning/notificationsLibrary` or `ShowToastEvent`:
- Success: `variant: 'success'`
- Message format: `"{VIO-ID} acknowledged"`
- Auto-dismiss after 3s

### Acknowledge Modal
Use `lightning-modal` (LWC) with:
- `size: 'small'` (maps to ~520px)
- `border-radius: 14px` via custom CSS if needed
- Overlay color: `rgba(3,45,96,.45)` if customizable

---

## Data Model Notes

### New field usage in Violation cards
| Display element | Source field |
|---|---|
| Offending Permission chip | `Driftwatch_Compliance_Violation__c.Forbidden_Permission__c` (or derived from Rule) |
| Offending Profile chips | `Driftwatch_Compliance_Violation__c.Principal_Name__c` — may need to expose Profile record ID for navigation |
| User name chips | Existing `cardPrincipalChipItems` / impacted users logic |
| Detected (top-right) | `Driftwatch_Compliance_Violation__c.Detected_At__c` |

### Scan Number
`Driftwatch_Compliance_Scan__c.Name` — already auto-numbered (SCAN-####). Render as a `lightning-navigation` link to the record.

---

## Files in This Package

| File | Description |
|---|---|
| `README.md` | This document — full implementation spec |
| `Driftwatch Redesign v2.html` | Full interactive prototype. Use as visual reference for all 6 tabs. |

---

## Implementation Order (Suggested)

1. Apply SLDS 2 CSS tokens globally (custom properties in a shared CSS file or per-component)
2. `driftwatchViolationList` — violation card restructure (most visible change)
3. `driftwatchDashboard` — metric tiles + scan history table + filter navigation
4. `driftwatchRuleManager` — framework headers + rule card polish
5. `driftwatchScanHistory` — scan number links + metric callouts
6. `driftwatchPermissionExplorer` — tab strip replacement
7. `driftwatchAdmin` — form section polish
8. App-level: consolidate tabs in App Manager, update navigation

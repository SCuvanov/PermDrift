# Handoff: Compliance Violation Card (Compact Row)

## Overview
A card component for displaying compliance violations inside a Salesforce Lightning App page. It surfaces violation severity, rule metadata, impacted user counts and names, and an Acknowledge action with a confirmation modal.

## About the Design Files
The files in this bundle are **HTML design references** — prototypes showing intended look and behavior, not production code to copy directly. The task is to **recreate this design in your target codebase** (e.g. a Salesforce LWC component, React app, or other framework) using its established patterns, component libraries, and SLDS conventions. Do not ship the HTML directly.

## Fidelity
**High-fidelity.** Colors, typography, spacing, interactions, and states are all final. Recreate pixel-closely using SLDS utility classes and tokens where possible.

---

## Component: Compliance Violation Card (Compact Row)

### Purpose
Displays a single compliance violation at a glance. Used in a feed/list of violations inside a Salesforce App page (standard page width, ~960px content area).

### Layout
```
┌──────────────────────────────────────────────────────────────────┐
│ [5px severity bar] │ [icon + label col] │ [content col]          │
│                                                                   │
│  ─────────────────────────────────────────────────────────────   │
│  [actions row: right-aligned — View Details | Acknowledge]        │
└──────────────────────────────────────────────────────────────────┘
```
- Card width: 640px (scales to container)
- Overall structure: `display: flex; flex-direction: column`
- Top section: `display: flex; flex-direction: row; align-items: stretch`
- Left severity bar: `width: 5px`, colored solid — Critical `#ba0517`, Warning `#dd7a01`
- Icon column: `padding: 16px 12px 16px 16px`, `display: flex; flex-direction: column; align-items: center; gap: 4px`
- Content column: `flex: 1; padding: 14px 16px 14px 0`
- Actions row: `display: flex; gap: 8px; padding: 10px 16px 14px 16px; border-top: 1px solid #f3f3f3; justify-content: flex-end`

### Severity Icon
- **Critical:** Circle with exclamation mark, fill `#ba0517`, size 30×30px. Background circle fill `#ba0517` at 15% opacity.
- **Warning:** Triangle with exclamation mark, fill `#dd7a01`, size 30×30px. Triangle fill `#dd7a01` at 15% opacity.
- Label beneath icon:
  - Font: 11px, bold (700), uppercase, letter-spacing 0.04em
  - Critical color: `#ba0517`
  - Warning color: `#dd7a01`

### Severity Bar (left edge)
- Width: 5px, full height of the top section
- Critical: `#ba0517`
- Warning: `#dd7a01`

### Content Column — Title Row
```
[VIO-ID badge]  [Rule Name]
```
- VIO-ID badge:
  - Font: 11px, bold (700), color `#0176d3`, letter-spacing 0.04em
  - Background: `#e8f4fd`, border-radius: 3px, padding: 1px 6px
- Rule Name:
  - Font: 14px, bold (700), color `#181818`
  - Baseline-aligned with VIO-ID badge

### Content Column — Summary
- Font: 12px, color `#54534e`
- Margin top: 3px

### Content Column — Stats Row
```
[Count]  [Users Impacted label]     [User chip] [User chip] [+N]
```
- Stats row: `display: flex; gap: 16px; margin-top: 10px; align-items: center`
- Count: 18px, bold (700), color `#181818`
- "Users Impacted" label: 11px, uppercase, letter-spacing 0.04em, color `#706e6b`
- User chips: `background: #f3f3f3; border: 1px solid #dddbda; border-radius: 20px; font-size: 11px; color: #3e3e3c; padding: 2px 8px`
- Overflow chip ("+N"): Same chip style, color `#0176d3`, border-color `#0176d3`, bold
- Show max 4 user names; remainder as "+N" overflow chip

### Actions Row
- Right-aligned, border-top: `1px solid #f3f3f3`
- **View Details** — SLDS neutral button (small)
- **Acknowledge** — SLDS brand button (small); hidden once acknowledged

### Card Container
- `background: #fff`
- `border: 1px solid #dddbda`
- `border-radius: 4px`
- `box-shadow: 0 2px 4px rgba(0,0,0,.08)`
- `overflow: hidden`

---

## Interactions & Behavior

### Acknowledge Flow
1. User clicks **Acknowledge** button
2. A **confirmation modal** opens (centered, with overlay)
3. Modal content:
   - Title: "Acknowledge Violation"
   - Body: Confirms VIO-ID, Rule Name, and a note that acknowledgement is logged with name + timestamp
   - Footer: Cancel (neutral) | Confirm Acknowledge (brand/primary)
4. On confirm:
   - Card enters **Acknowledged state** — semi-transparent white overlay (`rgba(255,255,255,0.7)`) covers the card, centered badge reads "✓ Acknowledged" in green (`#2e844a`)
   - Acknowledge button is replaced by a green "✓ Acknowledged" inline badge
   - A **success toast** appears at the bottom of the screen for 3 seconds: `"{VIO-ID} acknowledged"` with a green background (`#2e844a`)
5. On cancel: modal closes, no state change

### Modal Specs
- Overlay: `rgba(0,0,0,0.5)`, full-screen fixed
- Modal box: `width: 480px; background: #fff; border-radius: 6px; box-shadow: 0 8px 32px rgba(0,0,0,.24)`
- Header: `padding: 16px 20px; border-bottom: 1px solid #dddbda` with close (×) button
- Body: `padding: 20px; font-size: 14px; color: #3e3e3c; line-height: 1.6`
- Footer: `padding: 14px 20px; border-top: 1px solid #dddbda; background: #fafaf9; justify-content: flex-end`

### View Details
- Standard navigation link — implement as routing to the violation detail record page
- SLDS neutral button style

### Hover / Focus States
- Buttons use standard SLDS hover/focus states
- Focus ring: `box-shadow: 0 0 0 3px #0176d3`

---

## State Management
| State | Description |
|---|---|
| `acknowledged` | Boolean per violation ID — persisted on confirm; hides Acknowledge button, shows overlay badge |
| `modalOpen` | Which violation (if any) has the confirm modal open |
| `toast` | Message string shown in bottom toast; auto-dismisses after 3s |

---

## Design Tokens (SLDS-mapped)

| Token | Value | SLDS equivalent |
|---|---|---|
| Background | `#fff` | `$color-background-alt` |
| Border | `#dddbda` | `$color-border` |
| Text primary | `#181818` | `$color-text-default` |
| Text secondary | `#54534e` | `$color-text-weak` |
| Text muted | `#706e6b` | `$color-text-label` |
| Brand blue | `#0176d3` | `$color-brand` |
| Critical red | `#ba0517` | `$color-text-error` |
| Warning yellow | `#dd7a01` | `$color-text-warning` |
| Success green | `#2e844a` | `$color-text-success` |
| Chip background | `#f3f3f3` | `$color-background` |

---

## Typography
- Font family: Salesforce Sans, Arial, sans-serif (SLDS default stack)
- All sizes in px: 11 / 12 / 14 / 18

---

## Assets
- Severity icons: Use SLDS `utility:warning` (triangle) and `utility:error` (circle) SVG sprite icons, or inline SVG. See reference HTML for inline SVG paths.
- Checkmark icon: SLDS `utility:check`
- Close icon: SLDS `utility:close`

---

## Files in This Package
| File | Description |
|---|---|
| `README.md` | This document |
| `Compliance Violation Card.html` | Full interactive prototype — all 3 variants. **Variant 2 (Compact Row)** is the approved design. |

---

## Notes for Developer
- This component lives inside a standard Salesforce App page. Use the parent container's width; do not hardcode 640px in production.
- In LWC: the modal should use `lightning-modal` or a custom modal component following SLDS modal pattern.
- The toast should use `lightning/notificationsLibrary` or an equivalent toast service.
- The acknowledged state should be persisted to the violation record (e.g. a custom field or status update via Apex).
- Show max 4 user name chips in the card; remaining count as "+N". The full list is accessible via View Details.

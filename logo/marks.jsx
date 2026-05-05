// marks.jsx — six PermDrift logo mark concepts as React components
// Each accepts {size, color, accent}. Designed on a 64u grid, transparent.

const NAVY = '#0B1F3A';
const AMBER = '#F59E0B';

// 1) Radar + drift dot (refined original)
function MarkRadar({ size = 200, color = NAVY, accent = AMBER }) {
  return (
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width={size} height={size} fill="none" aria-label="PermDrift">
      <circle cx="32" cy="32" r="26" stroke={color} strokeWidth="2"/>
      <circle cx="32" cy="32" r="18" stroke={color} strokeWidth="2" strokeDasharray="2 3" strokeLinecap="round" opacity="0.6"/>
      <circle cx="32" cy="32" r="10" stroke={color} strokeWidth="2"/>
      <path d="M32 2 V8 M32 56 V62 M2 32 H8 M56 32 H62" stroke={color} strokeWidth="2" strokeLinecap="round"/>
      <path d="M32 32 L52 18" stroke={color} strokeWidth="2.5" strokeLinecap="round"/>
      <circle cx="32" cy="32" r="2.5" fill={color}/>
      <circle cx="46.73" cy="42.73" r="2" fill="none" stroke={color} strokeWidth="1.5" opacity="0.4"/>
      <circle cx="50" cy="46" r="3" fill={accent}/>
      <circle cx="50" cy="46" r="5.5" fill="none" stroke={accent} strokeWidth="1.25" opacity="0.55"/>
    </svg>
  );
}

// 2) Pulse / waveform — concentric arcs with a drift spike
function MarkPulse({ size = 200, color = NAVY, accent = AMBER }) {
  return (
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width={size} height={size} fill="none" aria-label="PermDrift">
      {/* baseline */}
      <path d="M4 32 H22" stroke={color} strokeWidth="2" strokeLinecap="round"/>
      {/* small pulse */}
      <path d="M22 32 L26 26 L30 38 L34 32" stroke={color} strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
      {/* drift spike — taller, amber */}
      <path d="M34 32 L38 16 L42 48 L46 32" stroke={accent} strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"/>
      {/* trailing baseline */}
      <path d="M46 32 H60" stroke={color} strokeWidth="2" strokeLinecap="round"/>
      {/* drift marker */}
      <circle cx="40" cy="32" r="2.5" fill={accent}/>
    </svg>
  );
}

// 3) Concentric "lock" rings — permission perimeter with a gap
function MarkRings({ size = 200, color = NAVY, accent = AMBER }) {
  return (
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width={size} height={size} fill="none" aria-label="PermDrift">
      {/* outer */}
      <circle cx="32" cy="32" r="28" stroke={color} strokeWidth="2.5"
              strokeDasharray="160 200" pathLength="200" transform="rotate(-90 32 32)"/>
      {/* mid */}
      <circle cx="32" cy="32" r="20" stroke={color} strokeWidth="2.5"
              strokeDasharray="170 200" pathLength="200" transform="rotate(-90 32 32)" opacity="0.7"/>
      {/* inner */}
      <circle cx="32" cy="32" r="12" stroke={color} strokeWidth="2.5"
              strokeDasharray="180 200" pathLength="200" transform="rotate(-90 32 32)" opacity="0.5"/>
      {/* drift dot in the gap */}
      <circle cx="55" cy="32" r="3.5" fill={accent}/>
    </svg>
  );
}

// 4) Shifted square — permission grid square that has drifted out of alignment
function MarkShift({ size = 200, color = NAVY, accent = AMBER }) {
  return (
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width={size} height={size} fill="none" aria-label="PermDrift">
      {/* expected grid (ghost) */}
      <g opacity="0.25" stroke={color} strokeWidth="1.25">
        <rect x="10" y="10" width="14" height="14" rx="1.5"/>
        <rect x="26" y="10" width="14" height="14" rx="1.5"/>
        <rect x="42" y="10" width="12" height="14" rx="1.5"/>
        <rect x="10" y="26" width="14" height="14" rx="1.5"/>
        <rect x="42" y="26" width="12" height="14" rx="1.5"/>
        <rect x="10" y="42" width="14" height="12" rx="1.5"/>
        <rect x="26" y="42" width="14" height="12" rx="1.5"/>
        <rect x="42" y="42" width="12" height="12" rx="1.5"/>
      </g>
      {/* solid permission tiles */}
      <rect x="10" y="10" width="14" height="14" rx="1.5" fill={color}/>
      <rect x="26" y="10" width="14" height="14" rx="1.5" fill={color}/>
      <rect x="10" y="26" width="14" height="14" rx="1.5" fill={color}/>
      <rect x="42" y="26" width="12" height="14" rx="1.5" fill={color}/>
      <rect x="10" y="42" width="14" height="12" rx="1.5" fill={color}/>
      <rect x="42" y="42" width="12" height="12" rx="1.5" fill={color}/>
      {/* drifted tile — offset from its slot */}
      <rect x="30" y="30" width="14" height="14" rx="1.5" fill={accent}/>
    </svg>
  );
}

// 5) PD monogram — interlocked P+D with drift gap
function MarkMonogram({ size = 200, color = NAVY, accent = AMBER }) {
  return (
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width={size} height={size} fill="none" aria-label="PermDrift">
      {/* enclosing rounded square */}
      <rect x="6" y="6" width="52" height="52" rx="10" stroke={color} strokeWidth="2.5"/>
      {/* P stem */}
      <path d="M18 18 V46" stroke={color} strokeWidth="3.5" strokeLinecap="round"/>
      {/* P bowl */}
      <path d="M18 18 H28 A7 7 0 0 1 28 32 H18" stroke={color} strokeWidth="3.5" strokeLinecap="round" strokeLinejoin="round"/>
      {/* D stem */}
      <path d="M34 18 V46" stroke={color} strokeWidth="3.5" strokeLinecap="round"/>
      {/* D bowl — but with a deliberate drift gap, accented */}
      <path d="M34 18 H42 A12 12 0 0 1 50 30" stroke={color} strokeWidth="3.5" strokeLinecap="round"/>
      <path d="M50 34 A12 12 0 0 1 42 46 H34" stroke={color} strokeWidth="3.5" strokeLinecap="round"/>
      {/* drift indicator in the gap */}
      <circle cx="50" cy="32" r="2.75" fill={accent}/>
    </svg>
  );
}

// 6) Crosshair + delta — surveyor target with a triangular delta marker
function MarkDelta({ size = 200, color = NAVY, accent = AMBER }) {
  return (
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width={size} height={size} fill="none" aria-label="PermDrift">
      {/* crosshair circle */}
      <circle cx="28" cy="36" r="18" stroke={color} strokeWidth="2"/>
      {/* crosshair lines */}
      <path d="M28 14 V22 M28 50 V58 M6 36 H14 M42 36 H50" stroke={color} strokeWidth="2" strokeLinecap="round"/>
      {/* center pin */}
      <circle cx="28" cy="36" r="2.25" fill={color}/>
      {/* delta arrow indicating drift away from target */}
      <path d="M28 36 L48 16" stroke={accent} strokeWidth="2.5" strokeLinecap="round"/>
      <path d="M48 16 L42 17 L47 22 Z" fill={accent}/>
      {/* small Δ glyph */}
      <path d="M52 52 L58 52 L55 46 Z" fill={accent}/>
    </svg>
  );
}

window.PD_MARKS = { MarkRadar, MarkPulse, MarkRings, MarkShift, MarkMonogram, MarkDelta };
window.PD_COLORS = { NAVY, AMBER };

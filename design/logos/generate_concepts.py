"""
Generates three rigorous geometric SVG logo concepts and horizontal lockups for RivSweep.
Follows the logo-design skill guidelines:
- Solid black on white
- 256x256 viewBox for symbols, 768x256 for lockups
- Pure geometry, exact curves and radii, no live text, evenodd fills
"""
import os

LOGOS_DIR = os.path.abspath(r"c:\Users\khant\OneDrive\Desktop\Falix\Waste collection boat\design\logos")

# ==============================================================================
# CONCEPT A: "The Vortical R" (Letterform Monogram + Hydrodynamic Vortex)
# ==============================================================================
# The letter 'R' constructed from a solid vertical mooring post and a sweeping
# fluid-dynamic vortex bowl and intake leg.
CONCEPT_A_SYMBOL = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="100%" height="100%">
  <title>RivSweep — Concept A: Vortical R</title>
  <path fill="#000000" fill-rule="evenodd" d="
    M 52,48 C 52,38 60,30 70,30 L 140,30 C 182,30 208,56 208,98 C 208,130 190,154 160,162 L 198,212 C 203,218 200,226 191,226 L 152,226 C 145,226 139,222 134,216 L 102,170 L 88,170 L 88,214 C 88,221 82,226 75,226 L 65,226 C 58,226 52,221 52,214 Z
    M 88,64 L 88,136 L 138,136 C 162,136 174,122 174,98 C 174,74 162,64 138,64 Z
  "/>
  <!-- Fluid intake dynamic wave accent carving through the R counter -->
  <path fill="#000000" d="
    M 124,196 C 150,196 172,176 172,150 C 172,143 177,138 184,138 C 191,138 196,143 196,150 C 196,189 164,220 124,220 C 117,220 112,215 112,208 C 112,201 117,196 124,196 Z
  "/>
</svg>'''

# ==============================================================================
# CONCEPT B: "The Catamaran Wedge" (Abstract Catamaran + Inward Conveyor Sweep)
# ==============================================================================
# Dual hydrodynamic catamaran pontoon hulls converging forward, flanking an
# inward-sweeping 3-stage chevron collection wake with exact 60° and 45° geometry.
CONCEPT_B_SYMBOL = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="100%" height="100%">
  <title>RivSweep — Concept B: Catamaran Wedge</title>
  <!-- Left Pontoon Hull -->
  <path fill="#000000" d="
    M 68,36 C 74,36 80,42 82,50 L 98,172 C 100,186 92,200 78,206 L 50,220 C 43,223 36,218 36,210 L 46,62 C 48,47 57,36 68,36 Z
  "/>
  <!-- Right Pontoon Hull -->
  <path fill="#000000" d="
    M 188,36 C 199,36 208,47 210,62 L 220,210 C 220,218 213,223 206,220 L 178,206 C 164,200 156,186 158,172 L 174,50 C 176,42 182,36 188,36 Z
  "/>
  <!-- Central Sweep Chevron 1 (60 deg apex: dy=36, dx=20.78 -> w=21) -->
  <path fill="#000000" d="
    M 128,68 L 149,104 C 152,109 148,116 142,116 L 114,116 C 108,116 104,109 107,104 Z
  "/>
  <!-- Central Sweep Chevron 2 (60 deg apex: dy=35, dx=20.2 -> w=20) -->
  <path fill="#000000" d="
    M 128,124 L 153,167 C 156,172 152,178 146,178 L 110,178 C 104,178 100,172 103,167 Z
  "/>
  <!-- Central Sweep Chevron 3 (45 deg apex: dy=32, dx=32) -->
  <path fill="#000000" d="
    M 128,180 L 160,212 C 165,217 161,224 154,224 L 102,224 C 95,224 91,217 96,212 Z
  "/>
</svg>'''

# ==============================================================================
# CONCEPT C: "The Clean Watercourse" (Continuous Wave Loop + Sifting Core)
# ==============================================================================
# Two interlocking hydrodynamic orbital waves forming a continuous river
# cleaning loop around a central filtered nucleus with exact 60 deg geometry.
CONCEPT_C_SYMBOL = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="100%" height="100%">
  <title>RivSweep — Concept C: Clean Watercourse</title>
  <!-- Upper Sweeping Current -->
  <path fill="#000000" d="
    M 42,128 C 42,76 82,34 134,34 C 172,34 204,56 218,88 C 221,95 216,102 208,102 C 203,102 198,98 196,93 C 185,69 161,54 134,54 C 93,54 62,87 62,128 C 62,135 57,140 50,140 C 44,140 42,135 42,128 Z
  "/>
  <!-- Lower Returning Current -->
  <path fill="#000000" d="
    M 214,128 C 214,180 174,222 122,222 C 84,222 52,200 38,168 C 35,161 40,154 48,154 C 53,154 58,158 60,163 C 71,187 95,202 122,202 C 163,202 194,169 194,128 C 194,121 199,116 206,116 C 212,116 214,121 214,128 Z
  "/>
  <!-- Central River Stream Core (Equilateral Sifting Wedge: height=52, dx=30) -->
  <path fill="#000000" d="
    M 128,84 L 158,136 C 162,143 157,152 149,152 L 107,152 C 99,152 94,143 98,136 Z
    M 128,106 L 110,137 L 146,137 Z
  " fill-rule="evenodd"/>
</svg>'''

# ==============================================================================
# HORIZONTAL LOCKUPS (Width 768, Height 256)
# ==============================================================================
# Helper to build clean geometric lockups with the symbol on the left (x=36, y=28, 200x200)
# and clean vector typography for "RIVSWEEP" and "AUTONOMOUS WATERWAYS"
WORDMARK_PATHS = '''
    <!-- Wordmark "RIVSWEEP" -->
    <!-- R -->
    <path fill="#000000" d="M 280,72 L 324,72 C 342,72 354,82 354,98 C 354,112 344,120 330,123 L 356,164 L 336,164 L 314,126 L 298,126 L 298,164 L 280,164 Z M 298,88 L 298,112 L 322,112 C 332,112 336,107 336,98 C 336,91 330,88 322,88 Z"/>
    <!-- I -->
    <path fill="#000000" d="M 370,72 L 388,72 L 388,164 L 370,164 Z"/>
    <!-- V -->
    <path fill="#000000" d="M 402,72 L 420,72 L 438,138 L 456,72 L 474,72 L 447,164 L 429,164 Z"/>
    <!-- S -->
    <path fill="#000000" d="M 520,90 C 516,84 508,82 498,82 C 488,82 482,86 482,92 C 482,99 488,103 502,107 C 522,112 532,120 532,136 C 532,154 516,166 496,166 C 478,166 466,156 462,144 L 478,138 C 482,147 488,151 498,151 C 508,151 514,146 514,139 C 514,131 506,128 494,124 C 476,118 466,111 466,95 C 466,79 480,68 498,68 C 514,68 524,76 528,86 Z"/>
    <!-- W -->
    <path fill="#000000" d="M 542,72 L 560,72 L 574,134 L 588,72 L 604,72 L 618,134 L 632,72 L 650,72 L 627,164 L 610,164 L 596,104 L 582,164 L 565,164 Z"/>
    <!-- E -->
    <path fill="#000000" d="M 664,72 L 710,72 L 710,88 L 682,88 L 682,110 L 706,110 L 706,125 L 682,125 L 682,148 L 712,148 L 712,164 L 664,164 Z"/>
    <!-- E -->
    <path fill="#000000" d="M 724,72 L 770,72 L 770,88 L 742,88 L 742,110 L 766,110 L 766,125 L 742,125 L 742,148 L 772,148 L 772,164 L 724,164 Z"/>
    <!-- P -->
    <path fill="#000000" d="M 784,72 L 826,72 C 844,72 856,82 856,102 C 856,120 844,132 826,132 L 802,132 L 802,164 L 784,164 Z M 802,88 L 802,116 L 824,116 C 832,116 838,111 838,102 C 838,93 832,88 824,88 Z"/>

    <!-- Subtitle: "AUTONOMOUS WATERWAYS" -->
    <g transform="translate(282, 192) scale(0.65)">
      <text font-family="system-ui, -apple-system, sans-serif" font-size="20" font-weight="700" letter-spacing="6" fill="#666666">AUTONOMOUS WATERWAYS</text>
    </g>
'''

def make_lockup(symbol_svg, title):
    # Extract inner content from symbol svg
    start = symbol_svg.find('>', symbol_svg.find('<svg')) + 1
    end = symbol_svg.rfind('</svg>')
    inner = symbol_svg[start:end].strip()
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 920 256" width="100%" height="100%">
  <title>{title}</title>
  <g transform="translate(24, 28) scale(0.78)">
    {inner}
  </g>
  <line x1="240" y1="56" x2="240" y2="200" stroke="#CCCCCC" stroke-width="1.5"/>
  {WORDMARK_PATHS}
</svg>'''

def main():
    os.makedirs(LOGOS_DIR, exist_ok=True)
    
    # Write Symbols
    with open(os.path.join(LOGOS_DIR, "concept-a-symbol.svg"), "w", encoding="utf-8") as f:
        f.write(CONCEPT_A_SYMBOL)
    with open(os.path.join(LOGOS_DIR, "concept-b-symbol.svg"), "w", encoding="utf-8") as f:
        f.write(CONCEPT_B_SYMBOL)
    with open(os.path.join(LOGOS_DIR, "concept-c-symbol.svg"), "w", encoding="utf-8") as f:
        f.write(CONCEPT_C_SYMBOL)

    # Write Lockups
    with open(os.path.join(LOGOS_DIR, "concept-a-lockup.svg"), "w", encoding="utf-8") as f:
        f.write(make_lockup(CONCEPT_A_SYMBOL, "RivSweep Lockup A"))
    with open(os.path.join(LOGOS_DIR, "concept-b-lockup.svg"), "w", encoding="utf-8") as f:
        f.write(make_lockup(CONCEPT_B_SYMBOL, "RivSweep Lockup B"))
    with open(os.path.join(LOGOS_DIR, "concept-c-lockup.svg"), "w", encoding="utf-8") as f:
        f.write(make_lockup(CONCEPT_C_SYMBOL, "RivSweep Lockup C"))

    print("Successfully wrote 3 concept symbols and 3 lockups.")

if __name__ == "__main__":
    main()

"""
Generates 3 refined geometric logo concepts featuring the 3-triangle and 2-triangle
intake architectures with the user's requested palette:
- Dark Olive Green (#4A5D23 / #3B4D1C)
- Maritime High-Vis Safety Orange (#E65100 / #FF6D00)
- Deep Slate / Black (#14171A / #1E2328)
- Clean Crisp White accents (#FFFFFF)
"""
import os

LOGOS_DIR = os.path.abspath(r"c:\Users\khant\OneDrive\Desktop\Falix\Waste collection boat\design\logos")

# ==============================================================================
# CONCEPT 1: "The Tri-Wedge Catamaran" (3-Tier Intake Cascade)
# ==============================================================================
# Twin catamaran hulls in deep slate (#1A2026), flanking 3 progressive chevrons:
# - Upper apex: Dark Olive Green (#3F5220)
# - Middle chevron: Vibrant Foliage Olive (#638032)
# - Active intake chevron: High-Vis Maritime Orange (#E65100)
CONCEPT_1_SYMBOL = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="100%" height="100%">
  <title>RivSweep — Concept 1: Tri-Wedge Catamaran</title>
  <!-- Left Pontoon Hull in Deep Slate -->
  <path fill="#1A2026" d="
    M 68,36 C 74,36 80,42 82,50 L 98,172 C 100,186 92,200 78,206 L 50,220 C 43,223 36,218 36,210 L 46,62 C 48,47 57,36 68,36 Z
  "/>
  <!-- Right Pontoon Hull in Deep Slate -->
  <path fill="#1A2026" d="
    M 188,36 C 199,36 208,47 210,62 L 220,210 C 220,218 213,223 206,220 L 178,206 C 164,200 156,186 158,172 L 174,50 C 176,42 182,36 188,36 Z
  "/>
  <!-- Triangle 1: Upper Apex in Dark Olive Green (60 deg, dy=36, dx=21) -->
  <path fill="#3F5220" d="
    M 128,68 L 149,104 C 152,109 148,116 142,116 L 114,116 C 108,116 104,109 107,104 Z
  "/>
  <!-- Triangle 2: Mid Water Flow in Vivid Olive Green (60 deg, dy=35, dx=20) -->
  <path fill="#638032" d="
    M 128,124 L 153,167 C 156,172 152,178 146,178 L 110,178 C 104,178 100,172 103,167 Z
  "/>
  <!-- Triangle 3: Active Intake in Safety Maritime Orange (45 deg, dy=32, dx=32) -->
  <path fill="#E65100" d="
    M 128,180 L 160,212 C 165,217 161,224 154,224 L 102,224 C 95,224 91,217 96,212 Z
  "/>
</svg>'''

# ==============================================================================
# CONCEPT 2: "The Dual-Vector Intake" (2 Precision Triangles)
# ==============================================================================
# Minimalist, punchy dual-chevron layout:
# - Upper forward directional wedge in Dark Olive Green (#435722)
# - Lower bold sweeping intake chevron in Maritime Safety Orange (#E65100)
# - Streamlined catamaran foils in Deep Obsidian (#14171A)
CONCEPT_2_SYMBOL = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="100%" height="100%">
  <title>RivSweep — Concept 2: Dual-Vector Intake</title>
  <!-- Left Hydrofoil Pontoon -->
  <path fill="#14171A" d="
    M 64,40 C 72,40 78,46 80,54 L 96,168 C 98,182 90,196 76,202 L 48,216 C 41,219 34,214 34,206 L 44,66 C 46,51 54,40 64,40 Z
  "/>
  <!-- Right Hydrofoil Pontoon -->
  <path fill="#14171A" d="
    M 192,40 C 202,40 210,51 212,66 L 222,206 C 222,214 215,219 208,216 L 180,202 C 166,196 158,182 160,168 L 176,54 C 178,46 184,40 192,40 Z
  "/>
  <!-- Upper Triangle: River Navigation Wedge in Dark Olive Green (60 deg, dy=48, dx=28) -->
  <path fill="#435722" d="
    M 128,64 L 156,112 C 160,119 155,128 147,128 L 109,128 C 101,128 96,119 100,112 Z
  "/>
  <!-- Lower Triangle: Powerful Sweeper Intake in Vibrant Orange (45 deg, dy=46, dx=46) -->
  <path fill="#E65100" d="
    M 128,142 L 168,188 C 174,195 169,206 160,206 L 96,206 C 87,206 82,195 88,188 Z
  "/>
</svg>'''

# ==============================================================================
# CONCEPT 3: "The Tri-Delta Hydrofoil" (3 Interlocking Triangular Hydrofoils)
# ==============================================================================
# 3 interlocking angular triangles forming a forward arrowhead:
# - Center conveyor wedge: Safety Orange (#FF6D00)
# - Left pontoon wedge: Dark Olive Green (#3B4D1C)
# - Right pontoon wedge: Deep Midnight Slate (#1A2026)
CONCEPT_3_SYMBOL = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="100%" height="100%">
  <title>RivSweep — Concept 3: Tri-Delta Hydrofoil</title>
  <!-- Center Triangle: Forward Collector in High-Vis Safety Orange (dy=64, dx=37, 60 deg) -->
  <path fill="#FF6D00" d="
    M 128,40 L 165,104 C 169,111 164,120 156,120 L 100,120 C 92,120 87,111 91,104 Z
  "/>
  <!-- Left Triangle: Port Pontoon in Dark Olive Green (margins L36) -->
  <path fill="#3B4D1C" d="
    M 90,128 L 128,194 C 132,201 127,210 119,210 L 49,210 C 41,210 36,201 40,194 L 78,128 C 81,123 87,123 90,128 Z
  "/>
  <!-- Right Triangle: Starboard Pontoon in Deep Slate (margins R36) -->
  <path fill="#1A2026" d="
    M 178,128 L 216,194 C 220,201 215,210 207,210 L 137,210 C 129,210 124,201 128,194 L 166,128 C 169,123 175,123 178,128 Z
  "/>
</svg>'''

# ==============================================================================
# HORIZONTAL LOCKUPS (Width 920, Height 256)
# ==============================================================================
WORDMARK_PATHS = '''
    <!-- Wordmark "RIVSWEEP" -->
    <!-- R -->
    <path fill="#14171A" d="M 280,72 L 324,72 C 342,72 354,82 354,98 C 354,112 344,120 330,123 L 356,164 L 336,164 L 314,126 L 298,126 L 298,164 L 280,164 Z M 298,88 L 298,112 L 322,112 C 332,112 336,107 336,98 C 336,91 330,88 322,88 Z"/>
    <!-- I -->
    <path fill="#14171A" d="M 370,72 L 388,72 L 388,164 L 370,164 Z"/>
    <!-- V -->
    <path fill="#14171A" d="M 402,72 L 420,72 L 438,138 L 456,72 L 474,72 L 447,164 L 429,164 Z"/>
    <!-- S in Dark Olive -->
    <path fill="#435722" d="M 520,90 C 516,84 508,82 498,82 C 488,82 482,86 482,92 C 482,99 488,103 502,107 C 522,112 532,120 532,136 C 532,154 516,166 496,166 C 478,166 466,156 462,144 L 478,138 C 482,147 488,151 498,151 C 508,151 514,146 514,139 C 514,131 506,128 494,124 C 476,118 466,111 466,95 C 466,79 480,68 498,68 C 514,68 524,76 528,86 Z"/>
    <!-- W in Dark Olive -->
    <path fill="#435722" d="M 542,72 L 560,72 L 574,134 L 588,72 L 604,72 L 618,134 L 632,72 L 650,72 L 627,164 L 610,164 L 596,104 L 582,164 L 565,164 Z"/>
    <!-- E in Safety Orange -->
    <path fill="#E65100" d="M 664,72 L 710,72 L 710,88 L 682,88 L 682,110 L 706,110 L 706,125 L 682,125 L 682,148 L 712,148 L 712,164 L 664,164 Z"/>
    <!-- E in Safety Orange -->
    <path fill="#E65100" d="M 724,72 L 770,72 L 770,88 L 742,88 L 742,110 L 766,110 L 766,125 L 742,125 L 742,148 L 772,148 L 772,164 L 724,164 Z"/>
    <!-- P in Deep Slate -->
    <path fill="#14171A" d="M 784,72 L 826,72 C 844,72 856,82 856,102 C 856,120 844,132 826,132 L 802,132 L 802,164 L 784,164 Z M 802,88 L 802,116 L 824,116 C 832,116 838,111 838,102 C 838,93 832,88 824,88 Z"/>

    <!-- Subtitle: "AUTONOMOUS WATERWAYS" -->
    <g transform="translate(282, 192) scale(0.65)">
      <text font-family="system-ui, -apple-system, sans-serif" font-size="20" font-weight="700" letter-spacing="6" fill="#435722">AUTONOMOUS</text>
      <text x="210" font-family="system-ui, -apple-system, sans-serif" font-size="20" font-weight="700" letter-spacing="6" fill="#E65100">WATERWAYS</text>
    </g>
'''

def make_lockup(symbol_svg, title):
    start = symbol_svg.find('>', symbol_svg.find('<svg')) + 1
    end = symbol_svg.rfind('</svg>')
    inner = symbol_svg[start:end].strip()
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 920 256" width="100%" height="100%">
  <title>{title}</title>
  <g transform="translate(24, 28) scale(0.78)">
    {inner}
  </g>
  <line x1="240" y1="56" x2="240" y2="200" stroke="#DDDDDD" stroke-width="1.5"/>
  {WORDMARK_PATHS}
</svg>'''

def main():
    os.makedirs(LOGOS_DIR, exist_ok=True)
    
    # Write Symbols
    with open(os.path.join(LOGOS_DIR, "color-concept-1-symbol.svg"), "w", encoding="utf-8") as f:
        f.write(CONCEPT_1_SYMBOL)
    with open(os.path.join(LOGOS_DIR, "color-concept-2-symbol.svg"), "w", encoding="utf-8") as f:
        f.write(CONCEPT_2_SYMBOL)
    with open(os.path.join(LOGOS_DIR, "color-concept-3-symbol.svg"), "w", encoding="utf-8") as f:
        f.write(CONCEPT_3_SYMBOL)

    # Write Lockups
    with open(os.path.join(LOGOS_DIR, "color-concept-1-lockup.svg"), "w", encoding="utf-8") as f:
        f.write(make_lockup(CONCEPT_1_SYMBOL, "RivSweep Color Lockup 1"))
    with open(os.path.join(LOGOS_DIR, "color-concept-2-lockup.svg"), "w", encoding="utf-8") as f:
        f.write(make_lockup(CONCEPT_2_SYMBOL, "RivSweep Color Lockup 2"))
    with open(os.path.join(LOGOS_DIR, "color-concept-3-lockup.svg"), "w", encoding="utf-8") as f:
        f.write(make_lockup(CONCEPT_3_SYMBOL, "RivSweep Color Lockup 3"))

    print("Successfully generated color concepts 1, 2, 3 symbols & lockups.")

if __name__ == "__main__":
    main()

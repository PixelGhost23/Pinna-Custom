"""Auralis brand asset generator. One geometry definition drives every output.

Approved direction: A (Aperture Precision) geometry, finished as D (machined).
"""
import json, math, os, shutil

import uharfbuzz as hb
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont

OUT = '/home/user/Pinna-Custom/brand/auralis'
SCR = '/tmp/claude-0/s/662258416770/scratchpad'
FONT = SCR + '/font/InterTight-400.ttf'
FONT_LICENSE = SCR + '/font/package/LICENSE'

# ── Geometry · 100-unit grid ─────────────────────────────────────────────
CX, CY = 50.0, 50.0
R_OUT, R_IN = 34.0, 19.0          # arc centreline radii (concentric)
OPEN = 100.0                       # opening of each arc, degrees
SW = 7.5                           # stroke width = the module "s"
H = SW / 2
BEAD_X, BEAD_R = 49.5, 6.2         # bead nudged 0.5 left for optical balance
OUT_S, OUT_E = -OPEN / 2, OPEN / 2            # outer arc opens to the right
IN_S, IN_E = 180 + OPEN / 2, 180 - OPEN / 2   # inner arc opens to the left


def f(v):
    s = f'{v:.3f}'.rstrip('0').rstrip('.')
    return '0' if s in ('-0', '') else s


def pt(r, deg):
    a = math.radians(deg)
    return CX + r * math.cos(a), CY + r * math.sin(a)


def P(p):
    return f'{f(p[0])} {f(p[1])}'


def arc_center(r, a, b, sweep):
    return f'M{P(pt(r, a))} A{f(r)} {f(r)} 0 1 {sweep} {P(pt(r, b))}'


def arc_outline(r, a, b, sweep):
    """Stroke-to-outline for a round-capped arc. Caps share the arc's sweep."""
    ro, ri = r + H, r - H
    return (f'M{P(pt(ro, a))} A{f(ro)} {f(ro)} 0 1 {sweep} {P(pt(ro, b))} '
            f'A{f(H)} {f(H)} 0 0 {sweep} {P(pt(ri, b))} '
            f'A{f(ri)} {f(ri)} 0 1 {1 - sweep} {P(pt(ri, a))} '
            f'A{f(H)} {f(H)} 0 0 {sweep} {P(pt(ro, a))} Z')


OUTER_C = arc_center(R_OUT, OUT_S, OUT_E, 0)
INNER_C = arc_center(R_IN, IN_S, IN_E, 1)
OUTER = arc_outline(R_OUT, OUT_S, OUT_E, 0)
INNER = arc_outline(R_IN, IN_S, IN_E, 1)

BX0, BY0 = CX - R_OUT - H, CY - R_OUT - H
BX1, BY1 = pt(R_OUT, OUT_S)[0] + H, CY + R_OUT + H
BW, BH = BX1 - BX0, BY1 - BY0
SYM_VB = f'{f(BX0)} {f(BY0)} {f(BW)} {f(BH)}'

# ── Colour ──────────────────────────────────────────────────────────────
C = {
    'graphite900': '#121417', 'graphite700': '#2C3136', 'graphite500': '#5C656D',
    'aluminium50': '#F4F6F7', 'aluminium200': '#E8EAEC', 'aluminium400': '#C2C8CE',
    'ink': '#ECEEF0', 'cyan': '#5BD3E3', 'cyanDeep': '#087482',
}


def lum(hx):
    r, g, b = (int(hx[i:i + 2], 16) / 255 for i in (1, 3, 5))
    lin = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)


def contrast(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return round((la + 0.05) / (lb + 0.05), 2)


# ── Wordmark (Inter Tight Regular, outlined) ─────────────────────────────
TT = TTFont(FONT)
GS = TT.getGlyphSet()
UPM = TT['head'].unitsPerEm
TRACK = 0.01 * UPM
L_HEIGHT = 42.0                    # height of "l" in grid units
GAP = 3 * SW                       # symbol → wordmark
_bp = BoundsPen(GS); GS['l'].draw(_bp)
K = L_HEIGHT / _bp.bounds[3]
BASE = CY + L_HEIGHT / 2           # ascender band centred on the symbol centre


def wordmark(x_start):
    font = hb.Font(hb.Face(hb.Blob.from_file_path(FONT)))
    buf = hb.Buffer(); buf.add_str('auralis'); buf.guess_segment_properties()
    hb.shape(font, buf, {'kern': True, 'liga': False})
    order = TT.getGlyphOrder()
    glyphs, x = [], 0.0
    for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
        glyphs.append((order[info.codepoint], x + pos.x_offset))
        x += pos.x_advance + TRACK
    b0 = BoundsPen(GS); GS[glyphs[0][0]].draw(b0)
    x0 = x_start - b0.bounds[0] * K
    paths, xmax = [], 0
    for name, gx in glyphs:
        sp = SVGPathPen(GS, ntos=f)
        GS[name].draw(TransformPen(sp, (K, 0, 0, -K, x0 + gx * K, BASE)))
        paths.append(sp.getCommands())
        bb = BoundsPen(GS); GS[name].draw(bb)
        if bb.bounds: xmax = max(xmax, x0 + (gx + bb.bounds[2]) * K)
    return ' '.join(paths), xmax


WORD_D, WORD_X1 = wordmark(BX1 + GAP)
LOCK_VB = f'{f(BX0)} {f(BY0)} {f(WORD_X1 - BX0)} {f(BH)}'
LOCK_RATIO = (WORD_X1 - BX0) / BH

# ── SVG builders ────────────────────────────────────────────────────────
HDR = '<?xml version="1.0" encoding="UTF-8"?>\n'


def symbol_flat(arcs, bead):
    return (f'<path d="{OUTER}" fill="{arcs}"/>\n<path d="{INNER}" fill="{arcs}"/>\n'
            f'<circle cx="{f(BEAD_X)}" cy="{f(CY)}" r="{f(BEAD_R)}" fill="{bead}"/>')


def svg_symbol(arcs, bead, title):
    return (HDR + f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{SYM_VB}" '
            f'width="{f(BW * 8)}" height="{f(BH * 8)}">\n<title>{title}</title>\n'
            + symbol_flat(arcs, bead) + '\n</svg>\n')


def svg_lockup(arcs, bead, word, title):
    return (HDR + f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{LOCK_VB}" '
            f'width="{f((WORD_X1 - BX0) * 8)}" height="{f(BH * 8)}">\n<title>{title}</title>\n'
            + symbol_flat(arcs, bead) + f'\n<path d="{WORD_D}" fill="{word}"/>\n</svg>\n')


ICON = {
    'light': dict(bg=('#F6F7F8', '#D5DADE'), brush=0.075, brushTone=0.0,
                  arcs=[(0, '#3C434A'), (0.55, '#1D2125'), (1, '#121417')], shadow=0.2,
                  bead=[(0, '#A2E9F2'), (0.55, '#5BD3E3'), (1, '#43BACB')], beadEdge='#2C9FB0'),
    'dark': dict(bg=('#2B3035', '#0E1013'), brush=0.07, brushTone=1.0,
                 arcs=[(0, '#FFFFFF'), (0.42, '#C5CBD1'), (0.7, '#E9ECEE'), (1, '#AEB5BC')], shadow=0.5,
                 bead=[(0, '#A2E9F2'), (0.55, '#5BD3E3'), (1, '#43BACB')], beadEdge=None),
    'tinted': dict(bg=('#0B0B0B', '#000000'), brush=0, brushTone=0,
                   arcs=[(0, '#DADADA'), (1, '#B4B4B4')], shadow=0,
                   bead=[(0, '#FFFFFF'), (1, '#FFFFFF')], beadEdge=None),
}
SCALE = 8.0
OX = 512 - CX * SCALE + 12        # +12 px optical offset: the open side reads lighter
OY = 512 - CY * SCALE


def stops(lst):
    return ''.join(f'<stop offset="{o}" stop-color="{c}"/>' for o, c in lst)


def icon_body(kind, p=''):
    s = ICON[kind]
    d = [f'<linearGradient id="{p}bg" x1="0" y1="0" x2="0" y2="1024" gradientUnits="userSpaceOnUse">'
         f'<stop offset="0" stop-color="{s["bg"][0]}"/><stop offset="1" stop-color="{s["bg"][1]}"/></linearGradient>',
         f'<linearGradient id="{p}arc" x1="{f(BX0)}" y1="{f(BY0)}" x2="{f(BX1)}" y2="{f(BY1)}" gradientUnits="userSpaceOnUse">{stops(s["arcs"])}</linearGradient>',
         f'<radialGradient id="{p}bead" cx="0.38" cy="0.34" r="0.72">{stops(s["bead"])}</radialGradient>']
    body = [f'<rect id="{p}background" width="1024" height="1024" fill="url(#{p}bg)"/>']
    if s['brush']:
        t = s['brushTone']
        d.append(f'<filter id="{p}brush" x="0" y="0" width="1024" height="1024" filterUnits="userSpaceOnUse">'
                 '<feTurbulence type="fractalNoise" baseFrequency="0.0022 0.62" numOctaves="2" seed="11"/>'
                 f'<feColorMatrix type="matrix" values="0 0 0 0 {t}  0 0 0 0 {t}  0 0 0 0 {t}  0.9 0 0 0 -0.32"/></filter>')
        body.append(f'<rect id="{p}brushed-grain" width="1024" height="1024" filter="url(#{p}brush)" opacity="{s["brush"]}"/>')
    if s['shadow']:
        d.append(f'<filter id="{p}depth" x="-20%" y="-20%" width="140%" height="140%">'
                 f'<feDropShadow dx="0" dy="0.7" stdDeviation="0.8" flood-color="#000" flood-opacity="{s["shadow"]}"/></filter>')
    flt = f' filter="url(#{p}depth)"' if s['shadow'] else ''
    edge = f' stroke="{s["beadEdge"]}" stroke-width="0.35" stroke-opacity="0.7"' if s['beadEdge'] else ''
    body.append(f'<g id="{p}symbol" transform="translate({f(OX)} {f(OY)}) scale({f(SCALE)})">'
                f'<g id="{p}arcs"{flt}><path d="{OUTER}" fill="url(#{p}arc)"/><path d="{INNER}" fill="url(#{p}arc)"/></g>'
                f'<circle id="{p}bead-shape" cx="{f(BEAD_X)}" cy="{f(CY)}" r="{f(BEAD_R)}" fill="url(#{p}bead)"{edge}/></g>')
    return '<defs>' + ''.join(d) + '</defs>' + ''.join(body)


def svg_icon(kind):
    return (HDR + '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">\n'
            f'<title>Auralis app icon · {kind} · 1024 master (square; iOS applies the mask)</title>\n'
            + icon_body(kind) + '\n</svg>\n')


def grid(step, colour, sw):
    return (f'<g stroke="{colour}" stroke-width="{sw}">' +
            ''.join(f'<line x1="{v}" y1="0" x2="{v}" y2="100"/><line x1="0" y1="{v}" x2="100" y2="{v}"/>'
                    for v in range(0, 101, step)) + '</g>')


def svg_master():
    gap, n = 128, 4
    W = n * 1024 + (n - 1) * gap
    parts = []
    for i, kind in enumerate(('light', 'dark', 'tinted')):
        parts.append(f'<g id="artboard-{kind}" inkscape:groupmode="layer" inkscape:label="Icon · {kind}" '
                     f'transform="translate({i * (1024 + gap)} 0)">' + icon_body(kind, kind[0]) + '</g>')
    x = 3 * (1024 + gap)
    g = ['<rect width="1024" height="1024" fill="#FFFFFF"/>',
         f'<g transform="translate({f(OX)} {f(OY)}) scale({f(SCALE)})" fill="none">',
         grid(10, '#D9DEE2', 0.1),
         f'<circle cx="50" cy="50" r="{f(R_OUT)}" stroke="#5BD3E3" stroke-width="0.15" stroke-dasharray="1 1"/>',
         f'<circle cx="50" cy="50" r="{f(R_IN)}" stroke="#5BD3E3" stroke-width="0.15" stroke-dasharray="1 1"/>',
         f'<path id="outer-arc-centreline" d="{OUTER_C}" stroke="#121417" stroke-width="{f(SW)}" stroke-linecap="round" opacity="0.85"/>',
         f'<path id="inner-arc-centreline" d="{INNER_C}" stroke="#121417" stroke-width="{f(SW)}" stroke-linecap="round" opacity="0.85"/>',
         f'<circle id="bead" cx="{f(BEAD_X)}" cy="{f(CY)}" r="{f(BEAD_R)}" fill="#5BD3E3"/>',
         '<path d="M48 50h4M50 48v4" stroke="#B3261E" stroke-width="0.2"/>',
         f'<path d="M50 50 L{P(pt(48, OUT_S))} M50 50 L{P(pt(48, OUT_E))} M50 50 L{P(pt(30, IN_S))} M50 50 L{P(pt(30, IN_E))}" stroke="#B3261E" stroke-width="0.15"/>',
         '</g>']
    parts.append(f'<g id="artboard-construction" inkscape:groupmode="layer" inkscape:label="Construction (editable strokes)" transform="translate({x} 0)">' + ''.join(g) + '</g>')
    return (HDR + f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape" '
            f'viewBox="0 0 {W} 1024" width="{W}" height="1024">\n<title>Auralis · editable master</title>\n'
            '<desc>Artboards left to right: light, dark and tinted app icons (1024, square), and the construction drawing. '
            f'Grid 100 units, scale {SCALE:g} px/unit. Outer arc r{R_OUT:g}, inner arc r{R_IN:g}, both concentric about (50,50), '
            f'each open {OPEN:g} degrees (outer to the right, inner to the left). Stroke {SW} units, round caps. '
            f'Bead r{BEAD_R} at ({BEAD_X},50). Symbol offset +12 px right of canvas centre for optical balance.</desc>\n'
            + '\n'.join(parts) + '\n</svg>\n')


def lab(x, y, t, a='start', c='#121417'):
    return (f'<text x="{f(x)}" y="{f(y)}" font-family="Helvetica, Arial, sans-serif" font-size="15" '
            f'fill="{c}" text-anchor="{a}">{t}</text>')


def svg_construction():
    s = 6.0; ox, oy = 230, 70
    T = lambda x, y: (ox + x * s, oy + y * s)
    el = ['<rect width="1060" height="760" fill="#FFFFFF"/>',
          f'<g transform="translate({ox} {oy}) scale({s})" fill="none">',
          grid(5, '#E3E7EA', 0.12),
          '<rect x="0" y="0" width="100" height="100" stroke="#C2C8CE" stroke-width="0.2"/>',
          f'<rect x="{f(BX0)}" y="{f(BY0)}" width="{f(BW)}" height="{f(BH)}" stroke="#B3261E" stroke-width="0.18" stroke-dasharray="0.8 0.8"/>',
          f'<circle cx="50" cy="50" r="{R_OUT}" stroke="#0A7F8F" stroke-width="0.18" stroke-dasharray="1 0.8"/>',
          f'<circle cx="50" cy="50" r="{R_IN}" stroke="#0A7F8F" stroke-width="0.18" stroke-dasharray="1 0.8"/>',
          f'<path d="{OUTER}" fill="#121417" fill-opacity="0.82"/><path d="{INNER}" fill="#121417" fill-opacity="0.82"/>',
          f'<circle cx="{BEAD_X}" cy="50" r="{BEAD_R}" fill="#5BD3E3"/>',
          f'<path d="M50 50 L{P(pt(46, OUT_S))} M50 50 L{P(pt(46, OUT_E))} M50 50 L{P(pt(27, IN_S))} M50 50 L{P(pt(27, IN_E))}" stroke="#B3261E" stroke-width="0.2"/>',
          '</g>']
    x, y = T(100, 50); el.append(lab(x + 14, y - 4, f'Outer arc r {R_OUT:g}', c='#0A7F8F'))
    el.append(lab(x + 14, y + 16, f'opens {OPEN:g}° to the right', c='#0A7F8F'))
    x, y = T(0, 50); el.append(lab(x - 14, y - 4, f'Inner arc r {R_IN:g}', 'end', '#0A7F8F'))
    el.append(lab(x - 14, y + 16, f'opens {OPEN:g}° to the left', 'end', '#0A7F8F'))
    x, y = T(50, 0); el.append(lab(x, y - 22, '100-unit grid · centre (50, 50) · arcs concentric', 'middle', '#5C656D'))
    x, y = T(50, 100); el.append(lab(x, y + 28, f'Stroke s = {SW} units, round caps · bead r {BEAD_R} at ({BEAD_X}, 50)', 'middle'))
    el.append(lab(x, y + 50, f'Visible bounds (red) {f(BW)} × {f(BH)} units', 'middle', '#B3261E'))
    return HDR + '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1060 760" width="1060" height="760">' + ''.join(el) + '</svg>\n'


def svg_clearspace():
    s = 4.0; m = 2 * SW
    W, Hh = (WORD_X1 - BX0 + 2 * m) * s + 80, (BH + 2 * m) * s + 80
    ox, oy = 40 - (BX0 - m) * s, 40 - (BY0 - m) * s
    el = [f'<rect width="{f(W)}" height="{f(Hh)}" fill="#FFFFFF"/>',
          f'<g transform="translate({f(ox)} {f(oy)}) scale({s})">',
          f'<rect x="{f(BX0 - m)}" y="{f(BY0 - m)}" width="{f(WORD_X1 - BX0 + 2 * m)}" height="{f(BH + 2 * m)}" fill="#5BD3E3" fill-opacity="0.14" stroke="#0A7F8F" stroke-width="0.25" stroke-dasharray="1 1"/>',
          f'<rect x="{f(BX0)}" y="{f(BY0)}" width="{f(WORD_X1 - BX0)}" height="{f(BH)}" fill="#FFFFFF"/>',
          f'<rect x="{f(BX1)}" y="{f(BY0)}" width="{f(GAP)}" height="{f(BH)}" fill="#B3261E" fill-opacity="0.10"/>',
          symbol_flat('#121417', '#5BD3E3'), f'<path d="{WORD_D}" fill="#121417"/>',
          f'<line x1="{f(BX1 + GAP)}" y1="{f(BASE)}" x2="{f(WORD_X1)}" y2="{f(BASE)}" stroke="#B3261E" stroke-width="0.2"/>',
          f'<line x1="{f(BX1 + GAP)}" y1="{f(BASE - L_HEIGHT)}" x2="{f(WORD_X1)}" y2="{f(BASE - L_HEIGHT)}" stroke="#B3261E" stroke-width="0.2"/>',
          f'<line x1="{f(BX0 - m)}" y1="50" x2="{f(WORD_X1 + m)}" y2="50" stroke="#0A7F8F" stroke-width="0.15" stroke-dasharray="1 1"/>',
          '</g>']
    return HDR + f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {f(W)} {f(Hh)}" width="{f(W)}" height="{f(Hh)}">' + ''.join(el) + '</svg>\n'


# ── Write files ─────────────────────────────────────────────────────────
def w(rel, text):
    p = os.path.join(OUT, rel); os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, 'w').write(text); return p


# Clear only generated folders; BRAND-GUIDELINES.md and tools/ are hand-maintained.
for sub in ('source', 'png', 'guidelines', 'swiftui', 'Auralis.xcassets'):
    if os.path.isdir(os.path.join(OUT, sub)): shutil.rmtree(os.path.join(OUT, sub))
FILES = {'master': w('source/auralis-master.svg', svg_master())}
for k in ICON: FILES['icon-' + k] = w(f'source/app-icon-{k}.svg', svg_icon(k))
FILES['symbol'] = w('source/auralis-symbol.svg', svg_symbol(C['graphite900'], C['cyan'], 'Auralis symbol · full colour · for light backgrounds'))
FILES['symbol-dark'] = w('source/auralis-symbol-on-dark.svg', svg_symbol(C['ink'], C['cyan'], 'Auralis symbol · full colour · for dark backgrounds'))
FILES['lockup'] = w('source/auralis-lockup-horizontal.svg', svg_lockup(C['graphite900'], C['cyan'], C['graphite900'], 'Auralis horizontal lockup · for light backgrounds'))
FILES['lockup-dark'] = w('source/auralis-lockup-horizontal-on-dark.svg', svg_lockup(C['ink'], C['cyan'], C['ink'], 'Auralis horizontal lockup · for dark backgrounds'))
MONO = {'black': '#000000', 'white': '#FFFFFF', 'graphite': C['graphite900']}
for n, c in MONO.items():
    FILES[f'mono-symbol-{n}'] = w(f'source/mono/auralis-symbol-mono-{n}.svg', svg_symbol(c, c, f'Auralis symbol · one colour · {n}'))
    FILES[f'mono-lockup-{n}'] = w(f'source/mono/auralis-lockup-mono-{n}.svg', svg_lockup(c, c, c, f'Auralis lockup · one colour · {n}'))
FILES['wordmark'] = w('source/auralis-wordmark.svg', HDR + f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{f(BX1 + GAP - 1)} {f(BASE - L_HEIGHT - 1)} {f(WORD_X1 - BX1 - GAP + 2)} {f(L_HEIGHT + 2)}"><title>Auralis wordmark (outlined Inter Tight Regular)</title><path d="{WORD_D}" fill="#121417"/></svg>\n')
FILES['construction'] = w('guidelines/construction.svg', svg_construction())
FILES['clearspace'] = w('guidelines/clear-space.svg', svg_clearspace())

tr = f'translate({f(OX)} {f(OY)}) scale({f(SCALE)})'
w('source/icon-composer-layers/01-arcs.svg', HDR + f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><g transform="{tr}"><path d="{OUTER}" fill="#121417"/><path d="{INNER}" fill="#121417"/></g></svg>\n')
w('source/icon-composer-layers/02-bead.svg', HDR + f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><g transform="{tr}"><circle cx="{f(BEAD_X)}" cy="{f(CY)}" r="{f(BEAD_R)}" fill="#5BD3E3"/></g></svg>\n')
w('source/icon-composer-layers/README.md', """# Icon Composer layers (iOS 26 and later)

Flat, transparent 1024 × 1024 layers, placed exactly as in the PNG masters.

1. Open Icon Composer and create a new icon.
2. Set the background fill:
   - Default: a linear gradient from #F6F7F8 to #D5DADE.
   - Dark: a linear gradient from #2B3035 to #0E1013.
3. Add `01-arcs.svg`, then `02-bead.svg` as a separate group so the bead can stay Signal Cyan.
4. Set the arc colour per appearance: Graphite #121417 in Default, aluminium #E3E7EA in Dark, and white in Mono/Tinted.
5. Keep specular and translucency effects at their defaults or lower. The mark should read as machined metal, not glass.

The PNG masters in `Auralis.xcassets/AppIcon.appiconset` remain the source for iOS 18 to 25.
""")
w('source/fonts/InterTight-LICENSE-OFL.txt', open(FONT_LICENSE).read())

# ── Asset catalog ───────────────────────────────────────────────────────
XC = 'Auralis.xcassets'
INFO = {'author': 'xcode', 'version': 1}
DARK = [{'appearance': 'luminosity', 'value': 'dark'}]
w(f'{XC}/Contents.json', json.dumps({'info': INFO}, indent=2) + '\n')
w(f'{XC}/AppIcon.appiconset/Contents.json', json.dumps({'images': [
    {'filename': 'AppIcon-Light.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'},
    {'appearances': DARK, 'filename': 'AppIcon-Dark.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'},
    {'appearances': [{'appearance': 'luminosity', 'value': 'tinted'}], 'filename': 'AppIcon-Tinted.png', 'idiom': 'universal', 'platform': 'ios', 'size': '1024x1024'}],
    'info': INFO}, indent=2) + '\n')


def imageset(name, light, dark=None, template=False):
    imgs = [{'filename': os.path.basename(FILES[light]), 'idiom': 'universal'}]
    if dark: imgs.append({'appearances': DARK, 'filename': os.path.basename(FILES[dark]), 'idiom': 'universal'})
    props = {'preserves-vector-representation': True}
    if template: props['template-rendering-intent'] = 'template'
    w(f'{XC}/{name}.imageset/Contents.json', json.dumps({'images': imgs, 'info': INFO, 'properties': props}, indent=2) + '\n')
    for k in [light] + ([dark] if dark else []):
        shutil.copy(FILES[k], os.path.join(OUT, XC, f'{name}.imageset', os.path.basename(FILES[k])))


imageset('AuralisSymbol', 'symbol', 'symbol-dark')
imageset('AuralisSymbolTemplate', 'mono-symbol-black', template=True)
imageset('AuralisLockup', 'lockup', 'lockup-dark')


def comp(hx):
    return {'alpha': '1.000', 'blue': '0x' + hx[5:7], 'green': '0x' + hx[3:5], 'red': '0x' + hx[1:3]}


def colorset(name, any_, dark=None):
    cs = [{'color': {'color-space': 'srgb', 'components': comp(any_)}, 'idiom': 'universal'}]
    if dark: cs.append({'appearances': DARK, 'color': {'color-space': 'srgb', 'components': comp(dark)}, 'idiom': 'universal'})
    w(f'{XC}/{name}.colorset/Contents.json', json.dumps({'colors': cs, 'info': INFO}, indent=2) + '\n')


colorset('SignalCyan', C['cyan'])
colorset('AccentCyan', C['cyanDeep'], C['cyan'])
colorset('BrandGraphite', C['graphite900'])
colorset('BrandAluminium', C['aluminium200'])
colorset('BrandInk', C['graphite900'], C['ink'])

# ── SwiftUI native mark ─────────────────────────────────────────────────
w('swiftui/AuralisMark.swift', f'''import SwiftUI

/// The Auralis symbol drawn natively from the approved geometry (100-unit grid).
/// Use the `AuralisSymbol` asset for static placements; use this view where the
/// mark must scale freely or animate.
struct AuralisMark: View {{
    var arcColor: Color = Color("BrandInk")
    var beadColor: Color = Color("SignalCyan")

    var body: some View {{
        Canvas {{ context, size in
            // Fit the visible bounds ({f(BW)} × {f(BH)} units) into the frame.
            let unit = min(size.width / {f(BW)}, size.height / {f(BH)})
            let originX = (size.width - {f(BW)} * unit) / 2 - {f(BX0)} * unit
            let originY = (size.height - {f(BH)} * unit) / 2 - {f(BY0)} * unit
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {{
                CGPoint(x: originX + x * unit, y: originY + y * unit)
            }}
            let centre = point({f(CX)}, {f(CY)})
            let stroke = StrokeStyle(lineWidth: {SW} * unit, lineCap: .round)

            // Outer arc: radius {R_OUT:g}, open {OPEN:g}° to the right.
            var outer = Path()
            outer.addArc(center: centre, radius: {R_OUT:g} * unit,
                         startAngle: .degrees({OUT_E:g}), endAngle: .degrees({360 + OUT_S:g}), clockwise: false)
            // Inner arc: radius {R_IN:g}, open {OPEN:g}° to the left.
            var inner = Path()
            inner.addArc(center: centre, radius: {R_IN:g} * unit,
                         startAngle: .degrees({IN_S:g}), endAngle: .degrees({IN_E + 360:g}), clockwise: false)
            context.stroke(outer, with: .color(arcColor), style: stroke)
            context.stroke(inner, with: .color(arcColor), style: stroke)

            let r = {BEAD_R} * unit
            let bead = point({f(BEAD_X)}, {f(CY)})
            context.fill(Path(ellipseIn: CGRect(x: bead.x - r, y: bead.y - r, width: r * 2, height: r * 2)),
                         with: .color(beadColor))
        }}
        .aspectRatio({f(BW)} / {f(BH)}, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Auralis")
    }}
}}

#Preview {{
    HStack(spacing: 32) {{
        AuralisMark().frame(height: 120)
        AuralisMark(arcColor: .primary, beadColor: .primary).frame(height: 29)
    }}
    .padding()
}}
''')

CONTRAST = {
    'Graphite 900 on Aluminium 200': contrast(C['graphite900'], C['aluminium200']),
    'Ink on Graphite 900': contrast(C['ink'], C['graphite900']),
    'Signal Cyan on Graphite 900': contrast(C['cyan'], C['graphite900']),
    'Cyan Deep on Aluminium 50': contrast(C['cyanDeep'], C['aluminium50']),
    'Signal Cyan on Aluminium 50': contrast(C['cyan'], C['aluminium50']),
}
TOKENS = {
    'geometry': {'grid': 100, 'centre': [CX, CY], 'outerRadius': R_OUT, 'innerRadius': R_IN, 'openingDegrees': OPEN,
                 'outerOpensTo': 'right', 'innerOpensTo': 'left', 'stroke': SW, 'caps': 'round',
                 'bead': {'cx': BEAD_X, 'cy': CY, 'r': BEAD_R},
                 'visibleBounds': {'x': round(BX0, 3), 'y': round(BY0, 3), 'w': round(BW, 3), 'h': round(BH, 3)},
                 'appIcon': {'canvas': 1024, 'pxPerUnit': SCALE, 'opticalOffsetX': 12}},
    'lockup': {'gap': GAP, 'lHeight': L_HEIGHT, 'baseline': BASE, 'font': 'Inter Tight Regular, outlined, tracking +10',
               'aspectRatio': round(LOCK_RATIO, 4)},
    'clearSpace': 2 * SW,
    'minimumSize': {'symbolHeightPx': 16, 'symbolHeightMm': 5, 'lockupHeightPx': 24, 'lockupHeightMm': 7},
    'colour': C, 'contrast': CONTRAST,
}
w('brand-tokens.json', json.dumps(TOKENS, indent=2) + '\n')
json.dump({'files': FILES, 'lockRatio': LOCK_RATIO, 'contrast': CONTRAST, 'bounds': [BX0, BY0, BW, BH],
           'wordX1': WORD_X1, 'gap': GAP}, open(SCR + '/brandgen/meta.json', 'w'), indent=1)
print('bounds', SYM_VB, '| lock ratio', round(LOCK_RATIO, 3), '| contrast', CONTRAST)

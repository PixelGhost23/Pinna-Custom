# Auralis brand mark: usage guidelines

Approved direction: **Aperture Precision geometry, with a machined aluminium finish** (Gate 2, options A and D).
Status: the icon and brand mark are final. The name "Auralis" is still provisional until trademark clearance.
Descriptor: *Companion for Galaxy Buds4 Pro*. Auralis is independent of Samsung. It is built on [Pinna](https://github.com/ZASAonSK/Pinna) by ZASAonSK (MIT License).

---

## 1. Geometry

Everything is drawn on a **100 × 100 unit grid**. The module **s** is the stroke width, 7.5 units.

| Element | Value |
|---|---|
| Centre | (50, 50). Both arcs are concentric. |
| Outer arc | Centreline radius **34**. Opening **100°**, centred on 0°, so it opens to the **right**. |
| Inner arc | Centreline radius **19**. Opening **100°**, centred on 180°, so it opens to the **left**. |
| Stroke | **7.5** units (s), round caps |
| Bead | Radius **6.2**, centred at **(49.5, 50)**. It sits 0.5 units left of centre for optical balance. |
| Visible bounds | x 12.25 to 75.605, y 12.25 to 87.75, so **63.355 × 75.5** units |
| Arc end points | Outer (71.855, 23.954) to (71.855, 76.046). Inner (37.787, 35.445) to (37.787, 64.555). |

The two arcs open in opposite directions. That asymmetry is the identity, so never mirror it, rotate it or make it symmetrical.
Construction drawing: `guidelines/construction.svg`. Machine-readable values: `brand-tokens.json`.

### App icon placement
- 1024 × 1024 canvas at **8 px per unit**, so the stroke is 60 px and the symbol is 604 px tall (59 % of the canvas).
- The symbol centre sits **12 px right** of the canvas centre. The open right side reads lighter, so this offset balances it.
- The canvas is square and full-bleed. iOS applies the corner mask, so never pre-round the corners or add transparency.

## 2. Finish (app icon only)

| | Light | Dark | Tinted |
|---|---|---|---|
| Background | Brushed aluminium, #F6F7F8 to #D5DADE, horizontal grain at 7.5 % | Brushed graphite, #2B3035 to #0E1013, grain at 7 % | #0B0B0B to #000000, no grain |
| Arcs | Graphite, #3C434A to #121417 | Machined aluminium, #FFFFFF, #C5CBD1, #E9ECEE, #AEB5BC | Grey, #DADADA to #B4B4B4 |
| Depth | 0.7-unit drop shadow at 20 % | 0.7-unit drop shadow at 50 % | none |
| Bead | Signal Cyan **#5BD3E3**, a subtle polish highlight and a 0.35-unit edge | Signal Cyan #5BD3E3, subtle polish | White, the brightest element, so the system tint reads it as the accent |

There's no glow, outer bevel or specular streak. The material comes only from the grain and the gentle gradients.
Everything outside the app icon (symbol, lockup, in-app use) is **flat colour**.

## 3. Colour

| Token | Hex | Use |
|---|---|---|
| Graphite 900 | #121417 | Mark and wordmark on light backgrounds, dark surfaces |
| Graphite 700 | #2C3136 | Dark icon background top |
| Aluminium 50 | #F4F6F7 | Light surfaces |
| Aluminium 200 | #E8EAEC | Light brand surface |
| Ink | #ECEEF0 | Mark and wordmark on dark backgrounds |
| **Signal Cyan** | **#5BD3E3** | The bead. Accent on dark backgrounds. |
| Cyan Deep | #087482 | Accent text and controls on light backgrounds |

Contrast, measured as WCAG 2.x ratios:

| Pair | Ratio |
|---|---|
| Graphite 900 on Aluminium 200 | 15.3:1 |
| Ink on Graphite 900 | 15.9:1 |
| Signal Cyan on Graphite 900 | 10.4:1 |
| Cyan Deep on Aluminium 50 | 5.1:1 |
| Signal Cyan on Aluminium 50 | 1.6:1 |

Because Signal Cyan is only 1.6:1 on light backgrounds, it is used **only for the bead**, never for text or for meaning on its own. In light UI, accents use Cyan Deep.

In the asset catalog:
- `SignalCyan` is #5BD3E3.
- `AccentCyan` is #087482 in light mode and #5BD3E3 in dark mode.
- `BrandGraphite` is #121417.
- `BrandAluminium` is #E8EAEC.
- `BrandInk` is #121417 in light mode and #ECEEF0 in dark mode.

Cyan Deep was #0A7F8F during exploration. It was darkened because that value measured 4.36:1, under the AA minimum.

## 4. Wordmark and lockup

- **Wordmark:** "auralis", always lowercase. Set in **Inter Tight Regular** with tracking +10, then converted to outlines. Inter Tight uses the SIL Open Font License; a copy is in `source/fonts/`. SF Pro is not used because Apple's licence doesn't allow it in logos. In app UI, text stays in SF Pro.
- **Size:** the height of the "l" is **42 units**, 56 % of the symbol's visible height.
- **Vertical alignment:** the band from the baseline to the ascender is centred on the symbol centre (y = 50), with the baseline at y = 71.
- **Gap** between the symbol and the wordmark: **3 s = 22.5 units**.
- **Proportions:** the lockup is **3.245 : 1** (width : height).
- **Lockup only:** the wordmark never appears without the symbol beside it, except for legal or text-only contexts, where the name is set as live text.

## 5. Clear space

Keep clear space of **2 s (15 units)** on every side of the visible bounds, for both the symbol and the lockup.
At a symbol height of 64 px, that is about 13 px. See `guidelines/clear-space.svg`.

## 6. Minimum sizes

| Asset | Screen | Print |
|---|---|---|
| Symbol | 16 px tall | 5 mm |
| Lockup | 24 px tall | 7 mm |
| App icon | Use the 1024 masters only. iOS derives every size down to 29 pt Settings and 40 pt Spotlight. | |

Below 24 px, use the symbol alone. Below 16 px, don't use the mark: use the app name as text.

## 7. Variations

| Use | File |
|---|---|
| Light backgrounds | `auralis-symbol.svg`, `auralis-lockup-horizontal.svg` (Graphite with a cyan bead) |
| Dark backgrounds | `*-on-dark.svg` (Ink with a cyan bead) |
| One colour | `source/mono/*-mono-{black,white,graphite}.svg`. The bead takes the same colour; use these for embossing, engraving, fax, single-ink print and system template rendering. |
| SwiftUI template | `AuralisSymbolTemplate` imageset (renders in the foreground style) |

## 8. Don't

- Don't redraw, re-space or re-proportion the arcs, or close either opening.
- Don't rotate or mirror the mark. The outer arc always opens to the right.
- Don't recolour the bead in full-colour use, or make it any colour except the mark colour in one-colour use.
- Don't add glow, outer bevel, gloss streaks, outlines or a waveform.
- Don't put the full-colour mark on busy imagery. Use a one-colour version on a solid area.
- Don't place text inside the app icon, or use Samsung marks, the word "Galaxy" or earbud imagery in the icon.
- Don't pre-mask the app icon or add transparency to the 1024 masters.

## 9. Files

```
brand/auralis/
  BRAND-GUIDELINES.md          this document
  brand-tokens.json            geometry, spacing, sizes, colours, contrast
  source/
    auralis-master.svg         editable master: light, dark, tinted artboards and a construction artboard (live strokes)
    app-icon-{light,dark,tinted}.svg
    auralis-symbol.svg         standalone symbol, outlined, tight bounds
    auralis-symbol-on-dark.svg
    auralis-lockup-horizontal.svg / -on-dark.svg
    auralis-wordmark.svg       outlined wordmark only (for layout work; don't use it alone)
    mono/                      one-colour symbol and lockup: black, white, graphite
    icon-composer-layers/      flat layers for Icon Composer (iOS 26 and later)
    fonts/                     Inter Tight OFL licence
  png/
    app-icon/                  AppIcon-{Light,Dark,Tinted}-1024.png (sRGB, opaque, square)
    symbol/, lockup/, mono/    transparent PNGs (symbol 1024 px tall, lockup 512 px tall)
  Auralis.xcassets/            AppIcon (light, dark, tinted), AuralisSymbol, AuralisSymbolTemplate,
                               AuralisLockup (vector SVGs that keep their vector data), 5 colour sets
  swiftui/AuralisMark.swift    native SwiftUI drawing of the mark from the same geometry
  guidelines/                  construction and clear-space drawings
  tools/                       the generator that produced all of the above
```

`tools/generate_brand_assets.py` needs `fonttools`, `brotli` and `uharfbuzz`, plus the Inter Tight 400 TTF; edit `OUT`/`SCR` at the top. It rebuilds the generated folders (`source`, `png`, `guidelines`, `swiftui`, `Auralis.xcassets`) and leaves this document and `tools/` alone. Render the PNGs again afterwards with `tools/render_png.js`, which uses Playwright.

### Adding to the app later (not done yet)
- Copy the `.imageset` and `.colorset` folders and the `AppIcon.appiconset` into the app's `Assets.xcassets`, replacing the existing `AppIcon`.
- `project.yml` already compiles `Assets.xcassets`, so no project change is needed.
- Use `Image("AuralisSymbol")`, `Image("AuralisSymbolTemplate")` or `AuralisMark()`, and `Color("AccentCyan")`.
- Add the About-screen credit: "Built on Pinna by ZASAonSK · MIT License".

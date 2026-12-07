# Icon Composer layers (iOS 26 and later)

Flat, transparent 1024 × 1024 layers, placed exactly as in the PNG masters.

1. Open Icon Composer and create a new icon.
2. Set the background fill:
   - Default: a linear gradient from #F6F7F8 to #D5DADE.
   - Dark: a linear gradient from #2B3035 to #0E1013.
3. Add `01-arcs.svg`, then `02-bead.svg` as a separate group so the bead can stay Signal Cyan.
4. Set the arc colour per appearance: Graphite #121417 in Default, aluminium #E3E7EA in Dark, and white in Mono/Tinted.
5. Keep specular and translucency effects at their defaults or lower. The mark should read as machined metal, not glass.

The PNG masters in `Auralis.xcassets/AppIcon.appiconset` remain the source for iOS 18 to 25.

# Provenance

This folder is an unmodified copy of `brand/auralis/` from branch `claude/vibrant-galileo-6opsh5`
at commit `81bcded` ("Add approved Auralis brand mark assets"). That branch remains the source of
truth for the brand; this copy keeps the design package self-contained.

The finished assets (`source/*.svg`, `png/`, `Auralis.xcassets/`, `guidelines/`) need nothing else.

`tools/generate_brand_assets.py` is the script that produced them. It still points at the
temporary folder it ran in (`SCR` near the top) for the Inter Tight 400 TTF used to outline the
wordmark. To re-run it, download Inter Tight (SIL OFL; licence in `source/fonts/`), then set
`SCR` to a working folder that contains `font/InterTight-400.ttf`, `font/package/LICENSE` and an empty `brandgen/` folder.
Re-running is not needed to use the assets.

# Project status

The MVP is ready for feedback. The seed 42 opening supports FIRE and STONE, and a browser player can place towers, inspect mechanics, spell board words, clear waves, and restart.

- Verified with Godot 4.7.1 and Python unit checks. The representative generated-catalog replay won wave 10 with 20 core HP. A run with no defenses lost on wave 3.
- Exported single-thread WebAssembly and checked Chromium over local HTTP under /web/. The browser placed FIRE and STONE, cleared wave 1, refilled the rack and restarted with cross-origin isolation disabled. No browser errors were reported.
- The CPU pipeline validated all 598 entries and regenerated the catalog and report byte for byte from caches. The BLIZZARD inspector was exercised.
- Remaining validation is human balance feedback and broader desktop browser coverage. The nearest-target policy and shared seed are intentional MVP choices. HARPOON uses Pierce. A dedicated pull mechanic can be considered after playtesting.

The rack now reserves tiles during keyboard composition without a text box. HOT and ROT were added as curated WordNet entries. Broader vocabulary expansion remains a separate balance decision.

The game is now named wordcraft. The board uses dotted corners and text glyphs for tracks, towers, enemies, the core, and attacks. The draft row is blank until tiles are pulled and centers the letters as the word grows.

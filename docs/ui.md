# UI conventions

Wordcraft uses terminal typography for information, Scrabble-like tiles for composition, and roguelike glyphs for the board. Keep the canvas dark and flat, use single-pixel rules between regions, and reserve the largest board glyphs for towers and enemies.

- Draw routes as continuous tracks with chevrons for direction, a hollow junction, and a boxed core. Grid intersections stay subdued. Use solid amber guides for recognized board words, dashed guides for placement previews, and a dot where two recognized words share a tower.
- Keep palette roles in `src/ui_theme.gd`. Ordinary physical towers use neutral ink. Specialist effects, delivery, and projectile modifiers supply tower color. Mint marks actions and placement, amber marks board words, and coral signals danger and invalid drafts. Pair colors with text, shapes, or line patterns.
- Draw persistent fields as faint footprints beneath the track. Lightning jumps use zigzag lines, splash uses concentric rings, and displacement uses a dashed arrow. Status marks under enemies remain individually visible when several effects overlap.
- Show rack letters on bordered tiles with lower-right Scrabble values. Reserved slots remain visible while their tiles are in the draft. Clicking a draft tile returns it. Shuffling changes only display order. The draft explains whether it can be placed.
- Put the tower name, score, and delivery above aligned combat metrics. Give mechanics plain-language descriptions with units. Use containers for the header, rack, inspector, and controls, and allow the inspector to scroll. Keep board geometry in board-local coordinates.
- A valid draft previews placement over a free cell and upgrades over a tower. Click the tower to enable three slot buttons. Hover or focus a slot to see the resulting change, then activate Add or Replace to spend the draft tiles. The board glyph continues to show the base word's initial.

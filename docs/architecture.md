# Architecture

The Godot scene translates input into session commands and draws state. The session coordinates rack, lexicon, occupancy and combat. The catalog is generated offline and shipped as static data.

```text
input → session validation → rack and board → board words → enchantments
fixed tick → wave spawn → targeting and delivery → effects → core and outcome
offline sources → semantic classification → versioned JSON → lexicon
```

Definitions are read-only in use. Runtime towers own their cooldown, while combat owns enemies and timed status state. Presentation reads the resulting state each frame.

`GameSession` owns the rack, rectangular grid and its occupancy. A tower's dictionary contains its cell, catalog definition, current bonuses and cooldown. `Combat` takes an ordered tower list and two unit-spaced paths. Its score-to-stats calculation is shared by attack execution and inspection. Only the session replenishes the rack on entering another build phase. The presentation drives one or two 1/60-second steps per physics tick.

`board_words.gd` derives ordered member cells and bonus descriptors. Session placement rescans only the affected row and column, then rebuilds every tower's bonuses from current descriptors. Hover preview scans a copy of occupancy and leaves the session untouched.

The playable dictionary is a sorted offline asset. The semantic catalog remains a separate overlay. The session resolves both occupied towers and board-word enchantments from the same definition lookup. Rack signatures index only words that fit ten tiles, and hints query unique subsets of the available letters.

`main.gd` coordinates the layout and session commands. `board_view.gd` draws the board and combat, `rack_view.gd` owns presentation-only tile order and draft reservations, and `tower_inspector.gd` reads definitions and shared combat stats. See the [UI conventions](ui.md) for palette and layout guidance.

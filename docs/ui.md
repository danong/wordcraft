# Wordcraft — Design philosophy

Wordcraft combines terminal-inspired typography, Scrabble-like composition, and roguelike presentation. Its mechanical depth should exceed its visual complexity.

**Restrained at rest, expressive in motion.**
Keep persistent interfaces quiet and economical. Use animation, sound, color, and transient effects to make meaningful interactions satisfying.

**Glanceability over completeness.**
Establish a clear hierarchy between primary gameplay information, secondary statistics, and optional details. Avoid presenting all information with equal visual weight.

**Communicate through the game.**
Prefer visible state changes, spatial relationships, highlighting, and responsive controls over explanatory text. Do not describe what the player can already see.

**Discovery over exposition.**
Let players learn through experimentation. Reveal additional information when relevant or requested. Avoid persistent explanations of mechanics, formulas, and interactions. Preserve room for future knowledge-gated discovery and a persistent discovered-word lexicon.

**Readable boards.**
Towers should communicate their identity and relationships without requiring selection. Keep initials prominent, full words subordinate, and board-word connections lightweight.

**Visual economy.**
Every persistent label, border, indicator, and control must justify its screen space. New features should integrate into the existing information hierarchy rather than append more interface elements.

**Consistency over novelty.**
Preserve the established typography, palette, spacing, and interaction conventions. Extend the existing visual language instead of introducing a new one for each feature.

## Campaign navigation

The launch screen shows the seed input, validation and a valid word's length, Scrabble score and wave count. Random word fills the input for editing. Enter or Begin starts a valid campaign and reveals the board. The seed sits beside the game title. Restart replays the current seed. New run opens a compact confirmation dialog for unfinished campaigns. Cancel keeps the selection, draft and current simulation tick. Confirm returns to seed selection with the previous seed filled in. Victory and defeat skip the dialog.

## Inspector and previews

Lead with the tower name and score, followed by compact behavior groups with mechanical names and aligned statistics. Keep essential effect values visible. A dotted underline marks stat labels with contextual tooltips for mechanics, stacking, or targeting. Keep three equal upgrade slots anchored below the scrolling behavior content, showing installed words or `+` with long words truncated and available in tooltips.

Use the same layout for current and prospective configurations. Show changed values as current → prospective. Color numerical increases green and decreases coral, and leave unchanged values neutral. Prefix new behavior headings and new rows of existing behaviors with `+`. Tint new stat labels and values by effect. Use a coral minus for removals. Hovering an installed upgrade highlights its contributions; an active draft takes precedence with an installation or replacement preview.

```text
BAR                             5 pts
─────────────────────────────────────
Burning projectile
  Damage               4.0/s × 1.6s
  Range                         3.5
  Interval                     0.9s

Physical aura
  Damage                        2.4
  Radius                        2.6
  Interval                     2.7s

[   OVER   ] [    +    ] [    +    ]
```

Selected towers use light side brackets that leave labels and occupancy marks clear. Highlight connected board words on selection or hover, and list each selected tower’s active word and bonus in the inspector.

Keep enhancement identities visible in the top band of buildable cells. Use the middle for the tower initial and selection brackets, and the bottom for slot marks and the tower name. Placement preview uses the supported prospective configuration and draws any newly formed board words. The inspector identifies the terrain and indicates when it provides no stat change. List board-word enchantments and incoming support separately, with support amounts and mechanic descriptions in tooltips. Compare effect rows by semantic identifiers and group them under headings that reflect delivery and triggers.

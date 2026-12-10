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

## Inspector and previews

Lead with the tower name and score, followed by compact behavior groups with mechanical names and aligned statistics. Keep essential effect values visible; use tooltips for definitions, stacking, and interactions. Keep three equal upgrade slots anchored below the scrolling behavior content, showing installed words or `+` with long words truncated and available in tooltips.

Use the same layout for current and prospective configurations. Show changed values as current → prospective; color numerical increases green and decreases coral, leave unchanged values neutral, and use semantic colors for new effects or behaviors. Indicate removals compactly. Hovering an installed upgrade highlights its contributions; an active draft takes precedence with an installation or replacement preview.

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

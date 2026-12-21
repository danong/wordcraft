# Wordcraft — Design philosophy

## Copy policy

Default to no additional text. Do not introduce subtitles, secondary labels, decorative metadata, instructional sentences, redundant descriptions, or contextual coaching without explicit authorization. Prefer functional labels, mechanical values, validation errors, and visual affordances. Follow these conventions when changing any screen.

Wordcraft is a printed strategy game. A dictionary title page opens onto a tactical map, a rack of letter tiles and a floating catalog card. Its mechanical depth should exceed its visual complexity.

**Restrained at rest, expressive in motion.**
Keep persistent interfaces quiet and economical. Use animation, sound, color, and transient effects to make meaningful interactions satisfying.

**Glanceability over completeness.**
Establish a clear hierarchy between primary gameplay information, secondary statistics, and optional details. Avoid presenting all information with equal visual weight.

**Communicate through the game.**
Prefer visible state changes, spatial relationships, highlighting, and responsive controls over explanatory text. Do not describe what the player can already see.

**Discovery over exposition.**
Let players learn through experimentation. Reveal additional information when relevant or requested. Use the persistent Dictionary to recall roles learned through play. Explain direct effects in contextual tooltips and let combat feedback show how effects interact.

**Readable boards.**
Towers should communicate their identity and relationships without requiring selection. Keep initials prominent, full words subordinate, and board-word connections lightweight.

**Visual economy.**
Every persistent label, border, indicator, and control must justify its screen space. New features should integrate into the existing information hierarchy rather than append more interface elements.

**Consistency over novelty.**
Preserve the established typography, palette, spacing, and interaction conventions. Extend the existing visual language instead of introducing a new one for each feature.

## Paper and ink

Compose the screens as a librarian’s working desk. Use a double head rule on the title page, issue slips and catalog cards. Use blue-gray ruling for writable fields and ledger rows, with rules positioned relative to the typeset row. Use the same inked tab on a perk in the Shop and in Collection. Keep the letterpress rack square-shouldered with a lower edge that compresses on press. Reserve the double-outline stamp for recorded outcomes and discoveries. Animate a fresh impression once and keep filed records still.

Treat the screen as a writing surface. Use a warm grained ground on menus. During play extend the map ground and registration dots to the viewport edges. Center the playable cells across the full workspace between the HUD and tray. Keep the tray at the bottom. Let the title page sit directly on the ground. Use a single sheet for forms and overlays with a thin head rule and a short, faint shadow. Separate sections with whitespace and rules. Reserve smaller sheets for objects players handle, such as tiles and cards. Reserve dimming for overlays.

Use DejaVu Serif Condensed Bold for headings and tile initials, regular DejaVu Serif for controls, definitions and reading, and DejaVu Sans Mono for small annotations and aligned figures. Print in dark ink (#252C30). Teal marks actions and selection, ochre marks value and vermilion marks danger. Pair colors with labels, rules or glyphs.

Use bold teal type and a short rule for primary actions. Keep the whole row clickable. Give keyboard focus an underline and the focused chapter a dot. Keep disabled entries legible.

Use a translucent chisel-tip mark behind the selected chapter. Set the current reference tab on the same stock as the open page with a strong ink edge. Underline ordinary commands on hover. Gold denotes general emphasis. For a discovered mechanic, use the same pigment in Dictionary headings, inspector headings, coverage and the associated effect. Mark changed values with their effect pigment. For a whole new behavior, mark just its heading. Use the emblem pigment for passives and perks. Keep the text, comparison signs and glyphs legible independently of color. Leave unchanged figures on bare paper. Never hint at an undiscovered role with pigment.

Rule the playable graph at cell boundaries and fade its lines during combat. Build uses full-strength construction controls. In Defend, emphasize the phase or phone wave counter and recess the rack. Keep live controls and perk marks legible. Deboss colored initials directly into the paper. Raise a continuous, square-shouldered impression beneath each board word, merging intersections. Keep the spelling inside the raised surface. Use a dashed rule for prospective words. Scorch connected blocked cells with neutral ash and feathered edges. Keep weak watercolor local to the initial. At affinity 4, spread the wash over the influence area. Mix nearby colors while retaining distinct centers and keeping the lettering legible. Limit visual opacity independently of the bonus. Draw a dashed influence boundary and a solid attack boundary on inspection or known placement previews. Show outgoing influence and received totals in the card. Aura attacks send a brief ink ripple. Reduced motion shows the settled wash and a fixed attack ring.

Clip to the available battlefield, including paper margins around the fitted map. Fit centers the whole map. At 1.5× and above either map edge can pan clear of a floating card. Use the shared camera transform for paper marks, cell drawing and pointer input. Rasterize map type at the displayed scale and keep grid lines one pixel wide. View the sheet from roughly 37° off vertical with no rotation. Keep both edges of the recessed lane visible through the watercolor. Keep the initial separate from terrain, slots and the full spelling. Float the catalog card over the map on selection or a valid draft. Switch edges only when the card would cover the target cell. Keep it steady during hover and pan. Closing the card preserves the draft and camera. Dismiss the card when a wave starts. With reduced motion, switch instantly. Fit desktop cards to their contents up to 410 logical pixels or the available height. Scroll long entries above the slots. Keep the phone card aligned to the tray. Keep status, recap and utility actions on the tray.

Use dry ink for routes, grid marks, type and tower identities. Round inside and outside turns and merge branches without internal seams. Use wet pigment for coverage, fields and transient feedback. Merge overlapping field and legacy coverage fills of the same pigment before tinting. Feather the edges of unselected coverage and combat effects without outlines. Trace inspected and prospective radii independently of the wash. Draw word connections as the tile lands, stamp discoveries beside the card, and seal victories with the seed. Use irregular translucent blooms with satellite drops for tile impressions, impacts, splash attacks and core damage. Keep them under enemy glyphs. Reuse bounded feedback state and avoid gameplay randomness. Reduced motion removes the expanding ink and tile impression.

## Illustrated combat

The SVG sheets in `assets/ink/` use 128-unit cells rasterized at 256 pixels. Keep transparent gutters around each illustration. Use the directional ink plates in `assets/drops.png` for all enemies. Runners are smallest, tanks largest. Keep highlights diffuse, cast shadows soft and the eyes clear of health bars. Slide the body along the lane tangent without a bobbing cycle. Reaction cells follow the order of `Ink.PLATES`. Overlap transparent pigment washes with sharper pen contours. Check silhouettes over roads, dark ink and paper before committing.

Use numbered entry pennants during construction and an open-book seal for the Core. Keep route arrows visible during combat. Keep creature eyes and silhouettes legible above pigment. Draw repeated reactions behind actors and tower initials. Use the same engraved marks in combat, discoveries and the Dictionary. Show a named stamp once per reaction, then let the artwork identify it. Preserve the active gauge, field extent and hit points with reduced motion.

Keep the Sell destination above composition. Use its inkwell, boundary and exact payout to distinguish it from purchases. The wave action previews one Ink per unused letter. Transfer each remaining letter once, including letters still in the draft. A sale transfers one combined blot.

## Phone browsers

On the Web a coarse primary pointer selects a 560 × 860 portrait or 960 × 630 landscape logical minimum with expanding aspect. Use the browser’s contained viewport and Godot canvas resizing. Fit the whole board above the tray in portrait and to its left in landscape. Keep the same rack and selection through rotation. The inspector covers the tray, leaving the map available for retargeting.

Compose with rack tiles in order. Return a drafted letter by selecting it. Select a wildcard from the letter grid. Tap a board cell to preview placement. Tap elsewhere or drag the preview to retarget, then confirm with Place. Pinch around the midpoint to zoom up to 2.5×. Drag away from the preview or use two fingers to pan. Desktop zooms at the pointer with the wheel. Left or middle drag pans. A left click selects or places on release. Fit restores the full map. For upgrades, select a tower and slot, then confirm with Install or Replace. Close preserves the draft. Select a tower without a draft to inspect it. Select underlined mechanics and passive marks to open their details.

## Campaign navigation

Place menu notes directly below their target. Use short margin pointers and text underlines for controls, warm highlights behind scores and initials, and a faint continuous tint across buildable space. Show the version in the lower right. Center a compact column of numbered chapters under the title rule. Keep the yellow highlighter on keyboard focus while hover uses a lighter blue-gray wash. Type the wordmark and scores once per launch. Any press completes the introduction and still activates the intended control. Skip it with reduced motion. Keep level and length selection in New Run. Place Daily below Continue. Group Collection, Statistics, and Settings below a divider. Use generous command rows and an accent highlight for keyboard focus. Focus Continue when a run is available and New run otherwise. Daily, Collection, and Statistics open dedicated screens with Back and Escape. Keep How to play hidden. Dictionary refers to the player-facing discovery collection.

New Run focuses Start. Center the editable word between the level and length row and the score and waves. Use ruled selectors and align the effect directly beneath the passive in matching ink. Keep the tier, editable seed, randomizer, opening word and passive together. Show score, waves, passive effect and any replacement warning inline. Enter submits a valid word. Escape and Back preserve Continue. Use the challenge seed as the map title during play.

Use a dimmed board behind the pause and outcome overlays. Focus Resume on pause. Restart run opens a confirmation with Cancel focused. Victory stamps the word once, adding MASTERED only for new mastery. Reveal advancement separately and show earned passives. Reduced motion shows all rewards immediately. Defeat uses a left-aligned record with score. Both show waves and core with a collapsed discovery count opening a bounded list. Focus Next Challenge and offer Replay Seed and Main Menu. Settings uses the shared palette, panel, controls, and focus indicators. Back returns to the screen that opened it. Reduced motion suppresses core flashes and floating coin glyphs, simplifies splash rings, and uses stationary impact glyphs while preserving health, status, and attack feedback.

The rack shows remaining free placements as dots or the current coin cost. Vermilion marks unaffordable cells. Reuse the message area for the last wave and contextual tower totals. Keep the recap passive and omit redundant action tooltips.

Shop opens a dimmed modal from the rack. Give each perk a plate in UI.PLATES with a color and a recognizable emblem. Use UI.printed_card for offers and passives. Repeat the same emblem above the rack actions with effect details on hover. Once three perks are active, collapse perk names to their marks and keep the name in the tooltip. Repeat the effects in Shop and show prices beside actions. Swap shows tiles in rack order, then a replacement tray. Type to focus the first matching tile, use arrows to move among choices, and press Enter to choose. Disable the original letter. Escape cancels before purchase. Clicking a wildcard uses the same grid. Escape closes the modal before clearing a draft.

## Combat feedback

Merge overlapping ranges of the same color into one lightly tinted area with no internal borders. Solid outlines show offensive aura reach. Dashed teal outlines show allied support. Inspect a source to emphasize its range and mark recipients. Filled pools show temporary fields. Keep these layers beneath labels and enemies.

Use the tower initial to mark a launch and the path shape to distinguish delivery. Scale hit accents by health lost after mitigation. Reserve gold rays for critical hits and punctuation fragments for kills. Coalesce repeated ticks. Let the final effects fade into the build phase. Reduced motion keeps static outlines, paths, health and status information while suppressing travel, recoil and debris.

## Inspector and previews

On desktop pin the word, score and close control above the scrolling card contents. Keep map input out of the entire card including its paper margins. Keep empty tile positions unmarked. Cap the card at 410 units with scrolling text above stationary slots. Use warm stock, a red margin and monospaced values. Fill actionable slips in teal for installation and ochre for replacement. Keep board fitting independent of inspection and draft contents.

Lead with the tower name and score, followed by compact behavior groups with mechanical names and aligned statistics. Keep essential effect values visible. A dotted underline marks stat labels with contextual tooltips for mechanics, stacking, or targeting. Keep three equal upgrade slots anchored below the scrolling behavior content, showing installed words or `+` with long words truncated and available in tooltips.

Use the same layout for current and fully discovered prospective configurations. Show changed values as current → prospective. Color numerical increases green and decreases vermilion, and leave unchanged values neutral. Show reinforcement as changed values in the existing behavior group. Prefix independent behavior headings and new rows of existing behaviors with `+`. Tint new stat labels and values by effect. Use a vermilion minus for removals. Hovering an installed upgrade highlights its contributions; an active draft takes precedence with an installation or replacement preview.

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

Selected towers use teal side brackets that leave labels and occupancy marks clear. Highlight connected board words on selection or hover, and list each selected tower’s active word and bonus in the inspector.

Keep enhancement identities visible in the top band of buildable cells. Use the middle for the tower initial and selection brackets, and the bottom for slot marks and the tower name. Placement preview draws newly formed board words. For a discovered tower with discovered enchantments, show the supported prospective configuration and indicate when terrain provides no stat change. List board-word enchantments and incoming support separately, with support amounts and mechanic descriptions in tooltips. Compare effect rows by semantic identifiers and group them under headings that reflect delivery and triggers.

An undiscovered tower shows neutral spelling, score, and a short construction prompt. Keep legal placement markers and terrain identities visible. A placement forming an undiscovered board word shows its spelling and a construction prompt. Withhold all proposed stats, terrain compatibility, incoming support and coverage until the required roles are discovered.

Construction reveals the word’s upgrade preview and Dictionary mechanics. For an undiscovered upgrade, keep the live tower’s configuration and hover coverage. Show the proposed word, score, eligibility and destination, including the installed word a replacement would remove. After installation, show the effective configuration. Keep invalid drafts distinct through their validation feedback.


## Collection and Statistics

Use a single spread under the section names. Highlight the current section. Keep search, filters and the alphabetical index on the left page. Hide pagination for a single page. Across the fold, set the headword above a rule and typeset role headings, definitions and mechanics in one scrollable column. Group mastery stamps by length and show the next win required. Print each mastered word once, with score and remaining core from its most recent qualifying campaign win. Keep daily results in Statistics. Lay out passives in two rows with effects and unlock requirements. Show mechanics for each discovered role and use the inspector’s behavior terminology and stat labels. Dictionary upgrade details show numeric modifications, attack-relative attachments and base behavior contributions. The installation preview shows the resolved values for the chosen recipient. Present ordinary lexical definitions alphabetically. If the catalog contains only the selected interpretation, reveal it after tower or upgrade discovery. Statistics shows campaign totals and winning records above the ruled history with an outcome stamp for each entry. Offer Reset profile when a saved profile cannot be loaded, with Cancel focused in the confirmation.


## Daily Challenge and sharing

Show the UTC date and ruleset above the seed, Scrabble score, and wave count. Follow with official availability, unfinished status, abandonment, or the recorded outcome. Keep recent daily results and their designations below the actions. Label Continue with the date and designation of the active daily run. On replacement, tell players when they are abandoning an official attempt. Use the shared Cancel-focused confirmation for the official start and for destructive replacement.

In the outcome overlay, show the daily identity and official or practice designation above Copy result. Briefly change the copy button label when copying succeeds. When clipboard access fails, reveal selectable text inside the overlay. The replay action for daily results starts practice.

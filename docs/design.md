# Rules

A **word** is an ASCII English entry of at least three letters in the playable dictionary. The **letter rack** contains ten initial letters and spends matching copies on construction. A **lexical entry** holds the spelling, score and available senses. A **base tower definition** supplies the word's gameplay behaviors. The semantic catalog supplies custom definitions, and other dictionary words use standard projectile mechanics. A **tower instance** occupies a cell and contributes its base word's first letter. Its **resolved configuration** combines its base definition, installed upgrades and current board enchantments.

A **behavior** combines a **trigger** (when it executes), **targeting** (who or what it affects), optional **delivery** (how it reaches the target), an ordered list of **effects** (the operations it performs), and numerical **parameters**. An **effect** may apply a **status**, which persists over time. The legacy catalog's **modifier** names still appear in the inspector. Critical adjusts an attack, Pierce extends its delivery, and Spread adds an on-hit poison behavior. The **power budget** comes from standard English Scrabble points.

A **board word** is a maximal uninterrupted horizontal or vertical sequence of tower initials recognized by the catalog. Its **enchantment** boosts each member independently of the tower's underlying word. A **wave** is a scheduled group of enemies. A **game session** alternates placement and waves until ten waves clear or the core falls. Successful placement spends letters atomically.

## Tower upgrades

Each tower has three upgrade slots. Between waves any playable dictionary word can fill an empty slot, independent of its part of speech or whether it has a semantic entry. A word can appear only once among a tower's installed upgrades. Select a slot explicitly to replace its word. Installing a word spends its rack letters and discards any word it replaces without a refund. The base word and board initial stay the same.

Hover over an occupied cell with a draft to see the upgrade's changes. Click the tower to enable its slot controls, then choose Add or Replace on the desired slot.

The provisional fixtures are RAPID for faster attacks, CHILLING for added slow, EXPLOSIVE for a projectile impact blast, VENOMOUS for added poison, and GIANT for a larger area. Other words increase power. All upgrades use Scrabble score to scale their bonuses.

Power bonuses add together and multiply the power after board enchantments. RAPID divides the base interval by the attack-rate multiplier, with a 0.12-second minimum cooldown. GIANT expands aura reach, pulse radius, spread radius, and impact blast radius. A fixture whose mechanic has no applicable delivery still contributes its power bonus.

Matching effects on the same direct hit apply once, using the longest duration and strongest rate independently. Enemy status stacking across separate hits follows the combat rules below. An impact blast runs once at the primary projectile impact after all direct hits and any poison spread. The blast can hit the surviving primary target and nearby enemies, and can record kills.

## Combat

The two paths meet beside a 20-HP core. Each leak costs one HP. Standard enemies mix with faster runners and armored tanks as waves progress. Towers target the nearest enemy in reach, breaking ties by spawn order.

Projectiles hit one target. Aura hits around the tower, pulse hits around the selected enemy, and beam hits enemies along a line. Pierce can hit two more enemies in the projectile line. Critical requires a physical projectile, and Spread requires a poison projectile and a target already poisoned.

Poison stacks up to five independent applications. Burn refreshes duration and keeps the strongest damage rate. Slow and stun refresh duration. Knockback rewinds path progress. Physical hits without a slow component gain 30% damage against already slowed targets, and poison increases ongoing burn by 35%. Control-only towers deal reduced impact damage so they can defend alone.

Scrabble points feed a shared budget. Area delivery, secondary effects and multi-target projectile modifiers lower per-target damage. Delivery also sets cadence and base range.

## Board enchantments

Each axis grants at most one word bonus per tower. A normal word adds 12% damage. Beam words add 12% range, status words add 12% duration, and critical words add eight percentage points to physical critical chance. Bonuses of the same type add across axes. Extending a sequence into an unrecognized word removes its earlier bonus.

## Rack draws

The opening rack can spell FIRE and STONE in the same build phase. Later draws retain unused letters. When the rack would have no playable word, the session makes room for a seeded three-letter word. Exchange and every second cleared wave also try to complete a specialist word within the empty spaces.

Typing during build pulls a matching tile into the word row and reserves that copy. Backspace returns the last tile and Escape returns all of them. Successful placement or upgrade spends the reserved letters. Starting a wave, exchanging, or restarting clears the draft.

Clicking a rack tile reserves it, and clicking a draft tile returns it. Shuffle reorders the available tiles on screen without spending letters, changing the draft, or advancing session randomness.

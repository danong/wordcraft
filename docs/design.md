# Rules

A **word** is an ASCII English entry of at least three letters in the playable dictionary. The **letter rack** starts with ten tiles and spends matching copies on construction and upgrades. A **lexical entry** holds the spelling, score and available senses. A **base tower definition** supplies the word's gameplay behaviors. The semantic catalog supplies custom definitions, and other dictionary words use standard projectile mechanics. A **tower instance** occupies a cell and contributes its base word's first letter. Its **resolved configuration** combines its base definition, installed upgrades and current board enchantments.

A **behavior** combines a **trigger** (when it executes), **targeting** (who or what it affects), optional **delivery** (how it reaches the target), an ordered list of **effects** (the operations it performs), and numerical **parameters**. An **effect** may apply a **status**, which persists over time. The legacy catalog's **modifier** names still appear in the inspector. Critical adjusts an attack, Pierce extends its delivery, and Spread adds an on-hit poison behavior. The **power budget** comes from standard English Scrabble points.

A **board word** is a maximal uninterrupted horizontal or vertical sequence of tower initials recognized by the catalog. Its **enchantment** boosts each member independently of the tower's underlying word. A **wave** is a scheduled group of enemies. A **game session** alternates placement and waves until ten waves clear or the core falls. Successful placement spends letters atomically.

## Tower upgrades

Each tower has three upgrade slots. Between waves any playable dictionary word can fill an empty slot, independent of its part of speech or whether it has a semantic entry. A word can appear only once among a tower's installed upgrades. Select a slot explicitly to replace its word. Installing a word spends its rack letters and discards any word it replaces without a refund. The base word and board initial stay the same.

Hover over an occupied cell with a draft to see the upgrade's changes. Click the tower to enable its slot controls, then choose Add or Replace on the desired slot.

The provisional upgrade fixtures add attack speed (RAPID), slow and chill (CHILLING), projectile impact splash (EXPLOSIVE), poison (VENOMOUS), area and chain reach (GIANT), pull (MAGNETIC), poison transmission (CONTAGIOUS), projectile pierce (PIERCING), lightning (ELECTRIC), and backward teleportation (WARP). Other words increase power. All upgrades use Scrabble score to scale their bonuses.

Power bonuses add together and multiply relevant capabilities, including damage, coin yield and support strength. RAPID divides the interval of periodic behaviors by the rate multiplier, with a 0.12-second minimum. GOLDEN adds periodic coin generation and COACH adds a friendly damage aura. A fixture with no applicable delivery still contributes power. Matching effects on the same hit apply once, using the strongest damage, rate and duration independently. Generated V2 area and delivery upgrades add slower independent attacks, which can give an income or support tower an attack. Generated forced movement upgrades use a slower independent projectile. Effects such as burn and precision still use a compatible attack, with a smaller power contribution available to other recipients.

## Friendly support and coins

Support auras affect other towers within their radius. METRONOME increases attack rate, COACH increases damage, LOOKOUT increases attack reach, and RHYTHM increases the rate of all periodic behaviors. Bonuses of the same kind add together. A support effect's own radius and strength come from its source tower's resolved configuration.

BANK pays when a wave clears. MINT pays periodically during combat even with no enemies nearby. THIEF pays once per launched attack. BOUNTY pays for kills credited to the tower, and HARVEST pays for deaths within its radius. Fractional earnings accumulate on each producer until they add up to a whole coin. A leak costs core HP and grants no kill income.

Each build phase includes one free reroll. Further rerolls cost five coins and clear the draft, redraw the whole rack, and follow the usual seeded draw rules. Between waves, twelve coins add one permanent rack slot for the run, up to sixteen slots. Expansion immediately draws one tile for the new slot, preserves reserved tiles and the draft, and leaves any earlier vacancies for the next refill. Every purchase is optional. Restarting resets coins, capacity and free rerolls.

## Combat

The two paths meet beside a 20-HP core. Each leak costs one HP. Standard enemies mix with faster runners and armored tanks as waves progress. Towers choose the nearest enemy in reach, breaking ties by spawn order.

Projectiles hit one target and can pierce up to two additional targets along their line. Piercing reaches behind the first enemy, while a beam hits all enemies close to its line. Aura rewards a tower surrounded by enemies, and pulse hits enemies clustered around a distant target. Fields persist at the chosen target's position and pulse four times, starting immediately and repeating every 0.45 seconds. Swarm hits up to three distinct enemies in reach. Chain reaches up to three distinct enemies, choosing the nearest available target at each jump within the jump radius and potentially reaching outside the tower's initial range.

- Poison keeps the latest five independent stacks. A contagious enemy with poison can transmit its newest stack to one unpoisoned neighbor within 1.25 cells every 0.5 seconds. The copy has 65% of the rate, lasts up to 1.5 seconds and does not transmit the contagion marker.
- Burn and bleed keep the longest duration and strongest rate. Poison increases ongoing burn by 35%, and oil increases it by 60%. The multipliers combine.
- Slow, stun, root, wet, oil, vulnerability, sunder and contagion refresh to the longest remaining duration. Chill slows, and a second chill freezes for up to 0.85 seconds. Chill applications during a freeze have no effect. Slow and chill share the same movement penalty. Freeze, stun and root halt movement. Stunned targets can still be displaced. Root also anchors against pull and knockback, helping keep enemies inside an area while blocking forced movement combos.
- Frozen enemies take 50% more physical impact damage. Physical hits without slow still deal 30% more damage to already slowed enemies. Vulnerability increases all incoming damage by 25%, and sunder removes up to one point of armor while active.
- The first already-wet lightning target in a hit batch conducts to the nearest enemy outside the batch within 1.4 cells for 45% of the lightning damage. A wet recipient can conduct one more jump. Each recipient is distinct.
- Knockback pushes enemies toward the entrance by a distance based on impact. Rewind reverses up to 1.25 seconds of progress at the enemy's normal speed, even if it is rooted. It moves faster enemies farther. Pull moves enemies up to 0.7 cells along their path toward the attack center. Field pulses use the field center, so pull can concentrate enemies in a damaging area.
- EXPLOSIVE adds one blast at the primary projectile impact, after the direct hit batch, including piercing hits. The blast can hit surviving direct targets. A volatile mark keeps the longest duration and strongest blast damage. A marked enemy's death blasts survivors within 1.2 cells, and kills from that blast cannot detonate another mark.

Control-only towers deal reduced impact damage so they can defend alone. Scrabble points feed a shared budget. Delivery sets cadence and base range, and area delivery and multiple effects can lower per-target damage. Critical rewards physical impact. Reach extends targeting and tower-centered auras. Radius extends target-centered areas, chain jumps, support, nearby-death income and impact attachments. Duration changes status windows. Intensity changes damage over time, volatile blast damage, or allied support. Coin yield and periodic tempo control utility growth independently of attack damage. Stats are provisional.

## Board enchantments

Each axis grants at most one word bonus per tower. A normal word adds 12% damage. Beam words add 12% range, status words add 12% duration, and critical words add eight percentage points to physical critical chance. Bonuses of the same type add across axes. Extending a sequence into an unrecognized word removes its earlier bonus.

## Rack draws

The opening rack can spell FIRE and STONE in the same build phase. Later draws retain unused letters. When the rack would have no playable word, the session makes room for a seeded three-letter word. Exchange and every second cleared wave also try to complete a specialist word within the empty spaces.

Typing during build pulls a matching tile into the word row and reserves that copy. Backspace returns the last tile and Escape returns all of them. Successful placement or upgrade spends the reserved letters. Starting a wave, exchanging, or restarting clears the draft.

Clicking a rack tile reserves it, and clicking a draft tile returns it. Shuffle reorders the available tiles on screen without spending letters, changing the draft, or advancing session randomness.

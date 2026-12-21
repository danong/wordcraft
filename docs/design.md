# Rules

## Elemental campaigns · v11

Draw letters independently with replacement using the 98 nonblank Scrabble tiles. A fresh rack after a clear or reroll must supply at least five tiles across one or more of the 1,000 most frequent ranked playable words. Each tile counts once. The threshold stays at five after expansion. Fixed opening words keep their letters and receive unrestricted draws for the remaining slots. Individual expansion draws are unrestricted too.

Words build towers or pay Ink. The rack starts at ten tiles. The inspector shows an available WordNet or supplemental definition before discovery. Construction reveals the tower and its elemental association in the inspector and dictionary. Each placement permanently counts toward its delivery mastery. At 50 placements, drafts reveal that delivery even for unknown words.

Meaning supplies a single element with weak, medium or strong affinity (1–3). Physical is the fallback with zero affinity. Scrabble points supply power. Check spelling in order. Matching ends give Aura, any repeat gives Blast, five or more letters give Beam, and remaining words give Projectile.

Each maximal horizontal or vertical dictionary word of three or more tower initials adds a quarter of its own points to every member before perk adjustments. Add the affinities of the tower and both lines. The highest individual affinity supplies the active element. The base wins ties, followed by the higher scoring line and then horizontal. Changes to a line recalculate its contribution immediately. Two strong lines can transform their intersection. FIRE crossing WIND creates Firestorm. Authored legends take priority.

### Elemental influence

Affinity 1–3 strengthens an attack's elemental application and stains the cell. At affinity 4, the tower also supports itself and other towers within 1.5 cells. Each additional point adds half a cell of reach, up to 4 cells at affinity 9. Measure straight-line distance between cell centers, including the boundary. Roads and scorched cells do not block influence. Attack reach and terrain do not change its radius.

Each source grants the following bonus multiplied by its affinity minus three. Bonuses of the same kind add without a ceiling. Different stats apply independently. Influence cannot generate additional affinity or enlarge another source.

| Active element | Bonus per step |
| --- | --- |
| Fire | +5% attack damage |
| Wind | +5% attack frequency |
| Water | +5% elemental gauge applied or consumed |
| Ice | +5% status duration |
| Nature | +10% burn and poison damage per second |
| Earth | +3% attack reach |
| Lightning | +2 percentage points of critical chance |

For example, FIRE 3 placed at the start of a FIRE board word gains 3 affinity from the row. Its Fire 6 influence grants +15% damage within 2.5 cells, including to itself. A second Fire 6 in reach brings the total to +30%. Breaking the row immediately removes its contribution.

Wind preserves fractional attack periods while targets are available. Every full 100% of critical chance grants another 80% of base hit damage. Roll the remainder once per attack. Water changes the applied gauge, while Ice slows gauge decay and extends timed controls. Aura delivery remains a tower-centered attack governed by spelling.

### Reactions

Triggering a reaction records its first occurrence in the shared Dictionary. Only resolved reactions count, including those caused directly by special towers. Reaction discoveries persist independently of campaign outcome and grant no gameplay bonuses.

Each enemy carries one decaying elemental gauge. Reapplication, including repeated spread, keeps the greater strength and reapplies the associated status with its normal stacking rules. Spread replaces a different element without chaining reactions. An incompatible hit replaces the state. A reaction consumes the incoming application and subtracts its strength from the original gauge. Physical hits normally preserve the gauge. Physical attacks shatter frozen targets and fracture Earth. Wind spreads other elements or creates Dust with Earth.

Fire burns, Water slows, Ice chills then freezes, Nature stacks poison, Earth weakens armor, Lightning stuns and Wind pushes back. Water reacts with Fire, Ice, Lightning, Nature and Earth to produce Steam, Freeze, Conduct, Growth and Mud respectively. Fire also reacts with Ice, Lightning and Nature for Melt, Overload and Wildfire.

Each build permits one word sale for the full word score and one ten-Ink reroll. Selling spends the letters without discovery. Wildcards and swaps are available in the tray. Buy perk opens three choices and charges Ink on selection. Reroll replaces the entire rack without recycling. Defending converts every unused tile into one Ink. No starting balance or clear reward. A new rack arrives after a clear. Costs remain one Ink per additional placement or swap, three per wildcard, twelve per expansion and 5/10/15/20 for perks.

## Earlier rules · through v8

The following reference describes older presets. The v11 rules above supersede its upgrades, combat, income, rack retention and discovery behavior.

A **word** is an ASCII English entry of at least three letters in the playable dictionary. The **letter rack** starts with ten tiles and spends matching copies on construction and upgrades. A **lexical entry** holds the spelling, score and available senses. A **base tower definition** supplies the word's gameplay behaviors. The semantic catalog supplies custom definitions, and other dictionary words use standard projectile mechanics. A **tower instance** occupies a cell and contributes its base word's first letter. Its **resolved configuration** combines its base definition, installed upgrades, campaign passives, current board enchantments and the cell’s permanent terrain modifier. Incoming support produces the effective configuration.

A **behavior** combines a **trigger** (when it executes), **targeting** (who or what it affects), optional **delivery** (how it reaches the target), an ordered list of **effects** (the operations it performs), and numerical **parameters**. An **effect** may apply a **status**, which persists over time. Critical adjusts an attack, Pierce extends its delivery, and Spread adds an on-hit poison behavior. The **power budget** comes from standard English Scrabble points.

A **board word** is a maximal uninterrupted horizontal or vertical sequence of tower initials recognized by the catalog. Its **enchantment** boosts each member independently of the tower's underlying word. A **wave** is a scheduled group of enemies. A **game session** alternates placement and waves until all configured waves clear or the core falls. Successful placement spends letters atomically.

## Continue and checkpoints

Continue resumes the exact paused state while the game remains open. After a reload it opens the last durable build checkpoint. During defense, that checkpoint is the moment before the current wave started. The wave can be started again with the same towers, resources, cooldowns, and seeded draws. Drafts and selection start fresh after a reload.

New and restarted runs save after initialization. Placing a tower, installing or replacing an upgrade, making a purchase, starting a wave, and clearing a wave all save automatically. Wave-clear checkpoints include payouts and replenished letters. Leaving for the main menu and cancelling a replacement preserve progress. Victory and defeat remove Continue and add one history entry for the attempt. Restart starts a new attempt. Resuming a checkpoint keeps its identity. Abandoned attempts are omitted from history. If the browser cannot save or a checkpoint cannot be recovered, the game reports the problem and remains playable.

## Word-seeded campaigns

Start at level 1 with three-letter challenges. Winning the highest unlocked length opens the next length, through level 8 and ten letters. Earlier lengths remain available. Every ordinary victory masters the challenge word. Eligible historical wins count, including wins above a new profile's starting tier.

New Run defaults to the highest unlocked length. Choose a playable seed and one unlocked passive. The opening rack uses the letters of one mastered word of exactly that length. Until one exists, it uses the challenge word. Start remembers the last passive and opening preference per length when eligible. Back preserves Continue. Restart and Replay Seed retain the challenge, opening and passive while resetting purchases.

Pause freezes simulation and gameplay commands in build and defense. Escape dismisses a dialog, clears a draft or tower selection, or toggles pause. On seed selection and settings, Escape returns to the parent menu. Switching windows or tabs leaves the wave active. Pause manually before stepping away. The pause menu provides Settings, deterministic restart, and a return to the main menu. Victory and defeat offer replay, a new seed, and the main menu. Default speed and reduced motion are stored on this device. For development, use `make run SEED_WORD=GIZMO` to open a specific seed or `make run AUTHORED=1` to open the authored campaign. Both development modes use isolated sessions. The seed must be a playable word of 3–10 ASCII letters. Length sets the wave count and primary difficulty. Scrabble score adjusts pressure within a tier. The ten-tile rack includes every occurrence of each opening letter. Seeded draws fill the remaining spaces. Between waves and on rerolls, the rack draws naturally before it checks for a playable word. When needed, rescue keeps as many retained tiles as possible. Rerolls and even-wave refills can offer a specialist word using the vacant slots. Injected letters go into seeded positions. The core starts at 10 HP, shared by all exits. Production uses the [versioned balance](architecture.md#balance-selection).

| Seed length | Base board |
| --- | --- |
| 3–4 | 10×8 |
| 5–6 | 12×10 |
| 7–8 | 14×12 |
| 9–10 | 16×12 |

Some seeds transpose the board. Enemies follow complete assigned routes through independent lanes, merges, or a branch. Scorched tiles block placement. Gold labels mark buildable enhancements. A cell's bonus applies to compatible tower behaviors, including upgraded and attached effects. It multiplies the applicable board-word, upgrade and incoming support bonuses.

| Enhancement | Effect |
| --- | --- |
| DMG ×2 | Double physical, lightning, burn, poison, bleed and volatile damage, including reduced impact from control attacks |
| BURN ×2 | Double burn damage per second |
| PSN ×2 | Double poison damage per second |
| RNG ×2 | Double attack reach, including tower-centered enemy auras |
| SPD ×2 | Double attack frequency, subject to the 0.12-second interval floor |
| GOLD ×2 | Double coins per payout |

Area and jump radii, status durations, displacement, support strength and income cadence keep their existing rules. Damage derived from a resolved effect, such as a lightning arc or transmitted poison, uses the enhanced source value once.

## Building and reviewing a wave

The opening build allows four towers for letters alone. Every subsequent build allows two. Each additional placement costs one coin plus its letters. Unused placements expire at wave start. The rack dots show the allowance and turn into a price when it runs out. Rerolls and purchases leave it unchanged.

After a clear, the result strip shows total core loss, the most exposed route and the leading damage dealer when available. The route is ranked by leaks, then furthest fractional progress, then route order. Hover or select a tower for effective damage, direct hits, kills and credited coins. Support and control benefits may show up in other towers’ damage. The previous wave is available until the next starts or the campaign reloads.

## Tower upgrades

Upgrades always use letters alone. Each occupied slot contributes an additional 20% to additive tower power. Replacing a word retains that slot bonus. Board enchantments do not occupy slots.

Each tower has three upgrade slots. Between waves any playable dictionary word can fill an empty slot, independent of its part of speech or whether it has a semantic entry. A word can appear only once among a tower's installed upgrades. Select a slot explicitly to replace its word. Installing a word spends its rack letters and discards any word it replaces without a refund. The base word and board initial stay the same.

Hover over an occupied cell with a draft to see the upgrade’s changes. Click the tower to install a valid upgrade in its first empty slot. When every slot is occupied, select a slot to replace its word; slot controls also permit explicit targeting.

The semantic catalog derives both roles from a shared interpretation. An upgrade may add an effect to a compatible attack, adjust parameters, or add a weaker independent attack or utility behavior. For example, area upgrades can give an income tower an attack, and forced movement upgrades can add a slower projectile. Generic upgrades add power. Scrabble score scales bonuses.

Power bonuses add together and multiply relevant capabilities, including damage, coin yield and support strength. Tempo divides the interval of periodic behaviors by the rate multiplier, with a 0.12-second minimum. Matching effects on the same hit apply once, using the strongest damage, rate and duration independently.

## Friendly support and coins

Support auras affect other towers within their radius. An aura can increase attack rate, attack damage, targeting reach or the rate of all periodic behaviors. Bonuses of the same kind add together. A support effect's own radius and strength come from its source tower's resolved configuration.

Income behaviors can pay on wave clear, periodically during combat, per launched attack, for kills credited to the tower, or for deaths within a radius. Fractional earnings accumulate on each producer until they add up to a whole coin. A leak costs core HP and grants no kill income.

Start with two coins. Every cleared wave, including victory, grants two coins independently of tower income. Each tower can pay up to two coins per wave across all its behaviors. All towers together can pay four. Patron raises these ceilings to three and six. Excess whole payouts are discarded, and fractional balances persist. GOLD and faster payouts help reach the limits sooner. Defeat grants no clear reward. The first reroll each build phase costs two coins and further rerolls cost five. Rerolls clear the draft, redraw the whole rack, and follow the usual seeded draw rules. Between waves, twelve coins add one permanent rack slot for the run, up to sixteen slots. Expansion immediately draws one tile for the new slot, preserves reserved tiles and the draft, and leaves any earlier vacancies for the next refill. Every purchase is optional. Restarting resets coins, capacity and reroll pricing.

## Combat

All exits share one core health pool. Each leak costs one HP. The authored level has two paths that meet beside a 10-HP core. Standard enemies mix with faster runners and armored tanks as its ten waves progress. Towers choose the nearest enemy in reach, breaking ties by spawn order.

Projectiles hit one target and can pierce up to two additional targets along their line. Piercing reaches behind the first enemy, while a beam hits all enemies close to its line. Aura rewards a tower surrounded by enemies, and pulse hits enemies clustered around a distant target. Fields persist at the chosen target's position and pulse four times, starting immediately and repeating every 0.45 seconds. Swarm hits up to three distinct enemies in reach. Chain reaches up to three distinct enemies, choosing the nearest available target at each jump within the jump radius and potentially reaching outside the tower's initial range.

- Poison keeps the latest five independent stacks. A contagious enemy with poison can transmit its newest stack to one unpoisoned neighbor within 1.25 cells every 0.5 seconds. The copy has 65% of the rate, lasts up to 1.5 seconds and does not transmit the contagion marker.
- Burn and bleed keep the longest duration and strongest rate. Poison increases ongoing burn by 35%, and oil increases it by 60%. The multipliers combine.
- Slow, stun, root, wet, oil, vulnerability, sunder and contagion refresh to the longest remaining duration. Chill slows, and a second chill freezes for up to 0.85 seconds. Chill applications during a freeze have no effect. Slow and chill share the same movement penalty. Freeze, stun and root halt movement. Stunned targets can still be displaced. Root also anchors against pull and knockback, helping keep enemies inside an area while blocking forced movement combos.
- Frozen enemies take 50% more physical impact damage. Physical hits without slow still deal 30% more damage to already slowed enemies. Vulnerability increases all incoming damage by 25%, and sunder removes up to one point of armor while active.
- The first already-wet lightning target in a hit batch conducts to the nearest enemy outside the batch within 1.4 cells for 45% of the lightning damage. A wet recipient can conduct one more jump. Each recipient is distinct.
- Knockback pushes enemies toward the entrance by a distance based on impact. Rewind reverses up to 1.25 seconds of progress at the enemy's normal speed, even if it is rooted. It moves faster enemies farther. Pull moves enemies up to 0.7 cells along their path toward the attack center. Field pulses use the field center, so pull can concentrate enemies in a damaging area.
- Projectile splash adds one blast at the primary impact, after the direct hit batch, including piercing hits. The blast can hit surviving direct targets. A volatile mark keeps the longest duration and strongest blast damage. A marked enemy's death blasts survivors within 1.2 cells, and kills from that blast cannot detonate another mark.

Control-only towers deal reduced impact damage so they can defend alone. Scrabble points feed a shared budget. Delivery sets cadence and base range, and area delivery and multiple effects can lower per-target damage. Critical rewards physical impact. Reach extends targeting and tower-centered auras. Radius extends target-centered areas, chain jumps, support, nearby-death income and impact attachments. Duration changes status windows. Intensity changes damage over time, volatile blast damage, or allied support. Coin yield and periodic tempo control utility growth independently of attack damage. Stats are provisional.

## Board enchantments

Each maximal playable line of at least three initials gives every member 25% of the spelled word’s catalog upgrade. Each axis contributes once, even when both spell the same word. Installed slots remain separate. Extending a line replaces or removes the old contribution.

Scale additive power and modifiers, independent and reinforcing damage, intensity, coin payouts, support strength and control duration. Attack-relative attachments use the same fraction of their normal payload. Damage over time retains its lifetime so only its strength scales. Mixed effects sharing that lifetime retain it too. Coverage, cadence, triggers and indivisible capabilities such as piercing or fixed displacement remain intact. Use the usual compatibility, terrain and support rules. A discovered word’s tooltip lists the full contribution and the inspector shows the actual combined values.

## Campaign passives and shop

The Shop shows the equipped passive and a seeded choice of three distinct unowned perks from eight. Pay only when selecting one. The next offer replaces the previous one immediately after purchase. Reopening, clearing waves and reloading keep the same offer. Buy up to four different perks for 5, 10, 15 and 20 coins in order. Bonuses apply immediately to existing and future towers and last until the run ends. Crosswords adds 100% and Script adds 50% of base enchantment strength, together giving 62.5%. Workshop affects only installed contributions. Short and long word power use the tower spelling. See [the registry](../src/passives.gd) for all choices.

During build, spend one coin to replace a tile with a different A–Z letter and clear the draft. Three coins add a wildcard (?) in a vacant slot while keeping the draft. Click it to choose a letter or type normally. Matching natural tiles are spent first, including repeated letters. The resulting spelling determines validity, score, hints and mechanics. Unused wildcards refill like retained letters and reroll with the rack.

## Rack draws

The authored opening rack can spell FIRE and STONE in the same build phase. Later draws retain unused letters. When the rack would have no playable word, the session makes room for a seeded three-letter word. Exchange and every second cleared wave also try to complete a specialist word within the empty spaces.

Typing during build pulls a matching tile into the word row and reserves that copy. Backspace returns the last tile and Escape returns all of them and clears tower selection. Successful placement or upgrade spends the reserved letters. Starting a wave, exchanging, or restarting clears the draft.

Clicking a rack tile reserves it, and clicking a draft tile returns it. Shuffle reorders the available tiles on screen without spending letters, changing the draft, or advancing session randomness.


## Upgrade composition

An upgrade can contribute several mechanics from its selected interpretation.

| Contribution | Rule |
| --- | --- |
| Modification | Add bonuses by parameter across the installed set. Apply each bonus once to all applicable behaviors, including those from other upgrades. Power scales attack damage and effect intensity, coin amount and support strength. Interval bonuses raise activation rate. Critical adds percentage points up to 100%. Pierce applies to projectiles. |
| Attachment | Add an effect to each attack or attach an on-hit behavior to each projectile. The effect uses the composed attack’s parameters as its reference. A control attack keeps its original physical impact when it gains a damaging attachment. |
| Reinforcement | A matching behavior adds strength at the retained recipient’s cadence. Prefer a compatible base behavior, then the first compatible upgrade behavior in mechanical profile order. |
| Independent behavior | A distinct behavior executes independently, with its own trigger and cooldown where applicable. Persistent fields retain independent placement and pulse schedules. |

Compatibility requires the same trigger, targeting, delivery, condition, ordered effects, effective footprint, projectile geometry, critical chance and matching intrinsic on-hit specification, where applicable. Fixed-distance pull and rewind behaviors retain separate activations. Spelling identifies sources. It does not determine compatibility. Scrabble score can affect parameters and therefore footprint. Behaviors with different ranges, conditions, delivery, or target sets keep their own execution. Slot order does not affect composition.

- **Direct damage.** Physical and lightning damage add per activation. A reinforced attack retains one launch, its original cadence and critical roll, and one set of direct targets. Damage per second, armor interaction, overkill, on-attack payout frequency and readiness may differ from two separate launches.
- **Statuses and control.** Configuration adds poison, burn, bleed and volatile strength and uses the longer duration. Other timed effects add duration. A combined effect applies once per affected enemy. Runtime still caps poison at five stacks, uses the strongest burn, bleed or volatile mark, and retains existing chill, stun, root and displacement constraints. Repeated knockback uses the combined impact within its normal distance cap. A direct attachment cannot apply fixed displacement twice on one hit.
- **Economy and support.** Matching income adds coins per payout at the recipient’s cadence or event. Support adds strength when the target and radius match. Different triggers and coverage retain separate behaviors. Nearby support reads each providing tower before incoming support is applied.
- **Secondary and on-hit behavior.** A separate attack contributes its own delivery. Compatible on-hit effects combine within the same projectile batch, including damage or strength. Different conditions and impact radii remain distinct. The on-hit condition reads the target’s pre-impact state.
- **Context.** Attachments, projectile modifiers and source-dependent payouts need suitable recipient behaviors. An inapplicable contribution remains inactive. Other contributions in the same upgrade still apply, including any power already authored into the catalog.

## Player progression

Experiment with unfamiliar words during build to learn their mechanics. Construction discovers both the Tower and Upgrade roles for the word and reveals newly formed board enchantments. Installation discovers the Upgrade role, including when it replaces an installed word. Board-word discovery comes from forming the word on the board. Before discovery, previews show spelling, score and eligibility. A new board word shows its spelling, and an upgrade identifies its destination slot and any word it replaces. Resolved prospective configuration and coverage appear once the contributing roles are known. The same actions and rules apply at every stage of discovery.

Previews, seed selection and hints leave the collection untouched. Discoveries survive campaign replacement, restart and reload through the player profile. Ordinary, official daily and practice attempts share the Dictionary. It shows the mechanics for roles you have discovered. Learn how effects combine by observing combat. Statistics totals completed attempts and shows recent results. The outcome screen lists the word roles first discovered in that attempt.


## Daily challenge

Official and practice runs use the daily seed for opening letters and Shorthand for every player. Daily victories grant no campaign mastery or level advancement. One official attempt is available for each UTC date. Confirming the start uses that opportunity once the initial checkpoint and participation can be saved. Return to the menu to keep the run available. Continue after midnight retains the original date. A checkpoint from an incompatible ruleset is retired and the daily screen offers practice when that date’s official opportunity was used. Restarting an unfinished official run abandons it and starts practice on the same level. Replacing it with another run also abandons it. Practice is unlimited after the official run ends or is abandoned, and is available when official storage fails. Daily and practice campaigns discover words and count toward personal campaign statistics.

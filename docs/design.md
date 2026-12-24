# Rules

## Elemental campaigns · v12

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

Each build permits one word sale for the full word score and one ten-Ink reroll. Selling spends the letters without discovery. Wildcards and swaps are available in the tray. Buy perk opens three choices and charges Ink on selection. Reroll replaces the entire rack without recycling. Defending converts every unused tile into one Ink. No starting balance or clear reward. A new rack arrives after a clear. Tower construction spends letters. Swaps cost one Ink, wildcards cost three, expansions cost twelve, and perks cost 5, 10, 15 and 20 in order.

## Continue and checkpoints

Continue resumes the exact paused state while the game remains open. After a reload it opens the last durable build checkpoint. During defense, that checkpoint is the moment before the current wave started. The wave can be started again with the same towers, resources, cooldowns, and seeded draws. Drafts and selection start fresh after a reload.

New and restarted runs save after initialization. Placing a tower, selling a word, making a purchase, starting a wave, and clearing a wave all save automatically. Wave-clear checkpoints include the current Ink balance and replenished letters. Leaving for the main menu and cancelling a replacement preserve progress. Victory and defeat remove Continue and add one history entry for the attempt. Restart starts a new attempt. Resuming a checkpoint keeps its identity. Abandoned attempts are omitted from history. If the browser cannot save or a checkpoint cannot be recovered, the game reports the problem and remains playable.

## Word-seeded campaigns

Start at level 1 with three-letter challenges. Winning the highest unlocked length opens the next length, through level 8 and ten letters. Earlier lengths remain available. Every ordinary victory masters the challenge word. Eligible historical wins count, including wins above a new profile's starting tier.

New Run defaults to the highest unlocked length. Choose a playable seed and one unlocked passive. The opening rack uses the letters of one mastered word of exactly that length. Until one exists, it uses the challenge word. Start remembers the last passive and opening preference per length when eligible. Back preserves Continue. Restart and Replay Seed retain the challenge, opening and passive while resetting purchases.

Pause freezes simulation and gameplay commands in build and defense. Escape dismisses a dialog, clears a draft or tower selection, or toggles pause. On seed selection and settings, Escape returns to the parent menu. Switching windows or tabs leaves the wave active. Pause manually before stepping away. The pause menu provides Settings, deterministic restart, and a return to the main menu. Victory and defeat offer replay, a new seed, and the main menu. Default speed is stored on this device. For development, use `make run SEED_WORD=GIZMO` to open a specific seed or `make run AUTHORED=1` to open the authored campaign. Both development modes use isolated sessions. The seed must be a playable word of 3–10 ASCII letters. Length sets the wave count and primary difficulty. Scrabble score adjusts pressure within a tier. The ten-tile rack includes every occurrence of each opening letter. Seeded draws fill the remaining spaces. The core starts at 10 HP, shared by all exits. Production uses the [versioned balance](architecture.md#balance-selection).

| Seed length | Base board |
| --- | --- |
| 3–4 | 10×8 |
| 5–6 | 12×10 |
| 7–8 | 14×12 |
| 9–10 | 16×12 |

Some seeds transpose the board. Enemies follow complete assigned routes through independent lanes, merges, or a branch. Scorched tiles block placement. Gold labels mark buildable enhancements. Enhanced cells double a compatible stat.

| Enhancement | Effect |
| --- | --- |
| DMG ×2 | Double impact damage |
| RNG ×2 | Double attack reach |
| SPD ×2 | Double attack frequency, subject to the 0.12-second interval floor |

## Building and reviewing a wave

Type or select tiles to reserve them in a draft. Backspace returns the last tile and Escape returns all of them and clears tower selection. Successful placement spends the reserved letters. Shuffling changes display order independently of gameplay draws. Start previews the Ink value of the full rack, including any uncommitted draft.

The equipped passive applies throughout the attempt. Buy perk offers three distinct unowned choices, derived from the seed and purchase count. A purchase applies immediately to existing and future towers. Crosswords adds 100% of base enchantment strength and Script adds 50%, together giving 62.5%. Workshop increases area radius. See [the registry](../src/passives.gd) for all choices.

A swap chooses an outgoing tile and a different A–Z letter. A wildcard occupies a vacant slot and can represent any letter. Matching natural tiles are used first. Hint shows playable words and costs 0, 2, 4, … Ink per campaign. Only a hint that returns words advances the price.

## Player progression

Construction discovers the Tower role and any newly formed Board word roles. Before discovery the inspector shows available definitions and eligibility. Resolved prospective configuration and coverage appear once the tower and contributing board words are known.

Previews, seed selection and hints leave the collection untouched. Discoveries survive campaign replacement, restart and reload through the player profile. Ordinary, official daily and practice attempts share the Dictionary. It shows the mechanics for roles you have discovered. Learn how effects combine by observing combat. Statistics totals completed attempts and shows recent results. The outcome screen lists the word roles first discovered in that attempt.


## Daily challenge

Official and practice runs use the daily seed for opening letters and Shorthand for every player. Daily victories grant no campaign mastery or level advancement. One official attempt is available for each UTC date. Confirming the start uses that opportunity once the initial checkpoint and participation can be saved. Return to the menu to keep the run available. Continue after midnight retains the original date. A checkpoint from an incompatible ruleset is retired and the daily screen offers practice when that date’s official opportunity was used. Restarting an unfinished official run abandons it and starts practice on the same level. Replacing it with another run also abandons it. Practice is unlimited after the official run ends or is abandoned, and is available when official storage fails. Daily and practice campaigns discover words and count toward personal campaign statistics.

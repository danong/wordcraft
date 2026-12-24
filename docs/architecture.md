# Architecture

The Godot scene translates input into session commands and draws state. The session coordinates the rack, lexicon, occupancy and combat. The catalog is generated offline and shipped as static data.

In v9, the offline generator scores up to four WordNet senses per dictionary word in usage order. Secondary senses need at least medium evidence and one eighth of the leading usage count. For untagged entries the second sense may qualify if the word is its headword. A literal category can also qualify if its name has English Zipf frequency of at least 3.8 and its gloss contains the lemma. Highest affinity wins, with ties favoring the element with fewer eligible matches across the dictionary, then higher usage. Authored affinities and neutral words retain precedence. The index stores the selected definition, part of speech and a short association from the matching category, cue or authored word through a concept to the element. Only tower discovery reveals the association. Words never inherit another entry’s assignment.

GameSession projects a word into a single attack. TowerConfiguration resolves both lines with ElementalRules before applying terrain and passives. ElementalState resolves gauge changes and EffectResolution applies the result. The shared score and snapshot fields retain their legacy names. Older presets retain the composition path below.

```text
versioned catalog → SemanticCatalog → LexicalEntry + TowerDefinition + UpgradeDefinition
base + passives + installed and board contributions → composition and parameters → terrain → source configuration
source configurations → nonrecursive incoming support → effective configuration → combat
effective configuration + PlayerProfile → WordKnowledge → inspector and board previews
fixed tick → spawn → BehaviorExecution → AttackDelivery → EffectResolution
           → status damage and movement → core and wave outcome
```

A `LexicalEntry` holds the spelling, score and senses. A `TowerDefinition` owns the base behavior specifications. Both are shared and read-only once loaded. `SemanticCatalog` loads V2 and supplies the standard projectile definition for dictionary-only words. V2 shares a lexical record between its tower and upgrade profiles and allows either profile to request generic behavior independently.

Each placed `TowerInstance` tracks its cell and terrain identity, three upgrade slots, board bonuses, incoming support and per-behavior cooldowns. `LevelDefinition` supplies the terrain identity at construction. `TowerConfiguration` resolves the definition, upgrades and word bonuses, then applies terrain once to compatible parameters after effect merges and attachment derivation. It computes incoming support from resolved source configurations and applies it to the recipient. Support is nonrecursive. Combat and the inspector consume the same effective parameters. Re-resolution preserves remaining cooldowns by source identity. Base identity is the definition behavior index. Independent contribution identity combines origin (slot upgrade, row or column), word and behavior index. Reinforcement retains the recipient identity and tracks its contributors, so a group can inherit its cooldown from a surviving source if the leading contribution is removed. Slot indices and shared object identity play no role.

Placement rescans the affected row and column. Preview uses the same scan and bonus accumulation with a shallow hypothetical occupancy. It resolves the candidate and any existing source configurations whose word bonuses would change, then uses the shared support calculation. Upgrade preview copies the slots, validates the proposal and resolves it with the recipient's terrain, board bonuses and incoming support. Prospective lookups leave the shared fallback definition cache untouched.

A `GameplayBehavior` specifies a trigger, targeting, optional delivery, ordered effects and parameter overrides. `TowerConfiguration` calculates typed parameters, including the Scrabble score budget and delivery tuning. Catalog Critical remains a damage roll and Pierce remains projectile geometry. Spread compiles to a delivery-free on-hit behavior with a pre-hit poison condition.

The V2 loader evaluates score-affine catalog parameters and supplies the single runtime upgrade representation. Authored catalog tests use the same loader. Combat fixtures may supply explicit behavior specifications. The legacy classifier remains offline for historical evaluation.

`TowerConfiguration.resolve` folds numeric modifiers across the installed set, resolves each base and candidate specification with those modifiers and board bonuses, and places or reinforces behavior candidates. It then derives recipient-relative direct and on-hit attachments and applies terrain once. Incoming support reads those source configurations, applies to the recipient once, and never feeds back into source bonuses. `TowerInstance` maintains source and effective configurations. Sessions use the same path for previews, committed commands, and restore. See [upgrade composition](design.md#upgrade-composition) for compatibility and stacking.

Board scans store canonical upgrades by axis in semantic mode. Earlier presets retain the fixed bonus mapping for replay. `UpgradeDefinition.weighted` creates a local contribution with scaled modifiers and shared read-only specifications. `TowerConfiguration` scales resolved payloads before reinforcement and attachments at derivation. Only catalog contributions enter this pipeline. No member reads another tower’s combined effects to make a board word.

## Execution order

Combat advances on fixed 1/60-second simulation steps driven by the scene. It spawns enemies and executes ready periodic behaviors in tower placement and definition order. Each behavior has its own cooldown. Aimed attacks stay ready when there is no target in reach, and targetless behaviors execute on schedule. The nearest-target search breaks ties by spawn order. Area and beam hits use spawn order, and piercing projectiles process the primary target before additional hits. A physical attack makes at most one critical roll for all its targets.

A hit resolves its effects in definition order and stops when the enemy dies. Hit records describe direct delivery targets. Wet conduction selects the first wet direct target before applying its effects, then resolves up to two distinct collateral hits outside the direct batch. Attached on-hit behaviors execute once per primary projectile batch in intrinsic-then-mechanical-contribution order, using the primary's pre-hit position. Conditional spread checks pre-hit poison. Splash, conduction, and poison transmission do not dispatch on-hit attachments. Field placement stores the resolved configuration, damage, position and source. After tower attacks, fields pulse in placement order against current enemies. Combat retains at most 64 fields and removes the oldest when full. Fields clear between waves.

`EnemyStatus` owns stacking and expiry. Equal burn, bleed or volatile strength keeps the earlier source. After field pulses, contagion snapshots eligible carriers in spawn order, then transmits before damage ticks and movement. The copied poison retains its source tower. Combined status damage credits burn if it contributes, then bleed if it contributes, otherwise the oldest contributing poison stack.

Combat removes an enemy before recording its kill. Killing a volatile enemy queues a blast at its death position with the mark's source tower. Blasts resolve after each tower's behaviors, each field pulse, and each enemy's damage tick. Blast deaths still emit kill records and cannot enqueue blasts. Leaks are removals without kill or blast processing.

`Combat.events` records the current step in execution order. Direct hits and kills carry the source tower and enemy. Kill and wave-clear listeners consume these records once at the end of the step. Source kill triggers use the credited tower, and proximity triggers use the death position. Attack triggers execute once on primary launch, including field placement and swarm volleys. Field pulses, splash, lightning arcs and death blasts carry the originating tower through to lethal damage. Any future summoned unit should carry its summoner as the damage source. The current swarm delivery is a volley.

## Session and presentation

A `LevelDefinition` supplies board dimensions, routes, terrain, wave specifications, initial core health, opening letters, and seeds. Use `LevelDefinition.create()` for authored or generated data. It returns null for invalid input. Routes require at least two in-bounds waypoints with nonzero orthogonal segments. Waves require positive counts, finite positive intervals and HP and speed multipliers, and an ordered mix of supported archetypes with strictly increasing cumulative cutoffs ending at 1. Armor bonuses are finite and nonnegative. Opening letters are uppercase A–Z and fit the starting rack capacity. Level construction does not consult the corpus.

The definition expands route waypoints into ordered cells and stores roads, blocked cells, and enhancements in one read-only typed terrain lookup. Unlisted in-bounds cells are ordinary terrain. Placement queries this same definition. The board draws distinct entrances and exits and marks merge and branch junctions using unique directed edges. The board applies the same tilt (vertical scale 0.8), zoom and translation to drawing and inverse picking. `src/presentation/lanes.gd` packs the four connected edges of each cell into a texel. Its shader rules a continuous channel through the network. On turns the displayed enemy follows a half-cell-radius arc between edge midpoints, with its heading tangent to the curve. This changes only presentation. Simulation positions, damage checks and snapshots remain on the original route. `Combat` assigns spawns round robin in definition order, uses each wave's mix and stat adjustments, and charges every leak against one core health pool. Enemy actors, spawn clocks, and wave progression belong to `Combat`. Restart keeps the definition and resets the rack and combat RNGs to their configured seeds. Authored levels default both streams to the level seed.

`Session` owns the frozen passive and purchased perk IDs, coin balance, rack, capacity, first reroll availability and grid. After stepping combat it adds the guaranteed reward to total earnings on a clear and credits the earnings delta before saving or finishing. Purchase commands validate the build phase, cost and capacity before changing run state or consuming RNG. Since v10 the rack RNG draws independently from the Scrabble bag. The corpus caches the first 1,000 catalog words by descending Zipf frequency, breaking ties alphabetically. A fresh rack qualifies with a single word of length five or more, or two disjoint short words, including repeats. After 16 failed draws the session inserts a random fitting common word, twice if short. Fixed openings and expansions skip filtering. Earlier presets fill vacancies before checking for rescue. On eligible refills, specialists can replace fresh draws within the original vacancy budget. Rescue prioritizes words that reuse retained letters and replaces unused fresh tiles first. Both insertions select positions with the rack RNG. The rack view owns display order, draft reservations, and a separate shuffle RNG. `board_words.gd` derives ordered member cells and enchantments. Rack signatures index words up to the configured capacity limit, and hints prune subsets that are absent from the sorted signature index. `PlayableCorpus` owns the validated catalog and dictionary, rack indexes, seed choices and cached fallback definitions. The application loads it once and shares it with each fresh session.

A wildcard is a literal `?` only on the rack. Hints check sorted signatures with the same exact-first remainder rule used to spend tiles. Draft letter assignments and tile indices stay in the view. Purchases checkpoint through session commands.

Combat owns the transient wave report. Read effective damage after defenses, capped at remaining HP. Direct hits and kills use existing events, income uses credited payouts, and movement records per-route high water marks and leaks. The view reads this report only after combat. No report data enters a save, RNG stream or planner evaluation. The session resets construction counts after a clear. Composition derives slot power from occupied installed slots before adding the two possible board sources.

### Elemental influence

The v11 selector enables influence on the session's elemental rules. Tune the threshold, radius and per-element steps in `src/elemental_influence.gd`. Each resolved tower has a source derived from its active element and total affinity. Physical towers have zero strength and can receive bonuses.

After board-word reconciliation, `TowerConfiguration.incoming_support` sums sources from the original configurations, including the recipient. Placement previews substitute changed neighbors and add the prospective tower's own contribution once. `with_support` applies damage, reach, rate and critical chance to the effective attack. `BehaviorExecution` handles excess cadence and critical chance. `EffectResolution` reads Water, Ice and Nature at impact. The enemy gauge retains its duration scale separately from its strength. Neither support nor pigment requires snapshot fields. Loading rebuilds them from the saved board and selector.

`src/influence_wash.gd` caches a weighted pigment map in cell coordinates. Its shader handles texture and transitions. The exact range indicator uses the gameplay radius. Rendering consumes no simulation RNG. Run `make test-game TEST=influence_test` for boundaries, overlapping influences, crossings, previews, restore and combat.

## Application lifecycle

`Progression` derives mastery from unique playable non-daily winning seeds whose length matches the completed schedule. The longest win unlocks the next tier, capped at ten letters. Passive requirements use level, distinct wins and discovered spellings. Only loadout preferences need extra profile fields.

`CampaignConfig.create` checks new campaign eligibility. Restore validates the frozen choices independently of current unlocks. Only the challenge feeds the generator. The opening supplies rack letters before normal draws. Daily attempts use fixed choices and restart as practice. `CampaignLifecycle` connects session events to checkpoint, discovery and completion records. It compares progression before and after an attempt using discovery provenance across reloads.

`main.gd` owns the shared `PlayableCorpus`, typed `ApplicationSettings`, `PlayerProfile`, `WordcraftPersistence`, navigation, and the current campaign. A campaign holds an application-owned `CampaignAttempt`, an immutable `LevelDefinition`, and a mutable `GameSession`. The session and `Combat` run in headless tests independently of the application. The coordinator mounts menu screens for each visit and uses signals from the seed, settings, and campaign views to navigate.

`campaign_view.gd` translates gameplay input into session commands, drives fixed ticks, and owns presentation state such as tower selection and the rack draft. `board_view.gd` draws the board and combat. `rack_view.gd` handles display order and reservations. `tower_inspector.gd` shows resolved attacks, upgrade slots and prospective changes. It matches behaviors by a stable identifier derived from their original specification and matches stat rows by effect or parameter key.

The pause and completion overlays leave the board visible and disable gameplay processing. The main menu, seed screen, and settings detach the board. Continue reattaches the retained campaign view and session during the same launch. Startup validates the durable checkpoint with the shared corpus and holds the recovered session until Continue constructs its view. Ordinary campaign previews preserve Continue until Start commits a replacement. Restart and daily replacements use a confirmation dialog. Restart calls the session's restart operation to build fresh mutable state from the same configuration, definition and corpus. Completion disables Continue and offers a replay, seed selection, and the main menu. Window focus and browser visibility changes leave the campaign state unchanged.

Settings are application-scoped and shared with the reusable settings screen. Default speed initializes each new run and updates a retained campaign when changed. The campaign header can override speed for that run. Reduced motion changes drawing only. Dictionary and Statistics read the application profile. The Dictionary uses a bounded page of discovered entries and shares behavior and stat descriptors with the tower inspector through `MechanicPresentation`. The internal playable dictionary and semantic corpus supply validation and mechanics.

## Local persistence

The application coordinates initialization, pre-wave and post-wave checkpoints, campaign replacement, and completion. Persistence stages a replacement before the application discards an unfinished run with a checkpoint. The completion view receives the result and discovery summary from the application. `GameSession` signals successful build commands and checkpoint boundaries. Successful construction and upgrade commands emit typed word-use batches after applying their changes. The application registers discoveries before saving build checkpoints. Restoration rebuilds board enchantments without emitting word-use events. The settings screen reports committed control changes to the application. The board and settings consumers work with the session and settings models directly.

`WordcraftPersistence` owns record versions, preference validation, and recovery feedback. `LocalRecords` reads and atomically replaces independent game files under `user://records-v9/` and settings under `user://records/`. Each JSON record has a `kind`, an integer `version`, and a `data` object. Files are limited to 2 MiB. A sibling staging file is flushed and closed before rename. Startup reads the committed file, so a staging file left by an interruption cannot shadow it. Godot syncs Web files to origin-local IndexedDB asynchronously. The Web package reports sync errors in the UI. Closing a tab before the browser commits a write can leave the previous durable checkpoint.

| Record | Payload |
| --- | --- |
| `settings.json` | `speed` (0 for ×1, 1 for ×2, 2 for ×4) and `reduced_motion` (boolean). Missing keys default to ×1 and false. Additional preference fields have their own validation and defaults. |
| `profile.json` v2 | Optional opening preferences by length and last passive, discoveries, completed results keyed by attempt ID, and official registrations keyed by UTC date with attempt ID and ruleset. Version 1 starts with empty registrations and retains discoveries and results. |
| `campaign.json` v4 | Attempt ID, gameplay ruleset, optional daily context, and the build payload. Continue accepts current production builds and ordinary v7 builds with their original schedules and chosen passives. A pending v7 choice defaults to Shorthand. Older builds remain readable for discovery recovery. |
| Campaign build | `level`, `rack`, `capacity`, `coins`, `constructions` (current phase placements), `exchanges`, `mode`, `opening`, `buff` (equipped passive), ordered `perks`, rack `rng`, ordered `towers`, and `combat`. |
| Campaign `level` | Balance selector, board dimensions, ordered routes as expanded cells, blocked and enhanced terrain, ordered wave specifications with enemy mixes and armor bonuses, initial core HP, opening letters, seed word, and level/rack/combat seeds. Roads come from the routes. |
| Campaign `towers` | Cell, base word, three nullable upgrade slots, and cooldowns keyed by resolved behavior identity. Tower ordering determines combat iteration and associates fractional income with its producer. |
| Campaign `combat` | Completed wave count, current core HP, total coins earned, fractional income per tower, and combat RNG state. Transient enemies, status effects, fields, timers, and visual effects stay in live combat. |

Seeds and RNG states use canonical signed decimal strings to retain 64 bits. Simulation floats use sixteen lowercase hex digits representing the eight little-endian bytes of each double. This preserves exact values through Godot's JSON parser. Restoration validates bounded geometry, waves and resources, dictionary references, unique buildable positions, upgrade slots, and cooldown counts before publishing a session. It rebuilds occupancy, board words, terrain modifiers, tower configurations and incoming support using gameplay rules. It does not run purchases, rewards or random draws. The session credits changes to combat earnings within each fixed step.

The saved level remains the source of route, wave, and terrain data when the generator changes. Checkpoints depend on the installed corpus and gameplay rules to interpret tower words, upgrades, and behavior ordering. Missing words and incompatible layouts fail validation. The save version identifies the wire format. The gameplay ruleset identifies simulation compatibility. Retired checkpoints display new-run feedback and remain on disk until replacement. The application can still recover committed discoveries from a validated older build. Unknown, corrupt, and invalid records stay on disk until the player starts a new campaign or changes preferences. Development launches with an authored level or explicit seed and injected fixtures bypass player storage. Headless runs use storage only when a test supplies a directory.

Each completed attempt writes a separate `completion-<attempt>.json` recovery record, then writes the result to the profile. The native path clears normal recovery files after the profile write. The browser keeps recovery files until a later launch reads the corresponding result from IndexedDB. This lets the next campaign write its own checkpoint independently of the previous completion. Startup reconciles receipts by attempt ID and suppresses Continue for completed attempts. Failed completion writes remain pending in memory. When both result and recovery writes fail, checkpoint replacement waits for a later save boundary to retry.

Browser storage sync is asynchronous across these files. Closing or reloading before either the receipt or the profile result reaches IndexedDB can restore the earlier build checkpoint, and recent discoveries can likewise be lost before sync. A durable, validated checkpoint can recover its committed tower, upgrade and board roles when the profile write was interrupted. Recovery keeps prior provenance, records unknown discovery time as null, and emits no gameplay signals. Once either the result or its receipt is durable, startup can recover the completion and deduplicate it. Invalid profiles remain on disk with progression writes disabled until the player confirms Reset profile in Statistics. The reset changes only the profile. Unresolved campaign completion receipts can still be recovered. Reset profile in Settings also clears the current checkpoint and completion receipts, and returns to the first-time welcome. Application settings are preserved.
## First-time tutorial

The profile records the welcome decision and menu note progress. The tutorial uses a validated HEY loadout and its own authored level and scheduled racks. Its build checkpoints carry the current lesson and follow the usual pre-wave rewind on reload. Tutorial results use the ordinary completion record and qualify for mastery. Replay starts a new attempt through the usual setup and replacement path.

## Daily challenge and result sharing

`DailyChallenge` hashes the UTC date and seed schedule version using the generator's stable spelling hash, then takes the index modulo a fixed ordered pool of playable seeds. `LevelGenerator` builds the campaign from that seed. Update the gameplay ruleset when changing the pool, selection, generator, or gameplay rules that affect comparable results. Advance the separate seed schedule version only when changing the schedule. Checkpoints store the generated level and require the current daily ruleset and standardized loadout. History and share text retain the original date and version even when older rules can no longer be played.

The application creates the starting checkpoint before registering the official attempt in the profile. A checkpoint alone can resume registration after interruption, and a failed checkpoint write leaves participation unchanged. The profile stores the date, ruleset and attempt ID for one official attempt per day. Completed results use the shared completion and receipt flow. An official completion receipt can recover a result and establish participation when the profile write was interrupted. A registration with neither a matching resumable checkpoint nor a result is shown as abandoned. A conflicting official checkpoint cannot claim an already registered date.

Web official gameplay waits for readback of the matching checkpoint and registration from Godot's IndexedDB store. A timeout leaves the checkpoint available for retry and offers practice. This check confirms the start's persisted state at that moment. Later checkpoint updates, abandonment by replacement, and completion still use asynchronous storage. A reload before replacement commits can restore the older checkpoint. A reload before completion or its receipt commits can restore the pre-wave checkpoint. Clearing site data or resetting a damaged profile can remove participation history. Integrity is local to the browser origin or native save directory. Concurrent tabs, storage edits, and changes to the system clock are outside the supported guarantees.

`DailyScreen` reads the profile and current attempt for its status and history. `ResultShare` formats public text from the existing result record. `ResultCopy` handles clipboard success and selectable text fallback. Gameplay code receives the same level and session inputs for every mode.


## Balance selection

`src/balance.gd` defines the read-only public parameters and parses a version name followed by optional `:key=value` overrides. The production default is tiers-v11. The [tier report](tiers.md) describes v8. Length drives wave difficulty, with a smaller score adjustment. Keep prior presets stable when adding a new version. The generator and authored level factory apply count, health and core once, then store the selector alongside the schedule in `LevelDefinition`. Restart reuses the level. Snapshot restoration reads the stored schedule and parses the selector for session purchases and rewards. Missing selectors identify pre-patch builds. Experimental snapshots can be restored in memory. Player storage excludes experimental selectors.

Use an isolated development launch with an explicit seed or `--authored`. After `make import`, for example, run

```bash
bash scripts/godot-local.sh godot --path . -- --seed-word=CAT --balance=original-v3
bash scripts/godot-local.sh godot --path . -- --seed-word=CAT --balance=development-v7:reward=1:late=0.25
```

`count` scales original integer counts before rounding. Health scales by `health × (1 + growth × progress²)` where progress runs from zero to one. `core`, `first` and `reward` are integer starting HP, first reroll price and clear payout. `swap` and `wildcard` set tile prices. `opening` sets starting coins and `producer` and `pool` set per-tower and shared wave income limits. Zero blocks tower payouts even under Patron. Older presets default to unlimited tower income. Capped experiments use the new Patron effect. `initial` and `free_builds` set the opening and recurring free placements, `fee` is the subsequent coin price, and `slot_power` is additive per occupied slot. The experimental `late` factor multiplies health by (1 + late × progress³), defaulting to zero. Repeat pricing and rack limits live in `GameSession`. The headless runner takes the same selector after a policy and slash. See [reproduction commands](development.md#reproduce).

`src/passives.gd` stores effect inputs, descriptions and the perk price ladder. From v6 onward the session derives the next three perks from the level seed, purchase count and remaining registry order. Restore validates each ordered purchase against its offer. Keep pool order stable within a ruleset. Combat resets both income counters at wave start. Only fractional balances cross build checkpoints. Starting funds stay separate from earned coins. Apply the frozen passive and validated purchases before restoring towers.

When publishing a changed balance, add a named preset, set the default and advance `GameSession.RULESET` for checkpoint and daily comparability. Preserve earlier results and registration dates. Change record versions for incompatible serialization changes and test recovery separately. Temporary overrides require no version change.

## Word-seeded levels

`level_generator.gd` normalizes 3–10 ASCII letters using `word_rules.gd`, which also supplies the canonical total Scrabble score. The campaign flow checks membership through `PlayableCorpus` before calling the generator. The generator has no corpus dependency. The spelling seed uses 32-bit FNV-1a over uppercase ASCII (offset 2166136261, XOR each byte, multiply by 16777619, mask to 32 bits). The five streams hash the spelling followed by `:route`, `:terrain`, `:waves`, `:rack`, or `:combat`. The rack supplements the supplied opening with the existing seeded draws.

The route builder selects independent lanes, converging lanes, or a reversed two-lane merge that forms a branch. Lane bands leave a spare row between independent arms. Spaced turn columns keep repeated vertical runs apart. Two to four shifts between selected rows produce complete paths with straight runs. Feeders join explicitly selected straight cells and reuse the spine’s suffix. A reversed merge reuses a prefix. Seeded reflection and 25% transposition vary orientation. The validator checks perimeter endpoints, orthogonal continuity, endpoint roles, unique cells, directed acyclicity, contiguous shared prefixes or suffixes, at most one split, at most eight bends per route, at most 50% road coverage, and no parallel adjacency longer than two edge pairs. Each route spans at least `max(width, height) + 2` transitions and at most `width + height + 4`. Route generation makes up to 12 attempts, then validates a fixed two-shift route under the same orientation transform. Score and terrain draws play no role in route selection.

Before terrain generation, route validation reserves vacant cells between parallel edges two cells apart, a four-cell corridor along each axis, and at least six orthogonally adjacent build sites per route. With `N` non-road cells and total score `S`, the blocked quota is `round(N × lerp(0.05, 0.15, clamp((S − 3) / 32, 0, 1)))`. Blocked groups grow orthogonally toward seeded sizes of two to four cells, limited by remaining quota and free neighbors. Cluster origins and growth favor the perimeter or sites more than two Manhattan steps from a road. The enhancement quota is `round(N × 0.05)`. Enhancement cells are sampled without replacement within two Manhattan steps of the road and receive one of the six identities.

For a campaign of length `L`, let `p = wave_index / (L − 1)` for the zero-based index, `d = (S − 3) / (S + 15)`, and `m` be one seeded mix adjustment between −0.03 and 0.03. The table gives the original schedule. For the v8 difficulty and health adjustments see the [tier report](tiers.md). Apply [balance selection](#balance-selection) to the count and HP rows before constructing each wave.

| Parameter | Formula |
| --- | --- |
| Original count | `4 + round(2d + p × (7 + 0.6L + 5d))` |
| Original HP multiplier | `0.90 + 0.28d + p × (1.45 + 0.9d)` |
| Speed multiplier | `1 + 0.15p` |
| Spawn interval (seconds) | `0.92 − 0.42p` |
| Runner share after the opening wave | `0.07 + 0.18p + 0.12d + m` |
| Tank share from the midpoint (`p ≥ 0.5`) | `0.03 + 0.09p + 0.09d − m` |

The opening wave contains only standard enemies. Later waves fill the remaining share with standard enemies. Archetype armor uses its base value.

## Discovery and presentation

`PlayerProfile` stores one discovery record per tower, upgrade and board-word role. Construction records the tower and upgrade roles together. Loading an older profile fills missing upgrade records using the tower discovery’s provenance. The application connects successful session commands to the existing profile write before checkpointing. `WordKnowledge` reads the live profile for previews and Dictionary role details. All attempt modes use the same view and profile. Gameplay definitions, configuration resolution, validation, combat and level generation have no profile dependency.

The campaign view obtains the authoritative placement result from the session. If any formed board role is unknown, the view withholds the whole prospective configuration, including incoming support and coverage. An enchantment can affect an existing tower that supplies prospective support. Board preview lines use the word’s geometry, and the inspector shows its spelling. An unknown tower role also withholds that configuration. An unknown upgrade role leaves the current configuration visible and allows only slot, spelling, score and eligibility details for the proposed change. The shared mechanic descriptors explain direct mechanics, while combat feedback conveys interactions.

Compatible self-upgrades merge in configuration resolution and keep the base behavior’s identity for comparisons and cooldown restoration.

## Reaction feedback

`EffectResolution` emits `Combat.reacted` after resolving collateral targets and before direct lethal damage. The event captures the source position, prior and incoming elements, special, affected positions and optional field. `CampaignLifecycle` records first occurrences in the optional profile reactions map with the same attempt and timestamp provenance as words. It notifies the scene only on first discovery. Previous profiles start empty. No reaction data is required to resume a build.

`CombatFeedback` independently merges nearby repeated events and holds up to 24 flourishes. The board draws fields from live combat state and uses presentation time for flourishes. `src/presentation/` supplies immediate-mode vector plates, shared timing and screen-space Ink transfers. Capture rack positions before a successful command clears the source controls. Animation never credits currency or changes combat.

## Source map

| Change | Start here |
| --- | --- |
| Balance and fixed-seed experiments | `src/balance.gd`, `tests/balance.gd`, [report](tiers.md) |
| Progression and loadouts | `src/progression.gd`, `src/campaign_config.gd`, `src/campaign_lifecycle.gd`, `src/shop_view.gd` |
| First-time tutorial | `src/tutorial_campaign.gd`, `src/tutorial_note.gd`, `src/main.gd`, `src/campaign_view.gd` |
| Daily selection, attempts and sharing | `src/daily_challenge.gd`, `src/campaign_attempt.gd`, `src/result_share.gd` |
| Level authoring and terrain lookup | `src/default_level.gd`, `src/level_definition.gd` |
| Word-seeded levels | `src/level_generator.gd`, `src/generated_routes.gd`, `src/generated_terrain.gd` |
| Local persistence | `src/persistence.gd`, `src/local_records.gd`, `src/snapshot_values.gd` |
| Application navigation and settings | `src/main.gd`, `src/application_settings.gd`, `src/settings_screen.gd`, `src/seed_selection.gd` |
| Shared corpus and indexes | `src/playable_corpus.gd` |
| Rack, word validation, purchases and placement | `src/session.gd`, `src/board_words.gd`, `src/passives.gd` |
| Tower and upgrade parameters | `src/tower_configuration.gd`, `src/upgrade_definition.gd` |
| Ticks, targeting, effects and statuses | `src/combat.gd`, `src/behavior_execution.gd`, `src/attack_delivery.gd`, `src/effect_resolution.gd`, `src/enemy_status.gd` |
| Input, draft, board drawing and inspector | `src/campaign_view.gd`, `src/rack_view.gd`, `src/board_view.gd`, `src/tower_inspector.gd` |
| Discovery policy and shared mechanic text | `src/word_knowledge.gd`, `src/player_profile.gd`, `src/mechanic_presentation.gd` |
| Catalog loading and generation | `src/semantic_catalog.gd`, `tools/semantic/` |

## Testing

Use `tests/game_fixture.gd` for explicit rack letters, balances, placement, upgrades, stationary enemies and bounded fixed ticks. Set up only the state needed for the assertion, then call the public session command or run the simulation. Use the seeded opening and replay tests for draw and campaign determinism.

For UI behavior, follow `tests/scene_test.gd`. Instantiate `scenes/main.tscn` with a fixture corpus for menu tests or a fixture session for direct campaign tests before adding it to the tree. Disable automatic physics and drive the scene's callbacks and button signals, checking that controls are enabled before simulating a press. Assert observable state and feedback, and exit nonzero on failure. Browser smoke covers the exported application and real browser input.

Run `make generation-report` for the 512-word sweep, a compact summary, and a 12-map PNG contact sheet. `make generation-screenshot SEED_WORD=GIZMO` captures the real main scene on a graphical desktop through its development seed argument. Both write to `build/`.

# Architecture

The Godot scene translates input into session commands and draws state. The session coordinates the rack, lexicon, occupancy and combat. The catalog is generated offline and shipped as static data.

```text
versioned catalog → SemanticCatalog → LexicalEntry + TowerDefinition + UpgradeDefinition
placement and upgrades → TowerInstance + board enchantments → TowerConfiguration
fixed tick → spawn → BehaviorExecution → AttackDelivery → EffectResolution
           → status damage and movement → core and wave outcome
```

A `LexicalEntry` holds the spelling, score and senses. A `TowerDefinition` owns the base behavior specifications. Both are shared and read-only once loaded. `SemanticCatalog` loads V1 and V2 and supplies the standard projectile definition for dictionary-only words. V2 shares a lexical record between its tower and upgrade profiles and allows either profile to request generic behavior independently.

Each placed `TowerInstance` owns its cell, three upgrade slots, board bonuses, per-behavior cooldowns, nearby support bonuses and effective `TowerConfiguration`. Board placement rescans the affected row and column, then rebuilds bonuses and resolves configurations from the base and installed upgrade definitions. Resolving again preserves cooldowns of retained behavior specifications. Placement preview scans hypothetical occupancy. Upgrade preview resolves a copy of the slots using the same validation as installation. Placement and upgrades refresh support from base configurations after resolving board and upgrade bonuses. The inspector and execution read the same effective parameters, and upgrade previews apply the current incoming support.

A `GameplayBehavior` specifies a trigger, targeting, optional delivery, ordered effects and parameter overrides. `TowerConfiguration` calculates typed parameters, including the legacy shared power budget and delivery tuning. Catalog Critical remains a damage roll and Pierce remains projectile geometry. Spread compiles to a delivery-free on-hit behavior with a pre-hit poison condition.

V1 compatibility uses provisional fixture upgrades. V2 resolves declarative parameter modifications, effect attachments, and additional behaviors from the catalog. The resolver folds upgrades in lexical order so moving a word between slots preserves the effective configuration. Upgrades contribute parameter bonuses, effect specifications, and additional attack, utility, and on-hit behaviors. Base definitions remain shared. Effect overrides and attached behavior parameters are resolved per tower.

## Execution order

Combat advances on fixed 1/60-second simulation steps driven by the scene. It spawns enemies and executes ready periodic behaviors in tower placement and definition order. Each behavior has its own cooldown. Aimed attacks stay ready when there is no target in reach, and targetless behaviors execute on schedule. The nearest-target search breaks ties by spawn order. Area and beam hits use spawn order, and piercing projectiles process the primary target before additional hits. A physical attack makes at most one critical roll for all its targets.

A hit resolves its effects in definition order and stops when the enemy dies. Hit records describe direct delivery targets. Wet conduction selects the first wet direct target before applying its effects, then resolves up to two distinct collateral hits outside the direct batch. Attached on-hit behaviors execute once per primary projectile batch in base-then-lexical-upgrade order, using the primary's pre-hit position. Legacy Spread checks pre-hit poison. Splash, conduction, and poison transmission do not dispatch on-hit attachments. Field placement stores the resolved configuration, damage, position and source. After tower attacks, fields pulse in placement order against current enemies. Combat retains at most 64 fields and removes the oldest when full. Fields clear between waves.

`EnemyStatus` owns stacking and expiry. Equal burn, bleed or volatile strength keeps the earlier source. After field pulses, contagion snapshots eligible carriers in spawn order, then transmits before damage ticks and movement. The copied poison retains its source tower. Combined status damage credits burn if it contributes, then bleed if it contributes, otherwise the oldest contributing poison stack.

Combat removes an enemy before recording its kill. Killing a volatile enemy queues a blast at its death position with the mark's source tower. Blasts resolve after each tower's behaviors, each field pulse, and each enemy's damage tick. Blast deaths still emit kill records and cannot enqueue blasts. Leaks are removals without kill or blast processing.

`Combat.events` records the current step in execution order. Direct hits and kills carry the source tower and enemy. Kill and wave-clear listeners consume these records once at the end of the step. Source kill triggers use the credited tower, and proximity triggers use the death position. Attack triggers execute once on primary launch, including field placement and swarm volleys. Field pulses, splash, lightning arcs and death blasts carry the originating tower through to lethal damage. Any future summoned unit should carry its summoner as the damage source. The current swarm delivery is a volley. Legacy fixture mappings apply only to V1 and legacy local test sessions.

## Session and presentation

An authored `LevelDefinition` supplies board dimensions, routes, wave specifications, initial core health, opening letters, and the seed. Use `LevelDefinition.create()` for authored or generated data. It returns null for invalid input. Routes require at least two in-bounds waypoints with nonzero orthogonal segments. Waves require positive counts, finite positive intervals and HP and speed multipliers, and an ordered mix of supported archetypes with strictly increasing cumulative cutoffs ending at 1. Armor bonuses are finite and nonnegative. Opening letters are uppercase A–Z and fit the starting rack capacity. Level construction does not consult the corpus.

The definition expands route waypoints into ordered cells and derives road occupancy from those cells. The board draws entrances and distinct exits from route endpoints and applies a uniform display transform to the grid, combat, and pointer input. `Combat` assigns spawns to routes in authored order, uses each wave's mix and stat adjustments, and charges every leak against one core health pool. Enemy actors, spawn clocks, and wave progression belong to `Combat`. Restart keeps the definition and starts both gameplay RNGs again from its seed.

`Session` owns the coin balance, rack, capacity, free rerolls and grid. It credits each change in the combat earnings total after stepping combat. Purchase commands validate the build phase, cost and capacity before changing run state or consuming RNG. The rack view owns display order and draft reservations. `board_words.gd` derives ordered member cells and enchantments. Rack signatures index words up to the configured capacity limit, and hints prune subsets that are absent from the sorted signature index. Restart reuses the validated lexicon and rack indexes with a fresh combat and run state.

`main.gd` coordinates layout and session commands. `board_view.gd` draws the board and combat, `rack_view.gd` handles display order and draft reservations, and `tower_inspector.gd` shows resolved attacks, upgrade slots and prospective changes. See the [UI conventions](ui.md).

## Source map

| Change | Start here |
| --- | --- |
| Level authoring and validation | `src/default_level.gd`, `src/level_definition.gd` |
| Rack, word validation, purchases and placement | `src/session.gd`, `src/board_words.gd` |
| Tower and upgrade parameters | `src/tower_configuration.gd`, `src/upgrade_definition.gd` |
| Ticks, targeting, effects and statuses | `src/combat.gd`, `src/behavior_execution.gd`, `src/attack_delivery.gd`, `src/effect_resolution.gd`, `src/enemy_status.gd` |
| Input, draft, board drawing and inspector | `src/main.gd`, `src/rack_view.gd`, `src/board_view.gd`, `src/tower_inspector.gd` |
| Catalog loading and generation | `src/semantic_catalog.gd`, `tools/semantic/` |

## Testing

Use `tests/game_fixture.gd` for explicit rack letters, balances, placement, upgrades, stationary enemies and bounded fixed ticks. Set up only the state needed for the assertion, then call the public session command or run the simulation. Use the seeded opening and replay tests for draw and campaign determinism.

For UI behavior, follow `tests/scene_test.gd`. Instantiate `scenes/main.tscn` with a fixture session before adding it to the tree. Disable automatic physics and drive the scene's callbacks and button signals, checking that controls are enabled before simulating a press. Assert observable state and feedback, and exit nonzero on failure. Browser smoke covers the exported application and real browser input.

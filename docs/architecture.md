# Architecture

The Godot scene translates input into session commands and draws state. The session coordinates the rack, lexicon, occupancy and combat. The catalog is generated offline and shipped as static data.

```text
version 1 catalog → SemanticCatalog → LexicalEntry + TowerDefinition
placement and upgrades → TowerInstance + board enchantments → TowerConfiguration
fixed tick → spawn → BehaviorExecution → AttackDelivery → EffectResolution
           → status damage and movement → core and wave outcome
```

A `LexicalEntry` holds the spelling, score and senses. A `TowerDefinition` owns the base behavior specifications. Both are shared and read-only once loaded. `SemanticCatalog` is the compatibility boundary for the version 1 JSON and supplies the standard projectile definition for dictionary-only words.

Each placed `TowerInstance` owns its cell, three upgrade slots, board bonuses, per-behavior cooldowns and effective `TowerConfiguration`. Board placement rescans the affected row and column, then rebuilds bonuses and resolves configurations from the base and installed upgrade definitions. Resolving again preserves cooldowns and cannot compound earlier bonuses. Placement preview scans hypothetical occupancy. Upgrade preview resolves a copy of the slots using the same validation as installation. The inspector and execution read the same effective parameters.

A `GameplayBehavior` specifies a trigger, targeting, optional delivery, ordered effects and parameter overrides. `TowerConfiguration` calculates typed parameters, including the legacy shared power budget and delivery tuning. Catalog Critical remains a damage roll and Pierce remains projectile geometry. Spread compiles to a delivery-free on-hit behavior with a pre-hit poison condition.

`UpgradeDefinition` identifies the fixture words and supplies the score-based fallback. The resolver folds upgrades in lexical order so moving a word between slots preserves the effective configuration. Upgrades contribute parameter bonuses, effect specifications, and delivery-free behaviors. Base definitions remain shared. Effect overrides and attached behavior parameters are resolved per tower.

## Execution order

Combat advances on fixed 1/60-second simulation steps driven by the scene. It spawns first, processes towers in placement order and executes their ready periodic behaviors in definition order. Each behavior has its own cooldown and stays ready when there is no target in reach. The nearest-target search breaks ties by spawn order. Area and beam hits use spawn order, and piercing projectiles process the primary target before additional hits. A physical attack makes at most one critical roll for all its targets.

A hit resolves its effects in definition order and stops when the enemy dies. Hit records describe direct delivery targets. Wet conduction selects the first wet direct target before applying its effects, then resolves up to two distinct collateral hits outside the direct batch. Attached on-hit behaviors execute once per primary projectile batch in base-then-lexical-upgrade order, using the primary's pre-hit position. Legacy Spread checks pre-hit poison. Splash, conduction, and poison transmission do not dispatch on-hit attachments. Field placement stores the resolved configuration, damage, position and source. After tower attacks, fields pulse in placement order against current enemies. Combat retains at most 64 fields and removes the oldest when full. Fields clear between waves.

`EnemyStatus` owns stacking and expiry. Equal burn, bleed or volatile strength keeps the earlier source. After field pulses, contagion snapshots eligible carriers in spawn order, then transmits before damage ticks and movement. The copied poison retains its source tower. Combined status damage credits burn if it contributes, then bleed if it contributes, otherwise the oldest contributing poison stack.

Combat removes an enemy before recording its kill. Killing a volatile enemy queues a blast at its death position with the mark's source tower. Blasts resolve after each tower's behaviors, each field pulse, and each enemy's damage tick. Blast deaths still emit kill records and cannot enqueue blasts. Leaks are removals without kill or blast processing.

`Combat.events` records the current step in execution order. Direct hits and kills carry the source tower and enemy. Wave clear carries the wave number. Events are observations and are never replayed as triggers. Fixture mappings apply at the catalog boundary for both semantic and dictionary entries. The generated catalog and classifier do not need to change.

## Session and presentation

`Session` owns the rack, grid and occupancy, and replenishes the rack on entering another build phase. `board_words.gd` derives ordered member cells and enchantments. Rack signatures index only words that fit ten tiles, and hints query unique subsets of available letters.

`main.gd` coordinates layout and session commands. `board_view.gd` draws the board and combat, `rack_view.gd` handles display order and draft reservations, and `tower_inspector.gd` shows resolved attacks, upgrade slots and prospective changes. See the [UI conventions](ui.md).

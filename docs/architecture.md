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

`UpgradeDefinition` identifies the five fixtures and supplies the score-based fallback. The resolver folds upgrades in lexical order so moving a word between slots preserves the effective configuration. Upgrades contribute parameter bonuses, effect specifications, and delivery-free behaviors. Base definitions remain shared. Effect overrides and attached behavior parameters are resolved per tower.

## Execution order

Combat advances on fixed 1/60-second simulation steps driven by the scene. It spawns first, processes towers in placement order and executes their ready periodic behaviors in definition order. Each behavior has its own cooldown and stays ready when there is no target in reach. The nearest-target search breaks ties by spawn order. Area and beam hits use spawn order, and piercing projectiles process the primary target before additional hits. A physical attack makes at most one critical roll for all its targets.

A hit resolves its effects in resolved order. Each attached on-hit behavior runs once after the primary hit batch, starting with the base behavior's attachment and then upgrade attachments in lexical order. Spread checks whether the primary target was poisoned before the batch, then applies a weaker poison to other nearby live enemies. Explosion uses the primary target's impact position before direct effects move it. Secondary applications do not emit hit events or execute attached behaviors. A secondary that kills can still produce a kill record.

`EnemyStatus` owns stacking and expiry. Poison retains the latest five applications and removes the oldest when full. Burn retains the longest remaining duration and the strongest rate, with equal rates leaving attribution with the earlier source. Slow and stun keep the longest remaining duration. Status damage resolves before control expiry and movement, and burn checks poison after that tick's poison expiry. Impact and status damage both report deaths through Combat.

`Combat.events` contains records for the most recent step in execution order. Hits carry the source tower and enemy. Direct kills credit the damaging tower. Combined status damage credits burn when burn contributes, otherwise the oldest contributing poison stack. Wave clear carries the wave number and has no source or target. Events are observations, with no automatic dispatch or event replay. This keeps existing execution bounded and gives future kill and wave-clear triggers explicit inputs.

## Session and presentation

`Session` owns the rack, grid and occupancy, and replenishes the rack on entering another build phase. `board_words.gd` derives ordered member cells and enchantments. Rack signatures index only words that fit ten tiles, and hints query unique subsets of available letters.

`main.gd` coordinates layout and session commands. `board_view.gd` draws the board and combat, `rack_view.gd` handles display order and draft reservations, and `tower_inspector.gd` shows resolved attacks, upgrade slots and prospective changes. See the [UI conventions](ui.md).

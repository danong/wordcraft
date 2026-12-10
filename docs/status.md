# Project status

Wordcraft ships a 79,758-word playable dictionary and 3,598-entry semantic catalog. Spell words to build and upgrade towers, combine tower initials for board enchantments, and defend the core through ten waves. Friendly support modifies attack and periodic behavior. Coins buy extra rerolls and increase the run's rack capacity from ten to sixteen. See the [rules](design.md) and [UI conventions](ui.md).

The runtime and offline tooling support the [V2 catalog contract](../tools/semantic/README.md). Both roles can use specialized profiles or select generic behavior independently. The shipped corpus remains on V1. The offline V2 classifier generates both profiles from one selected WordNet sense and has a 33-word generated sample verified by the Godot runtime.

## Verification

- Headless fixtures configure letters, coins, towers, upgrades and enemies directly. The scene suite exercises composition, placement, upgrade previews and replacement, purchase availability, payout feedback, and restart.
- The generated sample verifies runtime loading, support, burn and splash upgrades, and reduced periodic upgrade income. The cached MiniLM evaluation matched 18 of 24 held-out expectations, with 9 of 24 generic results per role. The [threshold sweep](../tools/semantic/README.md#measured-trade-offs) records specialization, diversity and evidence strength.
- The authored V2 fixture covers catalog validation, placement, upgrade preview and installation, multi-behavior resolution, combat, income, and support. The offline tool validates and emits the same fixture without model inference.
- Combat tests verify support refreshes after placement and upgrades, supported previews match installed stats, and fixed ticks reuse effective configurations. Seed 42 replays cover draw and campaign determinism.
- `make verify` passed with Godot 4.7.1 and Chromium at 1120×810. The existing export also passed the upgrade scenario at 800×600. The Web package excludes test fixtures. See the [development commands](../README.md#verify-and-export) for targeted tests, browser scenarios, and screenshots.

## Remaining work

Balance, broader semantic coverage, production corpus migration, and phone layouts remain open. Run progression and coins reset on restart.

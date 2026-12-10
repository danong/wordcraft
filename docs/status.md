# Project status

The MVP is ready for feedback. The seed 42 opening supports FIRE and STONE, and a browser player can place towers, inspect mechanics, spell board words, clear waves, and restart.

- Verified with Godot 4.7.1 and Python unit checks. The representative generated-catalog replay won wave 10 with 20 core HP. A run with no defenses lost on wave 3.
- `make test` and `make web` passed with Godot 4.7.1; the default Web export is approximately 15 MiB. This session could not rerun Chromium checks because sandbox networking blocked the local HTTP bind and Chromium debugging port.
- The corpus includes 79,758 playable words and 3,598 semantic entries. It preserves the previous 598 semantic definitions.
- Remaining validation is human balance feedback and broader desktop browser coverage. The nearest-target policy and shared seed are intentional MVP choices. HARPOON uses Pierce. A dedicated pull mechanic can be considered after playtesting.

The rack now reserves tiles during keyboard composition without a text box. HOT and ROT are curated WordNet entries. The broader ESDB dictionary lets words without semantic entries use standard towers.

The game is now named wordcraft. The board uses dotted corners and text glyphs for tracks, towers, enemies, the core, and attacks. The draft row is blank until tiles are pulled and centers the letters as the word grows.

Use `make corpus DICTIONARY_SIZE=70` for the broader dictionary or change `SEMANTIC_WORDS` to tune the semantic budget independently. See the [corpus guide](../tools/semantic/README.md).

The terminal UI uses connected routes, directional entrance markers and amber word guides. The rack supports mouse composition and display-only shuffle, and the inspector shows aligned combat metrics and descriptions. See [UI conventions](ui.md).

Verified with `make test`, `make web`, and Chromium. The browser run covered mouse and keyboard composition, shuffle with a reserved tile, placement, a cleared wave, rack replenishment, restart, and catalog and dictionary-only towers. Reviewed screenshots at 1120×810 during combat and 800×600 in build. The full gameplay smoke also passed at 800×600. Crossing-word visuals and phone-size layouts were outside the browser check.

## Gameplay behavior refactor

The version 1 catalog now loads into typed lexical entries and tower definitions. Towers resolve their behavior parameters from base definitions and board bonuses, and each periodic behavior has its own cooldown. Spread uses a delivery-free on-hit behavior. Hit, kill, and wave-clear records carry the attribution needed for future triggers.

`make test` and `make web` passed with Godot 4.7.1. Focused tests cover cooldown and hit order, poison spread gating and kill attribution, wave-clear records, and board bonus removal. Seed 42 fixture and full-catalog replays matched the previous per-wave HP and tower counts. Both won with 20 core HP, and the undefended run lost on wave 3.

The final Web export passed Chromium gameplay smoke at 1120×810 and 800×600. The checks covered composition, placement, wave clear, rack replenishment, restart, and both catalog and dictionary-only words.

Friendly support abilities, economic effects, and execution from kill and wave-clear records are future mechanics.

## Word upgrades

Towers have three upgrade slots. Compose a word and hover over a tower to inspect the prospective mechanics, then select the tower and use an Add or Replace button. Successful upgrades spend rack letters, and replacements discard the previous word. The base initial continues to form board words.

RAPID, CHILLING, EXPLOSIVE, VENOMOUS, and GIANT are the specialized fixtures. Other dictionary words grant a Scrabble-scaled power bonus. The resolver composes installed words with board enchantments in a fixed order. The catalog and semantic classification are unchanged. Numerical values are provisional.

`make test` and `make web` passed with Godot 4.7.1. Automated tests cover atomic spending, dictionary fallback, slot and duplicate restrictions, replacement, board enchantment reconciliation, order-independent resolution, and combat with multiple upgrades. Chromium verified explicit installation and replacement at 1120×810 and 800×600 using `node scripts/browser-smoke.mjs http://127.0.0.1:8060/web/ --upgrades` after `make web` and `make serve`. Phone layouts and detailed balance remain open.

## Combat vocabulary

Fields, swarm volleys, chains, displacement and death blasts now compose with timed statuses and attached projectile splash. Base and upgrade fixtures exercise MAGNETIC VOLCANO, CONTAGIOUS FART, PIERCING ELECTRIC ARROW, CHILLING EXPLOSIVE WARP FIRE and VENOMOUS SWARM. See the [combat rules](design.md#combat) for interaction limits and [execution order](architecture.md#execution-order) for attribution.

The inspector describes the resolved deliveries, effects and triggers. The board shows persistent field footprints, chain arcs, splash rings, displacement and concurrent status glyphs.

`make test` and `make web` passed with Godot 4.7.1. Combat tests exercise the five constructions through placement and upgrades, field and chain limits, status interactions, and nonrecursive death blasts with distinct attribution. Both seed 42 replays won wave 10 with 20 core HP. The full-catalog replay retained its previous tower counts. The fixture replay reflects the new specialist rack offers.

Chromium combat smoke placed WATER through normal rack input, cleared wave 2 and restarted at 1120×810 and 800×600. Both captures showed the wet status glyph and conduction text. Chromium also verified upgrade installation and replacement. The remaining new visual cues passed compilation and code review.

Stats are provisional. Human balance feedback and phone layouts remain open.

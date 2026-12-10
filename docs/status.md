# Project status

Wordcraft is playable from the full 79,758-word dictionary and 3,598-entry semantic catalog. Spell words to construct and upgrade towers, form board enchantments from their initials, and defend the core across ten waves.

Friendly support and economic behavior fixtures run through the same configuration as attacks. BANK, MINT, THIEF, BOUNTY and HARVEST generate coins through distinct triggers. METRONOME, COACH, LOOKOUT and RHYTHM support nearby towers. RAPID speeds periodic income, and GOLDEN can add income to an existing tower. Coins fund extra rerolls and run-only rack expansion. The initial ten tiles and one free reroll per build phase are available without investment.

The rack supports mouse and keyboard composition, display-only shuffle and capacity up to sixteen. It prunes impossible word signatures during discovery. The inspector describes support, coin yield and their triggers alongside combat mechanics and upgrade previews. See the [rules](design.md) and [UI conventions](ui.md).

## Verification

- Godot 4.7.1 passed `make test` and the single-thread Web export. Tests cover purchase validation, enlarged rack word discovery, attribution, payout frequency, nearby support and upgrades on delivery-free towers.
- Seed 42 full-catalog and fixture replays both won wave 10, with 20 and 15 core HP respectively. The undefended run lost on wave 3.
- Chromium at 1120×810 verified composition, wave clear, refill, restart and a five-wave economy run. The economy run placed MINT from the rack, earned coins, expanded with a reserved draft and used free and paid rerolls. Chromium at 800×600 verified upgrade installation and replacement. Native scene checks covered payout feedback, restart resets and received support.
- In a restricted workspace, run Godot checks with `XDG_DATA_HOME=/tmp/wordcraft-data XDG_CONFIG_HOME=/tmp/wordcraft-config` to redirect editor settings and logs. Web export still requires matching export templates in Godot's data directory.

## Remaining work

Economy and combat values are provisional. Semantic classification of utility behaviors, human balancing, and phone layouts remain open. Run progression and coins reset on restart.

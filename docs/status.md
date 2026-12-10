# Project status

Wordcraft ships the production V2 semantic catalog and a 79,758-word playable dictionary. The offline classifier uses a 0.30 plausibility floor and selects one WordNet sense for both the tower and its weaker or adapted upgrade. Words without an eligible sense and roles that fall back still play with a standard projectile or power upgrade. See the [rules](design.md) and [offline generation instructions](../tools/semantic/README.md).

## UI refinement

The inspector shows current and prospective values inline and lists each selected tower’s board-word bonuses. Clicking a tower applies a valid draft to its first open slot; selection can be cleared with Escape or by clicking the board. Fixture screenshots cover selection, upgrade previews, occupancy, and enchantments.


Tower names now appear on the board, completed word connections are subdued, and the inspector presents compact stats and upgrade slots with contextual mechanic details. Further playtesting should assess dense multi-behavior configurations and long tower names.

## Playtest

Run `make run` for the desktop game. For the Web build, run `make web`, then `make serve` and open `http://127.0.0.1:8060/web/`. Run `make verify SCENARIO=upgrades` for headless tests, export, and Chromium with a temporary server. Run `make corpus` to regenerate the catalog with cached offline resources.

## Production corpus

- 70,517 semantic rows. The 9,241 words without an ordinary WordNet sense remain playable. Each role specializes for 54,546 words, with 15,971 classifier fallbacks and 25,212 total generic words per role.
- 39 capabilities produce 617 distinct tower signatures and 585 upgrade signatures. The fixed playable racks yield specialization for 477 of 661 choices (72.2%) in each role, with 110 classifier fallbacks and 74 vocabulary exclusions.
- Generation took 183 seconds in the existing CPU environment with a partially populated cache. The catalog is 24.3 MiB and the compressed Web game pack is 2.9 MiB.

## Verification

- `make verify SCENARIO=upgrades` passed all headless suites and the Chromium startup, placement, and upgrade scenario at 1120×810. The largest Web asset is 9.7 MiB, within the 25 MiB limit. [Cloudflare Pages limits](https://developers.cloudflare.com/pages/platform/limits/#file-size)

- Authored fixtures cover catalog validation, V1 compatibility, generic and specialized upgrades, multi-behavior combat, income, support, purchases, previews, and restart. Production coverage exercises catalog loading, placement, upgrades, rack rescue, and seeded replay. The ten-wave victory replay uses the authored opening.
- Upgrade previews group changes by behavior and show the selected interpretation. Restart resets progression, coins, and rack capacity using the loaded catalog and dictionary.

## Known limitations

The floor favors discovery, so some associations will feel loose. The fixed rack sample measures opportunities for specialization. Campaign balance with generated mechanics and phone layouts still need playtesting.

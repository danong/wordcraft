# wordcraft

Spell words from a ten-letter starting rack to build towers. English Scrabble points determine power, and an offline semantic classifier assigns attack mechanics. Line up adjacent tower initials to enchant the whole word.

See the [balance controls](docs/architecture.md#balance-selection) for isolated local play and the [experiment report](docs/tiers.md) for fixed-seed comparisons.

## Run and play

Install Godot 4.7.1 and GNU Make. Run `make run` for the native game or open `project.godot` in the editor.

- Choose **New Run** then **Start** to play the highest unlocked length. Edit the seed or change tiers in setup. Win to master that word and unlock the next length. **Collection** tracks discoveries, mastery and passive requirements. **Continue** resumes the unfinished run or its last saved build after a reload.
- Type anywhere in the game to pull available tiles into the word row. Backspace returns the last tile and Escape returns them all. **Hint** offers suggestions from your current rack.
- Hover over an open cell to see which board words would form. Click to build, or click an occupied cell to inspect the tower and install an eligible draft. Construction and installation reveal mechanics and add the corresponding role to your persistent **Dictionary**. Known drafts show prospective stats and range when their enchantments are also known.
- Rack dots represent free placements. Build four towers initially and two each later phase before paying one coin per extra tower. Upgrades use letters alone and add 20% power per filled slot. Click the wave summary to review damage and route pressure.
- **Shop** swaps a tile for one coin or adds a wildcard to an open slot for three. Type any missing letter to use it. Pick one of three offered perks at each purchase, up to four times.
- **Reroll** costs two coins the first time each build phase and five thereafter. Start with two coins and earn two more per cleared wave. Tower earnings are capped per wave. Hover over COINS for limits. Income towers can fund additional purchases, including rack expansion. **Start wave** sends enemies along the marked routes. Speed can be doubled during combat.
- Spend letters between waves. A cleared wave replenishes the rack. Hold the core through every wave to win. Use **Pause** or Escape after clearing the draft and selection to open the pause menu. **Restart run** replays the same seed.

The playable dictionary covers everyday English. Unclassified words use standard towers, and figurative or ambiguous senses can yield surprising specialized towers. Play with keyboard and mouse on desktop or touch on a recent iPhone or Pixel.

## Verify and export

Install Python 3 and the matching Godot 4.7.1 Web export template. Browser checks also need Node.js 22+ and Chromium. Set `CHROMIUM_PATH` if automatic discovery cannot find Chromium.

| Command | Purpose |
| --- | --- |
| `make test-game TEST=scene_test` | Run one headless suite. Use a script name from `tests/` without the extension. |
| `make test` | Run all headless suites and validate the committed catalog with standard-library Python. |
| `make web` | Export and package the single-thread Web build. |
| `make verify` | Test, export, and check the result in Chromium with a temporary HTTP server. |
| `make browser-local SCENARIO=upgrades VIEWPORT=800x600 SCREENSHOT=build/upgrades.png` | Check the existing Web export and optionally save the final frame. |
| `make browser-local SCENARIO=touch VIEWPORT=393x852 SCREENSHOT=build/phone/result.png` | Play a fresh campaign with emulated touch. Save stage screenshots in the specified directory. |
| `make serve` then `make browser` | Use a persistent local HTTP server at `http://127.0.0.1:8060/web/`. |

Browser targets accept `SCENARIO=boot` for rendering the main menu, `SCENARIO=play` (default) for seed selection, enhanced placement, an upgrade, pause, settings, Continue, and tab switching during a wave, or `SCENARIO=upgrades` for board enchantments and a shop purchase after Continue. Use `VIEWPORT=WIDTHxHEIGHT` and `SCREENSHOT=path.png` to capture rendered frames. The campaign scenarios also save review captures of the main menu, seed selection, the generated board, placement and upgrade feedback, the pause overlay, and settings.

The Make targets put Godot logs and settings under `build/xdg/` and link the matching Web template from the existing Godot data directory. Both the local HTTP server and Chromium debugging require loopback sockets. In a restricted environment, use an approved run with socket access for `make browser-local` or `make verify`.

The Godot Compatibility renderer uses WebGL 2. The single-thread export loads without cross-origin isolation headers or external services and decompresses its bundled Wasm asset in the browser.

## Catalog development

The generated word list and semantic JSON ship with the game. Run `make corpus` with the existing CPU environment to regenerate the production V2 catalog. See [offline generation](tools/semantic/README.md) for uv setup, model and data versions, regeneration and inspection. See the [rules](docs/design.md), [architecture](docs/architecture.md), and [current status](docs/status.md) for development context.

Run `uv tool install gdtoolkit==4.5.0` once to install the pinned GDScript linter. Locally, `make test-game`, `make test`, and `make verify` run the `make lint` gate automatically. It uses gdlint defaults and checks `src/` and `tests/` against `.gdlint-baseline.json`; findings may decrease, but must not increase for any file and rule. `scripts/build-cloudflare.sh` explicitly clears `TEST_GAME_LINT_DEP` to skip lint while retaining catalog tests, game tests and Web export.

## Cloudflare

Build with `make web`. For an existing static site, copy the contents of `build/web/` into its publish tree under `lexicon-td/` and use the site's normal deployment workflow. Keep the generated filenames together and link to `/lexicon-td/` with its trailing slash. For a standalone Cloudflare Pages project, upload `build/web/` as the project's asset directory. Check the resulting preview URL before promoting it. The build checks the 25 MiB per-file limit. [Cloudflare Pages Direct Upload](https://developers.cloudflare.com/pages/get-started/direct-upload/)

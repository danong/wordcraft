# wordcraft

Spell words from a ten-letter starting rack to build towers. English Scrabble points determine power, and an offline semantic classifier assigns attack mechanics. Line up adjacent tower initials to enchant the whole word.

## Run and play

Install Godot 4.7.1 and GNU Make. Run `make run` for the native game or open `project.godot` in the editor.

- Type anywhere in the game to pull available tiles into the word row. Backspace returns the last tile and Escape returns them all. The inspector shows its mechanics and range. **Find a word** offers suggestions from your current rack.
- Hover over an open cell to preview the range and any new board words. Click to build. Click an occupied cell to inspect the tower.
- **Reroll** is free once per build phase. Economy towers produce coins for extra rerolls or rack expansion. **Start wave** sends enemies down both lanes. Speed can be doubled during combat.
- Spend letters between waves. A cleared wave replenishes the rack. Hold the core for ten waves to win, or use **Restart** to replay the same seed.

The playable dictionary covers everyday English. Unclassified words use standard towers, and figurative or ambiguous senses can yield surprising specialized towers. The UI targets desktop browsers with a keyboard and mouse.

## Verify and export

Install the matching official Godot export templates and Python 3.

```sh
make test
make web
make serve
```

In a restricted workspace, use writable XDG directories for Godot logs and configuration. For example, run `XDG_DATA_HOME=/tmp/wordcraft-data XDG_CONFIG_HOME=/tmp/wordcraft-config make test`.

Open [the local export](http://127.0.0.1:8060/web/). The Godot Compatibility renderer uses WebGL 2 and the Web preset runs on a single thread. The export needs no cross-origin isolation headers, services, or external data requests. It packages the engine as a compressed static asset using the browser's native gzip stream support.

With Node.js 22+ and Chromium available, run `make browser` in another terminal. For the default expanded corpus, also run `node scripts/browser-smoke.mjs --corpus` to check both tower kinds. Set `CHROMIUM_PATH` if automatic discovery cannot find your browser.

## Catalog development

The generated word list and semantic JSON ship with the game. Run `make corpus` after the one-time corpus setup. See [offline generation](tools/semantic/README.md) for uv setup, model and data versions, regeneration and inspection. See the [rules](docs/design.md), [architecture](docs/architecture.md), and [current status](docs/status.md) for development context.

## Cloudflare

Build with `make web`. For an existing static site, copy the contents of `build/web/` into its publish tree under `lexicon-td/` and use the site's normal deployment workflow. Keep the generated filenames together and link to `/lexicon-td/` with its trailing slash. For a standalone Cloudflare Pages project, upload `build/web/` as the project's asset directory. Check the resulting preview URL before promoting it. The compressed payload fits within the 25 MiB per-file limit. [Cloudflare Pages Direct Upload](https://developers.cloudflare.com/pages/get-started/direct-upload/)

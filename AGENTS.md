# Wordcraft

Godot 4.7.1 browser-first word-building tower defense. Use typed GDScript, the Compatibility renderer, and single-thread Web export. Python and uv are for offline catalog generation and tooling.

- Read [UI conventions](docs/ui.md) before UI changes.
- Read [rules](docs/design.md), [architecture and source map](docs/architecture.md), and [handoff](docs/status.md) before changing contracts. Keep rules outside rendering and input, pass dependencies explicitly, and preserve seeded randomness and fixed ticks.
- Run `make run` for local development, `make test-game TEST=scene_test` for a focused suite, and `make test` for the full headless suite. Use `make verify` for tests, Web export, and Chromium with a temporary server. Use `make web`, `make serve`, and `make browser` for a separate browser run. See [README](README.md) for scenarios, screenshots, and environment setup.
- Use `tests/game_fixture.gd` to initialize explicit gameplay state. Use commands and scene callbacks in assertions. Keep browser tests focused on export and real input, and reserve seeded replays for determinism.
- Define acceptance criteria, exercise entry points, inspect `jj status` and `jj diff`, update `docs/status.md`, and commit verified changes with `jj commit -m "..."`.
- Prefer direct implementation. Delegate only substantial, independent work when doing so reduces expected quota consumption. Keep tightly coupled implementation and integration work in the parent session.

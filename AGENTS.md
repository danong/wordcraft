# Wordcraft

Godot 4.7.1, typed GDScript, Compatibility renderer, single-thread Web export. Use Python and uv for offline tooling.

- Start with [current priorities](docs/status.md) and the [source map](docs/architecture.md#source-map). Read [rules](docs/design.md) and relevant architecture sections before contract changes, and [UI conventions](docs/ui.md) before UI changes.
- Keep gameplay out of input and rendering. Pass dependencies explicitly. Preserve seeded streams and fixed ticks. Check [balance selection and versioning](docs/architecture.md#balance-selection) before changing comparable gameplay. Use overrides for [experiments](docs/development.md#reproduce).
- Derive progression from profile records. Validate new loadouts through `CampaignConfig`, keep saved choices frozen and test daily independence. Use the [tier panel](docs/tiers.md) for difficulty comparisons.
- Define acceptance criteria and exercise affected entry points. Initialize explicit state with `tests/game_fixture.gd`, assert through commands and scene callbacks, and reserve seeded replays for determinism. Keep browser checks focused on export and real input.
- Use `make run`, `make test-game TEST=scene_test` for a focused suite, `make test` for headless coverage and `make verify` for full tests, Web export and Chromium. See [README](README.md) for setup and scenarios.
- Prefer direct implementation. Delegate only independent substantial work when it saves quota. Inspect `jj status` and `jj diff`, update [status](docs/status.md) and commit verified work with `jj commit -m "..."`.
- Copy policy: Default to no additional text. Do not introduce subtitles, secondary labels, decorative metadata, instructional sentences, redundant descriptions, or contextual coaching without explicit authorization. Prefer functional labels, mechanical values, validation errors, and visual affordances. Follow [UI conventions](docs/ui.md).

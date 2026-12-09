# Lexicon TD

Godot 4 browser-first word-building tower defense. Use typed GDScript and the Compatibility renderer with single-thread Web export. Python and uv are for offline catalog generation only.

- `src/` owns domain state and Godot presentation, `scenes/` owns entry scenes, `data/` holds the committed catalog, and `tools/semantic/` owns generation.
- Keep rules outside rendering and input. Pass dependencies explicitly, keep definitions immutable in use, and use seeded randomness and fixed simulation ticks.
- Use `make run`, `make test`, `make web`, and `make serve`. A matching Godot export template is required.
- Read [rules](docs/design.md), [architecture](docs/architecture.md), and [handoff](docs/status.md) before changing contracts.
- Define acceptance criteria for each slice, exercise it through its entry point, inspect the diff, update the handoff, and commit the verified slice.
- Delegate independent work with explicit file ownership, contracts, and test expectations. Review delegated results before integrating.
- Done means the requested behavior works, appropriate tests and browser checks ran, and known gaps are recorded.

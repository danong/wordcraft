# wordcraft

Godot 4 browser-first word-building tower defense. Use typed GDScript and the Compatibility renderer with single-thread Web export. Python and uv are for offline catalog generation only.

- `src/` owns domain state and Godot presentation, `scenes/` owns entry scenes, `data/` holds the committed catalog, and `tools/semantic/` owns generation.
- Keep rules outside rendering and input. Pass dependencies explicitly, keep definitions immutable in use, and use seeded randomness and fixed simulation ticks.
- Use `make run`, `make test`, `make web`, and `make serve`. A matching Godot export template is required.
- Read [rules](docs/design.md), [architecture](docs/architecture.md), and [handoff](docs/status.md) before changing contracts.
- Define acceptance criteria for each slice, exercise it through its entry point, inspect the diff, update the handoff, and commit the verified slice.
- Delegate independent tasks to the cheapest capable model, with explicit file ownership, acceptance criteria, and concise handoffs.
- Avoid busy polling, duplicated work, and verbose tool outputs. Work independently or use blocking waits while subagents execute.
- Review delegated work before integration. Optimize for total model usage rather than wall-clock time.
- Done means the requested behavior works, appropriate tests and browser checks ran, and known gaps are recorded.
- Use Jujutsu (`jj`) for version control. Inspect changes with `jj status` and `jj diff`, and commit verified slices with `jj commit -m "..."`.

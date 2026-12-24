# Balance experiments

## Reproduce

Use the current production rules and vary one parameter at a time. Run the longer panel when comparing difficulty across seed lengths.

```bash
make import
TIERS=1 bash scripts/godot-local.sh godot --headless --path . --script tests/balance.gd -- \
  development/tiers-v12 development/tiers-v12:late=0.25 > build/tiers.log
```

Use `@Passive` to select an equipped passive. Add `@first` after the passive to use the first seed of the same length as the opening word. The runner prints one `ROW` per seed and configuration, containing the selector, seed, score, topology, outcome, remaining and lost core HP, first leak and defeat wave, per-wave leaks, tower and letter counts, Ink left, rerolls, expansions, passive, board formations, swaps, wildcards, perks, enemy progress and leading tower damage share. Only the selected continuation counts for lookahead policies.

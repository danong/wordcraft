# Architecture

The Godot scene translates input into session commands and draws state. The session coordinates rack, lexicon, occupancy and combat. The catalog is generated offline and shipped as static data.

```text
input → session validation → rack and board → board words → enchantments
fixed tick → wave spawn → targeting and delivery → effects → core and outcome
offline sources → semantic classification → versioned JSON → lexicon
```

Definitions are read-only in use. Runtime towers own their cooldown, while combat owns enemies and timed status state. Presentation reads the resulting state each frame.

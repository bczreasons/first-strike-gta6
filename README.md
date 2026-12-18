# First Strike

Experimental offline GTA VI mod for [VISE 0.8.0](https://github.com/letilav0/VISE/releases/tag/v0.8.0) and game build 1.0.2.1. The goal is for an officer who sees an NPC punch you first to intervene against that NPC and let you defend yourself.

[Download the candidate script](https://raw.githubusercontent.com/bczreasons/first-strike-gta6/refs/heads/witnessed-melee/FirstStrike.luau) · [Review code and tests](https://github.com/bczreasons/first-strike-gta6/tree/witnessed-melee) · [Pull requests](https://github.com/bczreasons/first-strike-gta6/pulls)

## Try it

1. Use a separate offline runner with VISE and its Luau plugin enabled, with game ticks set to `frame`. Keep a clean runner for comparison.
2. With the game closed, put `FirstStrike.luau` in the runner's `scripts/` folder. Avoid simultaneous law, trainer or wanted-level overrides.
3. In free roam with no wanted level, stand in view of an on-foot officer. Let an unarmed civilian land the first punch. Try a single unarmed counterpunch against the attacker. Check the VISE log for `[FirstStrike]`.
4. Compare with an encounter where you strike first, and one with the officer facing away. The script should stay out of both.

**Status** — Experimental. In-game results pending. An arrest request is a direction to the game's AI. The officer can ignore it. The temporary reporting flag affects the player as a whole while active, so an unrelated simultaneous crime could also go unreported. No save editing, wanted level clearing or game files included.

The [incident reported by Forbes](https://www.forbes.com/sites/brianmazique/2026/12/16/gta-6-has-had-3-updates-since-launch-and-players-say-its-police-still-ignore-npcs-who-start-fights/) motivates this experiment. We don't know which title version first exhibited it.

# First Strike field notes

## What the script can establish

A drop in player health triggers a check of the last damaging entity and its recent damage record (500 game timer units). The suspect must be a live, unarmed human NPC on foot, within 3.5 game units and currently fighting the player. Any retained evidence of damage by the player to that NPC vetoes the response. This detects the first **landed hit** as far as the damage history allows. Misses, insults, earlier provocations, armor-only hits and simultaneous attacks are ambiguous. Old damage history can veto a legitimate defense.

Free roam, zero stars, no active weapon and an on-foot player are required. The script skips police and mission entities as suspects. It queries nearby law peds once at impact, checking up to 32 entries for a free officer with both people in a 130° forward cone, within 25 game units, and with clear lines of sight to both. These are witness estimates. A request goes to the nearest qualifying officer. There is a 15-second cooldown after a request.

## Why this intervention is narrow

- `TASK::TASK_ARREST_PED` takes an officer and a target. Its return gives no confirmation of success. In this build the arrest-target query yields an empty handle, so the script only checks whether the officer enters an arrest task. A human still needs to verify the actual target.
- During the next four seconds of script time, reporting can be suppressed only while the player is in melee with that exact target. Changing target, disengaging, fleeing, drawing a weapon, gaining stars or losing an actor ends protection. A second hit never extends the window. The script never clears wanted levels, scores or damage history.
- `LAW::_SET_ALL_PEDS_IGNORE_PED_CRIMES` is a per-character switch. It could hide an overlapping crime while active. Restoring it can conflict with another mod using the same switch. Set `ALLOW_DEFENSE = false` for arrest requests alone. Cleanup is attempted on errors and unload. If the native interface goes offline, clearing waits until it reconnects.
- The script uses the shared scripting interface. It needs no renderer, audio or engine patches. It cannot guarantee the title accepts the task, suppress crimes already recorded, or identify what changed in any title update.

## Verification

With Python 3 and the [Luau CLI](https://github.com/luau-lang/luau/releases/tag/0.750) on PATH (or set `LUAU` to its executable), run `python tests/run.py`. The harness embeds the shipping source in a mock VISE host. The generated test file stays under the ignored tests path. For static checks run `python <VISE>/scripts/validate-luau-scripts.py FirstStrike.luau --strict` from a [VISE source checkout](https://github.com/letilav0/VISE/tree/v0.8.0) using the full path to this script.

### In-game checks still needed

Watch the officer and the wanted indicator. Look for `[FirstStrike]` in `vise.log` beside the runner. Record the game and runner versions, the first person to land a blow, which person the officer pursued and whether any stars appeared. Share only the relevant log lines.

| Situation | Expected script behavior |
| --- | --- |
| NPC lands a punch in view, player does nothing | One arrest request aimed at NPC |
| Same setup with a quick unarmed counter | Defense active during melee, then reporting restored |
| Player lands the first punch | No intervention |
| No officer, officer behind a wall or looking away | No intervention |
| Weapon drawn or target switches | Reporting restored immediately on detection |
| Stars already present or mission running | No intervention |

An arrest activity log only confirms the officer entered an arrest task. If the player still gets stars, record whether they appeared before, during or after the defense message.

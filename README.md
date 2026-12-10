# Rotator

BM Turret live priority HUD for **World of Warcraft: Forever**.

Shows what to press next for the [toxickevinferm BM Turret](https://toxickevinferm.github.io/hunter-guide/guide/?build=bm-turret) (`turret-hawk`) rotation. Display only — it never casts, targets, or clicks for you.

## Install

1. Copy or junction the `Rotator` folder into:

   `World of Warcraft\_forever_\Interface\AddOns\Rotator`

   PowerShell junction (from this repo):

   ```powershell
   New-Item -ItemType Junction `
     -Path "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\Rotator" `
     -Target "C:\Users\shimo\OneDrive\Desktop\rotator\Rotator"
   ```

   If that fails, run the same command in an elevated PowerShell.

2. Restart the client (new TOC files need a full restart, not `/reload`).
3. On the character select screen, enable **Rotator** for your hunter.

## Commands

| Command | Effect |
| --- | --- |
| `/rotator` or `/rot` | Help |
| `/rotator lock` / `unlock` | Lock or drag the HUD |
| `/rotator scale 50-200` | HUD scale percent |
| `/rotator reset` | Default position, scale, lock |
| `/rotator probe` | Start recording client readability to SavedVariables |
| `/rotator probe off` | Stop recording |
| `/rotator range` | Print Auto Shot / deadzone / per-spell range |
| `/rotator binds` | Print action-bar keybinds for tracked spells |
| `/rotator cdm` | Print Cooldown Manager Mark/Sting tracking |
| `/rotator aspect` | Print Aspect of the Hawk detection |

## What it shows

- **Main icon and two queue icons** — one plan (ready vs dimmed wait; red wash OOR/deadzone; blue wash OOM; action-bar keybind). Each icon is what comes after you press the one before it. A filler is left out when the global cooldown, its own cooldown, or the cast would still be running at the next Serpent Sting or Summon Hawk, or when a higher-priority spell comes off cooldown first. That spell is shown instead.
- **Cooldown row** — Bestial Wrath and Rapid Fire (never block the main queue; with keybinds)
- **Pre-pull** — Aspect of the Hawk → Trueshot Aura → Hunter's Mark when out of combat with a live hostile
- **Range** — Forever Auto Shot window (8–35 yd). Label shows **DEAD ZONE** / **TOO FAR** / **MELEE** when relevant

## Priority (in combat)

1. Trueshot Aura (if known and missing)
2. Hunter's Mark (if not on the current target)
3. Serpent Sting (missing, or amber preview within ~2s of falling off — wait for the last tick; press when amber clears). Skipped for the rest of the fight after that target's combat text says Immune.
4. Shared slot: Arcane Shot while two hawks have more than 6s left. Inside that window Summon Hawk shows early in amber with a countdown (same as Serpent Sting) and becomes the press in the last second. A missing hawk is a press immediately.
5. Aimed Shot, when it finishes before the next Serpent Sting and the next Summon Hawk. The finish time includes any global cooldown or Aimed cooldown still running, not just the 2s cast. Otherwise that refresh is shown instead.

Hawks are tracked from your Summon Hawk casts and the game's totem-slot events (same approach as HawkTimer). HawkTimer can keep running for hawk bars; Rotator does not draw those bars.

**Range / dead zone:** Forever uses the vanilla hunter rule. Arcane Shot, Aimed Shot, and Serpent Sting need 8–35 yd (Auto Shot window). Hunter's Mark, Summon Hawk, and Aspects have no minimum range — only a max. In the dead zone or melee, Rotator prefers Hawk/Mark over deadzone shots. `/rotator range` prints what the client reports.

**Hunter's Mark / Serpent Sting:** if those spells are on Blizzard's Cooldown Manager **Tracked Bars** (or Tracked Buffs), Rotator reads the bars' active state in combat and prefers that over cast timers. Keep the Tracked Bars viewer enabled in Edit Mode (visible or alpha 0 is fine; fully hidden stops updates). `/rotator cdm` prints what it sees.

## Calibration

Cast each tracked spell once **out of combat** (any hostile target is fine) so Rotator can learn real cooldown lengths into `RotatorDB.learned`. Defaults are used until then.

## In-game test checklist

1. Enable Rotator; `/reload` after Lua-only edits.
2. Out of combat, cast once each on any mob: Hunter's Mark, Serpent Sting, Summon Hawk, Arcane Shot, Aimed Shot, Bestial Wrath, Rapid Fire.
3. `/rotator probe`
4. Fight open-world trash for about a minute (full hawk rhythm).
5. Do one dungeon or quest pull.
6. `/reload`, then send `WTF\Account\<account>\SavedVariables\Rotator.lua` (the `probe.log` section).

## Known limits (v1)

- Serpent Sting uses the target's floating combat text (`UNIT_COMBAT`), matched to your cast for ~1.5s. Immune drops it for that mob until combat ends. Resist clears the timer so it is suggested again. A secret result leaves the timer in place; Cooldown Manager "down" still overrides it. A plain school other than Nature is ignored.
- Hawk arrival/death in combat is inferred from totem-slot changes; a wrong guess can mean one extra or missing Summon Hawk suggestion.
- Hunter's Mark from another hunter is not seen in combat.
- Mana is not modelled.
- Racial, potion, and pet attack are not shown. Tip: put `/petattack` on your Serpent Sting or Summon Hawk macro.

## Offline tests

```powershell
luajit tests/priority_spec.lua
luajit tests/hawks_spec.lua
```

## License

For personal use with WoW Forever. Hawk tracking is an independent implementation; it does not include HawkTimer source (All Rights Reserved).

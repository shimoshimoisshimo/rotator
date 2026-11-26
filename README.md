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

## What it shows

- **Main icon** — next spell (red-ready vs dimmed wait)
- **Two queue icons** — the following suggestions
- **Cooldown row** — Bestial Wrath and Rapid Fire (never block the main queue)
- **Pre-pull** — Aspect of the Hawk / Hunter's Mark when out of combat with a hostile target
## Priority (in combat)

1. Hunter's Mark (if not on the current target)
2. Serpent Sting (if expired — never refreshed early)
3. Shared slot: Summon Hawk if fewer than two hawks are up (with a 3s margin), else Arcane Shot
4. Aimed Shot

Hawks are tracked from your Summon Hawk casts and the game's totem-slot events (same approach as HawkTimer). HawkTimer can keep running for hawk bars; Rotator does not draw those bars.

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

- A missed/resisted Serpent Sting still counts as applied until its timer ends.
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

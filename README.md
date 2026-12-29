# Rotator

Live priority HUD for **World of Warcraft: Forever** hunters and Fury warriors.

Shows what to press next for Beast Mastery Turret ([toxickevinferm guide](https://toxickevinferm.github.io/hunter-guide/guide/?build=bm-turret), `turret-hawk`), for Marksmanship, for Survival Melee ([wowsims Forever](https://www.wowsims.com/forever/hunter/dps/) "Melee" rotation), and for Fury Warrior ([wowsims Forever](https://www.wowsims.com/forever/warrior/dps/) dual-wield and two-hand APLs). It never acts on its own. The only actions are on the Serpent Sting list, and they run only when you click a row or press your Sting key over one.

Docs site (static, under `docs/`): enable **Settings → Pages → Deploy from a branch → `main` / `/docs`**.

## Cooldown Manager

In combat the client hides aura and cooldown values. Rotator reads them from Blizzard's Cooldown Manager instead. A spell that is not on the list below falls back to the last cast Rotator saw.

1. Press Esc → **Options** → **Gameplay** → **Gameplay Enhancements**. Turn on **Enable Cooldown Manager**.
2. On that same page, under Cooldown Manager, open **Advanced Cooldown Settings**.
3. Add each spell to the list named below. Right-click it and assign it, or drag it. Any rank is fine. Close the window with the X and save the loadout.
4. **Utility Cooldowns is not read.** On the Spells tab, put cooldown spells on **Essential Cooldowns**. On the Buffs tab, put auras on **Tracked Bars**. **Tracked Buffs** works the same as Tracked Bars.
5. Press Esc → **Edit Mode** and leave the **Cooldown Manager** box checked. Leave **Tracked Bars** (or **Tracked Buffs**) and **Essential Cooldowns** enabled. Alpha 0 is fine if you do not want to see them. Hiding a frame stops Rotator from reading it.

### Tracked Bars

Tracked Buffs works the same way. Rotator only needs the bar's on/off state.

| Spell | What Rotator uses it for |
| --- | --- |
| Hunter's Mark | Whether Mark is on the current target. If the bar stays down after the cast, that target is treated as immune for the rest of the fight. |
| Serpent Sting | Whether Sting is on the target, including when it falls off early. The same immune check as Mark. |
| Rapid Fire | Whether the attack-speed buff is up. Aimed Shot and Sniper Shot use the shorter cast only while this is up. |
| Sniper Shot | The range buff after Sniper Shot lands. For 10 seconds the next 3 shots reach 45 yd. Rotator will not suggest a boosted shot if that buff would expire before it goes off. |
| Aspect of the Hawk | Pre-pull skips Aspect when it is already on you. |
| Trueshot Aura | Checked only out of combat. Beast Mastery skips Trueshot while it is already up, including from another hunter. In combat it is ignored. |
| Expose Prey | Survival Melee. The buff that opens Mongoose Bite. |
| Defensive State | Survival Melee. The buff you get after you dodge; it also opens Mongoose Bite. |
| Strider Kick | Survival Melee. The speed buff. While it is up and Serpent Sting is down, Rotator says **BACK OUT FOR STING**. |
| Aspect of the Beast | Survival Melee pre-pull skips Aspect when it is already on you. |
| Battle Shout | Fury Warrior. Whether your shout is up. |
| Overpower (Bloodthrill window) | Fury Warrior. The dodge window that opens Overpower. |
| Rend | Fury Warrior. Whether Rend is on the target. |
| Windfury Totem | Fury Warrior. Hamstring weave only while this is up. |
| Death Wish | Fury Warrior. The buff while Death Wish is active (optional). |
| Expose Armor | Fury Warrior. Skip Sunder while this is on the target. |

Summon Hawk does not come from the Cooldown Manager. Hawks are tracked from your casts and the game's totem slots.

### Essential Cooldowns

These alerts are when an ability went on cooldown and when it became ready. Rapid Fire belongs on this list and on Tracked Bars: this list is its cooldown, Tracked Bars is the buff.

| Spell | What Rotator uses it for |
| --- | --- |
| Arcane Shot | When Arcane Shot is ready. |
| Aimed Shot | When Aimed Shot is ready. |
| Multi-Shot | Aimed Shot and Multi-Shot share a cooldown. Add Multi-Shot even though it is not suggested. |
| Sniper Shot | When Sniper Shot is ready. Marksmanship only. Skip it if you do not have the talent. |
| Rapid Fire | The Rapid Fire icon on the cooldown row. |
| Elune's Light | The Elune's Light icon on the cooldown row. Night elf racial. Skip it on other races. |
| Raptor Strike, Mongoose Bite, Strider Kick, Immolation Trap | Survival Melee. When each is ready. |
| Bloodthirst, Whirlwind, Death Wish, Overpower, Spearing Strike, Reckless Swings, Bloodrage, Berserker Rage, Charge, Intercept | Fury Warrior. When each is ready. |

### Check

`/rotator cdm` prints each tracked aura. `cooldownIDs=0` means that spell is not on Tracked Bars or Tracked Buffs. `shown=false` means that viewer is hidden.

`/rotator test` draws the Essential Cooldowns Rotator can see. Arcane Shot, Aimed Shot, Multi-Shot, Sniper Shot, Rapid Fire, and Elune's Light should appear. `/rotator test off` hides that bar.

## Commands

| Command | Effect |
| --- | --- |
| `/rotator` or `/rot` | Help |
| `/rotator lock` / `unlock` | Lock or drag the plan HUD and next action icon. The tracking helper, Serpent Sting duration bar, and Sting list have their own locks in options |
| `/rotator scale 50-200` | HUD scale percent |
| `/rotator reset` | Default position, scale, lock |
| `/rotator probe` | Start recording client readability to SavedVariables |
| `/rotator probe off` | Stop recording |
| `/rotator range` | Print Auto Shot / deadzone / melee / per-spell range |
| `/rotator melee` | Print Survival Melee inputs: Strider Kick buff, Serpent Sting, Mongoose windows, current suggestion |
| `/rotator fury` | Print Fury Warrior inputs: rage, stance, weapon, Sunder, Execute, current suggestion |
| `/rotator mode auto\|melee\|ranged` | Survival Melee plan. `auto` (default) uses it when Survival has strictly the most points |
| `/rotator sting [on\|off]` | Serpent Sting in the priority plan. No arg toggles. Works in combat. HUD shows a muted **STING OFF** while it is disabled. Also Esc → Options → AddOns → Rotator, Key Bindings → Rotator, or a `/rotator sting` macro |
| `/rotator stinglist [on\|off\|lock\|unlock\|key <key>\|key auto\|forget\|forget all]` | Show, hide, or move the per-mob Serpent Sting list, choose the key that casts Sting on a hovered row, or forget learned dungeon mob names |
| `/rotator options` | Open the Rotator options panel (same as Esc → Options → AddOns → Rotator). Includes the next action icon and current/next action-bar border colors |
| `/rotator binds` | Print action-bar keybinds for tracked spells |
| `/rotator cdm` | Print Cooldown Manager tracked auras (Mark, Sting, Rapid Fire, Aspect, Trueshot) |
| `/rotator preview` | Show the plan HUD and next action icon with sample spells when you have no target. `on` / `off` forces it |
| `/rotator test` | Show or hide the Essential Cooldowns check bar. `on` / `off` forces it |
| `/rotator aspect` | Print Aspect of the Hawk detection |

## What it shows

- **Main icon and two queue icons** — one plan (ready vs dimmed wait; red wash OOR/deadzone; blue wash OOM; action-bar keybind). Each icon is what comes after you press the one before it. A ready spell is shown even if a higher one comes off cooldown later. Turn the plan HUD off with Esc → Options → AddOns → Rotator → HUD → Show HUD.
- **Serpent Sting duration bar** — its own frame, independent of the plan HUD. It shows while Sting is on the current target, drains over the remaining duration from the last cast (15s by default), uses the refresh color in the last ~2 seconds, and hides when Sting falls off, resists, or the target is immune. Cooldown Manager Tracked Bars still only report up/down; if the bar is up but no cast was seen, the duration bar shows **up** with no countdown. Esc → Options → AddOns → Rotator → Serpent Sting duration bar: show/hide, lock (dim sample while unlocked for dragging), scale, skin, border, font, size, outline, bar / refresh / text / background colors, and whether the name and remaining time are shown. `/rotator preview` walks the same bar with no target. `/rotator reset` restores its default position.
- **Serpent Sting list** — up to eight enemies, including nearby ones out of combat, with the Serpent Sting time left on each, drawn by the game's own aura display so it works in combat and in dungeons. A row without Sting shows **Needs Sting**. Each row has health, raid marker, and target or focus outline. Enemy nameplates must be on. Esc → Options → AddOns → Rotator → Serpent Sting list has the same show, lock, scale, and appearance options as the duration bar.
- **Nameplate Sting bars** — every enemy nameplate gets a Serpent Sting bar directly under its health bar, the same width as that bar and clear of the debuffs above. A mob without Sting shows **Needs Sting**. With Sting, the bar drains and counts down the seconds left. These bars show even when the Sting list is off, and can be turned off in the Serpent Sting list options.
- **Sting list clicks** — the game does not let addons target a nameplate's mob directly. Before combat, Rotator prepares each row with the mob's name (`/targetexact`), or with focus or a boss unit when that is the mob. Left-click targets it, right-click casts Serpent Sting on it, and your Serpent Sting key does the same while you hover the row. Mobs that share a name are marked `x2` (or more). Left-click steps through them one at a time, and the outlined row is the one you have targeted. Right-click casts Sting on one of them. Rows that couldn't be prepared, such as mobs that join mid-fight, can't target. On those rows your Sting key keeps its normal behavior. While clickable rows are on, rows keep their places during combat. For other mobs, point at the mob's nameplate and use `/cast [@mouseover,harm,nodead][] Serpent Sting`.
- **Sting list in dungeons** — dungeons hide mob names, so Rotator learns them. Before combat, target a mob whose row shows `?`, then left-click that row when it shows `learn`. Rotator whispers the name to you and hides the message. Right-clicking an unknown row learns it with a ping instead, which your group can see. Mobs of the same type reuse the learned name, and a fight against a single type of mob can teach its name on its own. Names are saved per dungeon. `/rotator stinglist forget` clears the current dungeon, and `forget all` clears every dungeon.
- **Next action icon** — optional large icon for the current press, near your character. Off by default under HUD; scale, cooldown number (font / size / outline / color), and the rest live under Next action appearance. Unlock the HUD to drag it.
- **Tracking helper** — Improved Tracking cue as its own frame. Esc → Options → AddOns → Rotator → Tracking helper: show/hide, lock (dim ghost while unlocked for dragging), scale, and skin.
- **Appearance** — skin (Classic, Flat, Dark, Blizzard), border (Normal, Thin, None), cooldown swipe or sweep, keybind font, size in pixels, outline, position, and whether the keybind is shown. Separate pages for the plan HUD and the next action icon. Esc → Options → AddOns → Rotator.
- **HUD preview** — with no target, walks the current plan in priority order, including cooldown sweeps, the Serpent Sting duration bar, and Serpent Sting refreshes, so skin, border, and font can be checked. Esc → Options → AddOns → Rotator → HUD, or `/rotator preview`.
- **Action-bar borders** — current press (default green) and next spell (default amber). Toggle and colors are under Esc → Options → AddOns → Rotator → Highlights.
- **Cooldown row** — Raptor Strike (Survival Melee), Rapid Fire and Elune's Light, or Death Wish (Fury). These never take the main icon. Keybinds included.
- **Pre-pull** — Aspect of the Hawk → Trueshot Aura → Hunter's Mark when out of combat with a live hostile
- **Range** — Forever Auto Shot window (8–35 yd). Label shows **DEAD ZONE** / **TOO FAR** / **MELEE** when relevant

## Priority (in combat)

**Survival Melee** is used when Survival has strictly the most points (`/rotator mode melee` or `ranged` overrides this). Otherwise **Marksmanship** is used when that tree has strictly the most points, and every other spread uses **Beast Mastery**.

Amber means the spell is coming and you should not press it yet. Serpent Sting goes amber in the last ~2 seconds so the last tick is not clipped; press when the amber clears. The same countdown is used for Summon Hawk once a hawk has less than 5.4 seconds left. Hunter's Mark and Serpent Sting are skipped for the rest of the fight after that target's combat text says Immune.

Marksmanship and Beast Mastery start a ready shot even if a higher spell comes off cooldown during the cast, except Aimed Shot waits when Arcane Shot will be ready before that Aimed cast would finish. The Aimed cast would otherwise delay Arcane Shot. While Rapid Fire is up, Aimed Shot (~2.0s → ~1.43s) and Sniper Shot (~4.0s → ~2.86s) use that shorter cast. The global cooldown stays 1.5s.

Rapid Fire and Elune's Light stay on the cooldown row. They are not part of either list.

### Beast Mastery

1. Hunter's Mark, if it is not on the current target.
2. Serpent Sting — keep it up, but don't clip it.
3. Summon Hawk and Arcane Shot share one cooldown. If any hawk has less than 5.4 seconds left, Summon Hawk is shown. The press waits until the last second. A missing hawk is the press immediately. Otherwise Arcane Shot as soon as it is ready.
4. Aimed Shot, as soon as it is ready when nothing above can be pressed now.

A hawk under 5.4 seconds stays the suggestion so the refresh is not clipped. Aimed Shot starts when it is ready and no hawk is inside that window, even if Serpent Sting comes due during the cast. If Arcane Shot comes back before the Aimed cast would finish, Arcane Shot is suggested instead.

Hawks are tracked from your Summon Hawk casts and the game's totem-slot events (same approach as HawkTimer). HawkTimer can keep running for hawk bars; Rotator does not draw those bars.

### Survival Melee

Single target, from the wowsims Forever "Melee" rotation. AoE (Explosive Trap, Volley, multi-dot Sting) is not shown.

0. Aspect of the Beast, if you know it and it is off (another aspect, or after dying). An unknown state never prompts.
1. Hunter's Mark, if it is not on the current target. Expose Prey only procs on a marked target.
2. **BACK OUT FOR STING** while Strider Kick's speed buff is up and Serpent Sting is down (and you have the mana for Sting).
3. Outside melee range (**Walk in**): Serpent Sting if it is down, Arcane Shot, Multi-Shot, then **WALK IN** when nothing can be shot. In the 5–8 yd dead zone it goes straight to WALK IN.
4. In melee: Immolation Trap, Mongoose Bite (only while Expose Prey or Defensive State is up), Strider Kick, Summon Hawk, Wing Clip.

**Raptor Strike** is not in the list, since it is usually macroed onto every button. It leads the cooldown row instead:

- bright: ready
- **green**: queued, goes off on your next swing
- dimmed with a countdown: on cooldown
- red: ready but you are out of melee range

A spell further down is shown when the one above it is still on cooldown; the plan never waits for a higher spell.

Melee range comes from the client's range check for Raptor Strike (then Wing Clip, then Mongoose Bite). The label shows **MELEE** inside 5 yd and **DEADZONE** at 5–8 yd. Pre-pull is Hunter's Mark, then Aspect of the Beast.

### Fury Warrior

Single target, from the wowsims Forever dual-wield and two-hand Fury APLs. The main hand chooses the list: a two-hander uses the 2H thresholds, anything else uses dual-wield. AoE (Sweeping Strikes, Cleave, multi Whirlwind), potions, trinkets, engineering, racials, and Recklessness stay out of the HUD.

Outside melee range the HUD says **WALK IN**. Heroic Strike is a next-swing queue: it does not spend the global cooldown, and it is not suggested again while already queued.

1. Sunder Armor until 5 stacks (Help). Skip while Expose Armor is visible.
2. Death Wish when ready.
3. Overpower weave when the dodge window is up, rage is at least 5, and rage is at or below 40 (dual-wield) / 70 (two-hand). Battle Stance first if needed.
4. Spearing Strike on a two-hander when Bloodthirst and Whirlwind are both at least one GCD away. The Battle Stance swap is only for Dragonkin or Giants; once in Battle Stance, Spearing Strike itself is the press. Dual-wield skips it.
5. Whirlwind.
6. Execute when the client says it is usable.
7. Bloodthirst.
8. Heroic Strike when not queued: dual-wield at 40 rage (or above 60 while Bloodthirst and Whirlwind are delayed); two-hand at 70 rage.
9. Rend weave when Rend is missing, rage is at least 10, not in execute, and rage is at or below 40 dual-wield / 30 two-hand. Battle Stance first if needed.
10. Berserker Stance when Battle Stance is up and neither Overpower nor Rend is wanted.
11. Hamstring weave while Windfury Totem is up (dual-wield also waits on the Bloodthirst/Whirlwind delay).
12. Reckless Swings.
13. Bloodrage when rage is under 90 (fight length is unknown, so remaining-time rules are skipped).
14. Berserker Rage on the same delay when Improved Berserker Rage is known.
15. Battle Shout when missing or inside the last 10 seconds.

Pre-pull: Berserker Rage → Bloodrage → Battle Shout → Reckless Swings → Charge (Battle Stance) or Intercept (Berserker Stance).

`/rotator fury` prints whether rage was readable. If combat hides rage, the numeric dump and weave caps cannot be applied.

### Marksmanship

In-combat order from the wowsims Forever Turret rotation. Cooldowns and pre-pull stay with the player.

1. Hunter's Mark, if it is not on the current target.
2. Serpent Sting — keep it up, but don't clip it.
3. Arcane Shot on cooldown.
4. Aimed Shot.
5. Sniper Shot, as soon as it is ready when nothing above can be pressed now.

Aimed Shot waits when Arcane Shot will be ready before the Aimed cast would finish, because that cast would delay Arcane Shot. Sniper Shot is not held back because Arcane Shot or Aimed Shot comes off cooldown during the cast. Aimed Shot and Multi-Shot share a cooldown, so either press locks both. Multi-Shot is not in this list.

**Range / dead zone:** Forever uses the vanilla hunter rule. Arcane Shot, Aimed Shot, and Serpent Sting need 8–35 yd (Auto Shot window). Sniper Shot reaches 45 yd. After Sniper Shot lands, the next 3 shots also reach 45 yd for 10 seconds. A boosted shot is left out if that buff would expire before it goes off. Hunter's Mark, Summon Hawk, and Aspects have no minimum range — only a max. In the dead zone or melee, Rotator prefers Hawk/Mark over deadzone shots. `/rotator range` prints what the client reports.

Hunter's Mark, Serpent Sting, Rapid Fire, Sniper Shot's range buff, and Aspect of the Hawk are read from the Cooldown Manager. Trueshot Aura is read the same way, but only out of combat. The setup is in [Cooldown Manager](#cooldown-manager).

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
- Fury: if combat hides rage, Heroic Strike dumps and weave caps cannot use the APL numbers. `/rotator fury` prints whether rage was readable.
- Fury: Sunder stacks from another warrior, and Expose Armor, are only skipped when the client lets Rotator see them.
- Fury: Battle Shout from another warrior can light the tracked bar. Rotator treats that bar as your own shout.
- Trueshot Aura from another hunter is checked only out of combat. In combat it is ignored.
- Fury: Windfury Totem that cannot be read skips Hamstring rather than weaving it blind.
- Fury: fight length is unknown, so Bloodrage uses the rage rule and skips the sim's remaining-time checks.

## Offline tests

```powershell
luajit tests/priority_spec.lua
luajit tests/hawks_spec.lua
luajit tests/melee_spec.lua
luajit tests/fury_spec.lua
```

## License

For personal use with WoW Forever. Hawk tracking is an independent implementation; it does not include HawkTimer source (All Rights Reserved).

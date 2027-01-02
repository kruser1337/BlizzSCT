# Changelog

## 2.3.0

Brings back what the original BlizzSCT did, wherever Forever allows it. The README has a comparison.

### Added

- **Only my hits (best guess)**, a new choice for **Show damage on**. Forever doesn't tell addons who dealt a
  hit, so in a group other players' damage on your enemies showed too. This choice pairs each hit with a line of
  the game's own combat log: with the Combat Log filter on **My actions**, a hit with a line is yours. Without
  lines it falls back to the timing of your casts and swings. It can still let a group member's hit through and
  can hide one of yours; the README says when. While it is selected the addon keeps the game sending combat log
  lines when the Combat Log tab is hidden. Hits it hides don't take a spell icon, so your own hits keep theirs.
  A few rules depend on your class and are chosen at login: late swings, Windfury, casters' weapon hits. A
  hit takes the line beside it (a direct hit's comes just before, a tick's just after), so a hit with no line
  yet is drawn one frame later. A damage shield's hit (Retribution Aura, Thorns) has no line; it is shown when
  the blow it answers lands, once the shield has proven itself over a few blows. Checked against recorded
  fights of every class; the README has the numbers.
- The **Rainfall**, **Diagonal**, **Shake** and **Spiral** styles, and the original's paths and fades for
  Fountain, Rise and Fall. Duration goes up to 4 s and spread to 300%.
- **Crit pop**: a critical hit slams in, recoils, bounces, pulses twice and shakes, and holds before it moves.
  **Slam size**, **Shake** and **Hold** are settings. The hold takes at most 85% of **Duration**, so the number
  always has time to move and fade.
- **Shorten large numbers**. In combat, where addons can't read the amount, the game's own formatter does it.
- **Icon size** and **Icon position** (right of the number by default, as in the original).
- Auto attacks are white when **Color by damage school** is on, and have no icon.
- 23 of the game's sounds for critical hits and kills instead of 6, and the fonts and sounds of
  LibSharedMedia if another addon has loaded it.
- A **Test** button, and a **Game settings** page: enemy nameplates, Blizzard's damage and healing numbers, and
  **Avoid doubled numbers**, which sets all three. A chat line at login if enemy nameplates are off.
- The settings are spread over six pages, one for each tab the original had.

### Changed

- **Only my hits** is the default for **Show damage on**, since the original showed only your own damage. A
  saved choice is kept.
- Misses use the **Color** setting instead of white, and the damage you take is colored by school instead of
  red, both as in the original.
- The critical hit sound is on by default (Heavy weapon crit), and critical hits are 140% by default. Saved
  settings keep their values; a saved sound is carried over.
- `/bsct test` runs for five seconds with random samples; typing it again stops it.
- Numbers are moved, scaled and faded by one loop per frame; the animation groups are gone.
- `/bsct debug` records 1200 lines instead of 600, including when the game writes a combat log line, and notes
  your class and level.

### Fixed

- The lists of waiting casts, swings and combat log lines only shrank when a hit arrived, so they grew for as
  long as you cast, crafted or healed without hitting anything. They are trimmed as they are added to.

## 2.2.0

### Fixed

- Numbers on nameplates didn't move. Forever doesn't draw a movement animation on anything anchored to a
  nameplate, so every number appeared, stayed where it was and faded, and the **Style**, **Spread** and
  **Duration** settings changed nothing you could see. The addon now moves each number itself, every frame,
  while numbers are on screen.
- Numbers that land close together were drawn over each other. Each enemy now has its own lanes: Fountain
  numbers alternate sides per enemy and start on their own side of the middle, and a number that would land on
  the one before it starts a line behind it.
- The attack icon went to the wrong hit when something else landed with a swing, such as a paladin's seal or a
  weapon proc. A hit that isn't physical no longer takes a swing's icon, so the white hit keeps it.
- A `/bsct debug` recording was lost on the second `/reload`. It now stays in the saved variables file until
  the next recording.

### Changed

- Rise and Fall move at a steady pace, so numbers in a row keep their distance.
- `/bsct debug` also records your settings and the game's damage text settings.

### Removed

- The **Smallest hit to show** setting. Forever hides damage amounts from addons in combat, so the addon could
  never compare a hit against it.

## 2.1.0

### Added

- Spell icons are back. Forever doesn't say which spell a hit came from, so the addon matches your casts, your
  pet's casts and your auto attack swings to the hits that follow them. It's a match by timing: usually right,
  and it can be wrong when a damage-over-time tick, your pet's melee or another player's hit lands in between.
  Turn it off with the new **Spell icons** setting.

### Fixed

- Strikes that replace a melee swing, such as Raptor Strike and Heroic Strike, showed a 0 next to their damage.
  Forever reports such a hit twice, once with no damage, and a report with no damage is no longer drawn.

### Changed

- `/bsct debug` records to the saved variables file instead of printing to chat, and also records casts, swings
  and the icon chosen for each hit. `/reload` after recording to write it to disk.

## 2.0.0

A rewrite for World of Warcraft: Forever (interface 16001). Other clients are no longer supported; use the
original [Vast-Studios/BlizzSCT](https://github.com/Vast-Studios/BlizzSCT) for those.

### Changed

- Damage is read from `UNIT_COMBAT`, since Forever closes the combat log to addons. Numbers now show every hit
  an enemy takes, not only yours. The new **Show damage on** setting limits them to enemies you are fighting
  (the default), your target, or every nameplate.
- Settings moved to the game's own panel under Esc > Options > AddOns. Settings from 1.x are not carried over.
- Numbers are animated by the game's animation system instead of a per-frame Lua loop.
- Sounds are picked from a short list of the game's own. Kill sounds play for kills by you and your group.
- Motion styles are Fountain, Rise and Fall.

### Removed

- Ace3, LibSharedMedia, LibEasing and the bundled sound files (about 3.8 MB).
- Spell icons, which need the spell that Forever no longer reports.
- Number abbreviation, the Rainfall, Diagonal, Shake and Spiral styles, and the crit shake settings.
- The Retail group-content fallback and the TOC files for other clients.

### Added

- `/bsct test` and `/bsct debug`.
- Saved settings are validated on login.

## 1.4.0 and earlier

See the [original repository](https://github.com/Vast-Studios/BlizzSCT/blob/main/CHANGELOG.md).

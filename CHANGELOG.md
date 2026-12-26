# Changelog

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

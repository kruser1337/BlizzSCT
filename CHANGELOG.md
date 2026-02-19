# BlizzSCT

## [v1.4.0](https://github.com/Vast-Studios/BlizzSCT/tree/v1.4.0) (2026-02-19)
[Full Changelog](https://github.com/Vast-Studios/BlizzSCT/compare/v1.3.9...v1.4.0) [Previous Releases](https://github.com/Vast-Studios/BlizzSCT/releases)

### Options Panel Overhaul
- Reorganized settings into 6 tabs: General, Appearance, Animation, Critical Hits, Kill Sound, Game Settings
- New setting: Text Outline Style (None / Thin / Thick)
- New setting: Spell Icon Position (Left / Right of text)
- New setting: Crit Shake Intensity (0-200%, 0 disables shake)
- New setting: Crit Hold Duration (0.2-2.0 seconds)
- New setting: Minimum Damage Threshold (filter small hits)
- New setting: Pet/Guardian Damage toggle

### Epic Crit Animation
- Complete crit animation rework: slam-in at 200% scale, violent recoil squash, elastic bounce with 3 oscillations, heartbeat double-pump, directional impact shake with ground pound
- All crit animation parameters are now user-configurable

### Bug Fixes & Stability
- Fix SWING_DAMAGE crit detection (was reading wrong combat log flag)
- Add bit.band fallback for Lua 5.4+ compatibility
- Wrap all taint-sensitive operations (GetCenter, IsShown, SetPoint) in pcall
- Protect all CVar, sound, and combat log calls against nil/restricted access
- Fix AceGUI BackdropTemplate errors on Classic clients
- Add dozens of nil-safety guards throughout the codebase
- Remove broken UNIT_DIED event handler

## [v1.3.9](https://github.com/Vast-Studios/BlizzSCT/tree/v1.3.9) (2026-01-26)
[Full Changelog](https://github.com/Vast-Studios/BlizzSCT/compare/v1.3.8...v1.3.9) [Previous Releases](https://github.com/Vast-Studios/BlizzSCT/releases)

- Update workflow and pkgmeta for CurseForge publishing  
- Add volume slider for kill sounds  
- Add CVar setup button to prevent double SCT  
- Add 4 additional shotgun kill sounds  
- Add Heavy Sniper Shot kill sound  

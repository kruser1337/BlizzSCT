# BlizzSCT Changelog

## Version 1.2.1 - January 26, 2026

### Fixed: Kill Sounds Now Work Properly
- **All sounds are now WoW built-in** - No more dependency on WeakAuras or Details!
- **65+ sound choices** including gunshots, explosions, bells, horns, and creature sounds
- Every sound is guaranteed to work on any WoW installation

---

## Version 1.2.0 - January 26, 2026

### Full Midnight (12.0+) Compatibility
This release adds comprehensive support for WoW Midnight's new API changes:

- **Secret Values Support**: Damage numbers now display even when combat data is "secret" (Blizzard's new data protection system). The addon uses `string.format()` and `AbbreviateLargeNumbers()` which work with secret values.
- **New PARTY_KILL Event**: Kill sounds now use the new Midnight `PARTY_KILL` event which works even when combat log is restricted.
- **New UNIT_DIED Event**: Additional kill detection using the Midnight `UNIT_DIED` event for more reliable kill sound triggers.
- **Improved Data Access Checks**: Better detection of when values are accessible vs. restricted using `canaccessvalue()` and `issecretvalue()` APIs.
- **Auto Content Switching**: BlizzSCT activates in solo content (where data isn't restricted) and switches to Blizzard's built-in SCT in raids/M+/PvP (where restrictions apply).

### How It Works in Midnight
- In **solo content** (questing, open world, delves): BlizzSCT works fully with damage numbers
- In **group content** (raids, M+, PvP): Combat log data is restricted by Blizzard, so BlizzSCT switches to Blizzard's built-in Floating Combat Text
- **Kill sounds** work everywhere thanks to the new PARTY_KILL event!

---

## Version 1.1.1 - January 24, 2026

### Bug Fix
- Fixed another "ADDON_ACTION_FORBIDDEN" error that could occur on login/reload
- Event registration now uses safe retry logic to handle WoW's protected phases

---

## Version 1.1.0 - January 24, 2026

### Kill Sound Feature
Play a satisfying sound effect every time you kill an enemy!
- **123 sounds to choose from** including the famous "Pikaboo" gunshot
- Sounds from Details, WeakAuras, and WoW built-in library
- Top picks: Big Gunshot, Shotgun, Wilhelm Scream, Thunder, Air Horn
- Test button to preview sounds before selecting
- Smart cooldown prevents sound spam during big pulls

### New Animation Styles
Three new ways for your damage numbers to move:
- **Diagonal** - Numbers fly up at an angle, alternating left and right
- **Shake** - Numbers vibrate with impact while floating up
- **Spiral** - Numbers spin outward in a circular pattern

### Number Formatting
- New option to show abbreviated numbers: 1,234 becomes "1.2k" and 1,500,000 becomes "1.5m"
- Makes big damage numbers easier to read at a glance

### Bug Fixes
- Fixed an error that appeared on login/reload ("ADDON_ACTION_FORBIDDEN")
- Better compatibility with WoW Midnight (Patch 12.0)

---

## Version 1.0.2 - January 21, 2026

### Smart Content Detection
BlizzSCT now knows when to step aside:
- Works normally in solo content (questing, open world, delves)
- Automatically switches to Blizzard's combat text in raids, M+, and PvP
- No manual switching needed - it just works!

---

## Version 1.0.1 - January 21, 2026

### Quick Setup
New tutorial section in options to help you get started:
- One-click toggle for enemy nameplates
- One-click toggle for Blizzard's floating combat text
- Helpful tips for WoW Midnight users

---

## Version 1.0.0 - Initial Release

### Core Features
- Smooth, animated damage numbers on enemy nameplates
- Color-coded by damage type (Fire = orange, Frost = blue, etc.)
- Critical hits are bigger and more visible
- Shows spell icons next to damage numbers
- Supports pet and guardian damage
- Shows misses, dodges, parries, and blocks
- Fully customizable fonts, sizes, and positions
- Works on all WoW versions: Retail, Classic, Anniversary, Cata, and Wrath

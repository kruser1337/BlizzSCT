# **BlizzSCT - Scrolling Combat Text**

**BlizzSCT** displays elegant, animated floating combat numbers directly on enemy nameplates. See your damage exactly where it matters - on your target.

> 💡 **Based on the awesome work from [NameplateSCT](https://www.curseforge.com/wow/addons/nameplate-scrolling-combat-text)** - reimagined and optimized for all WoW versions.

---

## **🆕 What's New in v1.2.1 - Sound Fix**

- **Fixed Kill Sounds** - All sounds now use WoW built-in audio (no external addons needed!)
- **65+ Sound Choices** - Gunshots, explosions, horns, creature roars, and more
- **Full Midnight Support** - Works with WoW 12.0+ "secret values" system
- **Smart Content Detection** - Damage numbers in solo content, Blizzard SCT in group content
- **Kill Sounds Work Everywhere** - Uses new PARTY_KILL event that works even with restrictions

---

## **ℹ️ WoW Midnight (12.0+) - How It Works**

Starting with WoW Midnight, Blizzard restricts combat log data in group content. BlizzSCT handles this automatically:

### Solo Content (Questing, Open World, Delves)
- ✅ BlizzSCT damage numbers work fully
- ✅ All features available

### Group Content (Raids, M+, PvP)
- ⚠️ Combat log restricted by Blizzard
- BlizzSCT automatically switches to Blizzard's built-in Floating Combat Text
- ✅ **Kill sounds still work!** (using new PARTY_KILL event)

---

## **Features**

### **🎯 Nameplate-Anchored Numbers**

- Damage numbers appear directly on enemy nameplates
- Numbers follow the nameplate as enemies move
- Clean, uncluttered combat feedback

### **🎨 Fully Customizable Appearance**

- Adjustable text size and font (LibSharedMedia support)
- Color by damage school (Fire, Frost, Shadow, etc.)
- Critical hits displayed larger with distinct color
- Optional spell icons next to damage numbers

### **✨ Smooth Animations**

- **Fountain** - Numbers arc outward in alternating directions
- **Rise** - Numbers float upward
- **Fall** - Numbers drift downward
- **Rainfall** - Numbers scatter and fall like rain
- **Diagonal** - Numbers fly up at an angle
- **Shake** - Numbers vibrate with impact
- **Spiral** - Numbers spin outward in a circle
- Configurable animation duration

### **🔫 Kill Sound**

- Play a sound effect when you kill an enemy
- 65+ sounds including gunshots, explosions, horns, and creature roars
- All sounds are WoW built-in (no external addons needed!)
- Test button to preview sounds

### **⚙️ Additional Options**

- Adjustable X/Y position offset
- Horizontal spacing control
- Pet/Guardian damage support
- Miss/Dodge/Parry/Block text display
- Optional incoming damage display (screen center)
- Number abbreviation (1.2k, 1.5m)

---

## **Slash Commands**

- `/bsct` or `/blizzsct` - Open settings panel

---

## **Compatibility**

Works with all WoW versions:

- Retail (The War Within)
- Classic Anniversary
- Classic Era
- Wrath of the Lich King Classic
- Cataclysm Classic

---

## **Requirements**

Embedded libraries (no additional downloads needed):

- Ace3
- LibSharedMedia-3.0
- LibEasing

All kill sounds use WoW's built-in audio - no additional addons needed!

---

## **Credits**

Special thanks to **mpstark** for creating the original [NameplateSCT](https://www.curseforge.com/wow/addons/nameplate-scrolling-combat-text) addon that inspired this project.

---

## **Feedback & Issues**

Found a bug or have a feature request? Leave a comment on CurseForge!

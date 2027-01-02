# BlizzSCT for WoW Forever

Floating damage numbers on enemy nameplates, for **World of Warcraft: Forever** (interface 16001).

This is a fork of [Vast-Studios/BlizzSCT](https://github.com/Vast-Studios/BlizzSCT), rewritten from scratch for
Forever. The original reads the combat log, which Forever closes to addons, so it shows nothing there. This
version reads the `UNIT_COMBAT` event instead and is built only from what the game already ships: no libraries
and no sound files. It aims to look and behave like the original wherever Forever allows it; the
[comparison](#compared-with-the-original) lists what matches and what can't.

It supports Forever only. For Retail, Anniversary and the other Classic clients, use the original.

## What it does

- Shows each hit an enemy takes as a number on its nameplate, colored by damage school. Auto attacks are white.
- Seven motion styles, with the original's paths: Fountain, Rise, Fall, Rainfall, Diagonal, Shake and Spiral.
- Critical hits are bigger and, with **Crit pop**, slam in, recoil, bounce, pulse and shake before they move.
  Slam size, shake and hold time are settings.
- Shows the spell's icon beside its damage, left or right, at a size you choose, matched by timing (see below).
- Shortens large numbers (1234 becomes 1.2k), also in combat, where the game's own formatter does it.
- Shows Miss, Dodge, Parry, Block, Resist, Immune and the like, in your game's language.
- Optional: the damage you take (mid-screen), a critical hit sound and a kill sound, from 23 of the game's own
  sounds.
- Fonts and sounds that other addons share through LibSharedMedia are offered too, if such an addon is loaded.
- A **Test** button, and a page of the game's own settings that matter here: enemy nameplates and Blizzard's
  floating damage and healing numbers.

## What Forever doesn't allow

Forever tells addons *which enemy* took a hit, but not *who dealt it* or *with which spell*. That has three
consequences you should know before installing:

| You might expect | What you get |
| --- | --- |
| Only my own damage | Every hit on the enemy. Solo, that is your damage and your pet's. In a group, other players' hits on the same enemy show too, unless you pick **Only my hits**, which is a guess. |
| The right spell icon on every hit | A good guess. See [Spell icons](#spell-icons). |
| A kill sound for my kills only | It plays for kills by you and your group. |

The **Show damage on** setting narrows it down as far as the game allows:

- **Only my hits (best guess)** (default): among the enemies you're fighting, only the hits that look like
  yours. See below.
- **Enemies I'm fighting**: your target, your pet's target, and enemies you have threat on.
- **My target only**
- **Every enemy nameplate**

### Only my hits

The game writes a line to its Combat Log chat tab for everything that passes the tab's filter. Addons can't read
those lines, but they are told when one is written. With the filter on **My actions**, which is the default, every
line is something you or your pet did. **Only my hits** pairs each hit on an enemy with one of those lines: a hit
with a line is yours, a hit without one is someone else's.

The game sends a hit and its line next to each other: a direct hit comes right after its line, and a tick of
damage over time right before it. A swing is the exception: its line comes when the swing starts, and the hit
lands up to a second and a half later. So a hit takes the line beside it, a weapon hit can take a swing's
earlier line, and a hit with no line before it is decided one frame later, once its line could have followed.

What it needs:

- **The Combat Log filter on "My actions".** With another filter, or before the first line has arrived, the addon
  falls back to guessing from the timing of your own casts and melee swings, which is less exact.
- **The game sending the lines.** The game stops when the Combat Log tab is hidden, so while this choice is
  selected the addon switches them back on (`C_CombatLog.SetFilteredEventsEnabled`). Nothing else about your
  combat log is changed.

It is still a guess, and it can be wrong in both directions:

- **A group member's hit can show.** A melee hit of theirs that lands between your swing and your own hit can take
  your swing's line. A line with no hit of its own, such as mana you gain, can vouch for a hit that lands in the
  same moment. Your killing blows and your heals on yourself, your pet and your group are left out.
- **A hit of yours can be hidden**, when someone else's hit took its line first.

#### Classes

The rules are the same for every class except where a class needs its own, which is chosen when you log in:

| Class | What is different |
|---|---|
| Warrior, rogue, hunter, druid | A swing's hit can land up to 1.6 s after its line (two weapons, a druid's forms), so the line waits that long. |
| Shaman | The same, and the extra attacks of Windfury Weapon take the lines that follow a swing or a strike. |
| Mage, priest, warlock | Nothing they do themselves is physical except a swing, so a weapon hit only takes a swing's line and can't take a spell's or a wand's. |
| Paladin | A swing's line waits 1.2 s. |

For every class:

- While you are shooting (a wand, a bow, Auto Shot), a line can be up to 0.35 s older than its hit.
- A spell that flies can write its line up to 0.35 s before it lands; the line counts if it came after the cast.
- A miss has no line. It takes your swing, or the cast it answers.
- With a pet, its swings are paired with their own lines. Until the first one has been, every weapon hit on the
  pet's target shows.
- A bleed's tick can take the line of a swing that hasn't landed yet. The tick's own line then pays for the
  swing's hit.
- A damage shield (Retribution Aura, Thorns) can hit back without writing a line. The game reports that hit when
  the enemy starts its swing, and the blow on you when the swing lands, 0.2 to 0.9 s later. Such a hit is held
  and shown when the blow lands, wounding or blocked, if the enemy is on you. A school has to prove itself first:
  alone that takes three blows, in a group four blows in five, so the first few stay hidden. A weapon-school
  shield (spikes) always does.

How it was checked:

- **Paladin**, against recordings made with this addon and the game's own combat log file. Among other players:
  130 of 132 of the player's hits drawn, 37 of 39 hits of other players hidden. A second fight with Retribution
  Aura on, recorded in game with earlier builds that hid the aura's hits and replayed through this one: among
  other players 134 of 140 drawn and all 60 hits of other players hidden; alone 165 of 174 drawn.
- **Warlock and warrior**, against the labelled recordings that
  [NameplateSCT Reforged](https://github.com/dbspringer/nameplatesct-reforged) keeps for its own tests, replayed
  through this addon. Alone, 1616 of 1654 hits of the player and the pet were drawn (98%). In dungeon groups
  87% were, and 93% of other players' hits were hidden. The pet's swings do worst in a group: a party member's
  weapon hit on the same enemy can take the line of a swing that is still on its way.
- **Druid, hunter, mage, priest, rogue, shaman** (and paladin and warlock again), against the fights that
  players of [BattleText Forever](https://github.com/severd8/battletextforever) recorded for its tests. Those
  come with that addon's verdict for each hit, not with the game's log, so this measures agreement with it:
  druid 94% of 852 hits, hunter 96% of 89, mage 17 of 17, priest 95% of 353, rogue 42 of 46, shaman 90% of
  235, paladin 91% of 205 before damage shields were shown (that addon's verdicts count a shield's hit as not
  the player's), warlock 93% of 84.
- **Warrior**: one labelled recording with two weapons (76 of 80 hits drawn), and two unlabelled ones of
  Heroic Strike from the same addon, fought alone: all 19 hits drawn.

None of this was tested in game here except the paladin. If the mode hides your damage, switch back to
**Enemies I'm fighting**
and send a `/bsct debug` recording; it notes your class and level.

Numbers appear on nameplates, so enemy nameplates have to be on.

### Spell icons

A hit doesn't say which spell it came from, but Forever does tell addons what you and your pet cast and when
your melee swings. The addon lines those up with the hits that follow: a cast gives the next hit its icon,
including Auto Shot and wand shots. A melee swing gives the next physical hit no icon and marks it as an auto
attack, which is drawn in white, as the original did. A hit with neither before it gets no icon.

That is right for most hits. It can put an icon on the wrong number when something with no cast of its own
lands in between: a damage-over-time tick, your pet's melee, or another player's hit on the same enemy. Ticks
of damage-over-time spells themselves get no icon. If the guesses bother you, turn **Spell icons** off.

## Install

1. Download the latest zip from [Releases](../../releases), or clone this repository.
2. Put the folder in `World of Warcraft/_forever_/Interface/AddOns/` and name it `BlizzSCT`.
3. Remove any older BlizzSCT folder first. Settings from version 1.x are not carried over.

## Settings

`/bsct` opens the page under **Esc > Options > AddOns > BlizzSCT**. It uses the game's own settings panel, with
one page below it for each tab the original had: Appearance, Animation, Critical hits, Kill sound and Game
settings.

| Command | Does |
| --- | --- |
| `/bsct` | Opens the settings. |
| `/bsct test` | Five seconds of sample numbers on your target's nameplate, or mid-screen without a target. |
| `/bsct debug` | Records the next 1200 combat events for a bug report. `/reload` afterwards to save them. |

To see each hit only once, turn off **Blizzard's damage numbers** under **Game settings**, or click **Avoid
doubled numbers** there. Those change the game's own settings, so they stay as you left them if you remove the
addon.

## Compared with the original

| The original (1.4) | Here |
| --- | --- |
| Only your damage and your pet's | **Only my hits**, the default. It is a guess (above); **Show damage on** has the other choices. |
| Seven animation styles, duration, spread, offsets | The same, with the same paths. Fountain, Rise and Fall also keep numbers that land together apart. |
| Crit pop: slam, recoil, bounce, pulse, shake; slam size, shake, hold | The same |
| Spell icon left or right, icon size | The same; the icon is part of the text. Which spell is a guess (above). |
| White auto attacks, school colors | The same. A physical hit is white when one of your swings explains it. |
| Shorten large numbers (1.2k) | The same out of combat. In combat the game formats the number: 1.2K. |
| Fonts from LibSharedMedia | Five built in, plus LibSharedMedia's if another addon loaded it |
| About 100 bundled sound files, 32 game sounds | The game sounds, plus LibSharedMedia's. No files are bundled. |
| Test button, Setup CVars, nameplate and Blizzard text toggles, nameplate warning | The same |
| Six tabs in an Ace3 window | Six pages in the game's own settings panel |
| Minimum damage | Not possible: the amount is hidden from addons in combat |
| Pet damage toggle and pet color | Not possible: a hit doesn't say it was the pet's |
| A killing blow's number follows the screen when the nameplate goes | It finishes where the nameplate was; the game won't say where that is on screen |
| Switches to Blizzard's text in raids and dungeons | Not needed: `UNIT_COMBAT` works everywhere |

## Security

The addon runs inside the game's Lua sandbox, so it can't touch files, the network or other programs.

- **Network and chat:** it sends nothing. No addon messages, no chat messages, no whispers.
- **Stored data:** only its own settings, in `WTF/Account/<account>/SavedVariables/BlizzSCT.lua`, and a combat
  recording there if you run `/bsct debug`, which the next login clears. No character names.
- **Untrusted input:** that settings file and what you type after `/bsct`. Every saved value is checked on
  login against a fixed type, range or list of choices, and anything else is replaced with the default. Slash
  input is matched against two fixed words and is never run as code.
- **Game settings it can change:** Blizzard's floating damage and healing numbers (and their pet and periodic
  variants) and enemy nameplates, only when you click their checkboxes or **Avoid doubled numbers** on the Game
  settings page. And whether the game sends combat log lines while the Combat Log tab is hidden, which it
  switches on while **Only my hits** is selected and during a `/bsct debug` recording.
- **Other addons' media:** if LibSharedMedia is loaded, its font and sound names are listed and the one you pick
  is saved by name. A saved name is length-checked and may not contain escape codes; a name nothing registers
  falls back to the game's font, or plays nothing.
- **Protected frames:** it only anchors its own text to a nameplate. It never moves, hides or reads Blizzard's
  frames, and does nothing that needs to be out of combat.
- **Nothing to configure:** no accounts, keys or credentials.

Found a security problem? Please report it privately through the repository's **Security** tab instead of a
public issue.

## Reporting a problem

If numbers or icons are missing, doubled or wrong on your client:

1. Type `/bsct debug` and fight for a minute.
2. Type `/reload`.
3. Open an issue and attach the `BlizzSCTDebug` part of
   `WTF/Account/<account>/SavedVariables/BlizzSCT.lua`.

The recording holds combat events only: unit tokens such as `nameplate3`, spell names and timings. It has no
character or account names.

## Credits

- [Vast-Studios](https://github.com/Vast-Studios/BlizzSCT) for the original BlizzSCT.
- mpstark for [NameplateSCT](https://www.curseforge.com/wow/addons/nameplate-scrolling-combat-text), which
  BlizzSCT is based on.

MIT licensed, see [LICENSE](LICENSE).

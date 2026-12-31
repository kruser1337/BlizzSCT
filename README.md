# BlizzSCT for WoW Forever

Floating damage numbers on enemy nameplates, for **World of Warcraft: Forever** (interface 16001).

This is a fork of [Vast-Studios/BlizzSCT](https://github.com/Vast-Studios/BlizzSCT), rewritten from scratch for
Forever. The original reads the combat log, which Forever closes to addons, so it shows nothing there. This
version reads the `UNIT_COMBAT` event instead and is built only from what the game already ships: no libraries,
no sound files, about 650 lines of Lua.

It supports Forever only. For Retail, Anniversary and the other Classic clients, use the original.

## What it does

- Shows each hit an enemy takes as a number on its nameplate, colored by damage school.
- Makes critical hits bigger, with a short pop before they move.
- Shows the spell's icon beside its damage, matched by timing (see below).
- Shows Miss, Dodge, Parry, Block, Resist, Immune and the like, in your game's language.
- Three motion styles: Fountain, Rise and Fall.
- Optional: the damage you take (mid-screen), a critical hit sound and a kill sound.

## What Forever doesn't allow

Forever tells addons *which enemy* took a hit, but not *who dealt it* or *with which spell*. That has three
consequences you should know before installing:

| You might expect | What you get |
| --- | --- |
| Only my own damage | Every hit on the enemy. Solo, that is your damage and your pet's. In a group, other players' hits on the same enemy show too. |
| The right spell icon on every hit | A good guess. See [Spell icons](#spell-icons). |
| A kill sound for my kills only | It plays for kills by you and your group. |

The **Show damage on** setting narrows it down as far as the game allows:

- **Enemies I'm fighting** (default): your target, your pet's target, and enemies you have threat on.
- **My target only**
- **Every enemy nameplate**

Numbers appear on nameplates, so enemy nameplates have to be on.

### Spell icons

A hit doesn't say which spell it came from, but Forever does tell addons what you and your pet cast and when
your melee swings. The addon lines those up with the hits that follow: a cast gives the next hit its icon,
including Auto Shot and wand shots, and a melee swing gives the next hit the Attack icon. A hit with neither
before it gets no icon.

That is right for most hits. It can put an icon on the wrong number when something with no cast of its own
lands in between: a damage-over-time tick, your pet's melee, or another player's hit on the same enemy. Ticks
of damage-over-time spells themselves get no icon. If the guesses bother you, turn **Spell icons** off.

## Install

1. Download the latest zip from [Releases](../../releases), or clone this repository.
2. Put the folder in `World of Warcraft/_forever_/Interface/AddOns/` and name it `BlizzSCT`.
3. Remove any older BlizzSCT folder first. Settings from version 1.x are not carried over.

## Settings

`/bsct` opens the page under **Esc > Options > AddOns > BlizzSCT**. It uses the game's own settings panel.

| Command | Does |
| --- | --- |
| `/bsct` | Opens the settings. |
| `/bsct test` | Shows sample numbers on your target's nameplate, or mid-screen without a target. |
| `/bsct debug` | Records the next 1200 combat events for a bug report. `/reload` afterwards to save them. |

To see each hit only once, turn off **Blizzard's damage numbers** on the same page. That checkbox changes the
game's own setting, so it stays as you left it if you remove the addon.

## Security

The addon runs inside the game's Lua sandbox, so it can't touch files, the network or other programs.

- **Network and chat:** it sends nothing. No addon messages, no chat messages, no whispers.
- **Stored data:** only its own settings, in `WTF/Account/<account>/SavedVariables/BlizzSCT.lua`, and a combat
  recording there if you run `/bsct debug`, which the next login clears. No character names.
- **Untrusted input:** that settings file and what you type after `/bsct`. Every saved value is checked on
  login against a fixed type, range or list of choices, and anything else is replaced with the default. Slash
  input is matched against two fixed words and is never run as code.
- **Game settings it can change:** one, Blizzard's floating damage numbers, and only when you click its checkbox.
- **Protected frames:** it only anchors its own text to a nameplate. It never moves, hides or reads Blizzard's
  frames, and does nothing that needs to be out of combat.
- **Nothing to configure:** no accounts, keys or credentials.

Found a security problem? Please report it privately through the repository's **Security** tab instead of a
public issue.

#If numbers or icons are missing, doubled or wrong on your client:

1. Type `/bsct debug` and fight for a minute.
2. Type `/reload`.
3. Open an issue and attach the `BlizzSCTDebug` part of
   `WTF/Account/<account>/SavedVariables/BlizzSCT.lua`.

The recording holds combat events only: unit tokens such as `nameplate3`, spell names and timings. It has no
character or account names.

he
lines it printed.

## Credits

- [Vast-Studios](https://github.com/Vast-Studios/BlizzSCT) for the original BlizzSCT.
- mpstark for [NameplateSCT](https://www.curseforge.com/wow/addons/nameplate-scrolling-combat-text), which
  BlizzSCT is based on.

MIT licensed, see [LICENSE](LICENSE).

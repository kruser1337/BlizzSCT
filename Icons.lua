-- Works out which spell a hit came from, for the icon next to the number.
--
-- UNIT_COMBAT doesn't name the spell, but Forever still tells addons what the player and their pet cast
-- (UNIT_SPELLCAST_SUCCEEDED, never secret for those two) and when the player's melee swings (PLAYER_SWING).
-- Each cast and swing is a "source" waiting for its hit, and each hit on an enemy takes the oldest source still
-- waiting: a cast gives its icon, and a swing gives none but marks the hit as an auto attack, which the original
-- BlizzSCT drew in white and without an icon. That is a match by timing, so it's right most of the time and
-- wrong when something with no source of its own lands in between, such as a damage-over-time tick, the pet's
-- melee, or another player's hit.
--
-- Forever reports a strike that replaces a swing (Raptor Strike, Heroic Strike) twice in the same moment: first
-- as the spell's hit, with no damage, then as the swing's, with the damage. Display.lua draws nothing for a hit
-- with no damage, and the second report gets the strike's icon here.
--
-- A swing's own hit is physical and lands about half a second after PLAYER_SWING. Other things land with the
-- swing itself: a paladin's seal reports its Holy damage in that moment, and weapon procs do the same. So a hit
-- of another school leaves the swings waiting for their physical hit, and takes a cast or nothing.
local _, ns = ...

local GetTime, issecretvalue = GetTime, issecretvalue

local SAME_MOMENT = 0.05 -- seconds; a strike, a swing and a hit this close together are one blow
local MELEE_WAIT = 0.7 -- how long a source waits for its hit: a swing's lands about 0.45 s after it starts,
local RANGED_WAIT = 1.5 -- and a missile has to fly there first
local AREA_WAIT = 0.15 -- hits on other enemies this soon after a spell's first hit are the same spell
local MELEE_RANGE = 5 -- yards; spells that reach further count as ranged
local RANGED_SWING = Enum.PlayerSwingType and Enum.PlayerSwingType.Ranged or 2
local PHYSICAL = 1 -- the school mask of a weapon swing

local ECHO = 0 -- in place of an icon: the swing that a melee strike just replaced, whose hit is the strike's
local icons, expires, head, tail = {}, {}, 1, 0 -- the waiting sources, oldest at head; an icon of false is a swing
local melee = {} -- whether each waiting source is a melee one
local spells = {} -- spell ID -> { icon, wait, ranged }, or false for a spell that deals no damage of its own
local channel -- the icon of the spell being channeled, whose ticks have no cast of their own
local lastIcon, lastUnit, lastTime, lastMelee = nil, nil, 0, false -- the source the last hit took
local CROWDED = 16 -- entries used up at the front of the queue before the rest is moved back to the start

local function Clear()
    head, tail, channel, lastIcon = 1, 0, nil, nil
end

-- Drops the sources whose time is up. Casts come without hits too (crafting, mounting up, buffs with no
-- target), so this also runs when a source is added, or the queue would grow until the next fight.
local function Expire(now)
    while head <= tail and expires[head] < now do
        head = head + 1
    end
    if head > tail then
        head, tail = 1, 0
    elseif head > CROWDED then
        local count = 0
        for i = head, tail do
            count = count + 1
            icons[count], expires[count], melee[count] = icons[i], expires[i], melee[i]
        end
        head, tail = 1, count
    end
end

local function Push(icon, wait)
    local now = GetTime()
    Expire(now)
    tail = tail + 1
    icons[tail], expires[tail], melee[tail] = icon, now + wait, wait == MELEE_WAIT
end

local function Spell(spellID)
    local spell = spells[spellID]
    if spell == nil then
        spell = false
        local helpful = C_Spell.IsSpellHelpful(spellID) and not C_Spell.IsSpellHarmful(spellID)
        -- "Attack" is cast when auto attack is switched on, not when it hits; the swings stand for it. Auto Shot
        -- and wands are cast on every shot, and keep their icon.
        local attack = C_Spell.IsAutoAttackSpell(spellID) and not C_Spell.IsAutoRepeatSpell(spellID)
            and not C_Spell.IsRangedAutoAttackSpell(spellID)
        if not helpful and not attack then
            local info, icon = C_Spell.GetSpellInfo(spellID), C_Spell.GetSpellTexture(spellID)
            if info and icon then
                local ranged = (info.maxRange or 0) > MELEE_RANGE
                spell = { icon, ranged and RANGED_WAIT or MELEE_WAIT, ranged }
            end
        end
        spells[spellID] = spell
    end
    return spell
end

ns.SpellSource = Spell -- Mine.lua reads the same casts

-- The icon for a hit of `school` on `unit`; false if the hit is an auto attack's, which has none; nil if nothing
-- the player did explains the hit. The school can be a secret or missing; then any source fits.
function ns.TakeIcon(unit, school)
    local now = GetTime()
    Expire(now)
    local at = head -- the oldest source that fits this hit
    if school and not issecretvalue(school) and school ~= PHYSICAL then
        while at <= tail and (not icons[at] or icons[at] == ECHO or expires[at] < now) do
            at = at + 1
        end
    end
    if at <= tail then
        local icon, wasMelee, pushed = icons[at], melee[at], expires[at] - MELEE_WAIT
        for i = at, tail - 1 do -- close the gap; the queue is a handful of entries at most
            icons[i], expires[i], melee[i] = icons[i + 1], expires[i + 1], melee[i + 1]
        end
        tail = tail - 1
        if head > tail then
            head, tail = 1, 0
        end
        if icon == ECHO then
            if now - pushed <= SAME_MOMENT and lastIcon then
                return lastIcon
            end
            icon = false -- no hit came with it at once, so it was a swing of its own after all
        end
        lastIcon, lastUnit, lastTime, lastMelee = icon, unit, now, wasMelee
        return icon
    elseif lastIcon and unit ~= lastUnit and now - lastTime <= AREA_WAIT then
        return lastIcon
    end
    return channel
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, arg1, arg2, spellID)
    if ns.log then
        ns.log(event, arg1, arg2, spellID)
    end
    if event == "PLAYER_SWING" then
        if arg2 == RANGED_SWING then
            return -- a shot is also a cast (Auto Shot, a wand's Shoot), and that carries the icon
        end
        -- A melee strike and a swing in the same moment: the strike replaced this swing, and a hit that comes
        -- with the swing at once (a real swing's takes about 0.45 s) is the strike's.
        local now = GetTime()
        local replaced = lastIcon and lastMelee and now - lastTime <= SAME_MOMENT
        if not replaced and head <= tail then
            replaced = icons[tail] and icons[tail] ~= ECHO and melee[tail]
                and now - (expires[tail] - MELEE_WAIT) <= SAME_MOMENT
        end
        Push(replaced and ECHO or false, MELEE_WAIT)
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        channel = nil
    elseif not issecretvalue(spellID) then
        local spell = Spell(spellID)
        if event == "UNIT_SPELLCAST_CHANNEL_START" then
            channel = spell and spell[1] or nil
        elseif spell then
            Push(spell[1], spell[2])
        end
    end
end)

-- Called after any setting changes: listens only while the icons, or the white of auto attacks, are wanted.
function ns.ApplyIcons(wanted)
    Clear()
    if wanted then
        for _, event in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START",
            "UNIT_SPELLCAST_CHANNEL_STOP" }) do
            frame:RegisterUnitEvent(event, "player", "pet")
        end
        frame:RegisterEvent("PLAYER_SWING")
    else
        frame:UnregisterAllEvents()
    end
end

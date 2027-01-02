-- Works out whether a hit on an enemy was the player's own, for the "Only my hits" choice of Show damage on.
--
-- UNIT_COMBAT doesn't say who dealt a hit, and Forever hides threat and the damage meter from addons in combat.
-- There are two ways left to tell.
--
-- The game's own combat log. The Combat Log chat tab is fed by COMBAT_LOG_MESSAGE, one finished line of text per
-- entry that passes the tab's filter. Addons can't read the text, but with the filter on "My actions" every line
-- is something the player or their pet did, so each line is a credit for one hit. In a recording of a paladin
-- (2026-12-31, 199 lines) a spell's line came in the same frame as its hit and before it, or up to 0.15 s early;
-- a swing's line came with PLAYER_SWING, and its hit 0.3 to 1 s later. So a hit of a spell school takes a fresh
-- line, and a weapon hit or a miss takes the line of a swing's frame. A heal on the player writes a line too,
-- which is dropped. A few swings got no line, so a weapon hit can also take its swing's credit below; a line and
-- a swing of the same frame are one credit. The game sends lines only while "filtered events" are on and turns
-- them off when the tab is hidden, so this keeps them on. This way is used once a line has arrived and while the
-- filter is My actions.
--
-- The other classes weren't recorded here. What is known of them comes from NameplateSCT Reforged, which pairs
-- hits with lines the same way and keeps labelled recordings of warlocks, warriors, a druid and a shaman
-- (github.com/dbspringer/nameplatesct-reforged, src/Pairing.lua and src/LineKind.lua):
--
--   * A spell's line came at most 0.12 s before its hit, a wand's or a bow's up to 0.33 s before.
--   * With two weapons a swing's hit came up to 1.47 s after its line, and never sooner than 0.28 s.
--   * The pet's swings write lines too, 0.25 to 1.1 s before their hits, with no event like PLAYER_SWING.
--   * An extra attack from a weapon enchant (Windfury) writes its line up to 0.12 s after the swing or strike
--     that set it off, and its hit follows 0.14 to 1.41 s later.
--   * A strike that replaces a swing (Heroic Strike, Maul, Raptor Strike) is reported twice in one frame, first
--     with no damage, and has one line.
--   * A killing blow writes a white line with no hit of its own.
--   * A tick of damage over time is reported before its line, in the same frame; a direct hit after its line.
--
-- And from BattleText Forever's notes on its players' recordings (github.com/severd8/battletextforever,
-- DEVNOTES.md):
--
--   * A spell that flies can write its line well before it lands: a shaman's Lightning Bolt 0.16 to 0.3 s.
--   * A miss has no line under My actions, a spell's (Resist, Immune) as little as a swing's.
--   * A druid's swing hit came up to 1.5 s after its line with one weapon, as a bear and as a cat.
--   * A cat's Rake and Rip ticks took the lines of swings on their way, and the white hits went missing.
--   * A mage's wand line was taken by a party member's weapon hit in the same frame.
--
-- What differs by class is in CLASSES below and is picked once, at login. The rest holds for every class: a
-- line that comes with no hit is left over, and a tick of a bleed, which is physical like a swing's hit, can
-- take the line of a swing that is still on its way. The line it leaves behind then stands in for the swing's.
--
-- The rules were then run on NameplateSCT Reforged's labelled recordings (16 of warlocks, alone and in dungeon
-- groups, and one of a warrior with two weapons). That showed the order of things within a frame: a direct
-- hit comes right after its line, and a tick right before its line, with no other hit between the two. So a
-- hit takes the line next to it, and a hit with no line before it waits for the end of the frame. Alone, 1601
-- of 1654 of the players' and pets' hits were drawn. In the groups 86% were, and 93% of 29836 hits of others
-- were hidden; the pet's swings do worst there (two in five drawn), since a party member's weapon hit on the
-- same enemy can take the line of a swing that is still on its way. (After later fixes: 1616 of 1654, and 87%.)
--
-- Last, BattleText Forever's recorded fights of its players (druid, hunter, mage, priest, rogue, shaman, paladin,
-- warlock) were replayed and compared with that addon's verdicts: 90 to 100% the same per class. From those: a
-- strike doesn't always get a line and lands in the frame of its cast, which can be reported after the hit; and
-- two ticks in one frame each have their own line after them, so a hit never takes a line that followed another.
--
-- Timing, when there are no lines. The game tells addons when the player and their pet cast
-- (UNIT_SPELLCAST_SUCCEEDED) and when the player's melee swings (PLAYER_SWING). So a hit counts as the player's
-- when it fits something they just did:
--
--   * Each harmful cast and each swing is a credit for one blow. A physical hit or a miss takes the oldest credit
--     still waiting; a hit of another school takes the oldest cast. Hits that land within a moment of a credited
--     one are the same blow: an area spell on other enemies, or a strike the game reports twice.
--   * Seals and weapon procs land with the swing and leave its credit for the white hit that follows.
--   * Damage that ticks has no cast or swing beside it. Its school counts as the player's once enough of its hits
--     were proven: they came in the same frame as a cast, with a swing, as a missile's hit, or while channeling.
--   * The first hit after a cast that nothing answered is taken for that cast's first tick, unless the cast is
--     known to be answered by a school the player already deals, as Consecration is by Holy.
--
-- It is a guess. Another player's hit passes when it lands on one of the player's credits or in a school the
-- player deals too, and a hit of the player's is dropped when it follows nothing: the later ticks of a
-- damage-over-time spell in a school the player deals no direct damage in, or the first seconds after logging in.
local _, ns = ...

local GetTime, issecretvalue = GetTime, issecretvalue
local UnitExists, UnitIsUnit = UnitExists, UnitIsUnit

local SAME_FRAME = 0.02 -- seconds; events this close arrived together, and hits this close are one blow
local WITH_SWING = 0.15 -- a seal or weapon proc lands this soon after the swing starts
local STRIKE_WAIT = 0.3 -- how long a melee-range cast waits for its hit, which lands in the same frame
local ADOPT_WAIT = 3.5 -- how long a cast that nothing answered waits for a first tick
local PROOFS, SHARE = 3, 0.25 -- a school is the player's with this many proven hits, and this share of all its hits
local REMEMBER = 60 -- hits of a school after which its counts are halved, so an old fluke fades
local PHYSICAL = 1 -- the school mask of a weapon swing
local RANGED_SWING = Enum.PlayerSwingType and Enum.PlayerSwingType.Ranged or 2
local LINE_FRESH = 0.15 -- a spell's combat log line comes this long before its hit at most
local PET_HIT, PET_WAIT = 0.25, 1.1 -- the pet's swing lands this long after its line
local TICKS_KNOWN = 3 -- after this many ticks of a school, the line that follows a hit of it is kept for that hit
local EARLIER = 0.001 -- a line at least this old came in an earlier frame
local PROC_GAP = 0.15 -- an extra attack's line comes this long after the swing or strike that set it off
local SWINGS = 4 -- how many of the last swings are remembered; with two fast weapons three can be on their way
local SHOT_FRESH = 0.35 -- a shot's line can come this long before its hit (other addons' notes; untested here)
local FLIGHT_FRESH = 0.35 -- and so can the line of a spell that flies, if it came after the cast

-- What differs by class. `from` and `wait`: the soonest and the latest a swing's hit follows its line; a longer
-- wait gives another player's hit more time to take the line, so only the classes that need it have it.
-- `procs`: a weapon enchant makes extra attacks, whose lines come just after the swing and wait like a swing's.
-- `caster`: nothing the class does itself is physical but its swing, so a weapon hit takes a swing's line only.
local ONE_WEAPON = { from = 0.3, wait = 1.2 } -- the paladin of the recordings: 0.4 to 0.55 s, at times just under 1 s
local LATE_SWINGS = { from = 0.25, wait = 1.6 } -- two weapons, and a druid's forms
local CASTER = { from = 0.3, wait = 1.2, caster = true }
local CLASSES = {
    WARRIOR = LATE_SWINGS,
    ROGUE = LATE_SWINGS,
    HUNTER = LATE_SWINGS,
    DRUID = LATE_SWINGS,
    SHAMAN = { from = 0.14, wait = 1.6, procs = true }, -- Windfury Weapon
    MAGE = CASTER,
    PRIEST = CASTER,
    WARLOCK = CASTER,
}
local class = ONE_WEAPON -- paladins, and until the class is known
local SHOOTING = 3 -- seconds after a ranged swing that the player still counts as shooting
local KEEP_LINES = 2 -- seconds between checks that the game still sends lines
local LONG_AGO = -1000
local CROWDED = 32 -- entries used up at the front of a queue before the rest is moved back to its start

local made, expires, casts, isMissile = {}, {}, {}, {} -- the waiting credits, oldest at head; casts holds the
local head, tail = 1, 0 -- spell ID of a cast and false for a swing
local lastSwing, lastBlow, unanswered = LONG_AGO, LONG_AGO, LONG_AGO -- when each last happened
local swings, swingAt = {}, 0 -- when the last few swings started, and where the newest is
local lastShot = LONG_AGO -- when the last ranged swing or shot started (Auto Shot, a wand)
local strike = LONG_AGO -- when the player last cast something of melee range
local strikeFree = false -- and whether no hit has been taken for that strike's yet
local pendingAt, pendingAimed = {}, {} -- for an undecided hit, by its number: when it came, and if on the target
local pendingCast = {} -- and whether a cast was waiting for a hit then
local lastWeapon, lastWeaponUnit = LONG_AGO, nil -- the last weapon hit that was the player's
local petLines = false -- a line has paid for a hit of the pet's, so its swings write lines here
local unansweredSpell -- the spell of the cast that `unanswered` is the time of
local settled = {} -- spell ID -> true once a school the player is known to deal answered its cast
local channeling = false
local lines, firstLine, lastLine = {}, 1, 0 -- when each waiting combat log line arrived, oldest at firstLine
local healAt, healsDue = LONG_AGO, 0 -- heals of this frame whose lines are still to come, and the frame's time
local ticking = {} -- whether that hit was of a school the player's damage over time is known to have
local ticked = {} -- school -> how many hits of it were paid for by the line that followed them
local undecidedSchool
local after = {} -- for each line, how many hits had been asked about when it came
local spareFor, spareAt, spareTill = nil, LONG_AGO, LONG_AGO -- a hit that took a swing's line, whose own may follow
local follows = {} -- for a line that came right after an undecided hit, with nothing between: that hit's number
local undecided, undecidedAt, asked = nil, LONG_AGO, 0 -- the last hit, if it is undecided; and how many were asked
local spare = {} -- for a line left behind by a hit that took a swing's line: until when it stands in for that one
local linesWork = false -- a line has arrived, so the game sends them to addons
local linesOn = false -- the game is sending lines and the Combat Log filter is My actions, as last checked
local keeper -- the ticker that keeps the lines coming
local schools = {} -- school mask -> { proofs, seen, last, proved }; hits in the same frame count once

local function Clear()
    head, tail, channeling = 1, 0, false
    firstLine, lastLine = 1, 0
    lastSwing, lastBlow, unanswered, lastShot = LONG_AGO, LONG_AGO, LONG_AGO, LONG_AGO
    strike, lastWeapon, lastWeaponUnit = LONG_AGO, LONG_AGO, nil
    for i = 1, SWINGS do
        swings[i] = LONG_AGO
    end
end

local function Swung(now)
    swingAt = swingAt % SWINGS + 1
    swings[swingAt] = now
end

-- Whether a line that arrived at `when` came in the frame of a swing, or up to `after` seconds behind one.
local function WithSwing(when, after)
    for i = 1, SWINGS do
        local gap = when - swings[i]
        if gap >= -SAME_FRAME and gap <= after then
            return true
        end
    end
    return false
end

local function Same(unit, other)
    local same = UnitIsUnit(unit, other)
    return not issecretvalue(same) and same
end

-- Drops the credits whose time is up. Casts come without hits too (crafting, mounting up), so this also runs
-- when a credit is added, or the queue would grow until the next fight.
local function Expire(now)
    while head <= tail and expires[head] < now do
        if casts[head] and made[head] > unanswered then
            unanswered, unansweredSpell = made[head], casts[head] -- nothing landed in time; a tick may follow
        end
        head = head + 1
    end
    if head > tail then
        head, tail = 1, 0
    elseif head > CROWDED then
        local count = 0
        for i = head, tail do
            count = count + 1
            made[count], expires[count], casts[count], isMissile[count] = made[i], expires[i], casts[i], isMissile[i]
        end
        head, tail = 1, count
    end
end

local function Push(wait, spellID, missile)
    local now = GetTime()
    Expire(now)
    tail = tail + 1
    made[tail], expires[tail], casts[tail], isMissile[tail] = now, now + wait, spellID, missile
end

-- Takes the oldest waiting credit; `only` narrows it to "cast" or "swing". A swing that only just started isn't
-- waiting yet: its hit can't have landed. Returns when the credit was made and whether it was a missile's, or nil.
local function Take(now, only)
    Expire(now)
    local at = head
    while at <= tail and (expires[at] < now or only == "swing" and casts[at]
        or not casts[at] and (only == "cast" or now - made[at] < class.from)) do
        at = at + 1
    end
    if at > tail then
        return nil
    end
    local when, missile = made[at], isMissile[at]
    for i = at, tail - 1 do -- close the gap; the queue is a handful of entries at most
        made[i], expires[i], casts[i], isMissile[i] = made[i + 1], expires[i + 1], casts[i + 1], isMissile[i + 1]
    end
    tail = tail - 1
    return when, missile
end

-- Drops the lines that have waited longer than any hit would take. Lines come without hits too (a healer's
-- heals on others, buffs, mana gained), so this also runs when a line arrives, or the list would grow for as long
-- as nothing is hit.
local function ExpireLines(now)
    while firstLine <= lastLine and now - lines[firstLine] > class.wait do
        firstLine = firstLine + 1
    end
    if firstLine > lastLine then
        firstLine, lastLine = 1, 0
    elseif firstLine > CROWDED then
        local count = 0
        for i = firstLine, lastLine do
            count = count + 1
            lines[count], spare[count], after[count] = lines[i], spare[i], after[i]
            follows[count], ticking[count] = follows[i], ticking[i]
        end
        firstLine, lastLine = 1, count
    end
end

-- Takes the oldest combat log line whose age is between `youngest` and `oldest`. With `kind` "swing", only a
-- line that came with a swing, or one that stands in for such a line, whatever its age; with "other", only a
-- line that came with no swing; with a number as `test`, only the line that followed the hit of that number.
-- Returns when it arrived and until when a swing's line
-- would have waited, or nil.
local casting = false -- the hit being decided has a cast of the player's or the pet's waiting for it

local function TakeLine(now, youngest, oldest, kind, test)
    ExpireLines(now)
    if firstLine > lastLine then
        return nil
    end
    local behind = kind == "swing" and class.procs and PROC_GAP or SAME_FRAME
    for i = firstLine, lastLine do
        local age, fits = now - lines[i], false
        if follows[i] and follows[i] ~= test and ticking[i] and not (casting and age <= SAME_FRAME) then
            fits = false -- it waits for the hit it followed, unless this hit has a cast to show for it
        elseif type(test) == "number" then
            fits = follows[i] == test and not WithSwing(lines[i], SAME_FRAME)
        elseif kind == "swing" and spare[i] then
            fits = now <= spare[i]
        elseif age >= youngest and age <= oldest then
            fits = not kind or WithSwing(lines[i], behind) == (kind == "swing")
        end
        if fits then
            if ns.log then
                ns.log("  line", ("age=%.3f"):format(age), kind or type(test) == "number" and "followed" or "any")
            end
            local when, till = lines[i], spare[i] or lines[i] + class.wait
            for j = i, lastLine - 1 do -- close the gap; a handful of lines wait at most
                lines[j], spare[j], after[j] = lines[j + 1], spare[j + 1], after[j + 1]
                follows[j], ticking[j] = follows[j + 1], ticking[j + 1]
            end
            lastLine = lastLine - 1
            return when, till
        end
    end
    return nil
end

-- Takes the line that came just before this hit: in this frame, with no other hit between the two. That is
-- how a direct hit and its line come (3172 of 3181 in NameplateSCT Reforged's recordings; a tick's line comes
-- just after it instead). The newest such line, so one that waits for a later hit stays. Not a line that itself
-- came right after a hit: that may be the earlier hit's, and the end of the frame tells. With `noSwing`, not a
-- line of a swing's frame: a swing's hit can't land that soon.
local function TakeNext(now, noSwing)
    for i = lastLine, firstLine, -1 do
        if lines[i] ~= now or after[i] ~= asked - 1 then
            return nil
        end
        if not follows[i] and not (noSwing and WithSwing(now, SAME_FRAME)) then
            if ns.log then
                ns.log("  line", "age=0.000", "next")
            end
            for j = i, lastLine - 1 do
                lines[j], spare[j], after[j] = lines[j + 1], spare[j + 1], after[j + 1]
                follows[j], ticking[j] = follows[j + 1], ticking[j + 1]
            end
            lastLine = lastLine - 1
            return now
        end
    end
    return nil
end

-- A hit just took a swing's line. If a line of this very frame is waiting too, the hit may have been that line's
-- (a bleed's tick, a spell that missed) and the swing's own hit still to come: the line stands in until `till`.
-- If the hit was the swing's after all, the line's own hit takes it in this frame like any other.
local function LeaveSpare(now, till)
    for i = lastLine, firstLine, -1 do
        if now - lines[i] > SAME_FRAME then
            return
        elseif not spare[i] then
            spare[i] = till
            return
        end
    end
end

-- The oldest cast of a spell that flies and hasn't landed: when it was made, or nil. `use` takes it off the list.
local function Flying(now, use)
    for i = head, tail do
        if casts[i] and isMissile[i] and expires[i] >= now then
            if use then
                expires[i] = LONG_AGO
            end
            return made[i]
        end
    end
    return nil
end

-- Takes the line of the pet's swing for a weapon hit on its target.
local function TakePetLine(now)
    local when = TakeLine(now, PET_HIT, PET_WAIT, "other")
    petLines = petLines or when ~= nil
    return when
end

-- Drops the swing that started in the same frame as a line a weapon hit just took: they are one credit.
local function DropSwing(when)
    for i = head, tail do
        if not casts[i] and made[i] - when <= SAME_FRAME and when - made[i] <= SAME_FRAME then
            expires[i] = LONG_AGO
            return
        end
    end
end

-- A heal of the player's may just have landed: on them, their pet or someone in their group. With My actions its
-- line is in the log too, and no hit will come for it.
function ns.MineHealed()
    local now = GetTime()
    if lastLine >= firstLine and now - lines[lastLine] <= SAME_FRAME and not follows[lastLine] then
        lastLine = lastLine - 1
    elseif healAt == now then
        healsDue = healsDue + 1 -- like a tick's, its line can come after it in the frame
    else
        healAt, healsDue = now, 1
    end
end

-- Whether the Combat Log tab shows the player's own actions and nothing else, so that a line means "mine".
local function FilterIsMine()
    local filter = Blizzard_CombatLog_CurrentSettings
    return type(filter) == "table" and QUICKBUTTON_NAME_MY_ACTIONS ~= nil
        and filter.name == QUICKBUTTON_NAME_MY_ACTIONS
end

local function KeepLines()
    local log = C_CombatLog
    local on = log and log.AreFilteredEventsEnabled and log.AreFilteredEventsEnabled()
    if on ~= nil and not issecretvalue(on) and not on and log.SetFilteredEventsEnabled then
        on = pcall(log.SetFilteredEventsEnabled, true)
    end
    linesOn = on ~= nil and (issecretvalue(on) or on) and FilterIsMine()
end

-- Whether a hit or miss on `unit` has a combat log line, or a swing or cast with no line, to pay for it.
local function ByLines(unit, hit, known, school, now)
    local shooting = now - lastShot <= SHOOTING
    if hit and known and school ~= PHYSICAL then
        local cast = Flying(now)
        -- Its line comes just before it. Failing that, a line of an earlier frame, which may be waiting for
        -- another hit: with a pet out it is likely its swing's, which lands up to a second later, and in a group
        -- other players' spells would use those up. So then only one that a shot at this enemy or a cast explains.
        local reach = LINE_FRESH
        if shooting and Same(unit, "target") then
            reach = SHOT_FRESH -- a wand's shot has a school
        elseif UnitExists("pet") then
            reach = 0
        end
        if TakeNext(now) or reach > 0 and TakeLine(now, EARLIER, reach) then
            if cast and now - cast <= SAME_FRAME then
                Flying(now, true) -- it landed at once, so nothing is on its way
            end
            return true
        end
        -- A spell on its way can have written its line earlier, though not before it was cast.
        if cast and Same(unit, "target") -- it flies at the target
            and TakeLine(now, EARLIER, math.min(FLIGHT_FRESH, now - cast + SAME_FRAME)) then
            Flying(now, true)
            return true
        end
        return false
    end
    -- A weapon hit, a miss, or a hit the game won't describe: its line may be a swing's, which came earlier.
    -- A swing's line comes in the frame the swing starts, and its hit 0.3 s later at the soonest. Other
    -- lines have no hit of their own (a heal on someone else, mana gained) and are left alone, or anyone's
    -- weapon hit could take them. A strike's hit comes right after its line.
    local pets = UnitExists("pet") and Same(unit, "pettarget")
    local aimed = Same(unit, "target") -- a swing goes at the target, and so does nearly every cast
    if not hit and casting and aimed and Take(now, "cast") then
        return true -- a miss has no line; with a cast waiting it is that spell's, and a swing's line stays
    end
    local when, till
    local any = not class.caster or pets or hit and not known -- a line that isn't a swing's can be this hit's
    any = any and hit -- a miss writes no line under My actions, so it takes none; a swing or cast vouches for it
    if any then
        when = TakeNext(now, now - strike > SAME_FRAME) -- a strike's, a shot's, a shield spike's
    end
    if not when and hit and pets and not Same(unit, "target") then -- the pet fights this one alone; its line first
        when = TakePetLine(now)
    end
    if not when and hit then
        when, till = TakeLine(now, class.from, class.wait, "swing")
        if when then
            LeaveSpare(now, till)
            spareFor, spareAt, spareTill = asked, now, till
        end
    end
    if not when and any then
        when = shooting and TakeLine(now, EARLIER, SHOT_FRESH) -- a shot's line isn't a swing's
            or hit and not known and TakeLine(now, EARLIER, LINE_FRESH) -- it may be a spell's hit
    end
    local struck = strikeFree and aimed and now - strike <= SAME_FRAME
    if when then
        DropSwing(when)
        strikeFree = strikeFree and not struck
    elseif struck then
        strikeFree = false -- a strike lands in the frame it is cast, and doesn't always get a line
    elseif not (aimed and Take(now, "swing")) -- a swing doesn't always get a line,
        and (hit or not (aimed and Take(now, "cast"))) then -- and a miss never does: a spell's takes its cast
        if now - strike <= SAME_FRAME and now - lastWeapon <= SAME_FRAME and unit == lastWeaponUnit then
            strike = LONG_AGO -- the second report of a strike that replaced a swing; the first took its line
            DropSwing(now) -- and the swing it replaced has no hit of its own
            return true
        end
        if not pets then
            return false
        end
        -- The pet's swing has no event, only its line. Until one has paid for a hit, the lines may not
        -- include the pet's, and every weapon hit on its target is shown.
        if not (hit and TakePetLine(now)) and petLines then
            return false
        end
    end
    lastWeapon, lastWeaponUnit = now, unit
    return true
end

-- Whether a hit or miss on `unit` looks like the player's: true, false, or nil when only the end of the frame
-- can tell. `hit` is false for a miss; the school can be a secret.
function ns.IsMine(unit, hit, school)
    local now = GetTime()
    local known = school and not issecretvalue(school)
    if linesWork and linesOn then
        asked, undecided = asked + 1, nil
        casting = false
        for i = head, tail do
            if casts[i] and expires[i] >= now then
                casting = true
                break
            end
        end
        if ByLines(unit, hit, known, school, now) then
            return true
        end
        -- A tick's line comes after its hit, in the same frame. So a hit with no line is undecided until the
        -- frame is over, and BlizzSCT.lua asks MineLate then. The line that comes next, with no hit between,
        -- is its. A miss has no line to wait for.
        if hit then
            undecided, undecidedAt, undecidedSchool = asked, now, known and school or 0
            pendingAt[asked], pendingCast[asked] = now, casting
            pendingAimed[asked] = (not known or school == PHYSICAL) and Same(unit, "target")
            return nil, asked
        end
        return false
    end
    if now - lastBlow <= SAME_FRAME then
        return true
    end
    if hit and not known then
        return true -- the game won't say what it was, so show it
    end
    if not hit or school == PHYSICAL then -- a miss doesn't say of what; it takes whatever waits, like a swing's hit
        if Take(now) then
            lastBlow = now
            return true
        end
        if UnitExists("pet") then -- the pet's melee has no event of its own
            local same = UnitIsUnit(unit, "pettarget")
            return not issecretvalue(same) and same
        end
        return false
    end

    local counts = schools[school]
    if not counts then
        counts = { proofs = 0, seen = 0, last = LONG_AGO, proved = LONG_AGO }
        schools[school] = counts
    end
    local counted = now - counts.last > SAME_FRAME
    if counted then
        if counts.seen >= REMEMBER then
            counts.proofs, counts.seen = counts.proofs / 2, counts.seen / 2
        end
        counts.seen, counts.last = counts.seen + 1, now
    end

    local mine, proof = false, false
    local when, missile = Take(now, "cast")
    if when then
        mine, proof = true, missile or now - when <= SAME_FRAME
    elseif channeling then
        mine, proof = true, true
    elseif now - lastSwing <= WITH_SWING then
        mine, proof = true, true
    end
    local proven = counts.proofs >= PROOFS and counts.proofs >= SHARE * counts.seen
    if not mine and now - unanswered <= ADOPT_WAIT then
        if proven then
            unanswered, settled[unansweredSpell] = LONG_AGO, true -- this is what that cast does
            return true
        elseif not settled[unansweredSpell] then
            unanswered, mine = LONG_AGO, true -- the first tick of something; too easy to get wrong to be proof
        end
    end
    if proof and now - counts.proved > SAME_FRAME then
        counts.proofs, counts.proved = counts.proofs + 1, now
    end
    if mine then
        lastBlow = now
        return true
    end
    return proven
end

-- For a hit that IsMine left undecided, once its frame is over: whether its line came right after it. `number`
-- is what IsMine returned with nil. In the recordings of NameplateSCT Reforged 6169 of 7181 ticks of a warlock's
-- came before their line, 6166 of them with nothing in between, and 1943 of 2012 direct hits after theirs. A
-- swing's line is left for the swing's hit, and a caster has no tick that is physical. A direct hit that comes
-- next in the frame can still take the line first, as before, until the player is known to tick in that school.
function ns.MineLate(number, school)
    if class.caster and school and not issecretvalue(school) and school == PHYSICAL then
        return false
    end
    casting = false
    local at, aimed, cast = pendingAt[number], pendingAimed[number], pendingCast[number]
    pendingAt[number], pendingAimed[number], pendingCast[number] = nil, nil, nil
    if at and aimed and strikeFree and strike == at then
        strikeFree = false -- the strike's cast was reported after its hit, in the same frame
        return true
    end
    if not TakeLine(GetTime(), 0, class.wait, nil, number) then
        -- No line followed it. The line just before it followed another hit and may be that one's, a tick's.
        -- This hit has it if it has a cast to show, or if the player isn't known to tick in that school.
        for i = lastLine, firstLine, -1 do
            if lines[i] == at and after[i] == number - 1 and follows[i] and (cast or not ticking[i]) then
                for j = i, lastLine - 1 do
                    lines[j], spare[j], after[j] = lines[j + 1], spare[j + 1], after[j + 1]
                    follows[j], ticking[j] = follows[j + 1], ticking[j + 1]
                end
                lastLine = lastLine - 1
                return true
            end
        end
        return false
    end
    school = school and not issecretvalue(school) and school or 0
    ticked[school] = (ticked[school] or 0) + 1
    return true
end

-- A damage shield (Retribution Aura, Thorns) can answer a blow without a combat log line. The game reports the
-- shield's hit when the enemy starts its swing, and the blow on the player when it lands: 0.2 to 0.9 s later in a
-- paladin's recordings, steady for one enemy, and for a blocked blow as for one that wounds. So BlizzSCT.lua holds
-- a hit that no line claimed, and the blow that follows shows it. A school has to prove itself first. Alone that
-- takes three blows; in a group other players' spells land before a blow by chance, so it takes four in five.
local SHIELD_FROM, SHIELD_WAIT = 0.15, 1
local SHIELD_BLOWS, SHIELD_SHARE, SHIELD_SHARE_GROUP, SHIELD_KEEP = 3, 0.4, 0.8, 10
local shields = {}

-- Whether a hit that no line claimed is worth holding for the blow that may follow it.
function ns.MineHold(unit, school)
    if not school or issecretvalue(school) or school == PHYSICAL then
        return false -- other players' weapon hits are too many to tell apart from a spiked shield's
    end
    local other = unit .. "target"
    local me = UnitIsUnit(other, "player")
    local hold = issecretvalue(me) or me or not UnitExists(other) -- an enemy that swings at someone else isn't it
    if ns.log then
        ns.log("  held", unit, "school=" .. school,
            "onme=" .. (issecretvalue(me) and "<secret>" or tostring(me)), "target=" .. tostring(UnitExists(other)))
    end
    return hold and true or false
end

-- A weapon's blow landed on the player, wounding or blocked. `held` are BlizzSCT.lua's held hits, the oldest
-- first, each with `at` and `school`. One hit of each proven school is marked `mine`; returns whether any was.
function ns.MineStruck(held, count)
    local now, any = GetTime(), false
    local share = IsInGroup and IsInGroup() and SHIELD_SHARE_GROUP or SHIELD_SHARE
    for _, tally in pairs(shields) do
        tally.found = false
    end
    for i = 1, count do
        local hit = held[i]
        local age = now - hit.at
        if not hit.mine and age >= SHIELD_FROM and age <= SHIELD_WAIT then
            local tally = shields[hit.school]
            if not tally then
                tally = { blows = 0, hits = 0 }
                shields[hit.school] = tally
            end
            if not tally.found then
                tally.found = hit
            end
        end
    end
    for _, tally in pairs(shields) do
        if tally.blows >= SHIELD_KEEP then
            tally.blows, tally.hits = tally.blows / 2, tally.hits / 2
        end
        tally.blows = tally.blows + 1
        local hit = tally.found
        if hit then
            tally.hits, tally.found = tally.hits + 1, false
            if tally.hits >= SHIELD_BLOWS and tally.hits >= share * tally.blows then
                hit.mine, any = true, true
            end
        end
    end
    return any
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, arg1, arg2, spellID, arg4, order)
    if event == "COMBAT_LOG_MESSAGE" then
        -- (text, r, g, b, order): lines refilled after a filter change come as Oldest and belong to no new hit.
        local oldest = Enum.CombatLogMessageOrder and Enum.CombatLogMessageOrder.Oldest
        if oldest == nil or issecretvalue(order) or order ~= oldest then
            linesWork = true
            -- The player's lines are grey. The game highlights their killing blow in white, and no hit comes
            -- for that line (arg2, spellID and arg4 are the colour here).
            local white = not issecretvalue(arg2) and not issecretvalue(spellID) and not issecretvalue(arg4)
                and arg2 == 1 and spellID == 1 and arg4 == 1
            if healsDue > 0 and healAt == GetTime() then
                healsDue = healsDue - 1 -- the line of a heal that was reported just before it
            elseif not white then
                ExpireLines(GetTime())
                lastLine = lastLine + 1
                lines[lastLine], spare[lastLine], after[lastLine] = GetTime(), false, asked
                follows[lastLine], ticking[lastLine] = false, false
                if spareFor == asked and spareAt == lines[lastLine] then
                    spare[lastLine], spareFor = spareTill, nil -- a bleed's tick took a swing's line; this is its own
                end
                if undecided and undecidedAt == lines[lastLine] then
                    follows[lastLine] = undecided -- a tick's line comes right after it
                    ticking[lastLine] = (ticked[undecidedSchool] or 0) >= TICKS_KNOWN
                end
                undecided = nil
            end
        end
    elseif event == "PLAYER_SWING" then
        if arg2 ~= RANGED_SWING then -- a shot is also a cast (Auto Shot, a wand's Shoot), and that is its credit
            lastSwing = GetTime()
            Swung(lastSwing)
            Push(class.wait, false, false)
        else
            lastShot = GetTime()
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        channeling = true
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        channeling = false
    elseif not issecretvalue(spellID) then
        local spell = ns.SpellSource(spellID)
        if spell then
            Push(spell[3] and spell[2] or STRIKE_WAIT, spellID, spell[3])
            if C_Spell.IsAutoRepeatSpell(spellID) then
                lastShot = GetTime() -- a wand's Shoot, should it come with no ranged swing
            elseif not spell[3] and arg1 == "player" then
                strike, strikeFree = GetTime(), true
                if class.procs then
                    Swung(strike) -- a strike sets off extra attacks as a swing does
                end
            end
        end
    end
end)

-- Called after any setting changes: listens only while Show damage on is set to the player's own hits.
function ns.ApplyMine(wanted)
    local _, token = UnitClass("player")
    class = token and CLASSES[token] or ONE_WEAPON
    Clear()
    if wanted then
        for _, event in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START",
            "UNIT_SPELLCAST_CHANNEL_STOP" }) do
            frame:RegisterUnitEvent(event, "player", "pet")
        end
        frame:RegisterEvent("PLAYER_SWING")
        pcall(frame.RegisterEvent, frame, "COMBAT_LOG_MESSAGE") -- an unknown event is an error on some clients
        KeepLines()
        keeper = keeper or C_Timer.NewTicker(KEEP_LINES, KeepLines)
    else
        frame:UnregisterAllEvents()
        if keeper then
            keeper:Cancel()
            keeper = nil
        end
    end
end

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
local SWING_HIT, SWING_WAIT = 0.3, 1.2 -- a swing's own hit lands 0.4 to 0.55 s after it, at times just under a second
local STRIKE_WAIT = 0.3 -- how long a melee-range cast waits for its hit, which lands in the same frame
local ADOPT_WAIT = 3.5 -- how long a cast that nothing answered waits for a first tick
local PROOFS, SHARE = 3, 0.25 -- a school is the player's with this many proven hits, and this share of all its hits
local REMEMBER = 60 -- hits of a school after which its counts are halved, so an old fluke fades
local PHYSICAL = 1 -- the school mask of a weapon swing
local RANGED_SWING = Enum.PlayerSwingType and Enum.PlayerSwingType.Ranged or 2
local LINE_FRESH = 0.15 -- a spell's combat log line comes this long before its hit at most
local LINE_WAIT = 1.2 -- how long a swing's line waits for its hit
local SHOT_FRESH = 0.35 -- a shot's line can come this long before its hit (other addons' notes; untested here)
local SHOOTING = 3 -- seconds after a ranged swing that the player still counts as shooting
local KEEP_LINES = 2 -- seconds between checks that the game still sends lines
local LONG_AGO = -1000

local made, expires, casts, isMissile = {}, {}, {}, {} -- the waiting credits, oldest at head; casts holds the
local head, tail = 1, 0 -- spell ID of a cast and false for a swing
local lastSwing, lastBlow, unanswered = LONG_AGO, LONG_AGO, LONG_AGO -- when each last happened
local swingBefore = LONG_AGO -- when the swing before the last started (the other hand's, with two weapons)
local lastShot = LONG_AGO -- when the last ranged swing started (Auto Shot, a wand)
local unansweredSpell -- the spell of the cast that `unanswered` is the time of
local settled = {} -- spell ID -> true once a school the player is known to deal answered its cast
local channeling = false
local lines, firstLine, lastLine = {}, 1, 0 -- when each waiting combat log line arrived, oldest at firstLine
local linesWork = false -- a line has arrived, so the game sends them to addons
local linesOn = false -- the game is sending lines and the Combat Log filter is My actions, as last checked
local keeper -- the ticker that keeps the lines coming
local schools = {} -- school mask -> { proofs, seen, last, proved }; hits in the same frame count once

local function Clear()
    head, tail, channeling = 1, 0, false
    firstLine, lastLine = 1, 0
    lastSwing, lastBlow, unanswered, swingBefore, lastShot = LONG_AGO, LONG_AGO, LONG_AGO, LONG_AGO, LONG_AGO
end

local function Push(wait, spellID, missile)
    tail = tail + 1
    made[tail], expires[tail], casts[tail], isMissile[tail] = GetTime(), GetTime() + wait, spellID, missile
end

-- Takes the oldest waiting credit; `only` narrows it to "cast" or "swing". A swing that only just started isn't
-- waiting yet: its hit can't have landed. Returns when the credit was made and whether it was a missile's, or nil.
local function Take(now, only)
    while head <= tail and expires[head] < now do
        if casts[head] and made[head] > unanswered then
            unanswered, unansweredSpell = made[head], casts[head] -- nothing landed in time; a tick may follow
        end
        head = head + 1
    end
    local at = head
    while at <= tail and (expires[at] < now or only == "swing" and casts[at]
        or not casts[at] and (only == "cast" or now - made[at] < SWING_HIT)) do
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
    if head > tail then
        head, tail = 1, 0
    end
    return when, missile
end

-- Takes the oldest combat log line whose age is between `youngest` and `oldest`; with `ofSwing`, only a line
-- that arrived in the frame a swing started. Returns when it arrived, or nil.
local function TakeLine(now, youngest, oldest, ofSwing)
    while firstLine <= lastLine and now - lines[firstLine] > LINE_WAIT do
        firstLine = firstLine + 1
    end
    if firstLine > lastLine then
        firstLine, lastLine = 1, 0 -- start over, or the list would grow for as long as the session lasts
        return nil
    end
    for i = firstLine, lastLine do
        local age, gap, earlier = now - lines[i], lines[i] - lastSwing, lines[i] - swingBefore
        if age >= youngest and age <= oldest and (not ofSwing or gap >= -SAME_FRAME and gap <= SAME_FRAME
            or earlier >= -SAME_FRAME and earlier <= SAME_FRAME) then
            local when = lines[i]
            for j = i, lastLine - 1 do -- close the gap; a handful of lines wait at most
                lines[j] = lines[j + 1]
            end
            lastLine = lastLine - 1
            return when
        end
    end
    return nil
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

-- A heal on the player just landed. With My actions its line is in the log too, and no hit will come for it.
function ns.MineHealed()
    if lastLine >= firstLine and GetTime() - lines[lastLine] <= SAME_FRAME then
        lastLine = lastLine - 1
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

-- Whether a hit or miss on `unit` looks like the player's. `hit` is false for a miss; the school can be a secret.
function ns.IsMine(unit, hit, school)
    local now = GetTime()
    local known = school and not issecretvalue(school)
    if linesWork and linesOn then
        if hit and known and school ~= PHYSICAL then
            return TakeLine(now, 0, LINE_FRESH) ~= nil
        end
        -- A weapon hit, a miss, or a hit the game won't describe: its line may be a swing's, which came earlier.
        -- A swing's line comes in the frame the swing starts, and its hit 0.3 s later at the soonest. Other
        -- lines have no hit of their own (a heal on someone else, mana gained, a kill) and are left alone, or
        -- anyone's weapon hit could take them. A strike's hit comes in the frame of its line.
        local when = TakeLine(now, SWING_HIT, LINE_WAIT, true) or TakeLine(now, 0, SAME_FRAME)
            or now - lastShot <= SHOOTING and TakeLine(now, 0, SHOT_FRESH) -- a shot's line isn't a swing's
            or hit and not known and TakeLine(now, 0, LINE_FRESH) -- it may be a spell's hit
        if when then
            DropSwing(when)
            return true
        end
        if Take(now, "swing") then -- a swing doesn't always get a line
            return true
        end
        if UnitExists("pet") then
            local same = UnitIsUnit(unit, "pettarget")
            return not issecretvalue(same) and same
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

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, _, arg2, spellID, _, order)
    if event == "COMBAT_LOG_MESSAGE" then
        -- (text, r, g, b, order): lines refilled after a filter change come as Oldest and belong to no new hit.
        local oldest = Enum.CombatLogMessageOrder and Enum.CombatLogMessageOrder.Oldest
        if oldest == nil or issecretvalue(order) or order ~= oldest then
            linesWork = true
            lastLine = lastLine + 1
            lines[lastLine] = GetTime()
        end
    elseif event == "PLAYER_SWING" then
        if arg2 ~= RANGED_SWING then -- a shot is also a cast (Auto Shot, a wand's Shoot), and that is its credit
            swingBefore, lastSwing = lastSwing, GetTime()
            Push(SWING_WAIT, false, false)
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
        end
    end
end)

-- Called after any setting changes: listens only while Show damage on is set to the player's own hits.
function ns.ApplyMine(wanted)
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

-- BlizzSCT for WoW Forever: floating damage numbers on enemy nameplates.
--
-- Forever closes the combat log to addons, so the numbers come from UNIT_COMBAT, which says what happened to a
-- unit: (unit, action, flag, amount, school). It doesn't say who did it or with which spell. So "my damage only"
-- is approximated by which enemies you are fighting (the Show damage on setting) or guessed from what the player
-- just did (Mine.lua), and the spell icon is matched by timing in Icons.lua. Forever can also hand any of these
-- values out as a secret, which addon code may display but not compare or calculate with; every value is checked
-- with issecretvalue before it's looked at.
local addonName, ns = ...

local issecretvalue = issecretvalue
local UnitIsUnit, UnitThreatSituation, UnitExists = UnitIsUnit, UnitThreatSituation, UnitExists
local GetTime = GetTime

ns.look = 0 -- counts changes to the font settings; Display.lua sets a number's font again when it differs

local db -- ns.db, once the saved variables are loaded
local baseR, baseG, baseB = 1, 1, 0 -- the Color setting
local sources = false -- Icons.lua is matching casts and swings to hits, for the icons or for white auto attacks
local plates = {} -- nameplate unit token -> the frame to anchor numbers to, for attackable units only

local PHYSICAL = 1
local SCHOOL_COLORS = { -- by school mask; physical (1) and mixed schools use the Color setting
    [2] = { 1, 0.9, 0.5 }, -- Holy
    [4] = { 1, 0.5, 0 }, -- Fire
    [8] = { 0.3, 1, 0.3 }, -- Nature
    [16] = { 0.5, 1, 1 }, -- Frost
    [32] = { 0.5, 0.5, 1 }, -- Shadow
    [64] = { 1, 0.5, 1 }, -- Arcane
}

-- UNIT_COMBAT actions that aren't a hit, shown as the game's own words for them, in the game's language.
local MISSES = {}
for _, action in ipairs({ "MISS", "DODGE", "PARRY", "BLOCK", "RESIST", "IMMUNE", "ABSORB", "DEFLECT", "EVADE",
    "REFLECT" }) do
    MISSES[action] = _G[action] or action
end

local function Is(unit, other)
    local same = UnitIsUnit(unit, other)
    return not issecretvalue(same) and same
end

-- Whether `unit` is an enemy the player is fighting: the nearest thing to "my damage" that Forever offers.
local function Fighting(unit)
    if Is(unit, "target") or (UnitExists("pet") and Is(unit, "pettarget")) then
        return true -- also covers training dummies, which have no threat list
    end
    local threat = UnitThreatSituation("player", unit)
    return issecretvalue(threat) or threat ~= nil -- when the game won't say, show the hit
end

-- Whether `unit` is one whose heals Mine.lua is told of: the player, their pet and their group, each by one name
-- only, since a raid member is also "player" or a party member.
local function InGroup(unit)
    if unit == "player" or unit == "pet" then
        return true
    elseif IsInRaid() then
        return unit:find("^raid%d+$") ~= nil and not Is(unit, "player")
    end
    return unit:find("^party%d$") ~= nil
end

local Draw

-- Hits that Only my hits can't decide yet: a tick's combat log line comes after the hit, in the same frame. They
-- are settled in the next frame, the last one first, since a tick's line follows it at once.
local waiting, waitingCount, settling = {}, 0, false

-- Hits that no combat log line claimed, kept for a moment: a damage shield's hit has no line and comes before
-- the blow it answers. Mine.lua picks the ones a blow on the player vouches for.
local HELD, HELD_FOR = 16, 1.1
local held, heldCount = {}, 0

local function Hold(from)
    local now = GetTime()
    local kept = 0
    for i = 1, heldCount do -- drop the ones no blow came for, and the oldest when the list is full
        local hit = held[i]
        if now - hit.at <= HELD_FOR and (i > 1 or heldCount < HELD) then
            kept = kept + 1
            held[i], held[kept] = held[kept], hit
        end
    end
    heldCount = kept + 1
    local hit = held[heldCount]
    if not hit then
        hit = {}
        held[heldCount] = hit
    end
    hit.unit, hit.anchor, hit.flag, hit.amount = from.unit, from.anchor, from.flag, from.amount
    hit.school, hit.at, hit.mine = from.school, now, false
end

-- A weapon's blow landed on the player: draw the held hits that were their damage shield's answer.
local function Struck()
    local any = ns.MineStruck(held, heldCount) -- it counts every blow, also one with no hit before it
    if ns.log then
        ns.log("  struck", "held=" .. heldCount, "shown=" .. tostring(any))
    end
    if not any then
        return
    end
    for i = 1, heldCount do
        local hit = held[i]
        if hit.mine and hit.anchor and plates[hit.unit] == hit.anchor then
            if ns.log then
                ns.log("  shield", hit.unit, ("age=%.3f"):format(GetTime() - hit.at))
            end
            Draw(hit.unit, hit.anchor, true, nil, hit.flag, hit.amount, hit.school)
        end
        if hit.mine then
            hit.anchor, hit.flag, hit.amount = nil, nil, nil
        end
    end
end

local function Settle()
    settling = false
    local count = waitingCount
    waitingCount = 0
    for i = count, 1, -1 do
        local hit = waiting[i]
        hit.mine = ns.MineLate(hit.number, hit.school)
    end
    for i = 1, count do
        local hit = waiting[i]
        if hit.mine and db.scope == "mine" then
            Draw(hit.unit, hit.anchor, true, nil, hit.flag, hit.amount, hit.school)
        elseif db.scope == "mine" and ns.MineHold(hit.unit, hit.school) then
            Hold(hit)
        end
        hit.anchor, hit.flag, hit.amount, hit.school = nil, nil, nil, nil
    end
end

local function Wait(unit, anchor, flag, amount, school, number)
    waitingCount = waitingCount + 1
    local hit = waiting[waitingCount]
    if not hit then
        hit = {}
        waiting[waitingCount] = hit
    end
    hit.unit, hit.anchor, hit.flag, hit.amount, hit.school, hit.number = unit, anchor, flag, amount, school, number
    if not settling then
        settling = true
        C_Timer.After(0, Settle)
    end
end

local function OnUnitCombat(unit, action, flag, amount, school)
    local anchor = plates[unit]
    local scope = db.scope
    if anchor then
        if scope == "target" and not Is(unit, "target") or scope ~= "target" and scope ~= "all"
            and not Fighting(unit) then
            return
        end
    else
        if scope == "mine" and not issecretvalue(action) and action == "HEAL" and InGroup(unit) then
            ns.MineHealed()
        elseif scope == "mine" and unit == "player" and not issecretvalue(action)
            and (action == "WOUND" or action == "BLOCK") and not issecretvalue(school) and school == PHYSICAL then
            Struck()
        end
        if unit ~= "player" or not db.showIncoming then
            return -- target, party1 and the like: the same hit as a nameplate's, or nowhere to draw it
        end
    end

    local hit = issecretvalue(action) or action == "WOUND"
    if not hit and not MISSES[action] then
        return -- a heal, or something else that isn't drawn
    end
    if anchor and scope == "mine" then
        local mine, number = ns.IsMine(unit, hit, school)
        if mine == nil then
            return Wait(unit, anchor, flag, amount, school, number) -- its line may still come in this frame
        elseif not mine then
            return -- someone else's, by the look of it; it takes no icon either, so the player's own keep theirs
        end
    end
    Draw(unit, anchor, hit, action, flag, amount, school)
end

local lastCrit, lastKill = 0, 0

local function CritSound()
    local now = GetTime()
    if db.critSound ~= "off" and now - lastCrit >= 0.08 then -- one sound for crits that land together
        lastCrit = now
        ns.PlaySound(db.critSound)
    end
end

-- Draws a hit or a miss that passed the Show damage on setting.
function Draw(unit, anchor, hit, action, flag, amount, school)
    -- Every hit and miss on an enemy you're fighting takes its source, shown or not, to keep the rest in step.
    local source
    if anchor and sources and (db.scope ~= "all" or Fighting(unit)) then
        source = ns.TakeIcon(unit, school)
        if ns.log then
            ns.log("  icon", unit, source)
        end
    end
    if not hit then
        if db.showMisses then
            ns.Show(anchor, MISSES[action], baseR, baseG, baseB)
        end
        return
    elseif not issecretvalue(amount) and (not amount or amount <= 0) then
        return
    end

    local r, g, b = baseR, baseG, baseB
    if db.schoolColors and not issecretvalue(school) then
        local color = SCHOOL_COLORS[school]
        if color then
            r, g, b = color[1], color[2], color[3]
        elseif school == PHYSICAL and source == false then
            r, g, b = 1, 1, 1 -- an auto attack, white as in the game's own combat text
        end
    end
    local crit = not issecretvalue(flag) and flag == "CRITICAL"
    ns.ShowNumber(anchor, amount, r, g, b, crit, db.icons and source or nil)
    if crit and anchor then
        CritSound()
    end
end

local function OnPartyKill() -- fires for kills by you and your group; who it was isn't looked at
    local now = GetTime()
    if now - lastKill >= 0.1 then -- one sound for a pack dying at once
        lastKill = now
        ns.PlaySound(db.killSound)
    end
end

local frame = CreateFrame("Frame")
local handlers = {
    UNIT_COMBAT = OnUnitCombat,
    PARTY_KILL = OnPartyKill,
    NAME_PLATE_UNIT_ADDED = function(unit)
        local plate = UnitCanAttack("player", unit) and C_NamePlate.GetNamePlateForUnit(unit)
        -- Anchoring to the nameplate itself breaks Blizzard's layout on Forever; its UnitFrame is safe.
        plates[unit] = plate and (plate.UnitFrame or plate) or nil
    end,
    NAME_PLATE_UNIT_REMOVED = function(unit)
        plates[unit] = nil -- numbers already flying finish where they are, so a killing blow stays readable
    end,
}
frame:SetScript("OnEvent", function(_, event, ...)
    handlers[event](...)
end)

local function Listen(event, wanted)
    if wanted then
        frame:RegisterEvent(event)
    else
        frame:UnregisterEvent(event)
    end
end

-- Called after any setting changes. Only listens for what the settings need, so a disabled addon costs nothing.
function ns.Apply()
    ns.look = ns.look + 1
    baseR, baseG, baseB = CreateColorFromHexString(db.color):GetRGB()
    sources = db.enabled and (db.icons or db.schoolColors)
    ns.ApplyIcons(sources)
    ns.ApplyMine(db.enabled and db.scope == "mine")
    Listen("UNIT_COMBAT", db.enabled)
    Listen("PARTY_KILL", db.enabled and db.killSound ~= "off")
end

-- The Test button and /bsct test: five seconds of sample numbers with the current settings, on your target's
-- nameplate or mid-screen without one. A second call stops it.
local SAMPLES = { -- { amount, school, critical }, the original's
    { 1234, 1 }, { 8765, 4, true }, { 432, 16 }, { 15000, 32, true }, { 2100, 8 }, { 65432, 2, true }, { 999, 64 },
    { 123456, 4, true }, { 1500000, 32, true },
}
local testing

function ns.Test()
    if testing then
        testing:Cancel()
        testing = nil
        return
    end
    local left = 15
    local function Next()
        left = left - 1
        if left == 0 and testing then
            testing:Cancel()
            testing = nil
        end
        local plate = UnitExists("target") and C_NamePlate.GetNamePlateForUnit("target")
        local sample = SAMPLES[math.random(#SAMPLES)]
        local school, crit = sample[2], sample[3] or false
        local color = db.schoolColors and SCHOOL_COLORS[school]
        local r, g, b = baseR, baseG, baseB
        if color then
            r, g, b = color[1], color[2], color[3]
        end
        local icon = db.icons and school ~= PHYSICAL and C_Spell.GetSpellTexture(133) or nil -- Fireball
        ns.ShowNumber(plate and (plate.UnitFrame or plate) or nil, math.max(50, sample[1] + math.random(-300, 300)),
            r, g, b, crit, icon)
        if crit then
            CritSound()
        end
    end
    testing = C_Timer.NewTicker(5 / 15, Next, 14)
    Next()
end

-- /bsct debug: records what the client delivers for the next 1200 events (hits, casts, swings, and what the
-- addon made of them) into the saved variable BlizzSCTDebug, which is written to disk on /reload or logout and
-- stays there until the next recording.
--
-- It also records COMBAT_LOG_MESSAGE, the lines the game writes to the Combat Log chat tab. Their text is
-- wrapped so addons can't read it, but the tab's filter (My actions, by default) decides which lines exist at
-- all, so a line arriving with a hit may say whose hit it was. Wrapped parts are recorded as <K>.
local function Debug()
    local lines, start = {}, GetTime()
    BlizzSCTDebug = lines
    local function Describe(value)
        return issecretvalue(value) and "<secret>" or tostring(value)
    end
    ns.log = function(event, a, b, c, d, e)
        local line = ("%.3f %s %s %s %s %s %s"):format(GetTime() - start, event, Describe(a), Describe(b),
            Describe(c), Describe(d), Describe(e))
        if event:find("^UNIT_SPELLCAST") and c and not issecretvalue(c) then
            local info = C_Spell.GetSpellInfo(c)
            line = ("%s | %s helpful=%s harmful=%s autoRepeat=%s range=%s"):format(line, info and info.name or "?",
                tostring(C_Spell.IsSpellHelpful(c)), tostring(C_Spell.IsSpellHarmful(c)),
                tostring(C_Spell.IsAutoRepeatSpell(c)), tostring(info and info.maxRange))
        end
        lines[#lines + 1] = line
        if #lines >= 1200 then
            ns.log = nil
            handlers.UNIT_COMBAT = OnUnitCombat
            pcall(frame.UnregisterEvent, frame, "COMBAT_LOG_MESSAGE")
            print("BlizzSCT: debug recording done. /reload to save it.")
        end
    end
    -- The game sends the lines only while "filtered events" are on, and turns them off when the Combat Log tab
    -- is hidden. The recording turns them back on, and says each time it had to.
    local function KeepLines(why)
        local on = C_CombatLog and C_CombatLog.AreFilteredEventsEnabled and C_CombatLog.AreFilteredEventsEnabled()
        if not issecretvalue(on) and on == false then
            ns.log("combatlog", "lines were off " .. why,
                "turned on=" .. tostring(pcall(C_CombatLog.SetFilteredEventsEnabled, true)))
        end
        return on
    end
    handlers.UNIT_COMBAT = function(unit, action, flag, amount, school)
        KeepLines("at a hit")
        if not ns.log then
            return OnUnitCombat(unit, action, flag, amount, school)
        end
        ns.log("UNIT_COMBAT", unit, action, flag, amount, school)
        if ns.log and plates[unit] then
            ns.log("  nameplate", unit, "target=" .. tostring(Is(unit, "target")),
                "fighting=" .. tostring(Fighting(unit)))
        end
        OnUnitCombat(unit, action, flag, amount, school)
    end
    handlers.COMBAT_LOG_MESSAGE = function(text, r, g, b, order)
        if ns.log then
            if not issecretvalue(text) and type(text) == "string" then
                text = ("%d chars: %s"):format(#text, text:gsub("|K.-|k", "<K>"):gsub("%s+", "_"):sub(1, 160))
            end
            ns.log("COMBAT_LOG_MESSAGE", text, r, g, b, order)
        end
    end
    local filter = Blizzard_CombatLog_CurrentSettings
    ns.log("combatlog", "listening=" .. tostring(pcall(frame.RegisterEvent, frame, "COMBAT_LOG_MESSAGE")),
        "restricted=" .. tostring(C_CombatLog and C_CombatLog.IsCombatLogRestricted
            and C_CombatLog.IsCombatLogRestricted()),
        "filter=" .. tostring(type(filter) == "table" and filter.name or filter),
        "tab=" .. tostring(COMBATLOG ~= nil), "lines=" .. Describe(KeepLines("at the start")))
    ns.log("player", select(2, UnitClass("player")), "level=" .. tostring(UnitLevel("player")))
    local settings = {}
    for key, value in pairs(db) do
        settings[#settings + 1] = key .. "=" .. tostring(value)
    end
    table.sort(settings)
    ns.log("settings", table.concat(settings, " "))
    for _, name in ipairs({ "floatingCombatTextCombatDamage", "floatingCombatTextCombatDamage_v2",
        "floatingCombatTextCombatDamageAllAutos", "floatingCombatTextFloatMode", "enableFloatingCombatText",
        "WorldTextScale", "nameplateOverlapV", "uiScale", "useUiScale" }) do
        ns.log("cvar", name, C_CVar.GetCVar(name))
    end
    for _, name in ipairs({ "Plater", "BetterBlizzFrames" }) do
        ns.log("addon", name, C_AddOns and C_AddOns.IsAddOnLoaded(name))
    end
    print("BlizzSCT: recording the next 1200 combat events. Fight something, then /reload to save it.")
end

frame:RegisterEvent("ADDON_LOADED")
handlers.ADDON_LOADED = function(name)
    if name ~= addonName then
        return
    end
    frame:UnregisterEvent("ADDON_LOADED")
    ns.LoadSettings()
    db = ns.db
    ns.Apply()
    frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    frame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    C_Timer.After(3, function()
        if db.enabled and C_CVar.GetCVar("nameplateShowEnemies") == "0" then
            print("BlizzSCT: enemy nameplates are off, and the numbers are drawn on them. Turn them on under "
                .. "/bsct > Game settings.")
        end
    end)

    SLASH_BLIZZSCT1, SLASH_BLIZZSCT2 = "/bsct", "/blizzsct"
    SlashCmdList.BLIZZSCT = function(msg)
        msg = msg:lower():match("^%s*(%S*)") -- one word; anything unknown opens the settings
        if msg == "test" then
            ns.Test()
        elseif msg == "debug" then
            Debug()
        else
            Settings.OpenToCategory(ns.category:GetID())
        end
    end

    ns.RegisterSettings() -- last, so the numbers and /bsct work even if the game's settings panel has changed
end

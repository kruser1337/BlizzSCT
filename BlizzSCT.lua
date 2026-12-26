-- BlizzSCT for WoW Forever: floating damage numbers on enemy nameplates.
--
-- Forever closes the combat log to addons, so the numbers come from UNIT_COMBAT, which says what happened to a
-- unit: (unit, action, flag, amount, school). It doesn't say who did it or with which spell, so there are no
-- spell icons, and "my damage only" is approximated by which enemies you are fighting (the Show damage on
-- setting). Forever can also hand any of these values out as a secret, which addon code may display but not
-- compare or calculate with; every value is checked with issecretvalue before it's looked at.
local addonName, ns = ...

local issecretvalue = issecretvalue
local UnitIsUnit, UnitThreatSituation, UnitExists = UnitIsUnit, UnitThreatSituation, UnitExists
local PlaySound, GetTime = PlaySound, GetTime

ns.look = 0 -- counts changes to the font settings; Display.lua sets a number's font again when it differs

local db -- ns.db, once the saved variables are loaded
local baseR, baseG, baseB = 1, 1, 0 -- the Color setting
local plates = {} -- nameplate unit token -> the frame to anchor numbers to, for attackable units only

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

local function OnUnitCombat(unit, action, flag, amount, school)
    local anchor = plates[unit]
    if anchor then
        if db.scope ~= "all" and not (db.scope == "fighting" and Fighting(unit) or Is(unit, "target")) then
            return
        end
    elseif unit ~= "player" or not db.showIncoming then
        return -- target, party1 and the like: the same hit as a nameplate's, or nowhere to draw it
    end

    if issecretvalue(action) or action == "WOUND" then
        local crit = not issecretvalue(flag) and flag == "CRITICAL"
        if not issecretvalue(amount) then
            if not amount or amount <= 0 or amount < db.minDamage then
                return
            end
        end
        if not anchor then
            ns.Show(nil, amount, 1, 0.2, 0.2, crit)
            return
        end
        local color = db.schoolColors and not issecretvalue(school) and SCHOOL_COLORS[school]
        if color then
            ns.Show(anchor, amount, color[1], color[2], color[3], crit)
        else
            ns.Show(anchor, amount, baseR, baseG, baseB, crit)
        end
        if crit and db.critSound ~= 0 then
            PlaySound(db.critSound, "SFX")
        end
    elseif db.showMisses and MISSES[action] then
        ns.Show(anchor, MISSES[action], 1, 1, 1)
    end
end

local lastKill = 0
local function OnPartyKill() -- fires for kills by you and your group; who it was isn't looked at
    local now = GetTime()
    if now - lastKill > 0.2 then -- one sound for a pack dying at once
        lastKill = now
        PlaySound(db.killSound, "SFX")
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

-- Called after any setting changes. Only listens for what the settings need, so a disabled addon costs nothing.
function ns.Apply()
    ns.look = ns.look + 1
    baseR, baseG, baseB = CreateColorFromHexString(db.color):GetRGB()
    for event, wanted in pairs({ UNIT_COMBAT = db.enabled, PARTY_KILL = db.enabled and db.killSound ~= 0 }) do
        if wanted then
            frame:RegisterEvent(event)
        else
            frame:UnregisterEvent(event)
        end
    end
end

-- /bsct test: a few sample numbers on your target's nameplate, or mid-screen without one.
local function Test()
    local plate = UnitExists("target") and C_NamePlate.GetNamePlateForUnit("target")
    local anchor = plate and (plate.UnitFrame or plate) or nil
    local samples = { { 124 }, { 87, 4 }, { 412, 1, true }, { MISSES.DODGE }, { 63, 16 }, { 655, 32, true } }
    for i, sample in ipairs(samples) do
        C_Timer.After((i - 1) * 0.3, function()
            local color = db.schoolColors and SCHOOL_COLORS[sample[2]]
            if type(sample[1]) == "string" then
                ns.Show(anchor, sample[1], 1, 1, 1)
            elseif color then
                ns.Show(anchor, sample[1], color[1], color[2], color[3], sample[3])
            else
                ns.Show(anchor, sample[1], baseR, baseG, baseB, sample[3])
            end
        end)
    end
end

-- /bsct debug: prints the next 20 UNIT_COMBAT events as the client delivers them, for bug reports.
local function Debug()
    local left = 20
    local function Describe(value)
        return issecretvalue(value) and "<secret>" or tostring(value)
    end
    handlers.UNIT_COMBAT = function(unit, action, flag, amount, school)
        print(("BlizzSCT: %s %s %s %s %s%s"):format(unit, Describe(action), Describe(flag), Describe(amount),
            Describe(school), plates[unit] and " (nameplate)" or ""))
        left = left - 1
        if left == 0 then
            handlers.UNIT_COMBAT = OnUnitCombat
            print("BlizzSCT: debug done.")
        end
        OnUnitCombat(unit, action, flag, amount, school)
    end
    print("BlizzSCT: printing the next 20 combat events. Hit something.")
end

frame:RegisterEvent("ADDON_LOADED")
handlers.ADDON_LOADED = function(name)
    if name ~= addonName then
        return
    end
    frame:UnregisterEvent("ADDON_LOADED")
    ns.LoadSettings()
    db = ns.db
    ns.RegisterSettings()
    ns.Apply()
    frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    frame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")

    SLASH_BLIZZSCT1, SLASH_BLIZZSCT2 = "/bsct", "/blizzsct"
    SlashCmdList.BLIZZSCT = function(msg)
        msg = msg:lower():match("^%s*(%S*)") -- one word; anything unknown opens the settings
        if msg == "test" then
            Test()
        elseif msg == "debug" then
            Debug()
        else
            Settings.OpenToCategory(ns.category:GetID())
        end
    end
end

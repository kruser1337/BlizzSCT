-- The settings, saved per account in BlizzSCTDB, and their page under Esc > Options > AddOns. The page is built
-- with Blizzard's Settings API, so it looks and behaves like the game's own options. /bsct opens it.
local _, ns = ...

-- Every setting: its default first, then what a saved value has to satisfy. Saved variables are a file on disk
-- that anything can edit, so ns.LoadSettings checks each value against this before the addon uses it.
-- `choices` are { value, label, tooltip } in the order the dropdown lists them.
local SCHEMA = {
    enabled = { true },
    scope = { "fighting", choices = {
        { "fighting", "Enemies I'm fighting", "Your target, your pet's target, and every enemy you have threat on." },
        { "mine", "Only my hits (best guess)", "Among the enemies you're fighting, only hits that the game's combat "
            .. "log lists as yours. Needs the Combat Log filter on My actions. Can let a group member's hit "
            .. "through, and can drop one of yours." },
        { "target", "My target only" },
        { "all", "Every enemy nameplate", "Also shows what other players do to enemies you aren't fighting." },
    } },
    showMisses = { true },
    showIncoming = { false },

    font = { "damage", choices = {
        { "damage", "Game damage font" },
        { "friz", "Friz Quadrata" },
        { "arial", "Arial Narrow" },
        { "skurri", "Skurri" },
        { "morpheus", "Morpheus" },
    } },
    fontSize = { 22, min = 10, max = 48, step = 1 },
    outline = { "OUTLINE", choices = {
        { "NONE", "None" },
        { "OUTLINE", "Thin" },
        { "THICKOUTLINE", "Thick" },
    } },
    schoolColors = { true },
    color = { "ffffff00", hex = true },
    critScale = { 150, min = 100, max = 300, step = 10 },
    icons = { true },

    style = { "fountain", choices = {
        { "fountain", "Fountain", "Numbers arc out to alternating sides." },
        { "rise", "Rise", "Numbers float straight up." },
        { "fall", "Fall", "Numbers drop straight down." },
    } },
    duration = { 1, min = 0.5, max = 3, step = 0.1 },
    spread = { 100, min = 0, max = 200, step = 10 },
    offsetX = { 0, min = -100, max = 100, step = 1 },
    offsetY = { 0, min = -100, max = 100, step = 1 },

    critSound = { 0, sound = true },
    killSound = { 0, sound = true },
}

-- Sounds that ship with the game, so the addon carries no audio files.
local SOUNDS = {
    { 0, "Off" },
    { 8959, "Raid warning" },
    { 8960, "Ready check" },
    { 878, "Quest complete" },
    { 3175, "Map ping" },
    { 888, "Level up" },
    { 416, "Murloc" },
}

local function Valid(def, value)
    local default = def[1]
    if type(value) ~= type(default) then
        return false
    elseif def.min then
        return value >= def.min and value <= def.max -- false for NaN too
    elseif def.hex then
        return value:match("^%x%x%x%x%x%x%x%x$") ~= nil
    end
    for _, choice in ipairs(def.choices or def.sound and SOUNDS or {}) do
        if choice[1] == value then
            return true
        end
    end
    return type(default) == "boolean"
end

-- Makes BlizzSCTDB a table holding exactly the settings above, each with a usable value. Whatever else is in it
-- goes: unknown keys, wrong types, numbers out of range, and the AceDB layout of BlizzSCT 1.x.
function ns.LoadSettings()
    if type(BlizzSCTDB) ~= "table" then
        BlizzSCTDB = {}
    end
    local db = BlizzSCTDB
    for key in pairs(db) do
        if not SCHEMA[key] then
            db[key] = nil
        end
    end
    for key, def in pairs(SCHEMA) do
        if not Valid(def, db[key]) then
            db[key] = def[1]
        end
    end
    ns.db = db
end

local function Changed()
    ns.Apply()
end

-- Blizzard renamed its floating damage CVar on the engine Forever runs on; ask the client which one it has.
local function BlizzardDamageCVar()
    for _, name in ipairs({ "floatingCombatTextCombatDamage_v2", "floatingCombatTextCombatDamage" }) do
        if C_CVar.GetCVar(name) ~= nil then
            return name
        end
    end
end

function ns.RegisterSettings()
    local category, layout = Settings.RegisterVerticalLayoutCategory("BlizzSCT")

    local function Setting(key, name)
        local default = SCHEMA[key][1]
        local setting = Settings.RegisterAddOnSetting(category, "BlizzSCT_" .. key, key, ns.db, type(default), name,
            default)
        setting:SetValueChangedCallback(Changed)
        return setting
    end
    local function Header(text)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    end
    local function Checkbox(key, name, tooltip)
        Settings.CreateCheckbox(category, Setting(key, name), tooltip)
    end
    local function Slider(key, name, format, tooltip)
        local def = SCHEMA[key]
        local options = Settings.CreateSliderOptions(def.min, def.max, def.step)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
            return (format or "%d"):format(value)
        end)
        Settings.CreateSlider(category, Setting(key, name), options, tooltip)
    end
    local function Dropdown(key, name, tooltip, choices, setting)
        Settings.CreateDropdown(category, setting or Setting(key, name), function()
            local container = Settings.CreateControlTextContainer()
            for _, choice in ipairs(choices or SCHEMA[key].choices) do
                container:Add(choice[1], choice[2], choice[3])
            end
            return container:GetData()
        end, tooltip)
    end
    local function Sound(key, name, tooltip)
        local setting = Setting(key, name)
        setting:SetValueChangedCallback(function(_, value)
            if value ~= 0 then
                PlaySound(value, "SFX") -- so you hear what you picked
            end
            ns.Apply()
        end)
        Dropdown(key, name, tooltip, SOUNDS, setting)
    end

    Header("Damage numbers")
    Checkbox("enabled", "Enable", "Show damage numbers on enemy nameplates. Try them with /bsct test.")
    Dropdown("scope", "Show damage on", "Forever doesn't tell addons who dealt a hit, only which enemy took it. "
        .. "So in a group, another player's damage on the same enemy shows too. Only my hits pairs each hit "
        .. "with your combat log to tell which are yours.")
    Checkbox("showMisses", "Misses and avoids", "Miss, Dodge, Parry, Block, Resist, Immune and the like.")
    Checkbox("showIncoming", "Damage I take", "Shows the damage you take in the middle of the screen.")
    local cvar = BlizzardDamageCVar()
    if cvar then
        local setting = Settings.RegisterProxySetting(category, "BlizzSCT_blizzardDamage", Settings.VarType.Boolean,
            "Blizzard's damage numbers", true, function()
                return C_CVar.GetCVarBool(cvar)
            end, function(value)
                C_CVar.SetCVar(cvar, value and "1" or "0")
            end)
        Settings.CreateCheckbox(category, setting, "The game's own floating damage numbers. Turn them off to see "
            .. "each hit once. This is the game's setting (" .. cvar .. "), and it stays as you leave it if you "
            .. "remove the addon.")
    end

    Header("Look")
    Dropdown("font", "Font")
    Slider("fontSize", "Text size")
    Dropdown("outline", "Outline")
    Checkbox("schoolColors", "Color by damage school", "Fire orange, Frost blue, Shadow purple, and so on. "
        .. "Physical damage uses the color below.")
    Settings.CreateColorSwatch(category, Setting("color", "Color"),
        "For physical damage, and for everything with Color by damage school off.")
    Slider("critScale", "Critical hit size", "%d%%", "How much bigger a critical hit is than a normal one.")
    Checkbox("icons", "Spell icons", "Shows the icon of the spell beside its damage. Forever doesn't say which "
        .. "spell a hit came from, so this matches your casts to hits by timing. It's usually right, and can be "
        .. "wrong when a damage-over-time tick, your pet, or another player hits at the same moment.")

    Header("Motion")
    Dropdown("style", "Style")
    Slider("duration", "Duration", "%.1f s", "How long a number stays on screen.")
    Slider("spread", "Spread", "%d%%", "How far numbers move apart sideways.")
    Slider("offsetX", "Horizontal offset", nil, "Moves where numbers start, from the middle of the nameplate.")
    Slider("offsetY", "Vertical offset", nil, "Moves where numbers start, from the middle of the nameplate.")

    Header("Sounds")
    Sound("critSound", "Critical hit sound", "Plays when a critical hit lands on an enemy.")
    Sound("killSound", "Kill sound", "Plays when you or someone in your group kills an enemy.")

    Settings.RegisterAddOnCategory(category)
    ns.category = category
end

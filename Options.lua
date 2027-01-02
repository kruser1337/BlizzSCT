-- The settings, saved per account in BlizzSCTDB, and their pages under Esc > Options > AddOns. The pages are
-- built with Blizzard's Settings API, so they look and behave like the game's own options: BlizzSCT itself and
-- one page below it for each tab the original addon had. /bsct opens them.
local _, ns = ...

-- Every setting: its default first, then what a saved value has to satisfy. Saved variables are a file on disk
-- that anything can edit, so ns.LoadSettings checks each value against this before the addon uses it.
-- `choices` are { value, label, tooltip } in the order the dropdown lists them; `media` names a list in Media.lua.
local SCHEMA = {
    enabled = { true },
    scope = { "mine", choices = {
        { "mine", "Only my hits (best guess)", "Among the enemies you're fighting, only hits that the game's combat "
            .. "log lists as yours. Needs the Combat Log filter on My actions. Can let a group member's hit "
            .. "through, and can drop one of yours." },
        { "fighting", "Enemies I'm fighting", "Your target, your pet's target, and every enemy you have threat on. "
            .. "In a group, other players' hits on them show too." },
        { "target", "My target only" },
        { "all", "Every enemy nameplate", "Also shows what other players do to enemies you aren't fighting." },
    } },
    showMisses = { true },
    showIncoming = { false },
    abbreviate = { true },

    font = { "damage", media = "font" },
    fontSize = { 22, min = 8, max = 60, step = 1 },
    outline = { "OUTLINE", choices = {
        { "NONE", "None" },
        { "OUTLINE", "Thin" },
        { "THICKOUTLINE", "Thick" },
    } },
    schoolColors = { true },
    color = { "ffffff00", hex = true },
    icons = { true },
    iconScale = { 100, min = 30, max = 300, step = 10 },
    iconSide = { "RIGHT", choices = {
        { "RIGHT", "Right of the number" },
        { "LEFT", "Left of the number" },
    } },

    style = { "fountain", choices = {
        { "fountain", "Fountain", "Numbers arc out to alternating sides." },
        { "rise", "Rise", "Numbers float straight up." },
        { "fall", "Fall", "Numbers drop straight down." },
        { "rain", "Rainfall", "Numbers scatter and fall like rain." },
        { "diagonal", "Diagonal", "Numbers fly up at an angle, to alternating sides." },
        { "shake", "Shake", "Numbers vibrate where they land." },
        { "spiral", "Spiral", "Numbers spin outward in a circle." },
    } },
    duration = { 1, min = 0.5, max = 4, step = 0.1 },
    spread = { 100, min = 10, max = 300, step = 10 },
    offsetX = { 0, min = -100, max = 100, step = 1 },
    offsetY = { 0, min = -100, max = 100, step = 1 },

    critScale = { 140, min = 100, max = 300, step = 10 },
    critPop = { true },
    critPopScale = { 280, min = 150, max = 500, step = 10 },
    critShake = { 100, min = 0, max = 200, step = 5 },
    critHold = { 0.85, min = 0.2, max = 2, step = 0.05 },
    critSound = { "kit:238", media = "sound" },

    killSound = { "off", media = "sound" },
}

local function Valid(def, value)
    local default = def[1]
    if type(value) ~= type(default) then
        return false
    elseif def.min then
        return value >= def.min and value <= def.max -- false for NaN too
    elseif def.hex then
        return value:match("^%x%x%x%x%x%x%x%x$") ~= nil
    elseif def.media then
        return ns.ValidMedia(def.media, value)
    end
    for _, choice in ipairs(def.choices or {}) do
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
        local value = db[key]
        if def.media == "sound" and type(value) == "number" then
            value = value == 0 and "off" or ("kit:%.0f"):format(value) -- how 2.x saved a sound
        end
        if key == "spread" and type(value) == "number" and value >= 0 and value < def.min then
            value = def.min -- 2.x went down to 0
        end
        if not Valid(def, value) then
            value = def[1]
        end
        db[key] = value
    end
    ns.db = db
end

-- Blizzard renamed some of its floating text CVars on the engine Forever runs on; ask the client which it has.
local function CVar(name)
    for _, known in ipairs({ name .. "_v2", name }) do
        if C_CVar.GetCVar(known) ~= nil then
            return known
        end
    end
end

-- The game doesn't let addons switch nameplates on or off in combat.
local function CanSetNameplates()
    if InCombatLockdown() then
        print("BlizzSCT: enemy nameplates can't be switched in combat. Try again after the fight.")
        return false
    end
    return true
end

-- Turns Blizzard's own damage and healing numbers off and enemy nameplates on: the original's "Setup CVars".
local function Setup()
    for _, name in ipairs({ "floatingCombatTextCombatDamage", "floatingCombatTextCombatHealing",
        "floatingCombatTextPetMeleeDamage", "floatingCombatTextPetSpellDamage",
        "floatingCombatTextCombatLogPeriodicSpells" }) do
        local cvar = CVar(name)
        if cvar then
            C_CVar.SetCVar(cvar, "0")
        end
    end
    print("BlizzSCT: Blizzard's floating damage and healing numbers are off.")
    if CanSetNameplates() then
        C_CVar.SetCVar("nameplateShowEnemies", "1")
        print("BlizzSCT: enemy nameplates are on.")
    end
end

function ns.RegisterSettings()
    local category, layout = Settings.RegisterVerticalLayoutCategory("BlizzSCT")

    local function Page(name)
        category, layout = Settings.RegisterVerticalLayoutSubcategory(ns.category, name)
    end
    local function Setting(key, name)
        local default = SCHEMA[key][1]
        local setting = Settings.RegisterAddOnSetting(category, "BlizzSCT_" .. key, key, ns.db, type(default), name,
            default)
        setting:SetValueChangedCallback(ns.Apply)
        return setting
    end
    local function Header(text)
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(text))
    end
    local function Button(name, text, click, tooltip)
        layout:AddInitializer(CreateSettingsButtonInitializer(name, text, click, tooltip, true))
    end
    -- Greys a control out while the checkbox `key` is off.
    local function Under(initializer, parent, key)
        initializer:SetParentInitializer(parent, function()
            return ns.db[key]
        end)
    end
    local function Checkbox(key, name, tooltip)
        return Settings.CreateCheckbox(category, Setting(key, name), tooltip)
    end
    local function Slider(key, name, format, tooltip)
        local def = SCHEMA[key]
        local options = Settings.CreateSliderOptions(def.min, def.max, def.step)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
            return (format or "%.0f"):format(value)
        end)
        return Settings.CreateSlider(category, Setting(key, name), options, tooltip)
    end
    local function Dropdown(key, name, tooltip, setting)
        local def = SCHEMA[key]
        return Settings.CreateDropdown(category, setting or Setting(key, name), function()
            local container = Settings.CreateControlTextContainer()
            for _, choice in ipairs(def.choices or ns.MediaChoices(def.media)) do
                container:Add(choice[1], choice[2], choice[3])
            end
            return container:GetData()
        end, tooltip)
    end
    local function Sound(key, name, tooltip)
        local setting = Setting(key, name)
        setting:SetValueChangedCallback(function(_, value)
            ns.PlaySound(value) -- so you hear what you picked
            ns.Apply()
        end)
        return Dropdown(key, name, tooltip, setting)
    end
    -- A checkbox for one of the game's own settings. It changes the game's setting, which stays as you leave it
    -- if you remove the addon.
    local function GameSetting(cvar, name, tooltip)
        if cvar then
            local setting = Settings.RegisterProxySetting(category, "BlizzSCT_" .. cvar, Settings.VarType.Boolean,
                name, true, function()
                    return C_CVar.GetCVarBool(cvar)
                end, function(value)
                    if cvar ~= "nameplateShowEnemies" or CanSetNameplates() then
                        C_CVar.SetCVar(cvar, value and "1" or "0")
                    end
                end)
            Settings.CreateCheckbox(category, setting, tooltip .. " This is the game's own setting (" .. cvar .. ").")
        end
    end

    ns.category = category
    Checkbox("enabled", "Enable", "Show damage numbers on enemy nameplates.")
    Button("Preview", "Test (5 seconds)", ns.Test, "Shows sample numbers with the current settings: on your "
        .. "target's nameplate, or in the middle of the screen without one. Click again to stop.")
    Header("Filtering")
    Dropdown("scope", "Show damage on", "Forever doesn't tell addons who dealt a hit, only which enemy took it. "
        .. "So in a group, another player's damage on the same enemy shows too. Only my hits pairs each hit "
        .. "with your combat log to tell which are yours.")
    Checkbox("showMisses", "Misses and avoids", "Miss, Dodge, Parry, Block, Resist, Immune and the like.")
    Checkbox("showIncoming", "Damage I take", "Shows the damage you take in the middle of the screen.")
    Checkbox("abbreviate", "Shorten large numbers", "1234 becomes 1.2k and 1500000 becomes 1.5m.")

    Page("Appearance")
    Header("Text")
    Dropdown("font", "Font", "Fonts that other addons share through LibSharedMedia are listed too.")
    Slider("fontSize", "Text size", nil, "The size of a hit that isn't critical.")
    Dropdown("outline", "Outline")
    Header("Colors")
    Checkbox("schoolColors", "Color by damage school", "Fire orange, Frost blue, Shadow purple, and so on. Auto "
        .. "attacks are white, and other physical damage uses the color below.")
    Settings.CreateColorSwatch(category, Setting("color", "Color"),
        "For physical damage and misses, and for everything with Color by damage school off.")
    Header("Spell icons")
    local icons = Checkbox("icons", "Spell icons", "Shows the icon of the spell beside its damage. Forever "
        .. "doesn't say which spell a hit came from, so this matches your casts to hits by timing. It's usually "
        .. "right, and can be wrong when a damage-over-time tick, your pet, or another player hits at the same "
        .. "moment.")
    Under(Slider("iconScale", "Icon size", "%.0f%%", "How big the icon is, compared to the number."), icons, "icons")
    Under(Dropdown("iconSide", "Icon position"), icons, "icons")

    Page("Animation")
    Header("Movement")
    Dropdown("style", "Style", "How a number moves after it appears.")
    Slider("duration", "Duration", "%.1f s", "How long a number stays on screen, from appearing to faded out.")
    Slider("spread", "Horizontal spread", "%.0f%%", "How far Fountain numbers move apart sideways.")
    Header("Position")
    Slider("offsetX", "Horizontal offset", nil, "Moves where numbers start, from the middle of the nameplate.")
    Slider("offsetY", "Vertical offset", nil, "Moves where numbers start, from the middle of the nameplate.")

    Page("Critical hits")
    Slider("critScale", "Critical hit size", "%.0f%%", "How much bigger a critical hit is than a normal one.")
    Header("Impact")
    local pop = Checkbox("critPop", "Crit pop", "A critical hit slams in large, recoils, bounces, pulses twice "
        .. "and shakes, and stays put for a moment before it moves and fades.")
    Under(Slider("critPopScale", "Slam size", "%.0f%%", "How large the number is when it slams in."), pop,
        "critPop")
    Under(Slider("critShake", "Shake", "%.0f%%", "How hard the number shakes on impact. 0 turns the shake off."),
        pop, "critPop")
    Under(Slider("critHold", "Hold", "%.2f s", "How long the number stays in place before it moves and fades."),
        pop, "critPop")
    Header("Sound")
    Sound("critSound", "Critical hit sound", "Plays when a critical hit lands on an enemy. Sounds that other "
        .. "addons share through LibSharedMedia are listed too.")

    Page("Kill sound")
    Sound("killSound", "Kill sound", "Plays when you or someone in your group kills an enemy. It uses the sound "
        .. "effects channel, so its volume is the game's Effects volume.")

    Page("Game settings")
    Button("Quick setup", "Avoid doubled numbers", Setup, "Turns Blizzard's own floating damage and healing numbers "
        .. "off and enemy nameplates on. These are the game's own settings, and they stay as they are if you "
        .. "remove the addon.")
    Header("Blizzard settings")
    GameSetting(CVar("nameplateShowEnemies"), "Enemy nameplates", "BlizzSCT draws its numbers on them.")
    GameSetting(CVar("floatingCombatTextCombatDamage"), "Blizzard's damage numbers",
        "The game's own floating damage numbers. Turn them off to see each hit once.")
    GameSetting(CVar("floatingCombatTextCombatHealing"), "Blizzard's healing numbers",
        "The game's own floating healing numbers.")

    Settings.RegisterAddOnCategory(ns.category)
end

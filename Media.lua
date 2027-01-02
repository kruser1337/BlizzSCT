-- The fonts and sounds the settings offer. Both come with the game, so the addon carries no media of its own.
-- If another addon has loaded LibSharedMedia (Plater, WeakAuras and most SharedMedia packs do), its fonts and
-- sounds are offered too. A saved choice is "kit:<sound kit ID>", "lsm:<name in LibSharedMedia>", a key of FONTS,
-- or "off".
local _, ns = ...

local FONTS = { -- in the order the dropdown lists them
    { "damage", "Game damage font", DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT }, -- the locale's own: every alphabet
    { "friz", "Friz Quadrata", "Fonts\\FRIZQT__.TTF" },
    { "arial", "Arial Narrow", "Fonts\\ARIALN.TTF" },
    { "skurri", "Skurri", "Fonts\\skurri.ttf" },
    { "morpheus", "Morpheus", "Fonts\\MORPHEUS.ttf" },
}

-- The sound kits of the original's two lists. One that this client doesn't have plays nothing.
local SOUNDS = {
    { 238, "Heavy weapon crit" },
    { 23287, "Power aura" },
    { 8959, "Raid warning" },
    { 37666, "Raid boss whisper" },
    { 12197, "Raid boss emote" },
    { 8960, "Ready check" },
    { 8458, "PvP queue" },
    { 8459, "PvP through queue" },
    { 8454, "PvP victory" },
    { 873, "Aggro warning" },
    { 878, "Quest complete" },
    { 888, "Level up" },
    { 12891, "Achievement" },
    { 10083, "Epic loot" },
    { 3175, "Map ping" },
    { 3081, "Whisper" },
    { 6856, "Gong" },
    { 8574, "War horn" },
    { 12496, "Dragon roar" },
    { 34468, "Loss of control" },
    { 10590, "Jewelcrafting" },
    { 3407, "Fishing reel" },
    { 416, "Murloc" },
}

local fontPaths, soundKits = {}, {}
for _, font in ipairs(FONTS) do
    fontPaths[font[1]] = font[3]
end
for _, sound in ipairs(SOUNDS) do
    soundKits["kit:" .. sound[1]] = sound[1]
end

-- LibSharedMedia, if an addon that loaded before this moment brought it. Asked for each time, since most of
-- them load after BlizzSCT.
local function Shared()
    local stub = LibStub
    return type(stub) == "table" and stub("LibSharedMedia-3.0", true) or nil
end

local function SharedNames(kind, choices)
    local shared = Shared()
    if shared then
        for _, name in ipairs(shared:List(kind)) do
            if type(name) == "string" and #name <= 80 and name ~= "None" then
                choices[#choices + 1] = { "lsm:" .. name, name }
            end
        end
    end
    return choices
end

-- Whether a saved font or sound is one this file can resolve. A LibSharedMedia name is taken on trust: the
-- addon that registers it may load later, and a name nobody registers falls back when it is used.
function ns.ValidMedia(kind, value)
    if value:find("^lsm:[^%c|]+$") and #value <= 84 then
        return true
    elseif kind == "font" then
        return fontPaths[value] ~= nil
    end
    return value == "off" or soundKits[value] ~= nil
end

-- The dropdown's choices, as { value, label }.
function ns.MediaChoices(kind)
    local choices = {}
    if kind == "font" then
        for _, font in ipairs(FONTS) do
            choices[#choices + 1] = { font[1], font[2] }
        end
    else
        choices[1] = { "off", "Off" }
        for _, sound in ipairs(SOUNDS) do
            choices[#choices + 1] = { "kit:" .. sound[1], sound[2] }
        end
    end
    return SharedNames(kind, choices)
end

-- The file of a saved font choice; the game's standard font if the choice can't be found any more.
function ns.FontPath(value)
    local path = fontPaths[value]
    if not path and value:sub(1, 4) == "lsm:" then
        local shared = Shared()
        path = shared and shared:Fetch("font", value:sub(5), true)
    end
    return path or STANDARD_TEXT_FONT
end

function ns.PlaySound(value)
    local kit = soundKits[value]
    if kit then
        PlaySound(kit, "SFX")
    elseif value:sub(1, 4) == "lsm:" then
        local shared = Shared()
        local file = shared and shared:Fetch("sound", value:sub(5), true)
        if file then
            PlaySoundFile(file, "SFX")
        end
    end
end

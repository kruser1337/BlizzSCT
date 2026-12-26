-- Draws one floating number. Each is a pooled frame moved by Blizzard's animation system, so the game engine
-- animates it and no Lua runs per frame.
local _, ns = ...

local random = math.random

local FONTS = {
    damage = DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT, -- the locale's own, so every alphabet renders
    friz = "Fonts\\FRIZQT__.TTF",
    arial = "Fonts\\ARIALN.TTF",
    skurri = "Fonts\\skurri.ttf",
    morpheus = "Fonts\\MORPHEUS.ttf",
}
local MAX_ACTIVE = 60 -- numbers on screen at once; hits beyond that are dropped rather than piling up
local CRIT_HOLD = 0.3 -- seconds a critical hit stays put before it moves

local root = CreateFrame("Frame", nil, UIParent)
root:SetFrameStrata("HIGH")

local pool = CreateFramePool("Frame", root)
local side = 1 -- which way the next fountain number goes

local function Build(frame)
    frame:SetSize(1, 1)
    frame.text = frame:CreateFontString(nil, "OVERLAY")
    frame.text:SetPoint("CENTER")

    local group = frame:CreateAnimationGroup()
    group:SetToFinalAlpha(true)
    group:SetScript("OnFinished", function()
        pool:Release(frame)
    end)
    frame.group = group
    frame.pop = group:CreateAnimation("Scale")
    frame.pop:SetScaleTo(1, 1)
    frame.pop:SetDuration(0.12)
    frame.pop:SetSmoothing("OUT")
    frame.slide = group:CreateAnimation("Translation") -- sideways
    frame.slide:SetSmoothing("IN")
    frame.up = group:CreateAnimation("Translation")
    frame.up:SetSmoothing("OUT")
    frame.down = group:CreateAnimation("Translation")
    frame.down:SetSmoothing("IN")
    frame.fade = group:CreateAnimation("Alpha")
    frame.fade:SetFromAlpha(1)
    frame.fade:SetToAlpha(0)
end

-- Shows `text` (a number or a string, possibly a secret value) at `anchor`, a frame, or in the middle of the
-- screen without one.
function ns.Show(anchor, text, r, g, b, crit)
    if pool:GetNumActive() >= MAX_ACTIVE then
        return
    end
    local db = ns.db
    local frame, isNew = pool:Acquire()
    if isNew then
        Build(frame)
    end

    local size = crit and db.fontSize * db.critScale / 100 or db.fontSize
    if frame.size ~= size or frame.look ~= ns.look then -- setting a font is the costly part, so only on a change
        local flags = db.outline ~= "NONE" and db.outline or ""
        if not frame.text:SetFont(FONTS[db.font], size, flags) then
            frame.text:SetFont(STANDARD_TEXT_FONT, size, flags)
        end
        frame.size, frame.look = size, ns.look
    end
    frame.text:SetText(text)
    frame.text:SetTextColor(r, g, b)

    local x, y = db.offsetX + random(-8, 8), db.offsetY + random(-4, 4)
    if anchor then
        -- A nameplate can refuse an anchor (it's a protected frame), and one missed number beats an error.
        if not pcall(frame.SetPoint, frame, "CENTER", anchor, "CENTER", x, y) then
            pool:Release(frame)
            return
        end
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", x, y - 120)
    end

    local duration, spread = db.duration, db.spread / 100
    local hold = crit and CRIT_HOLD or 0
    local pop = crit and 1.8 or 0.7 -- a critical hit slams in from large, a normal one grows in
    frame.pop:SetScaleFrom(pop, pop)
    frame.slide:SetStartDelay(hold)
    frame.slide:SetDuration(duration)
    frame.up:SetStartDelay(hold)
    if db.style == "fountain" then
        frame.slide:SetOffset(side * random(30, 80) * spread, 0)
        side = -side
        frame.up:SetOffset(0, random(25, 45))
        frame.up:SetDuration(duration * 0.35)
        frame.down:SetOffset(0, -random(30, 60))
        frame.down:SetStartDelay(hold + duration * 0.35)
        frame.down:SetDuration(duration * 0.65)
    else
        frame.slide:SetOffset(random(-20, 20) * spread, 0)
        frame.up:SetOffset(0, db.style == "rise" and 70 or -70)
        frame.up:SetDuration(duration)
        frame.down:SetOffset(0, 0)
        frame.down:SetStartDelay(0)
        frame.down:SetDuration(0)
    end
    frame.fade:SetStartDelay(hold + duration * 0.5)
    frame.fade:SetDuration(duration * 0.5)

    frame:SetAlpha(1)
    frame:Show()
    frame.group:Play()
end

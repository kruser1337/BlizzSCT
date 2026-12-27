-- Draws one floating number. Each is a pooled frame that fades and pops with Blizzard's animation system and is
-- moved by changing its anchor offset every frame. Forever doesn't draw a Translation animation on anything
-- anchored to a nameplate: the animation runs and the text stays where it is. An offset it does honor.
local _, ns = ...

local random, min, max = math.random, math.min, math.max
local GetTime = GetTime

local FONTS = {
    damage = DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT, -- the locale's own, so every alphabet renders
    friz = "Fonts\\FRIZQT__.TTF",
    arial = "Fonts\\ARIALN.TTF",
    skurri = "Fonts\\skurri.ttf",
    morpheus = "Fonts\\MORPHEUS.ttf",
}
local MAX_ACTIVE = 60 -- numbers on screen at once; hits beyond that are dropped rather than piling up
local CRIT_HOLD = 0.3 -- seconds a critical hit stays put before it moves
local POP = 0.12 -- seconds a number takes to pop in, before it moves
local RISE = 0.35 -- the part of a fountain number's flight that goes up; the rest comes down
-- A spell icon is drawn inside the text, as tall as the text and without the icon's built-in border. As part of
-- the text it needs no layout of its own, and the text stays centered with it.
local ICON = "|T%d:0:0:0:0:64:64:5:59:5:59|t "
local LANE_GAP = 4 -- pixels between the middle of the nameplate and the near edge of a fountain number
local MAX_BEHIND = 3 -- lines a number may start behind its place, for hits that come faster than they clear

-- The text for a damage number, with its spell icon before it if there is one. In combat the number is a secret
-- value, which Lua may not turn into text, compare or join to anything, so the game's own functions do it.
-- A zero comes out as no text at all: Forever reports some hits a second time with no damage (see Icons.lua),
-- and the addon can't tell a secret zero apart to skip it.
local function NumberText(number, icon)
    local text = C_StringUtil.TruncateWhenZero(number)
    if icon then
        text = C_StringUtil.WrapString(text, ICON:format(icon))
    end
    return text
end

local root = CreateFrame("Frame", nil, UIParent)
root:SetFrameStrata("HIGH")

local pool = CreateFramePool("Frame", root)

-- Numbers that follow each other closely on one enemy would be drawn over each other: a paladin standing in
-- Consecration lands several hits a second, some in the same moment. So each anchor has lanes, one to each side
-- for the fountain and one for rise and fall, and remembers where the last number in a lane started, when it
-- set off, and how tall it was. The next one starts far enough behind it to stay clear. Nameplate frames are
-- reused by the game, so this table stays small.
local lanes = {}

-- How far behind its usual place, in pixels (zero or negative), a number `size` tall starts in `lane`, when
-- numbers there move away at `speed` pixels a second and this one waits `hold` seconds before it moves.
local function Behind(state, lane, size, speed, hold)
    local now, behind = GetTime(), 0
    if state.time[lane] then
        local clear = state.start[lane] + (now - state.time[lane]) * speed - (state.size[lane] + size) / 2
        behind = max(min(clear, 0), -MAX_BEHIND * size)
    end
    state.start[lane], state.time[lane], state.size[lane] = behind, now + hold, size
    return behind
end

local flying = {} -- the numbers on their way, as keys

-- Runs every frame while any number is flying, and puts each where it has got to.
local function Fly()
    local now = GetTime()
    for frame in pairs(flying) do
        local p = (now - frame.start) / frame.duration
        if p > 0 then
            p = min(p, 1)
            local x, y
            if frame.down then -- fountain: gathers pace sideways, up fast and slowing, then down gathering pace
                x = frame.fromX + frame.slide * p * p
                if p < RISE then
                    local q = 1 - p / RISE
                    y = frame.fromY + frame.up * (1 - q * q)
                else
                    local q = (p - RISE) / (1 - RISE)
                    y = frame.fromY + frame.up - frame.down * q * q
                end
            else -- rise and fall: a steady pace, so numbers in a row keep their distance
                x, y = frame.fromX + frame.slide * p, frame.fromY + frame.up * p
            end
            pcall(frame.SetPoint, frame, "CENTER", frame.anchor, "CENTER", x, y) -- a refusal leaves it in place
        end
    end
end

local function Build(frame)
    frame:SetSize(1, 1)
    frame.text = frame:CreateFontString(nil, "OVERLAY")
    frame.text:SetPoint("CENTER")

    local group = frame:CreateAnimationGroup()
    group:SetToFinalAlpha(true)
    group:SetScript("OnFinished", function()
        flying[frame], frame.anchor = nil, nil
        pool:Release(frame)
        if not next(flying) then
            root:SetScript("OnUpdate", nil) -- nothing on screen costs nothing
        end
    end)
    frame.group = group
    -- First the number fades and pops in, then it moves and fades out. The fade-in also covers the frame or two
    -- by which the game draws an icon ahead of the number next to it.
    local appear = group:CreateAnimation("Alpha")
    appear:SetFromAlpha(0)
    appear:SetToAlpha(1)
    appear:SetDuration(0.08)
    appear:SetOrder(1)
    frame.pop = group:CreateAnimation("Scale")
    frame.pop:SetScaleTo(1, 1)
    frame.pop:SetDuration(0.12)
    frame.pop:SetSmoothing("OUT")
    frame.pop:SetOrder(1)
    frame.fade = group:CreateAnimation("Alpha")
    frame.fade:SetFromAlpha(1)
    frame.fade:SetToAlpha(0)
    frame.fade:SetOrder(2)
end

-- Shows `text` at `anchor`, a frame, or in the middle of the screen without one.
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

    local duration, spread = db.duration, db.spread / 100
    local hold = crit and CRIT_HOLD or 0
    local fountain = db.style == "fountain"
    local state = lanes[anchor or root]
    if not state then
        state = { side = 1, start = {}, time = {}, size = {} }
        lanes[anchor or root] = state
    end
    -- A fountain number goes to the side opposite the last one on this enemy, and starts on its own side of
    -- the middle, held by its near edge, so two hits in the same moment sit side by side whatever their width.
    local lane, x, y = 0, db.offsetX + random(-8, 8), db.offsetY + random(-4, 4)
    if fountain then
        lane = state.side
        state.side = -lane
        x = db.offsetX + lane * (LANE_GAP + random(0, 8))
        y = y + Behind(state, lane, size, 35 / (duration * 0.35), hold)
    else
        local behind = Behind(state, lane, size, 70 / duration, hold)
        y = db.style == "rise" and y + behind or y - behind
    end
    frame.text:ClearAllPoints()
    frame.text:SetPoint(lane == 1 and "LEFT" or lane == -1 and "RIGHT" or "CENTER")
    if not anchor then
        anchor, y = UIParent, y - 120
    end
    -- A nameplate can refuse an anchor (it's a protected frame), and one missed number beats an error.
    if not pcall(frame.SetPoint, frame, "CENTER", anchor, "CENTER", x, y) then
        pool:Release(frame)
        return
    end

    -- The flight, for Fly: from fromX, fromY, by `slide` sideways and `up` upwards, and for a fountain `down` again.
    frame.anchor, frame.fromX, frame.fromY = anchor, x, y
    frame.start, frame.duration = GetTime() + POP + hold, duration
    if fountain then
        frame.slide, frame.up, frame.down = lane * random(30, 80) * spread, random(25, 45), random(30, 60)
    else
        frame.slide, frame.up, frame.down = random(-20, 20) * spread, db.style == "rise" and 70 or -70, false
    end
    flying[frame] = true
    root:SetScript("OnUpdate", Fly)

    local pop = crit and 1.8 or 0.7 -- a critical hit slams in from large, a normal one grows in
    frame.pop:SetScaleFrom(pop, pop)
    frame.fade:SetStartDelay(hold + duration * 0.5)
    frame.fade:SetDuration(duration * 0.5)

    frame:SetAlpha(1)
    frame:Show()
    frame.group:Play()
end

-- Shows a damage `number`, possibly a secret value, with a spell `icon` (a texture file ID) before it if there
-- is one.
function ns.ShowNumber(anchor, number, r, g, b, crit, icon)
    local ok, text = pcall(NumberText, number, icon)
    if not ok then
        if ns.log then
            ns.log("  number text refused", text)
        end
        text = number
    end
    ns.Show(anchor, text, r, g, b, crit)
end

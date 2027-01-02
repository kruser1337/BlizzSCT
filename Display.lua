-- Draws the floating numbers. Each is a pooled frame that one per-frame loop moves, scales and fades, the way
-- the original BlizzSCT did it, with the original's paths. Forever doesn't draw a Translation animation on
-- anything anchored to a nameplate (the animation runs and the text stays where it is), but it honors a changed
-- anchor offset, so the loop is also the only way to move a number there.
local _, ns = ...

local random, min, max, floor = math.random, math.min, math.max, math.floor
local sin, cos, pi = math.sin, math.cos, math.pi
local GetTime = GetTime

local MAX_ACTIVE = 60 -- numbers on screen at once; hits beyond that are dropped rather than piling up
local FADE_IN, FADE_IN_CRIT = 0.08, 0.04 -- covers the frame or two by which the game draws an icon ahead of the
-- number next to it; shorter for a critical hit, whose slam is over quickly
local POP = 0.08 -- seconds a Fountain number takes to grow in
local MOVE = 75 -- pixels a Rise or Fall number travels
local LANE_GAP = 4 -- pixels between the middle of the nameplate and the near edge of a Fountain number
local MAX_BEHIND = 3 -- lines a number may start behind its place, for hits that come faster than they clear
local MAX_HOLD = 0.85 -- the most of its time a critical hit may stand still: the default hold at the default duration
-- A spell icon is drawn inside the text, without the icon's built-in border. As part of the text it needs no
-- layout of its own and fades, scales and moves with it. A size of 0 is the height of the text.
local ICON = "|T%d:%d:%d:0:0:64:64:5:59:5:59|t"

-- Where a number has got to, `p` of the way through its flight (0 to 1), as an offset from where it started.
-- m1, m2 and m3 are what Launch chose for this number.
local PATHS = {
    rise = function(_, p)
        return 0, MOVE * p * p
    end,
    fall = function(_, p)
        return 0, -MOVE * p * p
    end,
    fountain = function(f, p) -- drifts sideways gathering pace, and up and down again on a parabola
        return (1 - cos(p * pi / 2)) * f.m1, (f.m3 - f.m2 * p) * p
    end,
    rain = function(f, p)
        return f.m1, f.m2 - f.m3 * p * p
    end,
    diagonal = function(f, p)
        local far = 80 * p * (2 - p)
        return f.m1 * far * 0.7, far
    end,
    shake = function(_, p)
        local shake = (1 - p) * 8
        return sin(p * 25) * shake, 20 * p * (2 - p) + cos(p * 32.5) * shake * 0.5
    end,
    spiral = function(f, p)
        local angle, radius = p * pi * 3 + f.m1, 60 * p * (2 - p)
        return cos(angle) * radius, sin(angle) * radius + p * 30
    end,
}

local function Launch(f, style, side, spread)
    f.m1, f.m2, f.m3 = 0, 0, 0
    if style == "fountain" then
        local top, bottom = random(10, 50), random(10, 50) -- how high it arcs, and how far below it ends
        f.m1, f.m2, f.m3 = side * random(50, 150) * spread, 4 * top + 2 * bottom, 4 * top + bottom
    elseif style == "rain" then
        f.m1, f.m2, f.m3 = random(-75, 75), -random(5, 15), random(50, 100)
    elseif style == "diagonal" then
        f.m1 = side
    elseif style == "spiral" then
        f.m1 = random() * 2 * pi
    end
end

-- Full until near the end, then gone quickly.
local function Fade(p)
    return 1 - 2 ^ (10 * (p - 1))
end

-- The size of a critical hit `t` seconds after it landed, as a multiple of its final size: it slams in from
-- twice `peak`, recoils to below its size, bounces back three times, then pulses twice while it holds.
local function PopScale(t, peak, hold)
    local bounced = min(0.35, hold * 0.41)
    if t < 0.02 then
        local q = t / 0.02
        return peak * (2 - q * q)
    elseif t < 0.1 then
        local q = (t - 0.02) / 0.08
        return peak + (0.55 - peak) * q * q
    elseif t < bounced then
        local q = (t - 0.1) / (bounced - 0.1)
        return max(0.5, 1 + peak * 0.5 * 2 ^ (-7 * q) * cos(q * pi * 6))
    end
    local pump = t - hold * 0.5
    if pump >= 0 and pump < 0.08 then
        return 1 + sin(pump / 0.08 * pi) * 0.15
    end
    pump = t - hold * 0.68
    if pump >= 0 and pump < 0.08 then
        return 1 + sin(pump / 0.08 * pi) * 0.1
    end
    return 1
end

-- How far the impact has shaken a critical hit out of place, `t` seconds (under half a second) after it landed.
local function PopShake(t, strength)
    local decay = 1 - t / 0.5
    local reach = decay * decay * decay * 22 * strength
    local x = (sin(t * 130) + cos(t * 83) * 0.6 + sin(t * 47) * 0.3) * reach
    local y = (cos(t * 110) + sin(t * 61) * 0.5) * reach * 0.8
    if t < 0.06 then -- the blow itself knocks it down and aside
        local q = t / 0.06
        local snap = 30 * strength * (1 - q * q * q)
        x, y = x + snap * 0.7, y - snap
    elseif t < 0.2 then
        local q = (t - 0.06) / 0.14
        y = y - 14 * strength * (1 - q * q)
    end
    return x, y
end

local root = CreateFrame("Frame", nil, UIParent)
root:SetFrameStrata("HIGH")

local pool = CreateFramePool("Frame", root)
local flying, active = {}, 0 -- the numbers on their way, as keys, and how many

local function Release(f)
    flying[f], f.anchor = nil, nil
    active = active - 1
    pool:Release(f)
end

-- Puts a number where it has got to at `now`. Returns false once its time is up, or if the anchor refused it.
local function Step(f, now)
    local t = now - f.start
    local p = t / f.duration
    if p >= 1 then
        return false
    end
    local flight, scale, alpha, shakeX, shakeY = p, 1, 1, 0, 0
    local hold = f.hold
    if hold then -- a critical hit with the pop: it stays put for `hold` seconds, then moves and fades quickly
        scale = PopScale(t, f.peak, hold)
        if t < 0.5 and f.shake > 0 then
            shakeX, shakeY = PopShake(t, f.shake)
        end
        local held = hold / f.duration
        flight = p < held and 0 or (p - held) / (1 - held)
        alpha = Fade(flight)
    elseif f.fountain then -- readable for a while, then fading
        if t < POP then
            scale = 0.7 + 0.3 * t / POP
        end
        alpha = p < 0.35 and 1 or Fade((p - 0.35) / 0.65)
    else
        alpha = Fade(p)
    end
    if t < f.fadeIn then
        alpha = alpha * t / f.fadeIn
    end
    local x, y = f.path(f, flight)
    if scale ~= f.scale then
        f.scale = scale
        f:SetScale(scale)
    end
    f:SetAlpha(alpha)
    -- An offset is measured in the frame's own scale, so it is divided by it to stay where it is on screen. A
    -- nameplate can refuse an anchor (it's a protected frame), and one missed number beats an error.
    return (pcall(f.SetPoint, f, "CENTER", f.anchor, "CENTER", (f.fromX + x + shakeX) / scale,
        (f.fromY + y + shakeY) / scale))
end

-- Runs every frame while any number is flying.
local function Fly()
    local now = GetTime()
    for f in pairs(flying) do
        if Step(f, now) == false and now - f.start >= f.duration then
            Release(f)
        end
    end
    if active == 0 then
        root:SetScript("OnUpdate", nil) -- nothing on screen costs nothing
    end
end

-- Numbers that follow each other closely on one enemy would be drawn over each other: a paladin standing in
-- Consecration lands several hits a second, some in the same moment. So each anchor has lanes, one to each side
-- for the Fountain and one for Rise and Fall, and remembers where the last number in a lane started, when it
-- set off, how long it moves, and how tall it was. The next one starts far enough behind it to stay clear.
-- Nameplate frames are reused by the game, so this table stays small; its keys are weak for the ones that aren't.
local lanes = setmetatable({}, { __mode = "k" })

-- How far behind its usual place, in pixels (zero or negative), a number `size` tall starts in `lane`, when it
-- waits `hold` seconds and then moves for `life` seconds.
local function Behind(state, lane, size, hold, life, fountain)
    local now, behind = GetTime(), 0
    local since = state.time[lane] and now - state.time[lane]
    if since and since < state.life[lane] then -- the one before it is still on its way
        local p = max(since / state.life[lane], 0)
        local gone = state.fountain[lane] and 100 * p or MOVE * p * p -- a Fountain number leaves about that fast
        behind = max(min(state.start[lane] + gone - (state.size[lane] + size) / 2, 0), -MAX_BEHIND * size)
    end
    state.start[lane], state.time[lane], state.size[lane] = behind, now + hold, size
    state.life[lane], state.fountain[lane] = life, fountain
    return behind
end

-- Whether the game lets a secret amount set a text's opacity; see NumberText. Cleared the first time it doesn't.
local canShorten = true

-- Shows `text` at `anchor`, a frame, or in the middle of the screen without one. `amount`, if given, is a secret
-- number that hides the text when it is zero.
function ns.Show(anchor, text, r, g, b, crit, amount)
    if active >= MAX_ACTIVE then
        return
    end
    local db = ns.db
    local f, isNew = pool:Acquire()
    if isNew then
        f:SetSize(1, 1)
        f.text = f:CreateFontString(nil, "OVERLAY")
    end

    local size = crit and db.fontSize * db.critScale / 100 or db.fontSize
    if f.size ~= size or f.look ~= ns.look then -- setting a font is the costly part, so only on a change
        local flags = db.outline ~= "NONE" and db.outline or ""
        if not f.text:SetFont(ns.FontPath(db.font), size, flags) then
            f.text:SetFont(STANDARD_TEXT_FONT, size, flags)
        end
        f.size, f.look = size, ns.look
    end
    f.text:SetText(text)
    f.text:SetTextColor(r, g, b)
    if not amount or not pcall(f.text.SetAlpha, f.text, amount) then
        f.text:SetAlpha(1)
        canShorten = canShorten and not amount
    end

    local style, duration = db.style, db.duration
    local hold = crit and db.critPop and db.critHold
    if hold and hold > duration * MAX_HOLD then
        hold = duration * MAX_HOLD -- or a hold as long as the number lives would leave no time to move and fade
    end
    local state = lanes[anchor or root]
    if not state then
        state = { side = 1, start = {}, time = {}, size = {}, life = {}, fountain = {} }
        lanes[anchor or root] = state
    end
    local side, lane = state.side, 0
    local x, y = db.offsetX + random(-10, 10), db.offsetY + random(-5, 5)
    local life = max(duration - (hold or 0), 0.01)
    if style == "fountain" then
        -- A Fountain number goes to the side opposite the last one on this enemy, and starts on its own side
        -- of the middle, held by its near edge, so two hits in the same moment sit side by side whatever
        -- their width.
        lane, state.side = side, -side
        x = db.offsetX + lane * (LANE_GAP + random(0, 8))
        y = y + Behind(state, lane, size, hold or 0, life, true)
    elseif style == "rise" then
        y = y + Behind(state, lane, size, hold or 0, life, false)
    elseif style == "fall" then
        y = y - Behind(state, lane, size, hold or 0, life, false)
    elseif style == "diagonal" then
        state.side = -side
    end
    f.text:ClearAllPoints()
    f.text:SetPoint(lane == 1 and "LEFT" or lane == -1 and "RIGHT" or "CENTER")

    f.anchor, f.fromX, f.fromY = anchor or UIParent, x, y
    f.start, f.duration, f.path = GetTime(), duration, PATHS[style]
    f.hold, f.fountain, f.fadeIn = hold or false, style == "fountain", hold and FADE_IN_CRIT or FADE_IN
    f.peak, f.shake, f.scale = db.critPopScale / 100, db.critShake / 100, 1
    Launch(f, style, side, db.spread / 100)
    f:SetScale(1)
    if not Step(f, f.start) then
        pool:Release(f)
        return
    end
    flying[f], active = true, active + 1
    root:SetScript("OnUpdate", Fly)
    f:Show()
end

-- The text for a damage number, and the number again if it has to hide the text when it is zero.
--
-- In combat the number is a secret value, which Lua may not turn into text, compare or join to anything, so
-- the game's own functions do it. Forever reports some hits a second time with no damage (see Icons.lua), and
-- the addon can't tell a secret zero apart to skip it. TruncateWhenZero makes no text at all of a zero. The
-- game's AbbreviateNumbers, which shortens 1234 to 1.2K, makes a "0" of it, so a shortened number is also
-- handed to the text as its opacity: zero is invisible, and anything from 1 up is fully opaque. A number the
-- addon may read is shortened here, as the original did it.
local function NumberText(number, icon, crit)
    local db = ns.db
    local text, amount
    if not db.abbreviate then
        text = C_StringUtil.TruncateWhenZero(number)
    elseif issecretvalue(number) then
        if canShorten then
            text, amount = AbbreviateNumbers(number), number
        else
            text = C_StringUtil.TruncateWhenZero(number)
        end
    elseif number >= 1000000 then
        text = ("%.1fm"):format(number / 1000000)
    elseif number >= 1000 then
        text = ("%.1fk"):format(number / 1000)
    else
        text = C_StringUtil.TruncateWhenZero(number)
    end
    if icon then
        local size = 0
        if db.iconScale ~= 100 then
            size = floor((crit and db.fontSize * db.critScale / 100 or db.fontSize) * db.iconScale / 100 + 0.5)
        end
        icon = ICON:format(icon, size, size)
        if db.iconSide == "LEFT" then
            text = C_StringUtil.WrapString(text, icon .. " ")
        else
            text = C_StringUtil.WrapString(text, nil, " " .. icon)
        end
    end
    return text, amount
end

-- Shows a damage `number`, possibly a secret value, with a spell `icon` (a texture file ID) beside it if there
-- is one.
function ns.ShowNumber(anchor, number, r, g, b, crit, icon)
    local ok, text, amount = pcall(NumberText, number, icon, crit)
    if not ok then
        if ns.log then
            ns.log("  number text refused", text)
        end
        text, amount = number, nil
    end
    ns.Show(anchor, text, r, g, b, crit, amount)
end

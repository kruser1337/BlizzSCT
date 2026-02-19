--[[
	BlizzSCT - Scrolling Combat Text
	Smooth animated damage numbers on nameplates
]]--

local ADDON_ID = "BlizzSCT"

-----------------------
-- LIBRARIES --
-----------------------
local AceCore = LibStub("AceAddon-3.0")
local EaseLib = LibStub("LibEasing-1.0")
local MediaLib = LibStub("LibSharedMedia-3.0")

local SCT = AceCore:NewAddon(ADDON_ID, "AceConsole-3.0", "AceEvent-3.0")
SCT.mainFrame = CreateFrame("Frame", nil, UIParent)

-- Handle combat log events on our own frame to avoid AceEvent protection issues
SCT.mainFrame:SetScript("OnEvent", function(self, event, ...)
	if event == "COMBAT_LOG_EVENT_UNFILTERED" then
		SCT:COMBAT_LOG_EVENT_UNFILTERED()
	elseif event == "PARTY_KILL" then
		SCT:PARTY_KILL(...)
	end
end)

-----------------------
-- MIDNIGHT CHECK --
-----------------------
local isMidnight = select(4, GetBuildInfo()) >= 120000
local midnightWarningShown = false
local hasCombatTextAPI = C_CombatText and C_CombatText.GetCurrentEventInfo

-----------------------
-- CONTENT STATE --
-----------------------
local isContentBlocked = false
local lastContentState = nil
local combatLogRegistered = false

-----------------------
-- UPVALUES --
-----------------------
local pairs = pairs
local type = type
local tostring = tostring
local math_random = math.random
local math_max = math.max
local math_min = math.min
local math_floor = math.floor
local math_sin = math.sin
local math_cos = math.cos
local math_pi = math.pi
local string_format = string.format
local string_find = string.find
local string_sub = string.sub
local table_insert = table.insert
local table_remove = table.remove
local bit_band
if bit and bit.band then
	bit_band = bit.band
else
	bit_band = function(a, b)
		local r, p = 0, 1
		while a > 0 and b > 0 do
			if a % 2 == 1 and b % 2 == 1 then r = r + p end
			a, b, p = math_floor(a / 2), math_floor(b / 2), p * 2
		end
		return r
	end
end
local GetTime = GetTime
local UnitGUID = UnitGUID
local CreateFrame = CreateFrame

-----------------------
-- COMPATIBILITY --
-----------------------
local function GetIcon(spellID)
	local icon
	if C_Spell and C_Spell.GetSpellTexture then
		icon = C_Spell.GetSpellTexture(spellID)
	end
	if not icon and GetSpellInfo then
		local _, _, tex = GetSpellInfo(spellID)
		icon = tex
	end
	if not icon and GetSpellTexture then
		icon = GetSpellTexture(spellID)
	end
	return icon
end

local DMG_PHYSICAL = SCHOOL_MASK_PHYSICAL or 0x1
local DMG_HOLY = SCHOOL_MASK_HOLY or 0x2
local DMG_FIRE = SCHOOL_MASK_FIRE or 0x4
local DMG_NATURE = SCHOOL_MASK_NATURE or 0x8
local DMG_FROST = SCHOOL_MASK_FROST or 0x10
local DMG_SHADOW = SCHOOL_MASK_SHADOW or 0x20
local DMG_ARCANE = SCHOOL_MASK_ARCANE or 0x40

local UNIT_GUARDIAN = COMBATLOG_OBJECT_TYPE_GUARDIAN or 0x2000
local UNIT_PET = COMBATLOG_OBJECT_TYPE_PET or 0x1000
local UNIT_MINE = COMBATLOG_OBJECT_AFFILIATION_MINE or 0x1

if not C_Timer then
	C_Timer = {}
	local host = CreateFrame("Frame")
	local queue = {}
	host:SetScript("OnUpdate", function()
		local now = GetTime()
		for h, d in pairs(queue) do
			if now >= d.when then
				queue[h] = nil
				d.cb()
			end
		end
	end)
	function C_Timer.NewTimer(delay, callback)
		local h = { when = GetTime() + delay, cb = callback }
		queue[h] = h
		h.Cancel = function() queue[h] = nil end
		return h
	end
	function C_Timer.After(delay, callback) C_Timer.NewTimer(delay, callback) end
end

-----------------------
-- COLORS --
-----------------------
local DamageColors = {
	[DMG_PHYSICAL] = "FFFF00",
	[DMG_HOLY] = "FFE680",
	[DMG_FIRE] = "FF8000",
	[DMG_NATURE] = "4DFF4D",
	[DMG_FROST] = "80FFFF",
	[DMG_SHADOW] = "8080FF",
	[DMG_ARCANE] = "FF80FF",
	["melee"] = "FFFFFF",
	["pet"] = "CC8400",
}

local AvoidText = {
	ABSORB = "Absorbed", BLOCK = "Blocked", DEFLECT = "Deflected",
	DODGE = "Dodged", EVADE = "Evaded", IMMUNE = "Immune",
	MISS = "Missed", PARRY = "Parried", REFLECT = "Reflected", RESIST = "Resisted",
}

-----------------------
-- DEFAULTS --
-----------------------
local Defaults = {
	global = {
		enabled = true,
		textSize = 22,
		textFont = "Friz Quadrata TT",
		textOutline = "OUTLINE",
		displayIcon = true,
		iconScale = 1.0,
		iconPosition = "RIGHT",
		useSchoolColor = true,
		fallbackColor = "FFFF00",
		critMultiplier = 1.4,
		style = "fountain",
		duration = 1.0,
		selfDamage = false,
		showPetDamage = true,
		minDamage = 0,
		posX = 0,
		posY = 0,
		xSpacing = 1.0,
		autoSwitch = true,
		truncateNumbers = true,
		critExplode = true,
		critExplodeScale = 2.8,
		critShakeIntensity = 100,
		critHoldTime = 0.85,
		critSoundEnabled = true,
		critSoundChoice = 1,
		killSoundEnabled = false,
		killSoundChoice = 1,
		killSoundVolume = 100,
	}
}

-----------------------
-- KILL SOUNDS --
-----------------------
-- Sounds are either WoW built-in IDs (number) or bundled file paths (string)
local SOUND_PATH = "Interface\\AddOns\\BlizzSCT\\Sounds\\"

local KILL_SOUND_OPTIONS = {
	-- =========================================================================
	-- BUNDLED SOUNDS (from Sounds folder)
	-- =========================================================================
	{ name = "Shotgun",                   sound = SOUND_PATH .. "Shotgun.ogg" },
	{ name = "Heavy Sniper Shot",         sound = SOUND_PATH .. "heavy-sniper-shot.mp3" },
	{ name = "Shotgun Blast (Jim Rogers)", sound = SOUND_PATH .. "shotgun_blast-jim_rogers-1914772763.mp3" },
	{ name = "Shotgun Mossberg 590",      sound = SOUND_PATH .. "shotgun-mossberg590-ra_the_sun_god-451502290.mp3" },
	{ name = "Shotgun Single",            sound = SOUND_PATH .. "shotgun-single.mp3" },
	{ name = "Shotgun Blast",             sound = SOUND_PATH .. "snd-shotgun_blast.mp3" },
	{ name = "Air Horn",                  sound = SOUND_PATH .. "AirHorn.ogg" },
	{ name = "Blast",                     sound = SOUND_PATH .. "Blast.ogg" },
	{ name = "Batman Punch",              sound = SOUND_PATH .. "BatmanPunch.ogg" },
	{ name = "Sharp Punch",               sound = SOUND_PATH .. "SharpPunch.ogg" },
	{ name = "Sword Echo",                sound = SOUND_PATH .. "swordecho.ogg" },
	{ name = "Throw Knife",               sound = SOUND_PATH .. "throwknife.ogg" },
	{ name = "Arrow Swoosh",              sound = SOUND_PATH .. "Arrow_Swoosh.ogg" },
	{ name = "Fireball",                  sound = SOUND_PATH .. "Fireball.ogg" },
	{ name = "Electric Spark",            sound = SOUND_PATH .. "ESPARK1.ogg" },
	{ name = "Thunder",                   sound = SOUND_PATH .. "thunder.ogg" },
	{ name = "Rocket",                    sound = SOUND_PATH .. "rocket.ogg" },
	{ name = "Aggro",                     sound = SOUND_PATH .. "aggro.ogg" },
	{ name = "Sonar",                     sound = SOUND_PATH .. "sonar.ogg" },
	{ name = "Warning Siren",             sound = SOUND_PATH .. "WarningSiren.ogg" },
	{ name = "Boxing Arena",              sound = SOUND_PATH .. "BoxingArenaSound.ogg" },
	{ name = "Tada Fanfare",              sound = SOUND_PATH .. "TadaFanfare.ogg" },
	{ name = "Applause",                  sound = SOUND_PATH .. "Applause.ogg" },
	{ name = "Ka-ching",                  sound = SOUND_PATH .. "kaching.ogg" },
	{ name = "Drums",                     sound = SOUND_PATH .. "Drums.ogg" },
	{ name = "Synth Chord",               sound = SOUND_PATH .. "SynthChord.ogg" },
	{ name = "Temple Bell",               sound = SOUND_PATH .. "TempleBellHuge.ogg" },
	{ name = "Chimes",                    sound = SOUND_PATH .. "chimes.ogg" },
	{ name = "Xylophone",                 sound = SOUND_PATH .. "Xylophone.ogg" },
	{ name = "Acoustic Guitar",           sound = SOUND_PATH .. "AcousticGuitar.ogg" },
	{ name = "Roaring Lion",              sound = SOUND_PATH .. "RoaringLion.ogg" },
	{ name = "Wolf Howl",                 sound = SOUND_PATH .. "wolf5.ogg" },
	{ name = "Bear Growl",                sound = SOUND_PATH .. "bear_polar.ogg" },
	{ name = "Panther",                   sound = SOUND_PATH .. "panther1.ogg" },
	{ name = "Hyena",                     sound = SOUND_PATH .. "hyena.ogg" },
	{ name = "Dragon (Snake)",            sound = SOUND_PATH .. "snakeatt.ogg" },
	{ name = "Evil Laugh",                sound = SOUND_PATH .. "wickedmalelaugh1.ogg" },
	{ name = "Wilhelm Scream",            sound = SOUND_PATH .. "wilhelm.ogg" },
	{ name = "Woman Laugh",               sound = SOUND_PATH .. "wlaugh.ogg" },
	{ name = "Yeehaw",                    sound = SOUND_PATH .. "yeehaw.ogg" },
	{ name = "Gasp",                      sound = SOUND_PATH .. "Gasp.ogg" },
	{ name = "Oh No",                     sound = SOUND_PATH .. "OhNo.ogg" },
	{ name = "Idiot",                     sound = SOUND_PATH .. "Idiot.ogg" },
	{ name = "Boss",                      sound = SOUND_PATH .. "Boss.ogg" },
	{ name = "Adds",                      sound = SOUND_PATH .. "Adds.ogg" },
	{ name = "Taunt",                     sound = SOUND_PATH .. "Taunt.ogg" },
	{ name = "Stack",                     sound = SOUND_PATH .. "Stack.ogg" },
	{ name = "Spread",                    sound = SOUND_PATH .. "Spread.ogg" },
	{ name = "Run Away",                  sound = SOUND_PATH .. "RunAway.ogg" },
	{ name = "Focus",                     sound = SOUND_PATH .. "Focus.ogg" },
	{ name = "Empowered",                 sound = SOUND_PATH .. "Empowered.ogg" },
	{ name = "Portal",                    sound = SOUND_PATH .. "Portal.ogg" },
	{ name = "Next",                      sound = SOUND_PATH .. "Next.ogg" },
	{ name = "Left",                      sound = SOUND_PATH .. "Left.ogg" },
	{ name = "Right",                     sound = SOUND_PATH .. "Right.ogg" },
	{ name = "Ship Whistle",              sound = SOUND_PATH .. "shipswhistle.ogg" },
	{ name = "Bike Horn",                 sound = SOUND_PATH .. "BikeHorn.ogg" },
	{ name = "Phone Ringing",             sound = SOUND_PATH .. "RingingPhone.ogg" },
	{ name = "Error Beep",                sound = SOUND_PATH .. "ErrorBeep.ogg" },
	{ name = "Robot Blip",                sound = SOUND_PATH .. "RobotBlip.ogg" },
	{ name = "Switch",                    sound = SOUND_PATH .. "Switch.ogg" },
	{ name = "Water Drop",                sound = SOUND_PATH .. "WaterDrop.ogg" },
	{ name = "Splash",                    sound = SOUND_PATH .. "splash.ogg" },
	{ name = "Torch",                     sound = SOUND_PATH .. "Torch.ogg" },
	{ name = "Hurricane",                 sound = SOUND_PATH .. "hurricane.ogg" },
	{ name = "Rain",                      sound = SOUND_PATH .. "rainroof.ogg" },
	{ name = "Double Whoosh",             sound = SOUND_PATH .. "DoubleWhoosh.ogg" },
	{ name = "Heartbeat",                 sound = SOUND_PATH .. "heartbeat.ogg" },
	{ name = "Cat Meow",                  sound = SOUND_PATH .. "CatMeow2.ogg" },
	{ name = "Kitten Meow",               sound = SOUND_PATH .. "KittenMeow.ogg" },
	{ name = "Cow Mooing",                sound = SOUND_PATH .. "CowMooing.ogg" },
	{ name = "Sheep Bleat",               sound = SOUND_PATH .. "SheepBleat.ogg" },
	{ name = "Goat Bleat",                sound = SOUND_PATH .. "GoatBleating.ogg" },
	{ name = "Chicken Alarm",             sound = SOUND_PATH .. "ChickenAlarm.ogg" },
	{ name = "Rooster",                   sound = SOUND_PATH .. "RoosterChickenCalls.ogg" },
	{ name = "Squeaky Pig",               sound = SOUND_PATH .. "Squeakypig.ogg" },
	{ name = "Squeaky Toy",               sound = SOUND_PATH .. "SqueakyToyShort.ogg" },
	{ name = "Banana Slip",               sound = SOUND_PATH .. "BananaPeelSlip.ogg" },
	{ name = "Cartoon Walking",           sound = SOUND_PATH .. "CartoonWalking.ogg" },
	{ name = "Cartoon Voice",             sound = SOUND_PATH .. "CartoonVoiceBaritone.ogg" },
	{ name = "Big Kiss",                  sound = SOUND_PATH .. "bigkiss.ogg" },
	{ name = "Burp",                      sound = SOUND_PATH .. "burp4.ogg" },
	{ name = "Hiccup",                    sound = SOUND_PATH .. "hic3.ogg" },
	{ name = "Sneeze",                    sound = SOUND_PATH .. "sneeze.ogg" },
	{ name = "Cookie",                    sound = SOUND_PATH .. "cookie.ogg" },
	{ name = "Bam",                       sound = SOUND_PATH .. "bam.ogg" },
	{ name = "Bite",                      sound = SOUND_PATH .. "BITE.ogg" },
	{ name = "Punch",                     sound = SOUND_PATH .. "PUNCH.ogg" },
	{ name = "Shot",                      sound = SOUND_PATH .. "shot.ogg" },
	{ name = "Huh?",                      sound = SOUND_PATH .. "huh_1.ogg" },
	{ name = "Moan",                      sound = SOUND_PATH .. "moan.ogg" },
	{ name = "Chant",                     sound = SOUND_PATH .. "chant2.ogg" },
	{ name = "Glass Break",               sound = SOUND_PATH .. "Glass.mp3" },
	{ name = "Brass",                     sound = SOUND_PATH .. "Brass.mp3" },
	-- Raid markers
	{ name = "Skull",                     sound = SOUND_PATH .. "Skull.ogg" },
	{ name = "Cross",                     sound = SOUND_PATH .. "Cross.ogg" },
	{ name = "Square",                    sound = SOUND_PATH .. "Square.ogg" },
	{ name = "Moon",                      sound = SOUND_PATH .. "Moon.ogg" },
	{ name = "Triangle",                  sound = SOUND_PATH .. "Triangle.ogg" },
	{ name = "Diamond",                   sound = SOUND_PATH .. "Diamond.ogg" },
	{ name = "Circle",                    sound = SOUND_PATH .. "Circle.ogg" },
	{ name = "Star",                      sound = SOUND_PATH .. "Star.ogg" },
	
	-- =========================================================================
	-- WOW BUILT-IN SOUNDS (Sound Kit IDs)
	-- =========================================================================
	{ name = "WoW: Raid Warning",         sound = 8959 },
	{ name = "WoW: Ready Check",          sound = 8960 },
	{ name = "WoW: PvP Victory",          sound = 8454 },
	{ name = "WoW: Quest Complete",       sound = 878 },
	{ name = "WoW: Level Up",             sound = 888 },
	{ name = "WoW: Achievement",          sound = 12891 },
	{ name = "WoW: Loot Epic",            sound = 10083 },
	{ name = "WoW: Dragon Roar",          sound = 12496 },
	{ name = "WoW: War Horn",             sound = 8574 },
	{ name = "WoW: Gong",                 sound = 6856 },
}

-- Helper function to play a kill sound by index
local function PlayKillSound(soundIndex)
	if not soundIndex or soundIndex < 1 or soundIndex > #KILL_SOUND_OPTIONS then
		soundIndex = 1
	end
	
	local cfg = SCT.db and SCT.db.global
	local volume = cfg and cfg.killSoundVolume or 100
	-- Volume is stored as 0-100, but WoW's PlaySound/PlaySoundFile don't support direct volume control
	-- The volume setting is stored for user preference and future use
	-- Users can adjust SFX volume in WoW's sound settings to control kill sound volume
	
	local soundData = KILL_SOUND_OPTIONS[soundIndex]
	if soundData and soundData.sound then
		if type(soundData.sound) == "number" then
			pcall(PlaySound, soundData.sound, "SFX")
		elseif PlaySoundFile then
			pcall(PlaySoundFile, soundData.sound, "SFX")
		end
	else
		pcall(PlaySound, 8959, "SFX")
	end
end

-- Build dropdown values table
local KillSoundLabels = {}
for i, soundData in ipairs(KILL_SOUND_OPTIONS) do
	KillSoundLabels[i] = soundData.name
end

-----------------------
-- CRIT SOUNDS --
-----------------------
local CRIT_SOUND_OPTIONS = {
	-- =========================================================================
	-- WOW BUILT-IN SOUNDS (SoundKit IDs - work on any WoW installation)
	-- These are the sounds commonly used in WeakAuras for proc/alert feedback
	-- =========================================================================
	{ name = "WoW: Heavy Weapon Crit",         sound = 238 },
	{ name = "WoW: Power Aura Proc",           sound = 23287 },
	{ name = "WoW: Raid Warning",              sound = 8959 },
	{ name = "WoW: Raid Boss Whisper",          sound = 37666 },
	{ name = "WoW: Raid Boss Emote",            sound = 12197 },
	{ name = "WoW: Ready Check",               sound = 8960 },
	{ name = "WoW: PvP Queue",                 sound = 8458 },
	{ name = "WoW: PvP Through Queue",         sound = 8459 },
	{ name = "WoW: Aggro Warning",             sound = 873 },
	{ name = "WoW: Quest Complete",            sound = 878 },
	{ name = "WoW: Level Up",                  sound = 888 },
	{ name = "WoW: Achievement",               sound = 12891 },
	{ name = "WoW: Loot Epic",                 sound = 10083 },
	{ name = "WoW: Map Ping",                  sound = 3175 },
	{ name = "WoW: Whisper",                   sound = 3081 },
	{ name = "WoW: Gong",                      sound = 6856 },
	{ name = "WoW: War Horn",                  sound = 8574 },
	{ name = "WoW: Dragon Roar",               sound = 12496 },
	{ name = "WoW: PvP Victory",               sound = 8454 },
	{ name = "WoW: Loss of Control",            sound = 34468 },
	{ name = "WoW: Jewelcrafting Finalize",     sound = 10590 },
	{ name = "WoW: Fishing Reel In",            sound = 3407 },

	-- =========================================================================
	-- BUNDLED SOUNDS (from addon Sounds folder)
	-- Short punchy impact sounds ideal for crit feedback
	-- =========================================================================
	{ name = "Sharp Punch",                    sound = SOUND_PATH .. "SharpPunch.ogg" },
	{ name = "Batman Punch",                   sound = SOUND_PATH .. "BatmanPunch.ogg" },
	{ name = "Blast",                          sound = SOUND_PATH .. "Blast.ogg" },
	{ name = "Punch",                          sound = SOUND_PATH .. "PUNCH.ogg" },
	{ name = "Bam",                            sound = SOUND_PATH .. "bam.ogg" },
	{ name = "Sword Echo",                     sound = SOUND_PATH .. "swordecho.ogg" },
	{ name = "Bite",                           sound = SOUND_PATH .. "BITE.ogg" },
	{ name = "Shot",                           sound = SOUND_PATH .. "shot.ogg" },
	{ name = "Throw Knife",                    sound = SOUND_PATH .. "throwknife.ogg" },
	{ name = "Double Whoosh",                  sound = SOUND_PATH .. "DoubleWhoosh.ogg" },
	{ name = "Electric Spark",                 sound = SOUND_PATH .. "ESPARK1.ogg" },
	{ name = "Arrow Swoosh",                   sound = SOUND_PATH .. "Arrow_Swoosh.ogg" },
	{ name = "Glass Break",                    sound = SOUND_PATH .. "Glass.mp3" },
	{ name = "Brass",                          sound = SOUND_PATH .. "Brass.mp3" },
	{ name = "Fireball",                       sound = SOUND_PATH .. "Fireball.ogg" },
	{ name = "Thunder",                        sound = SOUND_PATH .. "thunder.ogg" },
	{ name = "Rocket",                         sound = SOUND_PATH .. "rocket.ogg" },
	{ name = "Shotgun",                        sound = SOUND_PATH .. "Shotgun.ogg" },
	{ name = "Synth Chord",                    sound = SOUND_PATH .. "SynthChord.ogg" },
	{ name = "Temple Bell",                    sound = SOUND_PATH .. "TempleBellHuge.ogg" },
	{ name = "Boxing Arena",                   sound = SOUND_PATH .. "BoxingArenaSound.ogg" },
	{ name = "Air Horn",                       sound = SOUND_PATH .. "AirHorn.ogg" },
}

local CritSoundLabels = {}
for i, soundData in ipairs(CRIT_SOUND_OPTIONS) do
	CritSoundLabels[i] = soundData.name
end

local lastCritSoundTime = 0
local CRIT_SOUND_COOLDOWN = 0.08

local function PlayCritSound(soundIndex)
	local now = GetTime()
	if now - lastCritSoundTime < CRIT_SOUND_COOLDOWN then return end
	lastCritSoundTime = now

	if not soundIndex or soundIndex < 1 or soundIndex > #CRIT_SOUND_OPTIONS then
		soundIndex = 1
	end
	local soundData = CRIT_SOUND_OPTIONS[soundIndex]
	if soundData and soundData.sound then
		if type(soundData.sound) == "number" then
			pcall(PlaySound, soundData.sound, "SFX")
		elseif PlaySoundFile then
			pcall(PlaySoundFile, soundData.sound, "SFX")
		end
	end
end

-----------------------
-- STATE --
-----------------------
local playerID
local nameplateToGUID = {}
local guidToNameplate = {}
local textPool = {}
local liveTexts = {}
local alternator = 1

-----------------------
-- HELPERS --
-----------------------
local function HexFromRGB(r, g, b)
	return string_format("%02X%02X%02X", r * 255, g * 255, b * 255)
end

local function RGBFromHex(hex)
	return tonumber(string_sub(hex, 1, 2), 16) / 255,
	       tonumber(string_sub(hex, 3, 4), 16) / 255,
	       tonumber(string_sub(hex, 5, 6), 16) / 255, 1
end

local function FormatNumber(n)
	-- Midnight 12.0+: If value is a secret, we can still use string.format
	local isSecret = issecretvalue and issecretvalue(n)
	
	-- Check if truncation is enabled (default to true if setting doesn't exist)
	local shouldTruncate = true
	if SCT.db and SCT.db.global then
		-- Explicitly check for false, since nil should default to true
		if SCT.db.global.truncateNumbers == false then
			shouldTruncate = false
		end
	end
	
	-- For secret values we can't do arithmetic, so just format as-is
	if isSecret then
		-- string.format works with secrets in Midnight
		return string_format("%s", n)
	end
	
	if shouldTruncate then
		-- Format: 1000 = 1.0k, 1149 = 1.1k, 15000 = 15.0k, 1500000 = 1.5m
		if n >= 1000000 then
			return string_format("%.1fm", n / 1000000)
		elseif n >= 1000 then
			return string_format("%.1fk", n / 1000)
		end
	end
	
	return tostring(n)
end

local function GetFontPath()
	local p = MediaLib:Fetch("font", SCT.db.global.textFont)
	return p or "Fonts\\FRIZQT__.TTF"
end

-----------------------
-- TEXT POOL --
-----------------------
local textCounter = 0

local function GetText()
	local obj
	if #textPool > 0 then
		obj = table_remove(textPool)
	else
		textCounter = textCounter + 1
		local frame = CreateFrame("Frame", nil, UIParent)
		frame:SetFrameStrata("HIGH")
		frame:SetFrameLevel(textCounter)
		obj = frame:CreateFontString(nil, "OVERLAY")
		obj:SetParent(frame)
		obj.frame = frame
	end
	local outline = SCT.db and SCT.db.global and SCT.db.global.textOutline
	if outline == nil then outline = "OUTLINE" end
	obj:SetFont(GetFontPath(), 16, outline)
	obj:SetAlpha(1)
	obj:SetText("")
	obj:Show()
	return obj
end

local function RecycleText(obj)
	obj:SetAlpha(0)
	obj:Hide()
	obj:ClearAllPoints()
	obj.progress = nil
	obj.totalTime = nil
	obj.startAt = nil
	obj.animType = nil
	obj.target = nil
	obj.curveX = nil
	obj.curveTop = nil
	obj.curveBottom = nil
	obj.dropX = nil
	obj.dropY = nil
	obj.dropDist = nil
	obj.height = nil
	obj.critical = nil
	obj.randX = nil
	obj.randY = nil
	obj.diagDir = nil
	obj.spiralStart = nil
	if obj.frame then obj.frame:SetScale(1) end
	if obj.iconTex then
		obj.iconTex:Hide()
		obj.iconTex:ClearAllPoints()
	end
	liveTexts[obj] = nil
	table_insert(textPool, obj)
end

-----------------------
-- MOVEMENT --
-----------------------
local MOVE_DISTANCE = 75
local CURVE_X_MIN, CURVE_X_MAX = 50, 150
local CURVE_TOP_MIN, CURVE_TOP_MAX = 10, 50
local CURVE_BOT_MIN, CURVE_BOT_MAX = 10, 50
local DROP_X_RANGE = 75
local DROP_Y_MIN, DROP_Y_MAX = 50, 100
local DIAGONAL_DIST = 80
local SHAKE_INTENSITY = 8
local SHAKE_FREQ = 25
local SPIRAL_RADIUS = 60
local SPIRAL_ROTATIONS = 1.5

local function LinearMove(pct, dist)
	return 0, EaseLib.InQuad(pct, 0, dist, 1)
end

local function CurvedMove(pct, xDist, top, bot)
	-- Horizontal: Blizzard-style ease-in drift (1 - cos pattern)
	-- Text starts centered, slowly drifts outward, then picks up speed
	local x = (1 - math_cos(pct * math_pi * 0.5)) * xDist
	-- Vertical: parabolic arc (natural fountain trajectory)
	local a = 4 * top - 2 * bot
	local b = 4 * top - bot
	local y = -a * pct * pct + b * pct
	return x, y
end

local function UpdateLoop()
	local now = GetTime()
	local hasActive = false
	if not SCT.db then return end
	local cfg = SCT.db.global
	if not cfg then return end
	local posX, posY = cfg.posX or 0, cfg.posY or 0

	for obj in pairs(liveTexts) do
		hasActive = true
		if not obj.startAt or not obj.totalTime or obj.totalTime <= 0 then
			RecycleText(obj)
		else
		local pct = (now - obj.startAt) / obj.totalTime
		if pct >= 1 then
			RecycleText(obj)
		else
			local mp = pct
			local isCritExploding = obj.critical and cfg.critExplode and obj.frame
			local critShakeX, critShakeY = 0, 0
			if isCritExploding then
				local elapsed = now - obj.startAt
				local peak = cfg.critExplodeScale or 2.8
				local HOLD_TIME  = cfg.critHoldTime or 0.85

				local SLAM_IN    = 0.02
				local RECOIL_END = 0.10
				local BOUNCE_END = math_min(0.35, HOLD_TIME * 0.41)
				local PUMP1_AT   = HOLD_TIME * 0.50
				local PUMP2_AT   = HOLD_TIME * 0.68
				local PUMP_DUR   = 0.08

				-- PHASE 1: SLAM IN - explode from 200% of peak down to peak
				if elapsed < SLAM_IN then
					local t = elapsed / SLAM_IN
					obj.frame:SetScale(peak * (2.0 - 1.0 * t * t))
				-- PHASE 2: RECOIL - violent squash below 1.0 (hit-the-wall effect)
				elseif elapsed < RECOIL_END then
					local t = (elapsed - SLAM_IN) / (RECOIL_END - SLAM_IN)
					local squash = 0.55
					obj.frame:SetScale(peak + (squash - peak) * t * t)
				-- PHASE 3: ELASTIC BOUNCE - snap back from squash with 3 oscillations
				elseif elapsed < BOUNCE_END then
					local t = (elapsed - RECOIL_END) / (BOUNCE_END - RECOIL_END)
					local envelope = 2 ^ (-7.0 * t)
					local bounce = math_cos(t * math_pi * 6)
					local scale = 1.0 + (peak * 0.5) * envelope * bounce
					obj.frame:SetScale(math_max(0.5, scale))
				-- PHASE 4: HEARTBEAT DOUBLE-PUMP during hold
				elseif elapsed < PUMP1_AT + PUMP_DUR and elapsed >= PUMP1_AT then
					local t = (elapsed - PUMP1_AT) / PUMP_DUR
					local pump = math_sin(t * math_pi) * 0.15
					obj.frame:SetScale(1.0 + pump)
				elseif elapsed < PUMP2_AT + PUMP_DUR and elapsed >= PUMP2_AT then
					local t = (elapsed - PUMP2_AT) / PUMP_DUR
					local pump = math_sin(t * math_pi) * 0.10
					obj.frame:SetScale(1.0 + pump)
				else
					obj.frame:SetScale(1)
				end

				local shakeMul = (cfg.critShakeIntensity or 100) / 100
				if shakeMul > 0 and elapsed < 0.50 then
					local decay = (1 - elapsed / 0.50)
					decay = decay * decay * decay
					local intensity = decay * 22 * shakeMul
					-- Primary shake: fast jagged motion
					local s1 = math_sin(elapsed * 130)
					local s2 = math_cos(elapsed * 83) * 0.6
					local s3 = math_sin(elapsed * 47) * 0.3
					critShakeX = (s1 + s2 + s3) * intensity
					critShakeY = (math_cos(elapsed * 110) + math_sin(elapsed * 61) * 0.5) * intensity * 0.8
					if elapsed < 0.06 then
						local jt = elapsed / 0.06
						local snap = 30 * shakeMul * (1 - jt * jt * jt)
						critShakeX = critShakeX + snap * 0.7
						critShakeY = critShakeY - snap
					elseif elapsed < 0.20 then
						local jt = (elapsed - 0.06) / 0.14
						critShakeY = critShakeY - 14 * shakeMul * (1 - jt * jt)
					end
				end

				local holdPct = HOLD_TIME / obj.totalTime
				if pct < holdPct then
					mp = 0
				else
					mp = (pct - holdPct) / (1 - holdPct)
				end
			end

			local dx, dy = 0, 0
			local animType = obj.animType

			-- Fountain scale pop: original WoW-style text materialization
			-- Numbers appear slightly small and quickly grow to full size
			if animType == "fountain" and not isCritExploding and obj.frame then
				local elapsed = now - obj.startAt
				local FOUNTAIN_POP = 0.08 -- 80ms pop
				if elapsed < FOUNTAIN_POP then
					obj.frame:SetScale(0.7 + 0.3 * (elapsed / FOUNTAIN_POP))
				end
			end

			if animType == "rise" then
				dx, dy = LinearMove(mp, MOVE_DISTANCE)
			elseif animType == "fall" then
				dx, dy = LinearMove(mp, -MOVE_DISTANCE)
			elseif animType == "fountain" then
				dx, dy = CurvedMove(mp, obj.curveX, obj.curveTop, obj.curveBottom)
			elseif animType == "rain" then
				_, dy = LinearMove(mp, -obj.dropDist)
				dx = obj.dropX
				dy = dy + obj.dropY
			elseif animType == "diagonal" then
				local dist = EaseLib.OutQuad(mp, 0, DIAGONAL_DIST, 1)
				dx = obj.diagDir * dist * 0.7
				dy = dist
			elseif animType == "shake" then
				local shake = (1 - mp) * SHAKE_INTENSITY
				dx = math_sin(mp * SHAKE_FREQ) * shake
				dy = EaseLib.OutQuad(mp, 0, 20, 1) + math_cos(mp * SHAKE_FREQ * 1.3) * shake * 0.5
			elseif animType == "spiral" then
				local angle = mp * math_pi * 2 * SPIRAL_ROTATIONS + obj.spiralStart
				local radius = EaseLib.OutQuad(mp, 0, SPIRAL_RADIUS, 1)
				dx = math_cos(angle) * radius
				dy = math_sin(angle) * radius + (mp * 30)
			end

			local alpha
			if isCritExploding then
				local alphaHold = cfg.critHoldTime or 0.85
				local holdPct = alphaHold / obj.totalTime
				if pct < holdPct then
					alpha = 1.0
				else
					local fadePct = (pct - holdPct) / (1 - holdPct)
					alpha = EaseLib.InExpo(fadePct, 1, -1, 1)
				end
			elseif animType == "fountain" then
				-- Blizzard-style alpha: numbers stay readable for longer,
				-- then fade out faster at the end (like original WoW's
				-- separate FADEOUT_TIME vs SCROLLSPEED)
				local FADE_START = 0.35
				if pct < FADE_START then
					alpha = 1.0
				else
					local fadePct = (pct - FADE_START) / (1 - FADE_START)
					alpha = EaseLib.InExpo(fadePct, 1, -1, 1)
				end
			else
				alpha = EaseLib.InExpo(pct, 1, -1, 1)
			end
			alpha = math_max(0, math_min(1, alpha))
			obj:SetAlpha(alpha)
			if obj.iconTex and obj.iconTex:IsShown() then
				obj.iconTex:SetAlpha(alpha)
			end

			local target = obj.target
			local targetVisible = false
			if target and target ~= UIParent then
				local ok, shown = pcall(target.IsShown, target)
				targetVisible = ok and shown
			end

			if targetVisible then
				local ok = pcall(obj.SetPoint, obj, "CENTER", target, "CENTER",
					posX + dx + (obj.randX or 0) + critShakeX,
					posY + dy + (obj.randY or 0) + critShakeY)
				if not ok then
					obj.target = UIParent
					obj:ClearAllPoints()
					obj:SetPoint("CENTER", UIParent, "CENTER",
						posX + dx + (obj.randX or 0) + critShakeX,
						posY + dy + (obj.randY or 0) + critShakeY)
				end
			elseif target == UIParent then
				obj:SetPoint("CENTER", UIParent, "CENTER",
					posX + dx + (obj.randX or 0) + critShakeX,
					posY + dy + (obj.randY or 0) + critShakeY)
			else
				local ok, cx, cy = pcall(obj.GetCenter, obj)
				if ok and cx and cy then
					obj.target = UIParent
					obj:ClearAllPoints()
					obj:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
				else
					RecycleText(obj)
				end
			end
		end
		end -- nil guard else
	end
	if not hasActive then
		SCT.mainFrame:SetScript("OnUpdate", nil)
	end
end

local function StartAnimation(obj, anchor, time, anim)
	obj.animType = anim or "fountain"
	obj.totalTime = time
	obj.startAt = GetTime()
	obj.target = anchor == "player" and UIParent or anchor
	obj.randX = math_random(-10, 10)
	obj.randY = math_random(-5, 5)

	if anim == "rise" or anim == "fall" then
		-- simple vertical
	elseif anim == "fountain" then
		obj.curveTop = math_random(CURVE_TOP_MIN, CURVE_TOP_MAX)
		obj.curveBottom = -math_random(CURVE_BOT_MIN, CURVE_BOT_MAX)
		local spacing = SCT.db.global.xSpacing or 1.0
		obj.curveX = alternator * math_random(CURVE_X_MIN, CURVE_X_MAX) * spacing
		alternator = -alternator
	elseif anim == "rain" then
		obj.dropDist = math_random(DROP_Y_MIN, DROP_Y_MAX)
		obj.dropX = math_random(-DROP_X_RANGE, DROP_X_RANGE)
		obj.dropY = -math_random(5, 15)
	elseif anim == "diagonal" then
		obj.diagDir = alternator
		alternator = -alternator
	elseif anim == "shake" then
		-- no special init needed, uses time-based calculation
	elseif anim == "spiral" then
		obj.spiralStart = math_random() * math_pi * 2 -- random starting angle
	end

	liveTexts[obj] = true
	if not SCT.mainFrame:GetScript("OnUpdate") then
		SCT.mainFrame:SetScript("OnUpdate", UpdateLoop)
	end
end

-----------------------
-- RENDERING --
-----------------------
local function ApplyColor(text, school, crit)
	local hex
	if SCT.db.global.useSchoolColor and school and DamageColors[school] then
		hex = DamageColors[school]
	else
		hex = SCT.db.global.fallbackColor
	end
	return "|cFF" .. hex .. text .. "|r"
end

local function RenderNumber(plate, value, school, crit, spell, isAvoid)
	if not SCT.db then return end
	local cfg = SCT.db.global
	if not cfg then return end
	local anchor = plate
	if plate == "player" then anchor = UIParent end
	if not anchor then return end

	local obj = GetText()
	local size = cfg.textSize or 22
	if crit and not isAvoid then
		size = size * cfg.critMultiplier
	end
	size = math_max(8, size)

	local output
	if isAvoid then
		output = ApplyColor(value, nil, false)
	else
		output = ApplyColor(FormatNumber(value), school, crit)
	end

	local outlineVal = cfg.textOutline
	if outlineVal == nil then outlineVal = "OUTLINE" end
	obj:SetFont(GetFontPath(), size, outlineVal)
	obj:SetText(output)
	obj.height = obj:GetStringHeight()
	if obj.height <= 0 then obj.height = size end
	obj.critical = crit

	if cfg.displayIcon and spell and not isAvoid then
		local tex = GetIcon(spell)
		if tex then
			if not obj.iconTex then
				obj.iconTex = obj.frame:CreateTexture(nil, "OVERLAY")
			end
			obj.iconTex:SetTexture(tex)
			obj.iconTex:SetSize(size * cfg.iconScale, size * cfg.iconScale)
			obj.iconTex:ClearAllPoints()
			if cfg.iconPosition == "LEFT" then
				obj.iconTex:SetPoint("RIGHT", obj, "LEFT", -2, 0)
			else
				obj.iconTex:SetPoint("LEFT", obj, "RIGHT", 2, 0)
			end
			obj.iconTex:SetAlpha(1)
			obj.iconTex:Show()
		end
	end

	-- Crit sound: plays automatically with crit explode
	if crit and not isAvoid and cfg.critExplode and cfg.critSoundEnabled then
		PlayCritSound(cfg.critSoundChoice)
	end

	local anim = cfg.style
	if anim == "none" then anim = "fountain" end
	StartAnimation(obj, anchor, cfg.duration, anim)
end

-----------------------
-- COMBAT PARSING --
-----------------------
-- Helper to safely check if a value is usable (not a secret in Midnight)
local function IsValueAccessible(val)
	-- If no secret value functions exist (pre-Midnight), always accessible
	if not issecretvalue then return true end
	
	-- Check if value is a secret
	if not issecretvalue(val) then return true end
	
	-- Value is secret - check if we can access it (untainted code can access secrets)
	if canaccessvalue then
		return canaccessvalue(val)
	end
	
	-- If canaccessvalue doesn't exist but issecretvalue does, be conservative
	return false
end

-- Helper to safely check if we can do arithmetic on a value
local function CanDoArithmetic(val)
	-- Midnight 12.0+: Tainted code cannot do arithmetic on secret values
	if issecretvalue and issecretvalue(val) then
		-- Check if we have untainted access
		if canaccessvalue and canaccessvalue(val) then
			return true
		end
		return false
	end
	return true
end

local function OnCombatEvent(_, evt, _, srcGUID, _, srcFlags, _, dstGUID, _, _, _, ...)
	if not SCT.db then return end
	local cfg = SCT.db.global
	if not cfg or not cfg.enabled then return end
	
	-- Midnight 12.0+: Bail out if core values are secrets we can't access
	if not IsValueAccessible(srcGUID) or not IsValueAccessible(dstGUID) or not IsValueAccessible(evt) then
		return
	end

	if cfg.selfDamage and dstGUID == playerID then
		if string_find(evt, "_DAMAGE") then
			local spell, _, _, amt, _, school, _, _, _, crit
			if string_find(evt, "SWING") then
				amt, _, school, _, _, _, crit = ...
				school = "melee"
			elseif string_find(evt, "SPELL") or string_find(evt, "RANGE") then
				spell, _, _, amt, _, school, _, _, _, crit = ...
			else
				return
			end
			if amt then
				-- Handle secret values properly
				if CanDoArithmetic(amt) then
					if amt > 0 then
						RenderNumber("player", amt, school, crit, spell, false)
					end
				else
					-- Secret value - display anyway (can't filter by amount)
					RenderNumber("player", amt, school, crit, spell, false)
				end
			end
		end
		return
	end

	local fromPlayer = srcGUID == playerID
	local fromPet = not fromPlayer and srcFlags
		and bit_band(srcFlags, UNIT_MINE) > 0
		and (bit_band(srcFlags, UNIT_PET) > 0 or bit_band(srcFlags, UNIT_GUARDIAN) > 0)

	if not fromPlayer and not fromPet then return end
	if fromPet and cfg.showPetDamage == false then return end

	local unit = guidToNameplate[dstGUID]
	if not unit then return end
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
	if not ok or not plate then return end

	if string_find(evt, "_MISSED") then
		local miss
		if string_find(evt, "SWING") then
			miss = ...
		else
			_, _, _, miss = ...
		end
		local label = AvoidText[miss] or "Miss"
		RenderNumber(plate, label, nil, false, nil, true)

	elseif string_find(evt, "_DAMAGE") then
		local spell, amt, school, crit
		if string_find(evt, "SWING") then
			amt, _, school, _, _, _, crit = ...
			school = "melee"
		elseif string_find(evt, "SPELL") or string_find(evt, "RANGE") then
			spell, _, _, amt, _, school, _, _, _, crit = ...
		elseif string_find(evt, "ENVIRONMENTAL") then
			_, amt, _, school, _, _, _, crit = ...
		else
			return
		end
		if amt then
			local minDmg = cfg.minDamage or 0
			if CanDoArithmetic(amt) then
				if amt > 0 and amt >= minDmg then
					RenderNumber(plate, amt, fromPet and "pet" or school, crit, spell, false)
				end
			else
				-- string.format() and FontString:SetText() work with secrets
				RenderNumber(plate, amt, fromPet and "pet" or school, crit, spell, false)
			end
		end
	end
end

-- Separate handler for kill detection (checks all combat events including UNIT_DIED)
local lastKillTime = 0
local KILL_SOUND_COOLDOWN = 0.1 -- Prevent sound spam

local function OnKillEvent(_, evt, _, srcGUID, _, srcFlags, _, dstGUID, _, _, _, ...)
	if not SCT.db then return end
	local cfg = SCT.db.global
	if not cfg or not cfg.enabled or not cfg.killSoundEnabled then return end
	
	-- Check for UNIT_DIED or PARTY_KILL events
	if evt == "UNIT_DIED" or evt == "PARTY_KILL" then
		-- For PARTY_KILL, srcGUID is the killer
		-- For UNIT_DIED, we need to check if we recently damaged this unit
		local isOurKill = false
		
		if evt == "PARTY_KILL" then
			-- srcGUID is the killer in PARTY_KILL
			isOurKill = srcGUID == playerID
			-- Also check for pet kills
			if not isOurKill and srcFlags then
				isOurKill = bit_band(srcFlags, UNIT_MINE) > 0
					and (bit_band(srcFlags, UNIT_PET) > 0 or bit_band(srcFlags, UNIT_GUARDIAN) > 0)
			end
		elseif evt == "UNIT_DIED" then
			-- Check if the dead unit was on a nameplate we were tracking
			-- This means we were in combat with them
			if guidToNameplate[dstGUID] then
				isOurKill = true
			end
		end
		
		if isOurKill then
			-- Cooldown to prevent rapid sound spam
			local now = GetTime()
			if now - lastKillTime < KILL_SOUND_COOLDOWN then return end
			lastKillTime = now
			
			-- Play the selected kill sound
			PlayKillSound(cfg.killSoundChoice)
		end
	end
end

-- Combined combat log handler
local function OnCombatLogEvent(...)
	OnCombatEvent(...)
	OnKillEvent(...)
end

function SCT:COMBAT_LOG_EVENT_UNFILTERED()
	local eventInfo
	if CombatLogGetCurrentEventInfo then
		eventInfo = CombatLogGetCurrentEventInfo
	elseif C_CombatLog and C_CombatLog.GetCurrentEventInfo then
		eventInfo = C_CombatLog.GetCurrentEventInfo
	end

	if eventInfo then
		local ok, err = pcall(OnCombatLogEvent, eventInfo())
		if not ok and SCT._lastErr ~= err then
			SCT._lastErr = err
			if SCT.Print then
				SCT:Print("|cFFFF4444Error:|r " .. tostring(err))
			end
		end
	end
end

-- Midnight 12.0+: New PARTY_KILL event for kill sounds
function SCT:PARTY_KILL(unitTarget)
	local cfg = self.db and self.db.global
	if not cfg or not cfg.enabled or not cfg.killSoundEnabled then return end
	
	-- The PARTY_KILL event fires when we or party members kill something
	-- unitTarget is the unit that died
	
	-- Cooldown to prevent rapid sound spam
	local now = GetTime()
	if now - lastKillTime < KILL_SOUND_COOLDOWN then return end
	lastKillTime = now
	
	-- Play the kill sound
	PlayKillSound(cfg.killSoundChoice)
end

function SCT:NAME_PLATE_UNIT_ADDED(_, unit)
	local guid = UnitGUID(unit)
	nameplateToGUID[unit] = guid
	guidToNameplate[guid] = unit
end

function SCT:NAME_PLATE_UNIT_REMOVED(_, unit)
	local guid = nameplateToGUID[unit]
	nameplateToGUID[unit] = nil
	if guid then guidToNameplate[guid] = nil end
end

-----------------------
-- CONTENT DETECTION (MIDNIGHT) --
-----------------------
function SCT:IsContentBlocked()
	-- Only check in Midnight
	if not isMidnight then return false end
	
	-- Midnight 12.0+: Use the official C_CombatLog.IsCombatLogRestricted() API
	if C_CombatLog and C_CombatLog.IsCombatLogRestricted then
		return C_CombatLog.IsCombatLogRestricted()
	end
	
	-- Fallback: Check C_RestrictedActions for addon restrictions
	if C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive then
		-- Check various restriction types that affect combat log
		local combatRestricted = C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.Combat or 0)
		local encounterRestricted = C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.InstanceEncounter or 1)
		if combatRestricted or encounterRestricted then
			return true
		end
	end
	
	-- Legacy fallback: Manual content detection
	-- Check if in a raid
	if IsInRaid() then return true end
	
	-- Check for Mythic+ (Challenge Mode)
	if C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive and C_ChallengeMode.IsChallengeModeActive() then
		return true
	end
	
	-- Check for Arena
	if IsActiveBattlefieldArena and IsActiveBattlefieldArena() then
		return true
	end
	
	-- Check for Battleground
	if C_PvP and C_PvP.IsBattleground and C_PvP.IsBattleground() then
		return true
	end
	
	-- Check instance type
	local inInstance, instanceType = IsInInstance()
	if inInstance then
		-- "raid", "party" (dungeon), "arena", "pvp" (battleground)
		if instanceType == "raid" or instanceType == "arena" or instanceType == "pvp" then
			return true
		end
	end
	
	return false
end

function SCT:SetBlizzardSCT(enabled)
	local value = enabled and "1" or "0"
	if SetCVar then
		pcall(SetCVar, "floatingCombatTextCombatDamage", value)
		pcall(SetCVar, "floatingCombatTextCombatHealing", value)
	end
end

-- Setup all CVars to prevent double SCT (disable Blizzard's SCT)
function SCT:SetupCVarsForBlizzSCT()
	if not SetCVar then return end
	
	local cvarList = {
		"floatingCombatTextCombatDamage",
		"floatingCombatTextCombatHealing",
		"floatingCombatTextPetMeleeDamage",
		"floatingCombatTextPetSpellDamage",
		"floatingCombatTextCombatLogPeriodicSpells",
	}
	
	-- Disable all Blizzard floating combat text options
	-- Use pcall to safely handle CVars that may not exist in all WoW versions
	for _, cvar in ipairs(cvarList) do
		pcall(function()
			if GetCVar(cvar) ~= nil then
				SetCVar(cvar, "0")
			end
		end)
	end
	
	-- Ensure enemy nameplates are enabled (required for BlizzSCT)
	pcall(function()
		if GetCVar("nameplateShowEnemies") ~= "1" then
			SetCVar("nameplateShowEnemies", "1")
		end
	end)
	
	self:Print("|cFF00FF00CVars configured!|r Blizzard's Floating Combat Text has been disabled to prevent double numbers.")
	self:Print("|cFF69CCF0Enemy nameplates enabled.|r BlizzSCT is ready to use!")
end

function SCT:RegisterCombatLog()
	if combatLogRegistered then return end
	
	-- Use pcall to safely attempt registration (may fail during protected phases in Midnight)
	local success, err = pcall(function()
		self.mainFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	end)
	
	if success then
		combatLogRegistered = true
	else
		-- Registration failed (likely during protected phase), retry after a short delay
		C_Timer.After(0.5, function()
			if not combatLogRegistered then
				self:RegisterCombatLog()
			end
		end)
	end
end

function SCT:UnregisterCombatLog()
	if not combatLogRegistered then return end
	
	local success = pcall(function()
		self.mainFrame:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	end)
	
	if success then
		combatLogRegistered = false
	end
end

function SCT:UpdateContentState()
	-- Skip if not Midnight or auto-switch is disabled
	if not isMidnight then return end
	if not self.db or not self.db.global.autoSwitch then return end
	
	local blocked = self:IsContentBlocked()
	
	-- Only act on state changes
	if blocked == lastContentState then return end
	lastContentState = blocked
	isContentBlocked = blocked
	
	if blocked then
		-- Entering restricted content
		self:UnregisterCombatLog()
		self:SetBlizzardSCT(true)
		self:Print("|cFFFF6600Entering restricted content.|r Switching to Blizzard's Floating Combat Text.")
	else
		-- Back to solo/open world content
		self:RegisterCombatLog()
		self:SetBlizzardSCT(false)
		self:Print("|cFF00FF00Back in solo content.|r BlizzSCT activated.")
	end
end

-- Event handlers for content detection
function SCT:ZONE_CHANGED_NEW_AREA()
	self:UpdateContentState()
end

function SCT:PLAYER_ENTERING_WORLD()
	-- Small delay to let instance info load
	C_Timer.After(1, function()
		self:UpdateContentState()
	end)
end

function SCT:GROUP_ROSTER_UPDATE()
	self:UpdateContentState()
end

function SCT:ENCOUNTER_START()
	self:UpdateContentState()
end

function SCT:ENCOUNTER_END()
	-- Small delay after encounter ends
	C_Timer.After(0.5, function()
		self:UpdateContentState()
	end)
end

function SCT:CHALLENGE_MODE_START()
	self:UpdateContentState()
end

function SCT:CHALLENGE_MODE_COMPLETED()
	C_Timer.After(1, function()
		self:UpdateContentState()
	end)
end

-- Midnight 12.0+: New event for dynamic restriction changes
function SCT:ADDON_RESTRICTION_STATE_CHANGED()
	self:UpdateContentState()
end

-----------------------
-- INIT --
-----------------------
function SCT:OnInitialize()
	self.db = LibStub("AceDB-3.0"):New("BlizzSCTDB", Defaults, true)
	self:RegisterChatCommand("bsct", "ShowOptions")
	self:RegisterChatCommand("blizzsct", "ShowOptions")
	self:CreateOptionsPanel()
end

function SCT:OnEnable()
	playerID = UnitGUID("player")
	self:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	self:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
	
	-- Midnight content detection events
	if isMidnight then
		self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
		self:RegisterEvent("PLAYER_ENTERING_WORLD")
		self:RegisterEvent("GROUP_ROSTER_UPDATE")
		self:RegisterEvent("ENCOUNTER_START")
		self:RegisterEvent("ENCOUNTER_END")
		-- Midnight 12.0+: Register for dynamic restriction state changes
		self:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
		if C_ChallengeMode then
			self:RegisterEvent("CHALLENGE_MODE_START")
			self:RegisterEvent("CHALLENGE_MODE_COMPLETED")
		end
		
		-- Midnight 12.0+: Register new events that work even with restricted combat log
		-- These are used for kill sound detection
		pcall(function()
			self.mainFrame:RegisterEvent("PARTY_KILL")
		end)
		
		-- Initial content state check
		C_Timer.After(2, function()
			-- Reset state to force initial message
			lastContentState = nil
			self:UpdateContentState()
			
			-- If not blocked, register combat log
			if not isContentBlocked then
				self:RegisterCombatLog()
			end
		end)
		
		-- Show one-time warning
		if not midnightWarningShown then
			midnightWarningShown = true
			C_Timer.After(5, function()
				self:Print("|cFF69CCF0BlizzSCT:|r Auto-switching enabled. BlizzSCT will activate in solo content and switch to Blizzard SCT in raids/M+/PvP.")
			end)
		end
	else
		-- Non-Midnight: register combat log after a brief delay to avoid protected phase
		C_Timer.After(0.1, function()
			self:RegisterCombatLog()
		end)
	end

	C_Timer.After(3, function()
		local ok, val = pcall(function() return GetCVar and GetCVar("nameplateShowEnemies") end)
		if ok and val == "0" then
			self:Print("|cFFFF4444Warning:|r Enemy nameplates are disabled! BlizzSCT needs them to display damage numbers. Type |cFF69CCF0/bsct|r to open settings and enable them.")
		end
	end)
end

function SCT:OnDisable()
	self:UnregisterAllEvents()
	self:UnregisterCombatLog()  -- Also unregister from mainFrame
	for obj in pairs(liveTexts) do
		RecycleText(obj)
	end
end

-----------------------
-- OPTIONS --
-----------------------
local optionsTable
local optionsFrame

function SCT:CreateOptionsPanel()
	local styles = {
		fountain = "Fountain (Arc)",
		rise = "Float Upward",
		fall = "Float Downward",
		rain = "Rainfall",
		diagonal = "Diagonal",
		shake = "Shake",
		spiral = "Spiral",
	}

	local outlineStyles = {
		["NONE"] = "None",
		["OUTLINE"] = "Thin Outline",
		["THICKOUTLINE"] = "Thick Outline",
	}

	local iconPositions = {
		["RIGHT"] = "Right of Text",
		["LEFT"] = "Left of Text",
	}

	optionsTable = {
		name = "BlizzSCT",
		type = "group",
		childGroups = "tab",
		args = {
			-- =====================================================================
			-- TAB 1: GENERAL
			-- =====================================================================
			general = {
				order = 1, type = "group", name = "General",
				args = {
					enabled = {
						order = 1, type = "toggle", width = "full",
						name = "|cFF00FF00Enable BlizzSCT|r",
						desc = "Toggle floating combat text on or off.",
						get = function() return self.db.global.enabled end,
						set = function(_, v)
							self.db.global.enabled = v
							if v then self:OnEnable() else self:OnDisable() end
						end,
					},
					demo = {
						order = 2, type = "execute",
						name = "Test (5 seconds)",
						desc = "Preview damage numbers with current settings.",
						func = function() self:Demo() end,
					},
					sp0 = { order = 5, type = "description", name = "\n" },

					filterHeader = {
						order = 10, type = "header", name = "Filtering",
					},
					selfDamage = {
						order = 11, type = "toggle",
						name = "Show Damage Taken",
						desc = "Display damage you receive at screen center.",
						get = function() return self.db.global.selfDamage end,
						set = function(_, v) self.db.global.selfDamage = v end,
					},
					showPetDamage = {
						order = 12, type = "toggle",
						name = "Show Pet/Guardian Damage",
						desc = "Display damage dealt by your pets and guardians on nameplates.",
						get = function() return self.db.global.showPetDamage end,
						set = function(_, v) self.db.global.showPetDamage = v end,
					},
					truncateNumbers = {
						order = 13, type = "toggle",
						name = "Shorten Large Numbers",
						desc = "Truncate numbers (e.g. 1234 → 1.2k, 1500000 → 1.5m).",
						get = function() return self.db.global.truncateNumbers end,
						set = function(_, v) self.db.global.truncateNumbers = v end,
					},
					minDamage = {
						order = 14, type = "range", name = "Minimum Damage",
						desc = "Hide damage numbers below this value. Set to 0 to show everything.",
						min = 0, max = 5000, softMax = 500, step = 1, bigStep = 10,
						get = function() return self.db.global.minDamage end,
						set = function(_, v) self.db.global.minDamage = v end,
					},
				},
			},

			-- =====================================================================
			-- TAB 2: APPEARANCE
			-- =====================================================================
			appearance = {
				order = 2, type = "group", name = "Appearance",
				args = {
					textHeader = {
						order = 1, type = "header", name = "Text",
					},
					textFont = {
						order = 2, type = "select", name = "Font",
						desc = "Font used for damage numbers. Install SharedMedia fonts for more choices.",
						dialogControl = "LSM30_Font",
						values = function() return AceGUIWidgetLSMlists and AceGUIWidgetLSMlists.font or {} end,
						get = function() return self.db.global.textFont end,
						set = function(_, v) self.db.global.textFont = v end,
					},
					textSize = {
						order = 3, type = "range", name = "Base Text Size",
						desc = "Size of non-critical damage numbers.",
						min = 8, max = 60, step = 1,
						get = function() return self.db.global.textSize end,
						set = function(_, v) self.db.global.textSize = v end,
					},
					textOutline = {
						order = 4, type = "select", name = "Text Outline",
						desc = "Outline style for better readability against backgrounds.",
						values = outlineStyles,
						get = function()
							local v = self.db.global.textOutline
							if not v or v == "" then return "NONE" end
							return v
						end,
						set = function(_, v)
							self.db.global.textOutline = v == "NONE" and "" or v
						end,
					},
					sp1 = { order = 10, type = "description", name = "\n" },

					colorHeader = {
						order = 11, type = "header", name = "Colors",
					},
					useSchoolColor = {
						order = 12, type = "toggle", name = "Color by Damage School",
						desc = "Color numbers based on their magic school (fire = orange, frost = blue, etc).",
						get = function() return self.db.global.useSchoolColor end,
						set = function(_, v) self.db.global.useSchoolColor = v end,
					},
					fallbackColor = {
						order = 13, type = "color", name = "Default Color",
						desc = "Color used when school coloring is off or for unrecognized schools.",
						hasAlpha = false,
						disabled = function() return self.db.global.useSchoolColor end,
						get = function() return RGBFromHex(self.db.global.fallbackColor) end,
						set = function(_, r, g, b) self.db.global.fallbackColor = HexFromRGB(r, g, b) end,
					},
					sp2 = { order = 20, type = "description", name = "\n" },

					iconHeader = {
						order = 21, type = "header", name = "Spell Icons",
					},
					displayIcon = {
						order = 22, type = "toggle", name = "Show Spell Icons",
						desc = "Display the spell icon next to damage numbers.",
						get = function() return self.db.global.displayIcon end,
						set = function(_, v) self.db.global.displayIcon = v end,
					},
					iconScale = {
						order = 23, type = "range", name = "Icon Size",
						desc = "Scale of spell icons relative to text size.",
						min = 0.3, max = 3.0, step = 0.1, isPercent = true,
						disabled = function() return not self.db.global.displayIcon end,
						get = function() return self.db.global.iconScale end,
						set = function(_, v) self.db.global.iconScale = v end,
					},
					iconPosition = {
						order = 24, type = "select", name = "Icon Position",
						desc = "Which side of the text the spell icon appears on.",
						values = iconPositions,
						disabled = function() return not self.db.global.displayIcon end,
						get = function() return self.db.global.iconPosition or "RIGHT" end,
						set = function(_, v) self.db.global.iconPosition = v end,
					},
				},
			},

			-- =====================================================================
			-- TAB 3: ANIMATION
			-- =====================================================================
			animation = {
				order = 3, type = "group", name = "Animation",
				args = {
					styleHeader = {
						order = 1, type = "header", name = "Movement",
					},
					style = {
						order = 2, type = "select", name = "Animation Style",
						desc = "How damage numbers move after appearing.",
						values = styles,
						get = function() return self.db.global.style end,
						set = function(_, v) self.db.global.style = v end,
					},
					duration = {
						order = 3, type = "range", name = "Duration (seconds)",
						desc = "Total lifespan of each damage number from appear to fade-out.",
						min = 0.5, max = 4.0, step = 0.1,
						get = function() return self.db.global.duration end,
						set = function(_, v) self.db.global.duration = v end,
					},
					xSpacing = {
						order = 4, type = "range", name = "Horizontal Spread",
						desc = "How far numbers spread left/right in fountain mode.",
						min = 0.1, max = 3.0, step = 0.1,
						get = function() return self.db.global.xSpacing end,
						set = function(_, v) self.db.global.xSpacing = v end,
					},
					sp1 = { order = 10, type = "description", name = "\n" },

					posHeader = {
						order = 11, type = "header", name = "Position Offset",
					},
					posDesc = {
						order = 12, type = "description",
						name = "|cFFAAAAAAAAdjust where numbers appear relative to the nameplate center.|r",
					},
					posX = {
						order = 13, type = "range", name = "X Offset",
						desc = "Horizontal offset (negative = left, positive = right).",
						min = -100, max = 100, step = 1,
						get = function() return self.db.global.posX end,
						set = function(_, v) self.db.global.posX = v end,
					},
					posY = {
						order = 14, type = "range", name = "Y Offset",
						desc = "Vertical offset (negative = down, positive = up).",
						min = -100, max = 100, step = 1,
						get = function() return self.db.global.posY end,
						set = function(_, v) self.db.global.posY = v end,
					},
				},
			},

			-- =====================================================================
			-- TAB 4: CRITICAL HITS
			-- =====================================================================
			crits = {
				order = 4, type = "group", name = "Critical Hits",
				args = {
					critHeader = {
						order = 1, type = "header", name = "Crit Appearance",
					},
					critMultiplier = {
						order = 2, type = "range", name = "Crit Text Scale",
						desc = "How much bigger crit text is compared to normal hits.",
						min = 1.0, max = 3.0, step = 0.1,
						get = function() return self.db.global.critMultiplier end,
						set = function(_, v) self.db.global.critMultiplier = v end,
					},
					sp1 = { order = 5, type = "description", name = "\n" },

					animHeader = {
						order = 10, type = "header", name = "Crit Impact Animation",
					},
					critExplode = {
						order = 11, type = "toggle", width = "full",
						name = "|cFFFF8000Enable Crit Pop|r",
						desc = "Epic slam-in animation for crits: the number explodes onto the screen, recoils, bounces elastically, pulses with a heartbeat, and shakes on impact.",
						get = function() return self.db.global.critExplode end,
						set = function(_, v) self.db.global.critExplode = v end,
					},
					critExplodeScale = {
						order = 12, type = "range", name = "Slam Size",
						desc = "Peak scale of the initial slam. Higher = bigger visual explosion.",
						min = 1.5, max = 5.0, step = 0.1,
						disabled = function() return not self.db.global.critExplode end,
						get = function() return self.db.global.critExplodeScale end,
						set = function(_, v) self.db.global.critExplodeScale = v end,
					},
					critShakeIntensity = {
						order = 13, type = "range", name = "Shake Intensity",
						desc = "How violently the number shakes on impact. Set to 0 to disable shake entirely.",
						min = 0, max = 200, step = 5, isPercent = false,
						disabled = function() return not self.db.global.critExplode end,
						get = function() return self.db.global.critShakeIntensity end,
						set = function(_, v) self.db.global.critShakeIntensity = v end,
					},
					critHoldTime = {
						order = 14, type = "range", name = "Hold Duration (seconds)",
						desc = "How long the crit number stays in place before it starts drifting and fading.",
						min = 0.2, max = 2.0, step = 0.05,
						disabled = function() return not self.db.global.critExplode end,
						get = function() return self.db.global.critHoldTime end,
						set = function(_, v) self.db.global.critHoldTime = v end,
					},
					sp2 = { order = 20, type = "description", name = "\n" },

					soundHeader = {
						order = 21, type = "header", name = "Crit Sound",
					},
					critSoundEnabled = {
						order = 22, type = "toggle", name = "Enable Crit Sound",
						desc = "Play a sound effect when you land a critical hit.",
						disabled = function() return not self.db.global.critExplode end,
						get = function() return self.db.global.critSoundEnabled end,
						set = function(_, v) self.db.global.critSoundEnabled = v end,
					},
					critSoundChoice = {
						order = 23, type = "select", name = "Sound Effect",
						desc = "Choose the impact sound for critical hits.",
						disabled = function() return not self.db.global.critExplode or not self.db.global.critSoundEnabled end,
						values = CritSoundLabels,
						get = function() return self.db.global.critSoundChoice or 1 end,
						set = function(_, v) self.db.global.critSoundChoice = v end,
					},
					critSoundTest = {
						order = 24, type = "execute", name = "Preview",
						desc = "Play the selected crit sound.",
						disabled = function() return not self.db.global.critExplode or not self.db.global.critSoundEnabled end,
						func = function() PlayCritSound(self.db.global.critSoundChoice) end,
					},
				},
			},

			-- =====================================================================
			-- TAB 5: SOUNDS
			-- =====================================================================
			sounds = {
				order = 5, type = "group", name = "Kill Sound",
				args = {
					killHeader = {
						order = 1, type = "header", name = "Kill Sound Effect",
					},
					killDesc = {
						order = 2, type = "description",
						name = "|cFFAAAAAAPlay a satisfying sound effect when you kill an enemy.|r\n",
					},
					killSoundEnabled = {
						order = 3, type = "toggle", width = "full",
						name = "|cFFFF4444Enable Kill Sound|r",
						desc = "Play a sound effect when you kill an enemy.",
						get = function() return self.db.global.killSoundEnabled end,
						set = function(_, v) self.db.global.killSoundEnabled = v end,
					},
					killSoundChoice = {
						order = 4, type = "select", name = "Sound Effect",
						desc = "Choose which sound plays on kills.",
						disabled = function() return not self.db.global.killSoundEnabled end,
						values = KillSoundLabels,
						get = function() return self.db.global.killSoundChoice or 1 end,
						set = function(_, v) self.db.global.killSoundChoice = v end,
					},
					killSoundTest = {
						order = 5, type = "execute", name = "Preview",
						desc = "Play the selected kill sound.",
						disabled = function() return not self.db.global.killSoundEnabled end,
						func = function() PlayKillSound(self.db.global.killSoundChoice) end,
					},
					killSoundVolume = {
						order = 6, type = "range", name = "Volume Note",
						desc = "Kill sounds use the SFX channel. Adjust volume in:\n|cFF69CCF0System → Sound → Sound Effects|r",
						min = 0, max = 100, step = 1,
						disabled = function() return not self.db.global.killSoundEnabled end,
						get = function() return self.db.global.killSoundVolume or 100 end,
						set = function(_, v) self.db.global.killSoundVolume = v end,
					},
				},
			},

			-- =====================================================================
			-- TAB 6: GAME SETTINGS
			-- =====================================================================
			gameSettings = {
				order = 6, type = "group", name = "Game Settings",
				args = {
					setupHeader = {
						order = 1, type = "header", name = "Quick Setup",
					},
					setupDesc = {
						order = 2, type = "description", width = "full",
						name = "|cFFAAAAAA" .. (isMidnight
							and "In WoW Midnight, combat log access is restricted in group content."
							or "BlizzSCT requires enemy nameplates. Use the controls below to configure your game.") .. "|r\n",
					},
					setupCVarsButton = {
						order = 3, type = "execute", width = "full",
						name = "|cFF00FF00Setup CVars (Disable Double SCT)|r",
						desc = "Automatically configure CVars:\n- Disable Blizzard Floating Combat Text\n- Enable enemy nameplates",
						func = function() self:SetupCVarsForBlizzSCT() end,
					},
					sp1 = { order = 5, type = "description", name = "\n" },

					toggleHeader = {
						order = 10, type = "header", name = "Blizzard Settings",
					},
					nameplatesToggle = {
						order = 11, type = "toggle", width = "full",
						name = "Enemy Nameplates",
						desc = "Toggle enemy nameplates (required for BlizzSCT).",
						get = function()
							local ok, val = pcall(GetCVar, "nameplateShowEnemies")
							return ok and val == "1"
						end,
						set = function(_, v)
							pcall(SetCVar, "nameplateShowEnemies", v and "1" or "0")
							self:Print(v and "|cFF00FF00Enemy nameplates enabled.|r" or "|cFFFF6600Enemy nameplates disabled.|r")
						end,
					},
					blizzardSctToggle = {
						order = 12, type = "toggle", width = "full",
						name = "Blizzard Damage Text",
						desc = "Toggle Blizzard's built-in floating combat text for damage.",
						get = function()
							local ok, val = pcall(GetCVar, "floatingCombatTextCombatDamage")
							return ok and val == "1"
						end,
						set = function(_, v)
							pcall(SetCVar, "floatingCombatTextCombatDamage", v and "1" or "0")
							self:Print(v and "|cFF00FF00Blizzard damage text enabled.|r" or "|cFFFF6600Blizzard damage text disabled.|r")
						end,
					},
					blizzardSctHealingToggle = {
						order = 13, type = "toggle", width = "full",
						name = "Blizzard Healing Text",
						desc = "Toggle Blizzard's built-in floating combat text for healing.",
						get = function()
							local ok, val = pcall(GetCVar, "floatingCombatTextCombatHealing")
							return ok and val == "1"
						end,
						set = function(_, v)
							pcall(SetCVar, "floatingCombatTextCombatHealing", v and "1" or "0")
							self:Print(v and "|cFF00FF00Blizzard healing text enabled.|r" or "|cFFFF6600Blizzard healing text disabled.|r")
						end,
					},
					sp2 = { order = 20, type = "description", name = "\n", hidden = function() return not isMidnight end },

					autoSwitchHeader = {
						order = 21, type = "header", name = "Midnight Auto-Switch",
						hidden = function() return not isMidnight end,
					},
					autoSwitchDesc = {
						order = 22, type = "description", width = "full",
						name = "|cFFAAAAAAAAutomatic content detection for WoW Midnight:\n" ..
							"- |cFF00FF00Active|r in solo content (open world, quests, delves)\n" ..
							"- |cFFFF6600Disabled|r in restricted content (raids, M+, PvP)\n" ..
							"- Automatically toggles Blizzard's SCT as needed|r\n",
						hidden = function() return not isMidnight end,
					},
					autoSwitch = {
						order = 23, type = "toggle", width = "full",
						name = "Enable Auto-Switch",
						desc = "Automatically switch between BlizzSCT and Blizzard SCT by content type.",
						hidden = function() return not isMidnight end,
						get = function() return self.db.global.autoSwitch end,
						set = function(_, v)
							self.db.global.autoSwitch = v
							if v then
								self:Print("|cFF00FF00Auto-Switch enabled.|r")
								lastContentState = nil
								self:UpdateContentState()
							else
								self:Print("|cFFFF6600Auto-Switch disabled.|r")
								self:RegisterCombatLog()
							end
						end,
					},
					contentStatus = {
						order = 24, type = "description", width = "full",
						name = function()
							if not isMidnight then return "" end
							if isContentBlocked then
								return "\n|cFFFF6600Status:|r Restricted content — using Blizzard SCT.\n"
							else
								return "\n|cFF00FF00Status:|r Solo content — BlizzSCT active.\n"
							end
						end,
						hidden = function() return not isMidnight end,
					},
				},
			},
		},
	}

	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable(ADDON_ID, optionsTable)
	local ok, result = pcall(function()
		return LibStub("AceConfigDialog-3.0"):AddToBlizOptions(ADDON_ID, "BlizzSCT")
	end)
	if ok then
		optionsFrame = result
	end
end

function SCT:ShowOptions()
	local ok, err
	if Settings and Settings.OpenToCategory then
		ok, err = pcall(Settings.OpenToCategory, "BlizzSCT")
	elseif InterfaceOptionsFrame_OpenToCategory then
		ok, err = pcall(InterfaceOptionsFrame_OpenToCategory, optionsFrame)
		if ok then pcall(InterfaceOptionsFrame_OpenToCategory, optionsFrame) end
	end
	if not ok and err then
		self:Print("|cFFFF4444Could not open options:|r " .. tostring(err))
	end
end

-----------------------
-- DEMO --
-----------------------
local demoTimer
local demoN = 0

function SCT:Demo()
	if demoTimer then
		demoTimer:Cancel()
		demoTimer = nil
		demoN = 0
		return
	end

	local data = {
		{ v = 1234, s = DMG_PHYSICAL, c = false },
		{ v = 8765, s = DMG_FIRE, c = true },
		{ v = 432, s = DMG_FROST, c = false },
		{ v = 15000, s = DMG_SHADOW, c = true },
		{ v = 2100, s = DMG_NATURE, c = false },
		{ v = 65432, s = DMG_HOLY, c = true },
		{ v = 999, s = DMG_ARCANE, c = false },
		{ v = 123456, s = DMG_FIRE, c = true },
		{ v = 1500000, s = DMG_SHADOW, c = true },
	}

	local count = 15
	local interval = 5 / count
	demoN = 0

	local function Next()
		demoN = demoN + 1
		if demoN > count then
			demoTimer = nil
			return
		end
		local d = data[math_random(1, #data)]
		local val = d.v + math_random(-300, 300)
		if val < 50 then val = 50 end
		RenderNumber(UIParent, val, d.s, d.c, nil, false)
		demoTimer = C_Timer.NewTimer(interval, Next)
	end

	Next()
end

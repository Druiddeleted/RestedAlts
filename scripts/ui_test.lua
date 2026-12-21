-- Run: luajit scripts/ui_test.lua   (from the RestedAlts directory)
-- Opens the real window and settings page in a fake game: checks they draw, and what they say.
-- PRINT_METHODS=1 lists every widget method the addon calls.
local failures = 0
local function check(ok, what) if not ok then failures = failures + 1; print("FAIL " .. what) end end

local called, frames = {}, {}
local VALUES = { GetStringWidth = 60, GetStringHeight = 12, GetWidth = 744, GetLeft = 100, GetTop = 700, GetFrameLevel = 1 }
local function Obj()
    return setmetatable({ _shown = true, _scale = 1 }, { __index = function(_, k)
        if type(k) ~= "string" or not k:match("^%u") then return nil end
        return function(self, a, b, c, d, e)
            called[k] = true
            if VALUES[k] then return VALUES[k] end
            if k == "Show" then local was = self._shown; self._shown = true; if not was and self.OnShow_ then self.OnShow_(self) end
            elseif k == "Hide" then self._shown = false
            elseif k == "SetShown" then self._shown = a and true or false
            elseif k == "IsShown" then return self._shown
            elseif k == "SetText" then self._text = a
            elseif k == "GetText" then return self._text
            elseif k == "SetScale" then self._scale = a
            elseif k == "SetHeight" then self._h = a
            elseif k == "GetHeight" then return self._h
            elseif k == "GetScale" or k == "GetEffectiveScale" then return self._scale
            elseif k == "SetPoint" then self._point = { a, b, c, d, e }
            elseif k == "GetPoint" then return unpack(self._point, 1, 5)
            elseif k == "SetScript" then self[a .. "_"] = b
            elseif k == "CreateFontString" or k == "CreateTexture" then local o = Obj(); frames[#frames + 1] = o; return o end
        end
    end })
end
function CreateFrame(_, name) local f = Obj(); frames[#frames + 1] = f; if name then _G[name] = f end; return f end
UIParent, GameTooltip = Obj(), Obj()
UISpecialFrames, SlashCmdList, tinsert, date, time, wipe = {}, {}, table.insert, os.date, os.time, function() end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local later = {} -- C_Timer.After callbacks with a delay; 0 runs at once
C_Timer = { After = function(secs, fn) if secs == 0 then fn() else later[#later + 1] = fn end end, NewTicker = function() return { Cancel = function() end } end, NewTimer = function() return { Cancel = function() end } end }
function UnitGUID() return "me" end
function UnitName() return "Kharuun", "Family" end
function UnitClass() return "Warrior", "WARRIOR" end
function UnitLevel() return 14 end
function UnitXP() return 10 end
function UnitXPMax() return 2800 end
function GetXPExhaustion() return 700 end
function IsResting() return false end
function UnitFactionGroup() return "Horde" end
function GetRealmName() return "" end
function GetZoneText() return "Durotar" end
function GetSubZoneText() return "" end

-- A Legacy tree with Well Rested at rank 3 on node 502 of the Adventure tree (1188).
local treeLoaded, wrRank = false, 3 -- not loaded at PLAYER_LOGIN
Constants = { LegacyConsts = { LEGACY_TREE_PROFESSIONS_ID = 1187, LEGACY_TREE_ADVENTURE_ID = 1188, LEGACY_TREE_PROGRESSION_ID = 1189 } }
C_Traits = {
    GetConfigIDByTreeID = function(tree) return treeLoaded and 40 + tree or nil end,
    GetTreeNodes = function(tree) return tree == 1188 and { 501, 502 } or { 600 } end,
    GetNodeInfo = function(_, node)
        return { ID = node, maxRanks = 5, currentRank = node == 502 and wrRank or 1, activeEntry = { entryID = node * 10, rank = 1 } }
    end,
    GetEntryInfo = function(_, entry) return { definitionID = entry + 1 } end,
    GetDefinitionInfo = function(def) return { spellID = def == 5021 and 1225478 or 99 } end,
}

-- A fake settings panel that writes down its sections and settings in order.
local page, settings = {}, {}
local function layout() return { AddInitializer = function(_, i) page[#page + 1] = "# " .. i end } end
function CreateSettingsListSectionHeaderInitializer(s) return s end
Settings = {
    RegisterVerticalLayoutCategory = function(n) page[#page + 1] = "== " .. n; return { GetID = function() return n end }, layout() end,
    RegisterVerticalLayoutSubcategory = function(_, n) page[#page + 1] = "== " .. n; return {}, layout() end,
    RegisterProxySetting = function(_, var, _, label, _, get, set) settings[var] = { get = get, set = set }; page[#page + 1] = label; return var end,
    CreateCheckbox = function() end,
    CreateDropdown = function(_, _, options) options() end,
    CreateControlTextContainer = function() return { Add = function(_, _, s) check(type(s) == "string", "option text") end, GetData = function() end } end,
    CreateSliderOptions = function() return {} end, CreateSlider = function() end,
    RegisterAddOnCategory = function() end, OpenToCategory = function() end,
}

local H, now = 3600, os.time()
RestedAltsDB = { version = 2, settings = { window = { point = "CENTER", rel = "CENTER", x = 40, y = 20 } }, chars = {
    full = { name = "Fulla", class = "MAGE", level = 20, xpMax = 2800, rested = 4200, resting = true, ts = now - 5 * H, zone = "Orgrimmar", rank = 0 },
    slow = { name = "Slowy", class = "ROGUE", level = 9, xpMax = 2800, rested = 100, resting = false, ts = now - 5 * H, zone = "Barrens" },
    inn = { name = "Inna", class = "DRUID", level = 30, xpMax = 2800, rested = 100, resting = true, ts = now - 5 * H, zone = "Thunder Bluff", rank = 0 },
    gone = { name = "Hidey", level = 5, xpMax = 400, rested = 0, ignored = true, ts = now },
} }
local NS = {}
for line in io.lines("RestedAlts.toc") do
    local f = line:match("^src\\(.+%.lua)")
    if f then assert(loadfile("src/" .. f))("RestedAlts", NS) end
end
NS.DB.Init()
check(RestedAltsDB.version == 3 and RestedAltsDB.chars.full.rank == nil, "old detected ranks are cleared")
NS.Tracker.Login()
local me = RestedAltsDB.chars.me
check(me.rank == nil, "tree not loaded at login: no rank yet")
treeLoaded = true
for _, fn in ipairs(later) do fn() end
check(me.rank == 3 and me.rankDetected == 3, "Well Rested rank read from the Legacy tree: " .. tostring(me.rank))
check(RestedAltsDB.wellRestedNode and RestedAltsDB.wellRestedNode.node == 502, "Well Rested node found and kept")
treeLoaded = false
NS.Tracker.Snapshot("update")
check(me.rank == 3, "tree not loaded yet: keeps the last reading")
treeLoaded, wrRank = true, 5
NS.Tracker.Snapshot("update")
check(me.rank == 5, "a point spent shows up at the next snapshot")
me.rankManual = 2; NS.Tracker.ApplyRank(me)
check(me.rank == 2, "a rank set by hand wins")
me.rankManual = nil; NS.Tracker.ApplyRank(me)
NS.Options.Register()
SlashCmdList.RESTEDALTS("")
check(RestedAltsFrame and RestedAltsFrame._shown, "/rested opens the window")
NS.UI.Refresh()

local function said(s) for _, f in ipairs(frames) do if type(f._text) == "string" and f._shown and f._text:find(s, 1, true) then return f end end end
check(said("|t |cffffaf70FULL"), "full: warning sign, colour and word")
check(said("inn / city") and said("out in the world, slow"), "where each one rests is in words")
check(said("+ Show 1 hidden"), "hidden characters have a link back")
for _, f in ipairs(frames) do
    if type(f._text) == "string" then check(not f._text:find("[\226-\244]"), "a character the font can't draw: " .. f._text) end
    if f.OnEnter_ then f.OnEnter_(f); f.OnLeave_(f) end
end

-- Size: from the settings, the window keeps its top-left corner and remembers it.
settings.RestedAlts_size.set(133)
check(RestedAltsDB.settings.size == 135 and RestedAltsFrame._scale == 1.35, "size goes in steps of 5%")
check(RestedAltsFrame._point[1] == "TOPLEFT" and math.abs(RestedAltsFrame._point[4] * 1.35 - 100) < 1e-6, "top-left corner stays put")
settings.RestedAlts_palette.set("protanopia")
check(said("|cff4c99ffinn / city"), "the colour choice is used")

check(not said("Warrior ·"), "class names are off to start with")
settings.RestedAlts_classNames.set(true)
check(said("Warrior"), "class names: written under the name when switched on")
settings.RestedAlts_classNames.set(false)

NS.UI.AskForget("slow", RestedAltsDB.chars.slow)
check(RestedAltsPopup._shown and RestedAltsDB.chars.slow, "forget asks first")
NS.UI.Refresh()

local want = "== RestedAlts|# Window|Show rested as|Max-level characters|Sort by|# Alerts|Login summary in chat|Include \"filling soon\"|\"Filling soon\" within (h)|Logout warning|# Easy to see|Colours|Show class names|Size|# Minimap|Minimap button"
check(table.concat(page, "|"):sub(1, #want) == want, "settings page order: " .. table.concat(page, "|"))
SlashCmdList.RESTEDALTS("")
check(not RestedAltsFrame._shown, "/rested again closes it")

-- Lots of alts: the window stops at 80% of the screen and the rows scroll.
UIParent._h = 768
for i = 1, 40 do
    RestedAltsDB.chars["alt" .. i] = { name = "Alt" .. i, class = "PRIEST", level = 10, xpMax = 2800, rested = 100, resting = true, ts = now, zone = "Stormwind" }
end
settings.RestedAlts_size.set(100)
SlashCmdList.RESTEDALTS("")
check(RestedAltsFrame._h <= 768 * 0.8 + 1, "40 characters fit on the screen: frame height " .. tostring(RestedAltsFrame._h))
check(said("Scroll for more"), "the footer says the list scrolls")
SlashCmdList.RESTEDALTS("")

if os.getenv("PRINT_METHODS") then local l = {}; for k in pairs(called) do l[#l + 1] = k end; table.sort(l); print(table.concat(l, " ")) end
if failures == 0 then print("all ui tests passed") else print(failures .. " failure(s)"); os.exit(1) end

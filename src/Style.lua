-- The look: frames, text, buttons, lists, popups, the colour choices, the Size setting and the
-- settings-panel parts. It uses no globals of its own and knows nothing about the addon it's in:
-- the addon calls ns.Style.Setup{...} once. Edit the master copy, not this one.
local ADDON, ns = ...
local S = {}
ns.Style = S

local WHITE = "Interface\\Buttons\\WHITE8x8"
S.PAD = 14
S.EDGE = { 0.54, 0.43, 0.17 }            -- the gold window border
S.HEADER_H = 38                          -- the strip behind the title
S.BG = { 0.055, 0.055, 0.063, 0.96 }
S.HEADER = { 0.09, 0.08, 0.06, 1 }
S.LINE = { 0.14, 0.12, 0.09, 1 }         -- lines between table rows and sections
S.ROW_EDGE = { 0.45, 0.38, 0.30 }        -- a slot to drop on (3:1 against the window, so it can be seen)
S.WELL = { 0.04, 0.035, 0.03 }           -- somewhere to type, pick or drop
S.WELL_EDGE = { 0.45, 0.38, 0.30 }
S.GOLD = { 1, 0.82, 0 }                  -- things to click, and "this one"
S.BODY = { 0.90, 0.88, 0.82 }
S.QUIET = { 0.64, 0.61, 0.56 }

local cfg = { name = "?", prefix = "Style", settings = function() end }

-- o = { name = "My Addon", prefix = "MyAddon" (for frame and setting names),
--       settings = function() return the saved settings table, or nil before it's loaded end,
--       samples = { { "good", "done" }, { "warn", "warning" } } (words shown in the colour list),
--       colours = "what the colour choice changes here", classNames = true if it lists characters,
--       changed = function(key, value) end, log = function(fmt, ...) end }
function S.Setup(o)
  cfg = o
end

local function Log(...) if cfg.log then cfg.log(...) end end
function S.Hex(c) return ("ff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end
function S.Paint(c, s) return "|c" .. S.Hex(c) .. s .. "|r" end
function S.Say(msg) print(S.Paint(S.GOLD, cfg.name .. ":") .. " " .. msg) end

-- Colours -------------------------------------------------------------------------------
-- good = done, with you. info = under way. warn = needs a look. Never colour alone: every
-- line that uses one also has a tick, a warning sign or a word.
S.PALETTES = {
  standard     = { label = "Standard",     good = { 0.56, 0.82, 0.61 }, info = { 0.50, 0.66, 1.00 }, warn = { 1.00, 0.69, 0.44 } },
  deuteranopia = { label = "Deuteranopia", good = { 0.35, 0.65, 1.00 }, info = { 0.35, 0.65, 1.00 }, warn = { 1.00, 0.80, 0.25 } },
  protanopia   = { label = "Protanopia",   good = { 0.30, 0.60, 1.00 }, info = { 0.30, 0.60, 1.00 }, warn = { 1.00, 0.85, 0.30 } },
  tritanopia   = { label = "Tritanopia",   good = { 0.40, 0.85, 0.40 }, info = { 0.35, 0.80, 0.85 }, warn = { 1.00, 0.50, 0.60 } },
  monochrome   = { label = "Monochrome",   good = { 0.95, 0.95, 0.95 }, info = { 0.75, 0.75, 0.75 }, warn = { 0.95, 0.95, 0.95 } },
}
S.PALETTE_ORDER = { "default", "standard", "deuteranopia", "protanopia", "tritanopia", "monochrome" }

local function Setting(key, default)
  local s = cfg.settings()
  local v = s and s[key]
  if v == nil then return default end
  return v
end
-- The game has its own settings (Options > Accessibility > Colorblind Mode), which addons only
-- get if they ask. "default" follows its Colorblind Filter; no filter = the standard colours.
local function GameSetting(name)
  if type(GetCVar) ~= "function" then return 0 end
  local ok, v = pcall(GetCVar, name)
  return ok and type(v) == "string" and tonumber(v) or 0
end
local FILTER = { "protanopia", "deuteranopia", "tritanopia" }
S.PALETTES.default = setmetatable({ label = "Match the game" }, { __index = function(_, k)
  return S.PALETTES[FILTER[GameSetting("colorblindSimulator")] or "standard"][k]
end })
function S.ColorOf(kind)
  local p = S.PALETTES[Setting("palette", "default")] or S.PALETTES.default
  return p[kind]
end
function S.Color(kind) local c = S.ColorOf(kind) return c[1], c[2], c[3] end

-- Our own white pictures, tinted to the chosen colours: the game font can't draw a tick, and
-- the game's own tick is always green.
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local MARK = { good = MEDIA .. "tick.tga", warn = MEDIA .. "warn.tga" }
function S.Mark(kind)
  if not MARK[kind] then return "" end
  local c = S.ColorOf(kind)
  return ("|T%s:14:14:0:-1:64:64:0:64:0:64:%d:%d:%d|t "):format(MARK[kind], c[1] * 255, c[2] * 255, c[3] * 255)
end
-- The same picture on a texture of its own.
function S.MarkTexture(t, kind)
  t:SetTexture(MARK[kind])
  t:SetVertexColor(S.Color(kind))
end
-- Mark and colour together: S.Marked("warn", "3 missing").
function S.Marked(kind, s) return S.Mark(kind) .. S.Paint(S.ColorOf(kind), s) end

-- Class names are normally told by colour. This setting writes them out too. Until it's
-- clicked it follows the game's own "UI Colorblind Mode", which adds words to the game's windows.
function S.ShowClass()
  local v = Setting("classNames", nil)
  if v == nil then return GameSetting("colorblindMode") == 1 end
  return v == true
end
-- The game's class colour, lightened a little if it's too dark to read on our windows (Shaman).
local function Light(v) return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
function S.ClassColor(class)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  local r, g, b = c and c.r or 0.8, c and c.g or 0.8, c and c.b or 0.8
  while (0.2126 * Light(r) + 0.7152 * Light(g) + 0.0722 * Light(b) + 0.05) / 0.0545 < 5 do
    r, g, b = r + (1 - r) * 0.05, g + (1 - g) * 0.05, b + (1 - b) * 0.05
  end
  return r, g, b
end
function S.ClassLabel(class)
  if not class then return "?" end
  return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or (class:sub(1, 1) .. class:sub(2):lower())
end

-- Text ----------------------------------------------------------------------------------

function S.Text(parent, template, r, g, b)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
  fs:SetJustifyH("LEFT")
  if r then fs:SetTextColor(r, g, b) end
  return fs
end

-- Small grey capitals, over a section or a column.
function S.Heading(parent, s)
  local fs = S.Text(parent, "GameFontDisableSmall")
  fs:SetText(s:upper())
  return fs
end

-- Boxes ---------------------------------------------------------------------------------

local function Box(f, size, bg, edge)
  f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = size })
  f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
  f:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
end
-- A window or popup: dark, with the 2px gold border. With an edge given: a
-- 1px box inside one.
function S.Backdrop(f, edge) Box(f, edge and 1 or 2, S.BG, edge or S.EDGE) end
function S.Well(f) Box(f, 1, S.WELL, S.WELL_EDGE) end

function S.Solid(parent, layer, c)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND")
  t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
  return t
end

-- The strip along the top of a window. `title` is optional (a window may place its own).
function S.Header(f, title)
  local strip = S.Solid(f, "BORDER", S.HEADER)
  strip:SetPoint("TOPLEFT", 2, -2)
  strip:SetPoint("TOPRIGHT", -2, -2)
  strip:SetHeight(S.HEADER_H)
  local fs = S.Text(f, "GameFontNormalLarge", S.GOLD[1], S.GOLD[2], S.GOLD[3])
  fs:SetPoint("TOPLEFT", S.PAD, -13)
  if title then fs:SetText(title) end
  return fs, strip
end

function S.Close(f, onClick)
  local b = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  b:SetPoint("TOPRIGHT", -4, -4)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

function S.Gear(f, close, onClick)
  local b = CreateFrame("Button", nil, f)
  b:SetSize(20, 20)
  b:SetPoint("RIGHT", close, "LEFT", -4, 0)
  b:SetNormalTexture("Interface\\Icons\\INV_Misc_Gear_01")
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetScript("OnClick", onClick)
  S.Tip(b, { "Settings", "Opens Options > AddOns > " .. cfg.name .. ": colours, size and more." })
  return b
end

-- A row in a list: a thin line above and below, like a table. :SetPicked(true) tints it and
-- puts a gold bar down its left side; put S.PICKED (">") in its text too.
function S.Row(parent)
  local r = CreateFrame("Button", nil, parent)
  local top, under = S.Solid(r, "BORDER", S.LINE), S.Solid(r, "BORDER", S.LINE)
  top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(1)
  under:SetPoint("TOPLEFT", r, "BOTTOMLEFT") under:SetPoint("TOPRIGHT", r, "BOTTOMRIGHT") under:SetHeight(1)
  r.tint = S.Solid(r, "BACKGROUND", { S.GOLD[1], S.GOLD[2], S.GOLD[3], 0.09 })
  r.tint:SetAllPoints()
  r.stripe = S.Solid(r, "ARTWORK", S.GOLD)
  r.stripe:SetPoint("TOPLEFT", 0, -1)
  r.stripe:SetPoint("BOTTOMLEFT")
  r.stripe:SetWidth(3)
  S.Wash(r)
  function r.SetPicked(self, on) self.tint:SetShown(on and true or false) self.stripe:SetShown(on and true or false) end
  r:SetPicked(false)
  return r
end

-- A tab: plain text, with a gold line under the one you're on. :SetOn(on, label)
function S.Tab(parent, w, h, onClick, small)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.text = S.Text(b, small and "GameFontNormalSmall" or "GameFontNormal")
  b.text:SetPoint("CENTER")
  b.line = S.Solid(b, "ARTWORK", S.GOLD)
  b.line:SetPoint("BOTTOMLEFT", 6, 0)
  b.line:SetPoint("BOTTOMRIGHT", -6, 0)
  b.line:SetHeight(2)
  S.Wash(b)
  if onClick then b:SetScript("OnClick", onClick) end
  function b.SetOn(self, on, label)
    local c = on and S.GOLD or S.QUIET
    self.text:SetText((on and "> " or "") .. label)
    self.text:SetTextColor(c[1], c[2], c[3])
    self.line:SetShown(on and true or false)
  end
  return b
end

-- Faint gold under the mouse, for anything you can click.
function S.Wash(f)
  local hl = f:CreateTexture(nil, "HIGHLIGHT")
  hl:SetPoint("TOPLEFT", 1, -1)
  hl:SetPoint("BOTTOMRIGHT", -1, 1)
  hl:SetColorTexture(S.GOLD[1], S.GOLD[2], S.GOLD[3], 0.06)
  return hl
end
S.PICKED = "|cffffd100> |r"

-- Buttons and links ------------------------------------------------------------------------

function S.RedButton(parent, label, w, onClick, small)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w or 120, small and 22 or 24)
  if small then
    b:SetNormalFontObject("GameFontNormalSmall")
    b:SetHighlightFontObject("GameFontHighlightSmall")
    b:SetDisabledFontObject("GameFontDisableSmall")
  end
  b:SetText(label)
  if onClick then b:SetScript("OnClick", onClick) end
  -- So a greyed-out button can still say why.
  if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
  return b
end

-- Gold text that reads as a link: "+ New layout". :SetOn(false) greys it out.
function S.Link(parent, label, onClick, small)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(200, small and 16 or 18)
  local t = S.Text(b, small and "GameFontNormalSmall" or "GameFontNormal")
  t:SetPoint("LEFT")
  t:SetText(label)
  b.text, b.on = t, true
  local function Normal()
    if b.on then t:SetTextColor(S.GOLD[1], S.GOLD[2], S.GOLD[3]) else t:SetTextColor(0.4, 0.37, 0.33) end
  end
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function() if b.on then t:SetTextColor(1, 1, 1) end end)
  b:SetScript("OnLeave", Normal)
  function b.SetOn(self, on) self.on = on and true or false self:SetEnabled(self.on) Normal() end
  function b.SetLabel(self, s) t:SetText(s) self:SetWidth(t:GetStringWidth() + 4) end
  return b
end

local ticks = {} -- repainted when the colour choice changes
function S.PaintTicks() for _, box in ipairs(ticks) do box.Paint() end end
function S.Tick(parent)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  box:SetSize(18, 18)
  S.Well(box)
  local check = box:CreateTexture(nil, "OVERLAY")
  check:SetPoint("CENTER")
  check:SetSize(16, 16)
  box.check = check
  box.Paint = function() S.MarkTexture(check, "good") end
  box:SetScript("OnShow", box.Paint) -- the settings may load after this was made
  box.Paint()
  ticks[#ticks + 1] = box
  return box
end

-- Tooltips ----------------------------------------------------------------------------------
-- lines = { title, body, ..., hint = "what a click does" (or a list of them) }

function S.ShowTip(owner, lines)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  for i, l in ipairs(lines) do
    if i == 1 then GameTooltip:AddLine(l, 1, 1, 1)
    else GameTooltip:AddLine(l, S.BODY[1], S.BODY[2], S.BODY[3], true) end
  end
  local hint = lines.hint
  if type(hint) == "string" then hint = { hint } end
  for _, l in ipairs(hint or {}) do S.TipHint(l) end
  GameTooltip:Show()
end
function S.TipHint(s, tt) (tt or GameTooltip):AddLine(s, S.GOLD[1], S.GOLD[2], S.GOLD[3], true) end
function S.HideTip() GameTooltip:Hide() end
function S.Tip(owner, lines)
  owner:SetScript("OnEnter", function(self) S.ShowTip(self, type(lines) == "function" and lines() or lines) end)
  owner:SetScript("OnLeave", S.HideTip)
end

-- The minimap button acts the same everywhere: left opens the window, right the settings.
function S.MinimapHints(tt)
  S.TipHint("Left-click: open the window", tt)
  S.TipHint("Right-click: settings", tt)
end

-- Drop-downs --------------------------------------------------------------------------------

-- A box that reads as a drop-down: text and a gold arrow.
function S.DropBox(parent, w)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(w, 26)
  S.Well(b)
  b.text = S.Text(b, "GameFontHighlight")
  b.text:SetPoint("LEFT", 9, 0)
  b.text:SetPoint("RIGHT", -22, 0)
  b.text:SetWordWrap(false)
  b.arrow = S.Text(b, "GameFontNormalSmall")
  b.arrow:SetPoint("RIGHT", -9, 0)
  b.arrow:SetText("v")
  S.Wash(b)
  return b
end

-- The list under a DropBox. entries = { { text, picked, fn, right } }; the picked one gets a
-- ">" so it doesn't rely on colour.
local menu
local function MenuItem(i)
  local b = menu.items[i]
  if b then return b end
  b = CreateFrame("Button", nil, menu)
  b:SetHeight(22)
  b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 22)
  b:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * 22)
  b.text = S.Text(b, "GameFontHighlight")
  b.text:SetPoint("LEFT", 8, 0)
  b.right = S.Text(b, "GameFontDisableSmall")
  b.right:SetPoint("RIGHT", -8, 0)
  S.Wash(b)
  menu.items[i] = b
  return b
end
function S.OpenMenu(anchor, entries, width)
  if not menu then
    menu = CreateFrame("Frame", cfg.prefix .. "Menu", UIParent, "BackdropTemplate")
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    S.Backdrop(menu, S.WELL_EDGE)
    menu:EnableMouse(true)
    menu:Hide()
    menu.items = {}
  end
  if menu:IsShown() and menu.anchor == anchor then menu:Hide() return end
  for i, e in ipairs(entries) do
    local b = MenuItem(i)
    b.text:SetText((e.picked and S.PICKED or "   ") .. e.text)
    b.right:SetText(e.right or "")
    b:SetScript("OnClick", function() menu:Hide() e.fn() end)
    b:Show()
  end
  for i = #entries + 1, #menu.items do menu.items[i]:Hide() end
  menu:SetSize(width or anchor:GetWidth(), 8 + #entries * 22)
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  menu.anchor = anchor
  menu:SetScale(S.Scale())
  menu:Show()
end
function S.CloseMenu() if menu then menu:Hide() end end

-- A multi-line text box that scrolls.
function S.TextArea(parent, w, h, mono)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  box:SetSize(w, h)
  S.Well(box)
  local sf = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 8, -8)
  sf:SetPoint("BOTTOMRIGHT", -28, 8)
  local eb = CreateFrame("EditBox", nil, sf)
  eb:SetMultiLine(true)
  eb:SetAutoFocus(false)
  eb:SetFontObject(mono and "NumberFontNormalSmall" or "ChatFontNormal")
  eb:SetWidth(w - 40)
  eb:SetScript("OnEscapePressed", eb.ClearFocus)
  sf:SetScrollChild(eb)
  box:SetScript("OnMouseDown", function() eb:SetFocus() end)
  box.edit, box.scroll = eb, sf
  return box
end

-- Popups ----------------------------------------------------------------------------------
-- One question at a time, always on top: FULLSCREEN_DIALOG is above every window here.
-- o = { title, text, edit = starting text, yes, no, onYes(text) (return false to stay open),
--       onNo, foot, owner = a frame that closes the popup when it closes }

local Q
local QW = 320
function S.Popup(o)
  if not Q then
    Q = CreateFrame("Frame", cfg.prefix .. "Popup", UIParent, "BackdropTemplate")
    Q:SetSize(QW, 150)
    Q:SetPoint("TOP", 0, -180)
    Q:SetFrameStrata("FULLSCREEN_DIALOG")
    Q:SetToplevel(true)
    Q:EnableMouse(true)
    S.Backdrop(Q)
    Q:Hide()
    Q.title = S.Text(Q, "GameFontNormal", S.GOLD[1], S.GOLD[2], S.GOLD[3])
    Q.title:SetPoint("TOPLEFT", S.PAD, -12)
    Q.title:SetWidth(QW - 2 * S.PAD)
    Q.text = S.Text(Q, "GameFontHighlightSmall")
    Q.text:SetWidth(QW - 2 * S.PAD)
    Q.text:SetSpacing(2)
    Q.foot = S.Text(Q, "GameFontDisableSmall")
    Q.foot:SetWidth(QW - 2 * S.PAD)
    Q.edit = CreateFrame("EditBox", nil, Q, "InputBoxTemplate")
    Q.edit:SetSize(QW - 2 * S.PAD - 8, 22)
    Q.edit:SetAutoFocus(true)
    Q.edit:SetMaxLetters(24)
    Q.yes = S.RedButton(Q, "Yes", 140)
    Q.no = S.RedButton(Q, "No", 140)
    Q.edit:SetScript("OnEscapePressed", function() Q:Hide() end)
    Q.edit:SetScript("OnEnterPressed", function() Q.yes:Click() end)
  end
  Q.owner = o.owner
  if o.owner and not o.owner.closesPopup then
    o.owner.closesPopup = true
    o.owner:HookScript("OnHide", function(self) if Q.owner == self then Q:Hide() end end)
  end
  Q.title:SetText(o.title)
  local top = -18 - math.max(Q.title:GetStringHeight(), 14)
  Q.text:ClearAllPoints()
  Q.text:SetPoint("TOPLEFT", S.PAD, top)
  Q.text:SetText(o.text or "")
  local y = top - 4 - Q.text:GetStringHeight()
  if o.edit then
    Q.edit:ClearAllPoints()
    Q.edit:SetPoint("TOPLEFT", S.PAD + 6, y - 4)
    Q.edit:SetText(o.edit)
    Q.edit:HighlightText()
    Q.edit:Show()
    y = y - 32
  else
    Q.edit:Hide()
  end
  Q.yes:ClearAllPoints() Q.yes:SetPoint("TOPLEFT", S.PAD, y - 6)
  Q.no:ClearAllPoints() Q.no:SetPoint("LEFT", Q.yes, "RIGHT", 8, 0)
  Q.yes:SetText(o.yes) Q.no:SetText(o.no or "Cancel")
  Q.yes:SetScript("OnClick", function() if o.onYes(Q.edit:GetText()) ~= false then Q:Hide() end end)
  Q.no:SetScript("OnClick", function() Q:Hide() if o.onNo then o.onNo() end end)
  y = y - 36
  Q.foot:ClearAllPoints() Q.foot:SetPoint("TOPLEFT", S.PAD, y)
  Q.foot:SetText(o.foot or "")
  if o.foot then y = y - Q.foot:GetStringHeight() - 4 end
  Q:SetHeight(-y + 10)
  Q:SetScale(S.Scale())
  Q:Show()
  Q:Raise()
  return Q
end

-- Size and place -----------------------------------------------------------------------------
-- One Size setting per addon, in percent, for all its windows: a slider in the settings and a
-- corner to drag on the window.

S.SIZE_MIN, S.SIZE_MAX, S.SIZE_STEP = 70, 150, 5
local function Clamp(pct) return math.max(S.SIZE_MIN, math.min(S.SIZE_MAX, pct)) end
local function Step(pct) return Clamp(math.floor(pct / S.SIZE_STEP + 0.5) * S.SIZE_STEP) end
function S.Scale() return Clamp(tonumber(Setting("size", 100)) or 100) / 100 end

local sized = {}
-- Follow the Size setting.
function S.Sized(f) sized[#sized + 1] = f f:SetScale(S.Scale()) end

local function PinTopLeft(f, scale, left, top)
  f:SetScale(scale)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale)
end

-- A dragged window grows from its top-left corner; anything else from where it's attached.
local function Rescale(f, scale)
  local left, top = f.savePlace and f:IsShown() and f:GetLeft(), f:GetTop()
  local old = f:GetScale()
  if left and top and old and old ~= scale then
    PinTopLeft(f, scale, left * old, top * old)
    f.savePlace()
  else
    f:SetScale(scale)
  end
end
function S.ApplyScale() for _, f in ipairs(sized) do Rescale(f, S.Scale()) end end

-- A window you can drag, that comes back where you left it. Call f.RestorePlace() before showing it.
function S.Movable(f, key)
  key = key or "window"
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  function f.savePlace()
    local s = cfg.settings()
    local point, _, rel, x, y = f:GetPoint(1)
    if s and point then s[key] = { point = point, rel = rel, x = x, y = y, scale = f:GetScale() } end
  end
  function f.RestorePlace()
    local pos, scale = Setting(key), S.Scale()
    f:SetScale(scale)
    f:ClearAllPoints()
    if pos then
      local k = (pos.scale or scale) / scale   -- offsets are in the window's own size
      f:SetPoint(pos.point, UIParent, pos.rel or pos.point, pos.x * k, pos.y * k)
    else
      f:SetPoint("CENTER")
    end
  end
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() f.savePlace() end)
end

function S.Grip(f, onDone)
  local g = CreateFrame("Button", nil, f)
  g:SetSize(18, 18)
  g:SetPoint("BOTTOMRIGHT", -3, 3)
  g:SetFrameLevel(f:GetFrameLevel() + 10)
  g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  S.Tip(g, { "Size", "Drag this corner to make " .. cfg.name .. " bigger or smaller. Also in Options > AddOns > " .. cfg.name .. "." })
  local function CursorX() return (GetCursorPosition()) / UIParent:GetEffectiveScale() end
  local done
  g:SetScript("OnMouseDown", function(self)
    local s0 = f:GetScale()
    local left, top, w = f:GetLeft() * s0, f:GetTop() * s0, f:GetWidth() * s0
    local x0 = CursorX()
    local function To(scale)
      if f.savePlace then PinTopLeft(f, scale, left, top) else f:SetScale(scale) end
    end
    self:SetScript("OnUpdate", function() To(Clamp(100 * s0 * (w + CursorX() - x0) / w) / 100) end)
    done = function()
      done = nil
      self:SetScript("OnUpdate", nil)
      local pct = Step(f:GetScale() * 100)
      To(pct / 100)
      if f.savePlace then f.savePlace() end
      S.SetSize(pct)
      if onDone then onDone(pct) end
    end
  end)
  g:SetScript("OnMouseUp", function() if done then done() end end)
  g:SetScript("OnHide", function() if done then done() end end)
  return g
end

local function Changed(key, v)
  Log("setting: %s = %s", key, tostring(v))
  if key == "palette" then S.PaintTicks() end
  -- Tell an open settings page, so its slider or list shows the new value.
  local setting = S.controls and S.controls[key]
  if setting and setting.NotifyUpdate then setting:NotifyUpdate() end
  if cfg.changed then cfg.changed(key, v) end
end
local watch = CreateFrame("Frame")
watch:RegisterEvent("CVAR_UPDATE")
watch:SetScript("OnEvent", function(_, _, name)
  name = type(name) == "string" and name:lower() or ""
  if name ~= "colorblindsimulator" and name ~= "colorblindmode" or not cfg.settings() then return end
  S.PaintTicks()
  if cfg.changed then cfg.changed("palette", Setting("palette", "default")) end
end)
function S.SetSize(pct)
  local s = cfg.settings()
  pct = Step(pct)
  if not s or s.size == pct then return end
  s.size = pct
  S.ApplyScale()
  Changed("size", pct)
end

-- Settings panel (Options > AddOns) ------------------------------------------------------------
-- The page: the addon's own sections first, then "Easy to see" (colours, size), then
-- "Minimap" if it has a button.
--   local o = S.Options()               -- nil when this client has no settings panel
--   o:Header("When you log in") o:Toggle(...) o:Choice(...) o:EasyToSee() o:Minimap(get, set)
--   o:Done()

local function VarType(v)
  local vt, t = Settings.VarType, type(v)
  return vt and ({ boolean = vt.Boolean, number = vt.Number, string = vt.String })[t] or t
end

local O = {}
O.__index = O
function S.Options(sub, parent)
  if not (Settings and Settings.RegisterVerticalLayoutCategory) then return nil end
  local o = setmetatable({}, O)
  if sub then
    if not Settings.RegisterVerticalLayoutSubcategory then return nil end
    o.category, o.layout = Settings.RegisterVerticalLayoutSubcategory(parent.category, sub)
  else
    o.category, o.layout = Settings.RegisterVerticalLayoutCategory(cfg.name)
  end
  return o
end
-- Setting names are shared by every addon: prefix them.
function O:Proxy(key, label, default, get, set)
  local setting = Settings.RegisterProxySetting(self.category, cfg.prefix .. "_" .. key, VarType(default), label, default, get, set)
  S.controls = S.controls or {}
  S.controls[key] = type(setting) == "table" and setting or nil
  return setting
end
function O:Header(label)
  if CreateSettingsListSectionHeaderInitializer then
    self.layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(label))
  end
end
function O:Toggle(key, label, default, get, set, tip)
  local create = Settings.CreateCheckbox or Settings.CreateCheckBox
  create(self.category, self:Proxy(key, label, default, get, set), tip)
end
-- values = { { value, "What it says" }, ... }
function O:Choice(key, label, default, get, set, values, tip)
  local create = Settings.CreateDropdown or Settings.CreateDropDown
  create(self.category, self:Proxy(key, label, default, get, set), function()
    local c = Settings.CreateControlTextContainer()
    for _, v in ipairs(values) do c:Add(v[1], v[2]) end
    return c:GetData()
  end, tip)
end
-- A slider, or a list on a client without sliders.
function O:Slider(key, label, default, get, set, min, max, step, format, tip)
  if Settings.CreateSlider and Settings.CreateSliderOptions then
    local opts = Settings.CreateSliderOptions(min, max, step)
    if opts.SetLabelFormatter and MinimalSliderWithSteppersMixin then
      opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, format)
    end
    Settings.CreateSlider(self.category, self:Proxy(key, label, default, get, set), opts, tip)
  else
    local values = {}
    for v = min, max, step do values[#values + 1] = { v, format(v) } end
    self:Choice(key, label, default, get, set, values, tip)
  end
end

function O:EasyToSee()
  self:Header("Easy to see")
  -- Each choice shows a square and a word in its own colours, for the kinds of line it changes.
  local values = {}
  for _, key in ipairs(S.PALETTE_ORDER) do
    local p, parts = S.PALETTES[key], {}
    for _, sample in ipairs(cfg.samples or { { "good", "done" }, { "warn", "warning" } }) do
      local c = p[sample[1]]
      parts[#parts + 1] = ("|T%s:12:12:0:0:8:8:0:8:0:8:%d:%d:%d|t %s"):format(WHITE, c[1] * 255, c[2] * 255, c[3] * 255, S.Paint(c, sample[2]))
    end
    values[#values + 1] = { key, p.label .. "   " .. table.concat(parts, "   ") }
  end
  self:Choice("palette", "Colours", "default", function() return Setting("palette", "default") end,
    function(v) local s = cfg.settings() if s then s.palette = v Changed("palette", v) end end, values,
    (cfg.colours and (cfg.colours .. "\n\n") or "") .. "For colour blindness. \"Match the game\" follows Options > Accessibility > Colorblind Filter. Every colour also has a tick, a warning sign or a word, so nothing relies on colour alone.")
  if cfg.classNames then
    self:Toggle("classNames", "Show class names", false, S.ShowClass,
      function(v) local s = cfg.settings() if s then s.classNames = v == true Changed("classNames", v) end end,
      "Writes each character's class under its name, so you don't have to tell it by colour. On by itself if the game's UI Colorblind Mode is on.")
  end
  self:Slider("size", "Size", 100, function() return math.floor(S.Scale() * 100 + 0.5) end, S.SetSize, S.SIZE_MIN, S.SIZE_MAX, S.SIZE_STEP,
    function(v) return math.floor(v + 0.5) .. "%" end,
    "How big every " .. cfg.name .. " window is. You can also drag the window's bottom-right corner.")
end
function O:Minimap(get, set)
  self:Header("Minimap")
  self:Toggle("minimap", "Minimap button", true, get, set, "Left-click opens the window, right-click opens these settings.")
end
function O:Done()
  Settings.RegisterAddOnCategory(self.category)
  S.page = self
end
function S.OpenOptions()
  if S.page then Settings.OpenToCategory(S.page.category:GetID()) else S.Say("the settings panel isn't available on this client.") end
end

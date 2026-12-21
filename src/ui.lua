local _, NS = ...
local DB, R, T, S = NS.DB, NS.Rules, NS.Tracker, NS.Style

-- The /rested window: one row per character, built once and repainted.

local UI = {}
NS.UI = UI

local WIDTH, PAD = 744, S.PAD
local ROW_H, MAX_ROW_H = 40, 28
local COL = { name = 14, level = 206, where = 246, rested = 456, restedW = 160 }

-- Shared colours (Style.lua). Full and resting follow the palette setting; each
-- also has its own words, and full a warning sign.
local C = { text = S.Hex(S.BODY), dim = S.Hex(S.QUIET), gold = S.Hex(S.GOLD) }
local Q = S.QUIET

local function paint(s, color) return "|c" .. color .. s .. "|r" end

local frame, colHeader, footer, empty
local body, list, thumb -- the rows scroll inside body once they outgrow the screen
local contentH, viewH = 0, 0
local rows, maxRows, hiddenRows = {}, {}, {}
local ticker
local showHidden = false -- this session only: list "don't track" characters

-- ---------------------------------------------------------------- data -----

local function entries()
    local now = time()
    local list, maxed, hidden, rulesets = {}, {}, {}, {}
    local nRulesets, pinned = 0, nil
    for g, c in pairs(DB.Chars()) do
        if c.ignored then
            hidden[#hidden + 1] = { guid = g, c = c, hidden = true }
        elseif c.ts then
            local e = { guid = g, c = c, current = T.IsCurrent(g) }
            e.p = R.Project(c, now, e.current)
            if e.current and not e.p.maxLevel then
                -- The character you're playing sits above the sort, not in it.
                e.pinned = true
                pinned = e
            elseif e.p.maxLevel then
                maxed[#maxed + 1] = e
            else
                list[#list + 1] = e
            end
            local rs = c.ruleset or "?"
            if not rulesets[rs] then rulesets[rs] = true; nRulesets = nRulesets + 1 end
        end
    end
    local sortBy = DB.Get("sortBy")
    local function byName(a, b) return (a.c.name or "") < (b.c.name or "") end
    if sortBy == "name" then
        table.sort(list, byName)
    elseif sortBy == "level" then
        table.sort(list, function(a, b)
            if a.c.level ~= b.c.level then return (a.c.level or 0) > (b.c.level or 0) end
            return byName(a, b)
        end)
    else
        -- Full soonest: already full first (longest-wasting at the top), then by
        -- fill time; characters that never fill (online, not resting) last.
        table.sort(list, function(a, b)
            local fa, fb = a.p.fullAt or math.huge, b.p.fullAt or math.huge
            if fa ~= fb then return fa < fb end
            return byName(a, b)
        end)
    end
    table.sort(maxed, byName)
    table.sort(hidden, byName)
    if pinned then table.insert(list, 1, pinned) end
    return list, maxed, hidden, nRulesets > 1, now
end

function UI.RestedText(p)
    local fmt = DB.Get("restedFormat")
    local pct = math.floor(p.bubbles * R.BUBBLE * 100 + 0.5)
    local b = string.format("%d / %d", math.floor(p.bubbles), math.floor(p.capBubbles + 0.5))
    if fmt == "percent" then return pct .. "% of a level" end
    if fmt == "both" then return b .. " · " .. pct .. "%" end
    return b .. " bubbles"
end

local function uncertain(c)
    return c.rank == nil or not c.resting
end

-- ------------------------------------------------------------- tooltip -----

local function showTooltip(row)
    local e = row.entry
    if not e then return end
    local c, p, now = e.c, e.p, time()
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(NS.ColoredName(c))
    if e.hidden then
        GameTooltip:AddLine("Not tracked: hidden from the window and the login summary", Q[1], Q[2], Q[3], true)
        S.TipHint("Right-click: track again, or forget")
        GameTooltip:Show()
        return
    end
    GameTooltip:AddLine(string.format("Level %d %s · %s", c.level or 0, S.ClassLabel(c.class),
        c.ruleset or "?"), Q[1], Q[2], Q[3])
    if p.maxLevel then
        GameTooltip:AddLine("Max level: no rested XP", Q[1], Q[2], Q[3])
        GameTooltip:Show()
        return
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Rested now", R.CommaNumber(p.rested) .. " / " .. R.CommaNumber(p.cap) .. " XP", Q[1], Q[2], Q[3], 1, 1, 1)
    GameTooltip:AddDoubleLine("Bubbles", string.format("%d / %d · %d%% of a level",
        math.floor(p.bubbles), math.floor(p.capBubbles + 0.5), math.floor(p.bubbles * 5 + 0.5)), Q[1], Q[2], Q[3], 1, 1, 1)
    local fullLine
    if p.isFull then
        fullLine = "full for " .. R.Duration(now - p.fullAt)
    elseif p.fullAt then
        fullLine = R.Duration(p.fullAt - now) .. " (" .. date("%a %H:%M", p.fullAt) .. ")"
    else
        fullLine = "paused, not resting"
    end
    GameTooltip:AddDoubleLine("Full in", fullLine, Q[1], Q[2], Q[3], 1, 1, 1)
    GameTooltip:AddLine(" ")
    local where = c.zone or "?"
    if c.subzone then where = c.subzone .. ", " .. where end
    if e.current then
        GameTooltip:AddDoubleLine("Now", where, Q[1], Q[2], Q[3], 1, 1, 1)
    else
        GameTooltip:AddDoubleLine("Logged out", where .. " · " .. date("%a %H:%M", c.ts), Q[1], Q[2], Q[3], 1, 1, 1)
    end
    local per8 = (p.rate or 0) * 8 * 3600 / (c.xpMax or 1) * 100
    if c.resting then
        GameTooltip:AddDoubleLine("Resting", string.format("inn / city, %.1f%% per 8h", per8), Q[1], Q[2], Q[3], S.Color("info"))
    elseif e.current then
        GameTooltip:AddDoubleLine("Resting", "no, not gaining while online", Q[1], Q[2], Q[3], 1, 1, 1)
    else
        GameTooltip:AddDoubleLine("Resting", string.format("out in the world, %.1f%% per 8h (unconfirmed)", per8), Q[1], Q[2], Q[3], 1, 1, 1)
    end
    local rankText
    if c.rankManual ~= nil then rankText = "rank " .. c.rankManual .. " (set by hand)"
    elseif c.rank ~= nil then rankText = "rank " .. c.rank .. " (from Legacy tree)"
    else rankText = "not read yet, assumed 0" end
    GameTooltip:AddDoubleLine("Well Rested", rankText,
        Q[1], Q[2], Q[3], 1, 1, 1)
    -- Explain the "?" the row puts on Full in (see uncertain()).
    if c.rank == nil then
        GameTooltip:AddLine("? = estimate until you log in once to read Well Rested", Q[1], Q[2], Q[3], true)
    elseif not c.resting then
        GameTooltip:AddLine("? = estimate: the out-of-inn rate is unconfirmed", Q[1], Q[2], Q[3], true)
    end
    local m = NS.DEV and c.lastMeasure
    if m then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Measured on last login", Q[1], Q[2], Q[3])
        if m.hitCap then
            GameTooltip:AddLine(string.format("at cap: %d%% of a level", math.floor(m.afterPctLevel + 0.5)), 1, 1, 1)
        else
            GameTooltip:AddLine(string.format("%.3f%% of a level / hour (formula %.3f%%)", m.measured, m.formula), 1, 1, 1)
        end
    end
    GameTooltip:AddLine(" ")
    S.TipHint("Right-click: Well Rested rank, don't track, or forget")
    GameTooltip:Show()
end

-- ---------------------------------------------------------------- menu -----

function UI.AskForget(guid, c)
    S.Popup({
        owner = frame,
        title = "Forget " .. NS.FullName(c) .. "?",
        text = "Removes this character and its rested XP from the list. It comes back the next time you log in to it.",
        yes = "Forget",
        onYes = function() DB.Forget(guid) UI.Refresh() end,
    })
end

local function openMenu(row)
    local e = row.entry
    if not (e and MenuUtil and MenuUtil.CreateContextMenu) then return end
    local c = e.c
    MenuUtil.CreateContextMenu(row, function(_, root)
        root:CreateTitle(NS.FullName(c))
        if c.ignored then
            root:CreateButton("Track again", function()
                c.ignored = nil
                UI.Refresh()
            end)
            root:CreateButton("Forget character...", function() UI.AskForget(e.guid, c) end)
            return
        end
        local rank = root:CreateButton("Well Rested rank")
        local function isRank(v) return c.rankManual == v end
        local function setRank(v)
            c.rankManual = v
            T.ApplyRank(c)
            UI.Refresh()
        end
        rank:CreateRadio("Auto-detect", function() return c.rankManual == nil end, function() setRank(nil) end)
        for r = 0, R.MAX_RANK do
            rank:CreateRadio(tostring(r), isRank, setRank, r)
        end
        root:CreateButton("Don't track", function()
            c.ignored = true
            UI.Refresh()
        end)
        root:CreateButton("Forget character...", function() UI.AskForget(e.guid, c) end)
    end)
end

-- --------------------------------------------------------------- build -----

local function text(parent, template, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local solid = S.Solid

-- Scroll the rows to `v` (clamped), and move the thumb on the right edge to match.
local function scrollTo(v)
    local maxScroll = math.max(0, contentH - viewH)
    v = math.max(0, math.min(maxScroll, v or 0))
    body:SetVerticalScroll(v)
    if maxScroll <= 0 then thumb:Hide(); return end
    local h = math.max(24, viewH * viewH / contentH)
    thumb:SetHeight(h)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", body, "TOPRIGHT", -1, -(viewH - h) * v / maxScroll)
    thumb:Show()
end

local function makeRow(i)
    local row = S.Row(list) -- picked = the character you're playing
    row:SetSize(WIDTH - 4, ROW_H)
    row:RegisterForClicks("RightButtonUp")
    row.divider = solid(row, "BORDER", S.EDGE)
    row.divider:SetPoint("BOTTOMLEFT"); row.divider:SetPoint("BOTTOMRIGHT"); row.divider:SetHeight(2)

    row.name = text(row, "GameFontNormal")
    row.name:SetWidth(COL.level - COL.name - 8)
    row.nameSub = text(row, "GameFontDisableSmall")
    row.nameSub:SetPoint("BOTTOMLEFT", COL.name, 7)
    row.nameSub:SetWidth(COL.level - COL.name - 8)
    row.level = text(row, "GameFontHighlight")
    row.level:SetPoint("LEFT", COL.level, 0)
    row.zone = text(row, "GameFontHighlightSmall")
    row.zone:SetPoint("TOPLEFT", COL.where, -7)
    row.zone:SetWidth(COL.rested - COL.where - 10)
    row.rest = text(row, "GameFontHighlightSmall")
    row.rest:SetPoint("BOTTOMLEFT", COL.where, 7)
    row.restedText = text(row, "GameFontHighlightSmall")
    row.restedText:SetPoint("TOPLEFT", COL.rested, -7)
    row.bar = CreateFrame("StatusBar", nil, row)
    row.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    row.bar:SetMinMaxValues(0, 1)
    row.bar:SetSize(COL.restedW, 6)
    row.bar:SetPoint("BOTTOMLEFT", COL.rested, 9)
    local barBg = solid(row.bar, "BACKGROUND", { 0.15, 0.13, 0.11, 1 })
    barBg:SetAllPoints()
    row.full = text(row, "GameFontNormal", "RIGHT")
    row.full:SetPoint("TOPRIGHT", -PAD, -6)
    row.fullSub = text(row, "GameFontDisableSmall", "RIGHT")
    row.fullSub:SetPoint("BOTTOMRIGHT", -PAD, 7)

    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then openMenu(self) end
    end)
    rows[i] = row
    return row
end

-- Dimmed one-line rows, used for max-level and hidden characters.
local function makeDimRow(pool, i)
    local row = CreateFrame("Button", nil, list)
    row:SetSize(WIDTH - 4, MAX_ROW_H)
    row:RegisterForClicks("RightButtonUp")
    local bg = solid(row, "BACKGROUND", { 0.07, 0.066, 0.063, 1 })
    bg:SetAllPoints()
    local line = solid(row, "BORDER", S.LINE)
    line:SetPoint("TOPLEFT"); line:SetPoint("TOPRIGHT"); line:SetHeight(1)
    row.name = text(row, "GameFontDisable")
    row.name:SetPoint("LEFT", COL.name, 0)
    row.level = text(row, "GameFontDisable")
    row.level:SetPoint("LEFT", COL.level, 0)
    row.note = text(row, "GameFontDisableSmall")
    row.note:SetPoint("LEFT", COL.rested, 0)
    row:SetScript("OnEnter", showTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then openMenu(self) end
    end)
    pool[i] = row
    return row
end

local function build()
    frame = CreateFrame("Frame", "RestedAltsFrame", UIParent, "BackdropTemplate")
    frame:SetWidth(WIDTH)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    S.Backdrop(frame)
    S.Movable(frame)
    S.Sized(frame)
    tinsert(UISpecialFrames, "RestedAltsFrame") -- Escape closes it

    local title = S.Header(frame, "RestedAlts")
    frame.subtitle = text(frame, "GameFontDisableSmall")
    frame.subtitle:SetPoint("LEFT", title, "RIGHT", 10, -1)
    S.Gear(frame, S.Close(frame), function() NS.Options.Open() end)
    S.Grip(frame)

    colHeader = CreateFrame("Frame", nil, frame)
    colHeader:SetSize(WIDTH - 4, 24)
    colHeader:SetPoint("TOPLEFT", 2, -40)
    local function col(label, x, justify)
        local fs = S.Heading(colHeader, label)
        if justify == "RIGHT" then fs:SetPoint("RIGHT", -PAD, 0) else fs:SetPoint("LEFT", x, 0) end
    end
    col("Character", COL.name)
    col("Lvl", COL.level)
    col("Logged out at", COL.where)
    col("Rested", COL.rested)
    col("Full in", 0, "RIGHT")

    body = CreateFrame("ScrollFrame", nil, frame)
    body:SetPoint("TOPLEFT", 2, -64)
    body:SetWidth(WIDTH - 4)
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", function(self, delta)
        scrollTo((self:GetVerticalScroll() or 0) - delta * ROW_H * 2)
    end)
    list = CreateFrame("Frame", nil, body)
    list:SetWidth(WIDTH - 4)
    body:SetScrollChild(list)
    thumb = solid(body, "OVERLAY", { S.GOLD[1], S.GOLD[2], S.GOLD[3], 0.6 })
    thumb:SetWidth(3)
    thumb:Hide()

    empty = text(frame, "GameFontDisable", "CENTER")
    empty:SetText("No characters yet. Log in to each alt once and it will appear here.")

    footer = CreateFrame("Frame", nil, frame)
    footer:SetSize(WIDTH - 4, 26)
    local fl = solid(footer, "BORDER", S.LINE)
    fl:SetPoint("TOPLEFT"); fl:SetPoint("TOPRIGHT"); fl:SetHeight(1)
    local right = text(footer, "GameFontDisableSmall", "RIGHT")
    right:SetPoint("RIGHT", -PAD - 12, 0) -- clear of the size corner
    right:SetText("Right-click a row for options")
    footer.hint = right
    -- "Show 2 hidden": the way back to characters marked "Don't track".
    footer.hiddenToggle = S.Link(footer, "", function()
        showHidden = not showHidden
        UI.Refresh()
    end, true)
    footer.hiddenToggle:SetPoint("LEFT", PAD, 0)

    frame:SetScript("OnShow", function()
        UI.Refresh()
        if not ticker then ticker = C_Timer.NewTicker(30, UI.Refresh) end
    end)
    frame:SetScript("OnHide", function()
        if ticker then ticker:Cancel(); ticker = nil end
    end)
    frame:Hide()
end

-- --------------------------------------------------------------- paint -----

local function paintRow(row, e, showRuleset, now)
    local c, p = e.c, e.p
    row.entry = e
    -- Full name on top; class (if asked for), ruleset and "playing now" go on the line under it.
    row.name:SetText(NS.ColoredName(c))
    local sub = {}
    if S.ShowClass() and c.class then sub[#sub + 1] = S.ClassLabel(c.class) end
    if showRuleset and c.ruleset then sub[#sub + 1] = c.ruleset end
    if e.current then sub[#sub + 1] = "playing now" end
    row.name:ClearAllPoints()
    if #sub > 0 then
        row.name:SetPoint("TOPLEFT", COL.name, -7)
        row.nameSub:SetText(table.concat(sub, " · "))
    else
        row.name:SetPoint("LEFT", COL.name, 0)
        row.nameSub:SetText("")
    end
    row.level:SetText(c.level or "?")
    row.zone:SetText(c.zone or "?")
    if c.resting then
        row.rest:SetText(S.Paint(S.ColorOf("info"), "inn / city"))
    elseif e.current then
        row.rest:SetText(paint("not resting", C.dim))
    else
        row.rest:SetText(paint("out in the world, slow", C.dim))
    end
    row.restedText:SetText(UI.RestedText(p))
    row.bar:SetValue(p.cap > 0 and p.rested / p.cap or 0)
    local bar = p.isFull and S.ColorOf("warn") or (c.resting and S.ColorOf("info") or S.QUIET)
    row.bar:SetStatusBarColor(bar[1], bar[2], bar[3])

    row:SetPicked(e.pinned == true)
    row.divider:SetShown(e.pinned == true)

    local q = uncertain(c) and " ?" or ""
    if p.noData then
        row.restedText:SetText(paint("no XP data yet", C.dim))
        row.full:SetText(paint("?", C.dim))
        row.fullSub:SetText("log in once to fix")
    elseif e.pinned and not p.isFull and not c.resting then
        row.full:SetText(paint("online", C.text))
        row.fullSub:SetText("not gaining")
    elseif e.pinned and not p.isFull and p.fullAt then
        row.full:SetText(paint(R.Duration(p.fullAt - now) .. (c.rank == nil and " ?" or ""), C.text))
        row.fullSub:SetText("resting now")
    elseif p.isFull then
        row.full:SetText(S.Marked("warn", "FULL"))
        row.fullSub:SetText("wasting " .. R.Duration(now - p.fullAt))
    elseif not p.fullAt then
        row.full:SetText(paint("paused", C.dim))
        row.fullSub:SetText("rest in an inn or city")
    else
        local left = p.fullAt - now
        local soon = left <= (DB.Get("soonHours") or 24) * 3600
        local color = soon and C.gold or (c.resting and C.text or C.dim)
        row.full:SetText(paint(R.Duration(left) .. q, color))
        if soon then
            row.fullSub:SetText("filling soon")
        elseif not c.resting then
            row.fullSub:SetText("4x slower")
        elseif c.rank then
            row.fullSub:SetText("Well Rested " .. c.rank)
        else
            row.fullSub:SetText(e.current and "online" or "")
        end
    end
    row:Show()
end

function UI.Refresh()
    if not frame or not frame:IsShown() then return end
    local chars, maxed, hidden, showRuleset, now = entries()
    if DB.Get("maxLevel") == "hidden" then maxed = {} end

    local y = 0
    for i, e in ipairs(chars) do
        local row = rows[i] or makeRow(i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, y)
        paintRow(row, e, showRuleset, now)
        y = y - ROW_H
    end
    for i = #chars + 1, #rows do rows[i]:Hide(); rows[i].entry = nil end

    for i, e in ipairs(maxed) do
        local row = maxRows[i] or makeDimRow(maxRows, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, y)
        row.entry = e
        row.name:SetText(NS.FullName(e.c) .. ((showRuleset and e.c.ruleset) and (" · " .. e.c.ruleset) or ""))
        row.level:SetText(e.c.level or "?")
        row.note:SetText((S.ShowClass() and e.c.class and (S.ClassLabel(e.c.class) .. ", ") or "") .. "max level")
        row:Show()
        y = y - MAX_ROW_H
    end
    for i = #maxed + 1, #maxRows do maxRows[i]:Hide(); maxRows[i].entry = nil end

    local shownHidden = showHidden and hidden or {}
    for i, e in ipairs(shownHidden) do
        local row = hiddenRows[i] or makeDimRow(hiddenRows, i)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, y)
        row.entry = e
        row.name:SetText(NS.FullName(e.c) .. ((showRuleset and e.c.ruleset) and (" · " .. e.c.ruleset) or ""))
        row.level:SetText(e.c.level or "?")
        row.note:SetText((S.ShowClass() and e.c.class and (S.ClassLabel(e.c.class) .. ", ") or "") .. "not tracked: right-click to track again")
        row:Show()
        y = y - MAX_ROW_H
    end
    for i = #shownHidden + 1, #hiddenRows do hiddenRows[i]:Hide(); hiddenRows[i].entry = nil end

    local toggle = footer.hiddenToggle
    if #hidden > 0 then
        toggle:SetLabel(string.format(showHidden and "Hide %d again" or "+ Show %d hidden", #hidden))
        toggle:Show()
    else
        showHidden = false
        toggle:Hide()
    end

    -- At most 80% of the screen; past that the rows scroll.
    contentH = -y
    local screen = (UIParent:GetHeight() or 768) / (frame:GetScale() or 1)
    viewH = math.min(contentH, math.max(ROW_H * 3, math.floor(screen * 0.8) - 64 - 28))
    list:SetHeight(math.max(contentH, 1))
    body:SetHeight(math.max(viewH, 1))
    scrollTo(body:GetVerticalScroll())
    footer.hint:SetText(contentH > viewH and "Scroll for more · right-click a row for options" or "Right-click a row for options")
    y = -64 - viewH

    local count = #chars + #maxed
    if count == 0 and #shownHidden == 0 then
        empty:SetText(#hidden > 0 and "Every character is hidden. Click \"+ Show hidden\" below to track one again."
            or "No characters yet. Log in to each alt once and it will appear here.")
        empty:ClearAllPoints()
        empty:SetPoint("TOP", frame, "TOP", 0, y - 16)
        empty:Show()
        y = y - 48
    else
        empty:Hide()
    end
    footer:ClearAllPoints()
    footer:SetPoint("TOPLEFT", 2, y)
    frame:SetHeight(-y + 28)

    local sortLabel = ({ soonest = "full soonest", name = "name", level = "level" })[DB.Get("sortBy")] or "full soonest"
    frame.subtitle:SetText(string.format("%d character%s · sorted by %s", count, count == 1 and "" or "s", sortLabel))
end

function UI.Show()
    if not frame then build() end
    if not frame:IsShown() then frame.RestorePlace() end
    frame:Show()
end

function UI.Toggle()
    if frame and frame:IsShown() then frame:Hide() else UI.Show() end
end

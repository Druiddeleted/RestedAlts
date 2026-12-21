local _, NS = ...
local DB, R = NS.DB, NS.Rules

-- Snapshots of the logged-in character, the login measurement against the
-- previous snapshot, the login summary and the logout warning.

local T = {}
NS.Tracker = T

T.WELL_RESTED = 1225478

local guid
local ready = false -- no snapshot until the login measurement has read the old one

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

local function show(v)
    if v == nil then return "nil" end
    if type(v) == "table" then
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. show(x) end
        table.sort(parts)
        return "{" .. table.concat(parts, "; ") .. "}"
    end
    return tostring(v)
end

local function live()
    local level = UnitLevel("player") or 0
    local cap = call(GetMaxPlayerLevel)
    return {
        level = level,
        maxLevel = cap ~= nil and level >= cap,
        xp = UnitXP("player") or 0,
        xpMax = UnitXPMax("player") or 0,
        rested = GetXPExhaustion() or 0, -- nil when there is none
        resting = IsResting() and true or false,
    }
end

function T.GUID() return guid end
function T.Current() return DB.Char(guid) end
function T.IsCurrent(g) return g == guid end

-- Forever names are "First Family" (UnitName's 2nd value is the family name).
function NS.FullName(c)
    local name = c.name or "?"
    if c.family and c.family ~= "" then name = name .. " " .. c.family end
    return name
end

-- Class-coloured full name.
function NS.ColoredName(c)
    local name = NS.FullName(c)
    if not c.class then return name end
    return NS.Style.Paint({ NS.Style.ClassColor(c.class) }, name)
end

-- For chat: with "Show class names" on, the class follows the name.
function NS.ChatName(c)
    return NS.ColoredName(c) .. (NS.Style.ShowClass() and c.class and (" (" .. NS.Style.ClassLabel(c.class) .. ")") or "")
end

-- Well Rested is a node in the Legacy talent trees, read the way Blizzard's
-- Legacy UI reads them: C_Traits.GetConfigIDByTreeID(tree) for the character's
-- config, then GetNodeInfo(config, node). The spell itself is no use: its
-- description reads the top rank even at rank 0, and IsPlayerSpell stays
-- false at rank 5 (DESIGN.md).
local TREES = { 1187, 1188, 1189 } -- Professions, Adventure, Progression

local function trees()
    local k = Constants and Constants.LegacyConsts
    if k and k.LEGACY_TREE_ADVENTURE_ID then
        return { k.LEGACY_TREE_ADVENTURE_ID, k.LEGACY_TREE_PROFESSIONS_ID, k.LEGACY_TREE_PROGRESSION_ID }
    end
    return { TREES[2], TREES[1], TREES[3] }
end

-- The spell ID and name behind a tree node.
local function nodeSpell(configID, node)
    local entryID = (node.activeEntry and node.activeEntry.entryID) or (node.entryIDs and node.entryIDs[1])
    if not entryID then return nil end
    local entry = call(C_Traits.GetEntryInfo, configID, entryID)
    local def = entry and entry.definitionID and call(C_Traits.GetDefinitionInfo, entry.definitionID)
    if not def then return nil end
    local name = def.overrideName
    if (not name or name == "") and def.spellID and C_Spell then name = call(C_Spell.GetSpellName, def.spellID) end
    return def.spellID, name
end

-- Walk the trees for the Well Rested node. Node IDs are the same on every
-- character, so the answer is kept account-wide.
local function findNode()
    for _, treeID in ipairs(trees()) do
        local configID = treeID and call(C_Traits.GetConfigIDByTreeID, treeID)
        if configID then
            for _, nodeID in ipairs(call(C_Traits.GetTreeNodes, treeID) or {}) do
                local node = call(C_Traits.GetNodeInfo, configID, nodeID)
                if node then
                    local spellID, name = nodeSpell(configID, node)
                    if spellID == T.WELL_RESTED or name == "Well Rested" then
                        return { tree = treeID, node = nodeID }
                    end
                end
            end
        end
    end
end

-- The rank in this character's Legacy tree, or nil when the tree isn't loaded
-- yet (early in login) or the client has no Legacy trees.
function T.DetectRank()
    if not (C_Traits and C_Traits.GetConfigIDByTreeID and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo) then return nil end
    local db = RestedAltsDB
    local where = db.wellRestedNode
    for attempt = 1, 2 do
        if not where then
            where = findNode()
            if not where then return nil end
            db.wellRestedNode = where
        end
        local configID = call(C_Traits.GetConfigIDByTreeID, where.tree)
        if not configID then return nil end
        local node = call(C_Traits.GetNodeInfo, configID, where.node)
        if node and node.ID ~= 0 and node.maxRanks ~= 0 then
            -- currentRank counts points spent; activeEntry.rank isn't reliable on
            -- multi-rank Legacy nodes (SimulationCraft's Forever exporter).
            local rank = node.currentRank or node.ranksPurchased or node.activeRank or 0
            return math.max(0, math.min(R.MAX_RANK, rank))
        end
        where, db.wellRestedNode = nil, nil -- stale node: search again
    end
    return nil
end

-- A rank set by hand wins over the detected one.
function T.ApplyRank(c)
    if c.rankManual ~= nil then c.rank = c.rankManual else c.rank = c.rankDetected end
end

function T.Snapshot(reason)
    if not ready then return end
    local c = DB.EnsureChar(guid)
    if reason == "logout" then
        -- At a real logout UnitXPMax (and possibly the rest) already read 0, so
        -- trust the event-driven snapshots for the values and only stamp the time.
        c.ts = time()
        if DB.Recording() then
            local l = live()
            DB.Log("logout %s: L%d rested %s/%s (%.1f%% of a level) %s in %s, rank %s [at logout the API said rested %s/%s, resting %s]",
                c.name or "?", c.level or 0, R.CommaNumber(c.rested), R.CommaNumber(c.xpMax),
                (c.xpMax or 0) > 0 and c.rested / c.xpMax * 100 or 0,
                c.resting and "RESTING" or "world", c.zone or "?", tostring(c.rank),
                R.CommaNumber(l.rested), R.CommaNumber(l.xpMax), tostring(l.resting))
        end
        return
    end
    local name, family = UnitName("player")
    c.name, c.family = name, family -- Forever: 2nd value is the family name, not a realm
    c.class = select(2, UnitClass("player"))
    c.faction = UnitFactionGroup("player")
    c.realm = GetRealmName()
    c.region = call(GetCurrentRegionName)
    if C_GameRules then
        c.modeID = call(C_GameRules.GetCurrentGameModeRecordID)
        c.expPreset = call(C_GameRules.GetForeverExperiencePreset)
    end
    c.ruleset = R.RulesetLabel(c.modeID, c.realm)

    local l = live()
    c.level, c.maxLevel = l.level, l.maxLevel
    if l.xpMax > 0 or l.maxLevel then
        c.xp, c.xpMax, c.rested = l.xp, l.xpMax, l.rested
    end
    c.resting = l.resting
    -- Zone text is empty at login; keep the last real one rather than blanking it.
    local zone = GetZoneText()
    if zone and zone ~= "" then
        c.zone = zone
        local sub = GetSubZoneText()
        c.subzone = (sub and sub ~= "") and sub or nil
    end
    local detected = T.DetectRank()
    if detected ~= nil then c.rankDetected = detected end
    T.ApplyRank(c)
    c.ts = time()
    if NS.UI then NS.UI.Refresh() end
end

-- Rested XP and zone events arrive in bursts; one snapshot per frame is plenty.
local pending = false
function T.SnapshotSoon()
    if pending or not ready then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        T.Snapshot("update")
    end)
end

local function logObservation(c, o)
    if o.sameLevel then
        c.lastMeasure = {
            ts = time(), hours = o.hours, hitCap = o.hitCap, afterPctLevel = o.afterPctLevel,
            measured = o.measuredPctHour, formula = o.formulaPctHour,
        }
    end
    local fmtPct = function(v) return v and string.format("%.3f%%/h", v) or "?" end
    DB.Log("measure %s (%s): offline %.2fh %s, L%d, rank %s, rested %s -> %s (predicted %s, diff %s, now %.1f%% of a level); measured %s vs formula %s%s%s",
        c.name or "?", c.ruleset or "?", o.hours, o.resting and "RESTING" or "world",
        o.level or 0, tostring(o.rank),
        R.CommaNumber(o.before), R.CommaNumber(o.after), R.CommaNumber(o.predicted),
        R.CommaNumber(o.delta), o.afterPctLevel or 0,
        fmtPct(o.measuredPctHour), fmtPct(o.formulaPctHour),
        o.hitCap and " [at cap: measures the cap, not the rate]" or "",
        o.sameLevel and "" or " [level/XP changed: ignore]")
end

-- Everything the API will say about the Well Rested talent on this character.
-- Nobody knows yet whether its rank is readable; this is how we find out.
function T.ProbeWellRested(why)
    local id = T.WELL_RESTED
    local info = C_Spell and call(C_Spell.GetSpellInfo, id)
    local aura = C_UnitAuras and call(C_UnitAuras.GetPlayerAuraBySpellID, id)
    DB.Log("wellrested %s %s: IsPlayerSpell=%s IsSpellKnown=%s IsSpellKnownOrOverridesKnown=%s name=%s subtext=%s",
        why or "probe", UnitName("player") or "?",
        show(call(IsPlayerSpell, id)), show(call(IsSpellKnown, id)),
        show(call(IsSpellKnownOrOverridesKnown, id)),
        show(info and info.name), show(C_Spell and call(C_Spell.GetSpellSubtext, id)))
    DB.Log("  description=%s", show(C_Spell and call(C_Spell.GetSpellDescription, id)))
    DB.Log("  aura=%s", show(aura))
    local where = RestedAltsDB.wellRestedNode
    local configID = where and C_Traits and call(C_Traits.GetConfigIDByTreeID, where.tree)
    DB.Log("  legacy node=%s config=%s info=%s detectedRank=%s", show(where), show(configID),
        show(configID and call(C_Traits.GetNodeInfo, configID, where.node)), show(T.DetectRank()))
end

-- Identity values, for the record. The design was built on these (DESIGN.md).
function T.ProbeIdentity()
    DB.Log("identity %s: guid=%s realm=%s realmID=%s region=%s mode=%s preset=%s",
        UnitName("player") or "?", show(UnitGUID("player")), show(GetRealmName()),
        show(call(GetRealmID)), show(call(GetCurrentRegionName)),
        show(C_GameRules and call(C_GameRules.GetCurrentGameModeRecordID)),
        show(C_GameRules and call(C_GameRules.GetForeverExperiencePreset)))
end

function T.Login()
    guid = UnitGUID("player")
    local prev = DB.Char(guid)
    if prev and DB.Recording() then
        local o = R.Observe(prev, live(), time())
        if o then logObservation(prev, o) end
    end
    if DB.Recording() then T.ProbeWellRested("login") end
    ready = true
    T.Snapshot("login")
    -- The Legacy tree can load before the TRAIT_* events are registered; read
    -- the Well Rested rank again once login has settled.
    C_Timer.After(5, T.SnapshotSoon)
end

function T.LoginSummary()
    if not DB.Get("loginSummary") then return end
    local now = time()
    local soonSecs = (DB.Get("soonHours") or 24) * 3600
    local full, soon = {}, {}
    for g, c in pairs(DB.Chars()) do
        if g ~= guid and not c.ignored and c.ts then
            local p = R.Project(c, now)
            if not p.maxLevel and p.fullAt then
                if p.isFull then
                    full[#full + 1] = { c = c, t = now - p.fullAt }
                elseif DB.Get("loginSoon") and p.fullAt - now <= soonSecs then
                    soon[#soon + 1] = { c = c, t = p.fullAt - now }
                end
            end
        end
    end
    if #full == 0 and #soon == 0 then return end
    table.sort(full, function(a, b) return a.t > b.t end)
    table.sort(soon, function(a, b) return a.t < b.t end)
    local parts = {}
    local function list(items, fmt)
        local out = {}
        for _, it in ipairs(items) do
            out[#out + 1] = string.format(fmt, NS.ChatName(it.c), R.Duration(it.t))
        end
        return table.concat(out, ", ")
    end
    if #full > 0 then parts[#parts + 1] = "Full: " .. list(full, "%s (wasting %s)") end
    if #soon > 0 then parts[#parts + 1] = "Filling soon: " .. list(soon, "%s (%s)") end
    NS.Say(table.concat(parts, " · ") .. ". Type /rested to see everyone.")
end

function T.LogoutWarning()
    if not DB.Get("logoutWarn") or IsResting() then return end
    local c = T.Current()
    if c and (c.maxLevel or c.ignored) then return end
    NS.Say(NS.Style.Marked("warn", "Not in a rested area:") .. " " .. (c and NS.ChatName(c) or "this character")
        .. " will build rested 4x slower here.")
end

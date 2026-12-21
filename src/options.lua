local _, NS = ...
local DB, R, T, S = NS.DB, NS.Rules, NS.Tracker, NS.Style

-- Options > AddOns > RestedAlts, laid out like the other addons' pages (see
-- Style.lua). Everything reads and writes through NS.DB, so the saved variable
-- stays the source of truth.

local O = {}
NS.Options = O

local function toggle(o, key, label, tip)
    o:Toggle(key, label, DB.DEFAULTS[key], function() return DB.Get(key) end,
        function(v) DB.Set(key, v and true or false) end, tip)
end

local function choice(o, key, label, values, tip)
    o:Choice(key, label, DB.DEFAULTS[key], function() return DB.Get(key) end,
        function(v) DB.Set(key, v) end, values, tip)
end

local function registerCharacter(parent)
    local c = T.Current()
    local o = c and S.Options("This character", parent)
    if not o then return end
    o:Header(string.format("%s, level %d", c.name or "?", c.level or 0))

    -- -1 stands for "auto-detect": the dropdown needs a value of the same type.
    local ranks = { { -1, "Auto-detect" } }
    for r = 0, R.MAX_RANK do ranks[#ranks + 1] = { r, tostring(r) } end
    o:Choice("rank", "Well Rested rank", -1, function() return c.rankManual or -1 end,
        function(v)
            c.rankManual = (v and v >= 0) and v or nil
            T.ApplyRank(c)
            NS.UI.Refresh()
        end, ranks,
        "Your Well Rested Legacy talent rank on this character. Raises the rested cap and rate by 4% per rank. Auto-detect reads it from the talent's description; set it by hand only if detection is wrong.")
    o:Toggle("ignore", "Don't track", false, function() return c.ignored == true end,
        function(v)
            c.ignored = v and true or nil
            NS.UI.Refresh()
        end, "Hide this character from the window and the login summary.")
end

function O.Register()
    local o = S.Options()
    if not o then return end

    o:Header("Window")
    choice(o, "restedFormat", "Show rested as", {
        { "bubbles", "Bubbles (27 / 30)" }, { "percent", "Percent of a level" }, { "both", "Both" },
    }, "How the Rested column reads. One bubble is 5% of a level; the cap is 30 bubbles (more with Well Rested).")
    choice(o, "maxLevel", "Max-level characters", {
        { "section", "Dimmed at bottom" }, { "hidden", "Hidden" },
    }, "Max-level characters don't gain rested XP.")
    choice(o, "sortBy", "Sort by", {
        { "soonest", "Full soonest" }, { "name", "Name" }, { "level", "Level" },
    })

    o:Header("Alerts")
    toggle(o, "loginSummary", "Login summary in chat",
        "On login, list characters whose rested XP is full, and optionally ones about to fill.")
    toggle(o, "loginSoon", 'Include "filling soon"',
        "Also list characters that fill within the threshold below.")
    o:Slider("soonHours", '"Filling soon" within (h)', DB.DEFAULTS.soonHours, function() return DB.Get("soonHours") end,
        function(v) DB.Set("soonHours", math.floor(v / 6 + 0.5) * 6) end, 6, 72, 6,
        function(v) return tostring(math.floor(v + 0.5)) end,
        "How close to full counts as filling soon, in hours.")
    toggle(o, "logoutWarn", "Logout warning",
        "When you start logging out outside an inn or city, say so: rested XP builds about 4x slower out in the world.")

    o:EasyToSee()
    o:Minimap(function() return not DB.Get("minimap").hide end, function(v) NS.Minimap.SetShown(v) end)

    if NS.DEV then
        o:Header("Debug")
        toggle(o, "recordMeasurements", "Record login measurements",
            "Log predicted vs actual rested XP on each login, and what the game reports about Well Rested. Read with /rested log.")
    end

    o:Done()
    registerCharacter(o)
end

O.Open = S.OpenOptions

-- Ideal Talent Comparison Helper — Store.lua
-- The only file that touches the IdealTalentComparisonHelperDB
-- SavedVariable. Everything else asks Store for settings, saved
-- builds, and guide state.
--
-- 1.0.6: the SavedVariables global was renamed from the short ITCHDB
-- to the full-name family shape. Store.Init runs a one-time copy-over
-- migration (see Migrate below) before anything reads the store, so
-- existing data carries across on the first load of the new build.

local _, ITCH = ...

local Store = {}
ITCH.Store = Store

local DEFAULTS = {
    everInstalled = false,
    whatsNewSeen = {},
    -- Diagnostic notes (Log.lua): an array of { t=, kind=, detail=,
    -- n= } entries, capped by Log.CAP. Test builds only.
    log = {},
    settings = {
        showMinimapButton = true,
        minimapAngle = 135,
        -- Summary band side-cell width (1.0.26, FIX-1026 item
        -- 13): dragged wider/narrower, remembered; default is
        -- the standing geometry. FillMerge fills it into older
        -- saves untouched.
        bandSideWidth = 554,
        -- Titan Panel feed (Titan.lua, 1.0.7): what ITCH's bar
        -- button shows and what its clicks do. Titan's own
        -- per-plugin toggles (show/hide, icon, label text, right
        -- side) are NOT stored here — they live in Titan's own
        -- settings, where Titan keeps them; ITCH reads and flips
        -- them through Titan's own calls, never a private copy.
        titan = {
            content = "talents", -- talents | legacy | both
            show = "both",       -- both | icon | text
            spec = "specsplit",  -- specsplit | spec | numbers | neither
            -- clicks: retired 1.0.26 (fixed click map, SOP §17).
            -- The table stays in the save untouched and unread;
            -- content/show/spec are frozen at stored values.
            clicks = {
                LeftButton = "window",
                RightButton = "menu",
                MiddleButton = "settings",
            },
        },
    },
    -- saves[kind][classKey][saveName] = saved build record
    saves = { talents = {}, legacy = {} },
    -- guide[kind] = { locked=bool, auto=bool, sourceDesc=string,
    --                 build=saved-build-shaped table, level=number|nil }
    guide = { talents = nil, legacy = nil },
}

local function FillMerge(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            FillMerge(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

-- One-time copy-over migration (1.0.6). The pre-1.0.6 builds stored
-- everything in the global ITCHDB; 1.0.6 declares only the new name
-- in the .toc, so the client loads the old data under the old name
-- one last time and this copy moves it across before any read.
-- Rules of the copy:
--   * It runs only when the new global holds no data (nil, or a
--     table with nothing in it) AND the old global holds data. If
--     the new global already has data it wins outright — so the
--     migration can never run twice or overwrite anything the new
--     build has written since.
--   * The data is deep-copied, not aliased: the old table is left
--     exactly as it was loaded. It is NOT nilled out — the .toc no
--     longer declares the old name, so the client simply stops
--     writing it; the file on disk keeps its last pre-1.0.6 copy,
--     untouched, and the new global is what gets saved from now on.
--   * Everything carries: settings, saved builds, guide state,
--     What's New seen-state, everInstalled, and the diagnostic log
--     all live in this one table, so one copy moves them all.
local function DeepCopy(src, seen)
    if type(src) ~= "table" then return src end
    seen = seen or {}
    if seen[src] then return seen[src] end
    local dst = {}
    seen[src] = dst
    for k, v in pairs(src) do
        dst[DeepCopy(k, seen)] = DeepCopy(v, seen)
    end
    return dst
end

local function HasData(v)
    return type(v) == "table" and next(v) ~= nil
end

local function Migrate()
    if HasData(IdealTalentComparisonHelperDB) then return end
    if not HasData(ITCHDB) then return end
    IdealTalentComparisonHelperDB = DeepCopy(ITCHDB)
end

function Store.Init()
    Migrate()
    if type(IdealTalentComparisonHelperDB) ~= "table" then
        IdealTalentComparisonHelperDB = {}
    end
    FillMerge(IdealTalentComparisonHelperDB, DEFAULTS)
    Store.db = IdealTalentComparisonHelperDB
    return IdealTalentComparisonHelperDB
end

function Store.GetSetting(key)
    return Store.db and Store.db.settings and Store.db.settings[key]
end

function Store.SetSetting(key, value)
    if not Store.db then return end
    Store.db.settings[key] = value
end

-- Saved builds ---------------------------------------------------------------
-- A saved build record: { label=, source=, classKey=, savedAt=,
--   nodes = { [nodeID] = { entry=entryID, rank=n } },
--   order = { nodeID, ... } | nil, orderDerived = bool }

function Store.SaveBuild(kind, classKey, name, build)
    if not Store.db or not name or name == "" then return false end
    Store.db.saves[kind] = Store.db.saves[kind] or {}
    Store.db.saves[kind][classKey] = Store.db.saves[kind][classKey] or {}
    Store.db.saves[kind][classKey][name] = {
        label = name,
        source = "saved",
        classKey = classKey,
        savedAt = time and time() or 0,
        nodes = build.nodes,
        order = build.order,
        orderDerived = build.orderDerived or false,
    }
    return true
end

function Store.GetSave(kind, classKey, name)
    local byClass = Store.db and Store.db.saves[kind] and Store.db.saves[kind][classKey]
    return byClass and byClass[name] or nil
end

function Store.ListSaves(kind, classKey)
    local names = {}
    local byClass = Store.db and Store.db.saves[kind] and Store.db.saves[kind][classKey]
    if byClass then
        for name in pairs(byClass) do names[#names + 1] = name end
    end
    table.sort(names)
    return names
end

function Store.DeleteSave(kind, classKey, name)
    local byClass = Store.db and Store.db.saves[kind] and Store.db.saves[kind][classKey]
    if byClass then byClass[name] = nil end
end

-- Guide state ----------------------------------------------------------------
function Store.GetGuide(kind)
    return Store.db and Store.db.guide[kind] or nil
end

function Store.SetGuide(kind, guideState)
    if not Store.db then return end
    Store.db.guide[kind] = guideState
end

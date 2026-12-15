-- Ideal Talent Comparison Helper — Store.lua
-- The only file that touches the ITCHDB SavedVariable. Everything else
-- asks Store for settings, saved builds, and guide state.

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

function Store.Init()
    if type(ITCHDB) ~= "table" then ITCHDB = {} end
    FillMerge(ITCHDB, DEFAULTS)
    Store.db = ITCHDB
    return ITCHDB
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

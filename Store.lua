-- Ideal Talent Comparison Helper (ITCH) — Store.lua
-- SavedVariables schema and every read/write of persistent state.
--
-- Scope decisions (gap analysis 3.8 / 3.11 — settled before first save so
-- no migration is needed later):
--   * Saved builds: ACCOUNT-WIDE, per class (builds are shared like guides).
--   * Guide lock + Auto: PER CHARACTER and PER SPEC GROUP.
--   * Settings: account-wide. Pane geometry: account-wide, per tab.
--   * One account DB + one per-character DB. FTM's 14 SavedVariables is
--     the cautionary tale — nothing new gets a DB of its own.

ITCH.Store = {}
local S = ITCH.Store

local SCHEMA_VERSION = 1

local function defaultsAccount()
    return {
        schema = SCHEMA_VERSION,
        -- builds[classFile][buildID] = build (see Model.lua for the shape)
        builds = {},
        settings = {
            -- Minimap button (house rule, 2026-12-05: hideable from the
            -- addon's options; /itch is the way back in). Default shown.
            showMinimapButton = true,
            -- Minimap button position: degrees around the minimap rim
            -- (0 = right, 90 = top, 180 = left, 270 = bottom).
            minimapAngle = 135,
            -- Titan/minimap click assignment (settled defaults; user-changeable)
            clickTalents = "LeftButton",
            clickLegacy = "RightButton",
            clickOptions = "MiddleButton",
            -- Titan bar: dominant spec + per-tree split of the LIVE build
            titanShowTalents = true,
            titanShowLegacy = false,
            titanTextMode = "specAndSplit", -- specAndSplit | specOnly | splitOnly | iconOnly | textOnly | none
        },
        -- summary pane height per tab ("talents" | "legacy"); free-resize
        -- with a one-click reset to SUMMARY_DEFAULT_HEIGHT (UI.lua).
        pane = { talents = {}, legacy = {} },
        diag = {}, -- Adapter probe results + apply log (capped, TF habit)
    }
end

local function defaultsChar()
    return {
        schema = SCHEMA_VERSION,
        -- guide[specGroup] = { buildID=, locked=bool, auto=bool }
        guide = {},
        -- lastSummaryBuild[specGroup] etc. can grow here, per character.
    }
end

function S.Init()
    if type(IdealTalentComparisonHelperDB) ~= "table" then
        IdealTalentComparisonHelperDB = defaultsAccount()
    end
    if type(IdealTalentComparisonHelperCharDB) ~= "table" then
        IdealTalentComparisonHelperCharDB = defaultsChar()
    end
    -- Migrations: none yet (schema 1). Future migrations MUST be
    -- idempotent and tested against real SavedVariables at real size
    -- (live-verification skill) — never against hand-made fixtures only.
    S.db = IdealTalentComparisonHelperDB
    S.char = IdealTalentComparisonHelperCharDB
    -- Fill-missing: keys added after a player's first save (e.g. the
    -- minimap-button settings in 0.1.1) take their defaults instead of
    -- reading back nil. Existing values are never overwritten.
    if type(S.db.settings) ~= "table" then S.db.settings = {} end
    for key, value in pairs(defaultsAccount().settings) do
        if S.db.settings[key] == nil then S.db.settings[key] = value end
    end
end

function S.Diag()
    S.db.diag = S.db.diag or {}
    return S.db.diag
end

-- Append to the capped apply/diagnostic log (TF caps its applies log).
function S.LogApply(entry)
    local diag = S.Diag()
    diag.applies = diag.applies or {}
    diag.applies[#diag.applies + 1] = entry
    while #diag.applies > 30 do table.remove(diag.applies, 1) end
end

-- ---------------------------------------------------------------------------
-- Builds (account-wide, per class)
-- ---------------------------------------------------------------------------

function S.SaveBuild(build)
    local byClass = S.db.builds[build.classFile]
    if not byClass then byClass = {} S.db.builds[build.classFile] = byClass end
    byClass[build.id] = build
end

function S.GetBuild(classFile, buildID)
    local byClass = S.db.builds[classFile]
    return byClass and byClass[buildID] or nil
end

function S.ListBuilds(classFile)
    local out = {}
    local byClass = S.db.builds[classFile]
    if byClass then for _, b in pairs(byClass) do out[#out + 1] = b end end
    table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
    return out
end

function S.DeleteBuild(classFile, buildID)
    local byClass = S.db.builds[classFile]
    if byClass then byClass[buildID] = nil end
end

-- ---------------------------------------------------------------------------
-- Guide state (per character, per spec group)
-- ---------------------------------------------------------------------------

function S.GuideState(specGroup)
    local g = S.char.guide[specGroup]
    if not g then
        g = { buildID = nil, locked = false, auto = false }
        S.char.guide[specGroup] = g
    end
    return g
end

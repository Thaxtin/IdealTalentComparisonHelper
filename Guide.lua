-- Ideal Talent Comparison Helper — Guide.lua
-- The locked-guide logic. A guide is a target build (the other panel's
-- build, or a save). The guide is ADVISORY ONLY: it names the next point
-- and highlights it. ITCH never spends points — no write API exists in
-- this addon, by design (the write calls' argument shapes are unprobed).
--
-- Settled rules:
--   * Lock/Unlock is a state button; Auto is a separate state button.
--   * Auto On auto-locks; Auto Off never unlocks.
--   * Guide integrity first: if the live build is not a subset of the
--     guide, ITCH says so plainly before showing any next point.
--   * Nothing pops up on level-up. When the window is open and the
--     character has unspent points, the next point is highlighted.
--   * Level view (talents only): a level drives how many guide points
--     are "reached"; guide talents beyond that grey out. Points model:
--     one talent point per level from level 10 (the classic model —
--     corroborated by Thaxtin's live build: level 34, 25 points).
--     The Legacy "Talented" perk can shift a character's first point
--     earlier; the slider is a planning view, not a promise.

local _, ITCH = ...
local Model = ITCH.Model
local Store = ITCH.Store

local Guide = {}
ITCH.Guide = Guide

Guide.FIRST_POINT_LEVEL = 10

function Guide.PointsAtLevel(level)
    if not level or level < Guide.FIRST_POINT_LEVEL then return 0 end
    return level - (Guide.FIRST_POINT_LEVEL - 1)
end

-- Lock the given build as the guide target for a tab kind.
-- The catalog the build was picked from rides along (talents
-- only): the guide record is account-wide, so without the
-- class on it a Warlock build followed on one character
-- points at "Unknown talent" on a Warrior (1.0.33 Horde
-- catch). Legacy is account-wide by design and stores none.
function Guide.Lock(kind, build, sourceDesc, catalog)
    Store.SetGuide(kind, {
        locked = true,
        auto = (Store.GetGuide(kind) and Store.GetGuide(kind).auto) or false,
        sourceDesc = sourceDesc or build.label or "build",
        build = Model.ToRecord(build),
        level = Store.GetGuide(kind) and Store.GetGuide(kind).level or nil,
        classFile = kind == "talents" and catalog and catalog.classFile or nil,
        className = kind == "talents" and catalog and catalog.className or nil,
    })
end

function Guide.Unlock(kind)
    local g = Store.GetGuide(kind)
    if g then
        g.locked = false
        g.build = nil
        Store.SetGuide(kind, g)
    end
end

function Guide.IsLocked(kind)
    local g = Store.GetGuide(kind)
    return g and g.locked and g.build ~= nil or false
end

-- Auto On auto-locks (the caller supplies the build to lock when there
-- is no target yet); Auto Off only flips the flag — it never unlocks.
function Guide.SetAuto(kind, on, buildToLock, sourceDesc, catalog)
    local g = Store.GetGuide(kind) or { locked = false, auto = false }
    g.auto = on and true or false
    Store.SetGuide(kind, g)
    if on and not Guide.IsLocked(kind) and buildToLock then
        Guide.Lock(kind, buildToLock, sourceDesc, catalog)
        local g2 = Store.GetGuide(kind)
        g2.auto = true
        Store.SetGuide(kind, g2)
    end
end

function Guide.IsAuto(kind)
    local g = Store.GetGuide(kind)
    return g and g.auto or false
end

function Guide.Target(kind)
    local g = Store.GetGuide(kind)
    if not g or not g.build then return nil end
    return Model.FromRecord(g.build)
end

function Guide.SetLevel(kind, level)
    local g = Store.GetGuide(kind) or { locked = false, auto = false }
    g.level = level
    Store.SetGuide(kind, g)
end

function Guide.GetLevel(kind, fallback)
    local g = Store.GetGuide(kind)
    return (g and g.level) or fallback
end

-- Full status of the guide against a live build.
-- Returns {
--   locked=, auto=, ok= (subset holds), divergence= (text|nil),
--   matched=, total=, nextNode=, nextEntry=, complete= }
function Guide.Status(kind, catalog, liveBuild)
    local out = { locked = Guide.IsLocked(kind), auto = Guide.IsAuto(kind) }
    if not out.locked then return out end
    local guide = Guide.Target(kind)
    out.guide = guide
    -- Another class's build (talents only; Legacy is
    -- account-wide): no subset check, no next point, no
    -- marker — an honest state instead of "Unknown talent".
    -- Guides locked before the class was stored carry no
    -- classFile; foreign nodes (not in this catalog at all)
    -- are the tell for those.
    if kind == "talents" and catalog then
        local g = Store.GetGuide(kind) or {}
        local mismatch = false
        if g.classFile and catalog.classFile then
            mismatch = g.classFile ~= catalog.classFile
        elseif not g.classFile then
            for nodeID in pairs(guide.nodes) do
                if not catalog.nodes[nodeID] then
                    mismatch = true
                    break
                end
            end
        end
        if mismatch then
            out.ok = false
            out.classMismatch = true
            out.guideClassName = g.className
            out.matched, out.total = 0, Model.PointsPlaced(guide)
            return out
        end
    end
    local ok, nodeID, reason = Model.CheckSubset(catalog, liveBuild, guide)
    out.ok = ok
    if not ok then
        out.divergence = reason
        out.divergenceNode = nodeID
    end
    out.matched, out.total = Model.GuideProgress(liveBuild, guide)
    if ok then
        local nNode, nEntry = Model.NextGuidePoint(liveBuild, guide)
        out.nextNode, out.nextEntry = nNode, nEntry
        out.complete = (nNode == nil)
    end
    return out
end

-- Level view: the set of guide nodes greyed out at the given level —
-- guide points placed after the level's allowance, in guide order.
-- Returns a set { [nodeID] = true } of nodes not yet reached, and the
-- allowance used.
function Guide.GreyedAtLevel(catalog, guideBuild, level)
    local allowance = Guide.PointsAtLevel(level)
    local greyed, seen = {}, {}
    local count = 0
    for _, nodeID in ipairs(guideBuild.order or {}) do
        count = count + 1
        seen[nodeID] = true
        if count > allowance then greyed[nodeID] = true end
    end
    -- Builds whose order is incomplete: any held node never counted is
    -- treated as beyond the allowance only when the allowance is fully
    -- used by ordered points.
    if count >= allowance then
        for nodeID in pairs(guideBuild.nodes) do
            if not seen[nodeID] then greyed[nodeID] = true end
        end
    end
    return greyed, allowance
end

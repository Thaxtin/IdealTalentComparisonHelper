-- Ideal Talent Comparison Helper (ITCH) — Model.lua
-- The build data model. Pure data + pure functions: no game API here
-- (Adapter owns the client), no UI here.
--
-- A build is NOT just node->rank. Choice nodes pick an ENTRY, and the two
-- entries have different effects — so the model stores entry + rank from
-- day one (gap analysis 3.5), or a diff could report "no change" where
-- the player actually swapped a choice and gained/lost an effect.
--
-- Build shape:
--   {
--     id        = "b" .. counter/timestamp string,
--     kind      = "talents" | "legacy",
--     classFile = "WARLOCK" (talents) | nil (legacy),
--     name      = auto-name, user-editable,
--     source    = "Live" | "Manual" | "Wowhead Forever" | "Icy Veins"
--                 | "Mobalytics" | "ITCH" | ...,
--     ranks     = { [nodeID] = { entry = entryID, rank = n } },
--     order     = { nodeID, nodeID, ... }  -- learning order, may be nil
--     hasOrder  = true | false,            -- order-less imports (the
--                 -- game's v9_ code, several sites) MUST say so; a
--                 -- derived order is stored with derivedOrder = true
--                 -- and disclosed in the guide view (gap 3.2).
--     derivedOrder = true | nil,
--   }

ITCH.Model = {}
local M = ITCH.Model

local buildCounter = 0
function M.NewBuild(kind, classFile, source)
    buildCounter = buildCounter + 1
    return {
        id = "b" .. tostring(time()) .. "-" .. buildCounter,
        kind = kind,
        classFile = classFile,
        source = source or "Manual",
        name = nil, -- filled by M.AutoName once ranks exist
        ranks = {},
        order = nil,
        hasOrder = false,
        derivedOrder = nil,
    }
end

function M.Clone(build)
    local out = M.NewBuild(build.kind, build.classFile, build.source)
    out.name = build.name
    out.hasOrder = build.hasOrder
    out.derivedOrder = build.derivedOrder
    for nodeID, r in pairs(build.ranks) do
        out.ranks[nodeID] = { entry = r.entry, rank = r.rank }
    end
    if build.order then
        out.order = {}
        for i, n in ipairs(build.order) do out.order[i] = n end
    end
    return out
end

function M.TotalPoints(build)
    local total = 0
    for _, r in pairs(build.ranks) do total = total + (r.rank or 0) end
    return total
end

-- Per-tree point split, e.g. { 46, 5, 0 } in tree order, given a catalog
-- (Adapter shape). Trees with no catalog entry are skipped, never
-- invented.
function M.Split(build, catalog)
    local split = {}
    if not catalog or not catalog.trees then return split end
    for treeIndex, tree in ipairs(catalog.trees) do
        local n = 0
        for nodeID in pairs(tree.nodes or {}) do
            local r = build.ranks[nodeID]
            if r then n = n + (r.rank or 0) end
        end
        split[treeIndex] = n
    end
    return split
end

function M.SplitString(build, catalog)
    local split = M.Split(build, catalog)
    local parts = {}
    for i = 1, #split do parts[#parts + 1] = tostring(split[i]) end
    return table.concat(parts, "/")
end

-- Dominant tree name (the "spec") — used by the Titan bar and auto-names.
-- Ties return nil rather than an arbitrary winner: a 25/26 hybrid has no
-- honest spec name (gap 2.6); callers fall back to the split alone.
function M.DominantTree(build, catalog)
    local split = M.Split(build, catalog)
    local best, bestIdx, tied = 0, nil, false
    for i, n in ipairs(split) do
        if n > best then best, bestIdx, tied = n, i, false
        elseif n == best and n > 0 then tied = true end
    end
    if not bestIdx or tied then return nil end
    local tree = catalog.trees[bestIdx]
    return tree and tree.name or nil
end

-- Auto-name: source + spec (when one honestly exists) + per-tree split,
-- e.g. "Icy Veins — Demonology 46/5/0". Two imports from the same site
-- differ by their split, which source alone could not do. The name is a
-- default only — always user-editable, and the detected source is shown
-- for correction BEFORE the name is generated (gap 3.10).
function M.AutoName(build, catalog)
    local parts = { build.source or "Manual" }
    local spec = M.DominantTree(build, catalog)
    if spec then parts[#parts + 1] = spec end
    local split = M.SplitString(build, catalog)
    if split ~= "" then parts[#parts + 1] = split end
    return table.concat(parts, " — ")
end

-- Is build A a subset of build B (every rank in A <= B, same entries)?
-- The guide's divergence check and Apply's add-only pre-flight both
-- depend on this (gap 3.1, MYTalent's superset rule).
function M.IsSubset(a, b)
    for nodeID, r in pairs(a.ranks) do
        local rb = b.ranks[nodeID]
        if not rb or rb.entry ~= r.entry or (rb.rank or 0) < (r.rank or 0) then
            return false, nodeID
        end
    end
    return true
end

-- Replay the first N learning-order steps: the build "at level N" for
-- the talent-side level slider (zTalentPlanner's sequence model).
-- Order-less builds return nil — the caller must say why, not guess.
function M.BuildAtStep(build, stepCount)
    if not build.hasOrder or not build.order then return nil end
    local out = M.NewBuild(build.kind, build.classFile, build.source)
    out.name = build.name
    for i = 1, math.min(stepCount, #build.order) do
        local nodeID = build.order[i]
        local src = build.ranks[nodeID]
        if src then
            local cur = out.ranks[nodeID]
            local rank = (cur and cur.rank or 0) + 1
            if rank > (src.rank or 0) then rank = src.rank end
            out.ranks[nodeID] = { entry = src.entry, rank = rank }
        end
    end
    return out
end

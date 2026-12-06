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

-- ---------------------------------------------------------------------------
-- Sandbox rules (build 0.2.0)
--
-- The sandbox pane enforces the same rules the game enforces, from the
-- data the Adapter's live walk carries:
--   * BUDGET — the build may never hold more points than the budget
--     (live spent + unspent from the tree currency; never from level).
--   * MAX RANK — per node (or per chosen entry on choice nodes).
--   * ROW GATES — a node whose conditions carry spentAmountRequired
--     (Adapter resolves them into node.gates / entry.gates) may hold
--     points only while its tree's total spent meets the requirement.
--     Gate semantics: the requirement counts the tree's TOTAL points
--     including the gated node's own (the client's condition is a
--     spent-in-tree check); ADDING the first point is stricter — the
--     points must already be in the tree from OTHER nodes, because the
--     gated node's own first point cannot unlock itself.
--   * PREREQUISITE EDGES — from visibleEdges (MYTalent's reading:
--     type 2 = sufficient, type 3 = required). A node with incoming
--     REQUIRED edges needs EVERY such parent at rank >= 1; a node with
--     incoming SUFFICIENT edges needs AT LEAST ONE such parent at
--     rank >= 1. Both sets apply when both exist.
-- Every edit is tentative: the change is applied, the whole build is
-- re-validated, and any failure reverts the edit and returns a plain
-- reason for the pane's status line. No silent failures, no dead ends.
-- ---------------------------------------------------------------------------

-- Which tree (catalog index) a node belongs to.
function M.TreeIndexOf(catalog, nodeID)
    if not catalog or not catalog.trees then return nil end
    for treeIndex, tree in ipairs(catalog.trees) do
        if tree.nodes and tree.nodes[nodeID] then return treeIndex end
    end
    return nil
end

-- Points spent in one tree of the catalog.
function M.TreeSpent(build, catalog, treeIndex)
    local tree = catalog and catalog.trees and catalog.trees[treeIndex]
    if not tree then return 0 end
    local n = 0
    for nodeID in pairs(tree.nodes or {}) do
        local r = build.ranks[nodeID]
        if r then n = n + (r.rank or 0) end
    end
    return n
end

-- Incoming prerequisite edges for a node, split by kind:
-- { required = { parentNodeID, ... }, sufficient = { parentNodeID, ... } }
-- (visibleEdges live on the PARENT and point at their children, so the
-- index is built by scanning every node's edges.)
function M.IncomingEdges(catalog, nodeID)
    local out = { required = {}, sufficient = {} }
    if not catalog or not catalog.nodeByID then return out end
    for parentID, parent in pairs(catalog.nodeByID) do
        for _, edge in ipairs(parent.edges or {}) do
            if edge.to == nodeID then
                if edge.type == 3 then
                    out.required[#out.required + 1] = parentID
                elseif edge.type == 2 then
                    out.sufficient[#out.sufficient + 1] = parentID
                end
            end
        end
    end
    table.sort(out.required)
    table.sort(out.sufficient)
    return out
end

-- The point gates applying to a node at a given entry: the node's own
-- gates plus the chosen entry's gates (entry-level conditions are
-- peer-evidenced; the Adapter resolves both into .gates).
local function nodeGates(node, entryID)
    local gates = {}
    for _, g in ipairs(node.gates or {}) do gates[#gates + 1] = g end
    local entry = entryID and node.entries and node.entries[entryID]
    if entry then
        for _, g in ipairs(entry.gates or {}) do gates[#gates + 1] = g end
    end
    return gates
end

local function nodeName(catalog, nodeID, entryID)
    local node = catalog and catalog.nodeByID
        and catalog.nodeByID[nodeID] or nil
    if not node then return "Unknown talent" end
    local entry = entryID and node.entries and node.entries[entryID]
    return (entry and entry.name) or node.name or "Unknown talent"
end

-- Check ONE node at its rank in the build (rank 0 always passes).
-- Returns true, or false + a plain reason naming the node and what it
-- needs. Gate check here is the TOTAL form (tree total including the
-- node's own points >= required); TryAddPoint adds the stricter
-- first-point rule on top.
function M.CheckNode(build, catalog, nodeID)
    local r = build.ranks[nodeID]
    if not r or (r.rank or 0) <= 0 then return true end
    local node = catalog.nodeByID and catalog.nodeByID[nodeID]
    if not node then return false, "That talent isn't in the tree." end
    local name = nodeName(catalog, nodeID, r.entry)
    -- Row gates.
    local treeIndex = M.TreeIndexOf(catalog, nodeID)
    if treeIndex then
        local spent = M.TreeSpent(build, catalog, treeIndex)
        for _, gate in ipairs(nodeGates(node, r.entry)) do
            if gate.required and spent < gate.required then
                local tree = catalog.trees[treeIndex]
                return false, string.format(
                    "%s requires %d points in %s.",
                    name, gate.required, (tree and tree.name) or "its tree")
            end
        end
    end
    -- Prerequisite edges.
    local incoming = M.IncomingEdges(catalog, nodeID)
    for _, parentID in ipairs(incoming.required) do
        local pr = build.ranks[parentID]
        if not pr or (pr.rank or 0) < 1 then
            return false, string.format("%s requires %s.",
                name, nodeName(catalog, parentID,
                    pr and pr.entry or nil))
        end
    end
    if #incoming.sufficient > 0 then
        local any = false
        for _, parentID in ipairs(incoming.sufficient) do
            local pr = build.ranks[parentID]
            if pr and (pr.rank or 0) >= 1 then any = true break end
        end
        if not any then
            local names = {}
            for _, parentID in ipairs(incoming.sufficient) do
                local pr = build.ranks[parentID]
                names[#names + 1] = nodeName(catalog, parentID,
                    pr and pr.entry or nil)
            end
            return false, string.format("%s requires one of: %s.",
                name, table.concat(names, ", "))
        end
    end
    return true
end

-- Validate a whole build: budget (when given) + every held node.
-- Deterministic order (tree order, then nodeID) so the reported
-- reason is stable. Returns true, or false + reason + offending nodeID.
function M.ValidateBuild(build, catalog, budget)
    if budget and M.TotalPoints(build) > budget then
        return false, "That build spends more points than you have.", nil
    end
    local ordered = {}
    if catalog and catalog.trees then
        for _, tree in ipairs(catalog.trees) do
            local ids = {}
            for nodeID in pairs(tree.nodes or {}) do
                if build.ranks[nodeID] then ids[#ids + 1] = nodeID end
            end
            table.sort(ids)
            for _, nodeID in ipairs(ids) do
                ordered[#ordered + 1] = nodeID
            end
        end
    else
        for nodeID in pairs(build.ranks) do
            ordered[#ordered + 1] = nodeID
        end
        table.sort(ordered)
    end
    for _, nodeID in ipairs(ordered) do
        local ok, reason = M.CheckNode(build, catalog, nodeID)
        if not ok then return false, reason, nodeID end
    end
    return true
end

-- Add one point (or pick/switch a choice entry). entryID nil keeps the
-- current entry (or takes the node's first entry). Clicking the OTHER
-- entry of a choice node that already holds points SWITCHES the choice
-- at the same rank instead of adding. Returns true, or false + reason;
-- on failure the build is left exactly as it was.
function M.TryAddPoint(build, catalog, nodeID, entryID, budget)
    local node = catalog and catalog.nodeByID
        and catalog.nodeByID[nodeID] or nil
    if not node then return false, "That talent isn't in the tree." end
    local current = build.ranks[nodeID]
    local curRank = current and current.rank or 0
    local curEntry = current and current.entry or nil
    local targetEntry = entryID or curEntry
    if not targetEntry then
        targetEntry = node.entryIDs and node.entryIDs[1] or nil
    end
    local name = nodeName(catalog, nodeID, targetEntry)

    -- Choice switch: different entry, points already placed.
    if targetEntry and curEntry and targetEntry ~= curEntry
        and curRank > 0 then
        build.ranks[nodeID] = { entry = targetEntry, rank = curRank }
        local ok, reason = M.ValidateBuild(build, catalog, budget)
        if not ok then
            build.ranks[nodeID] = current
            return false, reason
        end
        return true
    end

    local entry = targetEntry and node.entries
        and node.entries[targetEntry] or nil
    local maxRank = (entry and entry.maxRank) or node.maxRank or 0
    if maxRank <= 0 then
        return false, name .. " can't take points."
    end
    if curRank >= maxRank then
        return false, name .. " is already at max rank."
    end
    if budget and M.TotalPoints(build) >= budget then
        return false, "No points left to spend."
    end
    -- Stricter first-point gate rule: the gated node's own first point
    -- cannot count toward its own gate — the points must already be in
    -- the tree from other nodes.
    if curRank == 0 then
        local treeIndex = M.TreeIndexOf(catalog, nodeID)
        if treeIndex then
            local spentOthers = M.TreeSpent(build, catalog, treeIndex)
            for _, gate in ipairs(nodeGates(node, targetEntry)) do
                if gate.required and spentOthers < gate.required then
                    local tree = catalog.trees[treeIndex]
                    return false, string.format(
                        "%s requires %d points in %s.",
                        name, gate.required,
                        (tree and tree.name) or "its tree")
                end
            end
        end
    end
    build.ranks[nodeID] = { entry = targetEntry, rank = curRank + 1 }
    local ok, reason = M.ValidateBuild(build, catalog, budget)
    if not ok then
        if current then build.ranks[nodeID] = current
        else build.ranks[nodeID] = nil end
        return false, reason
    end
    return true
end

-- Remove one point. If another held talent depends on this one (edge
-- or gate), the removal is refused and the reason names the dependent
-- talent's unmet need. Returns true, or false + reason; on failure the
-- build is left exactly as it was.
function M.TryRemovePoint(build, catalog, nodeID)
    local node = catalog and catalog.nodeByID
        and catalog.nodeByID[nodeID] or nil
    if not node then return false, "That talent isn't in the tree." end
    local current = build.ranks[nodeID]
    if not current or (current.rank or 0) <= 0 then
        return false, "No points in "
            .. nodeName(catalog, nodeID, current and current.entry or nil)
            .. " to remove."
    end
    if current.rank <= 1 then
        build.ranks[nodeID] = nil
    else
        build.ranks[nodeID] = { entry = current.entry,
                                rank = current.rank - 1 }
    end
    local ok, reason, badNode = M.ValidateBuild(build, catalog, nil)
    if not ok then
        build.ranks[nodeID] = current
        if badNode and badNode ~= nodeID then
            return false, "Can't remove — " .. reason
        end
        return false, reason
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

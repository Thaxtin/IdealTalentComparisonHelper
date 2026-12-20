-- Ideal Talent Comparison Helper — Model.lua
-- Pure build logic: no game API, no frames. A "build" is a set of
-- (entry, rank) picks over a catalog's nodes, plus the order the points
-- were placed in (real, or derived and disclosed as derived).
--
-- Sandbox policy (settled design): FREE planning — there is no point
-- budget in a sandbox. The tree's own structure is still enforced:
-- per-entry max rank, point gates, and prerequisite edges. An edit that
-- would break the structure is refused with a plain reason and changes
-- nothing. Removing points is refused only when it would strand a
-- dependent talent (the client rule peers describe: refunds can't
-- strand a perk).

local _, ITCH = ...

local Model = {}
ITCH.Model = Model

function Model.NewBuild(label, source)
    return {
        label = label or "Build",
        source = source or "sandbox",
        nodes = {},          -- [nodeID] = { entry = entryID, rank = n }
        order = {},          -- one nodeID per point placed, in order
        orderDerived = false,
    }
end

function Model.Clone(build)
    local out = {
        label = build.label, source = build.source,
        nodes = {}, order = {}, orderDerived = build.orderDerived or false,
    }
    for nodeID, pick in pairs(build.nodes) do
        out.nodes[nodeID] = { entry = pick.entry, rank = pick.rank }
    end
    for i, nodeID in ipairs(build.order or {}) do out.order[i] = nodeID end
    return out
end

-- The live build, read off a catalog's committed state.
function Model.BuildFromCatalog(catalog, label)
    local build = Model.NewBuild(label or "Live", "live")
    for _, nodeID in ipairs(catalog.nodeOrder) do
        local node = catalog.nodes[nodeID]
        if node and (node.committedRank or 0) > 0 and node.committedEntry then
            build.nodes[nodeID] = { entry = node.committedEntry, rank = node.committedRank }
            for _ = 1, node.committedRank do
                build.order[#build.order + 1] = nodeID
            end
        end
    end
    -- Live placement order is not recorded by the client; the order we
    -- carry for a live build is derived from the tree walk.
    build.orderDerived = true
    return build
end

function Model.GetRank(build, nodeID)
    local pick = build.nodes[nodeID]
    return pick and pick.rank or 0
end

function Model.GetEntry(build, nodeID)
    local pick = build.nodes[nodeID]
    return pick and pick.entry or nil
end

function Model.PointsPlaced(build)
    local total = 0
    for _, pick in pairs(build.nodes) do total = total + (pick.rank or 0) end
    return total
end

function Model.PointsInGroup(build, catalog, groupIndex, excludeNodeID)
    local total = 0
    for nodeID, pick in pairs(build.nodes) do
        if nodeID ~= excludeNodeID then
            local node = catalog.nodes[nodeID]
            if node and node.groupIndex == groupIndex then
                total = total + (pick.rank or 0)
            end
        end
    end
    return total
end

function Model.Split(build, catalog)
    local split, names = {}, {}
    for gi, group in ipairs(catalog.groups) do
        split[gi] = Model.PointsInGroup(build, catalog, gi)
        names[gi] = group.name
    end
    return split, names
end

function Model.SplitString(build, catalog)
    local split, names = Model.Split(build, catalog)
    local parts = {}
    for gi in ipairs(catalog.groups) do
        parts[#parts + 1] = (names[gi] or "") .. " " .. tostring(split[gi])
    end
    return table.concat(parts, " · ")
end

-- Auto-name: source + the tree with the most points + per-tree split,
-- e.g. "Imported — Demonology — 10/15/0". Editable by the user on save.
-- The tree is named only when one STRICTLY leads (1.0.23, FIX-1023
-- §1b): a tied build and an empty build name no tree — "Imported —
-- 10/10/0" — because naming one of two equal trees, or a tree the
-- build has no points in, states something the build doesn't. This
-- is the one composition: panel headers, save-name suggestions and
-- import/export names all follow it. Names already stored are data
-- and never rewrite.
function Model.AutoName(build, catalog, sourceLabel)
    local split, names = Model.Split(build, catalog)
    local bestGi, best, tied = nil, 0, false
    local digits = {}
    for gi in ipairs(catalog.groups) do
        digits[#digits + 1] = tostring(split[gi])
        if split[gi] > best then
            best, bestGi, tied = split[gi], gi, false
        elseif split[gi] == best and best > 0 then
            tied = true
        end
    end
    local tail = table.concat(digits, "/")
    if bestGi and not tied then
        return string.format("%s — %s — %s",
            sourceLabel or "Build", names[bestGi] or "", tail)
    end
    return string.format("%s — %s", sourceLabel or "Build", tail)
end

-- ---------------------------------------------------------------------------
-- Validation. Returns true, or false + a plain-language reason.
-- ---------------------------------------------------------------------------
local function NodeName(catalog, nodeID)
    -- A node ITCH cannot name is labelled honestly — "Unknown
    -- talent" — never by its raw numeric ID (1.0.11: the old
    -- "node " .. nodeID fallback is what printed "node 110301"
    -- into the Legacy summary on 2026-12-20; a raw ID is never a
    -- name, anywhere this function is used).
    local node = catalog.nodes[nodeID]
    if node and node.entries[1] then return node.entries[1].name or "Unknown talent" end
    return "Unknown talent"
end
Model.NodeName = NodeName

-- The rank a parent node must reach for a "required" edge: the max
-- rank of the entry the build picked for it (or of its first entry,
-- when the build hasn't picked it yet).
local function ParentMaxRank(catalog, build, nodeID)
    local node = catalog.nodes[nodeID]
    if not node then return 0 end
    local pick = build.nodes[nodeID]
    local entry = (pick and node.entryByID[pick.entry]) or node.entries[1]
    return (entry and entry.maxRanks) or node.maxRanks or 0
end

function Model.Validate(catalog, build)
    for nodeID, pick in pairs(build.nodes) do
        local node = catalog.nodes[nodeID]
        if not node then
            return false, "this build names a talent that isn't in the tree"
        end
        local entry = node.entryByID[pick.entry]
        if not entry then
            return false, NodeName(catalog, nodeID) .. " has a choice that isn't in the tree"
        end
        if (pick.rank or 0) < 0 or (pick.rank or 0) > (entry.maxRanks or node.maxRanks or 0) then
            return false, NodeName(catalog, nodeID) .. " is past its maximum rank"
        end
        if (pick.rank or 0) > 0 then
            -- Point gates: points from OTHER nodes in the same tree must
            -- already meet the requirement (a talent never unlocks its
            -- own gate).
            for _, gate in ipairs(node.gates) do
                local spent = Model.PointsInGroup(build, catalog, node.groupIndex, nodeID)
                if spent < gate.required then
                    return false, string.format(
                        "%s needs %d points spent in %s first (this build has %d there)",
                        NodeName(catalog, nodeID), gate.required,
                        catalog.groups[node.groupIndex].name, spent)
                end
            end
            -- Prerequisite edges into this node.
            local parents = catalog.parents[nodeID] or {}
            local required, sufficient = {}, {}
            for _, p in ipairs(parents) do
                if p.type == 3 then required[#required + 1] = p.from
                elseif p.type == 2 then sufficient[#sufficient + 1] = p.from end
            end
            for _, fromID in ipairs(required) do
                -- A required parent must be FULLY ranked before the
                -- child can take points (Thaxtin's ruling, 2026-12-15:
                -- anything less shows the player a build the game
                -- won't allow). Every legality path — edits, loads,
                -- imports, the guide — flows through this one check.
                local rank = Model.GetRank(build, fromID)
                local maxRank = ParentMaxRank(catalog, build, fromID)
                if rank < maxRank then
                    return false, string.format(
                        "%s requires %s to be fully ranked first (rank %d of %d)",
                        NodeName(catalog, nodeID), NodeName(catalog, fromID),
                        rank, maxRank)
                end
            end
            if #sufficient > 0 and #required == 0 then
                local any = false
                for _, fromID in ipairs(sufficient) do
                    if Model.GetRank(build, fromID) >= 1 then any = true break end
                end
                if not any then
                    return false, string.format("%s requires one of its preceding talents first",
                        NodeName(catalog, nodeID))
                end
            end
        end
    end
    return true
end

-- ---------------------------------------------------------------------------
-- Edits. Each returns true, or false + reason, and changes nothing on
-- failure. The panel layer snapshots builds for Undo.
-- ---------------------------------------------------------------------------
function Model.TryAddPoint(catalog, build, nodeID, entryID)
    local node = catalog.nodes[nodeID]
    if not node then return false, "that talent isn't in the tree" end
    local pick = build.nodes[nodeID]
    local entry = entryID or (pick and pick.entry) or node.entries[1].entryID
    if pick and entry ~= pick.entry then
        return false, "that talent already has a different choice picked — switch the choice instead"
    end
    local entryDef = node.entryByID[entry]
    if not entryDef then return false, "that choice isn't in the tree" end
    local maxRank = entryDef.maxRanks or node.maxRanks or 0
    if (pick and pick.rank or 0) >= maxRank then
        return false, NodeName(catalog, nodeID) .. " is already at its maximum rank"
    end
    local trial = Model.Clone(build)
    trial.nodes[nodeID] = { entry = entry, rank = (pick and pick.rank or 0) + 1 }
    local ok, reason = Model.Validate(catalog, trial)
    if not ok then return false, reason end
    build.nodes[nodeID] = trial.nodes[nodeID]
    build.order[#build.order + 1] = nodeID
    return true
end

function Model.TryRemovePoint(catalog, build, nodeID)
    local pick = build.nodes[nodeID]
    if not pick or (pick.rank or 0) <= 0 then
        return false, "there is no point there to remove"
    end
    local trial = Model.Clone(build)
    if pick.rank <= 1 then
        trial.nodes[nodeID] = nil
    else
        trial.nodes[nodeID] = { entry = pick.entry, rank = pick.rank - 1 }
    end
    -- Removing the LAST point of a node removes it from the order tail;
    -- removing one of several trims one occurrence. Rebuild the order
    -- from the trial's tail backwards for exactness.
    local ok, reason = Model.Validate(catalog, trial)
    if not ok then
        return false, "removing that point would break the build: " .. reason
    end
    build.nodes[nodeID] = trial.nodes[nodeID]
    for i = #(build.order or {}), 1, -1 do
        if build.order[i] == nodeID then
            table.remove(build.order, i)
            break
        end
    end
    return true
end

function Model.TrySwitchChoice(catalog, build, nodeID, entryID)
    local node = catalog.nodes[nodeID]
    if not node then return false, "that talent isn't in the tree" end
    if #node.entries < 2 then return false, "that talent has no choice to switch" end
    if not node.entryByID[entryID] then return false, "that choice isn't in the tree" end
    local pick = build.nodes[nodeID]
    if pick and pick.entry == entryID then
        return false, "that choice is already picked"
    end
    local trial = Model.Clone(build)
    local rank = pick and pick.rank or 0
    local maxRank = node.entryByID[entryID].maxRanks or node.maxRanks or 0
    if rank > maxRank then rank = maxRank end
    if rank > 0 then
        trial.nodes[nodeID] = { entry = entryID, rank = rank }
    else
        trial.nodes[nodeID] = nil
        -- Remember the pick for the next add: stored as a rank-0 marker
        -- is not allowed in builds, so keep it on the trial via a side
        -- table the panel reads.
        trial.choiceMemory = trial.choiceMemory or {}
        trial.choiceMemory[nodeID] = entryID
    end
    local ok, reason = Model.Validate(catalog, trial)
    if not ok then return false, reason end
    build.nodes[nodeID] = trial.nodes[nodeID]
    build.choiceMemory = trial.choiceMemory
    return true
end

-- The entry a fresh add on this node should use (respects choice memory).
function Model.EntryForAdd(build, node)
    local pick = build.nodes[node.ID]
    if pick then return pick.entry end
    if build.choiceMemory and build.choiceMemory[node.ID] then
        return build.choiceMemory[node.ID]
    end
    return node.entries[1] and node.entries[1].entryID or nil
end

-- ---------------------------------------------------------------------------
-- Subset / divergence (guide integrity). Live ⊆ guide means: every node
-- the live build holds is held by the guide at the same entry and at
-- least the same rank.
-- Returns true, or false + the first diverging nodeID + reason.
-- ---------------------------------------------------------------------------
function Model.CheckSubset(catalog, live, guide)
    for nodeID, pick in pairs(live.nodes) do
        if (pick.rank or 0) > 0 then
            local g = guide.nodes[nodeID]
            if not g then
                return false, nodeID, string.format(
                    "your live build has %s, which the build you're following doesn't take at all",
                    NodeName(catalog, nodeID))
            end
            if g.entry ~= pick.entry then
                return false, nodeID, string.format(
                    "your live build picked a different choice of %s than the build you're following",
                    NodeName(catalog, nodeID))
            end
            if (g.rank or 0) < pick.rank then
                return false, nodeID, string.format(
                    "your live build has more points in %s than the build you're following",
                    NodeName(catalog, nodeID))
            end
        end
    end
    return true
end

-- Points of the live build that match the guide (same node, same entry,
-- up to the guide's rank), over the guide's total points.
function Model.GuideProgress(live, guide)
    local total, matched = 0, 0
    for nodeID, g in pairs(guide.nodes) do
        total = total + (g.rank or 0)
        local l = live.nodes[nodeID]
        if l and l.entry == g.entry then
            matched = matched + math.min(l.rank or 0, g.rank or 0)
        end
    end
    return matched, total
end

-- The next point the guide wants that the live build doesn't have yet,
-- following the guide's placement order. Returns nodeID, entryID — or
-- nil when the guide is complete.
function Model.NextGuidePoint(live, guide)
    local counted = {}
    for _, nodeID in ipairs(guide.order or {}) do
        counted[nodeID] = (counted[nodeID] or 0) + 1
        local g = guide.nodes[nodeID]
        local l = live.nodes[nodeID]
        if g and (not l or l.entry ~= g.entry or (l.rank or 0) < counted[nodeID]) then
            return nodeID, g.entry
        end
    end
    -- No recorded order: fall back to any unmet node.
    if not guide.order or #guide.order == 0 then
        for nodeID, g in pairs(guide.nodes) do
            local l = live.nodes[nodeID]
            if (g.rank or 0) > 0 and (not l or l.entry ~= g.entry or (l.rank or 0) < g.rank) then
                return nodeID, g.entry
            end
        end
    end
    return nil
end

-- Derive a placement order for a build that has none (imports from
-- formats that carry ranks only). Greedy replay: sorted by group, row,
-- column, adding points only while the build stays valid. The result is
-- disclosed as derived wherever the build is shown or saved.
function Model.DeriveOrder(catalog, build)
    local sorted = {}
    for nodeID in pairs(build.nodes) do sorted[#sorted + 1] = nodeID end
    table.sort(sorted, function(a, b)
        local na, nb = catalog.nodes[a], catalog.nodes[b]
        if na.groupIndex ~= nb.groupIndex then return na.groupIndex < nb.groupIndex end
        if na.posY ~= nb.posY then return na.posY < nb.posY end
        return na.posX < nb.posX
    end)
    local trial = Model.NewBuild(build.label, build.source)
    local progress = true
    while progress do
        progress = false
        for _, nodeID in ipairs(sorted) do
            local want = build.nodes[nodeID]
            local have = trial.nodes[nodeID]
            if want and (not have or have.rank < want.rank) then
                if Model.TryAddPoint(catalog, trial, nodeID, want.entry) then
                    progress = true
                end
            end
        end
    end
    -- The replay must reproduce the build exactly, or the build itself
    -- is invalid (the caller validates first, so this is a safety net).
    for nodeID, want in pairs(build.nodes) do
        local have = trial.nodes[nodeID]
        if not have or have.rank ~= want.rank or have.entry ~= want.entry then
            return nil
        end
    end
    return trial.order
end

-- Serialise a build into the plain record Store keeps / exporters read.
function Model.ToRecord(build)
    local rec = {
        label = build.label, source = build.source,
        nodes = {}, order = {}, orderDerived = build.orderDerived or false,
    }
    for nodeID, pick in pairs(build.nodes) do
        rec.nodes[nodeID] = { entry = pick.entry, rank = pick.rank }
    end
    for i, nodeID in ipairs(build.order or {}) do rec.order[i] = nodeID end
    return rec
end

function Model.FromRecord(rec, labelOverride)
    local build = Model.NewBuild(labelOverride or rec.label or "Build", rec.source or "saved")
    for nodeID, pick in pairs(rec.nodes or {}) do
        build.nodes[nodeID] = { entry = pick.entry, rank = pick.rank }
    end
    for i, nodeID in ipairs(rec.order or {}) do build.order[i] = nodeID end
    build.orderDerived = rec.orderDerived or false
    return build
end

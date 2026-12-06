-- Ideal Talent Comparison Helper — Adapter.lua
-- The ONLY file that reads the client's trait/currency/profession data.
-- Every call is pcall-wrapped (MYTalent's discipline): a missing or
-- changed client function degrades to nil + a reason, never an error.
-- Routes verified by the 2026-12-05 IPROBE capture (client build 71309)
-- and by shipping peer code read on file (MYTalent Fetch.lua, Legacy
-- Swap Adapter.lua). NO write API is called anywhere in this addon.

local _, ITCH = ...

local Adapter = {}
ITCH.Adapter = Adapter

local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c
end

local function C(ns, name)
    local t = _G[ns]
    return t and t[name] or nil
end

-- ---------------------------------------------------------------------------
-- One node of a trait tree, normalised into ITCH's catalog shape.
-- ---------------------------------------------------------------------------
local function FetchNode(configID, nodeID)
    local info = safe(C("C_Traits", "GetNodeInfo"), configID, nodeID)
    if not info then return nil end

    local node = {
        ID = nodeID,
        posX = info.posX or 0,
        posY = info.posY or 0,
        type = info.type,
        maxRanks = info.maxRanks or info.totalMaxRanks or 0,
        groupIDs = info.groupIDs or {},
        entries = {},
        entryByID = {},
        edges = {},
        gates = {},
        committedRank = 0,
        committedEntry = nil,
    }

    -- Committed state: ranksPurchased is the committed rank (probe +
    -- MYTalent); fall back through the other rank fields defensively.
    local rank = info.ranksPurchased or info.activeRank or info.currentRank or 0
    node.committedRank = rank
    if rank > 0 then
        node.committedEntry = info.activeEntryID or (info.entryIDs and info.entryIDs[1]) or nil
    end

    for _, entryID in ipairs(info.entryIDs or {}) do
        local entryInfo = safe(C("C_Traits", "GetEntryInfo"), configID, entryID)
        local entry = { entryID = entryID, maxRanks = node.maxRanks }
        if entryInfo then
            entry.maxRanks = entryInfo.maxRanks or entry.maxRanks
            local def = entryInfo.definitionID and
                safe(C("C_Traits", "GetDefinitionInfo"), entryInfo.definitionID)
            if def then
                entry.spellID = def.spellID
                entry.name = def.name
                if def.spellID then
                    entry.icon = safe(C("C_Spell", "GetSpellTexture"), def.spellID)
                end
            end
        end
        node.entries[#node.entries + 1] = entry
        node.entryByID[entryID] = entry
    end
    if node.committedEntry and not node.entryByID[node.committedEntry] then
        node.committedEntry = node.entries[1] and node.entries[1].entryID or nil
    end

    for _, edge in ipairs(info.visibleEdges or {}) do
        node.edges[#node.edges + 1] = {
            target = edge.targetNode,
            type = edge.type, -- 2 = sufficient, 3 = required (MYTalent)
        }
    end

    -- Point gates: conditions on this node that demand points already
    -- spent in the tree before the node may be taken.
    for _, condID in ipairs(info.conditionIDs or {}) do
        local cond = safe(C("C_Traits", "GetConditionInfo"), configID, condID)
        if cond and cond.isGate and (cond.spentAmountRequired or 0) > 0 then
            node.gates[#node.gates + 1] = {
                required = cond.spentAmountRequired,
                currencyID = cond.traitCurrencyID,
            }
        end
    end

    return node
end

local function FinishCatalog(catalog)
    -- Assign each node to a display group: the first of its groupIDs
    -- that matches a display group wins; unmatched nodes fall to group 1.
    for _, node in pairs(catalog.nodes) do
        node.groupIndex = 1
        for _, gid in ipairs(node.groupIDs) do
            local matched = false
            for gi, group in ipairs(catalog.groups) do
                if gid == group.groupID then
                    node.groupIndex = gi
                    matched = true
                    break
                end
            end
            if matched then break end
        end
    end
    -- Incoming edges (parents), for prerequisite checks in Model.
    catalog.parents = {}
    for _, node in pairs(catalog.nodes) do
        for _, edge in ipairs(node.edges) do
            if edge.target and catalog.nodes[edge.target] then
                catalog.parents[edge.target] = catalog.parents[edge.target] or {}
                table.insert(catalog.parents[edge.target],
                    { from = node.ID, type = edge.type })
            end
        end
    end
    return catalog
end

-- ---------------------------------------------------------------------------
-- Class talents
-- ---------------------------------------------------------------------------
function Adapter.FetchClassCatalog()
    local className, classFile, classID = UnitClass("player")
    if not classID then return nil, "could not read your class" end

    local treeIDs = safe(C("C_Traits", "GetTreeIDsByClassID"), classID) or {}
    if #treeIDs == 0 then return nil, "the game returned no talent trees for your class" end

    local configID = safe(C("C_SpecializationInfo", "GetCombatConfigIDForSpecGroup"), 1)
        or safe(C("C_ClassTalents", "GetActiveConfigID"))
    if not configID then return nil, "the game returned no active talent configuration" end

    -- The class tree is the tree with the most nodes (probe: Warlock 1116, 52).
    local bestTreeID, bestCount = nil, -1
    for _, treeID in ipairs(treeIDs) do
        local nodes = safe(C("C_Traits", "GetTreeNodes"), treeID) or {}
        if #nodes > bestCount then bestTreeID, bestCount = treeID, #nodes end
    end
    if not bestTreeID or bestCount < 20 then
        return nil, "the talent tree read came back too small to trust"
    end

    local catalog = {
        kind = "talents",
        classFile = classFile, classID = classID, className = className,
        configID = configID, treeID = bestTreeID,
        groups = {}, nodes = {}, nodeOrder = {},
        specID = 0, unspent = 0, currencyID = nil,
    }
    local spec = safe(C("C_SpecializationInfo", "GetSpecialization"))
    if spec then catalog.specID = spec end

    local displayInfos = safe(C("C_Traits", "GetGroupDisplayInfoByTreeID"), bestTreeID) or {}
    for _, di in ipairs(displayInfos) do
        catalog.groups[#catalog.groups + 1] = {
            groupID = di.groupID, name = di.displayName or di.name or "",
            orderIndex = di.orderIndex or #catalog.groups,
        }
    end
    table.sort(catalog.groups, function(a, b) return a.orderIndex < b.orderIndex end)
    if #catalog.groups == 0 then
        catalog.groups[1] = { groupID = 0, name = className or "", orderIndex = 0 }
    end

    local nodeIDs = safe(C("C_Traits", "GetTreeNodes"), bestTreeID) or {}
    for _, nodeID in ipairs(nodeIDs) do
        local node = FetchNode(configID, nodeID)
        if node then
            catalog.nodes[nodeID] = node
            catalog.nodeOrder[#catalog.nodeOrder + 1] = nodeID
        end
    end
    if #catalog.nodeOrder < 20 then
        return nil, "the talent tree read came back too small to trust"
    end

    -- Unspent points: the tree-currency row the gate conditions name
    -- (zTalentPlanner reads quantity the same way).
    local gateCurrency = nil
    for _, node in pairs(catalog.nodes) do
        if node.gates[1] then gateCurrency = node.gates[1].currencyID break end
    end
    local currencyRows = safe(C("C_Traits", "GetTreeCurrencyInfo"), configID, bestTreeID, false) or {}
    for _, row in ipairs(currencyRows) do
        if row.quantity and (not gateCurrency or row.traitCurrencyID == gateCurrency) then
            catalog.unspent = catalog.unspent + (row.quantity or 0)
            catalog.currencyID = row.traitCurrencyID
        end
    end

    return FinishCatalog(catalog)
end

-- ---------------------------------------------------------------------------
-- Legacy trees (1187 Professions / 1188 Adventure / 1189 Resourcefulness,
-- points currency 4225 — Constants.LegacyConsts on the client, with the
-- peer-verified literal fallbacks Legacy Swap uses).
-- ---------------------------------------------------------------------------
local LEGACY_TREES = {
    { key = "P", name = "Professions" },
    { key = "A", name = "Adventure" },
    { key = "R", name = "Resourcefulness" },
}

function Adapter.FetchLegacyCatalog()
    local LC = Constants and Constants.LegacyConsts or {}
    local treeIDs = {
        LC.LEGACY_TREE_PROFESSIONS_ID or 1187,
        LC.LEGACY_TREE_ADVENTURE_ID or 1188,
        LC.LEGACY_TREE_PROGRESSION_ID or 1189,
    }
    local currencyID = LC.LEGACY_POINTS_TRAIT_CURRENCY_ID or 4225

    local catalog = {
        kind = "legacy",
        classFile = "LEGACY", classID = 0, className = "Legacy",
        groups = {}, nodes = {}, nodeOrder = {},
        currencyID = currencyID, unspent = 0, cap = nil, spent = 0,
    }

    for i, treeID in ipairs(treeIDs) do
        local configID = safe(C("C_Traits", "GetConfigIDByTreeID"), treeID)
        if configID then
            catalog.groups[i] = {
                groupID = treeID, name = LEGACY_TREES[i].name,
                orderIndex = i - 1, treeID = treeID, configID = configID,
            }
            local nodeIDs = safe(C("C_Traits", "GetTreeNodes"), treeID) or {}
            for _, nodeID in ipairs(nodeIDs) do
                local node = FetchNode(configID, nodeID)
                if node then
                    node.groupIDs = { treeID }
                    catalog.nodes[nodeID] = node
                    catalog.nodeOrder[#catalog.nodeOrder + 1] = nodeID
                    catalog.spent = catalog.spent + (node.committedRank or 0)
                end
            end
            -- Per-character spendable cap and unspent points are read
            -- live from the currency rows — never hard-coded.
            local rows = safe(C("C_Traits", "GetTreeCurrencyInfo"), configID, treeID, false) or {}
            for _, row in ipairs(rows) do
                if row.traitCurrencyID == currencyID or #rows == 1 then
                    catalog.unspent = row.quantity or catalog.unspent
                    if row.maxQuantity and row.maxQuantity > 0 then
                        catalog.cap = row.maxQuantity
                    end
                end
            end
        end
    end
    if #catalog.groups == 0 or #catalog.nodeOrder == 0 then
        return nil, "the game returned no Legacy trees"
    end
    catalog.configID = catalog.groups[1].configID
    return FinishCatalog(catalog)
end

-- ---------------------------------------------------------------------------
-- Small live facts
-- ---------------------------------------------------------------------------
function Adapter.PlayerLevel()
    return UnitLevel("player") or 0
end

function Adapter.LoadoutSerializationVersion()
    return safe(C("C_Traits", "GetLoadoutSerializationVersion")) or 2
end

-- The game's own export string for the player's ACTIVE configuration
-- (probe-verified call: C_Traits.GenerateImportString, build 71309).
function Adapter.GameExportString(configID)
    local s = safe(C("C_Traits", "GenerateImportString"), configID)
    if type(s) == "string" and s ~= "" then return s end
    return nil
end

-- Professions via the classic skill-line pair (probe-verified on
-- Forever: Thaxtin read Tailoring 119/150, Enchanting 150/225).
function Adapter.FetchProfessions()
    local out = {}
    if type(GetNumSkillLines) ~= "function" then return out end
    local n = GetNumSkillLines() or 0
    local inProfessions = false
    for i = 1, n do
        local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
        if isHeader then
            inProfessions = (name == "Professions")
        elseif inProfessions and name then
            out[#out + 1] = { name = name, rank = rank or 0, maxRank = maxRank or 0 }
        end
    end
    return out
end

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

-- Diagnostic notes (Log.lua, test builds). Every call site reaches
-- the log through this nil-guarded local: if Log.lua is ever removed
-- (the shipping-build shape), each note silently does nothing. The
-- log itself never touches the values being read — a note records
-- the field's name and what happened, never the value.
local function Note(kind, detail)
    local L = ITCH.Log
    if L then L.Note(kind, detail) end
end

local function safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then
        -- An errored API call degrades to "not read", as before —
        -- but no longer silently: the error is exactly the kind of
        -- anomaly the test-build log exists to catch.
        Note("error", "a game API call errored — treated as not read")
        return nil
    end
    return a, b, c
end

local function C(ns, name)
    local t = _G[ns]
    return t and t[name] or nil
end

-- ---------------------------------------------------------------------------
-- Secret values (family rule, 2026-12-14; the pattern IMOB/IMAGE
-- proved): on this client ANY value the game API hands back is secret
-- until proven plain — comparing, indexing or storing a secret value
-- throws. Every API value the Adapter keeps passes one of the Plain*
-- gates first. A value that proves secret is treated as NOT READ: the
-- talent or figure stays unknown (the summary renders "not yet
-- catalogued" for a talent whose name can't be read) — never a
-- satisfied-looking zero invented in its place. Since 1.0.3 every
-- gate hit also leaves a diagnostic note (Log.lua) — the field's
-- name only, never the value itself.
-- ---------------------------------------------------------------------------
local function IsSecret(v)
    if type(issecretvalue) == "function" then
        local ok, s = pcall(issecretvalue, v)
        return ok and s == true
    end
    return false
end

-- The gates take an optional context (what was being read). A value
-- that proves SECRET is an anomaly and leaves a note (kind "secret",
-- context only — never the value); a plain nil or wrong-type field
-- is the ordinary defensive path and notes nothing.
local function PlainNumber(v, what)
    if IsSecret(v) then
        Note("secret", (what or "number") .. ": secret value not read")
        return nil
    end
    if type(v) ~= "number" then return nil end
    return v
end

local function PlainString(v, what)
    -- The secret check comes before ANY use, even a comparison
    -- against "" — comparing a secret string throws (IMOB 0.2.2).
    if IsSecret(v) then
        Note("secret", (what or "string") .. ": secret value not read")
        return nil
    end
    if type(v) ~= "string" or v == "" then return nil end
    return v
end

local function PlainValue(v, what)
    if IsSecret(v) then
        Note("secret", (what or "value") .. ": secret value not read")
        return nil
    end
    return v
end

-- True (and noted) when an API TABLE itself arrived secret; used in
-- place of a bare `not IsSecret(t)` check so the hit is recorded.
local function SecretTable(v, what)
    if IsSecret(v) then
        Note("secret", (what or "table") .. ": secret table not read")
        return true
    end
    return false
end

-- A list of IDs from the API, with every element passed through
-- PlainValue (an element can become a table key or be compared
-- downstream — both throw on a secret value).
local function PlainIDList(list, what)
    local out = {}
    if type(list) ~= "table" then return out end
    if IsSecret(list) then
        Note("secret", (what or "ID list") .. ": secret list not read")
        return out
    end
    local sealed = false
    for _, id in ipairs(list) do
        if IsSecret(id) then
            sealed = true
        else
            local plain = PlainValue(id)
            if plain ~= nil then out[#out + 1] = plain end
        end
    end
    if sealed then
        Note("secret", (what or "ID list") .. ": secret element not read")
    end
    return out
end

-- ---------------------------------------------------------------------------
-- One node of a trait tree, normalised into ITCH's catalog shape.
-- ---------------------------------------------------------------------------
local function FetchNode(configID, nodeID)
    local info = safe(C("C_Traits", "GetNodeInfo"), configID, nodeID)
    if not info or SecretTable(info, "node info") then return nil end

    local entryIDs = PlainIDList(info.entryIDs, "node entry IDs")
    local node = {
        ID = nodeID,
        posX = PlainNumber(info.posX, "node posX") or 0,
        posY = PlainNumber(info.posY, "node posY") or 0,
        type = PlainValue(info.type, "node type"),
        maxRanks = PlainNumber(info.maxRanks, "node maxRanks")
            or PlainNumber(info.totalMaxRanks, "node maxRanks") or 0,
        groupIDs = PlainIDList(info.groupIDs, "node group IDs"),
        entries = {},
        entryByID = {},
        edges = {},
        gates = {},
        committedRank = 0,
        committedEntry = nil,
    }

    -- Committed state: ranksPurchased is the committed rank (probe +
    -- MYTalent); fall back through the other rank fields defensively.
    -- A rank that proves secret reads as not read (0 committed here) —
    -- the field is skipped, never tripped over.
    local rank = PlainNumber(info.ranksPurchased, "node committed rank")
        or PlainNumber(info.activeRank, "node committed rank")
        or PlainNumber(info.currentRank, "node committed rank") or 0
    node.committedRank = rank
    if rank > 0 then
        node.committedEntry = PlainValue(info.activeEntryID, "node active entry")
            or entryIDs[1]
    end

    for _, entryID in ipairs(entryIDs) do
        local entryInfo = safe(C("C_Traits", "GetEntryInfo"), configID, entryID)
        local entry = { entryID = entryID, maxRanks = node.maxRanks }
        if entryInfo and not SecretTable(entryInfo, "entry info") then
            entry.maxRanks = PlainNumber(entryInfo.maxRanks, "entry maxRanks")
                or entry.maxRanks
            local defID = PlainValue(entryInfo.definitionID, "entry definition")
            local def = defID and
                safe(C("C_Traits", "GetDefinitionInfo"), defID)
            if def and not SecretTable(def, "talent definition") then
                entry.spellID = PlainValue(def.spellID, "talent spell")
                -- A secret name stays nil: the talent is unknown to
                -- the summary, which renders "not yet catalogued".
                entry.name = PlainString(def.name, "talent name")
                if entry.spellID then
                    entry.icon = PlainValue(
                        safe(C("C_Spell", "GetSpellTexture"), entry.spellID),
                        "talent icon")
                end
            end
        end
        node.entries[#node.entries + 1] = entry
        node.entryByID[entryID] = entry
    end
    if node.committedEntry and not node.entryByID[node.committedEntry] then
        node.committedEntry = node.entries[1] and node.entries[1].entryID or nil
    end

    local edges = info.visibleEdges
    if type(edges) == "table" and not SecretTable(edges, "node edges") then
        for _, edge in ipairs(edges) do
            if type(edge) == "table" and not SecretTable(edge, "node edge") then
                local target = PlainValue(edge.targetNode, "edge target")
                if target ~= nil then
                    node.edges[#node.edges + 1] = {
                        target = target,
                        type = PlainValue(edge.type, "edge type"), -- 2 = sufficient, 3 = required (MYTalent)
                    }
                end
            end
        end
    end

    -- Point gates: conditions on this node that demand points already
    -- spent in the tree before the node may be taken.
    for _, condID in ipairs(PlainIDList(info.conditionIDs, "node condition IDs")) do
        local cond = safe(C("C_Traits", "GetConditionInfo"), configID, condID)
        if cond and not SecretTable(cond, "gate condition") then
            local required = PlainNumber(cond.spentAmountRequired, "gate requirement")
            if PlainValue(cond.isGate, "gate flag") == true and required and required > 0 then
                node.gates[#node.gates + 1] = {
                    required = required,
                    currencyID = PlainValue(cond.traitCurrencyID, "gate currency"),
                }
            end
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
    local className, classFile, classID = safe(UnitClass, "player")
    className = PlainString(className, "class name")
    classFile = PlainString(classFile, "class file")
    classID = PlainNumber(classID, "class ID")
    if not classID then return nil, "could not read your class" end

    local treeIDs = PlainIDList(
        safe(C("C_Traits", "GetTreeIDsByClassID"), classID), "class tree IDs")
    if #treeIDs == 0 then return nil, "the game returned no talent trees for your class" end

    local configID = PlainValue(
            safe(C("C_SpecializationInfo", "GetCombatConfigIDForSpecGroup"), 1),
            "active config ID")
        or PlainValue(safe(C("C_ClassTalents", "GetActiveConfigID")),
            "active config ID")
    if not configID then return nil, "the game returned no active talent configuration" end

    -- The class tree is the tree with the most nodes (probe: Warlock 1116, 52).
    local bestTreeID, bestCount = nil, -1
    for _, treeID in ipairs(treeIDs) do
        local nodes = PlainIDList(safe(C("C_Traits", "GetTreeNodes"), treeID),
            "tree node IDs")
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
    local spec = PlainValue(safe(C("C_SpecializationInfo", "GetSpecialization")),
        "specialisation")
    if spec then catalog.specID = spec end

    local displayInfos = safe(C("C_Traits", "GetGroupDisplayInfoByTreeID"), bestTreeID)
    if type(displayInfos) == "table" and not SecretTable(displayInfos, "display group info") then
        for _, di in ipairs(displayInfos) do
            if type(di) == "table" and not SecretTable(di, "display group") then
                local groupID = PlainValue(di.groupID, "display group ID")
                if groupID ~= nil then
                    catalog.groups[#catalog.groups + 1] = {
                        groupID = groupID,
                        name = PlainString(di.displayName, "display group name")
                            or PlainString(di.name, "display group name") or "",
                        orderIndex = PlainNumber(di.orderIndex, "display group order")
                            or #catalog.groups,
                    }
                end
            end
        end
    end
    table.sort(catalog.groups, function(a, b) return a.orderIndex < b.orderIndex end)
    if #catalog.groups == 0 then
        catalog.groups[1] = { groupID = 0, name = className or "", orderIndex = 0 }
    end

    local nodeIDs = PlainIDList(safe(C("C_Traits", "GetTreeNodes"), bestTreeID),
        "tree node IDs")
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
    -- (zTalentPlanner reads quantity the same way). A secret quantity
    -- is not read — unspent keeps what was plainly read, never a
    -- sealed number stored as fact.
    local gateCurrency = nil
    for _, node in pairs(catalog.nodes) do
        if node.gates[1] then gateCurrency = node.gates[1].currencyID break end
    end
    local currencyRows = safe(C("C_Traits", "GetTreeCurrencyInfo"), configID, bestTreeID, false)
    if type(currencyRows) == "table" and not SecretTable(currencyRows, "talent currency rows") then
        for _, row in ipairs(currencyRows) do
            if type(row) == "table" and not SecretTable(row, "talent currency row") then
                local quantity = PlainNumber(row.quantity, "talent currency quantity")
                local rowCurrency = PlainValue(row.traitCurrencyID, "talent currency ID")
                if quantity and (not gateCurrency or rowCurrency == gateCurrency) then
                    catalog.unspent = catalog.unspent + quantity
                    catalog.currencyID = rowCurrency
                end
            end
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
        PlainValue(LC.LEGACY_TREE_PROFESSIONS_ID, "Legacy tree ID constant") or 1187,
        PlainValue(LC.LEGACY_TREE_ADVENTURE_ID, "Legacy tree ID constant") or 1188,
        PlainValue(LC.LEGACY_TREE_PROGRESSION_ID, "Legacy tree ID constant") or 1189,
    }
    local currencyID = PlainValue(LC.LEGACY_POINTS_TRAIT_CURRENCY_ID,
        "Legacy currency constant") or 4225

    local catalog = {
        kind = "legacy",
        classFile = "LEGACY", classID = 0, className = "Legacy",
        groups = {}, nodes = {}, nodeOrder = {},
        currencyID = currencyID, unspent = 0, cap = nil, spent = 0,
    }

    for i, treeID in ipairs(treeIDs) do
        local configID = PlainValue(safe(C("C_Traits", "GetConfigIDByTreeID"), treeID),
            "Legacy config ID")
        if configID then
            catalog.groups[i] = {
                groupID = treeID, name = LEGACY_TREES[i].name,
                orderIndex = i - 1, treeID = treeID, configID = configID,
            }
            local nodeIDs = PlainIDList(safe(C("C_Traits", "GetTreeNodes"), treeID),
                "Legacy tree node IDs")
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
            -- live from the currency rows — never hard-coded. Secret
            -- currency values are not read: unspent keeps its plainly
            -- read value and the cap stays unknown (nil), never a
            -- sealed number presented as the cap.
            local rows = safe(C("C_Traits", "GetTreeCurrencyInfo"), configID, treeID, false)
            if type(rows) == "table" and not SecretTable(rows, "Legacy currency rows") then
                for _, row in ipairs(rows) do
                    if type(row) == "table" and not SecretTable(row, "Legacy currency row") then
                        if PlainValue(row.traitCurrencyID, "Legacy currency ID") == currencyID or #rows == 1 then
                            catalog.unspent = PlainNumber(row.quantity, "Legacy currency quantity")
                                or catalog.unspent
                            local maxQuantity = PlainNumber(row.maxQuantity, "Legacy currency cap")
                            if maxQuantity and maxQuantity > 0 then
                                catalog.cap = maxQuantity
                            end
                        end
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
    return PlainNumber(safe(UnitLevel, "player"), "player level") or 0
end

function Adapter.LoadoutSerializationVersion()
    return PlainNumber(safe(C("C_Traits", "GetLoadoutSerializationVersion")),
        "loadout version") or 2
end

-- The game's own export string for the player's ACTIVE configuration
-- (probe-verified call: C_Traits.GenerateImportString, build 71309).
function Adapter.GameExportString(configID)
    local s = safe(C("C_Traits", "GenerateImportString"), configID)
    if type(s) == "string" and s ~= "" then
        if IsSecret(s) then
            Note("secret", "game export string: secret value not read")
            return nil
        end
        return s
    end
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
        local rawName, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
        local name = PlainString(rawName, "profession name")
        local headerSealed = IsSecret(isHeader)
        if headerSealed then
            Note("secret", "profession header flag: secret value not read")
        end
        if not headerSealed and isHeader then
            inProfessions = (name == "Professions")
        elseif inProfessions and name then
            out[#out + 1] = {
                name = name,
                rank = PlainNumber(rank, "profession rank") or 0,
                maxRank = PlainNumber(maxRank, "profession max rank") or 0,
            }
        end
    end
    return out
end

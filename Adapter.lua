-- Ideal Talent Comparison Helper — Adapter.lua
-- The ONLY file that reads the client's trait/currency/profession data.
-- Every call is pcall-wrapped (MYTalent's discipline): a missing or
-- changed client function degrades to nil + a reason, never an error.
-- Routes verified by the 2026-12-05 IPROBE capture (client build 71309)
-- and by shipping peer code read on file (MYTalent Fetch.lua, Legacy
-- Swap Adapter.lua). Write calls live in Apply.lua only.
--
-- 1.0.11 — the class-talent read was RESTARTED on the construction
-- the 2026-12-20 six-codebase plumbing study proved (Lazy Talents'
-- chain, FTM's failure behaviour, Talents Forever's labelled
-- diagnostics): CONFIG FIRST, the tree taken from the config's own
-- GetConfigInfo treeIDs — never discovered independently of it, and
-- the spec group never hardcoded. Partial reads render, marked
-- partial; skips are counted and itemised; every failure exit of
-- the read leaves a diagnostic note naming the call or exit that
-- fired and what came back. Full record: LIVE-READ-PLUMBING-
-- STUDY-2026-12-20.md and BUILD-NOTES (1.0.11).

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

-- Labelled call (1.0.11, the read restart — Talents Forever's Try
-- contract): like safe(), but the diagnostic note names WHICH call
-- fired and carries the error text, so a failed read can be named
-- from ITCH's own log. Used on the class-talent read path, where a
-- silent exit is the defect this build exists to kill.
local function callAPI(label, fn, ...)
    if type(fn) ~= "function" then
        Note("error", label .. ": not available on this client — treated as not read")
        return nil
    end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then
        Note("error", label .. " errored: " .. tostring(a):sub(1, 100))
        return nil
    end
    return a, b, c
end

-- Quiet variant for OPTIONAL calls (the spell-data lookups): a
-- function this client build doesn't carry is an ordinary absence,
-- not an anomaly — it degrades silently; an error still notes.
local function tryCall(label, fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then
        Note("error", label .. " errored: " .. tostring(a):sub(1, 100))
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

-- NotReadable (1.0.11 — Lazy Talents' Safe(), the study's model):
-- a value is unreadable when it is secret OR when the client says
-- it cannot be accessed at all (canaccessvalue == false). Both
-- predicates, per value, at the point of use. The Plain* gates
-- below all read through this one predicate.
local function NotReadable(v)
    if IsSecret(v) then return true end
    if type(canaccessvalue) == "function" then
        local ok, a = pcall(canaccessvalue, v)
        if ok and a == false then return true end
    end
    return false
end

-- The gates take an optional context (what was being read). A value
-- that proves SECRET is an anomaly and leaves a note (kind "secret",
-- context only — never the value); a plain nil or wrong-type field
-- is the ordinary defensive path and notes nothing.
local function PlainNumber(v, what)
    if NotReadable(v) then
        Note("secret", (what or "number") .. ": secret value not read")
        return nil
    end
    if type(v) ~= "number" then return nil end
    return v
end

local function PlainString(v, what)
    -- The secret check comes before ANY use, even a comparison
    -- against "" — comparing a secret string throws (IMOB 0.2.2).
    if NotReadable(v) then
        Note("secret", (what or "string") .. ": secret value not read")
        return nil
    end
    if type(v) ~= "string" or v == "" then return nil end
    return v
end

local function PlainValue(v, what)
    if NotReadable(v) then
        Note("secret", (what or "value") .. ": secret value not read")
        return nil
    end
    return v
end

-- True (and noted) when an API TABLE itself arrived secret; used in
-- place of a bare `not IsSecret(t)` check so the hit is recorded.
local function SecretTable(v, what)
    if NotReadable(v) then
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
    if NotReadable(list) then
        Note("secret", (what or "ID list") .. ": secret list not read")
        return out
    end
    local sealed = false
    for _, id in ipairs(list) do
        if NotReadable(id) then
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
-- Returns the node, or nil + a plain reason the node could not be
-- read — skips are COUNTED AND ITEMISED by the caller (1.0.11: the
-- old silent skip is the defect that turned one bad moment into a
-- blank page; no read-path skip is silent now).
-- ---------------------------------------------------------------------------

-- Name and icon for one entry, OVERRIDE-FIRST (1.0.11 — the six
-- peers' unanimous chain, and the fix for "node 110301" and the
-- "?" icons): the definition's overrideName/overrideIcon are what
-- the game's own talent window shows — on Forever the spell behind
-- a talent can carry an older name and icon (Lazy Talents' header
-- states it outright). Then the definition's own name, then the
-- spell data (GetSpellName, then GetSpellInfo's name and icon),
-- then the spell texture. If a spell's data isn't cached yet, ask
-- the client to load it and let a later refresh fill the icon in,
-- instead of baking the question-mark texture in as the icon.
local function ResolveEntryDisplay(entry, def)
    entry.spellID = PlainValue(def.spellID, "talent spell")
    entry.name = PlainString(def.overrideName, "talent name")
        or PlainString(def.name, "talent name")
    entry.icon = PlainValue(def.overrideIcon, "talent icon")
    entry.overrideDescription = PlainString(
        def.overrideDescription, "talent description")
    local spellID = entry.spellID
    if not spellID then return end
    if not entry.name then
        entry.name = PlainString(
            tryCall("C_Spell.GetSpellName", C("C_Spell", "GetSpellName"), spellID),
            "talent name")
    end
    if not entry.name or not entry.icon then
        local sName, _, sIcon = tryCall("C_Spell.GetSpellInfo",
            C("C_Spell", "GetSpellInfo"), spellID)
        if not entry.name then
            entry.name = PlainString(sName, "talent name")
        end
        if not entry.icon then
            entry.icon = PlainValue(sIcon, "talent icon")
        end
    end
    if not entry.icon then
        entry.icon = PlainValue(
            tryCall("C_Spell.GetSpellTexture", C("C_Spell", "GetSpellTexture"), spellID),
            "talent icon")
    end
    if not entry.icon then
        local req = C("C_Spell", "RequestLoadSpellData")
        if type(req) == "function" then pcall(req, spellID) end
    end
end

local function FetchNode(configID, nodeID)
    local info = callAPI("C_Traits.GetNodeInfo", C("C_Traits", "GetNodeInfo"),
        configID, nodeID)
    if not info then return nil, "GetNodeInfo returned nothing" end
    if SecretTable(info, "node info") then return nil, "node info secret" end

    local entryIDs = PlainIDList(info.entryIDs, "node entry IDs")
    if #entryIDs == 0 then return nil, "node listed no entries" end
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

    -- Committed state (1.0.11): currentRank is the headline field
    -- (Lazy/Adventurer read it), cross-checked against
    -- ranksPurchased — the probe + MYTalent field — and activeRank.
    -- A disagreement is LOGGED with the node ID, never silently
    -- resolved. A rank that proves secret reads as not read (the
    -- field is skipped, never tripped over).
    local current = PlainNumber(info.currentRank, "node committed rank")
    local purchased = PlainNumber(info.ranksPurchased, "node committed rank")
    if current and purchased and current ~= purchased then
        Note("error", "node " .. tostring(nodeID) ..
            ": rank fields disagree (currentRank " .. tostring(current) ..
            ", ranksPurchased " .. tostring(purchased) .. ") — currentRank used")
    end
    local rank = current or purchased
        or PlainNumber(info.activeRank, "node committed rank") or 0
    node.committedRank = rank

    -- The committed entry (1.0.11): node.activeEntry.entryID is the
    -- peers' consensus shape; the older flat activeEntryID field is
    -- read as a fallback. Model already expects a committedEntry —
    -- this firms up choice-node handling on the real shape.
    local committedEntry = nil
    local activeEntry = info.activeEntry
    if type(activeEntry) == "table" and not SecretTable(activeEntry, "node active entry") then
        committedEntry = PlainValue(activeEntry.entryID, "node active entry")
    end
    committedEntry = committedEntry
        or PlainValue(info.activeEntryID, "node active entry")
    if rank > 0 then
        node.committedEntry = committedEntry or entryIDs[1]
    end

    for _, entryID in ipairs(entryIDs) do
        local entryInfo = callAPI("C_Traits.GetEntryInfo",
            C("C_Traits", "GetEntryInfo"), configID, entryID)
        local entry = { entryID = entryID, maxRanks = node.maxRanks }
        if entryInfo and not SecretTable(entryInfo, "entry info") then
            entry.maxRanks = PlainNumber(entryInfo.maxRanks, "entry maxRanks")
                or entry.maxRanks
            local defID = PlainValue(entryInfo.definitionID, "entry definition")
            local def = defID and
                callAPI("C_Traits.GetDefinitionInfo",
                    C("C_Traits", "GetDefinitionInfo"), defID)
            if def and not SecretTable(def, "talent definition") then
                ResolveEntryDisplay(entry, def)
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
    -- spent in the tree before the node may be taken. 1.0.26
    -- (FIX-1026 item 9, HQ ruling): spentAmountRequired > 0 counts
    -- as a gate IN SUBSTANCE — the isGate flag is no longer
    -- required. The Lab's 2026-12-20 conditions read settled it:
    -- every Warlock condition is isGate=false, yet the game
    -- enforces the thresholds (gated nodes read isAvailable=false;
    -- tooltips say "Spend N more points in X Talents"), so a Model
    -- planning as if no thresholds exist can sequence a deep node
    -- before its threshold is reachable by points alone. The
    -- bounded risk — a non-gate condition in another tree read as
    -- one — is mitigated by the currency match: FinishCatalog
    -- prunes any gate whose currency is not one of the tree's own
    -- (catalog.gateCurrencies, filled by each fetch).
    for _, condID in ipairs(PlainIDList(info.conditionIDs, "node condition IDs")) do
        local cond = callAPI("C_Traits.GetConditionInfo",
            C("C_Traits", "GetConditionInfo"), configID, condID)
        if cond and not SecretTable(cond, "gate condition") then
            local required = PlainNumber(cond.spentAmountRequired, "gate requirement")
            if required and required > 0 then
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
    -- Currency match (1.0.26, item 9 mitigation): a gate survives
    -- only when its currency is one of the tree's own, as the
    -- fetch recorded them in catalog.gateCurrencies. A fetch that
    -- could not read its tree currencies leaves the set nil and
    -- gates stand unpruned — pruning on no evidence would drop
    -- real thresholds.
    if type(catalog.gateCurrencies) == "table" then
        for _, node in pairs(catalog.nodes) do
            local kept = {}
            for _, gate in ipairs(node.gates) do
                if gate.currencyID ~= nil
                    and catalog.gateCurrencies[gate.currencyID] then
                    kept[#kept + 1] = gate
                end
            end
            node.gates = kept
        end
    end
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
-- Class talents (1.0.11 — RESTARTED, see the header note).
-- Config first: the tree comes from the config's own GetConfigInfo
-- treeIDs, so the config and the tree are paired BY CONSTRUCTION —
-- the 1.0.10 read discovered them independently (a spec-group-1
-- combat config on one side, the biggest class tree on the other)
-- and never checked they belonged together; when they didn't,
-- every node read failed silently into a blank page. The spec
-- group is never hardcoded: the fallback asks for the ACTIVE
-- group. No size thresholds anywhere: a partial read renders,
-- marked partial, with its skips counted and itemised.
-- ---------------------------------------------------------------------------

-- The config's own info, or nil when the game won't pair the
-- config with anything readable.
local function ConfigInfoFor(configID)
    local info = callAPI("C_Traits.GetConfigInfo",
        C("C_Traits", "GetConfigInfo"), configID)
    if type(info) ~= "table" or SecretTable(info, "config info") then
        return nil
    end
    return info
end

function Adapter.FetchClassCatalog()
    local className, classFile, classID = callAPI("UnitClass", UnitClass, "player")
    className = PlainString(className, "class name")
    classFile = PlainString(classFile, "class file")
    classID = PlainNumber(classID, "class ID")
    if not classID then
        Note("error", "FetchClassCatalog exit: UnitClass gave no class ID")
        return nil, "could not read your class"
    end

    -- 1. The active config, and its own tree list.
    local configID = PlainValue(
        callAPI("C_ClassTalents.GetActiveConfigID",
            C("C_ClassTalents", "GetActiveConfigID")), "active config ID")
    local configInfo = configID and ConfigInfoFor(configID)

    -- 2. Fallback: the ACTIVE spec group's combat config — the
    -- group is asked for, never assumed to be 1 (zTalentPlanner
    -- and FTM both ask; 1.0.10's hardcoded 1 is a ranked cause of
    -- the 2026-12-20 blank page). Accepted only if the config
    -- pairs to a tree.
    if not configInfo then
        local group = PlainValue(
            callAPI("C_SpecializationInfo.GetActiveSpecGroup",
                C("C_SpecializationInfo", "GetActiveSpecGroup")),
            "active spec group")
        if group then
            local cand = PlainValue(
                callAPI("C_SpecializationInfo.GetCombatConfigIDForSpecGroup",
                    C("C_SpecializationInfo", "GetCombatConfigIDForSpecGroup"),
                    group), "combat config ID")
            local candInfo = cand and ConfigInfoFor(cand)
            if candInfo then configID, configInfo = cand, candInfo end
        end
    end

    -- 3. Last resort: pair a config to a class tree directly, the
    -- route Legacy's fetch has always used (GetConfigIDByTreeID —
    -- paired by construction).
    if not configInfo then
        local classTrees = PlainIDList(
            callAPI("C_Traits.GetTreeIDsByClassID",
                C("C_Traits", "GetTreeIDsByClassID"), classID),
            "class tree IDs")
        for _, treeID in ipairs(classTrees) do
            local cand = PlainValue(
                callAPI("C_Traits.GetConfigIDByTreeID",
                    C("C_Traits", "GetConfigIDByTreeID"), treeID),
                "config ID by tree")
            local candInfo = cand and ConfigInfoFor(cand)
            if candInfo then configID, configInfo = cand, candInfo break end
        end
    end

    if not configID then
        Note("error", "FetchClassCatalog exit: no config from the active config, the active spec group, or any class tree")
        return nil, "the game returned no active talent configuration"
    end
    if not configInfo then
        Note("error", "FetchClassCatalog exit: GetConfigInfo paired no tree with config "
            .. tostring(configID))
        return nil, "the game didn't pair a talent tree with your current setup"
    end
    local treeIDs = PlainIDList(configInfo.treeIDs, "config tree IDs")
    if #treeIDs == 0 then
        Note("error", "FetchClassCatalog exit: config "
            .. tostring(configID) .. " carries an empty tree list")
        return nil, "the game didn't pair a talent tree with your current setup"
    end

    -- Staged changes (FTM's check): if the player has uncommitted
    -- changes in the game's own window, ITCH reads the COMMITTED
    -- build and the catalog says so — staged ranks are never mixed
    -- in unmarked.
    local stagedChanges = false
    if type(C("C_ClassTalents", "ConfigHasStagedChanges")) == "function" then
        stagedChanges = callAPI("C_ClassTalents.ConfigHasStagedChanges",
            C("C_ClassTalents", "ConfigHasStagedChanges"), configID) == true
    end

    local catalog = {
        kind = "talents",
        classFile = classFile, classID = classID, className = className,
        configID = configID, treeID = treeIDs[1], treeIDs = treeIDs,
        groups = {}, nodes = {}, nodeOrder = {},
        specID = 0, unspent = 0, currencyID = nil,
        partial = false, skipped = {}, stagedChanges = stagedChanges,
    }
    local spec = PlainValue(
        callAPI("C_SpecializationInfo.GetSpecialization",
            C("C_SpecializationInfo", "GetSpecialization")), "specialisation")
    if spec then catalog.specID = spec end

    -- Read every tree the config holds (Adventurer's shape; on
    -- Forever the class config normally holds the one class tree).
    local listed = 0
    for _, treeID in ipairs(treeIDs) do
        local displayInfos = callAPI("C_Traits.GetGroupDisplayInfoByTreeID",
            C("C_Traits", "GetGroupDisplayInfoByTreeID"), treeID)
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
        local nodeIDs = PlainIDList(
            callAPI("C_Traits.GetTreeNodes", C("C_Traits", "GetTreeNodes"), treeID),
            "tree node IDs")
        listed = listed + #nodeIDs
        for _, nodeID in ipairs(nodeIDs) do
            local node, skipReason = FetchNode(configID, nodeID)
            if node then
                catalog.nodes[nodeID] = node
                catalog.nodeOrder[#catalog.nodeOrder + 1] = nodeID
            else
                -- Counted and itemised — never silent (1.0.11).
                catalog.skipped[#catalog.skipped + 1] =
                    { nodeID = nodeID, reason = skipReason or "unreadable" }
            end
        end
    end
    table.sort(catalog.groups, function(a, b) return a.orderIndex < b.orderIndex end)
    if #catalog.groups == 0 then
        catalog.groups[1] = { groupID = 0, name = className or "", orderIndex = 0 }
    end

    if #catalog.nodeOrder == 0 then
        local first = catalog.skipped[1]
        Note("error", "FetchClassCatalog exit: zero readable nodes of "
            .. tostring(listed) .. " listed"
            .. (first and (" — first skip: node " .. tostring(first.nodeID)
                .. " (" .. first.reason .. ")") or ""))
        return nil, "the game returned no readable talents for your current setup"
    end
    if #catalog.skipped > 0 then
        catalog.partial = true
        local first = catalog.skipped[1]
        Note("error", "FetchClassCatalog partial: " .. #catalog.skipped
            .. " of " .. tostring(listed) .. " nodes unreadable — first: node "
            .. tostring(first.nodeID) .. " (" .. first.reason .. ")")
    end

    -- Unspent points: the tree-currency row the gate conditions
    -- name (zTalentPlanner reads quantity the same way), read
    -- with staged changes EXCLUDED — the committed build is
    -- ITCH's subject. A secret quantity is not read — unspent
    -- keeps what was plainly read, never a sealed number stored
    -- as fact.
    local gateCurrency = nil
    for _, node in pairs(catalog.nodes) do
        if node.gates[1] then gateCurrency = node.gates[1].currencyID break end
    end
    local currencyRows = callAPI("C_Traits.GetTreeCurrencyInfo",
        C("C_Traits", "GetTreeCurrencyInfo"), configID, treeIDs[1], true)
    if type(currencyRows) == "table" and not SecretTable(currencyRows, "talent currency rows") then
        -- The tree's own currencies, for FinishCatalog's gate
        -- currency match (1.0.26).
        catalog.gateCurrencies = {}
        for _, row in ipairs(currencyRows) do
            if type(row) == "table" and not SecretTable(row, "talent currency row") then
                local quantity = PlainNumber(row.quantity, "talent currency quantity")
                local rowCurrency = PlainValue(row.traitCurrencyID, "talent currency ID")
                if rowCurrency ~= nil then
                    catalog.gateCurrencies[rowCurrency] = true
                end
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
        gateCurrencies = { [currencyID] = true },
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

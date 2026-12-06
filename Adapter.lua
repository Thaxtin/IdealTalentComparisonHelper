-- Ideal Talent Comparison Helper (ITCH) — Adapter.lua
--
-- THE ONLY FILE THAT TOUCHES THE GAME API.
-- Pattern stolen from Legacy Swap's Adapter.lua (single adapter, header
-- documenting which calls are confirmed). Every other ITCH file asks the
-- Adapter for data; if a client fact is wrong, the fix lives here alone.
--
-- Verification status legend used throughout this file:
--   PEER-CONFIRMED — seen working in a shipping Forever addon's code
--                    (see ~/workspace/talents-peer-code/CODE-REVIEW.md and
--                    ~/workspace/legacy-peer-code/CODE-REVIEW.md).
--   PROBE-VERIFIED — confirmed on the live Forever client by IPROBE
--                    (upload 2026-12-05, probe v0.14.0, client build
--                    71309; analysis/FINDINGS-2026-12-05.md).
--   TODO-PROBE     — not yet verified on the live Forever client. Per the
--                    live-verification skill, these must be probed in game
--                    (IPROBE) before any feature depends on them. They are
--                    listed again in ../BUILD-PLAN.md.

ITCH.Adapter = {}
local A = ITCH.Adapter

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c
end

-- Record API availability once per login into SavedVariables diagnostics,
-- so a bad patch day is debuggable from the uploaded file (FTM/TF habit).
function A.Probe()
    local diag = ITCH.Store.Diag()
    diag.api = {
        C_Traits = type(C_Traits) == "table",
        C_ClassTalents = type(C_ClassTalents) == "table",
        PurchaseRank = C_Traits and type(C_Traits.PurchaseRank) == "function" or false,
        RollbackConfig = C_Traits and type(C_Traits.RollbackConfig) == "function" or false,
        RefundRank = C_Traits and type(C_Traits.RefundRank) == "function" or false,
        GenerateInspectImportString = C_Traits and type(C_Traits.GenerateInspectImportString) == "function" or false,
        LegacyConsts = type(Constants) == "table" and type(Constants.LegacyConsts) == "table" or false,
        issecretvalue = type(issecretvalue) == "function",
    }
    -- TODO-PROBE: client build string source on Forever (GetBuildInfo is
    -- the textbook name; unproven here). Used to stamp the effect DB.
    diag.clientBuild = call(GetBuildInfo)
end

-- ---------------------------------------------------------------------------
-- Class talents — live reading (PEER-CONFIRMED via MYTalent/TF/zTP)
-- ---------------------------------------------------------------------------

-- Borrow the player's own active config ID (MYTalent's BorrowConfigID).
-- PROBE-VERIFIED (71309): GetCombatConfigIDForSpecGroup(1) and
-- C_ClassTalents.GetActiveConfigID() both returned the same live config
-- ID (719565 for Thaxtin). Spec-group call first (MYT's order), active
-- config as fallback.
function A.GetActiveConfigID()
    if C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
        local id = call(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, A.GetSpecGroup())
        if id then return id end
    end
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        return call(C_ClassTalents.GetActiveConfigID)
    end
    return nil
end

-- PROBE-VERIFIED (71309): GetActiveSpecGroup is ABSENT on the Forever
-- client (probe recorded "absent"; GetNumSpecGroups() returned 1), so
-- the default of 1 is the live behaviour, not a guess.
function A.GetSpecGroup()
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        return call(C_SpecializationInfo.GetActiveSpecGroup) or 1
    end
    return 1
end

-- Walk the live class tree. Returns a catalog:
--   { trees = { [treeIndex] = { id=, name=, nodes = { [nodeID] = node } } },
--     nodeByID = { [nodeID] = node },
--     currencyEntries = <raw GetTreeCurrencyInfo rows, uninterpreted> }
-- node = { id, spellID, name, maxRank, posX, posY,
--          entries = { [entryID] = { spellID=, name=, maxRank= } },
--          condition = <raw client condition or nil> }
-- Live-first rule: NOTHING bundled is trusted over this walk. Any bundled
-- row must join to a live node by spell ID (Talents Forever's spell-match
-- rule) or be treated as not catalogued.
--
-- PROBE-VERIFIED route (71309; MYTalent's Fetch.lua is the working model):
--   configID        <- A.GetActiveConfigID()
--   treeIDs         <- C_Traits.GetConfigInfo(configID).treeIDs
--                      (Forever: ONE class tree — 1116 for Warlock,
--                      52 nodes. The three "trees" the player sees are
--                      GROUPS inside it, below.)
--   group display   <- C_Traits.GetGroupDisplayInfoByTreeID(treeID):
--                      { groupID, displayName, orderIndex } per group
--                      (Affliction / Demonology / Destruction). A node
--                      belongs to the first of its groupIDs that is a
--                      display group (MYT's lineOf rule).
--   nodes           <- C_Traits.GetTreeNodes(treeID), then per node
--                      C_Traits.GetNodeInfo(configID, nodeID) — probe
--                      recorded the full field shape (activeRank,
--                      currentRank, ranksPurchased, entryIDs,
--                      activeEntry, maxRanks, posX/posY, groupIDs,
--                      conditionIDs).
--   entry -> spell  <- C_Traits.GetEntryInfo(configID, entryID)
--                      .definitionID -> C_Traits.GetDefinitionInfo(id)
--                      .spellID -> C_Spell.GetSpellInfo(spellID).name
--                      (probe confirmed C_Spell.GetSpellInfo returns a
--                      table on this client).
-- Sanity gate (MYT pattern): a walk that finds implausibly few nodes is
-- malformed, not a small tree — return nil rather than a broken catalog.
local MIN_CATALOG_NODES = 20 -- live Warlock tree has 52 (probe, 71309)

function A.FetchClassCatalog(classFile)
    if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes
        and C_Traits.GetNodeInfo) then
        return nil
    end
    local configID = A.GetActiveConfigID()
    if not configID then return nil end
    local configInfo = call(C_Traits.GetConfigInfo, configID)
    if not configInfo or type(configInfo.treeIDs) ~= "table" then return nil end

    local catalog = { trees = {}, nodeByID = {}, currencyEntries = nil }
    local totalNodes = 0

    for _, treeID in ipairs(configInfo.treeIDs) do
        -- Raw currency rows are captured here and interpreted at the
        -- end of the walk (the talent row is picked by the currency ID
        -- the gate conditions name — see PickCurrencyRow).
        if C_Traits.GetTreeCurrencyInfo and not catalog.currencyEntries then
            catalog.currencyEntries = call(C_Traits.GetTreeCurrencyInfo, configID, treeID, false)
        end

        -- Display groups = the per-tree split the player sees.
        local groups = {}
        if C_Traits.GetGroupDisplayInfoByTreeID then
            local infos = call(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
            if type(infos) == "table" then
                for _, gi in pairs(infos) do
                    if gi.groupID then
                        groups[#groups + 1] = {
                            id = gi.groupID,
                            name = gi.displayName,
                            order = gi.orderIndex or 0,
                        }
                    end
                end
            end
        end
        table.sort(groups, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return (a.name or "") < (b.name or "")
        end)
        if #groups == 0 then
            -- No display groups on this client: fall back to ONE tree
            -- named from the client's own tree info (never an invented
            -- name). The split then honestly shows a single tree.
            local title = nil
            if C_Traits.GetTreeInfo then
                local ti = call(C_Traits.GetTreeInfo, configID, treeID)
                title = ti and ti.titleText or nil
            end
            groups[1] = { id = treeID, name = title, order = 0 }
        end
        local treeIndexByGroup = {}
        for _, g in ipairs(groups) do
            catalog.trees[#catalog.trees + 1] = { id = g.id, name = g.name, nodes = {} }
            treeIndexByGroup[g.id] = #catalog.trees
        end

        local nodeIDs = call(C_Traits.GetTreeNodes, treeID)
        if type(nodeIDs) ~= "table" then return nil end
        for _, nodeID in ipairs(nodeIDs) do
            local node = A.FetchNode(configID, nodeID)
            if node then
                totalNodes = totalNodes + 1
                catalog.nodeByID[nodeID] = node
                -- First of the node's groupIDs that is a display group
                -- decides its tree (MYT). A node matching no group goes
                -- to the first tree and is counted in diagnostics — on
                -- the live client every class node is expected to match.
                local idx = nil
                for _, gid in ipairs(node.groupIDs or {}) do
                    if treeIndexByGroup[gid] then idx = treeIndexByGroup[gid] break end
                end
                if not idx then
                    idx = 1
                    local diag = ITCH.Store and ITCH.Store.Diag()
                    if diag then diag.ungroupedNodes = (diag.ungroupedNodes or 0) + 1 end
                end
                catalog.trees[idx].nodes[nodeID] = node
            end
        end
    end

    if totalNodes < MIN_CATALOG_NODES then return nil end
    catalog.configID = configID
    -- Unspent talent points, from the tree currency rows captured above
    -- (build 0.2.0): the row is identified by the traitCurrencyID the
    -- nodes' gate conditions name (pre-build audit); a lone row needs
    -- no identification. quantity = unspent points (zTalentPlanner's
    -- GetUnspentPoints reads the same field the same way).
    local gateCurrencies = {}
    for _, node in pairs(catalog.nodeByID) do
        for _, gate in ipairs(node.gates or {}) do
            if gate.currencyID then gateCurrencies[gate.currencyID] = true end
        end
    end
    local row = A.PickCurrencyRow(catalog.currencyEntries, gateCurrencies)
    if row then
        catalog.unspentPoints = row.quantity or 0
        catalog.currencyID = row.traitCurrencyID
    end
    return catalog
end

-- Pick the talent-point row out of raw GetTreeCurrencyInfo rows:
-- the row whose traitCurrencyID a gate condition named, else the only
-- row. Returns nil when the rows can't be identified honestly.
function A.PickCurrencyRow(rows, preferredCurrencyIDs)
    if type(rows) ~= "table" then return nil end
    local only = nil
    for _, row in pairs(rows) do
        if type(row) == "table" then
            if preferredCurrencyIDs and row.traitCurrencyID
                and preferredCurrencyIDs[row.traitCurrencyID] then
                return row
            end
            if only == nil then only = row else only = false end
        end
    end
    if only then return only end
    return nil
end

-- Resolve a list of condition IDs into POINT GATES (build 0.2.0).
-- C_Traits.GetConditionInfo is PEER-CONFIRMED (MYTalent resolves every
-- node's and entry's conditionIDs through it) and its shape is
-- PROBE-VERIFIED (71309: spentAmountRequired, isGate, isSufficient,
-- traitCurrencyID, tooltipText, type). Only conditions carrying a
-- spentAmountRequired are point gates — the sandbox enforces those
-- from data; other condition kinds (visibility, sufficiency) are the
-- client's own business and are not reinterpreted here.
-- Returns { { required=, currencyID=, isGate=, text= }, ... }.
function A.FetchGates(configID, conditionIDs)
    local gates = {}
    if not (C_Traits and C_Traits.GetConditionInfo) then return gates end
    for _, condID in ipairs(conditionIDs or {}) do
        local ci = call(C_Traits.GetConditionInfo, configID, condID)
        if ci and (ci.spentAmountRequired or 0) > 0 then
            gates[#gates + 1] = {
                required = ci.spentAmountRequired,
                currencyID = ci.traitCurrencyID,
                isGate = ci.isGate == true,
                text = ci.tooltipText,
            }
        end
    end
    return gates
end

-- One live node, in catalog shape. The node's display spell/name come
-- from its ACTIVE entry (what the player actually has); a node with no
-- active entry falls back to its first entry (Talents Forever's rule:
-- n.activeEntry.entryID or n.entryIDs[1]).
-- Build 0.2.0 keeps what the tree view and sandbox need from the same
-- walk: visibleEdges (prerequisite links — MYTalent's Fetch.lua reads
-- them off this very call: { targetNode, type, visualStyle }, type 2 =
-- sufficient / 3 = required), conditionIDs + resolved point gates, the
-- ordered entryIDs, and the choice flag (#entryIDs > 1, derived at
-- runtime per the pre-build audit — no probe needed).
function A.FetchNode(configID, nodeID)
    local info = call(C_Traits.GetNodeInfo, configID, nodeID)
    if not info then return nil end
    local node = {
        id = info.ID or nodeID,
        maxRank = info.maxRanks or 0,
        posX = info.posX, posY = info.posY,
        groupIDs = info.groupIDs,
        type = info.type,
        conditionIDs = info.conditionIDs,
        gates = A.FetchGates(configID, info.conditionIDs),
        entryIDs = info.entryIDs or {},
        edges = {},
        entries = {},
    }
    node.isChoice = #node.entryIDs > 1
    for _, edge in ipairs(info.visibleEdges or {}) do
        if edge.targetNode then
            node.edges[#node.edges + 1] = {
                to = edge.targetNode,
                type = edge.type,
                style = edge.visualStyle,
            }
        end
    end
    local activeEntryID = nil
    if type(info.activeEntry) == "table" then
        activeEntryID = info.activeEntry.entryID
    end
    if not activeEntryID and info.entryIDs then
        activeEntryID = info.entryIDs[1]
    end
    for _, entryID in ipairs(node.entryIDs) do
        local entry = A.FetchEntry(configID, entryID)
        if entry then
            node.entries[entryID] = entry
            if entryID == activeEntryID then
                node.spellID = entry.spellID
                node.name = entry.name
            end
        end
    end
    if not node.name then
        -- No entry resolved (or no active entry matched): take the
        -- first entry that did, so the node still has an honest name.
        for _, entryID in ipairs(node.entryIDs) do
            local entry = node.entries[entryID]
            if entry then node.spellID, node.name = entry.spellID, entry.name break end
        end
    end
    return node
end

-- One entry: spell + name via definition -> spell info (MYT pattern),
-- plus its own resolved point gates (entry-level conditions are
-- PEER-CONFIRMED — MYTalent resolves entryInfo.conditionIDs too).
function A.FetchEntry(configID, entryID)
    if not (C_Traits and C_Traits.GetEntryInfo) then return nil end
    local entryInfo = call(C_Traits.GetEntryInfo, configID, entryID)
    if not entryInfo then return nil end
    local entry = {
        maxRank = entryInfo.maxRanks or 0,
        conditionIDs = entryInfo.conditionIDs,
        gates = A.FetchGates(configID, entryInfo.conditionIDs),
    }
    if entryInfo.definitionID and C_Traits.GetDefinitionInfo then
        local def = call(C_Traits.GetDefinitionInfo, entryInfo.definitionID)
        if def then entry.spellID = def.spellID end
    end
    if entry.spellID and C_Spell and C_Spell.GetSpellInfo then
        local si = call(C_Spell.GetSpellInfo, entry.spellID)
        if type(si) == "table" then entry.name = si.name end
    end
    return entry
end

-- Icon texture for a spell. PEER-CONFIRMED route: C_Spell.GetSpellTexture
-- (MYTalent's API.lua). Returns nil when the client has no answer — the
-- UI falls back to a question-mark icon rather than a blank tile.
function A.GetSpellTexture(spellID)
    if spellID and C_Spell and C_Spell.GetSpellTexture then
        return call(C_Spell.GetSpellTexture, spellID)
    end
    return nil
end

-- The player's COMMITTED ranks: { [nodeID] = { entry=entryID, rank=n } }.
-- Committed rank is NodeInfo.ranksPurchased (FTM's model-wide rule);
-- currentRank includes staged clicks and is NOT used here. Staged
-- (clicked but uncommitted) points are reported separately — the summary
-- always describes the committed build (gap analysis 3.6).
function A.FetchCommittedRanks()
    if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes
        and C_Traits.GetNodeInfo) then
        return nil, false
    end
    local configID = A.GetActiveConfigID()
    if not configID then return nil, false end
    local configInfo = call(C_Traits.GetConfigInfo, configID)
    if not configInfo or type(configInfo.treeIDs) ~= "table" then
        return nil, false
    end
    local ranks = {}
    for _, treeID in ipairs(configInfo.treeIDs) do
        local nodeIDs = call(C_Traits.GetTreeNodes, treeID)
        if type(nodeIDs) == "table" then
            for _, nodeID in ipairs(nodeIDs) do
                local info = call(C_Traits.GetNodeInfo, configID, nodeID)
                if info and (info.ranksPurchased or 0) > 0 then
                    local entryID = nil
                    if type(info.activeEntry) == "table" then
                        entryID = info.activeEntry.entryID
                    end
                    if not entryID and info.entryIDsWithCommittedRanks then
                        entryID = info.entryIDsWithCommittedRanks[1]
                    end
                    if not entryID and info.entryIDs then
                        entryID = info.entryIDs[1]
                    end
                    ranks[nodeID] = { entry = entryID, rank = info.ranksPurchased }
                end
            end
        end
    end
    return ranks, A.HasStagedChanges()
end

-- Staged-changes detection. PROBE-VERIFIED existence (71309 census):
-- C_Traits.ConfigHasStagedChanges is a real member of C_Traits on this
-- client, and the probe's GetStagedChangesCost(configID) call returned
-- a table. Peers refuse to apply while staged changes exist (MYT
-- pre-flight, zTP apply gate). Read-only use here: the UI warns that
-- the summary shows the committed build.
function A.HasStagedChanges()
    local configID = A.GetActiveConfigID()
    if configID and C_Traits and C_Traits.ConfigHasStagedChanges then
        return call(C_Traits.ConfigHasStagedChanges, configID) == true
    end
    return false
end

-- Talent point budget comes from the tree currency, NEVER from character
-- level — Legacy's "Talented" perk can grant points early (gap 3.9).
-- Build 0.2.0: the row semantics are settled by the pre-build audit —
-- quantity is the UNSPENT point count (zTalentPlanner's shipping code
-- reads the same call the same way), and the talent row is identified
-- by the traitCurrencyID the gate conditions name. FetchClassCatalog
-- resolves it into catalog.unspentPoints; this wrapper re-reads live.
function A.FetchTalentCurrency(treeID, preferredCurrencyIDs)
    if not (C_Traits and C_Traits.GetTreeCurrencyInfo) then return nil end
    local configID = A.GetActiveConfigID()
    if not configID then return nil end
    local rows = call(C_Traits.GetTreeCurrencyInfo, configID, treeID, false)
    local row = A.PickCurrencyRow(rows, preferredCurrencyIDs)
    if not row then return nil end
    return {
        unspent = row.quantity or 0,
        spent = row.spent,
        max = row.maxQuantity,
        currencyID = row.traitCurrencyID,
    }
end

-- ---------------------------------------------------------------------------
-- Class talents — spending (used ONLY by Apply.lua)
-- ---------------------------------------------------------------------------

function A.CanEditTalents()
    -- PEER-CONFIRMED: C_ClassTalents.CanEditTalents (MYT pre-flight).
    return false
end

function A.PurchaseRank(configID, nodeID, rank)
    -- PEER-CONFIRMED: C_Traits.PurchaseRank (all four talent peers).
    return false
end

function A.CommitConfig(configID)
    -- PEER-CONFIRMED: C_ClassTalents.CommitConfig preferred,
    -- C_Traits.CommitConfig fallback (MYT API.lua).
    return false
end

function A.RollbackConfig(configID)
    -- PEER-CONFIRMED: C_Traits.RollbackConfig (MYT, zTP).
    return false
end

-- ---------------------------------------------------------------------------
-- Legacy tree (PEER-CONFIRMED via all four Legacy peers)
-- ---------------------------------------------------------------------------

-- Tree IDs and currency come from the client's own constants when present;
-- literals are fallback only (LegacyManager/Your Legacy/Legacy Swap).
-- PEER-CONFIRMED values from peer code: Legacy currency ID 4225.
-- TODO-PROBE: Constants.LegacyConsts field names on the live client.
function A.LegacyConsts()
    local out = { currencyID = 4225, treeIDs = nil }
    if type(Constants) == "table" and type(Constants.LegacyConsts) == "table" then
        out.fromClient = true
        -- fields copied defensively in the Legacy build pass
    end
    return out
end

-- Legacy points: earned (account-wide) vs spendable (per character).
-- The per-character cap is read LIVE from the currency's maxQuantity —
-- NEVER hard-code 16 (LegacyManager does it right; the cap will rise).
function A.FetchLegacyCurrency()
    -- PEER-CONFIRMED: C_Traits.GetTreeCurrencyInfo -> maxQuantity is the cap.
    return nil -- { spent=, earned=, cap= } (foundation stub)
end

function A.FetchLegacyCatalog()
    -- PEER-CONFIRMED: same C_Traits walk as class trees, keyed by the
    -- Legacy tree IDs from A.LegacyConsts(); tier gates come from node
    -- conditions' spentAmountRequired (5 and 10 in-tree at launch).
    return nil -- foundation stub
end

function A.FetchLegacyRanks()
    return nil -- { [nodeID] = { entry=, rank= } } (foundation stub)
end

-- Progress toward the next earned Legacy point in a locked plan, e.g.
-- profession skill 108/150. Sources differ per earning track.
-- TODO-PROBE: every earning-track progress source (profession skill lines,
-- renown/progress-track API names seen in Your Legacy's code, exploration
-- and achievement progress) — none may be guessed.
function A.FetchLegacyProgress(trackKey)
    return nil -- { current=, needed=, label= } (foundation stub)
end

-- ---------------------------------------------------------------------------
-- Misc client facts
-- ---------------------------------------------------------------------------

function A.UnitClassFile()
    local _, classFile = UnitClass("player") -- textbook call; TODO-PROBE on Forever
    return classFile
end

function A.UnitLevel()
    return UnitLevel("player") -- textbook call; TODO-PROBE on Forever
end

function A.InCombat()
    return InCombatLockdown() == true -- textbook call; TODO-PROBE on Forever
end

-- Name of the game's own talent frame, for the "open ITCH" button we
-- attach to it. TODO-PROBE: frame name on Forever (peers overlay
-- Blizzard's talent window for Legacy; the class-talent frame name is
-- NOT confirmed from peer code read so far).
function A.TalentFrameName()
    return nil
end

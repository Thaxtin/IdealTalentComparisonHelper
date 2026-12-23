-- ITCH test fixtures: fake client data in the exact shapes the real
-- client returns. The Warlock client below is modelled on the
-- 2026-12-20 IPROBE tree-catalog capture (arrival 2026-12-20-1136,
-- sessions 16-17, five identical records): Warlock tree 1116, 52
-- nodes / 52 entries, in the client's own listing order, with real
-- node/entry/definition/spell IDs, positions, max ranks, group IDs
-- and visible edges. The capture's build stamp is 71542 (the figure
-- GetBuildInfo reported when it ran) -- NOT 71309, the build ITCH's
-- request cited; the discrepancy is the client's own and is recorded
-- here, not smoothed over.
--
-- What the capture does NOT carry, and how this fixture handles it:
-- * Names: the capture's definitions came back nameless on this
--   fork, so names were joined onto the capture's spellIDs from the
--   2026-12-05 research catalogue (the old fixture's talent table).
--   The join is forced by tier + max-rank + the capture's own edges
--   (all eight edges land exactly on the research prerequisite
--   pairs) and corroborated per spell against MYTalent's live-client
--   archive (spell/entry/max agree on all 52 nodes; effect-value
--   signatures match the verified EffectDB entries). The Lab's
--   named capture (IPROBE v0.17.71) will close the join for good
--   when it lands. Definitions here carry spellID only -- no name --
--   because that is what this fork's GetDefinitionInfo returns; the
--   Adapter's spell-name fallback is the path names arrive by.
-- * Group names/order: unobtainable from the client (the probe's
--   groupsRoute was "none"). The three display groups below are the
--   per-node group IDs every node of a cluster shares (11629 /
--   11636 / 11637), named by their joined member talents -- the
--   11629 cluster holds Improved Life Tap -- and ordered by the
--   clusters' left-to-right positions. Inference, stated as such.
-- * Point gates: REAL since 1.0.26 (FIX-1026 item 9). The Lab's
--   conditions re-read (arrival 2026-12-20-2315) settled all 18:
--   type 0, traitCurrencyID 3820, isGate=false, plain points-spent
--   ladders per tree. Row 1 nodes carry no condition (the 10 of
--   52); rows 2-7 carry their tree's ladder condition. The map
--   below is that read verbatim — condition 43506 riding the
--   Demonology row-4 nodes (Fel Domination, Demonic Brand,
--   Decimation) is the read's own named anchor.
-- * Committed ranks: unchanged from the old fixture (Affliction 11 /
--   Demonology 15 / Destruction 0, 0 unspent) -- the scenario the
--   suite's live-read rows are written against; the catalog lines
--   carry no committed state.

local F = {}

-- One row per node, in the capture's listing order:
-- { nodeID, posX, posY, maxRanks, groupIDs (capture order, comma
--   list), tree, entryID, definitionID, spellID, researchRow, name,
--   committed, edges = { { targetNodeID, edgeType }, ... } }
local WARLOCK_NODES = {
    { 105874, 9680, 5730, 1, "11638,11637", "Destruction", 130604, 135405, 412758, 7, "Incinerate", 0 },
    { 105875, 10280, 5130, 5, "11639,11637", "Destruction", 130605, 135406, 426316, 6, "Shadow and Flame", 0 },
    { 105876, 9680, 4530, 1, "11640,12815,11637", "Destruction", 130606, 135407, 1225228, 5, "Bane of Havoc", 0, edges = { {105874, 2} } },
    { 105877, 10280, 4530, 3, "11640,11637,12815", "Destruction", 130607, 135408, 412751, 5, "Fire and Brimstone", 0 },
    { 105878, 9080, 4530, 2, "11640,11637,12815", "Destruction", 130608, 135409, 18073, 5, "Pyroclasm", 0 },
    { 105879, 9680, 3930, 3, "11641,11637,12815,12816", "Destruction", 130609, 135410, 17927, 4, "Agonizing Flames", 0 },
    { 105880, 10280, 3930, 1, "11641,11637,12815,12816", "Destruction", 130610, 135411, 1293817, 4, "Conflagrate", 0, edges = { {105877, 2} } },
    { 105881, 9080, 2130, 2, "12815,12816,12817,12818,12819,11637", "Destruction", 130611, 135412, 17917, 1, "Destructive Reach", 0 },
    { 105882, 9080, 3930, 3, "11641,11637,12815,12816", "Destruction", 130612, 135413, 18135, 4, "Intensity", 0, edges = { {105878, 2} } },
    { 105883, 9680, 3330, 5, "11642,11637,12815,12816,12817", "Destruction", 130613, 135414, 17959, 3, "Ruin", 0 },
    { 105884, 10280, 3330, 1, "11642,11637,12815,12816,12817", "Destruction", 130614, 135415, 17877, 3, "Shadowburn", 0 },
    { 105885, 9080, 2730, 5, "11643,11637,12815,12816,12817,12818", "Destruction", 130615, 135416, 1225220, 2, "Molten Skin", 0 },
    { 105886, 10280, 2730, 5, "11643,11637,12815,12816,12817,12818", "Destruction", 130616, 135417, 18119, 2, "Aftermath", 0 },
    { 105887, 9680, 2730, 3, "11643,11637,12815,12816,12817,12818", "Destruction", 130617, 135418, 17778, 2, "Cataclysm", 0 },
    { 105888, 10280, 2130, 5, "11637,12815,12816,12817,12818,12819", "Destruction", 130618, 135419, 17788, 1, "Bane", 0 },
    { 105889, 9680, 2130, 5, "11637,12815,12816,12817,12818,12819", "Destruction", 130619, 135420, 17793, 1, "Improved Shadow Bolt", 0 },
    { 105890, 5620, 5730, 1, "11630,11636", "Demonology", 130620, 135421, 425464, 7, "Demonic Pact", 0 },
    { 105891, 6220, 5130, 5, "11631,11636", "Demonology", 130621, 135422, 23785, 6, "Master Demonologist", 0 },
    { 105892, 5620, 4530, 1, "11632,12810,11636", "Demonology", 130622, 135423, 19028, 5, "Soul Link", 0, edges = { {105890, 2} } },
    { 105893, 6220, 4530, 3, "11632,11636,12810", "Demonology", 130623, 135424, 412732, 5, "Demonic Knowledge", 0 },
    { 105894, 5020, 4530, 3, "11632,11636,12810", "Demonology", 130624, 135425, 1225217, 5, "Improved Felhunter", 0 },
    { 105895, 6220, 3930, 1, "11633,12810,12811,11636", "Demonology", 130625, 135426, 18708, 4, "Fel Domination", 0 },
    { 105896, 6820, 3930, 3, "11633,11636,12810,12811", "Demonology", 130626, 135427, 1293695, 4, "Demonic Brand", 0 },
    { 105897, 5020, 3930, 2, "11633,11636,12810,12811", "Demonology", 130627, 135428, 440870, 4, "Decimation", 0 },
    { 105898, 6220, 3330, 2, "11634,11636,12810,12811,12812", "Demonology", 130628, 135429, 18709, 3, "Master Summoner", 0, edges = { {105895, 2} } },
    { 105899, 6820, 2730, 2, "11635,12810,12811,12812,12813,11636", "Demonology", 130629, 135430, 1225214, 2, "Demonic Energies", 0 },
    { 105900, 5620, 3330, 1, "11634,11636,12810,12811,12812", "Demonology", 130630, 135431, 18788, 3, "Demonic Sacrifice", 0, edges = { {105892, 2} } },
    { 105901, 5020, 3330, 3, "11634,11636,12810,12811,12812", "Demonology", 130631, 135432, 18754, 3, "Improved Sayaad", 0 },
    { 105902, 5020, 2730, 2, "11635,12810,12811,12812,12813,11636", "Demonology", 130632, 135433, 1235316, 2, "Demonic Aegis", 2 },
    { 105903, 6220, 2730, 3, "11635,11636,12810,12811,12812,12813", "Demonology", 130633, 135434, 18731, 2, "Fel Vitality", 3 },
    { 105904, 5620, 2730, 3, "11635,11636,12810,12811,12812,12813", "Demonology", 130634, 135435, 18705, 2, "Improved Voidwalker", 0 },
    { 105905, 5020, 2130, 2, "12810,12811,12812,12813,12814,11636", "Demonology", 130635, 135436, 18703, 1, "Improved Health Funnel", 2 },
    { 105906, 6820, 2130, 5, "11636,12810,12811,12812,12813,12814", "Demonology", 130636, 135437, 18769, 1, "Unholy Power", 0 },
    { 105907, 6220, 2130, 5, "11636,12810,12811,12812,12813,12814", "Demonology", 130637, 135438, 18697, 1, "Demonic Embrace", 5 },
    { 105908, 5620, 2130, 3, "11636,12810,12811,12812,12813,12814", "Demonology", 130638, 135439, 18694, 1, "Improved Imp", 3 },
    { 105909, 1620, 5730, 1, "11623,11629", "Affliction", 130639, 135440, 1316697, 7, "Wrack", 0 },
    { 105910, 2220, 5130, 5, "11624,11629", "Affliction", 130640, 135441, 18271, 6, "Shadow Mastery", 0 },
    { 105911, 2220, 4530, 3, "11625,11629,12805", "Affliction", 130641, 135442, 17804, 5, "Soul Siphon", 0 },
    { 105912, 1620, 4530, 1, "11625,11629,12805", "Affliction", 130642, 135443, 18265, 5, "Siphon Life", 0, edges = { {105909, 2} } },
    { 105913, 2220, 3930, 1, "11626,11629,12805,12806", "Affliction", 130643, 135444, 18223, 4, "Curse of Exhaustion", 0 },
    { 105914, 1620, 3930, 2, "11626,11629,12805,12806", "Affliction", 130644, 135445, 18094, 4, "Nightfall", 0 },
    { 105916, 2220, 3320, 1, "11627,11629,12805,12806,12807", "Affliction", 130646, 135447, 18288, 3, "Amplify Curse", 0, edges = { {105913, 2} } },
    { 105917, 2820, 3330, 3, "11627,11629,12805,12806,12807", "Affliction", 130647, 135448, 427712, 3, "Pandemic", 0 },
    { 105918, 1620, 3330, 3, "11627,11629,12805,12806,12807", "Affliction", 130648, 135449, 17783, 3, "Fel Concentration", 0 },
    { 105919, 1020, 3330, 2, "11627,11629,12805,12806,12807", "Affliction", 130649, 135450, 18827, 3, "Improved Bane of Agony", 0 },
    { 105920, 2220, 2730, 3, "11628,11629,12805,12806,12807,12808", "Affliction", 130650, 135451, 403511, 2, "Improved Drains", 0 },
    { 105921, 1020, 2120, 2, "12805,12806,12807,12808,12809,11629", "Affliction", 130651, 135452, 18182, 1, "Improved Life Tap", 2 },
    { 105922, 1620, 2730, 2, "11628,11629,12805,12806,12807,12808", "Affliction", 130652, 135453, 437032, 2, "Soul Harvest", 0 },
    { 105923, 1020, 2730, 2, "11628,11629,12805,12806,12807,12808", "Affliction", 130653, 135454, 18218, 2, "Grim Reach", 0 },
    { 105924, 2220, 2130, 5, "11629,12805,12806,12807,12808,12809", "Affliction", 130654, 135455, 17810, 1, "Improved Corruption", 4 },
    { 105925, 1620, 2130, 5, "11629,12805,12806,12807,12808,12809", "Affliction", 130655, 135456, 18174, 1, "Suppression", 5 },
    { 110876, 1020, 3930, 5, "11626,12805,12806,11629", "Affliction", 137874, 142628, 1310949, 4, "Malevolence", 0 },
}

-- Display groups: the shared per-cluster group IDs, named by
-- inference (see header). Order follows the clusters' positions.
local WARLOCK_GROUPS = {
    { groupID = 11629, displayName = "Affliction", orderIndex = 0 },
    { groupID = 11636, displayName = "Demonology", orderIndex = 1 },
    { groupID = 11637, displayName = "Destruction", orderIndex = 2 },
}

function F.InstallWarlockClient()
    local nodes, entries, defs, conds = {}, {}, {}, {}
    local defByNode = {}
    local nodeIDs = {}
    local byName = {}
    local spells = {}
    for _, spec in ipairs(WARLOCK_NODES) do
        local nodeID, px, py, maxRank = spec[1], spec[2], spec[3], spec[4]
        local groupIDs = {}
        for gid in spec[5]:gmatch("%d+") do groupIDs[#groupIDs + 1] = tonumber(gid) end
        local entryID, defID, spellID = spec[7], spec[8], spec[9]
        local row, name, committed = spec[10], spec[11], spec[12]
        entries[entryID] = { definitionID = defID, maxRanks = maxRank }
        defByNode[nodeID] = defID
        defs[defID] = { spellID = spellID }
        spells[spellID] = { name = name, icon = "tex" .. spellID }
        local edges = {}
        if spec.edges then
            for _, e in ipairs(spec.edges) do
                edges[#edges + 1] = { targetNode = e[1], type = e[2], visualStyle = 1 }
            end
        end
        local info = {
            ID = nodeID, posX = px, posY = py,
            type = 0, maxRanks = maxRank, totalMaxRanks = maxRank,
            entryIDs = { entryID }, groupIDs = groupIDs,
            visibleEdges = edges, conditionIDs = {},
            ranksPurchased = committed, activeRank = committed,
            currentRank = committed,
            activeEntryID = committed > 0 and entryID or nil,
        }
        -- Real conditions (see header): ladder by tree, row 7
        -- first. Affliction 43497-43502: 16/11/6/1/0/0;
        -- Demonology 43503-43508: 13/8/3/0/0/0; Destruction
        -- 43509-43514: 30/25/20/15/10/5. All isGate=false,
        -- currency 3820 — the Adapter's substance rule (1.0.26)
        -- is what promotes the positive thresholds to gates.
        local LADDER = {
            Affliction = { base = 43497, req = { [7] = 16, [6] = 11, [5] = 6, [4] = 1, [3] = 0, [2] = 0 } },
            Demonology = { base = 43503, req = { [7] = 13, [6] = 8, [5] = 3, [4] = 0, [3] = 0, [2] = 0 } },
            Destruction = { base = 43509, req = { [7] = 30, [6] = 25, [5] = 20, [4] = 15, [3] = 10, [2] = 5 } },
        }
        local ladder = LADDER[spec[6]]
        if ladder and row >= 2 then
            local condID = ladder.base + (7 - row)
            conds[condID] = {
                type = 0, isGate = false, isAlwaysMet = false,
                isSufficient = false,
                spentAmountRequired = ladder.req[row],
                traitCurrencyID = 3820,
            }
            info.conditionIDs[1] = condID
        end
        nodes[nodeID] = info
        byName[name] = nodeID
        nodeIDs[#nodeIDs + 1] = nodeID
    end

    Harness.client = {
        className = "Warlock", classFile = "WARLOCK", classID = 9, level = 34,
    }
    _G.C_Traits = {
        GetTreeIDsByClassID = function() return { 1116 } end,
        GetTreeNodes = function(treeID)
            if treeID == 1116 then return nodeIDs end
            return F._legacyNodes[treeID] or {}
        end,
        GetNodeInfo = function(_, nodeID) return nodes[nodeID] or F._legacyNodeInfo[nodeID] end,
        GetEntryInfo = function(_, entryID) return entries[entryID] or F._legacyEntries[entryID] end,
        GetDefinitionInfo = function(defID) return defs[defID] or F._legacyDefs[defID] end,
        GetConditionInfo = function(_, condID) return conds[condID] or F._legacyConds[condID] end,
        GetGroupDisplayInfoByTreeID = function() return WARLOCK_GROUPS end,
        GetTreeCurrencyInfo = function(_, treeID)
            if treeID == 1116 then
                return { { traitCurrencyID = 3820, quantity = 0, maxQuantity = 0 } }
            end
            return { { traitCurrencyID = 4225, quantity = 2, maxQuantity = 16 } }
        end,
        GetConfigIDByTreeID = function(treeID) return F._legacyConfigs[treeID] end,
        -- The config's own tree list (1.0.11): config 77 -- the
        -- fixture's one config -- pairs to tree 1116; any other
        -- config pairs to nothing.
        GetConfigInfo = function(configID)
            if configID == 77 then return { treeIDs = { 1116 } } end
            return nil
        end,
        GetLoadoutSerializationVersion = function() return 2 end,
        GenerateImportString = function() return F.gameString or "CIdBa0K/6fCANNED" end,
    }
    _G.C_SpecializationInfo = {
        GetCombatConfigIDForSpecGroup = function() return 77 end,
        GetActiveSpecGroup = function() return 1 end,
        GetSpecialization = function() return nil end,
    }
    _G.C_ClassTalents = {
        GetActiveConfigID = function() return 77 end,
        ConfigHasStagedChanges = function() return false end,
    }
    _G.C_Spell = {
        GetSpellTexture = function(spellID) return "tex" .. tostring(spellID) end,
        GetSpellName = function(spellID)
            local s = spells[spellID] return s and s.name or nil
        end,
        GetSpellInfo = function(spellID)
            local s = spells[spellID]
            if s then return s.name, nil, s.icon end
            return nil
        end,
        RequestLoadSpellData = function() end,
    }
    F.warlockByName = byName
    F.warlockDefs = defs
    F.warlockDefByNode = defByNode
    return byName
end

-- Legacy ---------------------------------------------------------------------
local LEGACY = {
    { treeID = 1187, name = "Professions", perks = {
        { "Bartering", 3 }, { "Bountiful Harvest", 5 },
        { "Dedicated Study", 3, "Bartering" }, { "Performance Bonus", 2, "Bountiful Harvest" },
        { "Professions Perk Five", 4 }, { "Professions Perk Six", 3 },
        { "Professions Perk Seven", 3 } } },
    { treeID = 1188, name = "Adventure", perks = {
        { "Well Rested", 5, nil, 3 }, { "Talented", 5, "Well Rested" },
        { "Field Guide", 3 }, { "Frequent Flier", 2, "Field Guide" },
        { "Adventure Perk Five", 3 }, { "Adventure Perk Six", 3 },
        { "Adventure Perk Seven", 2 } } },
    { treeID = 1189, name = "Resourcefulness", perks = {
        { "Gourmand", 3 }, { "The Quick and the Dead", 3 },
        { "Permanence", 2, "Gourmand" }, { "Reagent Economy", 2, "The Quick and the Dead" },
        { "High Alert", 3 }, { "Resourcefulness Perk Six", 5 },
        { "Resourcefulness Perk Seven", 5 } } },
}

function F.InstallLegacyClient()
    F._legacyNodes, F._legacyNodeInfo, F._legacyEntries, F._legacyDefs, F._legacyConds, F._legacyConfigs =
        {}, {}, {}, {}, {}, {}
    local byName = {}
    local nextID = 2000
    local spellSeq = 9000
    for ti, tree in ipairs(LEGACY) do
        F._legacyConfigs[tree.treeID] = 500 + ti
        F._legacyNodes[tree.treeID] = {}
        for pi, perk in ipairs(tree.perks) do
            local name, maxRank, prereq, committed = perk[1], perk[2], perk[3], perk[4] or 0
            nextID = nextID + 1
            local nodeID = nextID
            local entryID = nodeID * 10 + 1
            local defID = nodeID * 100 + 1
            spellSeq = spellSeq + 1
            F._legacyEntries[entryID] = { definitionID = defID, maxRanks = maxRank }
            F._legacyDefs[defID] = { spellID = spellSeq, name = name }
            local info = {
                ID = nodeID, posX = ((pi - 1) % 3) * 100, posY = math.ceil(pi / 3) * 100,
                type = 0, maxRanks = maxRank, totalMaxRanks = maxRank,
                entryIDs = { entryID }, groupIDs = { tree.treeID },
                visibleEdges = {}, conditionIDs = {},
                ranksPurchased = committed, activeRank = committed,
                currentRank = committed,
                activeEntryID = committed > 0 and entryID or nil,
                _prereqName = prereq, _treeID = tree.treeID,
            }
            if pi >= 3 and pi <= 5 then
                local condID = 8000 + nodeID
                F._legacyConds[condID] = { isGate = true, spentAmountRequired = 5, traitCurrencyID = 4225 }
                info.conditionIDs[1] = condID
            elseif pi >= 6 then
                local condID = 8000 + nodeID
                F._legacyConds[condID] = { isGate = true, spentAmountRequired = 10, traitCurrencyID = 4225 }
                info.conditionIDs[1] = condID
            end
            F._legacyNodeInfo[nodeID] = info
            F._legacyNodes[tree.treeID][#F._legacyNodes[tree.treeID] + 1] = nodeID
            byName[name] = nodeID
        end
    end
    for _, info in pairs(F._legacyNodeInfo) do
        if info._prereqName then
            for nname, nid in pairs(byName) do
                if nname == info._prereqName then
                    local parent = F._legacyNodeInfo[nid]
                    parent.visibleEdges[#parent.visibleEdges + 1] =
                        { targetNode = info.ID, type = 3, visualStyle = 0 }
                end
            end
            info._prereqName = nil
        end
    end
    F.legacyByName = byName
    -- Professions (classic skill-line pair)
    local lines = {
        { "Professions", true },
        { "Tailoring", false, 119, 150 },
        { "Enchanting", false, 150, 225 },
    }
    _G.GetNumSkillLines = function() return #lines end
    _G.GetSkillLineInfo = function(i)
        local l = lines[i]
        if not l then return nil end
        return l[1], l[2], false, l[3] or 0, 0, 0, l[4] or 0
    end
    _G.Constants = { LegacyConsts = {
        LEGACY_TREE_PROFESSIONS_ID = 1187, LEGACY_TREE_ADVENTURE_ID = 1188,
        LEGACY_TREE_PROGRESSION_ID = 1189, LEGACY_POINTS_TRAIT_CURRENCY_ID = 4225,
    } }
    return byName
end

-- Capture-shaped Legacy client (1.0.12) — the REAL node positions
-- from the 2026-12-12 node-values capture (PROBE-ANALYSIS §3):
-- each Legacy tree is a sparse 4x4 grid (posX 2400/3300/4200/5100,
-- posY 850/1750/2650/3550), 9 nodes per tree, max-rank
-- distribution [1,1,1,2,2,3,5,5,5] per tree. The 7-perk fixture
-- above (3 cols x 3 rows) never exercised the width the real
-- trees need — 12 columns across the three trees — which is what
-- spilled the third tree over the panel seam onto its neighbour
-- live. Node IDs and cells are the capture's own; node 110298
-- carries its captured maxRank 5 (the rank-stack node), and
-- 110301 carries rank 3 committed (Thaxtin's Adventure points,
-- read live 2026-12-20).
local LEGACY_CAPTURE = {
    { treeID = 1187, cells = {
        { 110289, 3300, 850 }, { 110290, 2400, 1750 }, { 110286, 3300, 1750 },
        { 110284, 4200, 1750 }, { 110291, 2400, 2650 }, { 110292, 3300, 2650 },
        { 113508, 4200, 2650 }, { 113506, 5100, 2650 }, { 110293, 3300, 3550 } } },
    { treeID = 1188, cells = {
        { 110305, 3300, 850 }, { 110301, 2400, 1750, 3 }, { 110298, 3300, 1750 },
        { 113511, 4200, 1750 }, { 113510, 5100, 1750 }, { 110296, 2400, 2650 },
        { 110304, 3300, 2650 }, { 110300, 4200, 2650 }, { 110303, 3300, 3550 } } },
    { treeID = 1189, cells = {
        { 110319, 3300, 850 }, { 110313, 2400, 1750 }, { 110316, 3300, 1750 },
        { 113513, 4200, 1750 }, { 113512, 5100, 1750 }, { 110315, 2400, 2650 },
        { 110309, 4200, 2650 }, { 110318, 2400, 3550 }, { 110314, 3300, 3550 } } },
}
local LEGACY_CAPTURE_RANKS = { 1, 1, 1, 2, 2, 3, 5, 5, 5 }

function F.InstallLegacyCaptureClient()
    -- Builds on InstallLegacyClient's plumbing (Constants, skill
    -- lines, per-tree config IDs — the installed C_Traits closures
    -- read the F._legacy* tables at call time); only the node set
    -- is replaced, with the capture's own.
    F.InstallLegacyClient()
    F._legacyNodes, F._legacyNodeInfo, F._legacyEntries, F._legacyDefs =
        {}, {}, {}, {}
    local spellSeq = 20000
    for _, tree in ipairs(LEGACY_CAPTURE) do
        F._legacyNodes[tree.treeID] = {}
        local byCell = {}
        for i, cell in ipairs(tree.cells) do
            local nodeID, px, py = cell[1], cell[2], cell[3]
            local committed = cell[4] or 0
            local maxRank = LEGACY_CAPTURE_RANKS[i]
            if nodeID == 110298 then maxRank = 5 end
            local entryID = nodeID * 10 + 1
            local defID = nodeID * 100 + 1
            spellSeq = spellSeq + 1
            F._legacyEntries[entryID] = { definitionID = defID, maxRanks = maxRank }
            F._legacyDefs[defID] = { spellID = spellSeq, name = "Capture Perk " .. nodeID }
            F._legacyNodeInfo[nodeID] = {
                ID = nodeID, posX = px, posY = py,
                type = 0, maxRanks = maxRank, totalMaxRanks = maxRank,
                entryIDs = { entryID }, groupIDs = { tree.treeID },
                visibleEdges = {}, conditionIDs = {},
                ranksPurchased = committed, activeRank = committed,
                currentRank = committed,
                activeEntryID = committed > 0 and entryID or nil,
            }
            byCell[px .. ":" .. py] = nodeID
            F._legacyNodes[tree.treeID][#F._legacyNodes[tree.treeID] + 1] = nodeID
        end
        -- Cosmetic connectors: each node links down to the node
        -- in the cell below it, where one exists (the capture's
        -- edges are all type 2).
        for _, cell in ipairs(tree.cells) do
            local below = byCell[cell[2] .. ":" .. (cell[3] + 900)]
            if below then
                local info = F._legacyNodeInfo[cell[1]]
                info.visibleEdges[#info.visibleEdges + 1] =
                    { targetNode = below, type = 2, visualStyle = 1 }
            end
        end
    end
    return F._legacyNodes
end

-- Uneven-spaced client (1.0.18) — a tree whose nodes carry the
-- game's REAL kind of spacing: uneven gaps and a per-tree
-- vertical offset. The even fixtures above (posX = index x 100)
-- are exactly the data shape that hid 1.0.17's tree-shape fault:
-- the index mapping had nothing uneven to lose. Alpha's top row
-- spaces its nodes 300 then 700 apart (ratio 3:7); its middle
-- column steps 200 then 700 down (ratio 2:7); Beta's whole tree
-- starts lower in the game (posY 500) than Alpha's (posY 0), so
-- a placement that honours the data renders Beta's first tile
-- lower than Alpha's. A2 -> A4 is a spent path (both ranked).
local UNEVEN = {
    { group = "Alpha", name = "Uneven A1", x = 0, y = 0 },
    { group = "Alpha", name = "Uneven A2", x = 300, y = 0, rank = 1 },
    { group = "Alpha", name = "Uneven A3", x = 1000, y = 0 },
    { group = "Alpha", name = "Uneven A4", x = 300, y = 200, rank = 1, prereq = "Uneven A2" },
    { group = "Alpha", name = "Uneven A5", x = 300, y = 900, prereq = "Uneven A4" },
    { group = "Beta", name = "Uneven B1", x = 0, y = 500 },
    { group = "Beta", name = "Uneven B2", x = 100, y = 800, prereq = "Uneven B1" },
}

function F.InstallUnevenClient()
    local nodes, entries, defs, spells = {}, {}, {}, {}
    local nodeIDs, groups = {}, {}
    local byName = {}
    local groupIDs = { Alpha = 21, Beta = 22 }
    groups[1] = { groupID = 21, displayName = "Alpha", orderIndex = 0 }
    groups[2] = { groupID = 22, displayName = "Beta", orderIndex = 1 }
    local nextID, spellSeq = 4000, 30000
    for _, spec in ipairs(UNEVEN) do
        nextID = nextID + 1
        spellSeq = spellSeq + 1
        local nodeID = nextID
        local entryID = nodeID * 10 + 1
        local defID = nodeID * 100 + 1
        local committed = spec.rank or 0
        entries[entryID] = { definitionID = defID, maxRanks = 3 }
        defs[defID] = { spellID = spellSeq, name = spec.name }
        spells[spellSeq] = { name = spec.name, icon = "tex" .. spellSeq }
        nodes[nodeID] = {
            ID = nodeID, posX = spec.x, posY = spec.y,
            type = 0, maxRanks = 3, totalMaxRanks = 3,
            entryIDs = { entryID }, groupIDs = { groupIDs[spec.group] },
            visibleEdges = {}, conditionIDs = {},
            ranksPurchased = committed, activeRank = committed,
            currentRank = committed,
            activeEntryID = committed > 0 and entryID or nil,
            _prereqName = spec.prereq,
        }
        byName[spec.name] = nodeID
        nodeIDs[#nodeIDs + 1] = nodeID
    end
    for _, info in pairs(nodes) do
        if info._prereqName then
            local parent = nodes[byName[info._prereqName]]
            parent.visibleEdges[#parent.visibleEdges + 1] =
                { targetNode = info.ID, type = 3, visualStyle = 0 }
            info._prereqName = nil
        end
    end

    Harness.client = {
        className = "Warlock", classFile = "WARLOCK", classID = 9, level = 34,
    }
    _G.C_Traits = {
        GetTreeIDsByClassID = function() return { 1116 } end,
        GetTreeNodes = function(treeID)
            if treeID == 1116 then return nodeIDs end
            return F._legacyNodes[treeID] or {}
        end,
        GetNodeInfo = function(_, nodeID) return nodes[nodeID] or F._legacyNodeInfo[nodeID] end,
        GetEntryInfo = function(_, entryID) return entries[entryID] or F._legacyEntries[entryID] end,
        GetDefinitionInfo = function(defID) return defs[defID] or F._legacyDefs[defID] end,
        GetConditionInfo = function() return nil end,
        GetGroupDisplayInfoByTreeID = function() return groups end,
        GetTreeCurrencyInfo = function(_, treeID)
            if treeID == 1116 then
                return { { traitCurrencyID = 1001, quantity = 0, maxQuantity = 0 } }
            end
            return { { traitCurrencyID = 4225, quantity = 2, maxQuantity = 16 } }
        end,
        GetConfigIDByTreeID = function(treeID) return F._legacyConfigs[treeID] end,
        GetConfigInfo = function(configID)
            if configID == 77 then return { treeIDs = { 1116 } } end
            return nil
        end,
        GetLoadoutSerializationVersion = function() return 2 end,
        GenerateImportString = function() return F.gameString or "CIdBa0K/6fCANNED" end,
    }
    _G.C_SpecializationInfo = {
        GetCombatConfigIDForSpecGroup = function() return 77 end,
        GetActiveSpecGroup = function() return 1 end,
        GetSpecialization = function() return nil end,
    }
    _G.C_ClassTalents = {
        GetActiveConfigID = function() return 77 end,
        ConfigHasStagedChanges = function() return false end,
    }
    _G.C_Spell = {
        GetSpellTexture = function(spellID) return "tex" .. tostring(spellID) end,
        GetSpellName = function(spellID)
            local s = spells[spellID] return s and s.name or nil
        end,
        GetSpellInfo = function(spellID)
            local s = spells[spellID]
            if s then return s.name, nil, s.icon end
            return nil
        end,
        RequestLoadSpellData = function() end,
    }
    F.unevenByName = byName
    return byName
end

-- A tiny hand-built catalog (ITCH catalog shape) for Model edge cases:
-- choice node, sufficient edges, a gate, a required edge.
function F.SyntheticCatalog()
    local function node(id, name, maxRank, entries, x, y)
        local n = {
            ID = id, posX = x, posY = y, maxRanks = maxRank, groupIndex = 1,
            groupIDs = { 1 }, entries = {}, entryByID = {}, edges = {}, gates = {},
            committedRank = 0, committedEntry = nil,
        }
        for i, e in ipairs(entries) do
            local en = { entryID = e[1], name = e[2], maxRanks = e[3] or maxRank, spellID = 1, icon = "tex" }
            n.entries[i] = en
            n.entryByID[e[1]] = en
        end
        return n
    end
    local nodes = {
        [1] = node(1, "Alpha", 3, { { 101, "Alpha" } }, 0, 0),
        [2] = node(2, "Beta", 2, { { 201, "Beta" } }, 100, 0),
        [3] = node(3, "Choice", 1, { { 301, "Choice Fire" }, { 302, "Choice Frost" } }, 200, 0),
        [4] = node(4, "Delta", 1, { { 401, "Delta" } }, 100, 100),
        [5] = node(5, "Echo", 1, { { 501, "Echo" } }, 200, 100),
    }
    nodes[2].gates = { { required = 2, currencyID = 1 } }
    nodes[2].edges = { { target = 4, type = 3 } }
    nodes[1].edges = { { target = 5, type = 2 } }
    nodes[3].edges = { { target = 5, type = 2 } }
    local catalog = {
        kind = "talents", classFile = "TEST", classID = 99, className = "Test",
        groups = { { groupID = 1, name = "Test Tree", orderIndex = 0 } },
        nodes = nodes, nodeOrder = { 1, 2, 3, 4, 5 },
        parents = {
            [4] = { { from = 2, type = 3 } },
            [5] = { { from = 1, type = 2 }, { from = 3, type = 2 } },
        },
        unspent = 0, currencyID = 1,
    }
    return catalog
end

-- Secret-value client (1.0.2) ---------------------------------------------
-- A 21-node single-tree client in which specific API values are marked
-- secret through the harness: node 3001's talent NAME (a unique
-- string), node 3002's committed rank (3 — a value no other field in
-- this fixture carries), and the tree currency QUANTITY (987654).
-- Node 3003 carries a plain committed rank of 1 as the control.
-- Everything else is plain, so the Adapter's guarded reads can be
-- checked field by field: secret values must be treated as not read,
-- plain values must read exactly as before.
function F.InstallSecretClient()
    local nodes, entries, defs = {}, {}, {}
    local nodeIDs = {}
    for i = 1, 21 do
        local nodeID = 3000 + i
        local entryID = nodeID * 10 + 1
        local defID = nodeID * 100 + 1
        local committed = 0
        if i == 2 then committed = 3 end
        if i == 3 then committed = 1 end
        entries[entryID] = { definitionID = defID, maxRanks = 5 }
        defs[defID] = { spellID = 7000 + i, name = "Secret Fixture Talent " .. i }
        nodes[nodeID] = {
            ID = nodeID, posX = i * 100, posY = 100, type = 0,
            maxRanks = 5, totalMaxRanks = 5,
            entryIDs = { entryID }, groupIDs = { 11 },
            visibleEdges = {}, conditionIDs = {},
            ranksPurchased = committed, activeRank = committed,
            currentRank = committed,
            activeEntryID = committed > 0 and entryID or nil,
        }
        nodeIDs[#nodeIDs + 1] = nodeID
    end
    defs[300101] = { spellID = 7001, name = Harness.MakeSecret("Sealed Name Talent") }
    Harness.MakeSecret(3)
    Harness.MakeSecret(987654)

    Harness.client = {
        className = "Warlock", classFile = "WARLOCK", classID = 9, level = 34,
    }
    _G.C_Traits = {
        GetTreeIDsByClassID = function() return { 1116 } end,
        GetTreeNodes = function() return nodeIDs end,
        GetNodeInfo = function(_, nodeID) return nodes[nodeID] end,
        GetEntryInfo = function(_, entryID) return entries[entryID] end,
        GetDefinitionInfo = function(defID) return defs[defID] end,
        GetConditionInfo = function() return nil end,
        GetGroupDisplayInfoByTreeID = function()
            return { { groupID = 11, displayName = "Only Tree", orderIndex = 0 } }
        end,
        GetTreeCurrencyInfo = function()
            return { { traitCurrencyID = 1001, quantity = 987654, maxQuantity = 0 } }
        end,
        GetConfigIDByTreeID = function() return nil end,
        GetConfigInfo = function(configID)
            if configID == 77 then return { treeIDs = { 1116 } } end
            return nil
        end,
        GetLoadoutSerializationVersion = function() return 2 end,
        GenerateImportString = function() return "CIdBa0K/6fCANNED" end,
    }
    _G.C_SpecializationInfo = {
        GetCombatConfigIDForSpecGroup = function() return 77 end,
        GetActiveSpecGroup = function() return 1 end,
        GetSpecialization = function() return nil end,
    }
    _G.C_ClassTalents = {
        GetActiveConfigID = function() return 77 end,
        ConfigHasStagedChanges = function() return false end,
    }
    _G.C_Spell = { GetSpellTexture = function(spellID) return "tex" .. tostring(spellID) end }
    F.secretNodes = { sealedName = 3001, secretRank = 3002, plainRank = 3003 }
end

-- Mismatch client (1.0.11) — TONIGHT'S WORLD, the 2026-12-20 live
-- failure shape. The Warlock tree (1116) and its nodes are exactly
-- the happy fixture's, but the config landscape is wrong the way
-- the study's ranked #1 divergence describes: there is NO active
-- config; spec group 1's combat config (88) pairs to an unrelated
-- tree (9999, no nodes) and node reads under config 88 return
-- nothing at all; the ACTIVE group is 2, whose combat config (77)
-- pairs to the real tree. The 1.0.10 construction — group-1 combat
-- config + biggest class tree, never paired — reads every node
-- under config 88, gets nothing 52 times, and dies on its size
-- gate, silently. The restarted read asks for the active group,
-- takes config 77, and takes the tree from the config itself.
function F.InstallMismatchClient()
    F.InstallWarlockClient()
    F.InstallLegacyClient()
    local origNodeInfo = _G.C_Traits.GetNodeInfo
    _G.C_Traits.GetNodeInfo = function(configID, nodeID)
        if configID == 88 then return nil end
        return origNodeInfo(configID, nodeID)
    end
    _G.C_Traits.GetConfigInfo = function(configID)
        if configID == 77 then return { treeIDs = { 1116 } } end
        if configID == 88 then return { treeIDs = { 9999 } } end
        return nil
    end
    _G.C_SpecializationInfo = {
        GetActiveSpecGroup = function() return 2 end,
        GetCombatConfigIDForSpecGroup = function(group)
            if group == 2 then return 77 end
            return 88
        end,
        GetSpecialization = function() return nil end,
    }
    _G.C_ClassTalents = {
        GetActiveConfigID = function() return nil end,
        ConfigHasStagedChanges = function() return false end,
    }
end

-- Nil client (1.0.11) — the plain-nil world: every trait call
-- returns nothing. The restarted read must fail with a NAMED,
-- PAINTED reason (a string for the panel, a note for the log),
-- never a silent blank.
function F.InstallNilClient()
    Harness.client = {
        className = "Warlock", classFile = "WARLOCK", classID = 9, level = 34,
    }
    local nilf = function() return nil end
    _G.C_Traits = {
        GetConfigInfo = nilf, GetTreeIDsByClassID = nilf,
        GetConfigIDByTreeID = nilf, GetTreeNodes = nilf,
        GetNodeInfo = nilf, GetEntryInfo = nilf,
        GetDefinitionInfo = nilf, GetConditionInfo = nilf,
        GetGroupDisplayInfoByTreeID = nilf, GetTreeCurrencyInfo = nilf,
        GetLoadoutSerializationVersion = function() return 2 end,
        GenerateImportString = nilf,
    }
    _G.C_SpecializationInfo = {
        GetActiveSpecGroup = nilf, GetCombatConfigIDForSpecGroup = nilf,
        GetSpecialization = nilf,
    }
    _G.C_ClassTalents = {
        GetActiveConfigID = nilf, ConfigHasStagedChanges = nilf,
    }
    _G.C_Spell = { GetSpellTexture = nilf }
end

return F

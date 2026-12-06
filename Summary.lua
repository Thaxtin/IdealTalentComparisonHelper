-- Ideal Talent Comparison Helper (ITCH) — Summary.lua
-- The effect summary engine: turns a build (Model.lua) + the live catalog
-- (Adapter.lua) + the effect DB into plain-English lines, and diffs two
-- builds into a gain/loss list. Pure logic — no game API, no UI.
--
-- HONESTY RULES (Jason, 2026-12-01 — these are the product):
--   1. One line per effect, with the real number at the chosen rank.
--   2. NEVER merge unlike effects. Same-stat + exact-same-scope is the
--      only legal merge, and the verified Warlock audit found none.
--   3. A talent with no verified DB row is NEVER silently zero and never
--      omitted: it renders as "not yet catalogued" (Talented's rule).
--   4. The diff compares EFFECTS, not points: "you gain X, you lose Y",
--      including choice-node swaps at equal rank (gap 3.5).

ITCH.Summary = {}
local Sum = ITCH.Summary

-- Render one effect row at a rank. values[rank] may be:
--   * a number — substituted into the text's %d (scope fills %s);
--   * a non-empty string — the pre-rendered line for that rank, used
--     for effects with two numbers per rank or conditional scaling
--     ("up to 36% — 4% per active effect"), which are first-class text
--     and never flattened;
--   * an empty string — a text-only row: the text itself is the line;
--   * nil — this rank is NOT verified for this effect: no line. The
--     caller turns "row exists but nothing verified at this rank" into
--     the not-yet-catalogued line, never a guessed number.
local function renderEffect(effect, rank)
    local v = effect.values and effect.values[rank]
    if v == nil then return nil end
    if type(v) == "string" and v ~= "" then return v end
    -- Format arguments follow the placeholders the text actually has:
    -- %s (scope) precedes %d (value) in the documented row format; a
    -- %d-only text gets the value alone. (The foundation version always
    -- passed scope first, which fed a string to %d on %d-only texts.)
    -- A number value with a %s placeholder and NO scope fills the %s
    -- itself — decimal values such as cast-time seconds ("by %s sec",
    -- values 0.4/0.8/...) cannot go through %d.
    local hasD = effect.text:find("%%d") ~= nil
    local hasS = effect.text:find("%%s") ~= nil
    if type(v) == "number" then
        if hasD then
            if hasS and effect.scope ~= nil then
                return effect.text:format(effect.scope, v)
            end
            return effect.text:format(v)
        end
        if hasS then return effect.text:format(v) end
        return effect.text
    end
    if hasS and effect.scope ~= nil then
        return effect.text:format(effect.scope, v)
    end
    return effect.text
end

-- Lines for one build:
--   { { nodeID=, effectIndex=, entry=, rank=, talent=name, text=line,
--       catalogued=bool }, ... }
-- effectIndex is the line's index into the DB row's effects table (0
-- for the not-yet-catalogued line) — the diff keys on (nodeID,
-- effectIndex), so a pure rank change on one effect is recognised as
-- a CHANGE to that effect, never as an unrelated loss + gain.
-- Sorted by tree, then by talent name, so two panes line up visually.
function Sum.BuildLines(build, catalog, db)
    local lines = {}
    if not catalog then return lines end
    for _, tree in ipairs(catalog.trees or {}) do
        for nodeID, node in pairs(tree.nodes or {}) do
            local r = build.ranks[nodeID]
            if r and (r.rank or 0) > 0 then
                -- The talent's display name comes from the build's
                -- CHOSEN entry (choice nodes: the two entries are
                -- different spells with different effects), falling
                -- back to the node's own name.
                local entry = r.entry and node.entries
                    and node.entries[r.entry] or nil
                local talentName = (entry and entry.name) or node.name
                -- Lookup: nodeID key first; until a live capture
                -- supplies nodeIDs/spellIDs for the seeded rows, rows
                -- also live under db.byName[talent name].
                local row = db and db[nodeID]
                if not row and db and db.byName and talentName then
                    row = db.byName[talentName]
                end
                -- Integrity join: a row carrying a spellID is only
                -- trusted when it matches the LIVE node's spell (TF's
                -- rule). A row without one is trusted only via the
                -- exact name/nodeID key it was found under.
                local liveSpellID = (entry and entry.spellID)
                    or node.spellID
                local trusted = row and (row.spellID == nil
                    or row.spellID == liveSpellID)
                local emitted = false
                if trusted and row.effects then
                    for effectIndex, effect in ipairs(row.effects) do
                        local text = renderEffect(effect, r.rank)
                        if text then
                            emitted = true
                            lines[#lines + 1] = {
                                nodeID = nodeID,
                                effectIndex = effectIndex,
                                entry = r.entry, rank = r.rank,
                                talent = talentName,
                                text = text, catalogued = true,
                            }
                        end
                    end
                end
                if not emitted then
                    -- No row, an untrusted row, or a row with nothing
                    -- verified at the taken rank: same honest line.
                    lines[#lines + 1] = {
                        nodeID = nodeID, effectIndex = 0,
                        entry = r.entry, rank = r.rank,
                        talent = talentName,
                        text = (talentName or "Unknown talent")
                            .. " — effect not yet catalogued.",
                        catalogued = false,
                    }
                end
            end
        end
    end
    table.sort(lines, function(a, b)
        if a.talent == b.talent then
            if (a.effectIndex or 0) ~= (b.effectIndex or 0) then
                return (a.effectIndex or 0) < (b.effectIndex or 0)
            end
            return a.text < b.text
        end
        return (a.talent or "") < (b.talent or "")
    end)
    return lines
end

-- Gain/loss between build A (left) and build B (right), as EFFECT lines:
--   { gains   = { text, ... },          -- effects B has that A lacks
--     losses  = { text, ... },          -- effects A has that B lacks
--     changed = { { talent=, from=, to= }, ... } }
-- Lines are compared by (nodeID, effectIndex) — NOT by text (the
-- foundation's digit-masked text key made a pure rank change vanish:
-- both sides produced the same key). Outcomes per key:
--   * only in B                     -> gain (B's line)
--   * only in A                     -> loss (A's line)
--   * in both, different TALENT     -> loss + gain (a choice-node entry
--     swap at equal rank: the old entry's effect is lost, the new
--     entry's is gained — never "no change", gap 3.5)
--   * in both, same talent, different text -> changed, carrying BOTH
--     rendered lines so the numbers read old -> new (a rank change)
--   * in both, identical            -> nothing
-- An uncatalogued line is identical at every rank, so ranking up an
-- uncatalogued talent honestly produces no diff line — there is no
-- verified effect to state a change in.
function Sum.DiffLines(a, b, catalog, db)
    local function keyed(build)
        local map = {}
        for _, line in ipairs(Sum.BuildLines(build, catalog, db)) do
            map[tostring(line.nodeID) .. "|" .. tostring(line.effectIndex or 0)] = line
        end
        return map
    end
    local ka, kb = keyed(a), keyed(b)
    local gains, losses, changed = {}, {}, {}
    for key, lb in pairs(kb) do
        local la = ka[key]
        if not la then
            gains[#gains + 1] = lb
        elseif la.talent ~= lb.talent then
            losses[#losses + 1] = la
            gains[#gains + 1] = lb
        elseif la.text ~= lb.text then
            changed[#changed + 1] = {
                talent = lb.talent, from = la.text, to = lb.text,
            }
        end
    end
    for key, la in pairs(ka) do
        if not kb[key] then losses[#losses + 1] = la end
    end
    local function byTalentThenText(x, y)
        local xt, yt = x.talent or "", y.talent or ""
        if xt ~= yt then return xt < yt end
        return (x.text or x.from or "") < (y.text or y.from or "")
    end
    table.sort(gains, byTalentThenText)
    table.sort(losses, byTalentThenText)
    table.sort(changed, byTalentThenText)
    local out = { gains = {}, losses = {}, changed = changed }
    for i, line in ipairs(gains) do out.gains[i] = line.text end
    for i, line in ipairs(losses) do out.losses[i] = line.text end
    return out
end

-- Search support: does a summary line or talent name match a query?
-- Matches talent names AND effect words (Jason's example: "resistances")
-- — the UI highlights both the tree node and these lines.
function Sum.LineMatches(line, query)
    if not query or query == "" then return false end
    local q = query:lower()
    return (line.talent and line.talent:lower():find(q, 1, true) ~= nil)
        or (line.text and line.text:lower():find(q, 1, true) ~= nil)
end

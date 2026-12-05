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
    local hasD = effect.text:find("%%d") ~= nil
    local hasS = effect.scope ~= nil and effect.text:find("%%s") ~= nil
    if type(v) == "number" and hasD then
        if hasS then return effect.text:format(effect.scope, v) end
        return effect.text:format(v)
    end
    if hasS then return effect.text:format(effect.scope, v) end
    return effect.text
end

-- Lines for one build:
--   { { nodeID=, talent=name, text=line, catalogued=bool }, ... }
-- Sorted by tree, then by talent name, so two panes line up visually.
function Sum.BuildLines(build, catalog, db)
    local lines = {}
    if not catalog then return lines end
    for _, tree in ipairs(catalog.trees or {}) do
        for nodeID, node in pairs(tree.nodes or {}) do
            local r = build.ranks[nodeID]
            if r and (r.rank or 0) > 0 then
                -- Lookup: nodeID key first; until a live capture
                -- supplies nodeIDs/spellIDs for the seeded rows, rows
                -- also live under db.byName[talent name] (the live
                -- node's name is its spell's name).
                local row = db and db[nodeID]
                if not row and db and db.byName and node.name then
                    row = db.byName[node.name]
                end
                -- Integrity join: a row carrying a spellID is only
                -- trusted when it matches the LIVE node's spell (TF's
                -- rule). A row without one is trusted only via the
                -- exact name/nodeID key it was found under.
                local trusted = row and (row.spellID == nil
                    or row.spellID == node.spellID)
                local emitted = false
                if trusted and row.effects then
                    for _, effect in ipairs(row.effects) do
                        local text = renderEffect(effect, r.rank)
                        if text then
                            emitted = true
                            lines[#lines + 1] = {
                                nodeID = nodeID, talent = node.name,
                                text = text, catalogued = true,
                            }
                        end
                    end
                end
                if not emitted then
                    -- No row, an untrusted row, or a row with nothing
                    -- verified at the taken rank: same honest line.
                    lines[#lines + 1] = {
                        nodeID = nodeID, talent = node.name,
                        text = (node.name or "Unknown talent")
                            .. " — effect not yet catalogued.",
                        catalogued = false,
                    }
                end
            end
        end
    end
    table.sort(lines, function(a, b)
        if a.talent == b.talent then return a.text < b.text end
        return (a.talent or "") < (b.talent or "")
    end)
    return lines
end

-- Gain/loss between build A (left) and build B (right), as EFFECT lines:
--   { gains = {line,...}, losses = {line,...}, changed = {line,...} }
-- A line is compared by (nodeID, effect index): rank changes produce a
-- "changed" line carrying both numbers; entry swaps at equal rank are a
-- loss + a gain, never "no change".
function Sum.DiffLines(a, b, catalog, db)
    local function keyed(build)
        local map = {}
        for _, line in ipairs(Sum.BuildLines(build, catalog, db)) do
            map[line.nodeID .. "|" .. line.text:gsub("%d+", "#")] = line
        end
        return map
    end
    -- Foundation implementation: exact-text comparison. The build pass
    -- refines this to per-effect numeric comparison (rank up/down lines
    -- with both values) once the Warlock DB rows exist to test against.
    local ka, kb = keyed(a), keyed(b)
    local out = { gains = {}, losses = {}, changed = {} }
    for k, line in pairs(kb) do
        if not ka[k] then out.gains[#out.gains + 1] = line.text end
    end
    for k, line in pairs(ka) do
        if not kb[k] then out.losses[#out.losses + 1] = line.text end
    end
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

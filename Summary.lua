-- Ideal Talent Comparison Helper — Summary.lua
-- Turns a build into plain-English effect lines, and diffs two builds'
-- lines into gain / loss / changed. Pure logic over Model + EffectDB.
--
-- Honesty rules (settled design, Jason 2026-12-01):
--   * one line per effect, real numbers scaled by rank;
--   * never merge unlike effects into one line;
--   * a talent or rank with no verified data renders an explicit
--     "not yet catalogued" line — never a silent zero, never a guess.

local _, ITCH = ...
local Model = ITCH.Model
local DB = ITCH.EffectDB

-- Diagnostic notes (Log.lua, test builds) via the usual nil-guarded
-- local: with Log.lua removed (shipping shape) a note does nothing.
local function Note(kind, detail)
    local L = ITCH.Log
    if L then L.Note(kind, detail) end
end

local Summary = {}
ITCH.Summary = Summary

local function RenderEffect(effect, rank)
    if effect.perRankText then
        return effect.perRankText[rank]
    end
    if effect.values then
        local vals = effect.values[rank]
        if not vals then return nil end
        local ok, text = pcall(string.format, effect.text, unpack(vals))
        if ok then return text end
        -- The effect's own numbers would not format — a data fault in
        -- the catalogue, noted (test builds) instead of failing silent.
        Note("error", "an effect line's numbers would not format — line left unrendered")
        return nil
    end
    return effect.text
end
Summary.RenderEffect = RenderEffect

local function SortedHeldNodes(catalog, build)
    local held = {}
    for nodeID, pick in pairs(build.nodes) do
        if (pick.rank or 0) > 0 and catalog.nodes[nodeID] then
            held[#held + 1] = nodeID
        end
    end
    table.sort(held, function(a, b)
        local na, nb = catalog.nodes[a], catalog.nodes[b]
        if na.groupIndex ~= nb.groupIndex then return na.groupIndex < nb.groupIndex end
        if na.posY ~= nb.posY then return na.posY < nb.posY end
        if na.posX ~= nb.posX then return na.posX < nb.posX end
        return a < b
    end)
    return held
end

-- BuildLines(catalog, build) -> array of
--   { key=, nodeID=, name=, text=, kind="effect"|"uncatalogued"|"partial" }
-- key is (nodeID, effectIndex) so the diff can track a single effect
-- across two builds — a pure rank change lands in "changed" with both
-- numbers, never vanishes.
function Summary.BuildLines(catalog, build)
    local lines = {}
    for _, nodeID in ipairs(SortedHeldNodes(catalog, build)) do
        local pick = build.nodes[nodeID]
        local node = catalog.nodes[nodeID]
        local entry = node.entryByID[pick.entry]
        local name = entry and entry.name or Model.NodeName(catalog, nodeID)
        local row = DB.Lookup(catalog.kind, catalog.classFile, name)
        -- The diff key carries the ENTRY as well as the effect index:
        -- a rank change on the same entry is "changed"; a choice swap
        -- is a loss of the old entry's lines plus a gain of the new.
        local keyBase = nodeID .. ":" .. tostring(pick.entry) .. ":"
        if not row or not DB.RankCovered(row, pick.rank) then
            lines[#lines + 1] = {
                key = keyBase .. "0", nodeID = nodeID, name = name,
                text = name .. " — effect not yet catalogued.",
                kind = "uncatalogued",
            }
        else
            for ei, effect in ipairs(row.effects) do
                local text = RenderEffect(effect, pick.rank)
                if text then
                    lines[#lines + 1] = {
                        key = keyBase .. ei, nodeID = nodeID,
                        name = name, text = text, kind = "effect",
                    }
                end
            end
            if DB.IsPartial(row, pick.rank) then
                lines[#lines + 1] = {
                    key = keyBase .. "partial", nodeID = nodeID, name = name,
                    text = name .. " — one further effect is not yet catalogued at this rank.",
                    kind = "partial",
                }
            end
        end
    end
    return lines
end

-- Plain text block for display (one string per line record).
function Summary.BuildText(catalog, build)
    local out = {}
    for _, line in ipairs(Summary.BuildLines(catalog, build)) do
        out[#out + 1] = line.text
    end
    if #out == 0 then
        out[1] = "No points placed — nothing to summarise."
    end
    return out
end

-- DiffLines(linesA, linesB): what B has that A doesn't (gain), what A
-- has that B doesn't (lose), and same-effect lines whose text changed
-- (changed, carrying both renderings).
function Summary.DiffLines(linesA, linesB)
    local byKeyA, byKeyB = {}, {}
    for _, l in ipairs(linesA) do byKeyA[l.key] = l end
    for _, l in ipairs(linesB) do byKeyB[l.key] = l end
    local gain, lose, changed = {}, {}, {}
    for _, l in ipairs(linesB) do
        local a = byKeyA[l.key]
        if not a then
            gain[#gain + 1] = l
        elseif a.text ~= l.text then
            changed[#changed + 1] = { name = l.name, old = a.text, new = l.text, nodeID = l.nodeID }
        end
    end
    for _, l in ipairs(linesA) do
        if not byKeyB[l.key] then lose[#lose + 1] = l end
    end
    return { gain = gain, lose = lose, changed = changed }
end

-- The compare block between two panels, as display lines.
function Summary.CompareText(catalog, buildA, buildB, labelA, labelB)
    local diff = Summary.DiffLines(
        Summary.BuildLines(catalog, buildA), Summary.BuildLines(catalog, buildB))
    local out = {}
    if #diff.gain == 0 and #diff.lose == 0 and #diff.changed == 0 then
        out[1] = "No differences — the two builds do exactly the same things."
        return out
    end
    if #diff.gain > 0 then
        out[#out + 1] = "Gained in " .. (labelB or "the second build") .. ":"
        for _, l in ipairs(diff.gain) do out[#out + 1] = "  + " .. l.text end
    end
    if #diff.lose > 0 then
        out[#out + 1] = "Lost from " .. (labelA or "the first build") .. ":"
        for _, l in ipairs(diff.lose) do out[#out + 1] = "  - " .. l.text end
    end
    if #diff.changed > 0 then
        out[#out + 1] = "Changed:"
        for _, c in ipairs(diff.changed) do
            out[#out + 1] = "  ~ " .. c.old .. "  ->  " .. c.new
        end
    end
    return out
end

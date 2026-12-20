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

-- The icons a line carries: the picked entry's icon, as a list.
-- A line today has exactly one source talent, so the list holds
-- one icon (or none, when the entry's icon could not be read);
-- the list shape is the contract — a line with several source
-- talents carries each of theirs, in order (see DisplayText).
local function LineIcons(entry)
    if entry and entry.icon ~= nil then return { entry.icon } end
    return {}
end

-- BuildLines(catalog, build) -> array of
--   { key=, nodeID=, name=, text=, icons={...},
--     kind="effect"|"uncatalogued"|"partial" }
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
        local icons = LineIcons(entry)
        local row = DB.Lookup(catalog.kind, catalog.classFile, name)
        -- The diff key carries the ENTRY as well as the effect index:
        -- a rank change on the same entry is "changed"; a choice swap
        -- is a loss of the old entry's lines plus a gain of the new.
        local keyBase = nodeID .. ":" .. tostring(pick.entry) .. ":"
        if not row or not DB.RankCovered(row, pick.rank) then
            lines[#lines + 1] = {
                key = keyBase .. "0", nodeID = nodeID, name = name,
                text = name .. " — effect not yet catalogued.",
                icons = icons, kind = "uncatalogued",
            }
        else
            for ei, effect in ipairs(row.effects) do
                local text = RenderEffect(effect, pick.rank)
                if text then
                    lines[#lines + 1] = {
                        key = keyBase .. ei, nodeID = nodeID,
                        name = name, text = text, icons = icons,
                        kind = "effect",
                    }
                end
            end
            if DB.IsPartial(row, pick.rank) then
                lines[#lines + 1] = {
                    key = keyBase .. "partial", nodeID = nodeID, name = name,
                    text = name .. " — one further effect is not yet catalogued at this rank.",
                    icons = icons, kind = "partial",
                }
            end
        end
    end
    return lines
end

-- ---------------------------------------------------------------------------
-- Line icons (1.0.13 — Thaxtin's direction from his live pass on
-- 1.0.12: "lets put each icon(s) of talent to the left of each
-- summary line"). Every summary line that describes a talent
-- carries that talent's icon at its left, so a line can be matched
-- to its tree tile at a glance. The icon rides the DISPLAY text
-- only, as an inline texture escape: line.text stays the plain
-- words, because the diff compares text (a rank change must land
-- in "changed") and the compare block renders its own lines.
--
-- The icon is the picked entry's — the entry the line's numbers
-- describe — resolved override-first at read time (Adapter's
-- ResolveEntryDisplay), NOT looked up in the effect catalogue:
-- an uncatalogued talent's line carries its icon exactly like a
-- catalogued one's. A line with several source talents carries
-- each of their icons, in order. A line with no talent behind it
-- (framing text) carries none. An icon that cannot be read
-- renders NO markup at all — the line stands as it always did,
-- never a broken texture escape or a placeholder box.
-- ---------------------------------------------------------------------------

-- GameFontNormal's nominal size — the summary box's font
-- (UI.MakeScrollText). Matching the escape's height to the font
-- keeps the rendered line height, and with it SetScrollText's
-- sizing, exactly what it was without icons: the texture never
-- grows a line, and the summary can never creep over the tree.
local ICON_SIZE = 12

-- One icon value -> its inline texture escape, or nil when the
-- value cannot be rendered: a file ID (number) or a texture path
-- (string) are the client's two shapes; anything else — and any
-- string carrying the escape's own delimiters, which would
-- corrupt the markup — is not read, and the line goes without.
local function IconEscape(icon)
    if type(icon) == "number" then
        if icon <= 0 then return nil end
        return "|T" .. icon .. ":" .. ICON_SIZE .. ":" .. ICON_SIZE .. "|t"
    end
    if type(icon) == "string" and icon ~= "" and not icon:find("[|:]") then
        return "|T" .. icon .. ":" .. ICON_SIZE .. ":" .. ICON_SIZE .. "|t"
    end
    return nil
end
Summary.IconEscape = IconEscape

-- The display form of one line record: its icons as inline
-- textures at the left, then the words. The space after the
-- escapes is the wrap point — the icons stay on the line's first
-- row and the words wrap after them, never stranding an icon
-- alone on a row of its own.
function Summary.DisplayText(line)
    local parts = {}
    for _, icon in ipairs(line.icons or {}) do
        local esc = IconEscape(icon)
        if esc then parts[#parts + 1] = esc end
    end
    if #parts == 0 then return line.text end
    return table.concat(parts, " ") .. " " .. line.text
end

-- Display text block (one string per line record, icons inline).
function Summary.BuildText(catalog, build)
    local out = {}
    for _, line in ipairs(Summary.BuildLines(catalog, build)) do
        out[#out + 1] = Summary.DisplayText(line)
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

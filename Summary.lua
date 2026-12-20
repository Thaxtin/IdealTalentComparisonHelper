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
--   { key=, nodeID=, name=, text=, body=, icons={...},
--     kind="effect"|"uncatalogued"|"partial" }
-- key is (nodeID, effectIndex) so the diff can track a single effect
-- across two builds — a pure rank change lands in "changed" with both
-- numbers, never vanishes.
-- body is the line's text WITHOUT the talent's name: for an effect
-- line it is the effect text itself; for the uncatalogued and
-- partial lines it is the part after the name, separator included
-- (" — effect not yet catalogued."). DisplayText joins name and
-- body, so the name is rendered once, in gold, on every surface —
-- and text keeps its historical whole-line shape for the diff.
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
                body = " — effect not yet catalogued.",
                icons = icons, kind = "uncatalogued",
            }
        else
            for ei, effect in ipairs(row.effects) do
                local text = RenderEffect(effect, pick.rank)
                if text then
                    lines[#lines + 1] = {
                        key = keyBase .. ei, nodeID = nodeID,
                        name = name, text = text, body = text,
                        icons = icons, kind = "effect",
                    }
                end
            end
            if DB.IsPartial(row, pick.rank) then
                lines[#lines + 1] = {
                    key = keyBase .. "partial", nodeID = nodeID, name = name,
                    text = name .. " — one further effect is not yet catalogued at this rank.",
                    body = " — one further effect is not yet catalogued at this rank.",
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
-- textures at the left, then the talent's NAME in landmark gold,
-- then the effect (1.0.17 — the redesign's settled line format:
-- icon · name · effect, Thaxtin 2026-12-20; a talent with several
-- effects repeats its name on each of its lines). The space after
-- the escapes is the wrap point — the icons stay on the line's
-- first row and the words wrap after them, never stranding an
-- icon alone on a row of its own. line.text stays the plain
-- whole-line words (the diff compares text, and the search
-- matches it); the name joins the body here, at display time,
-- from the record's own fields. A record with no name (framing
-- text, hand-built records) renders as it always did.
function Summary.DisplayText(line)
    local parts = {}
    for _, icon in ipairs(line.icons or {}) do
        local esc = IconEscape(icon)
        if esc then parts[#parts + 1] = esc end
    end
    local prefix = ""
    if #parts > 0 then prefix = table.concat(parts, " ") .. " " end
    if line.name then
        local body = line.body or line.text
        if body:sub(1, 1) == " " then
            return prefix .. "|cffffd200" .. line.name .. "|r" .. body
        end
        return prefix .. "|cffffd200" .. line.name .. "|r " .. body
    end
    if #parts == 0 then return line.text end
    return prefix .. line.text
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

-- ---------------------------------------------------------------------------
-- The gain/loss band rows (1.0.17 — the redesign; scope ledger L17
-- as amended by Thaxtin's ruling of 2026-12-20). BandRows aligns
-- two builds' summary lines ROW FOR ROW for the three-column band
-- (left summary | GAIN / LOSS | right summary): every line of
-- either build appears exactly once, a shared line sits beside
-- itself, and a gained line is inserted after the shared line it
-- follows in the right build's order (gains before any shared line
-- lead the band). Each row carries the middle column's figure:
--   * changed — the DIFFERENCE between the two lines' numbers
--     ("+8%", "+1.6 sec"), computed from the numbers the lines
--     themselves carry, position by position;
--   * gained — the line's full effect as a gain (its numbers,
--     signed +);
--   * lost — the line's effect as a loss (its numbers, signed -);
--   * same — no figure (the band draws a faint dash).
-- Where an effect is pure words with no number, the middle
-- carries a SHORT FORM OF THE WORDS — whole words under the
-- column's character budget, closing with "…" when cut (1.0.20;
-- before, the first four words regardless of length) — it
-- never invents a number (L18). An uncatalogued line's figure is
-- the honest "not yet catalogued". The keying is DiffLines'
-- keying, unchanged — only the home and the figures are new.
-- ---------------------------------------------------------------------------

-- The numbers a rendered line carries, in order, each with the
-- unit the line itself gives it ("%" hard against the number, or
-- one of the duration/range words the catalogue's texts use).
local function ExtractNumbers(text)
    local out = {}
    local i = 1
    while true do
        local s, e, num = text:find("(%d+%.?%d*)", i)
        if not s then break end
        local unit = ""
        if text:sub(e + 1, e + 1) == "%" then
            unit = "%"
        else
            local word = text:sub(e + 1):match("^%s([%a]+)")
            if word == "sec" or word == "min" or word == "yd" or word == "hr" then
                unit = " " .. word
            end
        end
        out[#out + 1] = { value = tonumber(num), unit = unit }
        i = e + 1
    end
    return out
end
Summary.ExtractNumbers = ExtractNumbers

local function FmtNum(v)
    if v == math.floor(v) then return string.format("%d", v) end
    local s = string.format("%.2f", v)
    s = s:gsub("0+$", ""):gsub("%.$", "")
    return s
end

-- The middle column's character budget (1.0.20 — FIX-1020 §1b,
-- Thaxtin's settlement via HQ). Every figure the band's middle
-- column carries is produced under one budget, derived from the
-- column itself: B = floor(column width / 7), the bench's
-- per-character model. UI.lua owns the column and hands Summary
-- the number (Summary.DeltaBudget, set at UI load); Summary has
-- never heard of the column's geometry. Until UI sets it the
-- producers run unbounded — no shipped path reaches that state,
-- because UI.lua loads after Summary.lua and sets it at once.
-- Lengths here are byte counts: the ellipsis is three bytes,
-- and the bench's width model counts the same bytes.
Summary.DeltaBudget = nil

-- Join a figure's entries under the budget: entries are added
-- whole, in order, while the entry AND the closing tail still
-- fit. When entries are left off, the figure closes with
-- ", +N more", N the count not shown — the figure states its
-- own omission, and the full numbers stand on the row's own
-- side line, in full. A number is never cut in half, and
-- nothing is ever silently clipped (the 1.0.17 every-number
-- reading, amended for over-budget lines by Thaxtin's ruling).
local function BudgetJoin(parts)
    local budget = Summary.DeltaBudget or math.huge
    local full = table.concat(parts, ", ")
    if #full <= budget then return full end
    for k = #parts - 1, 1, -1 do
        local candidate = table.concat(parts, ", ", 1, k)
            .. ", +" .. (#parts - k) .. " more"
        if #candidate <= budget then return candidate end
    end
    -- Even one entry plus its tail exceeds the budget (a budget
    -- smaller than any real figure): show the one entry with its
    -- tail anyway — the omission is still stated, never silent.
    return parts[1] .. ", +" .. (#parts - 1) .. " more"
end

-- A line's numbers as a signed list: "+8%, +1.6 sec" (sign = 1)
-- or "-8%, -1.6 sec" (sign = -1), under the budget above.
local function SignedList(nums, sign)
    local parts = {}
    for _, n in ipairs(nums) do
        parts[#parts + 1] = (sign > 0 and "+" or "-") .. FmtNum(n.value) .. n.unit
    end
    return BudgetJoin(parts)
end

-- The changed figure: position-by-position differences between
-- the two lines' numbers. Nil when the numbers cannot carry the
-- figure (either side numberless, counts differ, or every
-- difference is zero — a wording change, not a number change),
-- so the caller falls back to the words.
local function DeltaFromNumbers(numsA, numsB)
    if #numsA == 0 or #numsA ~= #numsB then return nil end
    local parts = {}
    for i = 1, #numsA do
        local d = numsB[i].value - numsA[i].value
        if d > 0 then
            parts[#parts + 1] = "+" .. FmtNum(d) .. numsB[i].unit
        elseif d < 0 then
            parts[#parts + 1] = "-" .. FmtNum(-d) .. numsB[i].unit
        end
    end
    if #parts == 0 then return nil end
    return BudgetJoin(parts)
end

-- A short form of a line's words, bound by the same budget
-- (1.0.20): words are added whole while they fit — the closing
-- ellipsis's bytes ride the budget too, whenever words remain
-- after the one being added — and the form closes with "…"
-- when the line runs longer. A word is never cut in half.
-- (Before 1.0.20 this took the first four words regardless of
-- their length: a word count, not a width, and the worst real
-- form ran 32 bytes against a 14-character column.)
local function WordShort(text)
    local budget = Summary.DeltaBudget or math.huge
    local words = {}
    for w in text:gmatch("%S+") do words[#words + 1] = w end
    if #words == 0 then return "" end
    local out = words[1]
    for i = 2, #words do
        local candidate = out .. " " .. words[i]
        local tail = (i < #words) and 3 or 0  -- "…" is 3 bytes
        if #candidate + tail > budget then
            return out .. "…"
        end
        out = candidate
    end
    return out
end
Summary.WordShort = WordShort

local function RowDelta(kind, lineA, lineB)
    if kind == "changed" then
        local d = DeltaFromNumbers(
            ExtractNumbers(lineA.text), ExtractNumbers(lineB.text))
        if d then return d, "change" end
        return WordShort(lineB.text), "change"
    elseif kind == "gained" then
        if lineB.kind ~= "effect" then return "not yet catalogued", "gain" end
        local nums = ExtractNumbers(lineB.text)
        if #nums > 0 then return SignedList(nums, 1), "gain" end
        return WordShort(lineB.text), "gain"
    elseif kind == "lost" then
        if lineA.kind ~= "effect" then return "not yet catalogued", "loss" end
        local nums = ExtractNumbers(lineA.text)
        if #nums > 0 then return SignedList(nums, -1), "loss" end
        return WordShort(lineA.text), "loss"
    end
    return nil, nil
end

-- BandRows(linesA, linesB) -> array of
--   { left=lineA|nil, right=lineB|nil,
--     kind="same"|"changed"|"gained"|"lost",
--     delta=text|nil, deltaKind="gain"|"loss"|"change"|nil }
-- "Left" is build A, "right" is build B: a gain is what B has
-- that A doesn't, exactly DiffLines' sense.
function Summary.BandRows(linesA, linesB)
    local byKeyA, byKeyB = {}, {}
    for _, l in ipairs(linesA) do byKeyA[l.key] = l end
    for _, l in ipairs(linesB) do byKeyB[l.key] = l end
    -- Gains, in B's order, each anchored to the last shared line
    -- that precedes it in B (gains before any shared line lead).
    local gainsAfter, gainsHead = {}, {}
    local lastShared = nil
    for _, b in ipairs(linesB) do
        if byKeyA[b.key] then
            lastShared = b.key
        else
            local delta, deltaKind = RowDelta("gained", nil, b)
            local row = { left = nil, right = b, kind = "gained",
                delta = delta, deltaKind = deltaKind }
            if lastShared then
                gainsAfter[lastShared] = gainsAfter[lastShared] or {}
                gainsAfter[lastShared][#gainsAfter[lastShared] + 1] = row
            else
                gainsHead[#gainsHead + 1] = row
            end
        end
    end
    local rows = {}
    for _, r in ipairs(gainsHead) do rows[#rows + 1] = r end
    for _, a in ipairs(linesA) do
        local b = byKeyB[a.key]
        local row
        if b and a.text == b.text then
            row = { left = a, right = b, kind = "same" }
        elseif b then
            local delta, deltaKind = RowDelta("changed", a, b)
            row = { left = a, right = b, kind = "changed",
                delta = delta, deltaKind = deltaKind }
        else
            local delta, deltaKind = RowDelta("lost", a, nil)
            row = { left = a, right = nil, kind = "lost",
                delta = delta, deltaKind = deltaKind }
        end
        rows[#rows + 1] = row
        local anchored = gainsAfter[a.key]
        if anchored then
            for _, r in ipairs(anchored) do rows[#rows + 1] = r end
        end
    end
    return rows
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

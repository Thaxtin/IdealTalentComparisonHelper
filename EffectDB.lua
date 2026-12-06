-- Ideal Talent Comparison Helper — EffectDB.lua
-- Registry for the effect databases. Data files (EffectDB_Warlock.lua,
-- EffectDB_Legacy.lua) register talent/perk effect rows here; Summary
-- looks rows up by name. A talent with no row — or a rank with no
-- verified values — is rendered "not yet catalogued", never guessed.
--
-- Row shape (per talent name):
--   {
--     maxRank = n,
--     source = "where the numbers came from",
--     confidence = "confirmed" | "two-source-web" | "live-verified" | "partial",
--     build = "client build the numbers were verified against",
--     rankConfidence = { [rank] = "confidence override for that rank" },
--     partialRanks = { [rank] = true },  -- some effect unconfirmed at rank
--     effects = {
--        { text = "format string with %d / %s placeholders",
--          values = { [rank] = { v1, v2, ... } } },   -- per rank
--        { text = "plain text, same at every rank" }, -- no values
--        { perRankText = { [rank] = "full line for that rank only" } },
--     },
--   }

local _, ITCH = ...

local DB = { talents = {}, legacy = {} }
ITCH.EffectDB = DB

function DB.RegisterTalents(classFile, rows)
    DB.talents[classFile] = rows
end

function DB.RegisterLegacy(rows)
    DB.legacy = rows
end

-- Look up the row for a talent/perk name in a catalog of the given kind.
-- classFile matters for talents (per-class tables); legacy is one table.
function DB.Lookup(kind, classFile, name)
    if not name then return nil end
    if kind == "legacy" then return DB.legacy[name] end
    local byClass = DB.talents[classFile]
    return byClass and byClass[name] or nil
end

-- Does this row cover the given rank with verified numbers?
-- Returns true when every effect renders at that rank; a partial rank
-- still renders its known lines (Summary adds the honesty note).
function DB.RankCovered(row, rank)
    if not row then return false end
    if rank < 1 or rank > (row.maxRank or 0) then return false end
    for _, effect in ipairs(row.effects or {}) do
        if effect.values then
            if not effect.values[rank] then return false end
        elseif effect.perRankText then
            if not effect.perRankText[rank] then
                -- A per-rank-only effect missing at this rank means the
                -- talent is partial here, not absent — unless it is the
                -- ONLY effect, in which case the rank is uncovered.
                if #row.effects == 1 then return false end
            end
        end
    end
    return true
end

function DB.IsPartial(row, rank)
    if not row then return false end
    if row.partialRanks and row.partialRanks[rank] then return true end
    for _, effect in ipairs(row.effects or {}) do
        if effect.perRankText and not effect.perRankText[rank] then return true end
    end
    return false
end

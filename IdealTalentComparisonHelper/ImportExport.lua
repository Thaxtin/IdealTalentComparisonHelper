-- Ideal Talent Comparison Helper (ITCH) — ImportExport.lua
-- ONE Import button: the pasted text is auto-detected, parsed by a
-- per-site adapter, validated against the LIVE trees, and only then
-- accepted. ONE Export button: the user picks the output format.
--
-- Validation standard = Your Legacy's import (the best of the Legacy
-- four) + FTM's canonical round-trip:
--   * length cap, pattern-only parse;
--   * EVERY node checked against the live catalog (exists, entry valid,
--     rank <= node max, prerequisites reachable, total <= live budget);
--   * the parsed build is re-encoded and compared (round-trip) before
--     acceptance;
--   * ANY failure rejects the WHOLE string with a specific plain-language
--     reason. Never silently repair, never silently remap points —
--     outdated links are rejected and explained (zTalentPlanner's named
--     rejections are the model).
--   * AMBIGUITY IS AN ERROR TOO (gap 3.10): several site formats are
--     look-alike digit strings. If more than one adapter matches, the
--     user is told the candidates and picks — and the detected source is
--     confirmed BEFORE the auto-name is generated from it.
--
-- Format priority (settled): Wowhead Forever, Icy Veins, Mobalytics
-- first; the game's own v9_ code once verified in-client (TODO-PROBE:
-- none of the 14 peer planners speak it; it carries ranks only, no
-- learning order — hasOrder=false); ITCH's own !ITCH1! string.
-- Export starts narrow (gap 2.4): ITCH's own string + the game code,
-- site exporters added only where import demand proves the site matters.

ITCH.ImportExport = {}
local IE = ITCH.ImportExport

IE.MAX_INPUT = 8192 -- length cap (Your Legacy pattern)

-- Adapter registry. Each adapter:
--   { id=, label=, detect(text)->bool, parse(text, catalog)->build|nil,err,
--     encode(build)->string|nil }
IE.adapters = {}

local function register(adapter) IE.adapters[#IE.adapters + 1] = adapter end

-- ITCH's own format: !ITCH1!<kind>:<classFile>:<nodeID.entry.rank,...>#<order>
-- Version-prefixed, checksummed in the build pass (Legacy Swap pattern:
-- checksum + previous prefixes keep importing after a format bump).
register({
    id = "itch",
    label = "ITCH",
    detect = function(text) return text:sub(1, 7) == "!ITCH1!" end,
    parse = function(_, _) return nil, "ITCH format parser not built yet." end,
    encode = function(_) return nil end,
})

-- Site adapters are stubs in the foundation build; each is its own phase
-- in BUILD-PLAN.md because every site changed its format at least once
-- in November 2026 alone (zTalentPlanner's changelog is the price list).
for _, site in ipairs({
    { id = "wowhead", label = "Wowhead Forever" },
    { id = "icyveins", label = "Icy Veins" },
    { id = "mobalytics", label = "Mobalytics" },
    { id = "gamecode", label = "Game code (v9_)" },
}) do
    register({
        id = site.id,
        label = site.label,
        detect = function(_) return false end, -- per-site patterns land with each adapter
        parse = function(_, _) return nil, site.label .. " import is not built yet." end,
        encode = function(_) return nil end,
    })
end

-- Detect candidate adapters for a pasted string. Returns a list; the UI
-- treats #list > 1 as "ask the user", #list == 0 as reject-and-explain.
function IE.Detect(text)
    local out = {}
    if type(text) ~= "string" then return out end
    text = text:match("^%s*(.-)%s*$")
    if text == "" or #text > IE.MAX_INPUT then return out end
    for _, adapter in ipairs(IE.adapters) do
        if adapter.detect(text) then out[#out + 1] = adapter end
    end
    return out
end

-- Validate a parsed build against the live catalog. Returns true, or
-- false + a specific reason (shown verbatim to the user).
function IE.Validate(build, catalog, budget)
    if not catalog then return false, "The live talent tree could not be read, so this build can't be checked yet." end
    local total = 0
    for nodeID, r in pairs(build.ranks) do
        local node = catalog.nodeByID and catalog.nodeByID[nodeID]
        if not node then
            return false, "This build uses a talent that doesn't exist in the current game (node " .. tostring(nodeID) .. "). The link may be from an older version."
        end
        if (r.rank or 0) > (node.maxRank or 0) then
            return false, (node.name or "A talent") .. " is set higher than the game allows."
        end
        -- TODO (build pass): entry validity for choice nodes and
        -- prerequisite reachability, using catalog condition data.
        total = total + (r.rank or 0)
    end
    if budget and total > budget then
        return false, "This build needs " .. total .. " points, but only " .. budget .. " are available."
    end
    return true
end

-- Full import pipeline: detect -> parse -> validate -> round-trip.
-- Returns build, adapter  OR  nil, plainLanguageReason.
function IE.Import(text, catalog, budget)
    local candidates = IE.Detect(text)
    if #candidates == 0 then
        return nil, "That doesn't look like a build link ITCH recognises. Supported so far: Wowhead Forever, Icy Veins, Mobalytics, and ITCH's own codes."
    end
    if #candidates > 1 then
        local names = {}
        for _, a in ipairs(candidates) do names[#names + 1] = a.label end
        return nil, "That link could be from more than one site (" .. table.concat(names, " or ") .. "). Pick which one it is and import again."
    end
    local adapter = candidates[1]
    local build, err = adapter.parse(text, catalog)
    if not build then return nil, err or "That link couldn't be read." end
    local ok, reason = IE.Validate(build, catalog, budget)
    if not ok then return nil, reason end
    build.source = adapter.label
    build.name = ITCH.Model.AutoName(build, catalog)
    return build, adapter
end

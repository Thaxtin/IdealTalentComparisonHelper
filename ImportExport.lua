-- Ideal Talent Comparison Helper — ImportExport.lua
-- Build-string import/export for both tabs.
--
-- Formats (talents): Wowhead Forever link, Icy Veins link, Mobalytics
-- link, the game's own build string, and ITCH's own string. Formats are
-- modelled on zTalentPlanner's shipping parsers (read on file): Wowhead
-- carries per-tree digit strings over talents sorted by row then column,
-- wrapped in its hash-version marker (vkndmh<digits>_t<n> — see the
-- Wowhead branch of IE.Parse); Icy Veins carries a placement sequence
-- over a flat position alphabet.
-- Formats (Legacy): ITCH's own string only — the research on file
-- verifies that Wowhead Forever and Method HAVE Legacy calculators but
-- does not disclose their string formats, so no site adapter is drawn
-- for Legacy (nothing unverified ships).
--
-- Discipline (Legacy Companion's pattern): an import is validated
-- against the tree's rules and REJECTED with an explanation when it
-- doesn't fit — never silently repaired. Imports whose format carries
-- no point order get a derived order, disclosed as derived.

local _, ITCH = ...
local Model = ITCH.Model

local IE = {}
ITCH.ImportExport = IE

-- Diagnostic notes (Log.lua, test builds), reached through this
-- nil-guarded local like every other call site: with Log.lua removed
-- (the shipping-build shape) a note silently does nothing.
local function Note(kind, detail)
    local L = ITCH.Log
    if L then L.Note(kind, detail) end
end

-- ---------------------------------------------------------------------------
-- Position tables: talents sorted by row (posY) then column (posX),
-- per group — the order every site calculator uses.
-- ---------------------------------------------------------------------------
local function GroupPositions(catalog, groupIndex)
    local nodes = {}
    for _, nodeID in ipairs(catalog.nodeOrder) do
        local node = catalog.nodes[nodeID]
        if node.groupIndex == groupIndex then nodes[#nodes + 1] = node end
    end
    table.sort(nodes, function(a, b)
        if a.posY ~= b.posY then return a.posY < b.posY end
        if a.posX ~= b.posX then return a.posX < b.posX end
        return a.ID < b.ID
    end)
    return nodes
end
IE.GroupPositions = GroupPositions

local function FlatPositions(catalog)
    local flat = {}
    for gi in ipairs(catalog.groups) do
        for _, node in ipairs(GroupPositions(catalog, gi)) do
            flat[#flat + 1] = node
        end
    end
    return flat
end
IE.FlatPositions = FlatPositions

-- ---------------------------------------------------------------------------
-- Bit stream + 6-bit alphabet codec (the game's loadout string format:
-- bits LSB-first, consumed six at a time over the standard alphabet;
-- the probe-captured prefix "CIdBa0K/6f" decodes to serialization
-- version 2 under exactly this reading).
-- ---------------------------------------------------------------------------
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64VAL = {}
for i = 1, #B64 do B64VAL[B64:sub(i, i)] = i - 1 end

local function NewBitWriter()
    local bits, out = {}, {}
    local w = {}
    function w.Write(value, nbits)
        value = math.floor(value or 0)
        for i = 0, nbits - 1 do
            bits[#bits + 1] = math.floor(value / (2 ^ i)) % 2
        end
    end
    function w.Finish()
        while #bits > 0 do
            local v = 0
            for j = 0, 5 do
                local b = table.remove(bits, 1) or 0
                v = v + b * (2 ^ j)
            end
            out[#out + 1] = B64:sub(v + 1, v + 1)
        end
        return table.concat(out)
    end
    return w
end

local function NewBitReader(str)
    local bits = {}
    for i = 1, #str do
        local v = B64VAL[str:sub(i, i)]
        if v == nil then return nil end
        for j = 0, 5 do
            bits[#bits + 1] = math.floor(v / (2 ^ j)) % 2
        end
    end
    local pos = 0
    local r = {}
    function r.Read(nbits)
        if pos + nbits > #bits then return nil end
        local v = 0
        for i = 0, nbits - 1 do
            pos = pos + 1
            v = v + bits[pos] * (2 ^ i)
        end
        return v
    end
    function r.Remaining() return #bits - pos end
    return r
end

-- Encode a build as a game-format string (used by the regression suite
-- to prove the decoder; in the addon itself, game-format EXPORT of the
-- live build uses the client's own generator — see UI).
function IE.EncodeGameString(catalog, build, specID, version)
    local ver = version or 2
    local w = NewBitWriter()
    w.Write(ver, 8)
    w.Write(specID or catalog.specID or 0, 16)
    w.Write(0, 128) -- tree hash: ITCH cannot compute the client's hash;
                    -- its own decoder does not verify it (see Decode).
    for _, nodeID in ipairs(catalog.nodeOrder) do
        local node = catalog.nodes[nodeID]
        local pick = build.nodes[nodeID]
        local rank = pick and pick.rank or 0
        if rank <= 0 then
            w.Write(0, 1)
        else
            w.Write(1, 1) -- selected
            if ver >= 2 then
                w.Write(1, 1) -- purchased (ITCH builds are always
                               -- purchased; the version-1 layout has
                               -- no purchased bit at all)
            end
            local entry = node.entryByID[pick.entry]
            local maxRank = entry and entry.maxRanks or node.maxRanks or rank
            if rank < maxRank then
                w.Write(1, 1) -- partially ranked
                w.Write(rank, 6)
            else
                w.Write(0, 1)
            end
            if #node.entries > 1 then
                w.Write(1, 1) -- choice node
                local idx = 0
                for i, e in ipairs(node.entries) do
                    if e.entryID == pick.entry then idx = i - 1 break end
                end
                w.Write(idx, 2)
            else
                w.Write(0, 1)
            end
        end
    end
    return w.Finish()
end

function IE.DecodeGameString(catalog, str)
    if type(str) ~= "string" then return nil, "that isn't a build string" end
    str = str:gsub("%s", "")
    if #str < 10 then return nil, "that build string is too short to be real" end
    local r = NewBitReader(str)
    if not r then return nil, "that build string has characters a build string never uses" end
    local version = r.Read(8)
    -- Versions 1-3 are the layouts the proven construction (Talents
    -- Forever's decoder) accepts; anything newer is refused loudly
    -- rather than decoded into a desync.
    if version ~= 1 and version ~= 2 and version ~= 3 then
        return nil, "that build string's version (" .. tostring(version) .. ") isn't one ITCH understands"
    end
    r.Read(16)  -- spec ID (not needed: the tree walk is the player's own)
    r.Read(128) -- tree hash (the client computes it; ITCH cannot verify
                -- it, so structural validation below has to carry the
                -- weight — a string for another tree fails it)
    local build = Model.NewBuild("Imported", "imported")
    for _, nodeID in ipairs(catalog.nodeOrder) do
        local node = catalog.nodes[nodeID]
        local selected = r.Read(1)
        if selected == nil then
            return nil, "that build string ends in the middle of the tree — it's cut off or corrupt"
        end
        if selected == 1 then
            -- The version-1 layout has no purchased bit: every
            -- selected node is purchased there (Talents Forever's
            -- decoder defaults it and goes straight to the partial
            -- bit). Reading a bit that doesn't exist desyncs the
            -- whole stream, so the bit is only read from version 2.
            local purchased
            if version >= 2 then
                purchased = r.Read(1)
                if purchased == nil then return nil, "that build string is cut off or corrupt" end
            else
                purchased = 1
            end
            local entry = node.entries[1]
            local rank
            if purchased == 0 then
                -- Granted node: full rank of the first entry.
                rank = entry and entry.maxRanks or node.maxRanks or 0
            else
                local partial = r.Read(1)
                if partial == nil then return nil, "that build string is cut off or corrupt" end
                if partial == 1 then
                    rank = r.Read(6)
                    if rank == nil then return nil, "that build string is cut off or corrupt" end
                else
                    rank = nil -- resolved after the choice index is read
                end
                local isChoice = r.Read(1)
                if isChoice == nil then return nil, "that build string is cut off or corrupt" end
                if isChoice == 1 then
                    local idx = r.Read(2)
                    if idx == nil then return nil, "that build string is cut off or corrupt" end
                    entry = node.entries[idx + 1]
                    if not entry then
                        return nil, "that build string picks a choice this tree doesn't have"
                    end
                end
                if rank == nil then
                    rank = entry and entry.maxRanks or node.maxRanks or 0
                end
            end
            if rank and rank > 0 then
                build.nodes[nodeID] = { entry = entry.entryID, rank = rank }
            end
        end
    end
    return build
end

-- ---------------------------------------------------------------------------
-- Digit-string formats (Wowhead Forever + Mobalytics share the shape:
-- one digit per talent, per tree, in row/column order).
-- ---------------------------------------------------------------------------

-- Wowhead Forever's hash-version marker: genuine current links are
-- vkndmh<digits>_t<n> (zTalentPlanner builds exactly this on export
-- and refuses Forever links without the marker on import).
local WOWHEAD_FOREVER_HASH = "vkndmh"
local function BuildFromDigits(catalog, segments)
    if #segments ~= #catalog.groups then
        return nil, string.format(
            "the link has %d tree sections but this tree has %d", #segments, #catalog.groups)
    end
    local build = Model.NewBuild("Imported", "imported")
    for gi, segment in ipairs(segments) do
        if segment:find("[^%d]") then
            return nil, "one of the link's tree sections has characters that aren't digits"
        end
        local positions = GroupPositions(catalog, gi)
        if #segment > #positions then
            return nil, string.format(
                "the link's %s section names %d talents but the tree only has %d",
                catalog.groups[gi].name, #segment, #positions)
        end
        for k = 1, #segment do
            local rank = tonumber(segment:sub(k, k)) or 0
            if rank > 0 then
                local node = positions[k]
                local entry = node.entries[1]
                local maxRank = entry.maxRanks or node.maxRanks or 0
                if rank > maxRank then
                    return nil, string.format(
                        "the link gives %s %d points but its maximum is %d",
                        entry.name or "a talent", rank, maxRank)
                end
                build.nodes[node.ID] = { entry = entry.entryID, rank = rank }
            end
        end
    end
    return build
end

local function DigitsForBuild(catalog, build)
    local segments = {}
    for gi in ipairs(catalog.groups) do
        local chars = {}
        for _, node in ipairs(GroupPositions(catalog, gi)) do
            chars[#chars + 1] = tostring(Model.GetRank(build, node.ID))
        end
        segments[#segments + 1] = table.concat(chars)
    end
    return segments
end

local function FinishRankImport(catalog, build, sourceLabel)
    local ok, reason = Model.Validate(catalog, build)
    if not ok then
        return nil, "that build breaks the tree's rules: " .. reason
    end
    local order = Model.DeriveOrder(catalog, build)
    if not order then
        return nil, "that build's points can't be placed in any legal order"
    end
    build.order = order
    build.orderDerived = true
    build.label = Model.AutoName(build, catalog, sourceLabel)
    return build, "the link carries ranks only, so the point order was derived from the tree's rules"
end

-- ---------------------------------------------------------------------------
-- Icy Veins sequence format: one character per point placed, over the
-- flat position alphabet (zTalentPlanner's construction).
-- ---------------------------------------------------------------------------
local IV_CHARS = {}
do
    for i = 0, 9 do IV_CHARS[#IV_CHARS + 1] = tostring(i) end
    for c = string.byte("a"), string.byte("z") do IV_CHARS[#IV_CHARS + 1] = string.char(c) end
    for c = string.byte("A"), string.byte("Z") do IV_CHARS[#IV_CHARS + 1] = string.char(c) end
    for _, c in ipairs({ "-", ".", "_", "~", "[", "]", "(", ")" }) do
        IV_CHARS[#IV_CHARS + 1] = c
    end
end
local IV_VAL = {}
for i, c in ipairs(IV_CHARS) do IV_VAL[c] = i end

local function ParseIcyVeins(catalog, url)
    local slug = url:match("icy%-veins%.com/[^/]+/([%a]+)%-talent%-calculator")
    local hash = url:match("#tc%-([%w%-._~%[%]()]+)")
    if not slug or not hash then
        return nil, "that Icy Veins link doesn't carry a build ITCH can read"
    end
    if slug:lower() ~= (catalog.classFile or ""):lower() then
        return nil, "that link is for a " .. slug .. ", not your " .. (catalog.className or "class")
    end
    local points = hash:match("^(.-)~%d+%-%x+$") or hash
    local flat = FlatPositions(catalog)
    local build = Model.NewBuild("Imported", "imported")
    for i = 1, #points do
        local idx = IV_VAL[points:sub(i, i)]
        local node = idx and flat[idx]
        if not node then
            return nil, "that Icy Veins link has a character ITCH can't place in the tree"
        end
        local ok, reason = Model.TryAddPoint(catalog, build, node.ID,
            Model.EntryForAdd(build, node))
        if not ok then
            return nil, "that Icy Veins build breaks the tree's rules: " .. reason
        end
    end
    build.orderDerived = false
    build.label = Model.AutoName(build, catalog, "Icy Veins")
    return build
end

local function EncodeIcyVeins(catalog, build)
    local flat = FlatPositions(catalog)
    local indexOf = {}
    for i, node in ipairs(flat) do indexOf[node.ID] = i end
    local order = build.order
    if order and #order > 0 then
        -- Verify the carried order before trusting it (1.0.24): replay
        -- it on a fresh build through the parser's own path —
        -- TryAddPoint with EntryForAdd, the calls ParseIcyVeins makes —
        -- and keep it only when the replay reproduces the build's rank
        -- set exactly, the standard DeriveOrder applies to its own
        -- output. A carried order is under no obligation to be a legal
        -- placement sequence (the client's record of Thaxtin's live
        -- build places every Demonology point before any Affliction
        -- point, so its first Affliction placement is a row-3 talent
        -- the replay refuses), and emitting one verbatim handed out a
        -- link ITCH's own importer refused. On any doubt — a refusal,
        -- or a replayed set that differs (a stale or partial order) —
        -- the encoder derives instead, like every other path. The
        -- build itself is never mutated; the replay runs on a scratch.
        local trial = Model.NewBuild(build.label, build.source)
        local clean = true
        for _, nodeID in ipairs(order) do
            local node = catalog.nodes[nodeID]
            if not node or not Model.TryAddPoint(catalog, trial, nodeID,
                Model.EntryForAdd(trial, node)) then
                clean = false
                break
            end
        end
        if clean then
            for nodeID, want in pairs(build.nodes) do
                local have = trial.nodes[nodeID]
                if not have or have.rank ~= want.rank or have.entry ~= want.entry then
                    clean = false
                    break
                end
            end
        end
        if clean then
            for nodeID in pairs(trial.nodes) do
                if not build.nodes[nodeID] then clean = false break end
            end
        end
        if not clean then order = nil end
    end
    if not order or #order == 0 then
        order = Model.DeriveOrder(catalog, build)
        -- An empty order after derivation is the zero-point build:
        -- the format's string for it is a bare "#tc-", which the
        -- parser's hash gate cannot read back — so the encoder
        -- declines it too, rather than emit a string ITCH refuses.
        if not order or #order == 0 then
            return nil, "this build's points can't be placed in any legal order"
        end
    end
    local chars = {}
    for _, nodeID in ipairs(order) do
        local idx = indexOf[nodeID]
        if not idx or not IV_CHARS[idx] then
            return nil, "a talent in this build has no Icy Veins character"
        end
        chars[#chars + 1] = IV_CHARS[idx]
    end
    return string.format("https://www.icy-veins.com/wow-forever/%s-talent-calculator#tc-%s",
        (catalog.classFile or "warlock"):lower(), table.concat(chars))
end

-- ---------------------------------------------------------------------------
-- ITCH's own string: !ITCH1! <payload> ~ <checksum>
-- payload = kind(T/L) classFile ; idx:entryIdx:rank,... ; orderIdx,...
-- ---------------------------------------------------------------------------
local function Checksum(payload)
    local sum = 0
    for i = 1, #payload do
        sum = (sum + payload:byte(i) * i) % 65521
    end
    return string.format("%04x", sum % 65536)
end

-- The name an export carries (1.0.7, scope ledger L54): the name
-- the build already wears when it has a real one — a save's name, a
-- name that arrived inside an imported ITCH string — and the
-- auto-name otherwise (the same naming imports and saves use). A
-- fresh build's placeholder label ("Build") is not a name.
function IE.ExportName(catalog, build)
    local label = build and build.label
    if type(label) == "string" and label ~= "" and label ~= "Build" then
        return label
    end
    return Model.AutoName(build, catalog, "ITCH")
end

-- The name rides in the ITCH string's last field. An auto-name holds
-- spaces, slashes and an em dash — all safe in the payload — but a
-- build the player renamed can hold anything, so the payload's own
-- separators and the escape character itself are percent-escaped.
local function EscapeName(name)
    return (name:gsub("[%%;~,]", function(c)
        return string.format("%%%02X", c:byte())
    end))
end

local function UnescapeName(text)
    return (text:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end))
end

function IE.EncodeITCH(catalog, build)
    local kindChar = catalog.kind == "legacy" and "L" or "T"
    local indexOf, entryIndexOf = {}, {}
    for i, nodeID in ipairs(catalog.nodeOrder) do indexOf[nodeID] = i end
    local picks = {}
    for nodeID, pick in pairs(build.nodes) do
        if (pick.rank or 0) > 0 and indexOf[nodeID] then
            local node = catalog.nodes[nodeID]
            local ei = 1
            for i, e in ipairs(node.entries) do
                if e.entryID == pick.entry then ei = i break end
            end
            picks[#picks + 1] = string.format("%d:%d:%d", indexOf[nodeID], ei, pick.rank)
        end
    end
    table.sort(picks, function(a, b)
        return (tonumber(a:match("^%d+")) or 0) < (tonumber(b:match("^%d+")) or 0)
    end)
    local orderParts = {}
    if build.order and not build.orderDerived then
        for _, nodeID in ipairs(build.order) do
            if indexOf[nodeID] then orderParts[#orderParts + 1] = tostring(indexOf[nodeID]) end
        end
    end
    -- The fourth field is the build's name (1.0.7, L54), covered by
    -- the same checksum. Strings written before 1.0.7 have no name
    -- field and import exactly as they always did (auto-named); a
    -- pre-1.0.7 importer reading a named string reads the picks
    -- untouched and the name as order tokens it cannot resolve —
    -- skipped, with the order derived instead (see BUILD-NOTES).
    local payload = kindChar .. (catalog.classFile or "") .. ";" ..
        table.concat(picks, ",") .. ";" .. table.concat(orderParts, ",") ..
        ";" .. EscapeName(IE.ExportName(catalog, build))
    return "!ITCH1!" .. payload .. "~" .. Checksum(payload)
end

local function ParseITCH(catalog, str)
    local payload, sum = str:match("^!ITCH1!(.+)~(%x%x%x%x)$")
    if not payload then return nil, "that ITCH string is damaged — it doesn't end with its check code" end
    if Checksum(payload) ~= sum then
        return nil, "that ITCH string's check code doesn't match — it was copied incompletely or changed"
    end
    local kindChar, classFile, rest =
        payload:match("^([TL])([%w]+);(.*)$")
    if not kindChar then return nil, "that ITCH string is damaged" end
    -- Fields after the class: picks, order, and (1.0.7) the name.
    -- Older strings carry only the first two.
    local fields = {}
    for field in (rest .. ";"):gmatch("([^;]*);") do
        fields[#fields + 1] = field
    end
    local picksPart, orderPart, namePart = fields[1], fields[2], fields[3]
    local wantKind = catalog.kind == "legacy" and "L" or "T"
    if kindChar ~= wantKind then
        return nil, catalog.kind == "legacy"
            and "that string holds a talent build, not a Legacy build"
            or "that string holds a Legacy build, not a talent build"
    end
    if classFile ~= (catalog.classFile or "") then
        return nil, "that string is for " .. classFile .. ", not your " .. (catalog.classFile or "class")
    end
    local build = Model.NewBuild("Imported", "imported")
    if picksPart and picksPart ~= "" then
        for token in picksPart:gmatch("[^,]+") do
            local idx, ei, rank = token:match("^(%d+):(%d+):(%d+)$")
            idx, ei, rank = tonumber(idx), tonumber(ei), tonumber(rank)
            local nodeID = idx and catalog.nodeOrder[idx]
            local node = nodeID and catalog.nodes[nodeID]
            local entry = node and node.entries[ei or 1]
            if not node or not entry then
                return nil, "that string names a talent that isn't in this tree"
            end
            if rank > (entry.maxRanks or node.maxRanks or 0) then
                return nil, "that string gives a talent more points than its maximum"
            end
            if rank > 0 then build.nodes[nodeID] = { entry = entry.entryID, rank = rank } end
        end
    end
    local ok, reason = Model.Validate(catalog, build)
    if not ok then return nil, "that build breaks the tree's rules: " .. reason end
    if orderPart and orderPart ~= "" then
        local order = {}
        for token in orderPart:gmatch("[^,]+") do
            local nodeID = catalog.nodeOrder[tonumber(token) or 0]
            if nodeID then order[#order + 1] = nodeID end
        end
        -- The carried order must place exactly the build's points.
        if #order == Model.PointsPlaced(build) then
            build.order = order
            build.orderDerived = false
        else
            build.order = Model.DeriveOrder(catalog, build) or {}
            build.orderDerived = true
        end
    else
        build.order = Model.DeriveOrder(catalog, build) or {}
        build.orderDerived = true
    end
    -- A name that arrived inside the string is the build's name;
    -- a string without one is auto-named, exactly as before 1.0.7.
    local sentName = namePart and UnescapeName(namePart) or nil
    if sentName and sentName ~= "" then
        build.label = sentName
    else
        build.label = Model.AutoName(build, catalog, "ITCH")
    end
    return build
end

-- ---------------------------------------------------------------------------
-- Detection + entry points
-- ---------------------------------------------------------------------------
function IE.Detect(text)
    if type(text) ~= "string" then return nil end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    if text:sub(1, 7) == "!ITCH1!" then return "itch" end
    local lower = text:lower()
    if lower:find("wowhead.com", 1, true) and lower:find("talent-calc", 1, true) then
        return "wowhead"
    end
    if lower:find("icy-veins.com", 1, true) then return "icyveins" end
    if lower:find("mobalytics.gg", 1, true) then return "mobalytics" end
    if text:match("^[%w%+/=]+$") and #text >= 20 then return "gamestring" end
    return nil
end

local FORMAT_NAMES = {
    wowhead = "Wowhead Forever", icyveins = "Icy Veins",
    mobalytics = "Mobalytics", gamestring = "the game's own string",
    itch = "an ITCH string",
}

-- ParseInner(text, catalog) -> build, note | nil, errorText
-- (IE.Parse below wraps this and notes every refusal.)
local function ParseInner(text, catalog)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local format = IE.Detect(text)
    if not format then
        return nil, "ITCH couldn't recognise that as a build link or string. " ..
            "Supported: Wowhead Forever, Icy Veins and Mobalytics links, the game's own build string, and ITCH strings."
    end
    if catalog.kind == "legacy" and format ~= "itch" then
        return nil, "the Legacy tab takes ITCH strings — the site calculators' Legacy formats aren't verified, so ITCH doesn't guess at them"
    end
    if format == "itch" then
        local build, err = ParseITCH(catalog, text)
        if not build then return nil, err end
        return build, build.orderDerived and "the string carried no point order, so the order was derived" or nil
    elseif format == "wowhead" then
        local slug, talentStr = text:match("wowhead%.com/[^/]+/talent%-calc/([%a]+)/([^/#?]+)")
        if not slug or not talentStr then return nil, "that Wowhead link doesn't carry a build ITCH can read" end
        if slug:lower() ~= (catalog.classFile or ""):lower() then
            return nil, "that link is for a " .. slug .. ", not your " .. (catalog.className or "class")
        end
        -- zTalentPlanner's mechanism (peer-plumbing study, 2026-12-14):
        -- a genuine Wowhead Forever link is vkndmh<digits>_t<n> — a
        -- hash-version marker in front and a suffix behind. The _…
        -- suffix is not part of the digits and is stripped; the
        -- marker states which link generation this is, and Forever
        -- import requires the current one: a link without it (bare
        -- digits) or with an older marker is an outdated link and is
        -- refused, not guessed at. A link may also carry a further
        -- /-separated node-order segment (zTalentPlanner reads it;
        -- ITCH derives the order instead, disclosed by
        -- FinishRankImport); the capture above already stops before
        -- it, and the old "drop a 4th dash-segment" step is gone —
        -- the order segment was never a dash segment.
        talentStr = talentStr:gsub("_.*$", "")
        local hashVersion = talentStr:match("^v%l+") or talentStr:match("^v%d")
        if hashVersion then talentStr = talentStr:sub(#hashVersion + 1) end
        if hashVersion ~= WOWHEAD_FOREVER_HASH then
            return nil, "that Wowhead link is out of date — it doesn't carry the current Wowhead Forever marker; copy the link fresh from the Wowhead calculator and try again"
        end
        if talentStr == "" then return nil, "that Wowhead link doesn't carry a build ITCH can read" end
        local segments = {}
        for seg in (talentStr .. "-"):gmatch("([^-]*)-") do segments[#segments + 1] = seg end
        local build, err = BuildFromDigits(catalog, segments)
        if not build then return nil, err end
        return FinishRankImport(catalog, build, "Wowhead Forever")
    elseif format == "mobalytics" then
        -- Class check, the same as the other adapters: when the URL
        -- carries a class slug (the path segment after the
        -- calculator, or a class= parameter) it must be the player's
        -- class. The one Mobalytics example on file carries no slug;
        -- when none is present there is nothing to check against and
        -- the tree validation below is the gate, as before.
        local slug = text:match("mobalytics%.gg/[^/]+/talent%-calculator/([%a]+)")
            or text:match("[?&]class=([%a]+)")
        if slug and slug:lower() ~= (catalog.classFile or ""):lower() then
            return nil, "that link is for a " .. slug .. ", not your " .. (catalog.className or "class")
        end
        -- Strict shape (peer-plumbing study, 2026-12-14): the whole
        -- t= value must be digit sections joined by single dashes.
        -- The old [%d%-]+ capture silently stopped at the first
        -- other character and imported the prefix as a partial
        -- build; a value that doesn't match the shape end-to-end is
        -- refused with an explanation instead.
        local t = text:match("[?&]t=([^&#%s]+)")
        if not t then return nil, "that Mobalytics link doesn't carry a build in its t= section" end
        if t:find("[^%d%-]") or t:sub(1, 1) == "-" or t:sub(-1) == "-"
            or t:find("--", 1, true) then
            return nil, "that Mobalytics link's build section isn't digits and dashes end to end — it may be copied incompletely or the format has changed"
        end
        local segments = {}
        for seg in (t .. "-"):gmatch("([^-]*)-") do segments[#segments + 1] = seg end
        local build, err = BuildFromDigits(catalog, segments)
        if not build then return nil, err end
        return FinishRankImport(catalog, build, "Mobalytics")
    elseif format == "icyveins" then
        local build, err = ParseIcyVeins(catalog, text)
        if not build then return nil, err end
        return build, nil
    elseif format == "gamestring" then
        local build, err = IE.DecodeGameString(catalog, text)
        if not build then return nil, err end
        local ok, reason = Model.Validate(catalog, build)
        if not ok then
            return nil, "that string decodes to a build that breaks this tree's rules (" ..
                reason .. ") — it belongs to a different tree or is corrupt"
        end
        build.order = Model.DeriveOrder(catalog, build) or {}
        build.orderDerived = true
        build.label = Model.AutoName(build, catalog, "Game string")
        return build, "the game's string carries ranks only, so the point order was derived"
    end
    return nil, "unsupported format"
end

-- Parse(text, catalog) -> build, note | nil, errorText
-- Every refusal leaves one diagnostic note (kind "import-reject"):
-- which adapter refused, and the plain reason ITCH showed the
-- player. The pasted text itself is NEVER stored — a refused link
-- can be long, and the reason is the evidence that matters.
function IE.Parse(text, catalog)
    local build, noteOrErr = ParseInner(text, catalog)
    if not build then
        local format = IE.Detect(text)
        local who = (format and FORMAT_NAMES[format]) or "unrecognised input"
        Note("import-reject", who .. ": " .. tostring(noteOrErr or "rejected"))
    end
    return build, noteOrErr
end

-- Encode(format, catalog, build) -> string | nil, errorText
function IE.Encode(format, catalog, build)
    if format == "itch" then
        return IE.EncodeITCH(catalog, build)
    elseif format == "wowhead" then
        if catalog.kind == "legacy" then return nil, "no verified Wowhead Legacy format" end
        local segments = DigitsForBuild(catalog, build)
        -- The genuine Wowhead Forever shape (zTalentPlanner's
        -- exporter): the hash-version marker in front of the digit
        -- sections and the _t<n> suffix behind them. The suffix
        -- counts the levels the Legacy "Talented" perk brings the
        -- first talent point forward of level 10; ITCH's talent
        -- catalog doesn't carry that figure, so it writes the
        -- standard _t0 — every importer strips the suffix unread, so
        -- it can never corrupt a round-trip.
        return string.format("https://www.wowhead.com/forever/talent-calc/%s/%s%s_t0",
            (catalog.classFile or "warlock"):lower(), WOWHEAD_FOREVER_HASH,
            table.concat(segments, "-"))
    elseif format == "mobalytics" then
        if catalog.kind == "legacy" then return nil, "no verified Mobalytics Legacy format" end
        local segments = DigitsForBuild(catalog, build)
        return string.format("https://mobalytics.gg/wow-forever/talent-calculator?t=%s",
            table.concat(segments, "-"))
    elseif format == "icyveins" then
        if catalog.kind == "legacy" then return nil, "no verified Icy Veins Legacy format" end
        return EncodeIcyVeins(catalog, build)
    end
    return nil, "unknown export format"
end

IE.FORMAT_NAMES = FORMAT_NAMES

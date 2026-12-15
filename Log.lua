-- Ideal Talent Comparison Helper — Log.lua
-- Quiet diagnostic notes for TEST builds (family rule, 2026-12-14:
-- "Test builds log by default — lean, capped, and never in a shipping
-- build"). ITCH is unpublished, so every ITCH build is a test build
-- and keeps these notes BY DEFAULT — no checkbox, no opt-in.
--
-- What gets noted: ONLY anomalies — a game value that arrived secret
-- or unreadable (a 1.0.2 guard hit), a game API call that errored, an
-- import ITCH had to refuse. Ordinary successful reads note NOTHING;
-- this is not a running commentary.
--
-- The notes live in the addon's own SavedVariables (the store's log
-- field), so
-- they ride the automatic logout upload like every other Ideal test
-- build's file. The store is CAPPED at Log.CAP entries — when it
-- fills, the oldest notes fall off; the cap is part of the rule (up
-- to nine addons can be test-logging on one machine at once, and the
-- real cost is file size). Consecutive identical notes collapse into
-- one entry with a count, so a guard that trips on every node of a
-- tree costs one line, not fifty-two.
--
-- A note NEVER records a value that proved secret — only the field's
-- name and what happened. The note text is context, never data.
--
-- Nothing here is player-facing: no UI, no chat output, no setting.
--
-- RELEASE SHAPE: a shipping build never logs. Removal is mechanical:
-- delete this file and its .toc line. Every call site reaches the log
-- through a nil-guarded local (see Adapter.lua's Note), so with this
-- file gone each call silently does nothing and the rest of the addon
-- is untouched. (A log array may linger in an old save file; it is
-- inert data, read by nothing.)

local _, ITCH = ...

local Log = {}
ITCH.Log = Log

-- The cap: bounded store, oldest fall off. 200 entries is room for a
-- full session's distinct anomalies (after collapsing) while keeping
-- the saved data small.
Log.CAP = 200

local function Stamp()
    local d = _G.date or (os and os.date)
    if type(d) == "function" then
        local ok, s = pcall(d, "%Y-%m-%d %H:%M:%S")
        if ok and type(s) == "string" then return s end
    end
    if type(_G.time) == "function" then return tostring(_G.time()) end
    return ""
end

local function NoteImpl(kind, detail)
    local db = ITCH.Store and ITCH.Store.db
    if not db then return end
    if type(db.log) ~= "table" then db.log = {} end
    local log = db.log
    kind = tostring(kind or "note")
    detail = tostring(detail or "")
    if #detail > 160 then detail = detail:sub(1, 160) end
    -- Collapse consecutive identical notes into one counted entry.
    local last = log[#log]
    if last and last.kind == kind and last.detail == detail then
        last.n = (last.n or 1) + 1
        last.t = Stamp()
        return
    end
    log[#log + 1] = { t = Stamp(), kind = kind, detail = detail, n = 1 }
    while #log > Log.CAP do table.remove(log, 1) end
end

-- The one entry point. The body runs inside a pcall: a logging
-- failure must NEVER break the read path that tripped over the
-- anomaly it was noting.
function Log.Note(kind, detail)
    pcall(NoteImpl, kind, detail)
end

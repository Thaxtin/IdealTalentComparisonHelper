-- Ideal Talent Comparison Helper — Core.lua
-- Namespace, version, chat output, slash command, and the What's
-- New seen-state bookkeeping (no chat line since 1.0.26). The Titan/LibDataBroker launcher feed lives in its
-- own file, Titan.lua (family rule, 2026-12-15).
-- No game-state logic lives here; Adapter.lua is the only file that reads
-- the client's trait data, and Store.lua owns every SavedVariable.

local ADDON_NAME, ITCH = ...

ITCH.NAME = "Ideal Talent Comparison Helper"
ITCH.SHORT = "ITCH"

-- The version is read from the .toc (single source of truth — the
-- number shown can never drift from the build), the guarded way IRS
-- reads it. If the metadata read ever fails, the version is honestly
-- "unknown", never a stale typed-in number.
local function IsSecretValue(v)
    if type(issecretvalue) == "function" then
        local ok, s = pcall(issecretvalue, v)
        return ok and s == true
    end
    return false
end

local function ReadTocVersion()
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata)
        or _G.GetAddOnMetadata
    if type(getMeta) == "function" then
        local ok, v = pcall(getMeta, ADDON_NAME, "Version")
        if ok and type(v) == "string" and v ~= "" and not IsSecretValue(v) then
            return v
        end
    end
    return nil
end

ITCH.VERSION = ReadTocVersion() or "unknown"

-- ---------------------------------------------------------------------------
-- Chat output. House convention for test builds: when a chat frame named
-- "Test" exists, ITCH's own chat lines go there so they stay readable
-- instead of flying past in the main chat; otherwise the default frame.
-- ---------------------------------------------------------------------------
local function FindTestFrame()
    if type(FCF_GetChatWindowInfo) ~= "function" then return nil end
    for i = 1, 10 do
        local name = FCF_GetChatWindowInfo(i)
        if name == "Test" then
            return _G["ChatFrame" .. i]
        end
    end
    return nil
end

function ITCH.Print(msg)
    local frame = FindTestFrame() or DEFAULT_CHAT_FRAME
    if frame and frame.AddMessage then
        frame:AddMessage("|cff66ccff" .. ITCH.NAME .. ":|r " .. tostring(msg))
    end
end

-- ---------------------------------------------------------------------------
-- What's New — seen-state bookkeeping, once per revision,
-- account-wide. Fresh installs record the current version as
-- already seen. Nothing prints to chat (SOP §18 as amended
-- 2026-12-21 evening; the update line was deleted in 1.0.26).
-- ---------------------------------------------------------------------------
ITCH.WHATS_NEW = {
    {
        version = "1.0.0",
        lines = {
            "First release. ITCH shows what a talent build actually does in plain English, under each of two panels, so you can read a build instead of decoding tooltips.",
            "Compare two builds side by side: the column between the summaries shows exactly what you gain, what you lose, and what changes between them.",
            "Follow means you pick the target build, and ITCH marks the next point on the way there. Auto means ITCH picks the target for you. Either way, the mark shows in both panels.",
            "When a point is waiting, open your talent window and ITCH offers to spend it toward your followed build — every point listed and explained first, and nothing spends until you click Apply. Never in combat, never uninvited.",
        },
    },
}

local function CheckWhatsNew()
    local db = ITCH.Store and ITCH.Store.db
    if not db then return end
    db.whatsNewSeen = db.whatsNewSeen or {}
    if not db.everInstalled then
        -- Fresh install: stay silent, mark the shipped version as seen.
        db.everInstalled = true
        db.whatsNewSeen[ITCH.VERSION] = true
        return
    end
    if not db.whatsNewSeen[ITCH.VERSION] then
        -- 1.0.26 (SOP §18, 2026-12-21 evening amendment): the
        -- once-per-update chat line is deleted outright, no
        -- settings tick. The seen-state bookkeeping stays — the
        -- What's New tab still needs it — but nothing prints.
        db.whatsNewSeen[ITCH.VERSION] = true
    end
end

-- ---------------------------------------------------------------------------
-- Slash command. The usage text advertises only what exists in this build.
-- ---------------------------------------------------------------------------
SLASH_ITCH1 = "/itch"
SlashCmdList["ITCH"] = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd = msg:lower()
    if cmd == "" or cmd == "talents" then
        ITCH.UI.Toggle("talents")
    elseif cmd == "legacy" then
        ITCH.UI.Toggle("legacy")
    else
        ITCH.Print("Usage: /itch — open the window · /itch legacy — open on the Legacy tab")
    end
end

-- ---------------------------------------------------------------------------
-- Events. (The Titan feed's own events live in Titan.lua, which
-- registers and fixes the plugin list on its own timing.)
-- ---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        ITCH.Store.Init()
    elseif event == "PLAYER_LOGIN" then
        CheckWhatsNew()
        if ITCH.Minimap then ITCH.Minimap.ApplyVisibility() end
    end
end)

ITCH.Core = {
    CheckWhatsNew = CheckWhatsNew,
}

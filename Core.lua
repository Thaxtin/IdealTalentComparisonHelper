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

-- Test-build tell (SOP section 27), copied from IRS Core.lua:
-- active only in T staging identity (version -T or T-prefixed
-- addon name). Publish drops both, marker goes dark.
function ITCH.IsTestBuild()
    return (type(ITCH.VERSION) == "string"
            and ITCH.VERSION:sub(-2) == "-T")
        or (type(ADDON_NAME) == "string"
            and ADDON_NAME:sub(1, 1) == "T")
end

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
        version = "1.0.1",
        lines = {
            "Talent and Legacy tooltips now explain every talent, pointed or not, with what the next rank gives.",
            "About page addresses are now click-to-copy gold boxes, and the family list is current.",
            "Search reads descriptions too: type what a talent does — mana, threat, rested — and every talent whose effect mentions it lights up, not just ones with the word in their name.",
        },
    },
    {
        version = "1.0.0",
        lines = {
            "Published December 25, 2026",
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
        if ITCH.IsTestBuild() and DEFAULT_CHAT_FRAME then
            DEFAULT_CHAT_FRAME:AddMessage(
                "|cffffd200TEST BUILD RUNNING: ITCH "
                .. ITCH.VERSION .. "|r")
        end
        CheckWhatsNew()
        if ITCH.Minimap then ITCH.Minimap.ApplyVisibility() end
    end
end)

ITCH.Core = {
    CheckWhatsNew = CheckWhatsNew,
}

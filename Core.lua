-- Ideal Talent Comparison Helper (ITCH) — Core.lua
-- Namespace, small utilities, event bootstrap, slash commands.
--
-- FOUNDATION BUILD (v0.1.1): bones only. Ideal visual polish (fonts,
-- buttons, spacing) is a deliberate FINAL pass — do not add it here.
--
-- Architecture rules for every future builder:
--   * Adapter.lua is the ONLY file allowed to touch the game API
--     (pattern stolen from Legacy Swap's Adapter.lua — see
--     ~/workspace/legacy-peer-code/CODE-REVIEW.md).
--   * Every client call goes through a pcall wrapper (MYTalent habit).
--   * A suite pass is logic evidence only, never in-game evidence
--     (see ~/workspace/custom-skills/wow_forever_addon_live_verification).

local ADDON_NAME = ...

ITCH = ITCH or {}
ITCH.NAME = ADDON_NAME
ITCH.VERSION = "0.1.1"

-- ---------------------------------------------------------------------------
-- Utilities
-- ---------------------------------------------------------------------------

-- pcall wrapper used for every client call outside Adapter's own helpers.
-- Returns ok, result... — callers must treat ok==false as "unknown", never
-- as "zero" (Talented's rule: incomplete data is never silently zero).
function ITCH.SafeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    return pcall(fn, ...)
end

-- Forever can hand addons sealed/secret values that throw when compared,
-- added or indexed. Guard before touching any client-sourced value.
-- TODO-PROBE: issecretvalue availability/name on the Forever client.
function ITCH.IsSealed(value)
    if type(issecretvalue) == "function" then
        local ok, sealed = pcall(issecretvalue, value)
        if ok then return sealed == true end
    end
    return false
end

-- Chat output. While ITCH is in testing builds, route to the chat frame
-- named "Test" when it exists (standing Ideal-family convention,
-- 2026-11-27), falling back to the default frame. Release builds revert
-- to the default frame only.
function ITCH.Print(msg)
    local frame = DEFAULT_CHAT_FRAME
    for i = 1, NUM_CHAT_WINDOWS or 0 do
        local f = _G["ChatFrame" .. i]
        if f and f.GetName and FCF_GetChatWindowInfo then
            local name = FCF_GetChatWindowInfo(i)
            if name == "Test" then frame = f break end
        end
    end
    if frame then frame:AddMessage("|cff33ff99ITCH:|r " .. tostring(msg)) end
end

-- ---------------------------------------------------------------------------
-- Bootstrap
-- ---------------------------------------------------------------------------

local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        ITCH.Store.Init()          -- SavedVariables schema + migrations
        ITCH.Adapter.Probe()       -- record which client calls exist (SavedVariables diag)
    elseif event == "PLAYER_LOGIN" then
        ITCH.UI.Build()            -- window skeleton (hidden until opened)
        ITCH.Minimap.Build()       -- minimap button + LibDataBroker feed
        ITCH.Guide.OnLogin()       -- restore lock/Auto state for this char + spec group
        ITCH.Print("loaded. /itch to open.")
    end
end)

SLASH_ITCH1 = "/itch"
SlashCmdList["ITCH"] = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "legacy" then
        ITCH.UI.Show("legacy")
    elseif msg == "talents" or msg == "" then
        ITCH.UI.Show("talents")
    else
        ITCH.Print("Usage: /itch | /itch legacy")
    end
end

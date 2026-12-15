-- Ideal Talent Comparison Helper — Titan.lua
-- The Titan Panel / LibDataBroker launcher feed lives in its own file
-- (family rule, 2026-12-15): if a fault has nothing to do with Titan,
-- it is not in this file — and if it does, this is exactly the file.
-- The file still loads with the addon at login like every other file;
-- the separation is organisation, not loading. It is NOT a
-- load-on-demand companion addon.
--
-- Self-guarded: the feed registers only when a broker library is
-- already present (Titan Panel provides one); absent = silent, and
-- no code path runs. The feed reads no game state of its own — text,
-- tooltip and clicks pull from the addon's core namespace.
-- No game-state logic lives here; Adapter.lua is the only file that
-- reads the client's trait data, and Store.lua owns every
-- SavedVariable.

local ADDON_NAME, ITCH = ...

-- ---------------------------------------------------------------------------
-- Titan / LibDataBroker launcher feed. The feed is a launcher: the
-- object keeps the full addon name, the bar shows the short name (the
-- standing Titan-button exception), and a single click opens the
-- window.
-- ---------------------------------------------------------------------------
local function RegisterBrokerFeed()
    -- LibStub is a callable TABLE on the client, not a function
    -- (IGOLD's note) — accepting only functions would skip the feed
    -- entirely.
    if type(LibStub) ~= "function" and type(LibStub) ~= "table" then return end
    local ok, LDB = pcall(LibStub, "LibDataBroker-1.1", true)
    if not ok or not LDB or not LDB.NewDataObject then return end
    if LDB:GetDataObjectByName(ITCH.NAME) then return end
    LDB:NewDataObject(ITCH.NAME, {
        type = "launcher",
        -- TitanLDB looks the plugin's .toc metadata (Version, Notes)
        -- up under tocname or the object name; the object name is the
        -- full display name, not the folder name, so without tocname
        -- every lookup misses (IGOLD's proven fix).
        tocname = ADDON_NAME,
        text = ITCH.SHORT,
        label = ITCH.SHORT,
        icon = "Interface\\Icons\\INV_Misc_Book_09",
        OnClick = function() ITCH.UI.Toggle("talents") end,
        OnTooltipShow = function(tooltip)
            -- Mirror rule (2026-12-14): both button tooltips open
            -- with the short name + the .toc version.
            tooltip:AddLine(ITCH.SHORT .. " " .. ITCH.VERSION)
            tooltip:AddLine("Click: open the addon window.", 1, 1, 1)
        end,
    })
end

-- Titan couples the bar label and the plugin-list name (AGENTS.md,
-- 2026-12-14): TitanLDB copies the LDB label into the plugin
-- registry's menuText (TitanLDB.lua:481) and the bar reads the same
-- label, so the short bar label would leak into Titan's plugin list.
-- Titan reads menuText live when it builds the list (Titan.lua:1977),
-- and the registry table on the Titan button frame IS Titan's plugin
-- record — so a guarded post-registration write of the full name
-- there, from PLAYER_ENTERING_WORLD (after Titan has registered the
-- plugin), separates the list from the bar without touching the bar.
-- Guarded: no Titan button, no write, no error.
local function FixTitanPluginListName()
    local button = _G["TitanPanel" .. ITCH.NAME .. "Button"]
    if not button or type(button.registry) ~= "table" then return end
    button.registry.menuText = ITCH.NAME
    button.registry.menuText_NC = ITCH.NAME
end

-- ---------------------------------------------------------------------------
-- Events — the same timing the feed had when it lived in Core.lua:
-- registration on PLAYER_LOGIN, the plugin-list fix on
-- PLAYER_ENTERING_WORLD.
-- ---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        RegisterBrokerFeed()
    elseif event == "PLAYER_ENTERING_WORLD" then
        FixTitanPluginListName()
    end
end)

ITCH.Titan = {
    RegisterBrokerFeed = RegisterBrokerFeed,
    FixTitanPluginListName = FixTitanPluginListName,
}

-- Ideal Talent Comparison Helper — Core.lua
-- Namespace, version, chat output, slash command, first-login What's New
-- line, and the Titan/LibDataBroker launcher feed registration.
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
-- What's New — one chat line on the first login after an update, once per
-- revision, account-wide. Fresh installs are silent: the very first run
-- records the current version as already seen.
-- ---------------------------------------------------------------------------
ITCH.WHATS_NEW = {
    {
        version = "1.0.3",
        lines = {
            "Under the hood: ITCH now keeps a small diagnostic log in test builds so problems are easier to track down. It notes only things that go wrong — a value the game won't let ITCH read, a link ITCH has to refuse — never your builds or anything you type, and it stays in ITCH's own saved data. Nothing about how ITCH looks or works changes.",
        },
    },
    {
        version = "1.0.2",
        lines = {
            "Wowhead Forever links work again: links copied from the current Wowhead calculator were being refused, and links ITCH exported were missing the marker those links carry — both now use the real link shape. Mobalytics links are checked strictly end to end, so a half-copied link is refused with an explanation instead of importing half a build, and the game's own build strings from older versions read correctly.",
            "Titan Panel: the bar button now shows the short name ITCH (Titan's plugin list still shows the full name), and both button tooltips — Titan and minimap — open with ITCH and the version. The AddOns list now shows the coloured Ideal seal. Nothing about your saved builds changes.",
        },
    },
    {
        version = "1.0.1",
        lines = {
            "Fixed a crash that stopped the window opening at all in 1.0.0: the window, its panels and its popup were missing a frame template the client requires before it will draw their backgrounds. All three now carry it, and the test bench checks for this class of mistake. Nothing else changed.",
        },
    },
    {
        version = "1.0.0",
        lines = {
            "Complete rewrite. The Talents tab now shows your real tree in two panels: your live build beside a free-planning sandbox (no point limit — plan any build, the tree's own rules still apply), with a plain-English summary under each panel and a gain / loss / changed comparison between them.",
            "Lock a build as a guide and ITCH shows your progress toward it and names the next point; a level slider shows which guide talents a character of a given level would have reached.",
            "Import and export on both tabs: Wowhead Forever, Icy Veins and Mobalytics links, the game's own build string, and ITCH's own string. Builds can be saved per class.",
            "New Legacy tab: your three Legacy trees in the same two-panel shape, with a free-planning sandbox, summaries, and comparison. Effect lines for Legacy perks are being catalogued — anything not yet verified says so instead of guessing.",
            "Minimap button (the game's talents icon) opens the window; it can be hidden from the tick box at the bottom of the window, and /itch always brings the window back.",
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
        db.whatsNewSeen[ITCH.VERSION] = true
        ITCH.Print("Updated to " .. ITCH.VERSION ..
            " — see the What's New tab in the /itch window for what changed.")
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
-- Titan / LibDataBroker launcher feed. Registered only when a broker
-- library is already present (Titan Panel provides one); absent = silent.
-- The feed is a launcher: the object keeps the full addon name, the bar
-- shows the short name (the standing Titan-button exception), and a
-- single click opens the window.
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
-- Events
-- ---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        ITCH.Store.Init()
    elseif event == "PLAYER_LOGIN" then
        CheckWhatsNew()
        RegisterBrokerFeed()
        if ITCH.Minimap then ITCH.Minimap.ApplyVisibility() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        FixTitanPluginListName()
    end
end)

ITCH.Core = {
    CheckWhatsNew = CheckWhatsNew,
    RegisterBrokerFeed = RegisterBrokerFeed,
    FixTitanPluginListName = FixTitanPluginListName,
}

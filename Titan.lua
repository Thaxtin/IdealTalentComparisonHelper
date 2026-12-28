-- Ideal Talent Comparison Helper — Titan.lua
-- The Titan Panel / LibDataBroker feed lives in its own file (family
-- rule, 2026-12-15): if a fault has nothing to do with Titan, it is
-- not in this file — and if it does, this is exactly the file. The
-- file still loads with the addon at login like every other file;
-- the separation is organisation, not loading. It is NOT a
-- load-on-demand companion addon.
--
-- Self-guarded: the feed registers only when a broker library is
-- already present (Titan Panel provides one); absent = silent, and
-- no code path runs. Adapter.lua is the only file that reads the
-- client's trait data, and Store.lua owns every SavedVariable —
-- the settings this file keeps (Store "titan") say what the feed
-- shows, nothing more.
--
-- 1.0.26 (FIX-1026 item 4, Thaxtin's ruling 2026-12-20: the old
-- menu was "way over complicated way too many clicks"): the
-- hand-built dropdown, the click-assignment machinery, the
-- middle-click action and the hand-rolled bar controls are
-- DELETED. Clicks are fixed family-wide (SOP §17): left toggles
-- the panel, right opens Titan's own standard menu, middle is
-- unbound. The sole ITCH entry riding on Titan's menu is
-- "Open the Legacy tab".
--
-- Mechanism (read at Titan's source before building, peer plumbing
-- first): ITCH registers as an LDB data source, and TitanLDB
-- builds its registry WITHOUT a menuTextFunction — but the
-- registry is the live table on the Titan button frame, and
-- Titan's menu builder (TitanMenu.lua TitanRightClickMenu_OnLoad)
-- reads registry.menuTextFunction at open time. So ITCH writes
-- its prepare function into the registry post-registration, the
-- same guarded write FixTitanPluginListName already makes for
-- menuText (proven live since 1.0.2), and right click calls
-- TitanPanelRightClickMenu_Toggle(frame) — IMOB's shipped
-- pattern. The prepare builds the menu from Titan's own helper
-- kit: AddTitle, AddCommand for the one ITCH entry, then
-- AddControlVars for Titan's standard block whole (separator,
-- Show Icon, Show Label Text, Show Plugin Text, Display on
-- Right Side, spacer, Hide — built from the registry's
-- controlVariables, which TitanLDB sets). LDB carries the
-- delegation; no brief amendment needed.
--
-- Bar content/display settings (Store "titan": content/show/spec):
-- content/show stay frozen at stored values; spec unfroze
-- 1.0.30 by Thaxtin's direction — the readout ticks in both
-- right-click menus write it (SetReadout below). The stored
-- clicks table is left in the save untouched and unread.

local ADDON_NAME, ITCH = ...

-- Diagnostic notes (Log.lua, test builds), reached through this
-- nil-guarded local like every other call site: with Log.lua removed
-- (the shipping-build shape) a note silently does nothing.
local function Note(kind, detail)
    local L = ITCH.Log
    if L then L.Note(kind, detail) end
end

-- ---------------------------------------------------------------------------
-- Settings (Store key "titan"; defaults mirror Store.lua's DEFAULTS).
-- Read here; spec written only by SetReadout (1.0.30).
-- ---------------------------------------------------------------------------
local function Settings()
    local s = ITCH.Store and ITCH.Store.GetSetting("titan")
    if type(s) ~= "table" then
        return { content = "talents", show = "both", spec = "specsplit" }
    end
    return {
        content = s.content or "talents",
        show = s.show or "both",
        spec = s.spec or "specsplit",
    }
end

-- ---------------------------------------------------------------------------
-- Bar content. A segment is one build written the spec way:
-- dominant tree + per-tree split ("Demonology 11/15/0"), the name
-- alone, the numbers alone, or nothing — and nothing at all for a
-- build with no points placed (there is no spec to name yet).
-- ---------------------------------------------------------------------------
local function FormatSegment(build, catalog, specFormat)
    if not build or not catalog or specFormat == "neither" then return "" end
    if ITCH.Model.PointsPlaced(build) <= 0 then return "" end
    local split, names = ITCH.Model.Split(build, catalog)
    local bestGi, best = 1, -1
    local digits = {}
    for gi in ipairs(catalog.groups) do
        digits[#digits + 1] = tostring(split[gi])
        if split[gi] > best then best, bestGi = split[gi], gi end
    end
    if specFormat == "spec" then return names[bestGi] or "" end
    if specFormat == "numbers" then return table.concat(digits, "/") end
    return (names[bestGi] or "") .. " " .. table.concat(digits, "/")
end

-- ComposeDisplay(settings, talentSegment, legacySegment) -> label, text
-- The label is the short name or nothing; the text is the chosen
-- content. "Icon only" empties both (Titan draws the icon itself);
-- "text only" empties the label and ApplyDisplay hides the icon
-- through Titan's own variable.
local function ComposeDisplay(settings, talentSegment, legacySegment)
    local parts = {}
    if settings.content == "talents" or settings.content == "both" then
        if talentSegment ~= "" then parts[#parts + 1] = talentSegment end
    end
    if settings.content == "legacy" or settings.content == "both" then
        if legacySegment ~= "" then parts[#parts + 1] = legacySegment end
    end
    local text = table.concat(parts, " · ")
    if settings.show == "icon" then return "", "" end
    if settings.show == "text" then return "", text end
    return ITCH.SHORT, text
end

-- The live segments, recomputed by RefreshBar from Adapter reads.
local talentSegment, legacySegment = "", ""

local function FetchSegment(kind, specFormat)
    local fetch = kind == "legacy"
        and ITCH.Adapter.FetchLegacyCatalog or ITCH.Adapter.FetchClassCatalog
    local ok, catalog = pcall(fetch)
    if not ok or not catalog then return "" end
    local build = ITCH.Model.BuildFromCatalog(catalog, "Live")
    return FormatSegment(build, catalog, specFormat)
end

-- ---------------------------------------------------------------------------
-- The feed object and its display
-- ---------------------------------------------------------------------------
local feedObject = nil
local lastAppliedShow = nil

local function TitanPlugins()
    local tg = _G.Titan_G
    return tg and tg.plugins or nil
end

-- Sync Titan's own copy of the feed text (1.0.33, live catch:
-- bar blank on load until the readout option was switched).
-- Titan does not read the LDB object when it draws the button:
-- TitanLDB copies label/text into the plugin registry's
-- LDBVariables at creation and updates that copy only from the
-- LDB attribute-changed callback — and its callback handler
-- (TitanLDBTextUpdate) drops every change that arrives before
-- Titan's PLAYER_ENTERING_WORLD init finishes
-- (Titan_G.InitializedPEW). Our PEW refresh lands in that
-- window, so Titan's copy stays "" while the LDB object holds
-- the segment; LDB then suppresses every later same-value
-- assignment, so the 2/10/60 retries never re-fire the
-- callback and the blank sits until the text genuinely changes
-- (switching the readout option). Titan's own RefreshAll,
-- meant to close this gap, runs before InitializedPEW is set
-- and its updates are dropped by the same guard.
-- So ApplyDisplay also writes Titan's copy directly — the same
-- guarded registry write FixTitanPluginListName already makes
-- for menuText — and asks Titan to redraw, but only when the
-- copy actually differs, so a healthy callback path is never
-- fought and no redraw is wasted. Other broker bars keep
-- reading the LDB object as before.
local function SyncTitanDisplay(label, text)
    local plugins = TitanPlugins()
    if not plugins or type(plugins.Get) ~= "function" then return end
    local ok, plugin = pcall(plugins.Get, ITCH.NAME)
    if not ok or type(plugin) ~= "table" then return end
    local ldb = plugin.LDBVariables
    if type(ldb) ~= "table" then return end
    if ldb.text == text and ldb.label == label then return end
    ldb.text = text
    ldb.label = label
    if type(plugins.UpdateButton) == "function" then
        pcall(plugins.UpdateButton, ITCH.NAME)
    end
end

local function ApplyDisplay()
    if not feedObject then return end
    local s = Settings()
    local label, text = ComposeDisplay(s, talentSegment, legacySegment)
    feedObject.label = label
    feedObject.text = text
    SyncTitanDisplay(label, text)
    -- Text-only mode hides the icon through Titan's own ShowIcon
    -- variable (TitanConfig's Setter makes the same call); every
    -- other mode restores it. Written only when the mode changes
    -- or first applies, so a toggle the user flips in Titan's own
    -- settings between changes is never fought mid-session.
    if s.show ~= lastAppliedShow then
        lastAppliedShow = s.show
        local plugins = TitanPlugins()
        if plugins and plugins.SetVar then
            local ok = pcall(plugins.SetVar, ITCH.NAME, "ShowIcon", s.show ~= "text")
            if not ok then Note("error", "Titan ShowIcon write failed") end
            if ok and plugins.UpdateButton then
                pcall(plugins.UpdateButton, ITCH.NAME)
            end
        end
    end
end

local function RefreshBar()
    local s = Settings()
    talentSegment = FetchSegment("talents", s.spec)
    legacySegment = FetchSegment("legacy", s.spec)
    ApplyDisplay()
end

-- Login-timing retries (1.0.30, live catch: bar read "ITCH:" with
-- blank text while the tooltip — which recomputes on hover — showed
-- the builds fine). The PLAYER_LOGIN / PLAYER_ENTERING_WORLD reads
-- can run before the trait data settles; FetchSegment then returns
-- "" and nothing re-read until TRAIT_CONFIG_UPDATED, so the blank
-- could sit all session. Delayed re-reads at 2 / 10 / 60 seconds
-- (the panel's own pre-read already waits 2) cover the settle
-- window; RefreshBar is idempotent, so a retry that finds the same
-- segments rewrites the same text. Armed once per entering-world:
-- zoning re-arms, but retries never stack.
local retriesArmed = false
local function ScheduleRefreshRetries()
    if retriesArmed then return end
    if not (C_Timer and type(C_Timer.After) == "function") then return end
    retriesArmed = true
    C_Timer.After(2, RefreshBar)
    C_Timer.After(10, RefreshBar)
    C_Timer.After(60, function()
        retriesArmed = false
        RefreshBar()
    end)
end

-- ---------------------------------------------------------------------------
-- Button tooltips (SOP §19, 1.0.26): ONE skeleton, ONE shared
-- composer, mirrored information block on both buttons. Header is
-- acronym + version from the .toc; the information block is the
-- live talent segment and the Legacy segment (label-and-value,
-- live numbers — an empty segment simply does not show, never a
-- static line); the click lines are the caller's exact words.
-- Minimap.lua calls this with its own click lines, so the block
-- is identical by construction.
-- ---------------------------------------------------------------------------
-- Embedded colour codes ride inside the shared lines (family
-- tooltip identity, 2026-12-24): header gold, information cream,
-- click lines grey -- so tooltipText-string hosts that never call
-- OnTooltipShow wear the same colours as both buttons.
local TIP_GOLD, TIP_CREAM, TIP_GREY =
    "|cffffd200", "|cffebe6d6", "|cffb3b3b3"
local function TooltipLines(clickLines)
    RefreshBar()
    local lines = { TIP_GOLD .. ITCH.SHORT .. " " .. ITCH.VERSION .. "|r" }
    -- The readout choice governs the tooltip too (Thaxtin,
    -- 2026-12-24: "goes for tool tip too"): Off ("neither") drops
    -- the spec/Legacy information lines on BOTH buttons — this
    -- composer is shared — leaving header + click lines. The
    -- segments are already "" under "neither" (FormatSegment), so
    -- this is belt to that brace: the rule reads here, not only
    -- in the formatter.
    local readoutOff = Settings().spec == "neither"
    if not readoutOff and talentSegment ~= "" then
        lines[#lines + 1] = TIP_CREAM .. talentSegment .. "|r"
    end
    if not readoutOff and legacySegment ~= "" then
        lines[#lines + 1] = TIP_CREAM .. "Legacy: " .. legacySegment .. "|r"
    end
    for _, line in ipairs(clickLines or {}) do
        lines[#lines + 1] = TIP_GREY .. line .. "|r"
    end
    return lines
end

-- ---------------------------------------------------------------------------
-- Titan's standard menu, delegated whole (see the header note for
-- the mechanism). The prepare function Titan calls at open time:
-- title, the sole ITCH entry, then Titan's own block.
-- ---------------------------------------------------------------------------
-- Bar readout choice (Thaxtin, 2026-12-24: "if your going to put
-- the numbers you should have an option to do so in right clk
-- menu", simplified by him to three: "spec with and without
-- numbers or off"). This unfreezes the Store "titan" spec setting
-- by his direction; content/show stay as stored. The same choice
-- governs the tooltip information lines (TooltipLines above).
-- Titan-only entries: the minimap stays menu-less under the §17
-- empty-menu exception, as "Open the Legacy tab" already does.
local READOUT_CHOICES = {
    { spec = "specsplit", text = "Spec with numbers" },
    { spec = "spec", text = "Spec without numbers" },
    { spec = "neither", text = "Off" },
}

local function SetReadout(spec)
    local s = ITCH.Store and ITCH.Store.GetSetting("titan")
    if type(s) ~= "table" then
        s = { content = "talents", show = "both" }
    end
    s.spec = spec
    if ITCH.Store then ITCH.Store.SetSetting("titan", s) end
    RefreshBar()
end

local function PrepareMenu()
    if type(_G.TitanPanelRightClickMenu_AddTitle) == "function" then
        _G.TitanPanelRightClickMenu_AddTitle("|cffffd200" .. ITCH.NAME .. "|r")
    end
    if type(_G.TitanPanelRightClickMenu_AddCommand) == "function" then
        _G.TitanPanelRightClickMenu_AddCommand("|cffebe6d6Open the Legacy tab|r", "legacy",
            function() ITCH.UI.Toggle("legacy") end)
    end
    -- Readout ticks through Titan's raw-button route (IDLE/IMOB
    -- shipped shape): cream entry text, tick on the current
    -- choice. A stored legacy "numbers" value ticks none of the
    -- three until the player picks one.
    if type(_G.TitanPanelRightClickMenu_AddButton) == "function" then
        local current = Settings().spec
        for _, choice in ipairs(READOUT_CHOICES) do
            local info = {}
            info.text = "|cffebe6d6" .. choice.text .. "|r"
            info.checked = current == choice.spec
            local spec = choice.spec
            info.func = function() SetReadout(spec) end
            pcall(_G.TitanPanelRightClickMenu_AddButton, info)
        end
    end
    if type(_G.TitanPanelRightClickMenu_AddControlVars) == "function" then
        _G.TitanPanelRightClickMenu_AddControlVars(ITCH.NAME)
    end
end

local function OpenTitanMenu(frame)
    if not frame or type(_G.TitanPanelRightClickMenu_Toggle) ~= "function" then
        return false
    end
    -- The registry write, repeated here so the menu works even if
    -- the PLAYER_ENTERING_WORLD fix ran before Titan registered
    -- the plugin (the write is idempotent).
    if type(frame.registry) == "table" then
        frame.registry.menuTextFunction = PrepareMenu
    end
    -- Hide the hover tooltips first so the menu opens in front
    -- (IMOB's shipped pattern).
    if _G.TitanPanelTooltip and _G.TitanPanelTooltip.Hide then
        pcall(_G.TitanPanelTooltip.Hide, _G.TitanPanelTooltip)
    end
    if _G.GameTooltip and _G.GameTooltip.Hide then
        pcall(_G.GameTooltip.Hide, _G.GameTooltip)
    end
    local ok = pcall(_G.TitanPanelRightClickMenu_Toggle, frame)
    -- Solid black deliberately (Thaxtin 2026-12-24): our menu
    -- entries on the family black, same as minimap; dress scoped
    -- + restored on hide via Minimap's shared route. LDB feed
    -- kept for other broker bars; one Titan button, no duplicate.
    if ok and ITCH.Minimap and ITCH.Minimap.DressMenuBackdrop then
        ITCH.Minimap.DressMenuBackdrop()
    end
    if not ok then Note("error", "Titan menu toggle failed") end
    return ok
end

-- ---------------------------------------------------------------------------
-- Clicks — fixed map (SOP §17): left toggles the panel (the same
-- toggle as the minimap button), right is Titan's menu, middle
-- is unbound (§19: not used by default; ITCH has no necessity
-- case). Returns the action name for the suite's pin.
-- ---------------------------------------------------------------------------
local function HandleClick(button, frame)
    if button == "LeftButton" then
        ITCH.UI.Toggle("talents")
        return "window"
    elseif button == "RightButton" then
        OpenTitanMenu(frame)
        return "menu"
    end
    return "none"
end

-- ---------------------------------------------------------------------------
-- The family category "Ideal" (1.0.9; mechanism proven by IGOLD's
-- pilot, v0.3.3, live-proven 2026-12-19). Titan's plugin menu files
-- a plugin under a heading only when its category matches an entry
-- in TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY, with the heading text
-- read from the same index of the menu-categories list — and that
-- display list is NOT a global: it is a field of Titan's AceLocale
-- locale table, reached via LibStub("AceLocale-3.0"):GetLocale(
-- TITAN_ID, true), the route Titan's own TitanGlobal.lua documents.
-- (The pilot's first build read a bare global for it, got nil, and
-- its COUPLED guard aborted before either insert — "Ideal" never
-- became a heading and the plugin appeared nowhere in the menu.)
-- So: two INDEPENDENT guarded inserts, each insert-only-if-absent,
-- each under its own guard — either route missing skips only its
-- own insert. The registry category itself resolves in TitanLDB
-- as (the .toc X-Category, mapped) OR the LDB object's category
-- field OR "General" — ITCH's .toc carries no X-Category, so the
-- object's category = "Ideal" below is what files it; these
-- inserts give that category a heading to file under. No saved
-- state: the not-already-present check IS the one-time rule (a
-- sibling Ideal addon may have inserted it first, and a /reload
-- must never duplicate it).
-- ---------------------------------------------------------------------------
local function EnsureIdealCategory()
    -- (a) The internal category list: a plain Titan global.
    local cats = _G.TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY
    if type(cats) == "table" then
        local present = false
        for _, c in ipairs(cats) do
            if c == "Ideal" then present = true break end
        end
        if not present then table.insert(cats, "Ideal") end
    end
    -- (b) The display list: a field of Titan's AceLocale locale
    -- table, reached by Titan's documented route. LibStub on this
    -- client is a callable table, so the lookup goes through pcall
    -- exactly as the LibDataBroker lookup below does; silent (true)
    -- so a missing AceLocale yields nil, not an error.
    if type(LibStub) == "function" or type(LibStub) == "table" then
        local okLoc, AceLocale = pcall(LibStub, "AceLocale-3.0", true)
        if okLoc and AceLocale and type(AceLocale.GetLocale) == "function" then
            local okLocale, locale = pcall(AceLocale.GetLocale, AceLocale,
                _G.TITAN_ID or "Titan", true)
            if okLocale and type(locale) == "table" then
                local menu = locale["TITAN_PANEL_MENU_CATEGORIES"]
                if type(menu) == "table" then
                    local present = false
                    for _, c in ipairs(menu) do
                        if c == "Ideal" then present = true break end
                    end
                    if not present then table.insert(menu, "Ideal") end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Registration. The object keeps the full addon name, the bar shows
-- the short name in its label (the standing Titan-button exception),
-- and the plugin list keeps the full name via the fix below.
-- ---------------------------------------------------------------------------
local function RegisterBrokerFeed()
    -- LibStub is a callable TABLE on the client, not a function
    -- (IGOLD's note) — accepting only functions would skip the feed
    -- entirely.
    if type(LibStub) ~= "function" and type(LibStub) ~= "table" then return end
    local ok, LDB = pcall(LibStub, "LibDataBroker-1.1", true)
    if not ok or not LDB or not LDB.NewDataObject then return end
    -- The category inserts land BEFORE the object is registered, so
    -- the "Ideal" heading exists by the time Titan files the plugin
    -- under it.
    EnsureIdealCategory()
    if LDB:GetDataObjectByName(ITCH.NAME) then return end
    local label, text = ComposeDisplay(Settings(), "", "")
    feedObject = LDB:NewDataObject(ITCH.NAME, {
        type = "data source",
        -- TitanLDB resolves the registry category as (the .toc
        -- X-Category, mapped) OR this field OR "General". The .toc
        -- carries no X-Category, so this field files the plugin
        -- under the "Ideal" heading EnsureIdealCategory adds.
        category = "Ideal",
        -- TitanLDB looks the plugin's .toc metadata (Version, Notes)
        -- up under tocname or the object name; the object name is the
        -- full display name, not the folder name, so without tocname
        -- every lookup misses (IGOLD's proven fix).
        tocname = ADDON_NAME,
        text = text,
        label = label,
        icon = "Interface\\Icons\\INV_Misc_Book_09",
        OnClick = function(frame, button) HandleClick(button, frame) end,
        OnTooltipShow = function(tooltip)
            -- SOP §19 skeleton via the shared composer; Titan's
            -- click lines, exact words. No drag line — Titan's
            -- lock setting can disable dragging, and a line must
            -- not promise what settings may have switched off.
            local lines = TooltipLines({
                "Left click: toggle panel",
                "Right click: Options",
            })
            for _, line in ipairs(lines) do
                tooltip:AddLine(line)
            end
        end,
    })
    RefreshBar()
end

-- Titan couples the bar label and the plugin-list name (AGENTS.md,
-- 2026-12-14): TitanLDB copies the LDB label into the plugin
-- registry's menuText (TitanLDB.lua) and the bar reads the same
-- label, so the short bar label would leak into Titan's plugin list.
-- Titan reads menuText live when it builds the list, and the
-- registry table on the Titan button frame IS Titan's plugin
-- record — so a guarded post-registration write of the full name
-- there, from PLAYER_ENTERING_WORLD (after Titan has registered
-- the plugin), separates the list from the bar without touching
-- the bar. Guarded: no Titan button, no write, no error.
-- 1.0.26: the same write seats registry.menuTextFunction, the
-- prepare Titan's menu builder reads at open time (TitanLDB
-- builds the registry without one).
local function FixTitanPluginListName()
    local button = _G["TitanPanel" .. ITCH.NAME .. "Button"]
    if not button or type(button.registry) ~= "table" then return end
    button.registry.menuText = ITCH.NAME
    button.registry.menuText_NC = ITCH.NAME
    button.registry.menuTextFunction = PrepareMenu
    -- (SOP section 27) Red T badge on the Titan icon, T
    -- staging identity only (copied from IRS Titan.lua);
    -- once only, this fix can run again.
    if ITCH.IsTestBuild and ITCH.IsTestBuild()
            and not button.testBadge
            and type(button.CreateFontString) == "function" then
        local badge = button:CreateFontString(nil,
            "OVERLAY", "GameFontNormalLarge")
        badge:SetPoint("BOTTOMLEFT", button,
            "BOTTOMLEFT", 10, -2)
        badge:SetText("|cffff0000T|r")
        button.testBadge = badge
    end
end

-- ---------------------------------------------------------------------------
-- Events: registration on PLAYER_LOGIN, the plugin-list fix and the
-- first full display on PLAYER_ENTERING_WORLD, and a bar refresh
-- whenever a trait config is committed (talents or Legacy — the
-- bar's numbers are read fresh from the committed state, never
-- carried by the event).
-- ---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("TRAIT_CONFIG_UPDATED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        RegisterBrokerFeed()
    elseif event == "PLAYER_ENTERING_WORLD" then
        FixTitanPluginListName()
        RefreshBar()
        ScheduleRefreshRetries()
    elseif event == "TRAIT_CONFIG_UPDATED" then
        RefreshBar()
    end
end)

ITCH.Titan = {
    RegisterBrokerFeed = RegisterBrokerFeed,
    EnsureIdealCategory = EnsureIdealCategory,
    FixTitanPluginListName = FixTitanPluginListName,
    Settings = Settings,
    FormatSegment = FormatSegment,
    ComposeDisplay = ComposeDisplay,
    HandleClick = HandleClick,
    PrepareMenu = PrepareMenu,
    OpenTitanMenu = OpenTitanMenu,
    TooltipLines = TooltipLines,
    RefreshBar = RefreshBar,
    ScheduleRefreshRetries = ScheduleRefreshRetries,
    SyncTitanDisplay = SyncTitanDisplay,
    SetReadout = SetReadout,
    ReadoutChoices = READOUT_CHOICES,
    GetFeedObject = function() return feedObject end,
    GetSegments = function() return talentSegment, legacySegment end,
}

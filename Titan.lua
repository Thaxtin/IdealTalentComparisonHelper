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
-- shows and what its clicks do, nothing more.
--
-- 1.0.7 — the display and settings design (scope ledger L53, settled
-- 2026-12-02, built 2026-12-18). The mechanisms below were read in
-- Titan Panel's own source before a line was designed (the copy on
-- file in the family's peer sweep):
--   * The feed is a broker DATA SOURCE, not a launcher: TitanLDB
--     shows a data source's text on the bar and never a launcher's
--     (its registry forces ShowRegularText off for launchers).
--     The bar text is Titan's label + text pair: the label carries
--     the short name (the standing Titan-button exception) and the
--     text carries ITCH's content; Titan's plugin list still gets
--     the full name via the menuText fix below.
--   * Clicks: TitanLDB creates the button registering left/right
--     clicks only, but Titan's registration routine
--     (Titan_G.plugins.AddMouseScripts, run for every plugin,
--     LDB ones included) re-registers left/right/MIDDLE, and
--     TitanLDB's OnClick passthrough forwards whatever button
--     arrives — so all three clicks reach the feed's OnClick.
--   * Titan builds every plugin a section inside its own settings
--     (TitanConfig's per-plugin group under "Titan Panel Addon
--     Control": Show, Show Icon, Show Label Text, Show Regular
--     Text, Right Side). Those toggles are Titan's and stay
--     Titan's — ITCH reads/flips them through Titan's own calls
--     (Titan_G.plugins.GetVar / SwapButtonSide /
--     Titan_G.bars.RemovePlugin, the same calls Titan's settings
--     page makes) and never keeps a private copy. ITCH's own
--     choices (bar content, spec format, click assignment) have
--     no hook into Titan's settings page, so they live in ITCH's
--     dropdown menu on the button itself.
--   * Middle-click (default) opens Titan's settings at ITCH's own
--     page: AceConfigDialog:Open("Titan Panel Addon Control",
--     <plugin id>) — a string second argument is the first element
--     of the options path (AceConfigDialog-3.0's own contract),
--     and Titan itself opens its sub-pages the same way. If the
--     deep link fails, Titan's settings open at the top instead;
--     if Titan isn't there at all, ITCH's menu opens.

local ADDON_NAME, ITCH = ...

-- Diagnostic notes (Log.lua, test builds), reached through this
-- nil-guarded local like every other call site: with Log.lua removed
-- (the shipping-build shape) a note silently does nothing.
local function Note(kind, detail)
    local L = ITCH.Log
    if L then L.Note(kind, detail) end
end

-- ---------------------------------------------------------------------------
-- Settings (Store key "titan"; defaults mirror Store.lua's DEFAULTS)
-- ---------------------------------------------------------------------------
local DEFAULT_CLICKS = {
    LeftButton = "window",
    RightButton = "menu",
    MiddleButton = "settings",
}

local function Settings()
    local s = ITCH.Store and ITCH.Store.GetSetting("titan")
    if type(s) ~= "table" then
        return {
            content = "talents", show = "both", spec = "specsplit",
            clicks = {
                LeftButton = DEFAULT_CLICKS.LeftButton,
                RightButton = DEFAULT_CLICKS.RightButton,
                MiddleButton = DEFAULT_CLICKS.MiddleButton,
            },
        }
    end
    -- Fill any missing piece (an older save, a hand-edited one) from
    -- the defaults so readers never index a hole.
    local clicks = type(s.clicks) == "table" and s.clicks or {}
    return {
        content = s.content or "talents",
        show = s.show or "both",
        spec = s.spec or "specsplit",
        clicks = {
            LeftButton = clicks.LeftButton or DEFAULT_CLICKS.LeftButton,
            RightButton = clicks.RightButton or DEFAULT_CLICKS.RightButton,
            MiddleButton = clicks.MiddleButton or DEFAULT_CLICKS.MiddleButton,
        },
    }
end

local function SetTitan(key, value)
    local cur = ITCH.Store and ITCH.Store.GetSetting("titan")
    if type(cur) ~= "table" then return end
    cur[key] = value
end

local function SetClick(button, action)
    local cur = ITCH.Store and ITCH.Store.GetSetting("titan")
    if type(cur) ~= "table" then return end
    if type(cur.clicks) ~= "table" then cur.clicks = {} end
    cur.clicks[button] = action
end

-- Click actions. Defaults (2026-12-05 correction respected): no
-- click opens a different tab by default — the plain click opens
-- the window; opening the Legacy tab is the user's own reassignment.
local ACTIONS = {
    window = { menu = "Open the window", hint = "open the window" },
    legacy = { menu = "Open the Legacy tab", hint = "open the Legacy tab" },
    menu = { menu = "ITCH Titan settings", hint = "ITCH Titan settings" },
    settings = { menu = "Titan Panel settings (ITCH's page)",
                 hint = "Titan Panel settings for ITCH" },
    none = { menu = "Nothing", hint = nil },
}
local ACTION_ORDER = { "window", "legacy", "menu", "settings", "none" }
local BUTTONS = { "LeftButton", "RightButton", "MiddleButton" }
local BUTTON_LABEL = {
    LeftButton = "Left click", RightButton = "Right click",
    MiddleButton = "Middle click",
}

local function ActionFor(settings, button)
    local a = settings.clicks[button]
    if not a or not ACTIONS[a] then return "window" end
    return a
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
-- Titan's own per-plugin variables, through Titan's own calls (the
-- same ones Titan's settings page makes). All guarded: no Titan, no
-- call, no error — and nothing is stored in ITCH's save, so Titan's
-- settings and ITCH's can never disagree about whose copy wins.
-- ---------------------------------------------------------------------------
local function TitanPlugins()
    local tg = _G.Titan_G
    return tg and tg.plugins or nil
end

local function RightSide()
    local plugins = TitanPlugins()
    if not plugins or not plugins.GetVar then return nil end
    local ok, v = pcall(plugins.GetVar, ITCH.NAME, "DisplayOnRightSide")
    if not ok then return nil end
    return v and true or false
end

local function ToggleRightSide()
    local plugins = TitanPlugins()
    if not plugins or not plugins.SwapButtonSide then return end
    local ok = pcall(plugins.SwapButtonSide, ITCH.NAME)
    if not ok then Note("error", "Titan right-side swap failed") end
end

local function CanHide()
    local tg = _G.Titan_G
    return tg and tg.bars and tg.bars.RemovePlugin ~= nil
end

local function HideFromBar()
    local tg = _G.Titan_G
    if not tg or not tg.bars or not tg.bars.RemovePlugin then return end
    -- The exact call Titan's own settings page makes for its Show
    -- toggle. The way back is the same page: the plugin's section
    -- stays in Titan's settings whether the button is shown or not.
    local ok = pcall(tg.bars.RemovePlugin, ITCH.NAME)
    if not ok then Note("error", "Titan hide-plugin call failed") end
end

-- ---------------------------------------------------------------------------
-- The feed object and its display
-- ---------------------------------------------------------------------------
local feedObject = nil
local lastAppliedShow = nil

local function ApplyDisplay()
    if not feedObject then return end
    local s = Settings()
    local label, text = ComposeDisplay(s, talentSegment, legacySegment)
    feedObject.label = label
    feedObject.text = text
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

-- ---------------------------------------------------------------------------
-- Titan's settings, opened at ITCH's own page (see the header note
-- for the mechanism). Returns true when Titan's settings opened.
-- ---------------------------------------------------------------------------
local function OpenTitanSettings()
    if type(LibStub) == "function" or type(LibStub) == "table" then
        local ok, dialog = pcall(LibStub, "AceConfigDialog-3.0", true)
        if ok and dialog and dialog.Open then
            if pcall(dialog.Open, dialog, "Titan Panel Addon Control", ITCH.NAME) then
                return true
            end
        end
    end
    local tg = _G.Titan_G
    if tg and tg.config and tg.config.OpenConfig then
        if pcall(tg.config.OpenConfig, "ITCH Titan button") then return true end
    end
    return false
end

-- ---------------------------------------------------------------------------
-- ITCH's own Titan settings menu (a dropdown on the button). The
-- menu's DATA is built by MenuData / MenuClickData and its effects
-- run through ApplyMenuEntry, so the suite can exercise both without
-- a dropdown ever opening; OpenMenu only renders that data.
-- ---------------------------------------------------------------------------
local function MenuData()
    local s = Settings()
    local items = {}
    local function add(entry) items[#items + 1] = entry end
    local function radio(group, value, text)
        add({ kind = "radio", group = group, value = value, text = text,
              checked = s[group] == value })
    end
    add({ kind = "title", text = "Bar shows" })
    radio("content", "talents", "Talent build")
    radio("content", "legacy", "Legacy")
    radio("content", "both", "Talent build and Legacy")
    add({ kind = "title", text = "Shown as" })
    radio("show", "both", "Icon and text")
    radio("show", "icon", "Icon only")
    radio("show", "text", "Text only")
    add({ kind = "title", text = "Spec shows" })
    radio("spec", "specsplit", "Spec name and split (Demonology 11/15/0)")
    radio("spec", "spec", "Spec name only")
    radio("spec", "numbers", "Split numbers only")
    radio("spec", "neither", "Neither")
    add({ kind = "title", text = "Clicks" })
    for _, button in ipairs(BUTTONS) do
        add({ kind = "submenu", text = BUTTON_LABEL[button] .. " does",
              menuList = "clicks:" .. button })
    end
    local rs = RightSide()
    if rs ~= nil then
        add({ kind = "toggle", run = "rightSide",
              text = "Show on the right side of the bar", checked = rs })
    end
    if CanHide() then
        add({ kind = "action", run = "hide", text = "Hide ITCH from the bar" })
    end
    return items
end

local function MenuClickData(button)
    local s = Settings()
    local current = ActionFor(s, button)
    local items = {}
    for _, action in ipairs(ACTION_ORDER) do
        items[#items + 1] = {
            kind = "radio", group = "click", button = button,
            value = action, text = ACTIONS[action].menu,
            checked = current == action,
        }
    end
    return items
end

local function ApplyMenuEntry(entry)
    if entry.kind == "radio" then
        if entry.group == "click" then
            SetClick(entry.button, entry.value)
        elseif entry.group == "content" or entry.group == "show"
            or entry.group == "spec" then
            SetTitan(entry.group, entry.value)
        end
        RefreshBar()
    elseif entry.kind == "toggle" and entry.run == "rightSide" then
        ToggleRightSide()
    elseif entry.kind == "action" and entry.run == "hide" then
        HideFromBar()
    end
end

local menuFrame = nil

local function MenuInit(_, level, menuList)
    local entries
    if level == 2 and type(menuList) == "string" then
        local button = menuList:match("^clicks:(%a+)$")
        entries = button and MenuClickData(button) or {}
    else
        entries = MenuData()
    end
    for _, entry in ipairs(entries) do
        local info = _G.UIDropDownMenu_CreateInfo()
        info.text = entry.text
        info.isTitle = entry.kind == "title" or nil
        info.notCheckable = entry.kind == "title" or entry.kind == "action"
            or entry.kind == "submenu" or nil
        info.checked = entry.checked or nil
        info.keepShownOnClick = entry.kind == "radio"
            or entry.kind == "toggle" or nil
        if entry.kind == "submenu" then
            info.hasArrow = true
            info.menuList = entry.menuList
        elseif entry.kind ~= "title" then
            local captured = entry
            info.func = function() ApplyMenuEntry(captured) end
        end
        _G.UIDropDownMenu_AddButton(info, level)
    end
end

local function OpenMenu(anchorFrame)
    if not (_G.UIDropDownMenu_Initialize and _G.UIDropDownMenu_CreateInfo
        and _G.ToggleDropDownMenu) then
        return false
    end
    if not menuFrame then
        menuFrame = CreateFrame("Frame", "ITCHTitanMenu", UIParent,
            "UIDropDownMenuTemplate")
    end
    _G.UIDropDownMenu_Initialize(menuFrame, MenuInit)
    _G.ToggleDropDownMenu(1, nil, menuFrame, anchorFrame or UIParent, 0, 0)
    return true
end

-- ---------------------------------------------------------------------------
-- Clicks
-- ---------------------------------------------------------------------------
local function HandleClick(button, frame)
    local action = ActionFor(Settings(), button)
    if action == "window" then
        ITCH.UI.Toggle("talents")
    elseif action == "legacy" then
        ITCH.UI.Toggle("legacy")
    elseif action == "menu" then
        OpenMenu(frame)
    elseif action == "settings" then
        if not OpenTitanSettings() then OpenMenu(frame) end
    end
    return action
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
            -- Mirror rule (2026-12-14): both button tooltips open
            -- with the short name + the .toc version.
            tooltip:AddLine(ITCH.SHORT .. " " .. ITCH.VERSION)
            -- The tooltip always carries both builds (the 2026-12-02
            -- design: Legacy lives here even when the bar doesn't
            -- show it), then what the clicks currently do.
            if talentSegment ~= "" then tooltip:AddLine(talentSegment, 1, 1, 1) end
            if legacySegment ~= "" then
                tooltip:AddLine("Legacy: " .. legacySegment, 1, 1, 1)
            end
            local s = Settings()
            for _, button in ipairs(BUTTONS) do
                local a = ACTIONS[ActionFor(s, button)]
                if a and a.hint then
                    tooltip:AddLine(BUTTON_LABEL[button] .. ": " .. a.hint .. ".",
                        0.7, 0.7, 0.7)
                end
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
local function FixTitanPluginListName()
    local button = _G["TitanPanel" .. ITCH.NAME .. "Button"]
    if not button or type(button.registry) ~= "table" then return end
    button.registry.menuText = ITCH.NAME
    button.registry.menuText_NC = ITCH.NAME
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
    ActionFor = ActionFor,
    HandleClick = HandleClick,
    MenuData = MenuData,
    MenuClickData = MenuClickData,
    ApplyMenuEntry = ApplyMenuEntry,
    OpenTitanSettings = OpenTitanSettings,
    RightSide = RightSide,
    RefreshBar = RefreshBar,
    GetFeedObject = function() return feedObject end,
}

-- Ideal Talent Comparison Helper — Minimap.lua
-- The minimap button, on the IRS/IDLE family pattern: exactly one
-- registered click (LeftButtonUp), an OnClick that branches on nothing
-- except the drag guard, the game's own talents icon (never the Ideal
-- seal — house rule), rim dragging with the position saved, and a
-- tooltip on the SOP §19 skeleton (1.0.26): header acronym +
-- version, the mirrored live information block (the shared
-- composer in Titan.lua — identical on both buttons by
-- construction), then the exact click lines. Right click opens
-- the same menu the Titan button carries (Thaxtin, 2026-12-24:
-- "same rt click menu on minimap button" — superseding the §17
-- empty-menu exception for ITCH): Open the Legacy tab + the
-- readout ticks, in family menu dress (black background, cream
-- entries) because this menu is Ideal's own, not Titan-hosted.
-- Hideable from the window's tick box; /itch is the way back in.

local _, ITCH = ...

local Minimap = {}
ITCH.Minimap = Minimap

local button, dragMoved = nil, false

-- Right-click menu entries: the Titan menu's entries, mirrored
-- (§17). Construction on the peer-proven UIDropDownMenu pattern
-- (IDLE/IMOB); checked state reads the store at menu-open time
-- through Titan.lua's Settings, writes go through its SetReadout
-- so both menus and the bar/tooltip can never disagree.
local MENU_CREAM = "|cffebe6d6"
local function AddMenuEntries()
    local info = UIDropDownMenu_CreateInfo()
    info.text = MENU_CREAM .. "Open the Legacy tab|r"
    info.notCheckable = true
    info.func = function() ITCH.UI.Toggle("legacy") end
    UIDropDownMenu_AddButton(info)
    local titan = ITCH.Titan
    if not (titan and titan.ReadoutChoices and titan.SetReadout) then
        return
    end
    local current = titan.Settings and titan.Settings().spec
    for _, choice in ipairs(titan.ReadoutChoices) do
        info = UIDropDownMenu_CreateInfo()
        info.text = MENU_CREAM .. choice.text .. "|r"
        info.checked = current == choice.spec
        local spec = choice.spec
        info.func = function() titan.SetReadout(spec) end
        UIDropDownMenu_AddButton(info)
    end
end
Minimap.AddMenuEntries = AddMenuEntries

local minimapMenu
-- The dress is scoped to OUR menu only (rule 2026-12-24:
-- Titan-hosted menus keep Titan's background, flagged host gap;
-- our own menus solid black, never chase Titan's smoke).
-- DropDownList1 is shared with every dropdown in the client,
-- Titan's included, so the original backdrop colour is captured
-- before first dress and restored when the list hides.
local origBackdropColor = nil
local function RestoreMenuBackdrop()
    local list = _G.DropDownList1
    local backdrop = list and list.MenuBackdrop
    if backdrop and backdrop.SetBackdropColor and origBackdropColor then
        pcall(backdrop.SetBackdropColor, backdrop,
            origBackdropColor[1], origBackdropColor[2],
            origBackdropColor[3], origBackdropColor[4])
    end
end
Minimap.RestoreMenuBackdrop = RestoreMenuBackdrop
-- Solid black dress for OUR menus (minimap + Titan-hosted, Thaxtin
-- 2026-12-24: solid black preferred, deliberate not leaked).
-- Capture original, restore on hide, so other dropdowns keep theirs.
local function DressMenuBackdrop()
    local list = _G.DropDownList1
    local backdrop = list and list.MenuBackdrop
    if not (backdrop and backdrop.SetBackdropColor) then return end
    if not origBackdropColor and backdrop.GetBackdropColor then
        local ok, r, g, b, a = pcall(backdrop.GetBackdropColor, backdrop)
        if ok and r then origBackdropColor = { r, g, b, a } end
    end
    if list.HookScript and not list.__itchDressHook then
        list.__itchDressHook = true
        list:HookScript("OnHide", RestoreMenuBackdrop)
    end
    pcall(backdrop.SetBackdropColor, backdrop, 0.04, 0.04, 0.04, 0.97)
end
Minimap.DressMenuBackdrop = DressMenuBackdrop
local function ToggleMenu()
    if not minimapMenu then
        minimapMenu = CreateFrame("Frame", "ITCHMinimapMenu",
            UIParent, "UIDropDownMenuTemplate")
        UIDropDownMenu_Initialize(minimapMenu, function()
            AddMenuEntries()
        end)
    end
    ToggleDropDownMenu(1, nil, minimapMenu, button, 0, 0)
    DressMenuBackdrop()
end
Minimap.ToggleMenu = ToggleMenu

local function PositionButton()
    if not button then return end
    local angle = math.rad(ITCH.Store.GetSetting("minimapAngle") or 135)
    local radius = _G.Minimap:GetWidth() / 2 -- SOP §22: centre ON the ring, no offset
    button:ClearAllPoints()
    button:SetPoint("CENTER", _G.Minimap, "CENTER",
        math.cos(angle) * radius, math.sin(angle) * radius)
end
Minimap.PositionButton = PositionButton

local function UpdateDrag()
    local mx, my = _G.Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = _G.Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    local angle = math.deg(math.atan2(cy - my, cx - mx))
    if angle < 0 then angle = angle + 360 end
    ITCH.Store.SetSetting("minimapAngle", angle)
    PositionButton()
    dragMoved = true
end

function Minimap.Create()
    if button then return button end
    button = CreateFrame("Button", "ITCHMinimapButton", _G.Minimap)
    button:SetSize(32, 32)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER", button, "CENTER", 0, 0)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAtlas("UI-HUD-MicroMenu-SpecTalents-Up")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.icon = icon

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)

    -- Hover highlight on every family button (SOP §22;
    -- copied: IdealReminderSystem/Minimap.lua).
    button:SetHighlightTexture(
        "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    -- (SOP section 27) Red T badge, T staging identity only
    -- (copied from IRS Minimap.lua).
    if ITCH.IsTestBuild and ITCH.IsTestBuild() then
        local badge = button:CreateFontString(nil,
            "OVERLAY", "GameFontNormalLarge")
        badge:SetPoint("BOTTOMRIGHT", button,
            "BOTTOMRIGHT", 2, -2)
        badge:SetText("|cffff0000T|r")
        button.testBadge = badge
    end

    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        dragMoved = false
        self:SetScript("OnUpdate", UpdateDrag)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnClick", function(_, clickButton)
        if clickButton == "RightButton" then
            GameTooltip:Hide()
            ToggleMenu()
            return
        end
        if dragMoved then
            dragMoved = false
            return
        end
        ITCH.UI.Toggle("talents")
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        local clickLines = {
            "Left click: toggle panel",
            "Left click and hold: drag",
            "Right click: Options",
        }
        local lines
        if ITCH.Titan and ITCH.Titan.TooltipLines then
            lines = ITCH.Titan.TooltipLines(clickLines)
        else
            lines = { "|cffffd200" .. ITCH.SHORT .. " " .. ITCH.VERSION .. "|r" }
            for _, l in ipairs(clickLines) do lines[#lines + 1] = "|cffb3b3b3" .. l .. "|r" end
        end
        for _, line in ipairs(lines) do
            GameTooltip:AddLine(line)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    PositionButton()
    Minimap.ApplyVisibility()
    return button
end

function Minimap.ApplyVisibility()
    Minimap.Create()
    if ITCH.Store.GetSetting("showMinimapButton") then
        button:Show()
    else
        button:Hide()
    end
end

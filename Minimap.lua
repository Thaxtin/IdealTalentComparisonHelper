-- Ideal Talent Comparison Helper — Minimap.lua
-- The minimap button, on the IRS/IDLE family pattern: exactly one
-- registered click (LeftButtonUp), an OnClick that branches on nothing
-- except the drag guard, the game's own talents icon (never the Ideal
-- seal — house rule), rim dragging with the position saved, and a
-- tooltip on the SOP §19 skeleton (1.0.26): header acronym +
-- version, the mirrored live information block (the shared
-- composer in Titan.lua — identical on both buttons by
-- construction), then the exact click lines. No right-click
-- line: the button has no menu (SOP §17 empty-menu exception,
-- Jason's ruling 2026-12-20).
-- Hideable from the window's tick box; /itch is the way back in.

local _, ITCH = ...

local Minimap = {}
ITCH.Minimap = Minimap

local button, dragMoved = nil, false

local function PositionButton()
    if not button then return end
    local angle = math.rad(ITCH.Store.GetSetting("minimapAngle") or 135)
    local radius = (_G.Minimap:GetWidth() / 2) + 10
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

    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        dragMoved = false
        self:SetScript("OnUpdate", UpdateDrag)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    button:SetScript("OnClick", function()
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
        }
        local lines
        if ITCH.Titan and ITCH.Titan.TooltipLines then
            lines = ITCH.Titan.TooltipLines(clickLines)
        else
            lines = { ITCH.SHORT .. " " .. ITCH.VERSION }
            for _, l in ipairs(clickLines) do lines[#lines + 1] = l end
        end
        for i, line in ipairs(lines) do
            if i == 1 then
                GameTooltip:AddLine(line)
            elseif line == clickLines[1] or line == clickLines[2] then
                GameTooltip:AddLine(line, 0.7, 0.7, 0.7)
            else
                GameTooltip:AddLine(line, 1, 1, 1)
            end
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

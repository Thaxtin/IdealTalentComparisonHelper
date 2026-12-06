-- Ideal Talent Comparison Helper (ITCH) — Minimap.lua
-- Entry points beyond the game's talent frame:
--   * A standard minimap button: round, on the minimap rim, draggable
--     around the rim, position saved (account settings). No library
--     dependency — LibDBIcon adoption is a build-pass decision.
--   * LibDataBroker feed: Titan Panel (and ChocolateBar/Bazooka/…)
--     display it with NO Titan-specific code in ITCH. If Titan is
--     absent, the feed must fail completely silently — ITCH never
--     requires Titan.
--
-- Click scheme in THIS build (the tooltip says exactly this — no
-- promising what isn't built):
--   Left   = open the ITCH window (talents)
--   Right  = Legacy — not built yet; ITCH says so and opens talents
--   Middle = open the ITCH window (talents). Options do not exist yet,
--            so middle-click does NOT claim to open them; it becomes
--            the options click when an options panel exists.
--
-- House rule (2026-12-05): the button can be hidden — the "Show the
-- minimap button" tick box sits at the bottom of the ITCH window
-- until an options panel exists; /itch is the way back in.

ITCH.Minimap = {}
local MM = ITCH.Minimap

local function onClick(_, button)
    if button == "RightButton" then
        ITCH.UI.Show("legacy")
    else
        -- LeftButton and MiddleButton both open the window for now.
        ITCH.UI.Show("talents")
    end
end

local function onTooltip(tt)
    tt:AddLine("Ideal Talent Comparison Helper")
    tt:AddLine("Left-click: talents    Right-click: Legacy (not built yet)    Middle-click: talents", 0.7, 0.7, 0.7)
    tt:AddLine("Drag to move the button around the minimap.", 0.7, 0.7, 0.7)
end

-- "Demonology 46/5/0" for the live committed build; nil when unknown
-- (bar shows the addon name instead — never a guessed spec).
function MM.BarText()
    -- TODO (Titan pass): build from Adapter.FetchCommittedRanks +
    -- Model.DominantTree/SplitString against the live catalog.
    return nil
end

-- ---------------------------------------------------------------------------
-- Rim positioning. The angle is stored in degrees (0 = right of the
-- minimap, 90 = top, 180 = left, 270 = bottom) and the button centre
-- sits on the rim circle. The angle math is a pure function so the
-- regression harness can test it without a minimap.
-- ---------------------------------------------------------------------------

function MM.ComputeAngle(x, y, centerX, centerY)
    local deg = math.deg(math.atan2(y - centerY, x - centerX))
    if deg < 0 then deg = deg + 360 end
    return deg
end

local function rimRadius()
    local w = (Minimap and Minimap.GetWidth and Minimap:GetWidth()) or 140
    return w / 2 + 2
end

function MM.UpdatePosition()
    if not MM.button then return end
    local angle = tonumber(ITCH.Store.db.settings.minimapAngle) or 135
    local rad = math.rad(angle)
    local r = rimRadius()
    MM.button:ClearAllPoints()
    MM.button:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * r, math.sin(rad) * r)
end

function MM.ApplyVisibility()
    if not MM.button then return end
    MM.button:SetShown(ITCH.Store.db.settings.showMinimapButton ~= false)
end

-- Drag: follow the cursor around the rim while the left button is
-- held; the final angle is saved on drag stop. If the button actually
-- moved, the release is a drag, not a click — onClick checks the flag
-- so a reposition never also opens the window.
local function onDragUpdate(self)
    local cx, cy = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale() or 1
    local x, y = GetCursorPosition()
    local angle = MM.ComputeAngle(x / scale, y / scale, cx, cy)
    local prev = tonumber(ITCH.Store.db.settings.minimapAngle) or 135
    -- Only a real move counts as a drag (a held-still press must still
    -- click on release).
    if math.abs(angle - prev) > 1 then MM.dragged = true end
    ITCH.Store.db.settings.minimapAngle = angle
    MM.UpdatePosition()
end

function MM.Build()
    if MM.button then return end
    local b = CreateFrame("Button", "ITCHMinimapButton", Minimap)
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    b:RegisterForDrag("LeftButton")

    -- Standard round minimap-button dressing: dark background disc,
    -- the addon icon, and the tracking border ring over the edge.
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(24, 24)
    bg:SetPoint("CENTER", b, "CENTER", 0, 0)
    local icon = b:CreateTexture(nil, "ARTWORK")
    -- The game's own talents icon: the SpecTalents micro button's atlas,
    -- as used by MYTalent's shipping minimap button (peer code read,
    -- 2026-12-05). Jason's call, 2026-12-05: use the talents button.
    icon:SetAtlas("UI-HUD-MicroMenu-SpecTalents-Up")
    icon:SetSize(18, 18)
    icon:SetPoint("CENTER", b, "CENTER", 0, 0)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    b:SetScript("OnClick", function(self, button)
        if MM.dragged then MM.dragged = false return end
        onClick(self, button)
    end)
    b:SetScript("OnDragStart", function(self)
        MM.dragged = false
        self:SetScript("OnUpdate", onDragUpdate)
    end)
    b:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        onTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    MM.button = b

    MM.UpdatePosition()
    MM.ApplyVisibility()

    -- LibDataBroker feed (created only if the library is present —
    -- silent absence otherwise).
    if type(LibStub) == "function" then
        local ok, ldb = pcall(LibStub, "LibDataBroker-1.1", true)
        if ok and ldb then
            MM.dataObject = ldb:NewDataObject("ITCH", {
                type = "data source",
                text = "ITCH",
                icon = "Interface\\Icons\\INV_Misc_Book_09",
                OnClick = onClick,
                OnTooltipShow = onTooltip,
            })
        end
    end

    -- Game talent-frame button: attached in the entry-points pass once
    -- Adapter.TalentFrameName() is probe-verified (TODO-PROBE).
end

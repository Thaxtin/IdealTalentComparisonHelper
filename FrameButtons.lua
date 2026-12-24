-- Ideal Talent Comparison Helper — FrameButtons.lua
-- ITCH's own button on Blizzard's talent window and on the Legacy
-- tree tab (1.0.26, FIX-1026 items 11–12, settled with Thaxtin
-- 2026-12-22). The player is already in those windows when points
-- matter; one click opens ITCH on the matching tab.
--
-- Shape (settled): label "ITCH" only (the full name would make
-- the button a billboard), Blizzard-native styling — the host
-- window's own button template, NOT family colours or house
-- dress. Thaxtin named this outside the family SOP for good
-- reason: the button must look like it belongs on Blizzard's
-- panel. SOP §7's house kit governs buttons ON the panel ("no
-- stock button templates anywhere on the panel"); these buttons
-- live on Blizzard frames, and the tooltip carries the full name
-- so the full-name rule stays honoured on the surface. Click is
-- open-and-show (desk lean, stated): the player clicked from
-- inside another window, and closing ITCH from there would
-- surprise; the matching tab always opens, never last-visited.
--
-- Tree-tab-only by construction (Thaxtin's constraint): the
-- talent button parents to PlayerSpellsFrame.TalentsFrame (the
-- frame carries Spec / Talents / SpellBook tabs — desk-checked
-- in client UI source), the Legacy button to
-- LegacySystemFrame.TreePage (RewardTrack / Challenges / Tree,
-- SelectPage shows Pages[id]). Each hides with its page.
--
-- Both host frames are load-on-demand Blizzard addons: attachment
-- is attempted at PLAYER_LOGIN and on ADDON_LOADED, guarded —
-- absent frame, no button, no error, and never a duplicate.
-- Placement (1.0.27, Thaxtin's live review 2026-12-24): the
-- 1.0.26 top-right seat sat under the talent window's search box
-- and read as foreign. The button now sits on the bottom bar,
-- right of Apply Changes — where the window's own actions live.
-- Styling is Apply Changes' exact template pair (see
-- MakeFrameButton), so the button wears whatever the host
-- window wears, in every state.

local _, ITCH = ...

local FrameButtons = {}
ITCH.FrameButtons = FrameButtons

local buttons = {}

-- One shared construction for both buttons, differing only in
-- parent frame and target tab (brief item 12).
local function MakeFrameButton(parent, targetPage, tipLine)
    -- Apply Changes' own inherits, verbatim from
    -- Blizzard_ClassTalentsFrame.xml (Camelot):
    --   <Button parentKey="ApplyButton"
    --     inherits="UIPanelButtonNoTooltipTemplate, UIButtonTemplate"
    -- Same art, same fonts, same disabled face as the host
    -- window's action button — native by construction, not by
    -- colour-matching. UIButtonTemplate's mixin scripts are
    -- replaced below by our own OnClick/OnEnter/OnLeave.
    local b = CreateFrame("Button", nil, parent,
        "UIPanelButtonNoTooltipTemplate, UIButtonTemplate")
    b:SetText(ITCH.SHORT)
    -- After SetText: the fit-to-text behaviour may resize on
    -- text set; pin the seat size last. Same size as Apply
    -- Changes outright (164x22, Thaxtin 2026-12-24: "same font
    -- as Apply Changes, same size") — the 64-wide 1.0.27 button
    -- read as a tag, not a button of this window.
    b:SetSize(164, 22)
    -- Dark resting face (Thaxtin live verdict on 1.0.27): the
    -- template's enabled art is red with gold text, and beside
    -- a greyed Apply Changes it does not read native. This
    -- client has no dark resting button template — every
    -- shared kit is red (128-RedButton / 128-GoldRedButton).
    -- The grey face Apply wears at rest IS Blizzard art: the
    -- panel button's Disabled texture, with a matching
    -- Disabled-Down for pressed. Wear those as the resting
    -- and pushed faces; the template's own highlight texture
    -- (UI-Panel-Button-Highlight, ADD) still answers hover,
    -- and white GameFontHighlight text (Apply's highlight
    -- font, same family and size) keeps the label pale on
    -- grey instead of disabled-grey on grey. The template's
    -- state scripts would swap the red Up/Down art back in,
    -- so they are replaced with the same swaps in grey.
    local function SetFace(state)
        b._faceState = state
        local tex = "Interface\\Buttons\\UI-Panel-Button-" .. state
        if b.Left then b.Left:SetTexture(tex) end
        if b.Middle then b.Middle:SetTexture(tex) end
        if b.Right then b.Right:SetTexture(tex) end
    end
    SetFace("Disabled")
    b:SetScript("OnMouseDown", function() SetFace("Disabled-Down") end)
    b:SetScript("OnMouseUp", function() SetFace("Disabled") end)
    b:SetScript("OnShow", function() SetFace("Disabled") end)
    if b.SetNormalFontObject then
        b:SetNormalFontObject("GameFontHighlight")
    end
    b:SetFrameLevel(parent:GetFrameLevel() + 10)
    b:SetScript("OnClick", function()
        ITCH.UI.Show(targetPage)
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ITCH.NAME)
        GameTooltip:AddLine(tipLine, 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b._targetPage = targetPage
    return b
end
FrameButtons.MakeFrameButton = MakeFrameButton

-- Talent seat: bottom bar, right of Apply Changes. Blizzard
-- already parks ResetButton (25x25, Undo centred on it) at
-- ApplyButton's right +14, so anchoring to ApplyButton alone
-- would overlap that cluster; anchor to the cluster's right
-- edge instead, same 14 gap Blizzard uses. Anchors hold even
-- while Apply/Reset are hidden (inspect mode), so the button
-- keeps its seat and stays usable while inspecting.
local function SeatTalents(b, parent)
    local anchor = parent.ResetButton or parent.ApplyButton
    if anchor then
        b:SetPoint("LEFT", anchor, "RIGHT", 14, 0)
    else
        -- No Apply cluster found (host frame changed shape):
        -- bottom bar, right of centre where Apply would sit.
        b:SetPoint("BOTTOM", parent, "BOTTOM", 128, 8)
    end
end

-- Legacy seat: right of Apply Changes, mirroring the talent
-- window (Thaxtin live 2026-12-24: bottom-left "needs to be
-- to the right as well"). Legacy's Apply cluster is the same
-- construction as talents': ApplyButton 164x22 bottom-centre
-- of LegacyTreeTraitPanel, ResetButton 25x25 parked at its
-- right +14 (UndoButton centred on Reset). Anchor to the
-- cluster's right edge, same 14 gap. Anchors hold while
-- Reset/Undo swap visibility, so the seat never moves.
local function SeatLegacy(b, parent)
    local panel = parent.LegacyTreeTraitPanel
    local anchor = panel and (panel.ResetButton or panel.ApplyButton)
    if anchor then
        b:SetPoint("LEFT", anchor, "RIGHT", 14, 0)
    else
        -- No Apply cluster found (host frame changed shape):
        -- bottom of the page, right of centre where Apply
        -- would sit.
        b:SetPoint("BOTTOM", parent, "BOTTOM", 128, 8)
    end
end

local function Attach(key, parent, targetPage, tipLine, seat)
    if buttons[key] or not parent then return buttons[key] end
    local b = MakeFrameButton(parent, targetPage, tipLine)
    seat(b, parent)
    buttons[key] = b
    return b
end

function FrameButtons.TryAttach()
    local psf = _G.PlayerSpellsFrame
    if psf and psf.TalentsFrame then
        Attach("talents", psf.TalentsFrame, "talents",
            "Click to open ITCH on its talent tab.", SeatTalents)
    end
    local lsf = _G.LegacySystemFrame
    if lsf and lsf.TreePage then
        Attach("legacy", lsf.TreePage, "legacy",
            "Click to open ITCH on its Legacy tab.", SeatLegacy)
    end
    return buttons
end

function FrameButtons.GetButtons() return buttons end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function()
    FrameButtons.TryAttach()
end)

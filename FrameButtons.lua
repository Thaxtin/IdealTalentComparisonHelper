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
-- Placement is this build's sane default (top-right of the tree
-- page, clear of the close button's corner by the offset below);
-- the placement mock carries it for Thaxtin's pick at a screen,
-- and moving it is changing the two offsets in Attach.

local _, ITCH = ...

local FrameButtons = {}
ITCH.FrameButtons = FrameButtons

local buttons = {}

-- One shared construction for both buttons, differing only in
-- parent frame and target tab (brief item 12).
local function MakeFrameButton(parent, targetPage, tipLine)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(52, 22)
    b:SetText(ITCH.SHORT)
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

local function Attach(key, parent, targetPage, tipLine)
    if buttons[key] or not parent then return buttons[key] end
    local b = MakeFrameButton(parent, targetPage, tipLine)
    -- Sane default seat: top-right of the tree page. Mock pick
    -- may move it; nothing else depends on these offsets.
    b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -8, -8)
    buttons[key] = b
    return b
end

function FrameButtons.TryAttach()
    local psf = _G.PlayerSpellsFrame
    if psf and psf.TalentsFrame then
        Attach("talents", psf.TalentsFrame, "talents",
            "Click to open ITCH on its talent tab.")
    end
    local lsf = _G.LegacySystemFrame
    if lsf and lsf.TreePage then
        Attach("legacy", lsf.TreePage, "legacy",
            "Click to open ITCH on its Legacy tab.")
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

-- Ideal Talent Comparison Helper (ITCH) — Minimap.lua
-- Entry points beyond the game's talent frame:
--   * Minimap button (own frame; no library dependency in the
--     foundation build — LibDBIcon adoption is a build-pass decision).
--   * LibDataBroker feed: Titan Panel (and ChocolateBar/Bazooka/…)
--     display it with NO Titan-specific code in ITCH (Talents Forever
--     ships exactly this pattern). If Titan is absent, the feed must
--     fail completely silently — ITCH never requires Titan.
--
-- Settled click scheme (same on minimap and Titan, user-changeable in
-- Titan's ITCH settings section):
--   Left   = open ITCH on the Talents tab
--   Right  = open ITCH on the Legacy tab
--   Middle = options (Titan: opens ITCH's section inside Titan Panel's
--            own settings; minimap: ITCH's options)
-- Titan bar text = dominant spec + per-tree split of the LIVE COMMITTED
-- build only (never the sandbox — experimenting must not appear to
-- change your spec, gap 3.12). Tooltip = bar content PLUS the click
-- instructions.

ITCH.Minimap = {}
local MM = ITCH.Minimap

local function onClick(_, button)
    local s = ITCH.Store.db.settings
    if button == s.clickLegacy then
        ITCH.UI.Show("legacy")
    elseif button == s.clickOptions then
        -- TODO (options pass): Titan settings section / ITCH options.
        ITCH.Print("Options are not built yet in this foundation build.")
    else
        ITCH.UI.Show("talents")
    end
end

local function onTooltip(tt)
    tt:AddLine("Ideal Talent Comparison Helper")
    local text = MM.BarText()
    if text then tt:AddLine(text) end
    tt:AddLine("Left-click: talents    Right-click: Legacy    Middle-click: options", 0.7, 0.7, 0.7)
end

-- "Demonology 46/5/0" for the live committed build; nil when unknown
-- (bar shows the addon name instead — never a guessed spec).
function MM.BarText()
    -- TODO (live-read pass): build from Adapter.FetchCommittedRanks +
    -- Model.DominantTree/SplitString against the live catalog.
    return nil
end

function MM.Build()
    if MM.button then return end
    local b = CreateFrame("Button", "ITCHMinimapButton", Minimap)
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetPoint("TOPLEFT", Minimap, "TOPLEFT", 0, 0) -- TODO: proper minimap orbit positioning in the entry-points pass
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        onTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    MM.button = b

    -- LibDataBroker feed (created only if the library is present —
    -- silent absence otherwise).
    if type(LibStub) == "function" then
        local ok, ldb = pcall(LibStub, "LibDataBroker-1.1", true)
        if ok and ldb then
            MM.dataObject = ldb:NewDataObject("ITCH", {
                type = "data source",
                text = "ITCH",
                OnClick = onClick,
                OnTooltipShow = onTooltip,
            })
        end
    end

    -- Game talent-frame button: attached in the entry-points pass once
    -- Adapter.TalentFrameName() is probe-verified (TODO-PROBE).
end

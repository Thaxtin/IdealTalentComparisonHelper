-- Ideal Talent Comparison Helper (ITCH) — UI.lua
-- Window skeleton: layout and wiring ONLY.
--
-- FOUNDATION RULE: no Ideal visual polish in this file yet — default
-- frames, default fonts, default buttons. Polish (matched buttons,
-- fonts, spacing, Ideal art) is the FINAL build pass, by Jason's
-- instruction (2026-12-02). If you are tempted to prettify, stop.
--
-- Layout (ONE window, TWO tabs — talents and Legacy are never visible
-- at the same time):
--
--   +--------------------------------------------------------------+
--   | [Talents] [Legacy]        Search: [____________]      [ X ]  |  solid header
--   +--------------------------------------------------------------+
--   |  LEFT PANE            |  GAIN / LOSS  |  RIGHT PANE          |
--   |  mode label (left     |  (effects,    |                      |
--   |  pane only)           |   not points) |                      |
--   |  build name + source  |               |  build name + source |
--   |  [tree node grid]     |               |  [tree node grid]    |
--   |  pane buttons         |               |  pane buttons        |
--   |  summary (scroll)     |               |  summary (scroll)    |
--   +-----------------------+---------------+----------------------+
--   |  level slider (talents tab only) / Legacy progress line      |
--   +--------------------------------------------------------------+
--
-- Per-pane buttons, IDENTICAL positions on every pane:
--   Copy | Clear | Undo | Import | Export | Save | Lock/Unlock |
--   Auto On/Auto Off (label literally changes) | Apply (main page only)
-- Every button carries a plain tooltip saying what it does (John-proof:
-- one-word labels, explanation on hover).
--
-- Pane modes: left pane is LIVE by default and can be switched to a
-- sandbox or an imported build (its mode label says which); the right
-- pane holds the comparison build. Either pane can hold any build —
-- comparing two imported builds = import into both panes.
--
-- Summary pane behaviours (settled):
--   * Expand grows the summary UP over the tree, inside this window.
--     No separate pop-up window, ever.
--   * "Compare to Tree" makes the expanded summary semi-transparent AND
--     click-through so tree tooltips still work through it.
--     RISK (gap 2.2): click-through + mouse-wheel scrolling conflict —
--     prototype before promising; fallback is opaque + clickable lines.
--   * The summary pane resizes independently (drag), with a reset-size
--     button that snaps it back to the default in one click.

ITCH.UI = {}
local UI = ITCH.UI

UI.SUMMARY_DEFAULT_HEIGHT = 110
UI.currentTab = "talents"

-- Pane state: what build each pane shows and where it came from.
local function newPane(side)
    return {
        side = side,               -- "left" | "right"
        mode = side == "left" and "live" or "sandbox", -- live|sandbox|imported|saved
        build = nil,               -- Model build shown
        undoStack = {},            -- sandbox snapshots (gap 1.5: Undo is
                                   -- cheap insurance against misclicks)
    }
end
UI.panes = {
    talents = { left = newPane("left"), right = newPane("right") },
    legacy = { left = newPane("left"), right = newPane("right") },
}

local function makeButton(parent, text, tip)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetText(text)
    b:SetHeight(20)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tip, nil, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end

-- The per-pane button row. `tab` is "talents"|"legacy", `pane` a pane
-- table. Wiring lands pass by pass; every handler is a named stub so the
-- layout can be reviewed in game before behaviour is attached.
local function buildPaneButtons(parent, tab, pane)
    local defs = {
        { "Copy", "Copy this build into the other pane. On the left pane, Copy Live Tree is always available too." },
        { "Clear", "Wipe this pane clean without unclicking points one by one." },
        { "Undo", "Take back the last point you placed in this sandbox." },
        { "Import", "Paste a build link (Wowhead Forever, Icy Veins, Mobalytics) — ITCH works out which site it's from." },
        { "Export", "Copy this build out — you choose which site's format." },
        { "Save", "Save this build on this computer, under the name shown (you can change it)." },
        { "Lock", "Lock this build as your guide: ITCH will offer its points in order as you earn them." },
        { "Auto Off", "Auto: when on, opening the talent window offers the next point toward your locked guide. Turning Auto on also locks the build; turning it off never unlocks it." },
    }
    local buttons = {}
    local x = 0
    for _, def in ipairs(defs) do
        local b = makeButton(parent, def[1], def[2])
        b:SetWidth(52)
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, 0)
        buttons[def[1]] = b
        x = x + 54
    end
    if tab == "talents" and pane.side == "left" then
        -- Apply lives on the main (talents) page only. Sandbox panes
        -- send builds here via Copy; they never apply directly.
        local apply = makeButton(parent, "Apply",
            "Add this build's points to your character. ITCH only adds points, asks first with exact counts, and checks afterwards.")
        apply:SetWidth(52)
        apply:SetPoint("TOPLEFT", parent, "TOPLEFT", x, 0)
        buttons.Apply = apply
    end
    return buttons
end

-- One pane: mode label (left only), name/source line, node grid area,
-- button row, summary scroll area with Expand / Compare to Tree /
-- reset-size controls.
local function buildPane(parent, tab, pane)
    local f = CreateFrame("Frame", nil, parent)
    pane.frame = f

    if pane.side == "left" then
        pane.modeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pane.modeLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
        pane.modeLabel:SetText("Live") -- live | sandbox | imported | saved
    end
    pane.nameLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pane.nameLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 2, pane.side == "left" and -16 or -2)
    pane.nameLabel:SetText("(no build)")

    -- Point split per tree, e.g. "Affliction 10 · Demonology 15 ·
    -- Destruction 0" (test build 0.1.0: the live pane carries it).
    pane.splitLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pane.splitLabel:SetPoint("TOPLEFT", pane.nameLabel, "BOTTOMLEFT", 0, -2)
    pane.splitLabel:SetText("")

    -- Node grid: buttons are created from the live catalog in the UI
    -- build pass (positions from live node posX/posY, zTP/MYT pattern —
    -- never from bundled layout data).
    pane.grid = CreateFrame("Frame", nil, f)
    pane.grid:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -48)
    pane.grid:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    pane.grid:SetHeight(300)

    local btnRow = CreateFrame("Frame", nil, f)
    btnRow:SetPoint("TOPLEFT", pane.grid, "BOTTOMLEFT", 0, -4)
    btnRow:SetSize(440, 20)
    pane.buttons = buildPaneButtons(btnRow, tab, pane)

    -- Summary block (scrollable). Expand / Compare to Tree / reset-size
    -- controls sit on its top edge.
    local sum = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    sum:SetPoint("TOPLEFT", btnRow, "BOTTOMLEFT", 0, -22)
    sum:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 0)
    sum:SetHeight(UI.SUMMARY_DEFAULT_HEIGHT)
    local content = CreateFrame("Frame", nil, sum)
    content:SetSize(400, 400)
    sum:SetScrollChild(content)
    pane.summary = sum
    pane.summaryContent = content
    pane.summaryText = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pane.summaryText:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -2)
    pane.summaryText:SetJustifyH("LEFT")
    pane.summaryText:SetWidth(390)
    return f
end

function UI.Build()
    if UI.frame then return end
    local f = CreateFrame("Frame", "ITCHMainFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(980, 620)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    UI.frame = f
    -- Full name leads in the window title (house rule). Guarded: the
    -- template's title field is standard but not probe-verified here.
    if f.TitleText and f.TitleText.SetText then
        f.TitleText:SetText("Ideal Talent Comparison Helper")
    end

    -- Header: tabs + search. The header stays SOLID (never transparent)
    -- so search is always clickable, even in Compare to Tree mode.
    UI.tabTalents = makeButton(f, "Talents", "Your class talent builds.")
    UI.tabTalents:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -28)
    UI.tabTalents:SetScript("OnClick", function() UI.Show("talents") end)
    UI.tabLegacy = makeButton(f, "Legacy", "Your Legacy builds — earned points, not levels.")
    UI.tabLegacy:SetPoint("LEFT", UI.tabTalents, "RIGHT", 4, 0)
    UI.tabLegacy:SetScript("OnClick", function() UI.Show("legacy") end)

    UI.searchBox = CreateFrame("EditBox", nil, f, "SearchBoxTemplate")
    UI.searchBox:SetSize(220, 20)
    UI.searchBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -40, -30)
    UI.searchBox:SetScript("OnTextChanged", function(self)
        UI.OnSearch(self:GetText()) -- highlights nodes + summary lines
    end)

    -- Tab bodies.
    for _, tab in ipairs({ "talents", "legacy" }) do
        local body = CreateFrame("Frame", nil, f)
        body:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -56)
        body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 34)
        UI[tab .. "Body"] = body

        local left = buildPane(body, tab, UI.panes[tab].left)
        left:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
        left:SetSize(440, 470)

        -- Middle gain/loss column: EFFECTS gained/lost between the two
        -- panes (Summary.DiffLines), never point counts. When the right
        -- build is not a superset of the left on the talents main page,
        -- its header states "Applying this build needs a respec first"
        -- BEFORE the user reaches for Apply (gap 3.7).
        local mid = CreateFrame("Frame", nil, body)
        mid:SetPoint("LEFT", left, "RIGHT", 4, 0)
        mid:SetSize(84, 470)
        UI.panes[tab].diffText = mid:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        UI.panes[tab].diffText:SetPoint("TOPLEFT", mid, "TOPLEFT", 2, -2)
        UI.panes[tab].diffText:SetWidth(80)
        UI.panes[tab].diffText:SetJustifyH("LEFT")

        local right = buildPane(body, tab, UI.panes[tab].right)
        right:SetPoint("LEFT", mid, "RIGHT", 4, 0)
        right:SetSize(440, 470)
    end

    -- Footer: level slider on the TALENTS tab only. Drag for speed,
    -- left/right arrows for single steps (Jason's correction: arrows,
    -- not +/-). Defaults to current level; shows the locked guide at
    -- that level UNDERNEATH the free sandbox — the slider never limits
    -- how many points the sandbox can hold. It respects Legacy-granted
    -- points via the tree currency (Adapter), never level math alone.
    local slider = CreateFrame("Slider", nil, UI.talentsBody, "OptionsSliderTemplate")
    slider:SetPoint("BOTTOMLEFT", UI.talentsBody, "BOTTOMLEFT", 30, 6)
    slider:SetSize(360, 16)
    slider:SetMinMaxValues(1, 60) -- TODO-PROBE: max level on Forever
    slider:SetValueStep(1)
    UI.levelSlider = slider
    -- TODO (UI pass): arrow buttons at each end of the slider.

    -- Footer: Legacy tab gets a PROGRESS LINE instead of a slider —
    -- real progress toward the next earned point in the locked plan
    -- (Adapter.FetchLegacyProgress), e.g. "Tailoring 108/150".
    UI.legacyProgress = UI.legacyBody:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    UI.legacyProgress:SetPoint("BOTTOMLEFT", UI.legacyBody, "BOTTOMLEFT", 6, 8)
    UI.legacyProgress:SetText("")

    -- Start on the talents tab with the frame HIDDEN: the window opens
    -- on /itch (or a minimap/Titan click), never uninvited at login.
    UI.currentTab = "talents"
    UI.talentsBody:SetShown(true)
    UI.legacyBody:SetShown(false)
end

function UI.Show(tab)
    UI.Build()
    if tab == "legacy" then
        -- Test build 0.1.0 is talents-only: the Legacy tab is its own
        -- phase of the build plan and is not in this build.
        ITCH.Print("The Legacy tab arrives in a later build — this test build covers talents only.")
        tab = "talents"
    end
    UI.currentTab = tab
    UI.talentsBody:SetShown(tab == "talents")
    UI.legacyBody:SetShown(tab == "legacy")
    UI.frame:Show()
    if tab == "talents" then UI.RefreshLive() end
end

function UI.Toggle(tab)
    UI.Build()
    if UI.frame:IsShown() and (not tab or tab == UI.currentTab) then
        UI.frame:Hide()
    else
        UI.Show(tab or UI.currentTab)
    end
end

-- Search: highlight matching nodes on both panes' grids and matching
-- lines in both summaries (Summary.LineMatches). Grid highlighting lands
-- with the node-grid pass; the hook lives here so the header is wired.
function UI.OnSearch(_)
    -- TODO (UI pass): node + summary highlighting.
end

-- Refresh one pane's name/source line, mode label and summary text from
-- its build. Called after every pane change (import, copy, clear, undo,
-- slider move, live refresh).
function UI.RefreshPane(tab, pane)
    -- TODO (UI pass): render the node grid into the pane.
    if pane.nameLabel then
        pane.nameLabel:SetText(pane.build and (pane.build.name or "(unnamed)") or "(no build)")
    end
    if pane.modeLabel then
        pane.modeLabel:SetText(pane.mode:sub(1, 1):upper() .. pane.mode:sub(2))
    end
    if not pane.summaryText then return end
    if not pane.build or not UI.catalog then
        pane.summaryText:SetText("")
        if pane.splitLabel then pane.splitLabel:SetText("") end
        return
    end
    -- Point split per tree, in tree order, with the tree names the live
    -- client itself reported (catalog group display names).
    if pane.splitLabel then
        local split = ITCH.Model.Split(pane.build, UI.catalog)
        local parts = {}
        for i, tree in ipairs(UI.catalog.trees or {}) do
            parts[#parts + 1] = (tree.name or ("Tree " .. i)) .. " " .. tostring(split[i] or 0)
        end
        pane.splitLabel:SetText(table.concat(parts, " · "))
    end
    -- The summary: one line per effect of the build, real numbers at
    -- the taken ranks; talents with no verified data say so.
    local db = ITCH.EffectDB[pane.build.classFile or ""]
    local lines = ITCH.Summary.BuildLines(pane.build, UI.catalog, db)
    local out = {}
    for _, line in ipairs(lines) do
        out[#out + 1] = line.text
    end
    pane.summaryText:SetText(table.concat(out, "\n"))
    if pane.summaryContent and pane.summaryText.GetStringHeight then
        local h = pane.summaryText:GetStringHeight() + 24
        if h > 400 then pane.summaryContent:SetHeight(h) end
    end
end

-- Read the player's live committed build through the Adapter and put
-- it in the left talents pane with its summary. Runs on every window
-- open, so the pane always shows the build as it stands right now.
-- Read-only: nothing here spends, stages or changes anything.
function UI.RefreshLive()
    local classFile = ITCH.Adapter.UnitClassFile()
    if classFile ~= "WARLOCK" then
        -- Test build 0.1.0 seeds the Warlock effect DB only; other
        -- classes get the honest notice, not a wrong summary.
        ITCH.Print("This test build covers Warlock only for now.")
        return
    end
    local catalog = ITCH.Adapter.FetchClassCatalog(classFile)
    if not catalog then
        ITCH.Print("ITCH couldn't read your talent tree just now — try opening /itch again in a moment.")
        return
    end
    UI.catalog = catalog
    local ranks, staged = ITCH.Adapter.FetchCommittedRanks()
    local build = ITCH.Model.NewBuild("talents", classFile, "Live")
    build.ranks = ranks or {}
    build.name = ITCH.Model.AutoName(build, catalog)
    local pane = UI.panes.talents.left
    pane.build = build
    pane.mode = "live"
    UI.RefreshPane("talents", pane)
    if staged then
        ITCH.Print("You have unconfirmed talent changes open — the summary shows your confirmed build.")
    end
end

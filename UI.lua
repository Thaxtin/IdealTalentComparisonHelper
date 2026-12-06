-- Ideal Talent Comparison Helper (ITCH) — UI.lua
-- The ITCH window.
--
-- FOUNDATION RULE: no Ideal visual polish in this file yet — default
-- frames, default fonts, default buttons. Polish (matched buttons,
-- fonts, spacing, Ideal art) is the FINAL build pass, by Jason's
-- instruction (2026-12-02). If you are tempted to prettify, stop.
--
-- TEST BUILD 0.1.1 — STRIPPED WINDOW (Jason's live test of 0.1.0,
-- 2026-12-05): the foundation layout showed the full two-pane design
-- with every button drawn but almost none wired, so it read as broken.
-- Until a control actually works it does NOT appear in this window.
-- What is on screen in 0.1.1, and all of it works:
--   * the live build's auto-name and per-tree split line,
--   * the plain-English summary block under it (scrollable),
--   * the "Show the minimap button" tick box at the bottom
--     (house rule: the button is hideable; /itch is the way back in).
-- The two-pane compare layout, pane buttons, tabs, search and the
-- level slider return in their own build phases (BUILD-PLAN Phases
-- 2-5), wired, one phase at a time.
--
-- Layering: the window uses the DIALOG strata and raises on click, so
-- it sits ABOVE the game's own talent/Legacy windows instead of
-- opening underneath them (the other 0.1.0 live-test failure).

ITCH.UI = {}
local UI = ITCH.UI

UI.currentTab = "talents"

-- The one pane this build has: the player's live build. The pane table
-- keeps the shape the full design uses (side/mode/build) so later
-- phases extend it rather than replace it.
UI.panes = {
    talents = {
        left = { side = "left", mode = "live", build = nil },
    },
}

function UI.Build()
    if UI.frame then return end
    local f = CreateFrame("Frame", "ITCHMainFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(470, 560)
    f:SetPoint("CENTER")
    -- Above the game's talent/Legacy windows, and click-to-raise.
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetScript("OnMouseDown", function(self) self:Raise() end)
    f:Hide()
    UI.frame = f
    -- Full name + version lead in the window title (house rules; the
    -- IDLE/IRS panel-title pattern, so the player can always see which
    -- build they're running). Guarded: the template's title field is
    -- standard but not probe-verified here.
    if f.TitleText and f.TitleText.SetText then
        if ITCH.VERSION then
            f.TitleText:SetText("Ideal Talent Comparison Helper " .. ITCH.VERSION)
        else
            f.TitleText:SetText("Ideal Talent Comparison Helper")
        end
    end

    local pane = UI.panes.talents.left
    pane.frame = f

    pane.modeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pane.modeLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -28)
    pane.modeLabel:SetText("Live")

    pane.nameLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pane.nameLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -44)
    pane.nameLabel:SetText("(no build)")

    -- Point split per tree, e.g. "Affliction 10 · Demonology 15 ·
    -- Destruction 0", with the tree names the client itself reported.
    pane.splitLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pane.splitLabel:SetPoint("TOPLEFT", pane.nameLabel, "BOTTOMLEFT", 0, -3)
    pane.splitLabel:SetText("")

    -- Summary block: one line per effect of the build, real numbers at
    -- the taken ranks; talents with no verified data say so on their
    -- line. Scrollable; fills the window down to the tick box.
    local sum = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    sum:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -84)
    sum:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -36, 36)
    local content = CreateFrame("Frame", nil, sum)
    content:SetSize(400, 400)
    sum:SetScrollChild(content)
    pane.summary = sum
    pane.summaryContent = content
    pane.summaryText = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pane.summaryText:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -2)
    pane.summaryText:SetJustifyH("LEFT")
    pane.summaryText:SetWidth(390)

    -- "Show the minimap button" tick box (house rule, 2026-12-05).
    -- There is no options panel yet, so the tick box lives at the
    -- bottom of this window; it moves to the options panel when one
    -- exists. Persisted in account settings; default shown.
    local check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    check:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 6)
    check:SetChecked(ITCH.Store.db.settings.showMinimapButton ~= false)
    check:SetScript("OnClick", function(self)
        ITCH.Store.db.settings.showMinimapButton = self:GetChecked() and true or false
        ITCH.Minimap.ApplyVisibility()
    end)
    local checkLabel = check:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    checkLabel:SetPoint("LEFT", check, "RIGHT", 2, 0)
    checkLabel:SetText("Show the minimap button")
    UI.minimapCheck = check

    -- The frame starts HIDDEN: the window opens on /itch (or a minimap
    -- click), never uninvited at login.
end

function UI.Show(tab)
    UI.Build()
    if tab == "legacy" then
        -- The Legacy side is its own phase of the build plan and is
        -- not in this build; say so plainly and show talents.
        ITCH.Print("The Legacy side arrives in a later build — this test build covers talents only.")
        tab = "talents"
    end
    UI.currentTab = "talents"
    UI.frame:Show()
    UI.frame:Raise()
    UI.RefreshLive()
end

function UI.Toggle(tab)
    UI.Build()
    if UI.frame:IsShown() and (not tab or tab == "talents" or tab == UI.currentTab) then
        UI.frame:Hide()
    else
        UI.Show(tab or "talents")
    end
end

-- Refresh the pane's name line, mode label, split line and summary
-- text from its build.
function UI.RefreshPane(tab, pane)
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

-- Read the player's live committed build through the Adapter and show
-- it with its summary. Runs on every window open, so the window always
-- shows the build as it stands right now. Read-only: nothing here
-- spends, stages or changes anything.
function UI.RefreshLive()
    local classFile = ITCH.Adapter.UnitClassFile()
    if classFile ~= "WARLOCK" then
        -- This test build seeds the Warlock effect DB only; other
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

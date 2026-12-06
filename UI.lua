-- Ideal Talent Comparison Helper (ITCH) — UI.lua
-- The ITCH window.
--
-- FOUNDATION RULE: no Ideal visual polish in this file yet — default
-- frames, default fonts, default buttons. Polish (matched buttons,
-- fonts, spacing, Ideal art) is the FINAL build pass, by Jason's
-- instruction (2026-12-02). If you are tempted to prettify, stop.
--
-- BUILD 0.2.0 — THE TWO-PANE WINDOW, everything on screen wired:
--   * LEFT pane (Live): the player's committed build as a talent TREE
--     (icons on the live grid, committed ranks) with its plain-English
--     summary under it. Display only — the tiles are not buttons.
--   * RIGHT pane (Sandbox): a copy of the live build on the same tree.
--     LEFT-click a talent to add a point, RIGHT-click to remove one,
--     SHIFT-click a choice talent to switch its choice. The game's own
--     talent frame uses left = add / right = remove, and so do we.
--     Every rule the game enforces is enforced here (budget, max rank,
--     row gates, prerequisite edges — Model.TryAddPoint /
--     TryRemovePoint); an illegal click changes nothing and says why
--     in the pane's status line.
--   * COMPARE block under both panes: what the sandbox would gain,
--     lose, or change versus the live build, per effect, with the real
--     numbers (Summary.DiffLines).
--   * The "Show the minimap button" tick box (house rule) stays at the
--     bottom of the window.
-- NOT in this build, and therefore NOT on screen (house rule: if it
-- can be clicked it works; if it doesn't work it isn't drawn): Apply,
-- Import/Export, Save, Lock/Auto, level slider, search, Legacy tab,
-- Titan controls. They arrive in their own phases, wired.
--
-- Layering: the window uses the DIALOG strata and raises on click, so
-- it sits ABOVE the game's own talent/Legacy windows instead of
-- opening underneath them (the 0.1.0 live-test failure).

ITCH.UI = {}
local UI = ITCH.UI

UI.currentTab = "talents"

-- Both panes of the talents tab. The left pane is the live build; the
-- right pane is its sandbox copy. Pane shape (side/mode/build) is the
-- one the foundation design settled on.
UI.panes = {
    talents = {
        left = { side = "left", mode = "live", build = nil },
        right = { side = "right", mode = "sandbox", build = nil },
    },
}

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local SANDBOX_HINT = "Left-click a talent to add a point, right-click to remove one. Shift-click a choice talent to switch its choice."
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local TILE = 34          -- node tile size (px)
local CELL_H = 44        -- grid cell height (px)
local MAX_CELL_W = 46    -- grid cell width cap (px)

-- ---------------------------------------------------------------------------
-- Construction
-- ---------------------------------------------------------------------------

-- One pane: header labels, tree area, summary scroll, (sandbox) status
-- line. Everything created here is wired before the window can show.
local function buildPane(parent, pane, x)
    local pf = CreateFrame("Frame", nil, parent)
    pf:SetSize(566, 566)
    pf:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -24)
    pane.frame = pf

    pane.modeLabel = pf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pane.modeLabel:SetPoint("TOPLEFT", pf, "TOPLEFT", 10, -4)

    pane.nameLabel = pf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pane.nameLabel:SetPoint("TOPLEFT", pf, "TOPLEFT", 10, -20)
    pane.nameLabel:SetText("(no build)")

    -- Point split per tree, e.g. "Affliction 10 · Demonology 15 ·
    -- Destruction 0", with the tree names the client itself reported.
    pane.splitLabel = pf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pane.splitLabel:SetPoint("TOPLEFT", pane.nameLabel, "BOTTOMLEFT", 0, -3)
    pane.splitLabel:SetText("")

    if pane.mode == "sandbox" then
        pane.statusLabel = pf:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        pane.statusLabel:SetPoint("TOPLEFT", pane.splitLabel, "BOTTOMLEFT", 0, -3)
        pane.statusLabel:SetPoint("RIGHT", pf, "RIGHT", -10, 0)
        pane.statusLabel:SetJustifyH("LEFT")
        pane.statusLabel:SetText(SANDBOX_HINT)
    end

    -- Tree area: the grid of node tiles + edge lines is built per
    -- catalog by UI.RenderTrees.
    local area = CreateFrame("Frame", nil, pf)
    area:SetPoint("TOPLEFT", pf, "TOPLEFT", 2, -70)
    area:SetSize(562, 282)
    pane.treeArea = area
    pane.tiles = {}
    pane.edgeTextures = {}
    pane.treeLabels = {}

    -- Summary block: one line per effect of the pane's build, real
    -- numbers at the taken ranks; talents with no verified data say so
    -- on their line. Scrollable.
    local sum = CreateFrame("ScrollFrame", nil, pf, "UIPanelScrollFrameTemplate")
    sum:SetPoint("TOPLEFT", pf, "TOPLEFT", 4, -360)
    sum:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -30, 6)
    local content = CreateFrame("Frame", nil, sum)
    content:SetSize(520, 200)
    sum:SetScrollChild(content)
    pane.summary = sum
    pane.summaryContent = content
    pane.summaryText = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pane.summaryText:SetPoint("TOPLEFT", content, "TOPLEFT", 2, -2)
    pane.summaryText:SetJustifyH("LEFT")
    pane.summaryText:SetWidth(510)
end

function UI.Build()
    if UI.frame then return end
    local f = CreateFrame("Frame", "ITCHMainFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(1180, 730)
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

    buildPane(f, UI.panes.talents.left, 12)
    buildPane(f, UI.panes.talents.right, 602)

    -- Compare block: full width under both panes.
    local cmp = CreateFrame("Frame", nil, f)
    cmp:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -600)
    cmp:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 32)
    UI.compareFrame = cmp
    local cmpTitle = cmp:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    cmpTitle:SetPoint("TOPLEFT", cmp, "TOPLEFT", 2, -2)
    cmpTitle:SetText("Compare — sandbox vs your live build")
    local cscroll = CreateFrame("ScrollFrame", nil, cmp, "UIPanelScrollFrameTemplate")
    cscroll:SetPoint("TOPLEFT", cmp, "TOPLEFT", 0, -20)
    cscroll:SetPoint("BOTTOMRIGHT", cmp, "BOTTOMRIGHT", -24, 0)
    local ccontent = CreateFrame("Frame", nil, cscroll)
    ccontent:SetSize(1100, 80)
    cscroll:SetScrollChild(ccontent)
    UI.compareContent = ccontent
    UI.compareText = ccontent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    UI.compareText:SetPoint("TOPLEFT", ccontent, "TOPLEFT", 2, -2)
    UI.compareText:SetJustifyH("LEFT")
    UI.compareText:SetWidth(1090)
    UI.compareText:SetText("")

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

-- ---------------------------------------------------------------------------
-- Tree rendering
-- ---------------------------------------------------------------------------

-- Grid geometry for one tree: unique posX values become columns,
-- unique posY values become rows (zTalentPlanner snaps the same raw
-- positions to a grid). Returns { cols=, rows=, colOf=, rowOf= }.
local function treeGrid(tree)
    local xs, ys = {}, {}
    local seenX, seenY = {}, {}
    for _, node in pairs(tree.nodes or {}) do
        if node.posX and not seenX[node.posX] then
            seenX[node.posX] = true
            xs[#xs + 1] = node.posX
        end
        if node.posY and not seenY[node.posY] then
            seenY[node.posY] = true
            ys[#ys + 1] = node.posY
        end
    end
    table.sort(xs)
    table.sort(ys)
    local colOf, rowOf = {}, {}
    for i, x in ipairs(xs) do colOf[x] = i end
    for i, y in ipairs(ys) do rowOf[y] = i end
    return { cols = #xs, rows = #ys, colOf = colOf, rowOf = rowOf }
end

-- The entry a tile currently represents: the build's chosen entry when
-- ranked, else the pane's remembered choice selection, else the first.
local function tileEntry(pane, node)
    local r = pane.build and pane.build.ranks[node.id]
    if r and r.entry and node.entries[r.entry] then return r.entry end
    local sel = pane.choiceSel and pane.choiceSel[node.id]
    if sel and node.entries[sel] then return sel end
    return node.entryIDs and node.entryIDs[1] or nil
end

-- Tooltip for a tile: name, rank, and the talent's summary lines at
-- the rank a click would produce (current rank, or rank 1 when the
-- talent is unranked — what the next point buys).
local function tileTooltip(pane, node)
    local entryID = tileEntry(pane, node)
    local entry = entryID and node.entries[entryID] or nil
    local name = (entry and entry.name) or node.name or "Unknown talent"
    local r = pane.build and pane.build.ranks[node.id]
    local rank = r and r.rank or 0
    local maxRank = (entry and entry.maxRank) or node.maxRank or 0
    GameTooltip:SetOwner(pane.tiles[node.id].frame, "ANCHOR_RIGHT")
    GameTooltip:AddLine(name)
    GameTooltip:AddLine(string.format("Rank %d/%d", rank, maxRank))
    if pane.build and UI.catalog then
        local scratch = ITCH.Model.NewBuild("talents",
            pane.build.classFile, "Tooltip")
        scratch.ranks[node.id] = {
            entry = entryID, rank = rank > 0 and rank or 1,
        }
        local db = ITCH.EffectDB[pane.build.classFile or ""]
        for _, line in ipairs(ITCH.Summary.BuildLines(
            scratch, UI.catalog, db)) do
            GameTooltip:AddLine(line.text)
        end
    end
    if pane.mode == "sandbox" then
        GameTooltip:AddLine("Left-click: add a point. Right-click: remove one.")
        if node.isChoice then
            GameTooltip:AddLine("Shift-click: switch this talent's choice.")
        end
    end
    GameTooltip:Show()
end

-- A sandbox click on a node tile. button is "LeftButton"/"RightButton"
-- (the game's own talent-frame scheme). Failures change nothing and
-- land in the pane's status line.
local function onTileClick(pane, nodeID, button)
    local node = UI.catalog and UI.catalog.nodeByID[nodeID]
    if not node or not pane.build then return end
    local ok, reason
    if button == "RightButton" then
        ok, reason = ITCH.Model.TryRemovePoint(pane.build, UI.catalog, nodeID)
    elseif IsShiftKeyDown and IsShiftKeyDown() and node.isChoice then
        -- Switch the choice: the other entry. Ranked -> Model switch
        -- (same rank, validated); unranked -> just remember the pick.
        local current = tileEntry(pane, node)
        local other = nil
        for _, entryID in ipairs(node.entryIDs or {}) do
            if entryID ~= current then other = entryID break end
        end
        if other then
            local r = pane.build.ranks[nodeID]
            if r and (r.rank or 0) > 0 then
                ok, reason = ITCH.Model.TryAddPoint(
                    pane.build, UI.catalog, nodeID, other, UI.budget)
            else
                pane.choiceSel = pane.choiceSel or {}
                pane.choiceSel[nodeID] = other
                ok = true
            end
        else
            ok, reason = false, "That talent has no other choice."
        end
    else
        ok, reason = ITCH.Model.TryAddPoint(pane.build, UI.catalog,
            nodeID, tileEntry(pane, node), UI.budget)
    end
    if pane.statusLabel then
        pane.statusLabel:SetText(ok and SANDBOX_HINT or reason or "")
    end
    UI.RefreshAll()
end

-- (Re)build a pane's tiles + edge lines for the current catalog, then
-- refresh their state. Rebuilds only when the catalog object changes;
-- rank/entry state is refreshed separately on every pane refresh.
function UI.RenderTrees(pane)
    if not UI.catalog or not pane.treeArea then return end
    if pane.renderedCatalog == UI.catalog and pane.tiles
        and next(pane.tiles) then
        UI.RefreshTiles(pane)
        return
    end
    -- Clear the previous catalog's widgets.
    for _, tile in pairs(pane.tiles or {}) do
        if tile.frame and tile.frame.Hide then tile.frame:Hide() end
    end
    for _, tex in ipairs(pane.edgeTextures or {}) do
        if tex.Hide then tex:Hide() end
    end
    for _, label in ipairs(pane.treeLabels or {}) do
        if label.Hide then label:Hide() end
    end
    pane.tiles, pane.edgeTextures, pane.treeLabels = {}, {}, {}
    pane.renderedCatalog = UI.catalog

    local area = pane.treeArea
    local areaW = 562
    local trees = UI.catalog.trees or {}
    local colW = math.floor(areaW / math.max(#trees, 1))
    -- Node centers (treeArea space, y down from the top) for edges.
    local centers = {}

    for treeIndex, tree in ipairs(trees) do
        local grid = treeGrid(tree)
        local cellW = math.min(MAX_CELL_W,
            math.floor(colW / math.max(grid.cols, 1)))
        local gridW = cellW * grid.cols
        local originX = (treeIndex - 1) * colW
            + math.floor((colW - gridW) / 2)
        local originY = 20

        local label = area:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", area, "TOPLEFT",
            (treeIndex - 1) * colW, -2)
        label:SetWidth(colW)
        label:SetJustifyH("CENTER")
        label:SetText(tree.name or ("Tree " .. treeIndex))
        pane.treeLabels[#pane.treeLabels + 1] = label

        local ids = {}
        for nodeID in pairs(tree.nodes or {}) do ids[#ids + 1] = nodeID end
        table.sort(ids)
        for _, nodeID in ipairs(ids) do
            local node = tree.nodes[nodeID]
            local col = grid.colOf[node.posX] or 1
            local row = grid.rowOf[node.posY] or 1
            local cx = originX + (col - 0.5) * cellW
            local cy = originY + (row - 0.5) * CELL_H
            centers[nodeID] = { x = cx, y = cy }

            local tile
            if pane.mode == "sandbox" then
                tile = CreateFrame("Button", nil, area)
                tile:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                tile:SetScript("OnClick", function(_, btn)
                    onTileClick(pane, nodeID, btn)
                end)
            else
                -- Live tiles are display only: mouse for the tooltip,
                -- never a click target.
                tile = CreateFrame("Frame", nil, area)
                tile:EnableMouse(true)
            end
            tile:SetSize(TILE, TILE)
            tile:SetPoint("CENTER", area, "TOPLEFT", cx, -cy)
            local icon = tile:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints(tile)
            local rankText = tile:CreateFontString(nil, "OVERLAY",
                "GameFontNormalSmall")
            rankText:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", 2, -2)
            tile:SetScript("OnEnter", function() tileTooltip(pane, node) end)
            tile:SetScript("OnLeave", function() GameTooltip:Hide() end)
            pane.tiles[nodeID] = {
                frame = tile, icon = icon, rankText = rankText,
            }
        end
    end

    -- Prerequisite edges (parent -> child), drawn under the tiles.
    for _, node in pairs(UI.catalog.nodeByID or {}) do
        for _, edge in ipairs(node.edges or {}) do
            local a, b = centers[node.id], centers[edge.to]
            if a and b then
                local tex = area:CreateTexture(nil, "BACKGROUND")
                tex:SetTexture("Interface\\Buttons\\WHITE8X8")
                tex:SetVertexColor(0.55, 0.55, 0.55, 0.8)
                local dx, dy = b.x - a.x, b.y - a.y
                local len = math.sqrt(dx * dx + dy * dy)
                if len > 0 then
                    tex:SetSize(len, 2)
                    tex:SetPoint("CENTER", area, "TOPLEFT",
                        (a.x + b.x) / 2, -(a.y + b.y) / 2)
                    if tex.SetRotation then
                        tex:SetRotation(atan2(-dy, dx))
                    end
                end
                pane.edgeTextures[#pane.edgeTextures + 1] = tex
            end
        end
    end
    UI.RefreshTiles(pane)
end

-- Refresh every tile's icon / desaturation / rank text from the pane's
-- build. Icons come through the Adapter (the only API file).
function UI.RefreshTiles(pane)
    if not pane.tiles or not pane.build then return end
    for nodeID, tile in pairs(pane.tiles) do
        local node = UI.catalog and UI.catalog.nodeByID[nodeID]
        if node then
            local entryID = tileEntry(pane, node)
            local entry = entryID and node.entries[entryID] or nil
            local spellID = (entry and entry.spellID) or node.spellID
            local tex = ITCH.Adapter.GetSpellTexture(spellID)
            tile.icon:SetTexture(tex or FALLBACK_ICON)
            local r = pane.build.ranks[nodeID]
            local rank = r and r.rank or 0
            if tile.icon.SetDesaturated then
                tile.icon:SetDesaturated(rank <= 0)
            end
            local maxRank = (entry and entry.maxRank)
                or node.maxRank or 0
            tile.rankText:SetText(rank .. "/" .. maxRank)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Refresh + compare
-- ---------------------------------------------------------------------------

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

-- Refresh one pane's name line, mode label, split line, summary text
-- and tiles from its build.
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
        if h > 200 then pane.summaryContent:SetHeight(h) end
    end
    UI.RenderTrees(pane)
end

-- The compare block: sandbox (right) against live (left), per effect.
function UI.RefreshCompare()
    if not UI.compareText then return end
    local left = UI.panes.talents.left
    local right = UI.panes.talents.right
    if not left.build or not right.build or not UI.catalog then
        UI.compareText:SetText("")
        return
    end
    local db = ITCH.EffectDB[left.build.classFile or ""]
    local diff = ITCH.Summary.DiffLines(
        left.build, right.build, UI.catalog, db)
    local out = {}
    if #diff.gains == 0 and #diff.losses == 0 and #diff.changed == 0 then
        out[1] = "No differences — the sandbox matches your live build."
    else
        if #diff.gains > 0 then
            out[#out + 1] = "You would gain:"
            for _, text in ipairs(diff.gains) do
                out[#out + 1] = "  " .. text
            end
        end
        if #diff.losses > 0 then
            out[#out + 1] = "You would lose:"
            for _, text in ipairs(diff.losses) do
                out[#out + 1] = "  " .. text
            end
        end
        if #diff.changed > 0 then
            out[#out + 1] = "Changed:"
            for _, change in ipairs(diff.changed) do
                out[#out + 1] = "  " .. change.from .. " -> " .. change.to
            end
        end
    end
    UI.compareText:SetText(table.concat(out, "\n"))
    if UI.compareContent and UI.compareText.GetStringHeight then
        local h = UI.compareText:GetStringHeight() + 16
        if h > 80 then UI.compareContent:SetHeight(h) end
    end
end

function UI.RefreshAll()
    UI.RefreshPane("talents", UI.panes.talents.left)
    UI.RefreshPane("talents", UI.panes.talents.right)
    UI.RefreshCompare()
end

-- Read the player's live committed build through the Adapter and show
-- it with its summary; the sandbox starts as an exact copy of it, and
-- the budget is the player's real point total (committed + unspent
-- from the tree currency — never derived from level). Runs on every
-- window open, so the window always shows the build as it stands
-- right now. Read-only: nothing here spends, stages or changes
-- anything in the game.
function UI.RefreshLive()
    local classFile = ITCH.Adapter.UnitClassFile()
    if classFile ~= "WARLOCK" then
        -- This build seeds the Warlock effect DB only; other classes
        -- get the honest notice, not a wrong summary.
        ITCH.Print("This build covers Warlock only for now.")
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
    UI.budget = ITCH.Model.TotalPoints(build)
        + (catalog.unspentPoints or 0)
    local left = UI.panes.talents.left
    left.build = build
    left.mode = "live"
    local sandbox = ITCH.Model.Clone(build)
    sandbox.name = "Sandbox — copy of your live build"
    local right = UI.panes.talents.right
    right.build = sandbox
    right.mode = "sandbox"
    right.choiceSel = {}
    if right.statusLabel then
        right.statusLabel:SetText(SANDBOX_HINT)
    end
    UI.RefreshAll()
    if staged then
        ITCH.Print("You have unconfirmed talent changes open — the summary shows your confirmed build.")
    end
end

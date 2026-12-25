-- Ideal Talent Comparison Helper — Apply.lua
-- Apply (1.0.36): spend waiting talent points toward the followed
-- build, with confirmation. Design settled with Thaxtin
-- 2026-12-22 (APPLY-PATH-STUDY-2026-12-20.md, end section):
--   * Trigger: the talent window opens out of combat AND point(s)
--     are waiting per the followed build. Never in combat, never
--     uninvited, nothing waiting = window opens clean.
--   * Confirmation mandatory, every time. No "don't ask me again"
--     tick. Buttons read Apply / Cancel.
--   * Popup movable, re-centres over the talent window each open,
--     sizes to its text, never taller than the talent window
--     (scrolls). Full picture: every talent listed once with its
--     rank span, the talent's definition, and ITCH's gain/loss
--     summary for the change.
--   * Add-only: live must be a subset of the followed build
--     (Guide.Status ok). Divergence or another class's build =
--     no popup at all.
--   * Stop and report plainly if the game refuses a point;
--     staged points roll back so nothing half-lands.
-- Talents only: no peer ships a Legacy writer and the Legacy
-- write shape is unproven (study §b9) — Legacy stays
-- read/compare/guide.
--
-- Write calls (study + client UI source, Blizzard_PlayerSpells /
-- Blizzard_SharedTalentUI): C_Traits.PurchaseRank(configID, nodeID)
-- stages one rank; commit via C_ClassTalents.CommitConfig
-- (Blizzard's own ClassTalentsFrame passes its selected config;
-- ITCH passes the active config its catalog was read from —
-- flagged in the draft NOTES as the one argument uncertainty);
-- C_Traits.RollbackConfig(configID) drops staged changes.
-- Commit is asynchronous: verify by re-reading, retry the check.

local _, ITCH = ...
local Model = ITCH.Model
local Guide = ITCH.Guide
local Summary = ITCH.Summary

local Apply = {}
ITCH.Apply = Apply

local function Note(kind, detail)
    local L = ITCH.Log
    if L then L.Note(kind, detail) end
end

local function C(ns, name)
    local t = _G[ns]
    return t and t[name] or nil
end

-- ---------------------------------------------------------------------------
-- Plan: the points Apply would spend, in followed-build order,
-- capped by unspent points. Pure over catalog/live/guide so the
-- suite can pin it. Returns plan table or nil + reason.
-- ---------------------------------------------------------------------------
function Apply.Plan(catalog, live, guide, unspent)
    if not catalog or not live or not guide then
        return nil, "no build to follow"
    end
    if not unspent or unspent <= 0 then
        return nil, "no unspent points"
    end
    local order = guide.order
    if not order or #order == 0 then
        order = Model.DeriveOrder(catalog, guide)
        if not order then return nil, "followed build order unreadable" end
    end
    local counted, steps = {}, {}
    for _, nodeID in ipairs(order) do
        counted[nodeID] = (counted[nodeID] or 0) + 1
        local g = guide.nodes[nodeID]
        local l = live.nodes[nodeID]
        local liveRank = (l and l.entry == g.entry) and l.rank or 0
        if g and counted[nodeID] > liveRank then
            local node = catalog.nodes[nodeID]
            if not node then return nil, "followed build names an unknown talent" end
            -- Choice nodes: PurchaseRank stages by node only; how a
            -- non-default entry is written is unproven in the field
            -- (study, SetSelection negative finding). Refuse rather
            -- than spend into the wrong choice.
            if #node.entries > 1 then
                local current = l and l.entry or node.entries[1].entryID
                if g.entry ~= current then
                    return nil, "followed build picks a choice ITCH cannot place yet"
                end
            end
            steps[#steps + 1] = {
                nodeID = nodeID, entry = g.entry,
                fromRank = counted[nodeID] - 1, toRank = counted[nodeID],
            }
            if #steps >= unspent then break end
        end
    end
    if #steps == 0 then return nil, "nothing waiting" end
    return { steps = steps, count = #steps }
end

-- The build live becomes if the plan lands (for gain/loss).
local function AfterBuild(live, plan)
    local after = Model.Clone(live)
    for _, s in ipairs(plan.steps) do
        after.nodes[s.nodeID] = { entry = s.entry, rank = s.toRank }
        after.order[#after.order + 1] = s.nodeID
    end
    return after
end

-- Popup body text: every talent listed once (grouped ranks),
-- definition once, gain/loss summary.
-- describe(entry) -> definition string or nil (injectable).
function Apply.BodyText(catalog, live, guide, plan, describe)
    local lines = {}
    lines[#lines + 1] = string.format(
        "You have %d point%s waiting. Apply %d point%s toward the build you're following?",
        plan.count, plan.count == 1 and "" or "s", plan.count,
        plan.count == 1 and "" or "s")
    lines[#lines + 1] = ""
    -- Group by talent (1.0.37): one entry per talent, definition
    -- once. Per-point listing made a 31-point respec a screen
    -- tower of repeated definitions (live catch, Thaxtin).
    local groups, byNode = {}, {}
    for _, s in ipairs(plan.steps) do
        local g = byNode[s.nodeID]
        if not g then
            g = { nodeID = s.nodeID, entry = s.entry,
                fromRank = s.fromRank, toRank = s.toRank, points = 0 }
            byNode[s.nodeID] = g
            groups[#groups + 1] = g
        end
        g.toRank = s.toRank
        g.points = g.points + 1
    end
    for _, g in ipairs(groups) do
        local node = catalog.nodes[g.nodeID]
        local entry = node and node.entryByID[g.entry]
        local name = (entry and entry.name) or Model.NodeName(catalog, g.nodeID)
        lines[#lines + 1] = string.format("|cffffd200%s|r — rank %d to %d%s",
            name, g.fromRank, g.toRank,
            g.points > 1 and string.format(" (+%d points)", g.points) or "")
        local def = describe and entry and describe(entry) or nil
        if def and def ~= "" then
            lines[#lines + 1] = "    " .. def
        end
    end
    lines[#lines + 1] = ""
    local after = AfterBuild(live, plan)
    local diff = Summary.DiffLines(
        Summary.BuildLines(catalog, live),
        Summary.BuildLines(catalog, after))
    local any = false
    for _, l in ipairs(diff.gain) do
        lines[#lines + 1] = "Gain: " .. Summary.DisplayText(l)
        any = true
    end
    for _, ch in ipairs(diff.changed) do
        lines[#lines + 1] = "Change: " .. ch.old .. " -> " .. ch.new
        any = true
    end
    for _, l in ipairs(diff.lose) do
        lines[#lines + 1] = "Lose: " .. Summary.DisplayText(l)
        any = true
    end
    if not any then
        lines[#lines + 1] =
            "Gain: nothing catalogued yet for these points — effect not yet catalogued."
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Nothing already spent will be refunded."
    return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------------------
-- Environment: every game touch in one table, injectable by tests.
-- ---------------------------------------------------------------------------
local function DefaultDescribe(entry)
    if not entry.spellID then return nil end
    local fn = C("C_Spell", "GetSpellDescription")
    if type(fn) ~= "function" then return nil end
    local ok, text = pcall(fn, entry.spellID)
    if ok and type(text) == "string" and text ~= ""
        and not (type(issecretvalue) == "function" and issecretvalue(text)) then
        return text
    end
    return nil
end

function Apply.DefaultEnv()
    return {
        inCombat = function()
            return type(InCombatLockdown) == "function" and InCombatLockdown()
        end,
        fetchCatalog = function() return ITCH.Adapter.FetchClassCatalog() end,
        canEdit = function()
            local fn = C("C_ClassTalents", "CanEditTalents")
            if type(fn) ~= "function" then return true end
            local ok, can, reason = pcall(fn)
            if not ok then return false, nil end
            return can == true, reason
        end,
        staged = function(configID)
            local fn = C("C_Traits", "ConfigHasStagedChanges")
            if type(fn) ~= "function" then return false end
            local ok, v = pcall(fn, configID)
            return ok and v == true
        end,
        purchase = function(configID, nodeID)
            local fn = C("C_Traits", "PurchaseRank")
            if type(fn) ~= "function" then return false end
            local ok, v = pcall(fn, configID, nodeID)
            return ok and v == true
        end,
        commit = function(configID)
            local fn = C("C_ClassTalents", "CommitConfig")
                or C("C_Traits", "CommitConfig")
            if type(fn) ~= "function" then return false end
            local ok, v = pcall(fn, configID)
            return ok and v ~= false
        end,
        rollback = function(configID)
            local fn = C("C_Traits", "RollbackConfig")
            if type(fn) ~= "function" then return false end
            local ok, v = pcall(fn, configID)
            return ok and v ~= false
        end,
        describe = DefaultDescribe,
        after = function(delay, fn)
            if C_Timer and C_Timer.After then C_Timer.After(delay, fn) end
        end,
        report = function(msg) ITCH.Print(msg) end,
    }
end

-- Evaluate the trigger. Returns offer {catalog,live,guide,plan,body}
-- or nil + reason. Every gate silent: no popup is the answer.
function Apply.Evaluate(env)
    env = env or Apply.DefaultEnv()
    if env.inCombat() then return nil, "combat" end
    if not Guide.IsLocked("talents") then return nil, "no followed build" end
    local catalog = env.fetchCatalog()
    if not catalog then return nil, "no catalog" end
    if catalog.stagedChanges or env.staged(catalog.configID) then
        return nil, "staged changes already present"
    end
    local can = env.canEdit()
    if not can then return nil, "talents cannot be changed right now" end
    local live = Model.BuildFromCatalog(catalog)
    local status = Guide.Status("talents", catalog, live)
    if status.classMismatch then return nil, "another class's build" end
    if not status.ok then return nil, "live build diverged" end
    local guide = Guide.Target("talents")
    local plan, reason = Apply.Plan(catalog, live, guide, catalog.unspent)
    if not plan then return nil, reason end
    return {
        catalog = catalog, live = live, guide = guide, plan = plan,
        body = Apply.BodyText(catalog, live, guide, plan, env.describe),
    }
end

-- ---------------------------------------------------------------------------
-- Execute a confirmed plan. Re-checks combat/staged/canEdit at run
-- time (the popup may have sat open), purchases in plan order
-- (multi-pass so a parent placed this apply unlocks its child),
-- stops at the first refusal, rolls staged points back, commits
-- once, verifies by re-read. report(msg) carries every outcome.
-- ---------------------------------------------------------------------------
function Apply.Execute(offer, env)
    env = env or Apply.DefaultEnv()
    local catalog, plan = offer.catalog, offer.plan
    local configID = catalog.configID
    local function fail(msg)
        env.report(msg)
        return false, msg
    end
    if env.inCombat() then
        return fail("Apply stopped: you are in combat. Nothing was spent.")
    end
    if env.staged(configID) then
        return fail("Apply stopped: the talent window already holds unapplied changes. Apply or discard them there first.")
    end
    local can, reason = env.canEdit()
    if not can then
        return fail("Apply stopped: talents cannot be changed right now"
            .. (reason and (" (" .. tostring(reason) .. ")") or "") .. ".")
    end
    local remaining = {}
    for i, s in ipairs(plan.steps) do remaining[i] = s end
    local placed = 0
    local progress = true
    while #remaining > 0 and progress do
        progress = false
        local nextRound = {}
        for _, s in ipairs(remaining) do
            if env.purchase(configID, s.nodeID) then
                placed = placed + 1
                progress = true
            else
                nextRound[#nextRound + 1] = s
            end
        end
        remaining = nextRound
    end
    if #remaining > 0 then
        local s = remaining[1]
        local name = Model.NodeName(catalog, s.nodeID)
        if placed > 0 and env.staged(configID) then
            if env.rollback(configID) then
                return fail(string.format(
                    "Apply stopped: the game refused %s. The %d staged point%s were rolled back — your talents are untouched.",
                    name, placed, placed == 1 and "" or "s"))
            end
            return fail(string.format(
                "Apply stopped: the game refused %s, and the staged points could not be rolled back. Open the talent window and apply or discard what is staged there.",
                name))
        end
        return fail(string.format(
            "Apply stopped: the game refused %s. Nothing was spent.", name))
    end
    -- A purchase can land directly with nothing staged (FTM's
    -- engine handles both); only commit when something is staged.
    if env.staged(configID) then
        if not env.commit(configID) then
            if env.rollback(configID) then
                return fail("Apply failed: the game refused to save the points. They were rolled back — your talents are untouched.")
            end
            return fail("Apply failed: the game refused to save the points and they could not be rolled back. Open the talent window and apply or discard what is staged there.")
        end
    end
    -- Verify-after: commit is asynchronous; re-read and compare,
    -- retry the check (never the purchase) a few times.
    local tries = 0
    local function verify()
        tries = tries + 1
        local fresh = env.fetchCatalog()
        local matched = false
        if fresh then
            matched = true
            for _, s in ipairs(plan.steps) do
                local node = fresh.nodes[s.nodeID]
                if not node or (node.committedRank or 0) < s.toRank then
                    matched = false
                    break
                end
            end
        end
        if matched then
            env.report(string.format("Applied %d point%s toward the build you're following.",
                plan.count, plan.count == 1 and "" or "s"))
            if ITCH.UI and ITCH.UI.RefreshAll then ITCH.UI.RefreshAll("talents") end
        elseif tries < 4 then
            env.after(0.5, verify)
        else
            env.report("Apply sent, but the talent tree does not show the points yet. Check your talent window before spending more.")
            Note("error", "Apply verify did not match after retries")
        end
    end
    env.after(0.5, verify)
    return true
end

-- ---------------------------------------------------------------------------
-- Popup: house dress, movable, re-centres over the talent window
-- on each open, sizes to its text (scrolls past a cap no taller
-- than the talent window).
-- ---------------------------------------------------------------------------
local popup = nil
local currentOffer = nil

local function MakeHouseButton(parent, text, w, x, y, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w, 22)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(0.23, 0.06, 0.05, 1)
    b:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetAllPoints(b)
    fs:SetTextColor(1, 0.87, 0.60)
    b:SetFontString(fs)
    b._label = fs
    local hi = b:CreateTexture()
    hi:SetAllPoints(b)
    hi:SetColorTexture(1, 0.85, 0.4, 0.16)
    b:SetHighlightTexture(hi)
    b:SetText(text)
    fs:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function GetPopup()
    if popup then return popup end
    local f = CreateFrame("Frame", "ITCHApplyPopup", UIParent, "BackdropTemplate")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:Hide()
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -10)
    title:SetTextColor(1, 0.82, 0)
    title:SetText("Apply waiting points?")
    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -38)
    local body = CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(body)
    local text = body:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetTextColor(0.92, 0.90, 0.84)
    popup = { frame = f, title = title, scroll = scroll, body = body, text = text }
    popup.applyBtn = MakeHouseButton(f, "Apply", 110, 14, -100, function()
        local offer = currentOffer
        Apply.Hide()
        if offer then Apply.Execute(offer, Apply.env) end
    end)
    popup.cancelBtn = MakeHouseButton(f, "Cancel", 110, 134, -100, function()
        Apply.Hide()
    end)
    return popup
end

function Apply.Hide()
    currentOffer = nil
    if popup then popup.frame:Hide() end
end

function Apply.IsShown()
    return popup ~= nil and popup.frame:IsShown()
end

-- Show the offer over the talent window (re-centred every open).
function Apply.Show(offer, anchorFrame)
    local p = GetPopup()
    currentOffer = offer
    local W = 520
    p.text:SetWidth(W - 28 - 24)
    p.text:SetText(offer.body)
    local textH = p.text:GetStringHeight() or 60
    local screenH = UIParent and UIParent:GetHeight() or 900
    -- Cap (1.0.37): never taller than the talent window it sits
    -- over, and never a screen tower — body scrolls past the cap.
    -- Chrome around the body is 38 + 12 + 22 + 14 = 86.
    local cap = math.min(480, screenH - 220)
    local anchorH = anchorFrame and anchorFrame:GetHeight() or nil
    if anchorH and anchorH > 0 then
        cap = math.min(cap, anchorH - 86)
    end
    local bodyH = math.min(textH, math.max(80, cap))
    p.frame:SetSize(W, 38 + bodyH + 12 + 22 + 14)
    p.scroll:SetSize(W - 28, bodyH)
    p.body:SetSize(W - 28 - 24, textH)
    p.applyBtn:ClearAllPoints()
    p.applyBtn:SetPoint("BOTTOMLEFT", p.frame, "BOTTOMLEFT", 14, 14)
    p.cancelBtn:ClearAllPoints()
    p.cancelBtn:SetPoint("BOTTOMLEFT", p.frame, "BOTTOMLEFT", 134, 14)
    p.frame:ClearAllPoints()
    if anchorFrame then
        p.frame:SetPoint("CENTER", anchorFrame, "CENTER", 0, 0)
    else
        p.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    p.frame:Show()
    return p
end

function Apply.GetPopup() return popup end
function Apply.CurrentOffer() return currentOffer end

-- Trigger: talent window opened. Silent when any gate says no.
function Apply.MaybeOffer(env)
    local offer = Apply.Evaluate(env or Apply.env)
    if not offer then return nil end
    local psf = _G.PlayerSpellsFrame
    Apply.Show(offer, psf and psf.TalentsFrame or nil)
    return offer
end

-- Hook TalentsFrame OnShow, load-on-demand like FrameButtons.
local hooked = false
function Apply.TryHook()
    if hooked then return true end
    local psf = _G.PlayerSpellsFrame
    local tf = psf and psf.TalentsFrame
    if not tf then return false end
    tf:HookScript("OnShow", function() Apply.MaybeOffer() end)
    hooked = true
    return true
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        Apply.Hide()
    else
        Apply.TryHook()
    end
end)

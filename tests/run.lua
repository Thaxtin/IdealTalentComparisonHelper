-- ITCH 1.0.0 regression suite. Run: lua tests/run.lua  (cwd = addon root)
local Harness = dofile("tests/harness.lua")
local F = dofile("tests/fixtures.lua")
local ITCH = Harness.LoadAddon(".")

local Model, Summary, Guide, Store, IE =
    ITCH.Model, ITCH.Summary, ITCH.Guide, ITCH.Store, ITCH.ImportExport

local passed, failed, failures = 0, 0, {}
local function check(name, cond, extra)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        failures[#failures + 1] = name .. (extra and (" — " .. tostring(extra)) or "")
    end
end
local function eq(name, a, b)
    check(name, a == b, "got " .. tostring(a) .. ", want " .. tostring(b))
end
local function contains(name, haystack, needle)
    check(name, type(haystack) == "string" and haystack:find(needle, 1, true) ~= nil,
        "missing '" .. needle .. "' in: " .. tostring(haystack):sub(1, 200))
end
local function linesText(lines)
    local t = {}
    for _, l in ipairs(lines) do t[#t + 1] = (type(l) == "table" and l.text) or l end
    return table.concat(t, "\n")
end
local function buildsEqual(a, b)
    for nodeID, p in pairs(a.nodes) do
        local q = b.nodes[nodeID]
        if not q or q.rank ~= p.rank or q.entry ~= p.entry then return false end
    end
    for nodeID, p in pairs(b.nodes) do
        if not a.nodes[nodeID] then return false end
    end
    return true
end

-- ===========================================================================
-- S1 — Live read against the recorded-style fixture walk
-- ===========================================================================
F.InstallWarlockClient()
F.InstallLegacyClient()
local catalog, err = ITCH.Adapter.FetchClassCatalog()
check("S1 catalog returned", catalog ~= nil, err)
eq("S1 node count", #catalog.nodeOrder, 52)
eq("S1 group count", #catalog.groups, 3)
eq("S1 unspent read", catalog.unspent, 0)
local live = Model.BuildFromCatalog(catalog, "Live")
local split = Model.Split(live, catalog)
eq("S1 split Affliction", split[1], 11)
eq("S1 split Demonology", split[2], 15)
eq("S1 split Destruction", split[3], 0)
eq("S1 total placed", Model.PointsPlaced(live), 26)
contains("S1 auto-name", Model.AutoName(live, catalog, "Live"), "11/15/0")

-- ===========================================================================
-- S2 — THE zero-unspent sandbox (the case that killed 0.2.0)
-- ===========================================================================
local sandbox = Model.Clone(live)
sandbox.source = "sandbox"
local suppID = F.warlockByName["Suppression"]
local ok, reason = Model.TryRemovePoint(catalog, sandbox, suppID)
check("S2 remove works at 0 unspent", ok, reason)
eq("S2 rank after remove", Model.GetRank(sandbox, suppID), 4)
local isbID = F.warlockByName["Improved Shadow Bolt"]
for _ = 1, 5 do Model.TryAddPoint(catalog, sandbox, isbID) end
eq("S2 added in empty tree", Model.GetRank(sandbox, isbID), 5)
check("S2 sandbox exceeds live total", Model.PointsPlaced(sandbox) > 26,
    Model.PointsPlaced(sandbox))
local cmp = linesText(Summary.CompareText(catalog, live, sandbox, "Live", "Sandbox"))
contains("S2 compare shows gains", cmp, "Gained")
contains("S2 compare shows the new talent", cmp, "Shadow Bolt critical")
-- live build untouched by sandbox edits
eq("S2 live untouched", Model.GetRank(live, suppID), 5)

-- ===========================================================================
-- S3 — Gates, prerequisites, max rank: refusals with reasons
-- ===========================================================================
local fresh = Model.NewBuild("Sandbox", "sandbox")
local wrackID = F.warlockByName["Wrack"]
ok, reason = Model.TryAddPoint(catalog, fresh, wrackID)
check("S3 gate refuses", not ok)
contains("S3 gate reason names the need", reason, "points spent in Affliction")
-- Fill Affliction progressively (greedy passes respect gates as they open)
local affNodes = {}
for _, nodeID in ipairs(catalog.nodeOrder) do
    if catalog.nodes[nodeID].groupIndex == 1 and nodeID ~= wrackID then
        affNodes[#affNodes + 1] = nodeID
    end
end
local progress = true
while progress do
    progress = false
    for _, nodeID in ipairs(affNodes) do
        local want = catalog.nodes[nodeID].maxRanks
        if Model.GetRank(fresh, nodeID) < want then
            if Model.TryAddPoint(catalog, fresh, nodeID) then progress = true end
        end
    end
end
ok, reason = Model.TryAddPoint(catalog, fresh, wrackID)
check("S3 capstone placeable once gates+prereq met", ok, reason)

local fresh2 = Model.NewBuild("Sandbox", "sandbox")
local function addN(build, name, n)
    local id = F.warlockByName[name]
    for _ = 1, n do Model.TryAddPoint(catalog, build, id) end
end
addN(fresh2, "Improved Life Tap", 2)
addN(fresh2, "Suppression", 5)
addN(fresh2, "Improved Corruption", 5)
addN(fresh2, "Grim Reach", 2)
addN(fresh2, "Soul Harvest", 1) -- 15 Affliction points: CoE's gate met
local coeID = F.warlockByName["Curse of Exhaustion"]
ok, reason = Model.TryAddPoint(catalog, fresh2, coeID)
check("S3 prereq refuses", not ok)
-- The 2026-12-20 capture types the Amplify Curse -> Curse of
-- Exhaustion edge 2 (sufficient), not 3: the refusal is the
-- sufficient-rule message, which names the mechanic rather than
-- the parent. (The old fixture stamped this edge type 3 -- its
-- invention; the full-rank message is covered on S16's synthetic
-- catalog.)
contains("S3 prereq reason", reason, "requires one of its preceding talents first")
addN(fresh2, "Amplify Curse", 1)
ok, reason = Model.TryAddPoint(catalog, fresh2, coeID)
check("S3 prereq satisfied", ok, reason)
ok, reason = Model.TryAddPoint(catalog, fresh2, F.warlockByName["Suppression"])
check("S3 max rank refuses", not ok)
contains("S3 max rank reason", reason, "maximum rank")

-- ===========================================================================
-- S4 — Synthetic catalog: choice switching, sufficient edges, stranding
-- ===========================================================================
local syn = F.SyntheticCatalog()
local sb = Model.NewBuild("Sandbox", "sandbox")
ok, reason = Model.TryAddPoint(syn, sb, 5)
check("S4 sufficient-edge refuses with none held", not ok)
Model.TryAddPoint(syn, sb, 1)
ok, reason = Model.TryAddPoint(syn, sb, 2)
check("S4 gate refuses before other points", not ok)
ok, reason = Model.TryAddPoint(syn, sb, 5)
check("S4 sufficient-edge satisfied by one parent", ok, reason)
-- Beta's gate counts points from OTHER nodes: Alpha 1 + Echo 1 = 2.
ok, reason = Model.TryAddPoint(syn, sb, 2)
check("S4 gate satisfied", ok, reason)
-- 1.0.5: a required parent must be FULLY ranked — Beta at 1 of 2 no
-- longer opens Delta (the rule is covered in depth in S16); max it.
ok, reason = Model.TryAddPoint(syn, sb, 2)
check("S4 required parent maxed", ok, reason)
ok, reason = Model.TryAddPoint(syn, sb, 4)
check("S4 required-edge satisfied", ok, reason)
ok, reason = Model.TryRemovePoint(syn, sb, 2)
check("S4 removal that strands is refused", not ok)
contains("S4 strand reason", reason, "would break the build")
Model.TryAddPoint(syn, sb, 3)
local linesFire = linesText(Summary.BuildLines(syn, sb))
ok, reason = Model.TrySwitchChoice(syn, sb, 3, 302)
check("S4 choice switch works", ok, reason)
eq("S4 choice rank preserved", Model.GetRank(sb, 3), 1)
local linesFrost = linesText(Summary.BuildLines(syn, sb))
local swapDiff = Summary.DiffLines(Summary.BuildLines(syn, (function()
    local b = Model.Clone(sb) b.nodes[3] = { entry = 301, rank = 1 } return b
end)()), Summary.BuildLines(syn, sb))
check("S4 choice swap diffs as loss+gain",
    #swapDiff.lose == 1 and #swapDiff.gain == 1
    and swapDiff.lose[1].text:find("Choice Fire", 1, true) ~= nil
    and swapDiff.gain[1].text:find("Choice Frost", 1, true) ~= nil)

-- ===========================================================================
-- S5 — Diff correctness: rank up, rank down, gain, loss
-- ===========================================================================
local function warlockBuild(picks)
    local b = Model.NewBuild("B", "sandbox")
    for name, rank in pairs(picks) do
        local id = F.warlockByName[name]
        local node = catalog.nodes[id]
        b.nodes[id] = { entry = node.entries[1].entryID, rank = rank }
    end
    return b
end
local dUp = Summary.DiffLines(
    Summary.BuildLines(catalog, warlockBuild({ Suppression = 2 })),
    Summary.BuildLines(catalog, warlockBuild({ Suppression = 3 })))
check("S5 rank-up lands in changed", #dUp.changed >= 1 and #dUp.gain == 0 and #dUp.lose == 0)
contains("S5 rank-up old number", dUp.changed[1].old, "by 2%")
contains("S5 rank-up new number", dUp.changed[1].new, "by 3%")
local dDown = Summary.DiffLines(
    Summary.BuildLines(catalog, warlockBuild({ Suppression = 3 })),
    Summary.BuildLines(catalog, warlockBuild({ Suppression = 2 })))
check("S5 rank-down lands in changed", #dDown.changed >= 1)
local dGain = Summary.DiffLines(
    Summary.BuildLines(catalog, warlockBuild({})),
    Summary.BuildLines(catalog, warlockBuild({ ["Siphon Life"] = 1 })))
check("S5 gain detected", #dGain.gain == 1 and #dGain.lose == 0)
contains("S5 gain line", dGain.gain[1].text, "Gain Siphon Life")
local dLose = Summary.DiffLines(
    Summary.BuildLines(catalog, warlockBuild({ ["Siphon Life"] = 1 })),
    Summary.BuildLines(catalog, warlockBuild({})))
check("S5 loss detected", #dLose.lose == 1 and #dLose.gain == 0)

-- ===========================================================================
-- S6 — Effect DB honesty: partials, live-verified, uncatalogued
-- ===========================================================================
local brand1 = linesText(Summary.BuildLines(catalog, warlockBuild({ ["Demonic Brand"] = 1 })))
contains("S6 Demonic Brand r1 pet row (live)", brand1, "34 to 37")
local brand2 = linesText(Summary.BuildLines(catalog, warlockBuild({ ["Demonic Brand"] = 2 })))
contains("S6 Demonic Brand r2 threat number", brand2, "33% less threat")
contains("S6 Demonic Brand r2 partial honesty", brand2, "not yet catalogued at this rank")
check("S6 Demonic Brand r2 pet row absent", brand2:find("34 to 37", 1, true) == nil)
local wrackLine = linesText(Summary.BuildLines(catalog, warlockBuild({ Wrack = 1 })))
contains("S6 Wrack live number", wrackLine, "45 Shadow damage")
local mageSyn = F.SyntheticCatalog()
mageSyn.classFile = "MAGE"
local mageBuild = Model.NewBuild("B", "sandbox")
mageBuild.nodes[1] = { entry = 101, rank = 2 }
local mageLines = linesText(Summary.BuildLines(mageSyn, mageBuild))
contains("S6 other class renders uncatalogued", mageLines, "not yet catalogued")

-- ===========================================================================
-- S7 — Guide: subset, violation, progress, next point, Auto, level view
-- ===========================================================================
_G.ITCHDB = nil
_G.IdealTalentComparisonHelperDB = nil
Store.Init()
local guideBuild = Model.Clone(live)
Model.TryAddPoint(catalog, guideBuild, F.warlockByName["Unholy Power"])
Model.TryAddPoint(catalog, guideBuild, F.warlockByName["Unholy Power"])
Guide.Lock("talents", guideBuild, "test guide")
check("S7 locked", Guide.IsLocked("talents"))
local st = Guide.Status("talents", catalog, live)
check("S7 subset holds", st.ok == true, st.divergence)
eq("S7 progress matched", st.matched, 26)
eq("S7 progress total", st.total, 28)
eq("S7 next point", st.nextNode, F.warlockByName["Unholy Power"])
local liveBad = Model.Clone(live)
local ruinID = F.warlockByName["Ruin"]
liveBad.nodes[ruinID] = { entry = catalog.nodes[ruinID].entries[1].entryID, rank = 1 }
local stBad = Guide.Status("talents", catalog, liveBad)
check("S7 violation flagged", stBad.ok == false)
contains("S7 violation message", stBad.divergence, "Ruin")
Guide.SetAuto("talents", false)
check("S7 Auto Off never unlocks", Guide.IsLocked("talents"))
Guide.Unlock("talents")
check("S7 unlock works", not Guide.IsLocked("talents"))
Guide.SetAuto("talents", true, guideBuild, "auto guide")
check("S7 Auto On auto-locks", Guide.IsLocked("talents") and Guide.IsAuto("talents"))
-- Level view greying: a 30-point guide order; level 20 allows 11 points.
local g30 = Model.NewBuild("G", "saved")
g30.order = {}
local ids = {}
for nodeID in pairs(catalog.nodes) do ids[#ids + 1] = nodeID end
table.sort(ids)
for i = 1, 30 do g30.order[i] = ids[(i - 1) % #ids + 1] end
g30.nodes[g30.order[30]] = { entry = catalog.nodes[g30.order[30]].entries[1].entryID, rank = 1 }
local greyed, allowance = Guide.GreyedAtLevel(catalog, g30, 20)
eq("S7 level allowance", allowance, 11)
check("S7 late guide point greyed", greyed[g30.order[30]] == true)
check("S7 early guide point not greyed", greyed[g30.order[1]] ~= true)

-- ===========================================================================
-- S8 — Import/export round-trips + corrupt rejection
-- ===========================================================================
local src = Model.NewBuild("Sandbox", "sandbox")
addN(src, "Improved Life Tap", 2)
addN(src, "Suppression", 5)
addN(src, "Improved Corruption", 5)
addN(src, "Grim Reach", 2)
addN(src, "Improved Health Funnel", 2)
addN(src, "Demonic Embrace", 5)
addN(src, "Improved Imp", 3)
src.label = Model.AutoName(src, catalog, "Sandbox")

local function roundTrip(format)
    local s, e1 = IE.Encode(format, catalog, src)
    check("S8 " .. format .. " encodes", s ~= nil, e1)
    if not s then return end
    local back, noteOrErr = IE.Parse(s, catalog)
    check("S8 " .. format .. " round-trips", back ~= nil and buildsEqual(back, src),
        noteOrErr)
    return back
end
roundTrip("wowhead")
roundTrip("mobalytics")
roundTrip("itch")
local ivBack = roundTrip("icyveins")
check("S8 icyveins keeps real order", ivBack and ivBack.orderDerived == false)
local gs = IE.EncodeGameString(catalog, src, 0, 2)
local gsBack, gsNote = IE.Parse(gs, catalog)
check("S8 game string round-trips", gsBack ~= nil and buildsEqual(gsBack, src), gsNote)
check("S8 game string discloses derived order", gsBack and gsBack.orderDerived == true)
local dec, decErr = IE.DecodeGameString(catalog, "CIdBa0K/6f")
check("S8 probe prefix handled honestly", dec == nil and decErr ~= nil, decErr)
-- Corrupt inputs
local good = IE.EncodeITCH(catalog, src)
local tampered = good:sub(1, -2) .. (good:sub(-1) == "0" and "1" or "0")
local tb, tErr = IE.Parse(tampered, catalog)
check("S8 tampered ITCH string rejected", tb == nil)
contains("S8 tamper reason", tErr, "check code")
-- The over-max fixture is in the REAL link shape (vkndmh…_t<n>):
-- the old bare-digit fixture was the trap that hid the Wowhead break
-- (1.0.2) — it must pass the marker gate and fail on the digit itself.
local badWow = "https://www.wowhead.com/forever/talent-calc/warlock/vkndmh999-0000000000-000000000000_t0"
local bw, bwErr = IE.Parse(badWow, catalog)
check("S8 wowhead over-max rejected", bw == nil)
contains("S8 wowhead reason", bwErr, "maximum")
local bi, biErr = IE.Parse("https://www.icy-veins.com/wow-forever/warlock-talent-calculator#tc-Z", catalog)
check("S8 icyveins unplaceable rejected", bi == nil, biErr)
local junk, junkErr = IE.Parse("hello world, not a build", catalog)
check("S8 junk rejected with explanation", junk == nil and junkErr ~= nil)

-- ===========================================================================
-- S9 — Save / load through Store
-- ===========================================================================
_G.ITCHDB = nil
_G.IdealTalentComparisonHelperDB = nil
Store.Init()
local rec = Model.ToRecord(src)
check("S9 save stores", Store.SaveBuild("talents", "WARLOCK", "Test Save", rec))
eq("S9 list saves", #Store.ListSaves("talents", "WARLOCK"), 1)
local loaded = Model.FromRecord(Store.GetSave("talents", "WARLOCK", "Test Save"))
check("S9 load round-trips", buildsEqual(loaded, src))
Store.DeleteSave("talents", "WARLOCK", "Test Save")
eq("S9 delete works", #Store.ListSaves("talents", "WARLOCK"), 0)

-- ===========================================================================
-- S10 — Legacy: live read, summary honesty, sandbox, ITCH-string only
-- ===========================================================================
local legacy, lerr = ITCH.Adapter.FetchLegacyCatalog()
check("S10 legacy catalog returned", legacy ~= nil, lerr)
eq("S10 legacy groups", #legacy.groups, 3)
eq("S10 legacy nodes", #legacy.nodeOrder, 21)
eq("S10 legacy cap read live", legacy.cap, 16)
eq("S10 legacy unspent", legacy.unspent, 2)
eq("S10 legacy spent", legacy.spent, 3)
local legacyLive = Model.BuildFromCatalog(legacy, "Live Legacy")
eq("S10 Well Rested committed", Model.GetRank(legacyLive, F.legacyByName["Well Rested"]), 3)
local legacyLines = linesText(Summary.BuildLines(legacy, legacyLive))
contains("S10 Well Rested numbers", legacyLines, "accumulates 12% faster")
contains("S10 Well Rested cap line", legacyLines, "cap is increased by 12%")
local legacySandbox = Model.Clone(legacyLive)
legacySandbox.source = "sandbox"
-- 1.0.5: Talented's required parent (Well Rested) must be fully
-- ranked; the live build holds it at 3 of 5, so max it in the
-- sandbox before Talented can be placed.
Model.TryAddPoint(legacy, legacySandbox, F.legacyByName["Well Rested"])
Model.TryAddPoint(legacy, legacySandbox, F.legacyByName["Well Rested"])
ok, reason = Model.TryAddPoint(legacy, legacySandbox, F.legacyByName["Talented"])
check("S10 legacy sandbox add (prereq held)", ok, reason)
local legacyLines2 = linesText(Summary.BuildLines(legacy, legacySandbox))
contains("S10 uncatalogued perk is honest", legacyLines2, "Talented — effect not yet catalogued.")
local legacyStr = IE.EncodeITCH(legacy, legacySandbox)
local legacyBack, lbErr = IE.Parse(legacyStr, legacy)
check("S10 legacy ITCH string round-trips",
    legacyBack ~= nil and buildsEqual(legacyBack, legacySandbox), lbErr)
local crossParse, crossErr = IE.Parse(IE.Encode("wowhead", catalog, src), legacy)
check("S10 talent link refused on Legacy tab", crossParse == nil)
contains("S10 legacy refusal explains", crossErr, "ITCH strings")

-- ===========================================================================
-- S11 — UI: build, layout assertions, click flow at zero unspent
-- ===========================================================================
_G.ITCHDB = nil
_G.IdealTalentComparisonHelperDB = nil
Store.Init()
ITCH.UI.Build()
eq("S11 window title", ITCH.UI.titleLabel:GetText(), "Ideal Talent Comparison Helper v1.0.26")
ITCH.UI.ShowPage("talents")
local page = ITCH.UI.pages.talents
check("S11 left panel holds live", page.left.build ~= nil and page.left.build.source == "live")
check("S11 right panel holds sandbox", page.right.build ~= nil and page.right.build.source == "sandbox")
local function rectsOverlap(a, b)
    return a.left < b.right and b.left < a.right and a.top < b.bottom and b.top < a.bottom
end
local function rectInside(inner, outer)
    return inner.left >= outer.left and inner.right <= outer.right
        and inner.top >= outer.top and inner.bottom <= outer.bottom
end
-- 1.0.17: the summaries live in the page-level band now, not in
-- per-panel regions — the zone discipline is the same (the band
-- can never render under a tree) at the page's scale.
for _, kind in ipairs({ "talents", "legacy" }) do
    ITCH.UI.ShowPage(kind)
    local pg = ITCH.UI.pages[kind]
    for _, side in ipairs({ "left", "right" }) do
        local panel = pg[side]
        local treeR = panel.treeRegion:GetRect()
        local panelR = panel.frame:GetRect()
        check("S11 tree region inside panel (" .. kind .. " " .. side .. ")",
            rectInside(treeR, panelR))
    end
    local bandR = pg.bandBox.scroll:GetRect()
    local leftR = pg.left.frame:GetRect()
    check("S11 band below the panels (" .. kind .. ")",
        bandR.top >= leftR.bottom,
        "band top " .. bandR.top .. " vs panel bottom " .. leftR.bottom)
    check("S11 band disjoint from the panels (" .. kind .. ")",
        not rectsOverlap(bandR, leftR))
end
ITCH.UI.ShowPage("talents")
page = ITCH.UI.pages.talents
-- Zero-unspent click flow: sandbox starts as a copy of live (26 points).
local before = Model.GetRank(page.right.build, suppID)
page.right:OnTileClick(catalog.nodes[suppID], "RightButton")
eq("S11 UI remove at 0 unspent", Model.GetRank(page.right.build, suppID), before - 1)
page.right:OnTileClick(catalog.nodes[isbID], "LeftButton")
eq("S11 UI add in sandbox", Model.GetRank(page.right.build, isbID), 1)
-- The band's middle column carries the sandbox's gain (1.0.17):
-- the row for the added talent shows its figure, signed +.
local bandGain = false
for _, rf in ipairs(page.bandRows) do
    if rf.frame:IsShown()
        and rf.rightText:GetText():find("Shadow Bolt", 1, true)
        and rf.midText:GetText():find("+", 1, true) then
        bandGain = true
    end
end
check("S11 band shows the sandbox gain in the middle column", bandGain)
page.left:OnTileClick(catalog.nodes[isbID], "LeftButton")
contains("S11 live panel refuses edits plainly", page.left.status, "live build")
check("S11 live build unchanged", Model.GetRank(page.left.build, isbID) == 0)
-- Minimap tick + button (1.0.25, FIX-1025 §1b: the tick
-- lives in each page's guide bar now; the window-level
-- exposure is gone — S34 carries the seat's own rows).
check("S11 minimap tick exists", ITCH.UI.pages.talents.minimapTick ~= nil)
ITCH.Minimap.ApplyVisibility()
local btn = _G.ITCHMinimapButton
check("S11 minimap button created+shown", btn ~= nil and btn:IsShown())
Store.SetSetting("showMinimapButton", false)
ITCH.Minimap.ApplyVisibility()
check("S11 minimap button hides", btn:IsShown() == false)
Store.SetSetting("showMinimapButton", true)
ITCH.Minimap.ApplyVisibility()
btn:FireScript("OnClick")
check("S11 minimap click opens window", ITCH.UI.frame:IsShown())

-- ===========================================================================
-- S12 — What's New: fresh installs silent; the update chat line
-- is deleted outright since 1.0.26 (SOP §18 evening amendment) —
-- bookkeeping stands, nothing prints
-- ===========================================================================
Harness.chatWindows = { [1] = "General" }
_G.ITCHDB = nil
_G.IdealTalentComparisonHelperDB = nil
Store.Init()
Harness.chatLog = {}
ITCH.Core.CheckWhatsNew()
eq("S12 fresh install silent", #Harness.chatLog, 0)
check("S12 fresh install marked", IdealTalentComparisonHelperDB.everInstalled == true)
_G.ITCHDB = nil
_G.IdealTalentComparisonHelperDB = nil
Store.Init()
IdealTalentComparisonHelperDB.everInstalled = true
IdealTalentComparisonHelperDB.whatsNewSeen = {}
Harness.chatLog = {}
ITCH.Core.CheckWhatsNew()
eq("S12 update login prints nothing", #Harness.chatLog, 0)
check("S12 update seen-state recorded",
    IdealTalentComparisonHelperDB.whatsNewSeen[ITCH.VERSION] == true)
ITCH.Core.CheckWhatsNew()
eq("S12 second login still silent", #Harness.chatLog, 0)
-- Test-frame routing: with a "Test" chat window, prints land there.
Harness.chatWindows = { [1] = "General", [2] = "Test" }
Harness.chatLog = {}
ITCH.Print("routing probe")
eq("S12 print routed to Test frame", Harness.chatLog[1] and Harness.chatLog[1].frame, "ChatFrame2")
Harness.chatWindows = { [1] = "General" }

-- ===========================================================================
-- S13 — Backdrop-template discipline (the class that crashed 1.0.0 in game:
-- SetBackdrop on frames created without BackdropTemplate; the old harness
-- stub provided the method unconditionally, so the suite stayed green
-- while the real client died on first open)
-- ===========================================================================
-- (a) The harness itself must model the gate honestly.
local plainFrame = CreateFrame("Frame")
check("S13 harness withholds SetBackdrop without the template",
    plainFrame.SetBackdrop == nil)
local backedFrame = CreateFrame("Frame", nil, nil, "BackdropTemplate")
check("S13 harness grants SetBackdrop with the template",
    type(backedFrame.SetBackdrop) == "function")
check("S13 main window frame carries BackdropTemplate",
    ITCH.UI.frame.hasBackdropTemplate == true)
-- (b) Static scan of the addon sources: every backdrop-method call must
-- sit on a local whose latest preceding creation in the same file
-- (CreateFrame or MakeFrame) names BackdropTemplate. Fail-closed: an
-- unknown receiver fails. SetBackdropBorderSize does not exist on the
-- client at all, template or not, so any call to it fails outright.
-- (Heuristic, not dataflow analysis: it tracks direct local receivers,
-- which is every backdrop call this codebase makes.)
local BACKDROP_CALLS = {
    SetBackdrop = true, GetBackdrop = true,
    SetBackdropColor = true, GetBackdropColor = true,
    SetBackdropBorderColor = true, GetBackdropBorderColor = true,
    ApplyBackdrop = true,
}
local scanFiles = {
    "Core.lua", "Titan.lua", "Store.lua", "Log.lua", "Adapter.lua", "Model.lua", "EffectDB.lua",
    "EffectDB_Warlock.lua", "EffectDB_Legacy.lua", "Summary.lua",
    "Guide.lua", "ImportExport.lua", "UI.lua", "Minimap.lua", "FrameButtons.lua",
}
for _, file in ipairs(scanFiles) do
    local created = {}
    local ln = 0
    for line in io.lines(file) do
        ln = ln + 1
        local var = line:match("local%s+([%a_][%w_]*)%s*=%s*CreateFrame%s*%(")
            or line:match("local%s+([%a_][%w_]*)%s*=%s*MakeFrame%s*%(")
        if var then
            created[var] = line:find("BackdropTemplate", 1, true) ~= nil
        end
        for receiver, method in line:gmatch("([%a_][%w_]*):([%a_][%w_]*)%s*%(") do
            if method == "SetBackdropBorderSize" then
                check("S13 " .. file .. ":" .. ln
                    .. " calls SetBackdropBorderSize (not a client method)", false)
            elseif BACKDROP_CALLS[method] then
                check("S13 " .. file .. ":" .. ln .. " " .. receiver
                    .. ":" .. method .. " on a BackdropTemplate frame",
                    created[receiver] == true,
                    "receiver's creation does not name BackdropTemplate")
            end
        end
    end
end

-- ===========================================================================
-- S14 — 1.0.2: real Wowhead shape, Mobalytics strictness, codec version
-- window + v1 layout, secret-value guards, button basics + .toc version
-- ===========================================================================
-- The version comes from the .toc through the metadata read.
eq("S14 version from toc", ITCH.VERSION, "1.0.26")
eq("S14 version matches metadata", ITCH.VERSION, Harness.addonMeta.Version)

-- Wowhead: the exported link IS the genuine shape, and a genuine link
-- (with the /-separated order segment real links can carry) parses to
-- the same build.
local wowStr = IE.Encode("wowhead", catalog, src)
check("S14 wowhead export carries the marker",
    wowStr ~= nil and wowStr:find("talent-calc/warlock/vkndmh", 1, true) ~= nil
    and wowStr:sub(-3) == "_t0", wowStr)
local wowGenuine, wowNote = IE.Parse(wowStr .. "/order123", catalog)
check("S14 wowhead genuine link parses",
    wowGenuine ~= nil and buildsEqual(wowGenuine, src), wowNote)
-- Bare digits (the pre-1.0.2 fixture shape) and a wrong marker are
-- outdated links: refused with the explanation, never guessed at.
local bareWow, bareErr = IE.Parse(
    "https://www.wowhead.com/forever/talent-calc/warlock/520-3150022000-000000000000", catalog)
check("S14 wowhead bare-digit link refused", bareWow == nil)
contains("S14 wowhead bare-digit reason", bareErr, "out of date")
local oldWow, oldErr = IE.Parse(
    "https://www.wowhead.com/forever/talent-calc/warlock/vabcd520-3150022000-000000000000_t0", catalog)
check("S14 wowhead wrong marker refused", oldWow == nil)
contains("S14 wowhead wrong marker reason", oldErr, "out of date")

-- Mobalytics: a t= value with a stray character used to be silently
-- truncated and imported as a partial build; it must refuse outright.
local mobTrunc, mobErr = IE.Parse(
    "https://mobalytics.gg/wow-forever/talent-calculator?t=520-31x-0000000000", catalog)
check("S14 mobalytics truncated link refused", mobTrunc == nil)
contains("S14 mobalytics truncated reason", mobErr, "end to end")
local mobDash = IE.Parse(
    "https://mobalytics.gg/wow-forever/talent-calculator?t=520-3150022000-", catalog)
check("S14 mobalytics trailing dash refused", mobDash == nil)
-- The class slug, when the URL carries one, is checked like the other
-- adapters check theirs.
local mobClass, mobClassErr = IE.Parse(
    "https://mobalytics.gg/wow-forever/talent-calculator/mage?t=0-0-0", catalog)
check("S14 mobalytics wrong class refused", mobClass == nil)
contains("S14 mobalytics class reason", mobClassErr, "mage")

-- Game-string codec: version 1 has no purchased bit (the v1 decoder
-- used to read one and desync the whole stream), version 3 is inside
-- the window the proven construction accepts, version 4 is refused.
local gs1Back, gs1Note = IE.Parse(IE.EncodeGameString(catalog, src, 0, 1), catalog)
check("S14 game string v1 round-trips",
    gs1Back ~= nil and buildsEqual(gs1Back, src), gs1Note)
local gs3Back, gs3Note = IE.Parse(IE.EncodeGameString(catalog, src, 0, 3), catalog)
check("S14 game string v3 round-trips",
    gs3Back ~= nil and buildsEqual(gs3Back, src), gs3Note)
local gs4Back, gs4Err = IE.DecodeGameString(catalog, IE.EncodeGameString(catalog, src, 0, 4))
check("S14 game string v4 refused", gs4Back == nil)
contains("S14 game string v4 reason", gs4Err, "version")

-- Broker feed: LibStub on the client is a callable table, so the stub
-- is one too and the registration path exercised is the live one.
local brokerObj
local fakeLDB = {
    NewDataObject = function(_, _, obj) brokerObj = obj return obj end,
    GetDataObjectByName = function() return nil end,
}
_G.LibStub = setmetatable({}, { __call = function(_, lib)
    if lib == "LibDataBroker-1.1" then return fakeLDB end
    return nil
end })
ITCH.Titan.RegisterBrokerFeed()
check("S14 broker feed registered", brokerObj ~= nil)
eq("S14 broker feed is a data source", brokerObj and brokerObj.type, "data source")
eq("S14 broker bar label is short name", brokerObj and brokerObj.label, "ITCH")
eq("S14 broker bar text is the talent build", brokerObj and brokerObj.text, "Demonology 11/15/0")
eq("S14 broker tocname", brokerObj and brokerObj.tocname, "IdealTalentComparisonHelper")
local brokerTip = { lines = {} }
function brokerTip:AddLine(text) self.lines[#self.lines + 1] = text end
if brokerObj then brokerObj.OnTooltipShow(brokerTip) end
eq("S14 broker tooltip opens short name + version", brokerTip.lines[1], "ITCH 1.0.26")
_G.LibStub = nil

-- Titan plugin list: the guarded PLAYER_ENTERING_WORLD write puts the
-- full name in the registry Titan's list reads; no button = no error.
ITCH.Titan.FixTitanPluginListName()
_G["TitanPanelIdeal Talent Comparison HelperButton"] = {
    registry = { menuText = "ITCH", menuText_NC = "ITCH" },
}
ITCH.Titan.FixTitanPluginListName()
eq("S14 titan list name is full",
    _G["TitanPanelIdeal Talent Comparison HelperButton"].registry.menuText,
    "Ideal Talent Comparison Helper")
eq("S14 titan list name NC is full",
    _G["TitanPanelIdeal Talent Comparison HelperButton"].registry.menuText_NC,
    "Ideal Talent Comparison Helper")
_G["TitanPanelIdeal Talent Comparison HelperButton"] = nil

-- Minimap tooltip opens with the short name + version (mirror rule).
local mBtn = _G.ITCHMinimapButton
check("S14 minimap button exists", mBtn ~= nil)
if mBtn then
    GameTooltip.lines = {}
    mBtn:FireScript("OnEnter")
    eq("S14 minimap tooltip opens short name + version",
        GameTooltip.lines and GameTooltip.lines[1], "ITCH 1.0.26")
end

-- Secret values: the dedicated fixture marks a talent name, a
-- committed rank and a currency quantity secret. Secret reads must
-- come back as not read; plain reads must be untouched.
F.InstallSecretClient()
local sCat, sErr = ITCH.Adapter.FetchClassCatalog()
check("S14 secret client catalog reads", sCat ~= nil, sErr)
if sCat then
    local sealedNode = sCat.nodes[F.secretNodes.sealedName]
    check("S14 secret name not stored",
        sealedNode ~= nil and sealedNode.entries[1].name == nil)
    eq("S14 secret committed rank not read",
        sCat.nodes[F.secretNodes.secretRank].committedRank, 0)
    eq("S14 plain committed rank still reads",
        sCat.nodes[F.secretNodes.plainRank].committedRank, 1)
    eq("S14 secret currency quantity not read", sCat.unspent, 0)
    local sealedBuild = Model.NewBuild("Sandbox", "sandbox")
    sealedBuild.nodes[F.secretNodes.sealedName] =
        { entry = sealedNode.entries[1].entryID, rank = 1 }
    contains("S14 secret talent renders uncatalogued",
        linesText(Summary.BuildText(sCat, sealedBuild)), "not yet catalogued")
end
Harness.ClearSecrets()

-- Legacy currency: secret quantity/maxQuantity are not read — unspent
-- keeps its plainly read value and the cap stays unknown (nil), never
-- a sealed number presented as the cap.
F.InstallWarlockClient()
F.InstallLegacyClient()
_G.C_Traits.GetTreeCurrencyInfo = function()
    return { { traitCurrencyID = 4225,
        quantity = Harness.MakeSecret(555001),
        maxQuantity = Harness.MakeSecret(555002) } }
end
local lCat2, lErr2 = ITCH.Adapter.FetchLegacyCatalog()
check("S14 legacy secret catalog reads", lCat2 ~= nil, lErr2)
if lCat2 then
    eq("S14 legacy secret quantity not read", lCat2.unspent, 0)
    eq("S14 legacy secret cap stays unknown", lCat2.cap, nil)
end
Harness.ClearSecrets()

-- ===========================================================================
-- S15 — 1.0.3: the test-build diagnostic log (Log.lua). Anomalies only:
-- secret-value guard hits, API errors, refused imports. Ordinary
-- successful reads and imports must leave NO notes. The log never
-- stores a value that proved secret, collapses consecutive identical
-- notes into one counted entry, and is capped (oldest fall off).
-- ===========================================================================
_G.ITCHDB = nil
_G.IdealTalentComparisonHelperDB = nil
Store.Init()
eq("S15 log starts empty", #IdealTalentComparisonHelperDB.log, 0)
-- Ordinary reads against the plain fixtures: no notes at all.
F.InstallWarlockClient()
F.InstallLegacyClient()
local oCat, oErr = ITCH.Adapter.FetchClassCatalog()
check("S15 ordinary catalog reads", oCat ~= nil, oErr)
ITCH.Adapter.FetchLegacyCatalog()
ITCH.Adapter.PlayerLevel()
eq("S15 ordinary reads leave no notes", #IdealTalentComparisonHelperDB.log, 0)
-- A successful import leaves no import-reject note.
local cleanBuild, cleanNote = IE.Parse(IE.EncodeITCH(oCat, src), oCat)
check("S15 clean import parses", cleanBuild ~= nil, cleanNote)
eq("S15 clean import leaves no notes", #IdealTalentComparisonHelperDB.log, 0)
-- A refused import notes once: which adapter + the plain reason,
-- never the pasted text.
local junkBuild = IE.Parse("hello world, not a build", oCat)
check("S15 junk import rejected", junkBuild == nil)
eq("S15 reject noted once", #IdealTalentComparisonHelperDB.log, 1)
eq("S15 reject kind", IdealTalentComparisonHelperDB.log[1] and IdealTalentComparisonHelperDB.log[1].kind, "import-reject")
contains("S15 reject detail gives the reason",
    IdealTalentComparisonHelperDB.log[1] and IdealTalentComparisonHelperDB.log[1].detail, "couldn't recognise")
check("S15 reject detail holds no pasted text",
    IdealTalentComparisonHelperDB.log[1] and IdealTalentComparisonHelperDB.log[1].detail:find("hello world", 1, true) == nil)
-- Secret-value reads note (kind "secret") and never store the value.
F.InstallSecretClient()
local scCat, scErr = ITCH.Adapter.FetchClassCatalog()
check("S15 secret catalog reads", scCat ~= nil, scErr)
local secretNotes, leaked = 0, false
for _, e in ipairs(IdealTalentComparisonHelperDB.log) do
    if e.kind == "secret" then secretNotes = secretNotes + 1 end
    if e.detail:find("Sealed Name Talent", 1, true)
        or e.detail:find("987654", 1, true) then
        leaked = true
    end
end
check("S15 secret reads noted", secretNotes >= 1)
check("S15 log never stores a secret value", not leaked)
Harness.ClearSecrets()
-- Consecutive identical notes collapse into one counted entry;
-- a repeat after a different note starts a fresh entry.
local beforeCollapse = #IdealTalentComparisonHelperDB.log
ITCH.Log.Note("probe", "same reading")
ITCH.Log.Note("probe", "same reading")
ITCH.Log.Note("probe", "same reading")
eq("S15 identical notes collapse", #IdealTalentComparisonHelperDB.log, beforeCollapse + 1)
eq("S15 collapsed count", IdealTalentComparisonHelperDB.log[#IdealTalentComparisonHelperDB.log].n, 3)
ITCH.Log.Note("probe", "different reading")
ITCH.Log.Note("probe", "same reading")
eq("S15 non-consecutive repeat does not collapse", #IdealTalentComparisonHelperDB.log, beforeCollapse + 3)
-- The cap: oldest notes fall off, the store never exceeds it.
_G.ITCHDB = nil
_G.IdealTalentComparisonHelperDB = nil
Store.Init()
for i = 1, ITCH.Log.CAP + 50 do ITCH.Log.Note("cap", "reading " .. i) end
eq("S15 log capped", #IdealTalentComparisonHelperDB.log, ITCH.Log.CAP)
eq("S15 oldest fell off", IdealTalentComparisonHelperDB.log[1].detail, "reading 51")
eq("S15 newest kept", IdealTalentComparisonHelperDB.log[#IdealTalentComparisonHelperDB.log].detail,
    "reading " .. (ITCH.Log.CAP + 50))

-- ===========================================================================
-- S16 — 1.0.5: a "required" (type 3) parent must be FULLY ranked before
-- its child can take points (Thaxtin's ruling, 2026-12-15 — anything
-- less shows the player a build the game won't allow). The "sufficient"
-- (type 2) rule is unchanged: any one parent at rank 1 or more, applied
-- only when the node has no required edges. Synthetic catalog: Beta
-- (node 2, max 2) —required→ Delta (node 4); Alpha (node 1, max 3) and
-- Choice (node 3) —sufficient→ Echo (node 5).
-- ===========================================================================
local s16 = F.SyntheticCatalog()
local b16 = Model.NewBuild("Sandbox", "sandbox")
-- Beta's gate counts points from OTHER nodes: Alpha x2 meets it.
Model.TryAddPoint(s16, b16, 1)
Model.TryAddPoint(s16, b16, 1)
ok, reason = Model.TryAddPoint(s16, b16, 2)
check("S16 required parent takes its first point", ok, reason)
-- (a) Parent at partial rank (1 of 2): the child refuses, and the
-- reason names the parent and the full-rank requirement.
ok, reason = Model.TryAddPoint(s16, b16, 4)
check("S16 partial required parent refuses the child", not ok)
contains("S16 refusal names the parent", reason, "Beta")
contains("S16 refusal states full rank", reason, "fully ranked")
-- (d) The same partial standing still satisfies a type 2 edge: Alpha
-- is at 2 of 3, and one held parent is all Echo asks for.
ok, reason = Model.TryAddPoint(s16, b16, 5)
check("S16 partial parent still satisfies a type 2 edge", ok, reason)
-- (b) Parent at max rank: the child is allowed.
ok, reason = Model.TryAddPoint(s16, b16, 2)
check("S16 required parent reaches max", ok, reason)
ok, reason = Model.TryAddPoint(s16, b16, 4)
check("S16 maxed required parent allows the child", ok, reason)
-- Removal stays refusal-shaped under the new rule: dropping Beta below
-- max while Delta holds a point would strand it.
ok, reason = Model.TryRemovePoint(s16, b16, 2)
check("S16 removal below max under a ranked child refuses", not ok)
contains("S16 removal refusal explains", reason, "would break the build")
-- (c) A hand-made state with the child ranked under a partial parent
-- is illegal on every path that judges legality: Validate refuses it,
-- and no placement order can be derived for it (the guide's replay
-- goes through the same check).
local illegal = Model.NewBuild("B", "sandbox")
illegal.nodes[2] = { entry = 201, rank = 1 }
illegal.nodes[4] = { entry = 401, rank = 1 }
local vOk, vReason = Model.Validate(s16, illegal)
check("S16 child ranked under a partial parent is illegal", not vOk)
contains("S16 illegality names the parent", vReason, "Beta")
eq("S16 illegal build has no derivable order",
    Model.DeriveOrder(s16, illegal), nil)
-- The Warlock tree's own edges, per the 2026-12-20 capture: all
-- eight are type 2 (sufficient) -- the client marks NO required
-- (type 3) edge in this tree. Intensity is therefore a sufficient
-- parent for Pyroclasm: unranked refuses, a single point opens.
-- (The old fixture stamped this edge type 3 and this coda asserted
-- the full-rank refusal on it; that was the fixture's invention.
-- The full-rank rule itself stays covered in depth on the
-- synthetic catalog above.) Fill the rest of Destruction first
-- (greedy passes respect the gates as they open).
local w16 = Model.NewBuild("Sandbox", "sandbox")
local intID, pyrID = F.warlockByName["Intensity"], F.warlockByName["Pyroclasm"]
local fillIDs = {}
for _, nodeID in ipairs(catalog.nodeOrder) do
    if catalog.nodes[nodeID].groupIndex == 3
        and nodeID ~= intID and nodeID ~= pyrID then
        fillIDs[#fillIDs + 1] = nodeID
    end
end
local prog16 = true
while prog16 do
    prog16 = false
    for _, nodeID in ipairs(fillIDs) do
        if Model.GetRank(w16, nodeID) < (catalog.nodes[nodeID].maxRanks or 0) then
            if Model.TryAddPoint(catalog, w16, nodeID) then prog16 = true end
        end
    end
end
ok, reason = Model.TryAddPoint(catalog, w16, pyrID)
check("S16 Pyroclasm refused while Intensity is unranked", not ok)
contains("S16 Pyroclasm refusal states the sufficient rule",
    reason, "requires one of its preceding talents first")
ok, reason = Model.TryAddPoint(catalog, w16, intID)
check("S16 Intensity first point placed", ok, reason)
ok, reason = Model.TryAddPoint(catalog, w16, pyrID)
check("S16 Pyroclasm allowed under partial Intensity (type 2 edge)", ok, reason)

-- ===========================================================================
-- S17 — 1.0.6: the SavedVariables global rename. The store global is
-- now IdealTalentComparisonHelperDB; data saved by pre-1.0.6 builds
-- under the old global ITCHDB copies across ONCE, at Store.Init,
-- before anything reads the store. (a) old holds data, new absent
-- (or present but empty) -> the store reads the migrated data;
-- (b) new holds data, old also present -> new wins, old ignored;
-- (c) neither present -> fresh defaults, no error; (d) the copy runs
-- once — a later load never re-copies over changes made since.
-- ===========================================================================
-- (c) Neither global present: fresh defaults, no error.
_G.ITCHDB = nil
_G.IdealTalentComparisonHelperDB = nil
Store.Init()
check("S17 fresh defaults with neither global",
    Store.db ~= nil and Store.db.settings.minimapAngle == 135
    and Store.db.everInstalled == false and #Store.db.log == 0)
-- (a) Old global holds data, new global present but EMPTY: the whole
-- store copies across — settings, a saved build, guide state, the
-- What's New seen-state and the diagnostic log.
_G.IdealTalentComparisonHelperDB = {}
_G.ITCHDB = {
    everInstalled = true,
    whatsNewSeen = { ["1.0.5"] = true },
    settings = { showMinimapButton = false, minimapAngle = 222 },
    saves = {
        talents = { WARLOCK = { ["Mig Save"] = {
            label = "Mig Save", source = "saved", classKey = "WARLOCK",
            savedAt = 1, nodes = {}, order = nil, orderDerived = false,
        } } },
        legacy = {},
    },
    guide = { talents = nil, legacy = nil },
    log = { { t = "2026-12-15 00:00:00", kind = "secret",
              detail = "talent name", n = 2 } },
}
Store.Init()
eq("S17 migrated setting carried", Store.db.settings.minimapAngle, 222)
eq("S17 migrated tick carried", Store.db.settings.showMinimapButton, false)
check("S17 migrated save present",
    Store.GetSave("talents", "WARLOCK", "Mig Save") ~= nil)
eq("S17 migrated log entries carried", #Store.db.log, 1)
eq("S17 migrated log kind carried",
    Store.db.log[1] and Store.db.log[1].kind, "secret")
check("S17 migrated whats-new state carried",
    Store.db.whatsNewSeen["1.0.5"] == true)
check("S17 store is the new global",
    Store.db == _G.IdealTalentComparisonHelperDB)
check("S17 old global left as loaded",
    _G.ITCHDB.settings.minimapAngle == 222 and #_G.ITCHDB.log == 1)
-- (d) Runs once: change the new store, replace the old global with
-- different data, load again — the change survives, no re-copy.
Store.db.settings.minimapAngle = 42
_G.ITCHDB = {
    everInstalled = true, whatsNewSeen = {},
    settings = { showMinimapButton = true, minimapAngle = 999 },
    saves = { talents = {}, legacy = {} },
    guide = { talents = nil, legacy = nil }, log = {},
}
Store.Init()
eq("S17 second load does not re-copy", Store.db.settings.minimapAngle, 42)
-- (b) New global holds data and the old global is also present:
-- the new data wins and the old is ignored.
_G.IdealTalentComparisonHelperDB = {
    everInstalled = true, whatsNewSeen = {},
    settings = { showMinimapButton = true, minimapAngle = 77 },
    saves = { talents = {}, legacy = {} },
    guide = { talents = nil, legacy = nil }, log = {},
}
Store.Init()
eq("S17 new global wins over old", Store.db.settings.minimapAngle, 77)
_G.ITCHDB = nil

-- ===========================================================================
-- S18 — 1.0.7: Titan display and settings (scope ledger L53) and named
-- exports (L54). The Titan side is exercised at the level the harness
-- supports: the settings model in the store, the pure segment/display
-- composition, the menu data and its effects, click dispatch, and
-- Titan's own calls against a fake Titan_G (the same call shapes
-- Titan's settings page makes). The dropdown rendering itself needs
-- the live client. Exports: the name rule, the ITCH-string round-trip
-- carrying a name (including one full of separator characters), and
-- a pre-1.0.7 name-less string still importing auto-named.
-- ===========================================================================
_G.ITCHDB = nil
Store.Init()
F.InstallWarlockClient()
F.InstallLegacyClient()
local T = ITCH.Titan
local function findEntry(list, pred)
    for _, e in ipairs(list) do if pred(e) then return e end end
    return nil
end

-- Store defaults for the Titan settings.
local tset = Store.GetSetting("titan")
check("S18 titan settings stored", type(tset) == "table")
eq("S18 default content", tset and tset.content, "talents")
eq("S18 default show", tset and tset.show, "both")
eq("S18 default spec", tset and tset.spec, "specsplit")
eq("S18 default left click", tset and tset.clicks.LeftButton, "window")
eq("S18 default right click", tset and tset.clicks.RightButton, "menu")
eq("S18 default middle click", tset and tset.clicks.MiddleButton, "settings")

-- Segments: the live fixtures read Demonology 11/15/0 (talents) and
-- Adventure 0/3/0 (Legacy), in every spec format.
local liveTal = Model.BuildFromCatalog(catalog, "Live")
local legCat = ITCH.Adapter.FetchLegacyCatalog()
local liveLeg = Model.BuildFromCatalog(legCat, "Live")
eq("S18 segment spec and split", T.FormatSegment(liveTal, catalog, "specsplit"), "Demonology 11/15/0")
eq("S18 segment spec only", T.FormatSegment(liveTal, catalog, "spec"), "Demonology")
eq("S18 segment numbers only", T.FormatSegment(liveTal, catalog, "numbers"), "11/15/0")
eq("S18 segment neither", T.FormatSegment(liveTal, catalog, "neither"), "")
eq("S18 segment legacy", T.FormatSegment(liveLeg, legCat, "specsplit"), "Adventure 0/3/0")
eq("S18 segment empty build", T.FormatSegment(Model.NewBuild("Sandbox", "sandbox"), catalog, "specsplit"), "")

-- Display composition: label/text pairs per content and show choice.
local function disp(content, show, t, l)
    return T.ComposeDisplay({ content = content, show = show, spec = "specsplit",
        clicks = {} }, t, l)
end
local dl, dt = disp("talents", "both", "Demonology 11/15/0", "Adventure 0/3/0")
eq("S18 display talents label", dl, "ITCH")
eq("S18 display talents text", dt, "Demonology 11/15/0")
dl, dt = disp("legacy", "both", "Demonology 11/15/0", "Adventure 0/3/0")
eq("S18 display legacy label", dl, "ITCH")
eq("S18 display legacy text", dt, "Adventure 0/3/0")
dl, dt = disp("both", "both", "Demonology 11/15/0", "Adventure 0/3/0")
eq("S18 display both label", dl, "ITCH")
eq("S18 display both text", dt, "Demonology 11/15/0 · Adventure 0/3/0")
dl, dt = disp("both", "icon", "Demonology 11/15/0", "Adventure 0/3/0")
eq("S18 display icon-only label", dl, "")
eq("S18 display icon-only text", dt, "")
dl, dt = disp("both", "text", "Demonology 11/15/0", "Adventure 0/3/0")
eq("S18 display text-only label", dl, "")
eq("S18 display text-only text", dt, "Demonology 11/15/0 · Adventure 0/3/0")

-- The feed object (registered in S14) follows the settings.
local feed = T.GetFeedObject()
check("S18 feed object present", feed ~= nil)
T.RefreshBar()
eq("S18 feed label default", feed and feed.label, "ITCH")
eq("S18 feed text default", feed and feed.text, "Demonology 11/15/0")

-- 1.0.26 (FIX-1026 item 4): the hand-built menu, click
-- assignment and hand-rolled bar controls are DELETED; right
-- click delegates to Titan's standard menu whole. The machinery
-- symbols are gone, not merely unused.
check("S18 menu machinery deleted",
    T.MenuData == nil and T.MenuClickData == nil
    and T.ApplyMenuEntry == nil and T.ActionFor == nil
    and T.OpenTitanSettings == nil and T.RightSide == nil)

-- Frozen bar settings (HQ ruling): stored values still drive the
-- feed — text-only empties the label and hides the icon through
-- Titan's own ShowIcon variable; content "both" joins segments.
local titanVars, titanCalls = {}, {}
local function titanCalled(what)
    for _, c in ipairs(titanCalls) do if c == what then return true end end
    return false
end
_G.Titan_G = {
    plugins = {
        GetVar = function(_, var) return titanVars[var] end,
        SetVar = function(_, var, val)
            titanCalls[#titanCalls + 1] = "SetVar:" .. var .. "=" .. tostring(val)
            titanVars[var] = val
        end,
        UpdateButton = function(_) end,
    },
}
local tstore = Store.GetSetting("titan")
tstore.show = "text"
T.RefreshBar()
eq("S18 frozen text-only label empties", feed.label, "")
eq("S18 frozen text-only keeps the text", feed.text, "Demonology 11/15/0")
check("S18 frozen text-only hides the icon via Titan", titanCalled("SetVar:ShowIcon=false"))
tstore.content = "both"
T.RefreshBar()
eq("S18 frozen both joins the segments", feed.text, "Demonology 11/15/0 · Adventure 0/3/0")
tstore.show = "both"
tstore.content = "talents"
T.RefreshBar()
eq("S18 frozen icon restored via Titan", titanVars.ShowIcon, true)
eq("S18 frozen label restored", feed.label, "ITCH")
eq("S18 frozen content restored", feed.text, "Demonology 11/15/0")

-- Fixed click map (SOP §17): left toggles, right is Titan's
-- menu, middle unbound.
eq("S18 left click toggles the window", T.HandleClick("LeftButton", nil), "window")
eq("S18 right click is Titan's menu", T.HandleClick("RightButton", nil), "menu")
eq("S18 middle click unbound", T.HandleClick("MiddleButton", nil), "none")

-- Delegation: PrepareMenu builds title + sole ITCH entry +
-- Titan's standard block through Titan's own helper kit.
local menuCalls, legacyOpened = {}, false
_G.TitanPanelRightClickMenu_AddTitle = function(title)
    menuCalls[#menuCalls + 1] = "title:" .. title end
_G.TitanPanelRightClickMenu_AddCommand = function(text, value, fn)
    menuCalls[#menuCalls + 1] = "command:" .. text
    if text == "Open the Legacy tab" and type(fn) == "function" then
        fn()
        legacyOpened = ITCH.UI.currentPage == "legacy"
    end
end
_G.TitanPanelRightClickMenu_AddControlVars = function(id)
    menuCalls[#menuCalls + 1] = "controlvars:" .. id end
T.PrepareMenu()
eq("S18 menu title is the full name", menuCalls[1],
    "title:Ideal Talent Comparison Helper")
eq("S18 menu sole ITCH entry", menuCalls[2], "command:Open the Legacy tab")
eq("S18 menu delegates the standard block", menuCalls[3],
    "controlvars:Ideal Talent Comparison Helper")
eq("S18 menu carries nothing else of ITCH's", #menuCalls, 3)
check("S18 Legacy entry opens the Legacy tab", legacyOpened)

-- OpenTitanMenu seats the prepare function in the live registry
-- (TitanLDB builds it without one) and toggles Titan's menu.
local toggled = nil
_G.TitanPanelRightClickMenu_Toggle = function(frame) toggled = frame end
local fakeBtn = { registry = {} }
eq("S18 menu opens through Titan's toggle", T.OpenTitanMenu(fakeBtn), true)
check("S18 toggle received the button frame", toggled == fakeBtn)
check("S18 registry prepare seated",
    fakeBtn.registry.menuTextFunction == T.PrepareMenu)
eq("S18 menu fails clean with no frame", T.OpenTitanMenu(nil), false)
_G.TitanPanelRightClickMenu_Toggle = nil
eq("S18 menu fails clean without Titan", T.OpenTitanMenu(fakeBtn), false)
_G.TitanPanelRightClickMenu_AddTitle = nil
_G.TitanPanelRightClickMenu_AddCommand = nil
_G.TitanPanelRightClickMenu_AddControlVars = nil
_G.Titan_G = nil
T.RefreshBar()
eq("S18 feed still fine without Titan", feed.text, "Demonology 11/15/0")

-- L54 — named exports. The name rule: the build's own name when it
-- has one, the auto-name when all it wears is the placeholder.
-- (src wears its S3-era auto-name-style label, set at its creation.)
local srcName = src.label
eq("S18 export name uses the build's name", IE.ExportName(catalog, src), srcName)
local anon = Model.Clone(src)
anon.label = "Build"
eq("S18 export name falls back to the auto-name",
    IE.ExportName(catalog, anon), Model.AutoName(anon, catalog, "ITCH"))
-- The ITCH string carries the name inside it, and the import wears it.
local namedStr = IE.EncodeITCH(catalog, src)
check("S18 ITCH string carries the name", namedStr:find(srcName, 1, true) ~= nil)
local namedBack, namedNote = IE.Parse(namedStr, catalog)
check("S18 named string imports", namedBack ~= nil, namedNote)
eq("S18 imported build wears the sent name", namedBack and namedBack.label, srcName)
check("S18 named round-trip keeps the build",
    namedBack ~= nil and buildsEqual(namedBack, src))
-- A name full of the payload's own separators round-trips untouched.
local tricky = Model.Clone(src)
tricky.label = "Keeper's 50%; ~Best, Build"
local trickyBack = IE.Parse(IE.EncodeITCH(catalog, tricky), catalog)
eq("S18 separator-heavy name round-trips", trickyBack and trickyBack.label,
    "Keeper's 50%; ~Best, Build")
-- A pre-1.0.7 string (same string minus its name field, checksum
-- recomputed the format's own way) imports exactly as it always did.
local function testChecksum(p)
    local s = 0
    for i = 1, #p do s = (s + p:byte(i) * i) % 65521 end
    return string.format("%04x", s % 65536)
end
local namedPayload = namedStr:match("^!ITCH1!(.+)~%x%x%x%x$")
local oldPayload = namedPayload:match("^(.*);[^;]*$")
local oldBack = IE.Parse("!ITCH1!" .. oldPayload .. "~" .. testChecksum(oldPayload), catalog)
check("S18 old-format string imports", oldBack ~= nil)
eq("S18 old-format import auto-names", oldBack and oldBack.label,
    Model.AutoName(oldBack, catalog, "ITCH"))
check("S18 old-format import keeps the build",
    oldBack ~= nil and buildsEqual(oldBack, src))
-- Legacy strings carry names the same way.
local legNamed = Model.Clone(liveLeg)
legNamed.label = "Legacy Keeper"
local legBack = IE.Parse(IE.EncodeITCH(legCat, legNamed), legCat)
eq("S18 legacy string carries its name", legBack and legBack.label, "Legacy Keeper")
-- The popup's route: ExportFrom returns the name for every format —
-- for foreign formats it is the popup's label only.
local xPanel = { catalog = catalog, build = src, kind = "talents" }
local wStr, wName = ITCH.UI.ExportFrom(xPanel, "wowhead")
check("S18 wowhead export still works", wStr ~= nil)
eq("S18 wowhead export name is the label", wName, srcName)
local _, iName = ITCH.UI.ExportFrom(xPanel, "itch")
eq("S18 itch export name matches", iName, srcName)

-- ===========================================================================
-- S19 — 1.0.8: panel-basics desk-check fixes. The main frame must be
-- clamped to the screen (it is movable; unclamped it can be dragged
-- off-screen and lost), and the panel carries the family's ghosted
-- IdealMark watermark at the settled carve-out parameters. Both rows
-- read state the harness records from the real construction calls in
-- UI.Build, so deleting either call — or changing a parameter —
-- fails the row.
-- ===========================================================================
eq("S19 main frame is clamped to screen", ITCH.UI.frame.clampedToScreen, true)
local wm = ITCH.UI.watermark
check("S19 panel watermark exists", wm ~= nil)
eq("S19 watermark is a texture", wm and wm.kind, "Texture")
eq("S19 watermark parent is the main frame", wm and wm.parent, ITCH.UI.frame)
eq("S19 watermark texture is the IdealMark", wm and wm.texturePath,
    "Interface\\AddOns\\IdealTalentComparisonHelper\\IdealMark")
eq("S19 watermark width 300", wm and wm.w, 300)
eq("S19 watermark height 300", wm and wm.h, 300)
local wmPoint = (wm and wm.points[1]) or {}
eq("S19 watermark anchored CENTER", wmPoint.point, "CENTER")
eq("S19 watermark anchor relative CENTER", wmPoint.relPoint, "CENTER")
eq("S19 watermark offset x 0", wmPoint.x, 0)
eq("S19 watermark offset y -20", wmPoint.y, -20)
local vc = (wm and wm.vertexColor) or {}
eq("S19 watermark vertex colour r", vc[1], 1)
eq("S19 watermark vertex colour g", vc[2], 0.82)
eq("S19 watermark vertex colour b", vc[3], 0.35)
eq("S19 watermark alpha 0.14", wm and wm.alpha, 0.14)
eq("S19 watermark created in ARTWORK layer", wm and wm.layer, "ARTWORK")
eq("S19 watermark draw layer ARTWORK", wm and wm.drawLayer, "ARTWORK")
eq("S19 watermark draw sublevel 7", wm and wm.drawSubLevel, 7)

-- ===========================================================================
-- S20 — 1.0.9: family basics adoption (HQ brief, 2026-12-19; SOP
-- §§4,5,8,9,10,12). Banner plate + Cinzel title + subtitle, the
-- Titan "Ideal" category by IGOLD's proven route, the three text
-- tiers, scroll reset + honest scrollbar, and the footer. Rows read
-- what the harness recorded from the real construction calls, so a
-- changed anchor, colour or texcoord fails its row. (Wrapped in a
-- function: the main chunk is at Lua's 200-local limit, so this
-- section's locals live in their own scope.)
-- ===========================================================================
local function S20()
local U = ITCH.UI

-- Banner slices: one file, three texcoord slices, all height 52.
local slices = U.bannerSlices
check("S20 banner slices exist",
    slices ~= nil and slices.left ~= nil and slices.center ~= nil
    and slices.right ~= nil)
local function sliceIs(name, tex, l, r)
    local tc = (tex and tex.texCoord) or {}
    check("S20 banner " .. name .. " texcoord",
        tc[1] == l and tc[2] == r and tc[3] == 0 and tc[4] == 1,
        "got " .. tostring(tc[1]) .. "," .. tostring(tc[2]))
    eq("S20 banner " .. name .. " texture", tex and tex.texturePath,
        "Interface\\AddOns\\IdealTalentComparisonHelper\\IdealBanner")
    eq("S20 banner " .. name .. " height 52", tex and tex.h, 52)
end
sliceIs("left", slices and slices.left, 0, 0.125)
sliceIs("center", slices and slices.center, 0.125, 0.875)
sliceIs("right", slices and slices.right, 0.875, 1)
eq("S20 banner left width 104", slices and slices.left.w, 104)
eq("S20 banner right width 104", slices and slices.right.w, 104)
local blp = (slices and slices.left.points[1]) or {}
check("S20 banner left anchor",
    blp.point == "TOPLEFT" and blp.rel == U.frame and blp.x == 20 and blp.y == -8)
local brp = (slices and slices.right.points[1]) or {}
check("S20 banner right anchor",
    brp.point == "TOPRIGHT" and brp.rel == U.frame and brp.x == -20 and brp.y == -8)
local bcp1 = (slices and slices.center.points[1]) or {}
local bcp2 = (slices and slices.center.points[2]) or {}
check("S20 banner centre stretches cap to cap",
    bcp1.point == "TOPLEFT" and bcp1.rel == (slices and slices.left)
    and bcp1.relPoint == "TOPRIGHT"
    and bcp2.point == "TOPRIGHT" and bcp2.rel == (slices and slices.right)
    and bcp2.relPoint == "TOPLEFT")
-- The art/font files ship in the folder.
for _, fn in ipairs({ "IdealBanner.tga", "CinzelBold.ttf", "OFL-Cinzel.txt" }) do
    local fh = io.open(fn, "rb")
    check("S20 ships " .. fn, fh ~= nil)
    if fh then fh:close() end
end

-- Title: full name + " v" + .toc version, Cinzel 20pt, metallic
-- gold, TOP (0, -17); defensive fallback when the font fails.
local title = U.titleLabel
eq("S20 title text", title and title:GetText(),
    "Ideal Talent Comparison Helper v1.0.26")
eq("S20 title font is CinzelBold", title and title.font and title.font.path,
    "Interface\\AddOns\\IdealTalentComparisonHelper\\CinzelBold.ttf")
eq("S20 title font size 20", title and title.font and title.font.size, 20)
eq("S20 title Cinzel applied", U.titleCinzel, true)
local tcol = (title and title.textColor) or {}
check("S20 title colour metallic gold",
    tcol[1] == 0.83 and tcol[2] == 0.69 and tcol[3] == 0.22)
local tp = (title and title.points[1]) or {}
check("S20 title anchor TOP (0, -17)",
    tp.point == "TOP" and tp.rel == U.frame and tp.relPoint == "TOP"
    and tp.x == 0 and tp.y == -17)
Harness.fontOK = false
local ITCH2 = Harness.LoadAddon(".")
ITCH2.Store.Init()
ITCH2.UI.Build()
eq("S20 title Cinzel failure is seen", ITCH2.UI.titleCinzel, false)
eq("S20 title falls back to GameFontNormalLarge",
    ITCH2.UI.titleLabel.fontObject, "GameFontNormalLarge")
Harness.fontOK = true

-- Subtitle slot: EMPTY since 1.0.26 (SOP §5 — title stands with
-- name and version alone; the pitch line is deleted, the empty
-- FontString kept so anchor geometry cannot shift).
local sub = U.subtitleLabel
eq("S20 subtitle slot empty", sub and sub:GetText(), "")
eq("S20 subtitle template", sub and sub.template, "GameFontNormalSmall")
local scol = (sub and sub.textColor) or {}
check("S20 subtitle colour pale gold",
    scol[1] == 1 and scol[2] == 0.87 and scol[3] == 0.60)
local sp = (sub and sub.points[1]) or {}
check("S20 subtitle anchored to title bottom",
    sp.point == "TOP" and sp.rel == title and sp.relPoint == "BOTTOM"
    and sp.x == 0 and sp.y == -2)

-- Tab row CENTRED in the window (1.0.18 — Thaxtin's ask, HQ's
-- dated ITCH-scoped amendment to SOP §8: placement only); page
-- frames at TOPLEFT (8, -100). The centring is asserted as a
-- relation — the row's left margin inside the window equals
-- its right margin — with §8's y, height and pitch untouched.
local tabp = (U.tabButtons.talents.points[1]) or {}
local tabLast = (U.tabButtons.about.points[1]) or {}
check("S20 tab row y is SOP §8's -68",
    tabp.point == "TOPLEFT" and tabp.y == -68)
check("S20 tab row centred in the window",
    tabp.x ~= nil and tabLast.x ~= nil
    and tabp.x == U.WIN_W - (tabLast.x + U.tabButtons.about:GetWidth()),
    "left margin " .. tostring(tabp.x) .. " vs right margin "
    .. tostring(tabLast.x and (U.WIN_W - (tabLast.x + U.tabButtons.about:GetWidth()))))
local tab2p = (U.tabButtons.legacy.points[1]) or {}
eq("S20 tab pitch is §8's 110", tab2p.x - tabp.x, 110)
local pgp = (U.pages.talents.frame.points[1]) or {}
check("S20 page frame anchor (8, -100)",
    pgp.point == "TOPLEFT" and pgp.x == 8 and pgp.y == -100)
local agp = (U.aboutPage.frame.points[1]) or {}
check("S20 text page frame anchor (8, -100)",
    agp.point == "TOPLEFT" and agp.x == 8 and agp.y == -100)

-- Layout: nothing clips. Every panel sits inside its page frame;
-- the compare region ends above the footer zone (the page frame's
-- bottom 28px); the text pages' scroll boxes do the same.
for _, kind in ipairs({ "talents", "legacy" }) do
    U.ShowPage(kind)
    local pg = U.pages[kind]
    local pf = pg.frame:GetRect()
    for _, side in ipairs({ "left", "right" }) do
        local pr = pg[side].frame:GetRect()
        check("S20 panel inside page (" .. kind .. " " .. side .. ")",
            pr.top >= pf.top and pr.bottom <= pf.bottom
            and pr.left >= pf.left and pr.right <= pf.right,
            "panel bottom " .. pr.bottom .. " vs page bottom " .. pf.bottom)
    end
    local cr = pg.bandBox.scroll:GetRect()
    check("S20 band clears the footer zone (" .. kind .. ")",
        cr.bottom <= pf.bottom - 28,
        "band bottom " .. cr.bottom .. " vs page bottom " .. pf.bottom)
    local pl = pg.left.frame:GetRect()
    check("S20 band below the panels (" .. kind .. ")", cr.top >= pl.bottom)
end
for _, pgname in ipairs({ "whatsNewPage", "aboutPage" }) do
    local pg = U[pgname]
    local pf, br = pg.frame:GetRect(), pg.box.scroll:GetRect()
    check("S20 text page box clears the footer zone (" .. pgname .. ")",
        br.bottom <= pf.bottom - 28,
        "box bottom " .. br.bottom .. " vs page bottom " .. pf.bottom)
end

-- Footer: the FINAL form (Thaxtin via HQ, 2026-12-19; landed
-- 1.0.17) — the credit, the addon's own name and slash, nothing
-- else — small font, signature dim gold, bottom centre, and
-- centre-anchored on the window, so it cannot reach the minimap
-- tick in the bottom-left corner.
local footer = U.footerLabel
eq("S20 footer text", footer and footer:GetText(),
    "An Ideal addon by Thaxtin — Ideal Talent Comparison Helper (/itch)")
eq("S20 footer template", footer and footer.template, "GameFontNormalSmall")
local fcol = (footer and footer.textColor) or {}
check("S20 footer colour signature dim gold",
    fcol[1] == 0.62 and fcol[2] == 0.53 and fcol[3] == 0.36)
local fp = (footer and footer.points[1]) or {}
check("S20 footer anchor bottom centre",
    fp.point == "BOTTOM" and fp.rel == U.frame and fp.relPoint == "BOTTOM"
    and fp.x == 0 and fp.y == 8)
-- The footer reserve's left holds nothing (1.0.25, FIX-1025
-- §1b — this row used to assert the footer's zone cleared
-- the window-level tick; the tick lives in the pages' guide
-- bars now, and the window-level exposures are gone).
check("S20 footer zone holds no tick (it lives in the guide bar)",
    U.minimapTick == nil and U.minimapTickLabel == nil
    and U.pages.talents.minimapTick ~= nil
    and U.pages.talents.minimapTick:GetParent() == U.pages.talents.guideBar
    and fp.x == 0)

-- Text tiers on labels: landmarks gold, prose cream.
local tpage = U.pages.talents
local function colourIs(name, fs, want)
    local c = (fs and fs.textColor) or {}
    check(name, c[1] == want[1] and c[2] == want[2] and c[3] == want[3],
        "got " .. tostring(c[1]) .. "," .. tostring(c[2]) .. "," .. tostring(c[3]))
end
colourIs("S20 band left heading is gold", tpage.bandLeftTitle, { 1, 0.82, 0 })
colourIs("S20 panel build name is gold", tpage.left.titleLabel, { 1, 0.82, 0 })
colourIs("S20 band middle heading is gold", tpage.bandMidTitle, { 1, 0.82, 0 })
colourIs("S20 panel sub-label is cream", tpage.left.subLabel, { 0.92, 0.90, 0.84 })
colourIs("S20 guide text is cream", tpage.guideText, { 0.92, 0.90, 0.84 })
colourIs("S20 status label is cream", tpage.left.statusLabel, { 0.92, 0.90, 0.84 })
U.OpenImport(tpage.left)
colourIs("S20 popup title is gold", U.popupTitle, { 1, 0.82, 0 })
contains("S20 popup title set", U.popupTitle and U.popupTitle:GetText(),
    "Import a build")

-- About tiers: heading + section title + family names gold inline,
-- the body cream; family section published-only.
U.ShowPage("about")
local aboutText = U.aboutPage.box.text
contains("S20 about heading gold", aboutText:GetText(),
    "|cffffd200Ideal Talent Comparison Helper 1.0.26|r")
contains("S20 about section title gold", aboutText:GetText(),
    "|cffffd200Other Ideal addons:|r")
contains("S20 about IRS name gold", aboutText:GetText(),
    "|cffffd200Ideal Reminder System (IRS)|r — Buff, weapon-enchant")
contains("S20 about IDLE name gold", aboutText:GetText(),
    "|cffffd200Ideal Dungeon Level Explorer (IDLE)|r — dungeon timing")
-- The published set grew on 2026-12-20 (1.0.11): IMOB, IGOLD and
-- IOPEN published alongside IRS and IDLE — all five canonical
-- lines, verbatim from the master, gold names, cream prose.
contains("S20 about IMOB name gold", aboutText:GetText(),
    "|cffffd200Ideal Monster Observation Bank (IMOB)|r — Quietly learns the truth")
contains("S20 about IGOLD name gold", aboutText:GetText(),
    "|cffffd200Ideal Gold Overview, Live Display (IGOLD)|r — Goblin-grade accounting.")
contains("S20 about IOPEN name gold", aboutText:GetText(),
    "|cffffd200Ideal One-Click Purveyor, Evaluator & Net (IOPEN)|r — Shows whether the profession items")
check("S20 about family is published-only",
    aboutText:GetText():find("Ideal Guild Recruitment", 1, true) == nil
    and aboutText:GetText():find("Ideal Gear Upgrade Informant", 1, true) == nil
    and aboutText:GetText():find("Ideal Minimal Adjustable Gameplay Enhancer", 1, true) == nil
    and aboutText:GetText():find("Ideal Talent Comparison Helper (ITCH)", 1, true) == nil)
colourIs("S20 about body is cream", aboutText, { 0.92, 0.90, 0.84 })

-- What's New tiers: version lines gold, entries cream, contents
-- otherwise unchanged.
U.ShowPage("whatsnew")
local wnText = U.whatsNewPage.box.text
contains("S20 whatsnew version gold", wnText:GetText(),
    "|cffffd200Version 1.0.18|r")
contains("S20 whatsnew oldest version gold", wnText:GetText(),
    "|cffffd200Version 1.0.0|r")
contains("S20 whatsnew entries unchanged", wnText:GetText(), "Complete rewrite.")
colourIs("S20 whatsnew body is cream", wnText, { 0.92, 0.90, 0.84 })

-- Scroll reset: both text pages open at their tops, every show.
U.aboutPage.box.scroll:SetVerticalScroll(150)
U.ShowPage("about")
eq("S20 about scroll resets on show",
    U.aboutPage.box.scroll:GetVerticalScroll(), 0)
U.whatsNewPage.box.scroll:SetVerticalScroll(150)
U.ShowPage("whatsnew")
eq("S20 whatsnew scroll resets on show",
    U.whatsNewPage.box.scroll:GetVerticalScroll(), 0)

-- Scrollbar honesty: the scroll child is the text's own height;
-- the bar shows on overflow and hides when the content fits.
local sParent = CreateFrame("Frame")
local sBox = U.MakeScrollText(sParent, 200, 100, 0, 0)
U.SetScrollText(sBox, { "short" })
eq("S20 scroll child is the text height",
    sBox.content:GetHeight(), sBox.text:GetStringHeight())
check("S20 scrollbar hidden when content fits",
    sBox.scroll.ScrollBar:IsShown() == false)
local manyLines = {}
for i = 1, 30 do manyLines[i] = "line " .. i end
U.SetScrollText(sBox, manyLines)
check("S20 scrollbar shows on overflow",
    sBox.scroll.ScrollBar:IsShown() == true)
check("S20 band scrollbar shows on real content",
    tpage.bandBox.scroll.ScrollBar:IsShown() == true)

-- Titan "Ideal" category: the object field, and two independent
-- guarded inserts, each insert-only-if-absent.
local tocHandle = io.open("IdealTalentComparisonHelper.toc", "r")
local tocText = tocHandle and tocHandle:read("a") or ""
if tocHandle then tocHandle:close() end
check("S20 toc carries no X-Category", tocText:find("X%-Category") == nil)
local function countOf(list, value)
    local n = 0
    for _, v in ipairs(list) do if v == value then n = n + 1 end end
    return n
end
local catObj
local fakeLDB2 = {
    NewDataObject = function(_, _, obj) catObj = obj return obj end,
    GetDataObjectByName = function() return nil end,
}
local menuCats = { "General", "Information" }
local fakeAceLocale = { GetLocale = function()
    return { TITAN_PANEL_MENU_CATEGORIES = menuCats } end }
_G.TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY = { "General", "Information" }
_G.TITAN_ID = "Titan"
_G.LibStub = setmetatable({}, { __call = function(_, lib)
    if lib == "LibDataBroker-1.1" then return fakeLDB2 end
    if lib == "AceLocale-3.0" then return fakeAceLocale end
    return nil
end })
ITCH.Titan.RegisterBrokerFeed()
eq("S20 feed object category is Ideal", catObj and catObj.category, "Ideal")
eq("S20 category global gained Ideal once",
    countOf(_G.TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY, "Ideal"), 1)
eq("S20 locale list gained Ideal once", countOf(menuCats, "Ideal"), 1)
ITCH.Titan.EnsureIdealCategory()
eq("S20 category global never duplicates",
    countOf(_G.TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY, "Ideal"), 1)
eq("S20 locale list never duplicates", countOf(menuCats, "Ideal"), 1)
-- Uncoupled guards: (a) the category global absent — the locale
-- insert still lands.
_G.TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY = nil
local menuCats2 = { "General" }
fakeAceLocale.GetLocale = function()
    return { TITAN_PANEL_MENU_CATEGORIES = menuCats2 } end
ITCH.Titan.EnsureIdealCategory()
eq("S20 locale insert lands without the global", countOf(menuCats2, "Ideal"), 1)
-- (b) the locale route absent — the global insert still lands.
_G.TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY = { "General" }
_G.LibStub = setmetatable({}, { __call = function() return nil end })
ITCH.Titan.EnsureIdealCategory()
eq("S20 global insert lands without the locale",
    countOf(_G.TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY, "Ideal"), 1)
-- (c) no Titan at all: silent, no error.
_G.TITAN_PANEL_BUTTONS_PLUGIN_CATEGORY = nil
_G.LibStub = nil
check("S20 category ensure silent without Titan",
    pcall(ITCH.Titan.EnsureIdealCategory))
_G.TITAN_ID = nil
end
S20()

-- ===========================================================================
-- S21 — 1.0.10: house-kit tabs (HQ order, 2026-12-19; SOP §§7–8).
-- The four tab buttons are rebuilt whole in the house kit — IRS's
-- MakeButton and tab construction are the reference — and ShowPage
-- marks the selection with the SOP pair (gold underline + label
-- contrast) instead of disabling the active tab. Rows read what
-- the harness recorded from the real construction calls, so a
-- changed colour, size or anchor fails its row. (Wrapped in a
-- function, like S20: the main chunk is at Lua's local limit.)
-- ===========================================================================
local function S21()
local U = ITCH.UI
local order = { "talents", "legacy", "whatsnew", "about" }
local labels = { talents = "Talents", legacy = "Legacy",
    whatsnew = "What's New", about = "About" }

local function colourIs(name, got, want)
    got = got or {}
    check(name, got[1] == want[1] and got[2] == want[2]
        and got[3] == want[3] and (want[4] == nil or got[4] == want[4]),
        "got " .. tostring(got[1]) .. "," .. tostring(got[2]) .. ","
        .. tostring(got[3]) .. "," .. tostring(got[4]))
end

for i, id in ipairs(order) do
    local b = U.tabButtons[id]
    check("S21 tab exists (" .. id .. ")", b ~= nil)
    if b then
        eq("S21 tab template (" .. id .. ")", b.template, "BackdropTemplate")
        check("S21 tab has backdrop template (" .. id .. ")",
            b.hasBackdropTemplate == true)
        local binfo = b.backdropInfo or {}
        eq("S21 tab backdrop bgFile (" .. id .. ")", binfo.bgFile,
            "Interface\\Buttons\\WHITE8X8")
        eq("S21 tab backdrop edgeFile (" .. id .. ")", binfo.edgeFile,
            "Interface\\Buttons\\WHITE8X8")
        eq("S21 tab backdrop edgeSize (" .. id .. ")", binfo.edgeSize, 1)
        colourIs("S21 tab face colour (" .. id .. ")",
            b.backdropColor, { 0.23, 0.06, 0.05, 1 })
        colourIs("S21 tab border colour (" .. id .. ")",
            b.backdropBorderColor, { 0.85, 0.65, 0.25, 1 })
        eq("S21 tab width (" .. id .. ")", b.w, 104)
        eq("S21 tab height (" .. id .. ")", b.h, 24)
        local p = b.points[1] or {}
        -- 1.0.18: the row CENTRES (Thaxtin's ask; HQ's dated
        -- ITCH-scoped amendment to SOP §8 — placement only).
        -- Asserted as relations: §8's pitch and y stand, and the
        -- row's left margin equals its right margin (the full
        -- centring equality is S20's row; here each tab's place
        -- in the centred row).
        local firstP = (U.tabButtons[order[1]].points[1]) or {}
        local lastP = (U.tabButtons[order[#order]].points[1]) or {}
        check("S21 tab anchor (" .. id .. ")",
            p.point == "TOPLEFT" and p.rel == U.frame
            and p.x == firstP.x + (i - 1) * 110 and p.y == -68
            and firstP.x == U.WIN_W - (lastP.x + 104),
            "got x=" .. tostring(p.x) .. " y=" .. tostring(p.y))
        eq("S21 tab text (" .. id .. ")", b:GetText(), labels[id])
        local fs = b._label
        check("S21 tab label exists (" .. id .. ")", fs ~= nil)
        if fs then
            eq("S21 tab label template (" .. id .. ")", fs.template,
                "GameFontNormal")
            eq("S21 tab font string registered (" .. id .. ")",
                b:GetFontString(), fs)
            local fp = fs.points[1] or {}
            check("S21 tab label all-points (" .. id .. ")",
                fp.point == "TOPLEFT" and fp.rel == b)
        end
        colourIs("S21 tab highlight (" .. id .. ")",
            b.highlightTexture and b.highlightTexture.colorTexture,
            { 1, 0.85, 0.4, 0.16 })
        colourIs("S21 tab pushed (" .. id .. ")",
            b.pushedTexture and b.pushedTexture.colorTexture,
            { 0, 0, 0, 0.28 })
        local u = b._tabUnderline
        check("S21 tab underline exists (" .. id .. ")", u ~= nil)
        if u then
            eq("S21 underline width (" .. id .. ")", u.w, 100)
            eq("S21 underline height (" .. id .. ")", u.h, 2)
            local up = u.points[1] or {}
            check("S21 underline anchor (" .. id .. ")",
                up.point == "BOTTOM" and up.rel == b
                and up.relPoint == "BOTTOM" and up.x == 0 and up.y == 2)
            colourIs("S21 underline colour (" .. id .. ")",
                u.colorTexture, { 1, 0.82, 0.35, 1 })
        end
        check("S21 tab stays enabled (" .. id .. ")", b:IsEnabled())
    end
end

-- The selection pair after a switch: the underline shows only on
-- the active tab; its label is bright, the rest sit dimmer.
local function selectionIs(active)
    for _, id in ipairs(order) do
        local b = U.tabButtons[id]
        local want = id == active
        check("S21 underline only on active (" .. active .. "/" .. id .. ")",
            b._tabUnderline:IsShown() == want)
        local c = b._label.textColor or {}
        if want then
            check("S21 active label bright (" .. id .. ")",
                c[1] == 1 and c[2] == 0.87 and c[3] == 0.60,
                "got " .. tostring(c[1]) .. "," .. tostring(c[2]))
        else
            check("S21 inactive label dim (" .. id .. ")",
                c[1] == 0.70 and c[2] == 0.64 and c[3] == 0.55,
                "got " .. tostring(c[1]) .. "," .. tostring(c[2]))
        end
    end
end
U.ShowPage("talents")
selectionIs("talents")
eq("S21 page after ShowPage talents", U.currentPage, "talents")
U.ShowPage("about")
selectionIs("about")

-- Clicking an inactive tab switches the page and moves the pair;
-- clicking the active tab again is a harmless no-op.
U.tabButtons.legacy:FireScript("OnClick")
eq("S21 click switches page", U.currentPage, "legacy")
selectionIs("legacy")
check("S21 legacy page shown", U.pages.legacy.frame:IsShown())
U.tabButtons.legacy:FireScript("OnClick")
eq("S21 re-click active tab is a no-op", U.currentPage, "legacy")
selectionIs("legacy")
U.ShowPage("talents")
end
S21()

-- ===========================================================================
-- S22 — 1.0.11: the read restart (LIVE-READ-PLUMBING-STUDY-2026-12-20).
-- The fixtures now model TONIGHT'S world as well as the happy one:
-- a config/tree mismatch (the old construction's silent death) and
-- plain-nil API returns. The new read must load correctly in the
-- mismatch world, fail with a named, PAINTED reason in the nil
-- world, render partial reads marked partial, defer out of
-- combat, pre-read at login, and never print a raw node ID.
-- (Wrapped in a function, like S20/S21.)
-- ===========================================================================
local function S22()
local U = ITCH.UI
local A = ITCH.Adapter

-- Clean trigger state: no earlier section ever fired an event
-- (the old RegisterEvent stub couldn't deliver one).
U.preRead = {}
U.preReadStamp = 0
U.combatDeferred = false
Harness.inCombat = false

-- (a) Tonight's world: the mismatch fixture. The old read took
-- spec-group-1's config (88, paired to an empty tree) and the
-- biggest class tree independently, read every node under the
-- wrong config, and died silently on its size gate.
F.InstallMismatchClient()
local mCat, mErr = A.FetchClassCatalog()
check("S22 mismatch world: catalog returned", mCat ~= nil, mErr)
if mCat then
    eq("S22 mismatch world: config is the paired one", mCat.configID, 77)
    eq("S22 mismatch world: tree came from the config", mCat.treeID, 1116)
    eq("S22 mismatch world: all 52 nodes read", #mCat.nodeOrder, 52)
    eq("S22 mismatch world: not partial", mCat.partial, false)
    local mLive = Model.BuildFromCatalog(mCat, "Live")
    local mSplit = Model.Split(mLive, mCat)
    check("S22 mismatch world: live split is the real build",
        mSplit[1] == 11 and mSplit[2] == 15 and mSplit[3] == 0,
        table.concat(mSplit, "/"))
end

-- (b) The plain-nil world: no catalog, a plain reason, a log
-- note naming the exit — and the reason PAINTED on the panel
-- (the status defect: Refresh used to return before painting).
-- A FRESH addon instance carries this part: the main instance's
-- Talents page latched loaded back in S11, so its open would
-- never re-run the fetch this section is about.
_G.ITCHDB = nil
_G.IdealTalentComparisonHelperDB = nil
local ITCH2 = Harness.LoadAddon(".")
ITCH2.Store.Init()
F.InstallNilClient()
local nCat, nErr = ITCH2.Adapter.FetchClassCatalog()
check("S22 nil world: no catalog", nCat == nil)
check("S22 nil world: failure carries a plain reason",
    type(nErr) == "string" and #nErr > 0, nErr)
local logText = {}
for _, e in ipairs(IdealTalentComparisonHelperDB.log or {}) do
    logText[#logText + 1] = (e.kind or "") .. " " .. (e.detail or "")
end
contains("S22 nil world: log names the exit",
    table.concat(logText, "\n"), "FetchClassCatalog exit")
ITCH2.UI.Build()
ITCH2.UI.ShowPage("talents")
local tpage2 = ITCH2.UI.pages.talents
check("S22 nil world: page never latched loaded", tpage2.loaded ~= true)
contains("S22 nil world: failure reason painted on the panel",
    tpage2.left.statusLabel:GetText(), "Couldn't read your talents:")
contains("S22 nil world: painted reason is the fetch's reason",
    tpage2.left.statusLabel:GetText(), nErr)
local tpage = U.pages.talents

-- (c) A partial read renders, marked partial, its skips counted
-- and itemised — the thresholds that used to delete it are gone.
F.InstallWarlockClient()
F.InstallLegacyClient()
local origNI = _G.C_Traits.GetNodeInfo
local skipIDs = {}
for _, nm in ipairs({ "Wrack", "Soul Link", "Incinerate" }) do
    skipIDs[F.warlockByName[nm]] = true
end
_G.C_Traits.GetNodeInfo = function(configID, nodeID)
    if skipIDs[nodeID] then return nil end
    return origNI(configID, nodeID)
end
local pCat, pErr = A.FetchClassCatalog()
check("S22 partial: catalog returned", pCat ~= nil, pErr)
if pCat then
    eq("S22 partial: 49 of 52 nodes read", #pCat.nodeOrder, 49)
    eq("S22 partial: marked partial", pCat.partial, true)
    eq("S22 partial: skips counted", #pCat.skipped, 3)
    check("S22 partial: every skip itemised with a reason",
        pCat.skipped[1] ~= nil and type(pCat.skipped[1].reason) == "string"
        and #pCat.skipped[1].reason > 0
        and pCat.skipped[1].nodeID ~= nil)
end
local okPartial = U.LoadLiveInto(tpage.left)
check("S22 partial: panel loads the partial build", okPartial == true)
contains("S22 partial: panel status marks the partial read",
    tpage.left.statusLabel:GetText(), "couldn't be read")
_G.C_Traits.GetNodeInfo = origNI

-- (d) Combat: the talent read defers, the panel says when it
-- will load, and PLAYER_REGEN_ENABLED picks it up.
Harness.inCombat = true
local okCombat = U.LoadLiveInto(tpage.left)
check("S22 combat: talent read defers", okCombat == false)
contains("S22 combat: panel says when it will load",
    tpage.left.statusLabel:GetText(), "In combat")
check("S22 combat: deferral latched", U.combatDeferred == true)
Harness.inCombat = false
Harness.FireEvent("PLAYER_REGEN_ENABLED")
check("S22 regen: deferral cleared", U.combatDeferred == false)
check("S22 regen: deferred pre-read landed",
    U.preRead.talents ~= nil and U.preRead.talents.catalog ~= nil)
Harness.FlushTimers()

-- (e) The login pre-read: fired through the harness's event
-- delivery, delayed through its timer queue — and the first
-- open is served by it even when the client has since broken.
U.preRead = {}
U.preReadStamp = 0
Harness.FireEvent("PLAYER_LOGIN")
Harness.FlushTimers()
check("S22 login: pre-read ran",
    U.preRead.talents ~= nil and U.preRead.talents.catalog ~= nil)
if U.preRead.talents and U.preRead.talents.catalog then
    eq("S22 login: pre-read read the whole tree",
        #U.preRead.talents.catalog.nodeOrder, 52)
end
F.InstallNilClient()
-- The pre-read proof seats into the LEFT panel (1.0.25,
-- FIX-1025 §1g: this block used to load live into the right
-- panel; the seat rule converts any live-sourced seating
-- there to a sandbox copy, so the live-source assertion
-- belongs on the panel that may hold live).
local okPre = U.LoadLiveInto(tpage.left, true)
check("S22 first open served by the pre-read", okPre == true)
check("S22 pre-read build is live-sourced",
    tpage.left.build ~= nil and tpage.left.build.source == "live")
local okFresh = U.LoadLiveInto(tpage.left)
check("S22 fresh fetch in the nil world fails", okFresh == false)
contains("S22 fresh failure paints its reason",
    tpage.left.statusLabel:GetText(), "Couldn't read your talents:")
F.InstallWarlockClient()
F.InstallLegacyClient()

-- (f) A trait event invalidates the pre-read (it is never
-- served stale) and bumps the stamp the cache is keyed on.
U.preRead = {}
U.DoPreRead()
check("S22 trait event: pre-read warm",
    U.preRead.talents ~= nil and U.preRead.talents.catalog ~= nil)
local stampBefore = U.preReadStamp
Harness.FireEvent("TRAIT_CONFIG_UPDATED")
check("S22 trait event: pre-read invalidated", U.preReadStamp > stampBefore)
Harness.FlushTimers()

-- (g) Frame layering: the twins' construction — TOOLTIP strata,
-- frame level 100 — so nameplates no longer cross the window.
eq("S22 main frame strata beats nameplates", U.frame.strata, "TOOLTIP")
eq("S22 main frame level is the twins' 100", U.frame.level, 100)

-- (h) Legacy naming: a perk whose name the game won't give is
-- labelled "Unknown talent" and only its EFFECT is uncatalogued
-- — a raw numeric node ID never renders (the "node 110301"
-- defect). The override-first chain is asserted on talents too.
local wrNode = F.legacyByName["Well Rested"]
F._legacyDefs[wrNode * 100 + 1].name = nil
local lCat, lErr = A.FetchLegacyCatalog()
check("S22 legacy: catalog reads with a nameless perk", lCat ~= nil, lErr)
if lCat then
    local lLive = Model.BuildFromCatalog(lCat, "Live Legacy")
    local lText = linesText(Summary.BuildText(lCat, lLive))
    -- The 1.0.17 display form puts the name in gold codes, so
    -- the name and the uncatalogued body are asserted apart.
    contains("S22 legacy: uncatalogued perk named, not numbered",
        lText, "Unknown talent")
    contains("S22 legacy: uncatalogued body follows the name",
        lText, "— effect not yet catalogued.")
    check("S22 legacy: no raw node ID renders anywhere",
        lText:find("node %d") == nil, lText:sub(1, 200))
    eq("S22 NodeName never returns an ID",
        Model.NodeName(lCat, 424242), "Unknown talent")
end
local ovNode = F.warlockByName["Wrack"]
F.warlockDefs[F.warlockDefByNode[ovNode]].overrideName = "Overridden Wrack"
F.warlockDefs[F.warlockDefByNode[ovNode]].overrideIcon = "texOverride"
local oCat = A.FetchClassCatalog()
check("S22 override: catalog returned", oCat ~= nil)
if oCat then
    eq("S22 override name wins", oCat.nodes[ovNode].entries[1].name,
        "Overridden Wrack")
    eq("S22 override icon wins", oCat.nodes[ovNode].entries[1].icon,
        "texOverride")
end
end
S22()

-- ===========================================================================
-- S23 — 1.0.12: the cleanup build (Thaxtin's live pass on 1.0.11,
-- 2026-12-20). The read held live — his build loaded whole — but
-- the presentation failed four ways: node tooltips rendered
-- UNDER the TOOLTIP-strata panel; fixed-cell trees spilled over
-- the summary, past the panel's bottom edge, and (Legacy) over
-- the panel seam onto the neighbouring panel; the pages wasted
-- 58px of headroom above the guide bar while the panels starved;
-- and the left panel's Clear was dead, gated on IsEditable,
-- which the live panel never is. Each row below pins one fix to
-- the geometry or scripts the harness recorded. (Wrapped in a
-- function, like S20–S22.) The tooltip rows that stood here as
-- (a) pinned 1.0.12's GameTooltip raise; 1.0.14 replaced the
-- raise with ITCH's own tooltip frame (the client re-levels
-- GameTooltip on show, so the raise never held live) and the
-- tooltip rows live in S25 now.
-- ===========================================================================
local function S23()
local U = ITCH.UI

local function rectsOverlap(a, b)
    return a.left < b.right and b.left < a.right
        and a.top < b.bottom and b.top < a.bottom
end
local function rectInside(inner, outer)
    return inner.left >= outer.left and inner.right <= outer.right
        and inner.top >= outer.top and inner.bottom <= outer.bottom
end

-- (a) Tooltip layering: moved to S25 (1.0.14) — see there.
F.InstallWarlockClient()
F.InstallLegacyClient()
U.ShowPage("talents")
local tpage = U.pages.talents

-- (b) Tree geometry: every tile inside its region and its
-- panel, no two tiles overlapping, summary disjoint — checked
-- on the real Warlock tree (11 columns x 7 rows, the capture's
-- shape), whose fixed-cell layout spilled on every axis.
local function checkTreeGeometry(name, panel)
    local regionR = panel.treeRegion:GetRect()
    local panelR = panel.frame:GetRect()
    local tiles = {}
    for _, tile in pairs(panel.tiles) do tiles[#tiles + 1] = tile end
    check(name .. ": tiles rendered", #tiles > 0)
    local allInRegion, allInPanel = true, true
    for _, tile in ipairs(tiles) do
        local r = tile:GetRect()
        if not rectInside(r, regionR) then allInRegion = false end
        if not rectInside(r, panelR) then allInPanel = false end
    end
    check(name .. ": every tile inside the tree region", allInRegion)
    check(name .. ": every tile inside the panel", allInPanel)
    local overlap = false
    for i = 1, #tiles do
        for j = i + 1, #tiles do
            if rectsOverlap(tiles[i]:GetRect(), tiles[j]:GetRect()) then
                overlap = true
            end
        end
    end
    check(name .. ": no two tiles overlap", not overlap)
    -- 1.0.17: the per-panel summary region is gone (summaries
    -- live in the page's band); the region itself must sit
    -- inside the panel — the zone discipline S11 also pins.
    check(name .. ": tree region inside the panel", rectInside(regionR, panelR))
    return #tiles
end

U.LoadLiveInto(tpage.left)
local sb = Model.Clone(tpage.left.build)
sb.source = "sandbox"
tpage.right.catalog = tpage.left.catalog
tpage.right:SetBuild(sb)
U.RefreshAll("talents")
local tn = checkTreeGeometry("S23 talents left", tpage.left)
eq("S23 talents tiles are the whole tree", tn, 52)
checkTreeGeometry("S23 talents right", tpage.right)

-- Cross-panel: no tile of one panel may reach the other panel's
-- tiles — the seam spill was the overlap Thaxtin actually saw.
local function crossPanelClear(name, page)
    local clash = false
    for _, lt in pairs(page.left.tiles) do
        local lr = lt:GetRect()
        for _, rt in pairs(page.right.tiles) do
            if rectsOverlap(lr, rt:GetRect()) then clash = true end
        end
    end
    check(name .. ": no tile crosses the panel seam", not clash)
end
crossPanelClear("S23 talents", tpage)

-- (c) Legacy at the capture's real shape: three sparse 4x4
-- trees, 12 columns across — the layout whose third tree
-- spilled over the seam live. Same geometry contract, plus the
-- full node count.
F.InstallLegacyCaptureClient()
local capCat, capErr = ITCH.Adapter.FetchLegacyCatalog()
check("S23 capture legacy catalog returned", capCat ~= nil, capErr)
if capCat then
    eq("S23 capture legacy node count", #capCat.nodeOrder, 27)
    local lpage = U.pages.legacy
    lpage.left.catalog = capCat
    lpage.left:SetBuild(Model.BuildFromCatalog(capCat, "Live Legacy"))
    local lsb = Model.Clone(lpage.left.build)
    lsb.source = "sandbox"
    lpage.right.catalog = capCat
    lpage.right:SetBuild(lsb)
    lpage.left:Refresh()
    lpage.right:Refresh()
    local ln = checkTreeGeometry("S23 legacy left", lpage.left)
    eq("S23 legacy tiles are all 27 nodes", ln, 27)
    checkTreeGeometry("S23 legacy right", lpage.right)
    crossPanelClear("S23 legacy", lpage)
end

-- (d) Clear on the panels that carry it (1.0.25, FIX-1025
-- §1i: Clear and Undo are the right panel's buttons now —
-- the left panels' Clear/Undo rows, including the 1.0.12
-- undo-after-clear-on-the-left rows, RETIRE with their
-- buttons; the behaviour they certified is superseded by
-- the layout, not lost: the right panels' rows below carry
-- Clear and its Undo on both tabs). Each Clear leaves the
-- panel holding an empty sandbox build, refreshed, with
-- the status painted; Undo after a clear restores what was
-- cleared: Clear is panel-local.
local function clearRow(name, panel, placedBefore)
    eq(name .. ": points before clear",
        panel.build and Model.PointsPlaced(panel.build), placedBefore)
    panel.clearBtn:FireScript("OnClick")
    check(name .. ": build still present", panel.build ~= nil)
    eq(name .. ": points after clear",
        panel.build and Model.PointsPlaced(panel.build), 0)
    eq(name .. ": cleared build is a sandbox",
        panel.build and panel.build.source, "sandbox")
    eq(name .. ": status painted", panel.statusLabel:GetText(), "Cleared.")
end
clearRow("S23 clear talents right", tpage.right, 26)
tpage.right.undoBtn:FireScript("OnClick")
eq("S23 undo after clear restores the points",
    Model.PointsPlaced(tpage.right.build), 26)
eq("S23 undo after clear restores the sandbox build",
    tpage.right.build.source, "sandbox")
local lpage2 = U.pages.legacy
clearRow("S23 clear legacy right", lpage2.right, 3)

-- (e) The push-up, pinned: guide bar at the page top, panels
-- starting under it, panel height and tree region grown.
-- The panel seat re-pins to its relation (1.0.25, §1j): the
-- bar's bottom less the standing 6 gap — it read −76 while
-- the bar stood 66 tall, and reads lower by the guide
-- line's growth now.
local barP = (tpage.guideBar.points[1]) or {}
eq("S23 guide bar sits at the page top", barP.y, -4)
local lp = (tpage.left.frame.points[1]) or {}
eq("S23 panels start under the guide bar", lp.y,
    barP.y - tpage.guideBar:GetHeight() - 6)
eq("S23 panel height", U.PANEL_H, 474)
eq("S23 tree region height", U.TREE_H, 400)
end
S23()

-- ===========================================================================
-- S24 — 1.0.13: summary line icons (Thaxtin's direction from his
-- live pass on 1.0.12, 2026-12-20: "lets put each icon(s) of
-- talent to the left of each summary line"). Every summary line
-- that describes a talent carries that talent's icon as an inline
-- texture at its left — the icon of the entry the line's numbers
-- describe, resolved override-first at fetch time — on both tabs
-- (the builder is shared). line.text stays the plain words: the
-- diff compares text, and the band's middle column computes its
-- figures from it (1.0.17). The icons ride
-- line.icons, an array: BuildLines never merges talents into one
-- line (the settled honesty rule), so a line's list holds its one
-- talent's icon today — and the multi-icon rendering is pinned
-- at the renderer with a two-icon record, so any line with
-- several source talents inherits it whole. (Wrapped in a
-- function, like S20–S23.)
-- ===========================================================================
local function S24()
local U = ITCH.UI
local A = ITCH.Adapter

local function esc(icon) return "|T" .. tostring(icon) .. ":12:12|t" end

F.InstallWarlockClient()
F.InstallLegacyClient()
local cat = A.FetchClassCatalog()
check("S24 catalog returned", cat ~= nil)
local liveB = Model.BuildFromCatalog(cat, "Live")
local lines = Summary.BuildLines(cat, liveB)
check("S24 fixture build has summary lines", #lines > 10, #lines)

-- (a) Every line of the fixture build carries its own talent's
-- icon: the record's icons are the picked entry's, and the
-- display text is the 1.0.17 form — icon, the talent's name in
-- landmark gold, then the line's effect (line.body).
local allCarried, allPrefixed = true, true
for _, line in ipairs(lines) do
    local node = cat.nodes[line.nodeID]
    local pick = liveB.nodes[line.nodeID]
    local entry = node and pick and node.entryByID[pick.entry]
    if not entry or not entry.icon then allCarried = false end
    if not line.icons or line.icons[1] ~= (entry and entry.icon) then
        allCarried = false
    end
    local joiner = line.body:sub(1, 1) == " " and "" or " "
    local want = esc(entry and entry.icon or "") .. " "
        .. "|cffffd200" .. (line.name or "") .. "|r" .. joiner .. line.body
    if entry and Summary.DisplayText(line) ~= want then
        allPrefixed = false
    end
end
check("S24 every line record carries its talent's icon", allCarried)
check("S24 every display line is icon, gold name, effect", allPrefixed)

-- An uncatalogued talent's line carries its icon too — the icon
-- comes from the node/entry data, never the effect catalogue.
-- Talents kind: a synthetic catalog under a class with no DB.
local mageSyn = F.SyntheticCatalog()
mageSyn.classFile = "MAGE"
local mageBuild = Model.NewBuild("B", "sandbox")
mageBuild.nodes[1] = { entry = 101, rank = 2 }
local mageLines = Summary.BuildLines(mageSyn, mageBuild)
eq("S24 uncatalogued talent line count", #mageLines, 1)
if mageLines[1] then
    eq("S24 uncatalogued talent kind", mageLines[1].kind, "uncatalogued")
    eq("S24 uncatalogued talent line carries its icon",
        Summary.DisplayText(mageLines[1]),
        "|Ttex:12:12|t |cffffd200" .. mageLines[1].name .. "|r" .. mageLines[1].body)
end
-- Legacy kind: "Bartering" has no verified row.
local lCat = A.FetchLegacyCatalog()
check("S24 legacy catalog returned", lCat ~= nil)
if lCat then
    local bID = F.legacyByName["Bartering"]
    local lb = Model.NewBuild("B", "sandbox")
    lb.nodes[bID] = { entry = lCat.nodes[bID].entries[1].entryID, rank = 1 }
    local bLines = Summary.BuildLines(lCat, lb)
    eq("S24 uncatalogued legacy line count", #bLines, 1)
    if bLines[1] then
        eq("S24 uncatalogued legacy kind", bLines[1].kind, "uncatalogued")
        local bIcon = lCat.nodes[bID].entries[1].icon
        check("S24 uncatalogued legacy entry has an icon to carry", bIcon ~= nil)
        eq("S24 uncatalogued legacy line carries its icon",
            Summary.DisplayText(bLines[1]),
            esc(bIcon) .. " |cffffd200" .. bLines[1].name .. "|r" .. bLines[1].body)
    end
    -- And a catalogued Legacy line (Well Rested, held live).
    local lLive = Model.BuildFromCatalog(lCat, "Live Legacy")
    local wrLines = Summary.BuildLines(lCat, lLive)
    check("S24 catalogued legacy lines exist", #wrLines > 0, #wrLines)
    local wrOK = true
    for _, line in ipairs(wrLines) do
        local node = lCat.nodes[line.nodeID]
        local pick = lLive.nodes[line.nodeID]
        local entry = node and pick and node.entryByID[pick.entry]
        local joiner = line.body:sub(1, 1) == " " and "" or " "
        local want = esc(entry and entry.icon or "") .. " "
            .. "|cffffd200" .. (line.name or "") .. "|r" .. joiner .. line.body
        if not entry or Summary.DisplayText(line) ~= want then
            wrOK = false
        end
    end
    check("S24 catalogued legacy lines carry their icons", wrOK)
end

-- (b) A line with several source talents carries each of their
-- icons, in order, ahead of the words.
eq("S24 multi-talent line carries each icon",
    Summary.DisplayText({ text = "Two talents together.", icons = { "texA", "texB" } }),
    "|TtexA:12:12|t |TtexB:12:12|t Two talents together.")

-- (c) Lines with no talent behind them carry no icon: the empty
-- build's whole text is the bare framing line, and a record with
-- no icons renders its words untouched.
local emptyTexts = Summary.BuildText(cat, Model.NewBuild("B", "sandbox"))
eq("S24 empty build text is the bare framing line",
    emptyTexts[1], "No points placed — nothing to summarise.")
check("S24 framing line carries no icon markup",
    table.concat(emptyTexts, "\n"):find("|T", 1, true) == nil)
eq("S24 iconless record renders bare",
    Summary.DisplayText({ text = "Totals." }), "Totals.")
eq("S24 empty icon list renders bare",
    Summary.DisplayText({ text = "Totals.", icons = {} }), "Totals.")

-- (d) The summary band, icons rendered (1.0.17): the band's
-- left cells carry the icon prefixes; the scroll child covers
-- every shown row; and the zone contract holds with icons in —
-- the band sits disjoint from both panels' tree regions.
local function rectsOverlap(a, b)
    return a.left < b.right and b.left < a.right
        and a.top < b.bottom and b.top < a.bottom
end
local function rectInside(inner, outer)
    return inner.left >= outer.left and inner.right <= outer.right
        and inner.top >= outer.top and inner.bottom <= outer.bottom
end
U.ShowPage("talents")
local tpage = U.pages.talents
U.LoadLiveInto(tpage.left)
local rsb = Model.Clone(tpage.left.build)
rsb.source = "sandbox"
tpage.right.catalog = tpage.left.catalog
tpage.right:SetBuild(rsb)
U.RefreshAll("talents")
local bandTexts = {}
local rowsHeight = 0
for _, rf in ipairs(tpage.bandRows) do
    if rf.frame:IsShown() then
        bandTexts[#bandTexts + 1] = rf.leftText:GetText()
        rowsHeight = rowsHeight + rf.frame:GetHeight() + 2
    end
end
check("S24 band summary carries icon prefixes",
    table.concat(bandTexts, "\n"):find("|T", 1, true) ~= nil)
check("S24 band scroll child covers the shown rows",
    tpage.bandBox.content:GetHeight() >= rowsHeight)
local bandR = tpage.bandBox.scroll:GetRect()
local regionR = tpage.left.treeRegion:GetRect()
local regionR2 = tpage.right.treeRegion:GetRect()
check("S24 band disjoint from the tree regions (icons in)",
    not rectsOverlap(regionR, bandR) and not rectsOverlap(regionR2, bandR))

-- Appended item (1.0.13, carried to the band 1.0.17): the
-- band's column headings name the panels by what they hold at
-- render time. The arrangement above is the usual one (live
-- left, sandbox right) and the derived headings match it...
eq("S24 band headings name the usual arrangement as it is",
    tpage.bandLeftTitle:GetText() .. " / " .. tpage.bandRightTitle:GetText(),
    "Live — Summary / Sandbox — Summary")
-- ...and the headings follow what the panels hold, not
-- their positions: a right panel holding an imported build
-- is named for it. (The arrangement this block used to
-- build — Thaxtin's 1.0.12 swap, live loaded into the right
-- panel — is the one 1.0.25's seat rule abolishes, FIX-1025
-- §1g: the right panel can no longer hold a live-sourced
-- build, so the derivation is proven on a state the new
-- regime allows.)
local impHeld = Model.Clone(tpage.left.build)
impHeld.source = "imported"
impHeld.label = "Imported — S24 arrangement"
tpage.right:SetBuild(impHeld)
U.RefreshBand("talents")
eq("S24 band headings follow what the panels hold",
    tpage.bandLeftTitle:GetText() .. " / " .. tpage.bandRightTitle:GetText(),
    "Live — Summary / Imported — Summary")
-- With a panel empty, its heading falls back to the
-- position-only form rather than naming a build that isn't
-- there.
tpage.right.build = nil
U.RefreshBand("talents")
eq("S24 band heading falls back when a panel is empty",
    tpage.bandRightTitle:GetText(), "Right panel — Summary")

-- (e) An icon that cannot be read renders NO markup — the plain
-- line, never a broken texture: an entry with no icon at all,
-- and an icon value carrying the escape's own delimiters. The
-- other direction is pinned too: a numeric file ID is a real
-- client shape and renders.
local syn = F.SyntheticCatalog()
syn.nodes[1].entryByID[101].icon = nil
syn.nodes[2].entryByID[201].icon = "bad|path:with"
syn.nodes[5].entryByID[501].icon = 123456
local eb = Model.NewBuild("B", "sandbox")
eb.nodes[1] = { entry = 101, rank = 1 }
eb.nodes[2] = { entry = 201, rank = 1 }
eb.nodes[5] = { entry = 501, rank = 1 }
local eLines = Summary.BuildLines(syn, eb)
eq("S24 unreadable-icon line count", #eLines, 3)
if #eLines == 3 then
    eq("S24 missing icon renders name and effect, no markup",
        Summary.DisplayText(eLines[1]),
        "|cffffd200" .. eLines[1].name .. "|r" .. eLines[1].body)
    eq("S24 corrupt icon renders name and effect, no markup",
        Summary.DisplayText(eLines[2]),
        "|cffffd200" .. eLines[2].name .. "|r" .. eLines[2].body)
    eq("S24 numeric fileID icon renders",
        Summary.DisplayText(eLines[3]),
        "|T123456:12:12|t |cffffd200" .. eLines[3].name .. "|r" .. eLines[3].body)
    local disp = {}
    for _, l in ipairs(eLines) do disp[#disp + 1] = Summary.DisplayText(l) end
    check("S24 corrupt icon leaves no trace in the text",
        table.concat(disp, "\n"):find("bad", 1, true) == nil)
end
end
S24()

-- ===========================================================================
-- S25 — the node tooltip (1.0.14–1.0.16; Thaxtin's live catch,
-- four builds running: "tooltips still behind the panel").
-- 1.0.12 raised GameTooltip and S23 certified the raise — but
-- the client re-levels GameTooltip when it shows, so live the
-- raise never held. 1.0.14 drew ITCH's own frame instead, but
-- parented it to the screen at the panel's level + 100; live,
-- behind again. 1.0.15 re-asserted the offset on every hover
-- against a panel that supposedly climbs as it is clicked and
-- dragged; live, behind again. The Lab's draw-order probe
-- (run live on 1.0.15) then settled the mechanism by
-- measurement: PARENTAGE is the gate — a screen-parented frame
-- renders under the panel's children at ANY level (the probe's
-- frame at 1100 included), a panel child enters the panel's
-- own stack where relative level orders it (its child at + 10
-- topped everything), and the panel's level never moved (100
-- before and after a drag), killing 1.0.15's premise outright.
-- 1.0.16 therefore parents the tooltip and its underlay to
-- the panel itself: strata inherited and never set, levels set
-- once at build as panel-relative offsets (+ 100 / + 99), and
-- the re-assert gone whole. The layering rows below are keyed
-- on parentage through the harness's draw-order model
-- (Harness.DrawsOverPanel): the real tooltip must pass it,
-- and a screen-parented variant at panel + 1000 must FAIL it —
-- the probe's B2 frame, rebuilt on the bench. GameTooltip is
-- tripwired for the whole section: any touch during a hover
-- fails the suite. (Wrapped in a function, like S20–S24.)
-- ===========================================================================
local function S25()
local U = ITCH.UI

-- (d) The tripwire, installed before any hover: GameTooltip must
-- not be shown, raised, or written while ITCH's own tooltip
-- serves a hover. (Its legitimate users — the minimap button's
-- tooltip, S14 — ran earlier and are not exercised here.)
local gt = _G.GameTooltip
local gtTouched = false
local gtMethods = { "SetOwner", "AddLine", "Show", "Hide",
    "SetFrameLevel", "SetFrameStrata" }
for _, m in ipairs(gtMethods) do
    gt[m] = function() gtTouched = true end
end

local function tipLines()
    local out = {}
    local tip = U.nodeTip
    if not tip then return out end
    for _, child in ipairs(tip.children) do
        if child.kind == "FontString" and child:IsShown() then
            out[#out + 1] = child
        end
    end
    return out
end
local function tipTexts()
    local texts = {}
    for _, fs in ipairs(tipLines()) do texts[#texts + 1] = fs:GetText() end
    return texts
end

F.InstallWarlockClient()
F.InstallLegacyClient()
U.ShowPage("talents")
local tpage = U.pages.talents
U.LoadLiveInto(tpage.left)
local sb = Model.Clone(tpage.left.build)
sb.source = "sandbox"
tpage.right.catalog = tpage.left.catalog
tpage.right:SetBuild(sb)
U.RefreshAll("talents")

-- A ranked node to hover: the content lines exist at rank > 0.
local hovID, hovTile
for nodeID, tile in pairs(tpage.left.tiles) do
    local pick = tpage.left.build.nodes[nodeID]
    if pick and pick.rank > 0 then hovID, hovTile = nodeID, tile break end
end
check("S25 a ranked tile exists to hover", hovTile ~= nil)
if hovTile then
    local node = tpage.left.catalog.nodes[hovID]
    local pick = tpage.left.build.nodes[hovID]
    local entry = node.entryByID[pick.entry] or node.entries[1]
    hovTile:FireScript("OnEnter")
    local tip = U.nodeTip
    check("S25 ITCH's own tooltip frame exists", tip ~= nil)
    if tip then
        -- (a) Parentage: the tooltip and its underlay are
        -- children of the panel itself — the probe's gate.
        eq("S25 tooltip parent is the panel", tip:GetParent(), U.frame)
        eq("S25 underlay parent is the panel",
            U.nodeTipUnderlay and U.nodeTipUnderlay:GetParent(), U.frame)
        -- (b) The levels: panel-relative offsets set once at
        -- build — tooltip + 100, underlay one below at + 99 —
        -- with the strata inherited from the panel, never set
        -- on either frame.
        eq("S25 tooltip level is the panel + 100",
            tip:GetFrameLevel(), U.frame:GetFrameLevel() + 100)
        eq("S25 underlay level is the panel + 99",
            U.nodeTipUnderlay and U.nodeTipUnderlay:GetFrameLevel(),
            U.frame:GetFrameLevel() + 99)
        check("S25 tooltip strata never set (inherited)",
            tip.strata == nil)
        check("S25 underlay strata never set (inherited)",
            U.nodeTipUnderlay and U.nodeTipUnderlay.strata == nil)
        check("S25 tooltip shown on hover", tip:IsShown())
        check("S25 underlay shown with it",
            U.nodeTipUnderlay and U.nodeTipUnderlay:IsShown())
        check("S25 tooltip clamped to screen", tip.clampedToScreen == true)
        -- (c) The draw-order model, keyed on parentage: the
        -- real tooltip and its underlay draw over the panel's
        -- content...
        check("S25 tooltip draws over the panel (parentage model)",
            Harness.DrawsOverPanel(tip, U.frame))
        check("S25 underlay draws over the panel (parentage model)",
            U.nodeTipUnderlay
                and Harness.DrawsOverPanel(U.nodeTipUnderlay, U.frame))
        -- ...and a screen-parented frame does NOT, at any
        -- level — the probe's B2 (TOOLTIP, 1100, under the
        -- panel's buttons), rebuilt here at panel + 1000: it
        -- out-levels the tooltip and still fails the model.
        local variant = CreateFrame("Frame", nil, UIParent,
            "BackdropTemplate")
        variant:SetFrameStrata(U.frame:GetFrameStrata())
        variant:SetFrameLevel(U.frame:GetFrameLevel() + 1000)
        check("S25 screen-parented variant out-levels the tooltip",
            variant:GetFrameLevel() > tip:GetFrameLevel())
        check("S25 screen-parented variant fails the layering model",
            not Harness.DrawsOverPanel(variant, U.frame))
        -- (d) The content: name, rank, the node's own summary
        -- lines — the same lines the summary builder composes
        -- for that node alone, rendered in the band's display
        -- form (1.0.17: icon · name · effect).
        local texts = tipTexts()
        eq("S25 tooltip opens with the talent name", texts[1], entry.name)
        eq("S25 tooltip rank line", texts[2],
            string.format("Rank %d/%d", pick.rank,
                entry.maxRanks or node.maxRanks or 0))
        local one = Model.NewBuild("x", "sandbox")
        one.nodes[hovID] = { entry = pick.entry, rank = pick.rank }
        local want = Summary.BuildLines(tpage.left.catalog, one)
        eq("S25 tooltip line count is name + rank + summary",
            #texts, 2 + #want)
        local same = #texts == 2 + #want
        for i, line in ipairs(want) do
            if texts[2 + i] ~= Summary.DisplayText(line) then same = false end
        end
        check("S25 tooltip summary lines match the builder's display lines", same)
        local lines = tipLines()
        local r, g, b = lines[1]:GetTextColor()
        check("S25 name line is landmark gold",
            r == 1 and g == 0.82 and b == 0,
            tostring(r) .. "," .. tostring(g) .. "," .. tostring(b))
        -- (d) The live panel is not editable: no hint lines.
        local hasHint = false
        for _, t in ipairs(texts) do
            if t:find("Left-click", 1, true) then hasHint = true end
        end
        check("S25 no click hints on the live panel", not hasHint)
    end
    -- Leaving the tile hides it, underlay in lockstep.
    hovTile:FireScript("OnLeave")
    check("S25 tooltip hidden on leave", not U.nodeTip:IsShown())
    check("S25 underlay hidden on leave", not U.nodeTipUnderlay:IsShown())

    -- (d) The sandbox panel is editable: the click hint appears;
    -- a single-entry node carries no choice hint.
    local rTile = tpage.right.tiles[hovID]
    check("S25 sandbox tile exists", rTile ~= nil)
    if rTile then
        rTile:FireScript("OnEnter")
        local hint, choice = false, false
        for _, t in ipairs(tipTexts()) do
            if t == "Left-click: add a point · Right-click: remove" then hint = true end
            if t == "Shift-click: switch the choice" then choice = true end
        end
        check("S25 editable panel shows the click hint", hint)
        check("S25 single-entry node shows no choice hint", not choice)
        rTile:FireScript("OnLeave")
    end
end

-- (d) The choice hint, on the synthetic catalog's two-entry node,
-- rendered into the sandbox panel directly.
local syn = F.SyntheticCatalog()
local sp = tpage.right
sp.catalog = syn
local sb2 = Model.NewBuild("Sandbox", "sandbox")
sb2.nodes[3] = { entry = 301, rank = 1 }
sp:SetBuild(sb2)
sp:RenderTree()
local cTile = sp.tiles[3]
check("S25 choice tile exists", cTile ~= nil)
if cTile then
    cTile:FireScript("OnEnter")
    local choice = false
    for _, t in ipairs(tipTexts()) do
        if t == "Shift-click: switch the choice" then choice = true end
    end
    check("S25 choice node shows the switch hint", choice)
    eq("S25 choice tooltip names the picked entry", tipTexts()[1], "Choice Fire")
    cTile:FireScript("OnLeave")
end

-- The Legacy tab: the same tile/tooltip path serves its tiles.
U.ShowPage("legacy")
local lpage = U.pages.legacy
U.LoadLiveInto(lpage.left)
local lTile, lID
for nodeID, tile in pairs(lpage.left.tiles) do
    local pick = lpage.left.build.nodes[nodeID]
    if pick and pick.rank > 0 then lID, lTile = nodeID, tile break end
end
check("S25 a ranked Legacy tile exists to hover", lTile ~= nil)
if lTile then
    lTile:FireScript("OnEnter")
    check("S25 Legacy hover shows the same tooltip frame",
        U.nodeTip:IsShown())
    local lnode = lpage.left.catalog.nodes[lID]
    local lpick = lpage.left.build.nodes[lID]
    local lentry = lnode.entryByID[lpick.entry] or lnode.entries[1]
    eq("S25 Legacy tooltip opens with the perk name",
        tipTexts()[1], lentry.name)
    lTile:FireScript("OnLeave")
    check("S25 Legacy tooltip hidden on leave", not U.nodeTip:IsShown())
end

-- (d) The tripwire verdict, after every hover above.
check("S25 GameTooltip never touched during hovers", not gtTouched)
for _, m in ipairs(gtMethods) do gt[m] = nil end
end
S25()

-- ===========================================================================
-- S26 — 1.0.17: the window redesign (Thaxtin's verdict on the
-- old layout — "frankly sucks", "looks and feels clunky" — the
-- approved mock, and HQ's clearance of the brief, colours
-- confined to the middle column's figures included). Pins: the
-- middle column's figures (numeric deltas, word-form fallback,
-- "not yet catalogued", dash for same), connector lines from
-- the catalogue's edges with spent paths brighter, fixed 40px
-- tiles inside their regions on the WIDEST catalogue trees
-- (HQ's gate expectation — the S23 discipline carried to the
-- new geometry), the five-button panels and the More menu's
-- parentage, the guide as one plain sentence with Lock/Unlock
-- and the slider only while locked, Expand growing the band
-- without rescaling tiles, and the final footer form with its
-- rendered width asserted against the panel. (Wrapped in a
-- function, like S20–S25.)
-- ===========================================================================
local function S26()
local U = ITCH.UI
local A = ITCH.Adapter
local Guide = ITCH.Guide

local function rectInside(inner, outer)
    return inner.left >= outer.left and inner.right <= outer.right
        and inner.top >= outer.top and inner.bottom <= outer.bottom
end

-- (a) The middle column's figures, on the pure band rows.
F.InstallWarlockClient()
F.InstallLegacyClient()
local cat = A.FetchClassCatalog()
check("S26 catalog returned", cat ~= nil)
local function buildWith(picks)
    local b = Model.NewBuild("B", "sandbox")
    for name, rank in pairs(picks) do
        local id = F.warlockByName[name]
        b.nodes[id] = { entry = cat.nodes[id].entries[1].entryID, rank = rank }
    end
    return b
end
local function rowsFor(a, b)
    return Summary.BandRows(Summary.BuildLines(cat, a), Summary.BuildLines(cat, b))
end
local function findRow(rows, name, kind)
    for _, r in ipairs(rows) do
        if r.kind == kind
            and ((r.left and r.left.name == name)
                or (r.right and r.right.name == name)) then
            return r
        end
    end
    return nil
end

-- Changed: the figure is the DIFFERENCE between the two
-- numbers (Improved Corruption rank 1 -> 5: damage 2% -> 10%,
-- cast time 0.4 -> 2 sec).
local chRows = rowsFor(buildWith({ ["Improved Corruption"] = 1 }),
    buildWith({ ["Improved Corruption"] = 5 }))
local dmgRow = nil
for _, r in ipairs(chRows) do
    if r.kind == "changed" and r.delta == "+8%" then dmgRow = r end
end
check("S26 changed row carries the numeric difference (+8%)", dmgRow ~= nil)
local castRow = nil
for _, r in ipairs(chRows) do
    if r.kind == "changed" and r.delta == "+1.6 sec" then castRow = r end
end
check("S26 changed row carries the cast-time difference (+1.6 sec)", castRow ~= nil)
if dmgRow then eq("S26 changed row kind tag", dmgRow.deltaKind, "change") end

-- Gained / lost: the figure is the effect's full number,
-- signed — under the column's budget since 1.0.20 (Siphon
-- Life's line is the over-budget case: see the rows below).
local gRows = rowsFor(buildWith({ Suppression = 1 }),
    buildWith({ Suppression = 1, ["Siphon Life"] = 1 }))
local slGain = findRow(gRows, "Siphon Life", "gained")
check("S26 gained row exists", slGain ~= nil)
if slGain then
    -- 1.0.20 (Thaxtin's settlement of the FIX-1020 scope
    -- touch): this line's full figure runs 29 bytes against
    -- the column's 28-byte budget, so the figure closes with
    -- ", +2 more" and states its omission — the 1.0.17
    -- every-number reading stands amended for over-budget
    -- lines. The full numbers ride the row's own side line,
    -- in full, as they always have.
    contains("S26 gained figure states its omission past the budget",
        slGain.delta, ", +2 more")
    contains("S26 gained line's full numbers stand on its side line",
        slGain.right and slGain.right.text, "150")
    eq("S26 gained row kind tag", slGain.deltaKind, "gain")
end
local lRows = rowsFor(buildWith({ Suppression = 1, ["Siphon Life"] = 1 }),
    buildWith({ Suppression = 1 }))
local slLoss = findRow(lRows, "Siphon Life", "lost")
check("S26 lost row exists", slLoss ~= nil)
if slLoss then
    contains("S26 lost figure states its omission past the budget",
        slLoss.delta, ", +2 more")
    contains("S26 lost line's full numbers stand on its side line",
        slLoss.left and slLoss.left.text, "150")
    eq("S26 lost row kind tag", slLoss.deltaKind, "loss")
end

-- A gained line with no number in it falls back to its own
-- first words, shortened — never an invented figure (Improved
-- Health Funnel's fourth effect is words only).
local hfRows = rowsFor(buildWith({ Suppression = 1 }),
    buildWith({ Suppression = 1, ["Improved Health Funnel"] = 1 }))
local wordRow = nil
for _, r in ipairs(hfRows) do
    if r.kind == "gained" and r.delta == "Allows Health Funnel to…" then
        wordRow = r
    end
end
check("S26 numberless gained line falls back to its first words", wordRow ~= nil)

-- Identical builds: every row is "same" and carries no figure
-- (the UI draws the faint dash for these).
local sameRows = rowsFor(buildWith({ Suppression = 2 }),
    buildWith({ Suppression = 2 }))
local allSame = #sameRows > 0
for _, r in ipairs(sameRows) do
    if r.kind ~= "same" or r.delta ~= nil then allSame = false end
end
check("S26 identical builds give only same rows, no figures", allSame)

-- An uncatalogued talent's gained line says so in the middle
-- column too — its numbers are not known, so none are shown.
local mageSyn = F.SyntheticCatalog()
mageSyn.classFile = "MAGE"
local mageB = Model.NewBuild("B", "sandbox")
mageB.nodes[1] = { entry = 101, rank = 2 }
local mageRows = Summary.BandRows(
    Summary.BuildLines(mageSyn, Model.NewBuild("A", "sandbox")),
    Summary.BuildLines(mageSyn, mageB))
eq("S26 uncatalogued gained row count", #mageRows, 1)
if mageRows[1] then
    eq("S26 uncatalogued gained figure", mageRows[1].delta, "not yet catalogued")
end

-- Anchoring: a gain whose talent follows every shared talent
-- lands AFTER the shared rows (and a loss likewise).
eq("S26 trailing gain lands after the shared rows",
    gRows[#gRows] and gRows[#gRows].kind, "gained")
eq("S26 trailing loss lands after the shared rows",
    lRows[#lRows] and lRows[#lRows].kind, "lost")

-- (b) Geometry: the window, the floor, fixed tiles, edges.
U.ShowPage("talents")
local tpage = U.pages.talents
U.LoadLiveInto(tpage.left)
local clone = Model.Clone(tpage.left.build)
clone.source = "sandbox"
tpage.right.catalog = tpage.left.catalog
tpage.right:SetBuild(clone)
U.RefreshAll("talents")
eq("S26 window width sized around the trees", U.WIN_W, 1380)
eq("S26 panel width", U.PANEL_W, 612)
eq("S26 panel height", U.PANEL_H, 474)
check("S26 panel meets the SOP floor (560 x 450)",
    U.PANEL_W >= 560 and U.PANEL_H >= 450)
-- The button census (1.0.25, FIX-1025 §1i — this block used
-- to assert the 1.0.17 five buttons and the absence of the
-- pre-1.0.17 four; the census is now the §1i stacks. S34
-- carries the stacks' own relations: centring, bindings,
-- tooltips, the Legacy mirror).
check("S26 left panel carries exactly Copy Export Save",
    tpage.left.copyBtn ~= nil and tpage.left.exportBtn ~= nil
    and tpage.left.saveBtn ~= nil)
check("S26 left panel's removed buttons are gone",
    tpage.left.liveBtn == nil and tpage.left.clearBtn == nil
    and tpage.left.undoBtn == nil and tpage.left.moreBtn == nil
    and tpage.left.importBtn == nil and tpage.left.loadBtn == nil
    and tpage.left.guideBtn == nil)
check("S26 right panel carries exactly Clear Undo Import Export Save Load",
    tpage.right.clearBtn ~= nil and tpage.right.undoBtn ~= nil
    and tpage.right.importBtn ~= nil and tpage.right.exportBtn ~= nil
    and tpage.right.saveBtn ~= nil and tpage.right.loadBtn ~= nil)
check("S26 right panel's removed buttons are gone",
    tpage.right.liveBtn == nil and tpage.right.copyBtn == nil
    and tpage.right.moreBtn == nil and tpage.right.guideBtn == nil)
local function tilesFixed(name, panel)
    local n, all40, allIn = 0, true, true
    local regionR = panel.treeRegion:GetRect()
    for _, tile in pairs(panel.tiles) do
        n = n + 1
        if tile:GetWidth() ~= 40 or tile:GetHeight() ~= 40 then all40 = false end
        if not rectInside(tile:GetRect(), regionR) then allIn = false end
    end
    check(name .. ": every tile is the fixed 40px", all40, n)
    check(name .. ": every tile inside its region", allIn)
    eq(name .. ": tile size recorded fixed", panel.tileSize, 40)
    return n
end
eq("S26 warlock tiles are the whole tree", tilesFixed("S26 warlock", tpage.left), 52)

-- Connector lines: one per catalogue edge, centres inside the
-- region and the panel.
local totalEdges = 0
for _, id in ipairs(cat.nodeOrder) do totalEdges = totalEdges + #cat.nodes[id].edges end
eq("S26 warlock catalogue edge count", totalEdges, 8)
eq("S26 one connector line per catalogue edge",
    #tpage.left.edgeTextures, totalEdges)
local function edgesInside(name, panel)
    local regionR = panel.treeRegion:GetRect()
    local panelR = panel.frame:GetRect()
    local ok = #panel.edgeTextures > 0
    for _, tex in ipairs(panel.edgeTextures) do
        local r = tex:GetRect()
        local c = { left = (r.left + r.right) / 2, right = (r.left + r.right) / 2,
            top = (r.top + r.bottom) / 2, bottom = (r.top + r.bottom) / 2 }
        if not rectInside(c, regionR) or not rectInside(c, panelR) then ok = false end
    end
    check(name .. ": connector centres inside region and panel", ok)
end
edgesInside("S26 warlock", tpage.left)

-- Spent paths brighter: the live build spends along no
-- prerequisite edge, so its lines are all dim; a build holding
-- Siphon Life AND its child Wrack lights that path.
local function hasBright(panel)
    for _, tex in ipairs(panel.edgeTextures) do
        local c = tex.vertexColor or {}
        if c[1] == 0.85 and c[2] == 0.74 and c[3] == 0.38 then return true end
    end
    return false
end
check("S26 unspent paths stay dim", not hasBright(tpage.left))
tpage.right:SetBuild(buildWith({ ["Siphon Life"] = 1, Wrack = 1 }))
tpage.right:Refresh()
check("S26 spent path draws brighter", hasBright(tpage.right))
tpage.right:SetBuild(clone)
U.RefreshAll("talents")

-- The widest catalogue shape (HQ's gate expectation): the
-- Legacy capture's twelve columns at the fixed size.
F.InstallLegacyCaptureClient()
local capCat, capErr = A.FetchLegacyCatalog()
check("S26 capture legacy catalog returned", capCat ~= nil, capErr)
if capCat then
    local lpage = U.pages.legacy
    lpage.left.catalog = capCat
    lpage.left:SetBuild(Model.BuildFromCatalog(capCat, "Live Legacy"))
    local lsb = Model.Clone(lpage.left.build)
    lsb.source = "sandbox"
    lpage.right.catalog = capCat
    lpage.right:SetBuild(lsb)
    lpage.left:Refresh()
    lpage.right:Refresh()
    eq("S26 legacy tiles are all 27 nodes",
        tilesFixed("S26 legacy widest", lpage.left), 27)
    local capEdges = 0
    for _, id in ipairs(capCat.nodeOrder) do
        capEdges = capEdges + #capCat.nodes[id].edges
    end
    eq("S26 legacy connector lines match its edges",
        #lpage.left.edgeTextures, capEdges)
    edgesInside("S26 legacy widest", lpage.left)
end

-- The band's middle column colours ride the rows' own kinds —
-- and ONLY there (HQ's ruling): changed gold, gained green,
-- lost red, on a hand-built three-way arrangement.
tpage.left:SetBuild(buildWith(
    { ["Improved Corruption"] = 1, ["Siphon Life"] = 1 }))
tpage.right:SetBuild(buildWith(
    { ["Improved Corruption"] = 5, ["Demonic Embrace"] = 5 }))
U.RefreshBand("talents")
local seen = {}
for _, rf in ipairs(tpage.bandRows) do
    if rf.frame:IsShown() and rf.row then
        local c = rf.midText.textColor or {}
        seen[rf.row.deltaKind or "same"] = { c[1], c[2], c[3] }
    end
end
local function colourEq(got, want)
    return got and got[1] == want[1] and got[2] == want[2] and got[3] == want[3]
end
check("S26 changed figures are gold", colourEq(seen.change, { 1, 0.82, 0 }),
    seen.change and table.concat(seen.change, ","))
check("S26 gained figures are green", colourEq(seen.gain, { 0.49, 0.79, 0.54 }),
    seen.gain and table.concat(seen.gain, ","))
check("S26 lost figures are red", colourEq(seen.loss, { 0.88, 0.42, 0.33 }),
    seen.loss and table.concat(seen.loss, ","))
U.LoadLiveInto(tpage.left)
tpage.right:SetBuild(clone)
U.RefreshAll("talents")

-- (c) Expand (1.0.18 — a REFLOW, not the 1.0.17 overlay): the
-- window grows by BAND_EXPAND_GROWTH and the band takes the
-- growth; the tree zone is untouched — regions stay shown,
-- tiles keep their fixed size. The deep geometry relations
-- (rects identical, band bottom on the reserve line, the
-- round trip) are S27's rows; here the state pins.
-- The standing band height re-pins (1.0.25, FIX-1025 §1j):
-- the band yields the guide line's growth — its standing
-- height is BAND_H less the growth the bar took (see S34).
eq("S26 band starts at its normal height", tpage.bandBox.scroll:GetHeight(),
    U.BAND_H - (U.guideGrowth or 0))
local winHBefore = U.frame:GetHeight()
U.SetBandExpanded(tpage, true)
-- 1.0.20 bookkeeping, re-pinned 1.0.21, growth-adjusted
-- 1.0.25: these two pins assert the SCREEN RULE's output on
-- the harness's modelled 1080 screen — min(870 + 376,
-- 1080 - 40) = 1040, band 1040 less the fixed stack (704 at
-- 1.0.21's Treatment B shift, plus the §1j growth since
-- 1.0.25) — the rule evaluated at 1080, not new constants.
-- The relations themselves are S29's rows.
local ruleH26 = math.min(U.WIN_H + U.BAND_EXPAND_GROWTH,
    UIParent:GetHeight() - 40)
eq("S26 expanded band height", tpage.bandBox.scroll:GetHeight(),
    ruleH26 - ((U.WIN_H - U.BAND_H) + (U.guideGrowth or 0)))
eq("S26 window grows by the expand growth the screen grants",
    U.frame:GetHeight(), ruleH26)
check("S26 tree regions stay shown while expanded",
    tpage.left.treeRegion:IsShown() and tpage.right.treeRegion:IsShown())
local tileStill40 = true
for _, tile in pairs(tpage.left.tiles) do
    if tile:GetWidth() ~= 40 then tileStill40 = false end
end
check("S26 tiles keep their fixed size while expanded", tileStill40)
eq("S26 expand button reads Collapse", tpage.expandBtn:GetText(), "Collapse")
U.SetBandExpanded(tpage, false)
eq("S26 collapsed band height restored", tpage.bandBox.scroll:GetHeight(),
    U.BAND_H - (U.guideGrowth or 0))
eq("S26 window height restored on collapse", U.frame:GetHeight(), winHBefore)
check("S26 tree regions shown after collapse",
    tpage.left.treeRegion:IsShown() and tpage.right.treeRegion:IsShown())
eq("S26 expand button reads Expand", tpage.expandBtn:GetText(), "Expand")

-- (d) The guide row: one plain sentence, Follow/Unfollow by
-- state (1.0.25, FIX-1025 §1f — the words re-pin), Auto
-- separate, the level slider only while locked.
Guide.Unlock("talents")
Guide.Unlock("legacy")
U.RefreshAll("talents")
eq("S26 guide button reads Follow while unlocked", tpage.lockBtn:GetText(), "Follow")
contains("S26 unlocked follow sentence", tpage.guideText:GetText(), "No build picked to follow yet")
check("S26 level slider hidden while unlocked",
    not tpage.levelSlider:IsShown())
local isbID = F.warlockByName["Improved Shadow Bolt"]
check("S26 sandbox tile exists for the guide flow",
    tpage.right.tiles[isbID] ~= nil)
tpage.right:OnTileClick(tpage.right.catalog.nodes[isbID], "LeftButton")
U.ToggleGuideFromBar(tpage)
eq("S26 guide button reads Unfollow while locked", tpage.lockBtn:GetText(), "Unfollow")
contains("S26 locked guide sentence follows a build",
    tpage.guideText:GetText(), "Following:")
contains("S26 locked guide sentence names the next point",
    tpage.guideText:GetText(), "Next point: Improved Shadow Bolt")
check("S26 level slider shown while locked", tpage.levelSlider:IsShown())
tpage.autoBtn:FireScript("OnClick")
eq("S26 auto button reads Auto: On", tpage.autoBtn:GetText(), "Auto: On")
eq("S26 turning Auto on never unfollows", tpage.lockBtn:GetText(), "Unfollow")
tpage.autoBtn:FireScript("OnClick")
eq("S26 auto button reads Auto: Off", tpage.autoBtn:GetText(), "Auto: Off")
eq("S26 turning Auto off never unfollows", tpage.lockBtn:GetText(), "Unfollow")
Guide.Unlock("talents")
U.RefreshAll("talents")
eq("S26 guide button restored to Follow", tpage.lockBtn:GetText(), "Follow")
eq("S26 legacy page carries no level slider", U.pages.legacy.levelSlider, nil)

-- (e) RETIRED (1.0.25, FIX-1025 §1i): the More menu's rows.
-- The menu is removed whole — U.moreMenu no longer exists —
-- and its entries stand as the right panel's own buttons,
-- whose bindings and census S34 and the (b) block above
-- assert. The tooltip-hover rows below survive, re-pointed
-- at a surviving button (the left panel's Copy).
check("S26 more menu is gone whole", U.moreMenu == nil
    and U.ToggleMoreMenu == nil and U.HideMoreMenu == nil)
-- Panel buttons carry their own plain-words tooltips on the
-- same panel-parented frame (no button hides its clicks).
tpage.left.copyBtn:FireScript("OnEnter")
check("S26 panel button tooltip shows on hover",
    U.nodeTip ~= nil and U.nodeTip:IsShown())
tpage.left.copyBtn:FireScript("OnLeave")
check("S26 panel button tooltip hides on leave", not U.nodeTip:IsShown())

-- (f) The band's scroll resets when the page is shown.
tpage.bandBox.scroll:SetVerticalScroll(120)
U.ShowPage("legacy")
U.ShowPage("talents")
eq("S26 band scroll resets on show", tpage.bandBox.scroll:GetVerticalScroll(), 0)

-- (g) The footer: final form, and its rendered width asserted
-- against the panel it must fit (the brief's new row).
local footer = U.footerLabel
eq("S26 footer text is the final form", footer:GetText(),
    "An Ideal addon by Thaxtin — Ideal Talent Comparison Helper (/itch)")
eq("S26 footer width limit is the window minus its margins",
    footer:GetWidth(), U.WIN_W - 100)
check("S26 footer rendered width fits the panel",
    footer:GetStringWidth() <= footer:GetWidth(),
    "rendered " .. footer:GetStringWidth() .. " vs limit " .. footer:GetWidth())
end
S26()

-- ===========================================================================
-- S27 — 1.0.18: the layout fix round (FIX-1018-BRIEF.md; the
-- causes are FIX-1018-DIAGNOSIS.md). Every row asserts a
-- RELATION between frames — band against tree zone, heading
-- against column, figures against the panels' own midpoint,
-- tile spacing against the catalogue's own spacing, sentence
-- against search box, band inset against panel inset — never a
-- copied constant: the 1.0.17 suite asserted values and
-- certified the misses anyway, because every live fault lived
-- in a relation it never checked (diagnosis §H). The constant
-- re-pins (window 870, panel 474, band 166/336, the centred tab
-- row) are bookkeeping in S20/S23/S26; the proof lives here.
-- The connector rows assert endpoints and positions only — the
-- harness cannot model texture rotation (HQ's gate
-- expectation), so the diagonal slope is NOT claimed here; it
-- rides the live check list. (Wrapped in a function, like
-- S20–S26.)
-- ===========================================================================
local function S27()
local U = ITCH.UI
local A = ITCH.Adapter

local function rectEq(a, b)
    return a.left == b.left and a.top == b.top
        and a.right == b.right and a.bottom == b.bottom
end
local function centreX(r) return (r.left + r.right) / 2 end

-- Setup: the talents page, live left, identical sandbox right.
F.InstallWarlockClient()
F.InstallLegacyClient()
U.ShowPage("talents")
local tpage = U.pages.talents
U.LoadLiveInto(tpage.left)
local clone = Model.Clone(tpage.left.build)
clone.source = "sandbox"
tpage.right.catalog = tpage.left.catalog
tpage.right:SetBuild(clone)
U.RefreshAll("talents")

local frameR = U.frame:GetRect()
local leftPanelR = tpage.left.frame:GetRect()
local rightPanelR = tpage.right.frame:GetRect()
local scrollR = tpage.bandBox.scroll:GetRect()

-- (a)+(c) The zone stack, collapsed: the band hangs below both
-- tree zones, and its bottom edge lands exactly on the footer
-- reserve line (the window's bottom less 28).
for _, side in ipairs({ "left", "right" }) do
    local regionR = tpage[side].treeRegion:GetRect()
    check("S27 band top below the " .. side .. " tree zone (collapsed)",
        scrollR.top >= regionR.bottom,
        "band top " .. scrollR.top .. " vs region bottom " .. regionR.bottom)
end
eq("S27 band bottom on the footer reserve line (collapsed)",
    scrollR.bottom, frameR.bottom - 28)

-- (c) The collapsed band reads at least six of its own rows:
-- the band's height measured against the shortest shown row's
-- height — a relation between the band and its rows, not a
-- pinned 140.
local minRowH = nil
for _, rf in ipairs(tpage.bandRows) do
    if rf.frame:IsShown() then
        local h = rf.frame:GetHeight()
        if not minRowH or h < minRowH then minRowH = h end
    end
end
check("S27 band has rows to measure", minRowH ~= nil)
if minRowH then
    check("S27 collapsed band is at least six rows tall",
        tpage.bandBox.scroll:GetHeight() >= 6 * minRowH,
        "band " .. tpage.bandBox.scroll:GetHeight()
        .. " vs 6 x " .. minRowH)
end

-- (b) The heading heads its column, centred, and the figures
-- centre on the panels' own midpoint — in BOTH states (the
-- expanded state was the 1.0.17 stranding).
local rf1 = tpage.bandRows[1]
check("S27 band has a first row for the column checks",
    rf1 ~= nil and rf1.frame:IsShown())
local gapMidX = (leftPanelR.right + rightPanelR.left) / 2
local function headingRows(state, bandTop)
    local headR = tpage.bandMidTitle:GetRect()
    eq("S27 heading centre == column centre (" .. state .. ")",
        centreX(headR), gapMidX)
    check("S27 heading inside the heading row (" .. state .. ")",
        headR.bottom <= bandTop and headR.top >= leftPanelR.bottom,
        "heading " .. headR.top .. ".." .. headR.bottom
        .. " vs panels bottom " .. leftPanelR.bottom
        .. " and band top " .. bandTop)
end
headingRows("collapsed", scrollR.top)
if rf1 then
    local midCentre = scrollR.left + centreX(rf1.midText:GetRect())
    eq("S27 middle figures centre == panel gap midpoint",
        midCentre, gapMidX)
    eq("S27 heading centre == middle figures centre",
        centreX(tpage.bandMidTitle:GetRect()), midCentre)
    -- The scrollbar reserve is symmetric: each summary cell is
    -- narrower than its panel by the same amount — asserted as
    -- an equality between the two sides, not as a number.
    eq("S27 scrollbar reserve taken symmetrically",
        rf1.leftText:GetWidth() - (leftPanelR.right - leftPanelR.left),
        rf1.rightText:GetWidth() - (rightPanelR.right - rightPanelR.left))
end

-- (e) The band's inset equals the panel's own inset: the left
-- cell's first text sits as far inside the left panel's edge
-- as the panel's own title does, and the right side mirrors it.
if rf1 then
    local bandInsetL = (scrollR.left + rf1.leftText:GetRect().left)
        - leftPanelR.left
    local panelInsetL = tpage.left.titleLabel:GetRect().left - leftPanelR.left
    eq("S27 band left inset == panel title inset", bandInsetL, panelInsetL)
    local bandInsetR = rightPanelR.right
        - (scrollR.left + rf1.rightText:GetRect().right)
    eq("S27 band right inset == band left inset", bandInsetR, bandInsetL)
end

-- (c) The footer keeps its seat above the window's bottom
-- edge at the standing height (and, below, at the expanded
-- height): the footer's anchor is the window's bottom
-- itself. The minimap tick's distance rows RETIRE (1.0.25,
-- FIX-1025 §1b): the tick lives in the page's guide bar
-- now, parented to the bar, so what they protected — the
-- tick unmoved by the window's resizing — is re-expressed
-- below as the tick's rect identical standing, expanded
-- and collapsed (S34 carries the seat's own rows).
local tickR0 = tpage.minimapTick:GetRect()
local fp = (U.footerLabel.points[1]) or {}
check("S27 footer anchored to the window bottom",
    fp.point == "BOTTOM" and fp.rel == U.frame and fp.y == 8)

-- (a) Expand: the re-flow. Record the standing geometry, grow,
-- compare; collapse, compare again — round trip, no drift.
local regionL0 = tpage.left.treeRegion:GetRect()
local regionR0 = tpage.right.treeRegion:GetRect()
local winH0 = U.frame:GetHeight()
local bandH0 = tpage.bandBox.scroll:GetHeight()
local bandTop0 = scrollR.top
U.SetBandExpanded(tpage, true)
local frameRx = U.frame:GetRect()
local scrollRx = tpage.bandBox.scroll:GetRect()
-- 1.0.20 bookkeeping, as in S26 (re-pinned 1.0.21,
-- growth-adjusted 1.0.25): the height pins assert the
-- screen rule's output on the modelled 1080 screen; the
-- relations around them are unchanged.
local ruleH27 = math.min(U.WIN_H + U.BAND_EXPAND_GROWTH,
    UIParent:GetHeight() - 40)
eq("S27 expanded window height",
    U.frame:GetHeight(), ruleH27)
eq("S27 expanded band height",
    tpage.bandBox.scroll:GetHeight(),
    ruleH27 - ((U.WIN_H - U.BAND_H) + (U.guideGrowth or 0)))
check("S27 tree regions keep their rects while expanded",
    rectEq(tpage.left.treeRegion:GetRect(), regionL0)
    and rectEq(tpage.right.treeRegion:GetRect(), regionR0))
check("S27 tree regions stay shown while expanded",
    tpage.left.treeRegion:IsShown() and tpage.right.treeRegion:IsShown())
eq("S27 band top unchanged while expanded", scrollRx.top, bandTop0)
eq("S27 band bottom on the footer reserve line (expanded)",
    scrollRx.bottom, frameRx.bottom - 28)
for _, side in ipairs({ "left", "right" }) do
    local regionR = tpage[side].treeRegion:GetRect()
    check("S27 band top below the " .. side .. " tree zone (expanded)",
        scrollRx.top >= regionR.bottom)
end
headingRows("expanded", scrollRx.top)
check("S27 page tick rect identical while expanded",
    rectEq(tpage.minimapTick:GetRect(), tickR0))
U.SetBandExpanded(tpage, false)
eq("S27 collapse restores the window height", U.frame:GetHeight(), winH0)
eq("S27 collapse restores the band height",
    tpage.bandBox.scroll:GetHeight(), bandH0)
check("S27 collapse restores the tree rects",
    rectEq(tpage.left.treeRegion:GetRect(), regionL0)
    and rectEq(tpage.right.treeRegion:GetRect(), regionR0))
eq("S27 collapse restores the band bottom to the reserve line",
    tpage.bandBox.scroll:GetRect().bottom, U.frame:GetRect().bottom - 28)
check("S27 page tick rect survives the round trip",
    rectEq(tpage.minimapTick:GetRect(), tickR0))

-- (d) Trees in the game's own shape, on the uneven fixture:
-- gap ratios against the catalogue's own gaps, per-tree
-- offsets surviving, tiles inside their region on the widest
-- real-spaced trees, connector endpoints at the tile centres.
F.InstallLegacyClient()
F.InstallUnevenClient()
local ucat, uErr = A.FetchClassCatalog()
check("S27 uneven catalog returned", ucat ~= nil, uErr)
if ucat then
    tpage.left.catalog = ucat
    tpage.left:SetBuild(Model.BuildFromCatalog(ucat, "Live"))
    local usb = Model.Clone(tpage.left.build)
    usb.source = "sandbox"
    tpage.right.catalog = ucat
    tpage.right:SetBuild(usb)
    tpage.left:Refresh()
    tpage.right:Refresh()
    local panel = tpage.left
    local regionR = panel.treeRegion:GetRect()
    local function tileCentre(name)
        local t = panel.tiles[F.unevenByName[name]]
        if not t then return nil end
        local cx, cy = t:GetCenter()
        return { x = cx, y = cy }
    end
    local a1, a2, a3 = tileCentre("Uneven A1"), tileCentre("Uneven A2"),
        tileCentre("Uneven A3")
    local a4, a5 = tileCentre("Uneven A4"), tileCentre("Uneven A5")
    local b1 = tileCentre("Uneven B1")
    check("S27 uneven tiles rendered",
        a1 ~= nil and a2 ~= nil and a3 ~= nil
        and a4 ~= nil and a5 ~= nil and b1 ~= nil)
    if a1 and a2 and a3 then
        local ratio = (a2.x - a1.x) / (a3.x - a2.x)
        check("S27 tile X gaps keep the catalogue's ratio (3:7)",
            math.abs(ratio - 3 / 7) < 0.02, "ratio " .. ratio)
    end
    if a2 and a4 and a5 then
        local ratio = (a4.y - a2.y) / (a5.y - a4.y)
        check("S27 tile Y gaps keep the catalogue's ratio (2:7)",
            math.abs(ratio - 2 / 7) < 0.02, "ratio " .. ratio)
    end
    if a1 and b1 then
        check("S27 lower-starting tree renders its first tile lower",
            b1.y > a1.y, "beta " .. b1.y .. " vs alpha " .. a1.y)
    end
    local allIn = true
    for _, tile in pairs(panel.tiles) do
        local r = tile:GetRect()
        if not (r.left >= regionR.left and r.right <= regionR.right
            and r.top >= regionR.top and r.bottom <= regionR.bottom) then
            allIn = false
        end
    end
    check("S27 uneven tiles inside their region", allIn)

    -- The widest real-spaced catalogue shape (HQ's gate
    -- expectation 1): the Legacy capture's twelve columns under
    -- the game's real posX/posY spacing — every tile inside its
    -- region at the fixed 40px.
    F.InstallLegacyCaptureClient()
    local capCat, capErr = A.FetchLegacyCatalog()
    check("S27 capture legacy catalog returned", capCat ~= nil, capErr)
    if capCat then
        local lpage = U.pages.legacy
        lpage.left.catalog = capCat
        lpage.left:SetBuild(Model.BuildFromCatalog(capCat, "Live Legacy"))
        local lsb = Model.Clone(lpage.left.build)
        lsb.source = "sandbox"
        lpage.right.catalog = capCat
        lpage.right:SetBuild(lsb)
        lpage.left:Refresh()
        lpage.right:Refresh()
        local lregion = lpage.left.treeRegion:GetRect()
        local capIn, capN = true, 0
        for _, tile in pairs(lpage.left.tiles) do
            capN = capN + 1
            local r = tile:GetRect()
            if not (r.left >= lregion.left and r.right <= lregion.right
                and r.top >= lregion.top and r.bottom <= lregion.bottom) then
                capIn = false
            end
            if tile:GetWidth() ~= 40 then capIn = false end
        end
        eq("S27 capture legacy tiles are all 27 nodes", capN, 27)
        check("S27 widest real-spaced tiles inside their region", capIn)
    end

    -- Connectors on the uneven tree: one per catalogue edge,
    -- endpoints at the two tiles' centres, spent bright at full
    -- alpha, unspent dimmer, 3px on the BORDER layer.
    local edgeCount = 0
    for _, id in ipairs(ucat.nodeOrder) do
        edgeCount = edgeCount + #ucat.nodes[id].edges
    end
    eq("S27 connector count == catalogue edges",
        #panel.edgeTextures, edgeCount)
    local function colourIs(tex, want)
        local c = tex.vertexColor or {}
        return c[1] == want[1] and c[2] == want[2]
            and c[3] == want[3] and c[4] == want[4]
    end
    local endpointsOK, spentOK, unspentOK, matched = true, false, false, 0
    for _, id in ipairs(ucat.nodeOrder) do
        local node = ucat.nodes[id]
        for _, edge in ipairs(node.edges) do
            local ta, tb = panel.tiles[id], panel.tiles[edge.target]
            if not ta or not tb then
                endpointsOK = false
            else
                local ax, ay = ta:GetCenter()
                local bx, by = tb:GetCenter()
                local mx = (ax + bx) / 2 - regionR.left
                local my = -(((ay + by) / 2) - regionR.top)
                local found = nil
                for _, tex in ipairs(panel.edgeTextures) do
                    local p = tex.points[#tex.points]
                    if p and math.abs(p.x - mx) <= 1
                        and math.abs(p.y - my) <= 1 then
                        found = tex break
                    end
                end
                if not found or found:GetHeight() ~= 3 then
                    endpointsOK = false
                else
                    matched = matched + 1
                    if id == F.unevenByName["Uneven A2"] then
                        if colourIs(found, { 0.85, 0.74, 0.38, 1.0 }) then
                            spentOK = true
                        end
                    elseif colourIs(found, { 0.58, 0.55, 0.46, 0.85 }) then
                        unspentOK = true
                    end
                end
            end
        end
    end
    check("S27 connector endpoints at the tile centres",
        endpointsOK and matched == edgeCount,
        "matched " .. matched .. " of " .. edgeCount)
    check("S27 spent connector bright at full alpha", spentOK)
    check("S27 unspent connectors dimmer", unspentOK)
    check("S27 connectors ride the BORDER layer",
        panel.edgeTextures[1] ~= nil
        and panel.edgeTextures[1].layer == "BORDER")
end

-- (f) The guide sentence never runs under the search box: the
-- Legacy page composes the longest sentence the guide has, and
-- its frame's right edge stops at or left of the search box's
-- left edge — asserted from the two frames' rects, with the
-- sentence's words unchanged.
F.InstallWarlockClient()
F.InstallLegacyClient()
Guide.Unlock("legacy")
U.ShowPage("legacy")
local lpage = U.pages.legacy
U.ToggleGuideFromBar(lpage)
contains("S27 legacy guide sentence is the long one",
    lpage.guideText:GetText(), "Following:")
contains("S27 legacy guide sentence carries the points line",
    lpage.guideText:GetText(), "Legacy points:")
local sentR = lpage.guideText:GetRect()
local searchR = lpage.searchBox:GetRect()
check("S27 guide sentence right edge clears the search box",
    sentR.right <= searchR.left,
    "sentence right " .. sentR.right .. " vs search left " .. searchR.left)
Guide.Unlock("legacy")
end
S27()

-- ===========================================================================
-- S28 — 1.0.19: the connector throw and its downstream
-- (FIX-1019-DESKCHECK.md; Thaxtin's live pass on 1.0.18,
-- BugGrabber arrival 2026-12-20-0825). 1.0.18 created the
-- connector textures on "LOW" — a frame-strata name in a
-- draw-layer slot. The client validates the layer against the
-- closed draw-layer set and threw on every refresh, aborting
-- RenderTree mid-loop: the band and guide refreshes behind it
-- never ran, the right panel never loaded, and Copy into that
-- catalogue-less panel then threw in Model.Split. The harness
-- stub accepted any layer string, so the bench certified a
-- finished render the live client refused to build; the stub
-- now validates like the client, and these rows pin the
-- completed render, the reached refreshes, the legal layers,
-- and the guarded split. (An immediately-invoked function
-- rather than a named local: the main chunk is at its
-- 200-local limit. The leading semicolon keeps the parser
-- from reading the IIFE as a call on S27()'s result.)
-- ===========================================================================
;(function()
local U = ITCH.UI

-- (a) A full Refresh with edges completes end to end: every
-- catalogue edge gets its connector texture, and the two
-- refreshes Panel:Refresh calls AFTER RenderTree — the band
-- and the guide bar — are REACHED, proven by their observable
-- effects (their texts repainted from blank), not by the
-- absence of an error alone.
F.InstallWarlockClient()
F.InstallLegacyClient()
U.ShowPage("talents")
local tpage = U.pages.talents
U.LoadLiveInto(tpage.left)
local clone = Model.Clone(tpage.left.build)
clone.source = "sandbox"
tpage.right.catalog = tpage.left.catalog
tpage.right:SetBuild(clone)
local cat = tpage.left.catalog
local edgeTotal = 0
for _, id in ipairs(cat.nodeOrder) do
    edgeTotal = edgeTotal + #cat.nodes[id].edges
end
tpage.bandLeftTitle:SetText("")
tpage.guideText:SetText("")
if tpage.bandRows[1] then tpage.bandRows[1].leftText:SetText("") end
local okA, errA = pcall(function() tpage.left:Refresh() end)
check("S28 refresh with edges completes without throwing", okA, errA)
eq("S28 every catalogue edge got a connector texture",
    #tpage.left.edgeTextures, edgeTotal)
contains("S28 band refresh reached (band title repainted)",
    tpage.bandLeftTitle:GetText(), "— Summary")
check("S28 band refresh reached (first band row repainted)",
    tpage.bandRows[1] ~= nil
    and (tpage.bandRows[1].leftText:GetText() or "") ~= "")
check("S28 guide refresh reached (guide sentence repainted)",
    (tpage.guideText:GetText() or "") ~= "")

-- (c) Every connector texture rides a layer from the client's
-- closed draw-layer set — and BORDER specifically: one layer
-- above the 1.0.17 BACKGROUND, still under the tiles.
local DRAW_LAYERS = {
    BACKGROUND = true, BORDER = true, ARTWORK = true,
    OVERLAY = true, HIGHLIGHT = true,
}
local allLegal = #tpage.left.edgeTextures > 0
for _, tex in ipairs(tpage.left.edgeTextures) do
    if not DRAW_LAYERS[tex.layer] then allLegal = false end
end
check("S28 every connector layer is a legal draw layer", allLegal)
check("S28 connectors ride BORDER",
    tpage.left.edgeTextures[1] ~= nil
    and tpage.left.edgeTextures[1].layer == "BORDER")

-- (b) Copy into a panel holding a build but no catalogue —
-- the post-abort state Error 1 left behind — does not throw:
-- Refresh renders the split empty (RenderTree already guards
-- the same precondition) instead of walking Model.Split into
-- a nil catalogue.
tpage.right.catalog = nil
local okB, errB = pcall(function()
    tpage.left.copyBtn:FireScript("OnClick")
end)
check("S28 copy into a catalogue-less panel does not throw", okB, errB)
check("S28 the copied build landed in the catalogue-less panel",
    tpage.right.build ~= nil
    and Model.PointsPlaced(tpage.right.build)
        == Model.PointsPlaced(tpage.left.build))
check("S28 the catalogue-less panel shows no fake split",
    (tpage.right.subLabel:GetText() or ""):find("Affliction", 1, true) == nil,
    tpage.right.subLabel:GetText())
-- Restore the shared catalogue and leave the page whole.
tpage.right.catalog = tpage.left.catalog
tpage.right:Refresh()
end)()

-- ===========================================================================
-- S29 — 1.0.20: the screen rule and the middle column's budget
-- (FIX-1020-BRIEF.md; Thaxtin's live pass on 1.0.19 — the
-- expanded window ran 271px off the bottom of his 1080 screen,
-- and the GAIN / LOSS figures wrapped over the row below). Two
-- relations no code and no row had ever stated: window against
-- screen, figure against column. These rows assert the
-- relations, read live — heights off UIParent and the frame,
-- figures off the real Warlock catalogue through the addon's
-- own BandRows, widths off the band's own middle cell. The
-- S26/S27 height pins were re-pinned to the rule's output at
-- 1080 as bookkeeping; nothing here is proven by a pin.
-- (An immediately-invoked function, like S28: the main chunk
-- is at its 200-local limit.)
-- ===========================================================================
;(function()
local U = ITCH.UI
local A = ITCH.Adapter

F.InstallWarlockClient()
F.InstallLegacyClient()
U.ShowPage("talents")
local tpage = U.pages.talents
U.LoadLiveInto(tpage.left)
local clone = Model.Clone(tpage.left.build)
clone.source = "sandbox"
tpage.right.catalog = tpage.left.catalog
tpage.right:SetBuild(clone)
U.RefreshAll("talents")

-- The fixed stack: 704 (730 through 1.0.20), plus the guide
-- line's growth since 1.0.25 (FIX-1025 §1j — the stack the
-- band is measured against carries the growth, so the band
-- stands that much shorter; the relations below are the
-- stack's own, unchanged in shape).
local stack = U.WIN_H - U.BAND_H + (U.guideGrowth or 0)

-- (a) The screen rule on the modelled 1080 screen: in both
-- states the window's height stays inside the screen less the
-- margin, and the band is exactly what the window leaves
-- after the fixed stack — the band took what the rule gave.
U.SetBandExpanded(tpage, false)
local winStand = U.frame:GetHeight()
local bandStand = tpage.bandBox.scroll:GetHeight()
check("S29 standing height inside the screen rule",
    winStand <= UIParent:GetHeight() - 40,
    "window " .. winStand .. " vs screen " .. UIParent:GetHeight())
eq("S29 standing band is the window less the fixed stack",
    bandStand, winStand - stack)
U.SetBandExpanded(tpage, true)
local winExp = U.frame:GetHeight()
local bandExp = tpage.bandBox.scroll:GetHeight()
check("S29 expanded height never exceeds the screen",
    winExp <= UIParent:GetHeight() - 40,
    "window " .. winExp .. " vs screen " .. UIParent:GetHeight())
eq("S29 expanded band is the window less the fixed stack",
    bandExp, winExp - stack)
U.SetBandExpanded(tpage, false)
eq("S29 collapse restores the standing window height",
    U.frame:GetHeight(), winStand)
eq("S29 collapse restores the standing band height",
    tpage.bandBox.scroll:GetHeight(), bandStand)

-- (a2) A second modelled screen, 800 tall — shorter than the
-- standing window asks for, so the rule caps BOTH states (the
-- "any state" half of the rule). Measure first, restore the
-- modelled screen, then assert on the captured values.
local screen = UIParent  -- the harness models the screen as fields
local savedH = screen.h
screen.h = 800
U.SetBandExpanded(tpage, false)
local sWin, sBand = U.frame:GetHeight(), tpage.bandBox.scroll:GetHeight()
U.SetBandExpanded(tpage, true)
local eWin, eBand = U.frame:GetHeight(), tpage.bandBox.scroll:GetHeight()
U.SetBandExpanded(tpage, false)
local cWin, cBand = U.frame:GetHeight(), tpage.bandBox.scroll:GetHeight()
screen.h = savedH
U.SetBandExpanded(tpage, false)
check("S29 standing height caps on an 800 screen", sWin <= 800 - 40,
    "standing " .. sWin)
check("S29 expanded height caps on an 800 screen", eWin <= 800 - 40,
    "expanded " .. eWin)
eq("S29 band is the window less the stack on an 800 screen",
    sBand, sWin - stack)
eq("S29 expanded band is the window less the stack on an 800 screen",
    eBand, eWin - stack)
check("S29 band keeps its floor on an 800 screen",
    sBand >= 28 and eBand >= 28,
    "bands " .. sBand .. " / " .. eBand)
eq("S29 round trip exact on an 800 screen (window)", cWin, sWin)
eq("S29 round trip exact on an 800 screen (band)", cBand, sBand)
eq("S29 heights restored on the modelled screen",
    U.frame:GetHeight(), winStand)

-- (b) Wrap state: the middle cell is one line by construction,
-- the side cells keep wrapping (the harness stub records the
-- argument since this build — a no-op stub would certify a
-- wrap state that was never set).
U.RefreshBand("talents")
local rf = tpage.bandRows[1]
check("S29 band has a first row for the wrap checks",
    rf ~= nil and rf.frame:IsShown())
if rf then
    eq("S29 middle cell wrap is off", rf.midText.wordWrap, false)
    eq("S29 left cell wrap stays on", rf.leftText.wordWrap, true)
    eq("S29 right cell wrap stays on", rf.rightText.wordWrap, true)
end

-- (b2) The relations that survive the widening: the heading
-- takes the column's own width, and its centre still sits on
-- the midpoint of the gap between the panels — read off the
-- rendered rects, as S27 reads them.
eq("S29 heading width equals the column width",
    tpage.bandMidTitle:GetWidth(), U.BAND_COLS.mid.w)
local leftR = tpage.left.frame:GetRect()
local rightR = tpage.right.frame:GetRect()
local headR = tpage.bandMidTitle:GetRect()
eq("S29 heading centre == panel gap midpoint at the new width",
    (headR.left + headR.right) / 2, (leftR.right + rightR.left) / 2)

-- (c) The catalogue sweep: every delta the addon's own
-- BandRows produces for the real Warlock catalogue — every
-- talent, every rank, gained and lost, and every changed pair
-- of ranks — fits the budget in bytes and the column in
-- rendered width, measured on the band's own middle cell. One
-- row per direction, naming the worst offender on failure.
local cat = tpage.left.catalog
check("S29 sweep catalogue returned", cat ~= nil)
local B = math.floor(U.BAND_COLS.mid.w / 7)
eq("S29 producer budget rides the column", Summary.DeltaBudget, B)
local function buildWith(id, rank)
    local b = Model.NewBuild("B", "sandbox")
    b.nodes[id] = { entry = cat.nodes[id].entries[1].entryID, rank = rank }
    return b
end
local worst = {}
local bucket = { gain = "gained", loss = "lost", change = "changed" }
local function scan(rows)
    for _, r in ipairs(rows) do
        if r.delta and bucket[r.deltaKind or ""] then
            local dir = bucket[r.deltaKind]
            local w = worst[dir]
            if not w or #r.delta > w.bytes then
                worst[dir] = { bytes = #r.delta, delta = r.delta,
                    name = (r.right and r.right.name)
                        or (r.left and r.left.name) }
            end
        end
    end
end
if cat and rf then
    local empty = Summary.BuildLines(cat, Model.NewBuild("A", "sandbox"))
    for _, id in ipairs(cat.nodeOrder) do
        local node = cat.nodes[id]
        local byRank = {}
        for r = 1, node.maxRanks do
            byRank[r] = Summary.BuildLines(cat, buildWith(id, r))
            scan(Summary.BandRows(empty, byRank[r]))
            scan(Summary.BandRows(byRank[r], empty))
        end
        for r1 = 1, node.maxRanks do
            for r2 = 1, node.maxRanks do
                if r1 ~= r2 then
                    scan(Summary.BandRows(byRank[r1], byRank[r2]))
                end
            end
        end
    end
    for _, dir in ipairs({ "gained", "lost", "changed" }) do
        local w = worst[dir]
        check("S29 sweep produced " .. dir .. " figures", w ~= nil)
        if w then
            rf.midText:SetText(w.delta)
            local px = rf.midText:GetStringWidth()
            check("S29 sweep " .. dir
                .. " figures fit the budget and the column",
                w.bytes <= B and px <= U.BAND_COLS.mid.w,
                "worst: " .. tostring(w.name) .. " "
                .. string.format("%q", w.delta) .. " — " .. w.bytes
                .. " bytes (budget " .. B .. "), " .. px .. "px of "
                .. U.BAND_COLS.mid.w)
        end
    end
    U.RefreshBand("talents")
end

-- (d) The cap bites only past the budget: the wide figures
-- that FIT at the new width — a 28-byte four-entry list, a
-- 26-byte list — appear in the band whole and uncapped,
-- found by scanning the real catalogue's gained rows.
local function gainedDelta(name, want)
    local id = F.warlockByName[name]
    local empty = Summary.BuildLines(cat, Model.NewBuild("A", "sandbox"))
    for r = 1, cat.nodes[id].maxRanks do
        local rows = Summary.BandRows(empty,
            Summary.BuildLines(cat, buildWith(id, r)))
        for _, row in ipairs(rows) do
            if row.kind == "gained" and row.delta == want then
                return true
            end
        end
    end
    return false
end
check("S29 a 28-byte figure passes whole and uncapped",
    gainedDelta("Incinerate", "+25%, +205, +30 yd, +2.5 sec"))
check("S29 a 26-byte figure passes whole and uncapped",
    gainedDelta("Curse of Exhaustion", "+30%, +12 sec, +8%, +30 yd"))

-- (d2) Past the budget, the figure states its omission: a
-- synthetic six-entry line closes with ", +3 more" — three
-- entries shown whole, three counted, none cut in half — and
-- a numberless line past the budget closes on a whole word.
local synNum = { key = "syn:1:1", name = "Synthetic", kind = "effect",
    text = "Burns for 6 sec and 45 and 1 sec and 100% and 200 and 30 yd" }
local synRows = Summary.BandRows({}, { synNum })
eq("S29 over-budget figure closes with its omission count",
    synRows[1] and synRows[1].delta, "+6 sec, +45, +1 sec, +3 more")
if synRows[1] then
    local d = synRows[1].delta
    local segments = 0
    for _ in d:gmatch("[^,]+") do segments = segments + 1 end
    local nMore = tonumber(d:match("%+(%d+) more"))
    eq("S29 shown entries plus the count make the full list",
        (segments - 1) + (nMore or -1),
        #Summary.ExtractNumbers(synNum.text))
    check("S29 over-budget figure fits the budget", #d <= B, d)
end
local synWords = { key = "syn:2:1", name = "Synthetic", kind = "effect",
    text = "Your Demonic Sacrifice effect lingers beyond the grave tonight" }
local synWordRows = Summary.BandRows({}, { synWords })
eq("S29 numberless over-budget figure closes on a whole word",
    synWordRows[1] and synWordRows[1].delta, "Your Demonic Sacrifice…")
if synWordRows[1] then
    check("S29 numberless figure fits the budget",
        #synWordRows[1].delta <= B, synWordRows[1].delta)
end
end)()

-- ===========================================================================
-- S30 — 1.0.21: the sentence through the client's route, the
-- search spotlight, Treatment B, dark grounds
-- (FIX-1021-BRIEF.md; sources FIX-1021-DESKCHECK.md and
-- SEARCH-PRESENTATION-STUDY.md). Four items, one build. The
-- sentence rows assert the width through the client's own
-- route, rendered extents on the longest real sentences, and
-- — the round's heart — a POISON ROW: the page rebuilt with
-- the search box presenting NO .points field, the client's
-- presentation, which the 1.0.18 fix's code fails by name.
-- The search rows assert the TOTAL tile presentation in both
-- directions. Treatment B asserts RELATIONS from built rects
-- and BINDING BY EFFECT. The grounds assert the §2 sheet's
-- values, its inset relation, and the panels' flat dark
-- ground under the house gold edge. (Wrapped in a function,
-- like S28/S29.)
-- ===========================================================================
;(function()
local U = ITCH.UI
local A = ITCH.Adapter
local M = ITCH.Model
local G = ITCH.Guide

local function rectsOverlap(a, b)
    return a.left < b.right and b.left < a.right
        and a.top < b.bottom and b.top < a.bottom
end
local function setQuery(page, text)
    page.searchBox:SetText(text)
    page.searchBox:FireScript("OnTextChanged")
end

F.InstallWarlockClient()
F.InstallLegacyClient()
U.ShowPage("talents")
local tpage = U.pages.talents
local lpage = U.pages.legacy

-- ---------- (d) the sheet, the grounds, the edges ----------
check("S30 sheet exists on the main frame", U.sheet ~= nil)
if U.sheet then
    eq("S30 sheet rides BACKGROUND", U.sheet.layer, "BACKGROUND")
    local sc = U.sheet.colorTexture or {}
    check("S30 sheet colour is the SOP value",
        sc[1] == 0.04 and sc[2] == 0.04 and sc[3] == 0.05 and sc[4] == 0.97,
        string.format("got %s", table.concat(sc, ",")))
    local fr = U.frame:GetRect()
    local sr = U.sheet:GetRect()
    check("S30 sheet rect is the frame inset 18 on every side",
        sr.left == fr.left + 18 and sr.top == fr.top + 18
        and sr.right == fr.right - 18 and sr.bottom == fr.bottom - 18,
        string.format("frame %d,%d %d,%d sheet %d,%d %d,%d",
            fr.left, fr.top, fr.right, fr.bottom,
            sr.left, sr.top, sr.right, sr.bottom))
end
local function groundRows(name, panel)
    local bi = panel.frame.backdropInfo or {}
    eq(name .. ": panel bg is flat WHITE8X8", bi.bgFile,
        "Interface\\Buttons\\WHITE8X8")
    eq(name .. ": panel edge is WHITE8X8", bi.edgeFile,
        "Interface\\Buttons\\WHITE8X8")
    eq(name .. ": panel edge size is the kit hairline", bi.edgeSize, 1)
    local bc = panel.frame.backdropColor or {}
    check(name .. ": panel ground is the dark colour at full alpha",
        bc[1] == 0.04 and bc[2] == 0.04 and bc[3] == 0.05 and bc[4] == 1,
        string.format("got %s", table.concat(bc, ",")))
    local bb = panel.frame.backdropBorderColor or {}
    check(name .. ": panel edge is HOUSE_EDGE gold",
        bb[1] == 0.85 and bb[2] == 0.65 and bb[3] == 0.25 and bb[4] == 1,
        string.format("got %s", table.concat(bb, ",")))
    check(name .. ": tree region stays backdropless",
        panel.treeRegion.backdropInfo == nil)
end
groundRows("S30 talents left", tpage.left)
groundRows("S30 talents right", tpage.right)
groundRows("S30 legacy left", lpage.left)
groundRows("S30 legacy right", lpage.right)

-- ---------- (c) Treatment B: geometry and binding ----------
local pageR = tpage.frame:GetRect()
local lpR = tpage.left.frame:GetRect()
local rpR = tpage.right.frame:GetRect()
local lcR = tpage.leftColumn:GetRect()
local rcR = tpage.rightColumn:GetRect()
check("S30 left column clears its panel by a hair",
    lcR.left - lpR.right > 0 and lcR.left - lpR.right <= 8,
    string.format("gap %d", lcR.left - lpR.right))
check("S30 right column clears its panel by a hair",
    rpR.left - rcR.right > 0 and rpR.left - rcR.right <= 8,
    string.format("gap %d", rpR.left - rcR.right))
check("S30 columns are disjoint from both panels and each other",
    not rectsOverlap(lcR, lpR) and not rectsOverlap(lcR, rpR)
    and not rectsOverlap(rcR, lpR) and not rectsOverlap(rcR, rpR)
    and not rectsOverlap(lcR, rcR))
eq("S30 left column top level with the panel tops", lcR.top, lpR.top)
eq("S30 right column top level with the panel tops", rcR.top, rpR.top)
-- The columns' tenants re-pin to the §1i stacks (1.0.25):
-- the left column carries Copy/Export/Save, the right
-- Clear/Undo/Import/Export/Save/Load — parenting and the
-- uniform width asserted per side over the side's own set.
local btnFields30 = {
    left = { "copyBtn", "exportBtn", "saveBtn" },
    right = { "clearBtn", "undoBtn", "importBtn", "exportBtn",
        "saveBtn", "loadBtn" },
}
for _, side in ipairs({ "left", "right" }) do
    local p, col = tpage[side], tpage[side .. "Column"]
    local parented, uniform = true, true
    for _, f in ipairs(btnFields30[side]) do
        if p[f]:GetParent() ~= col then parented = false end
        if p[f]:GetWidth() ~= 54 then uniform = false end
    end
    check("S30 " .. side .. " buttons are parented to their column",
        parented)
    check("S30 " .. side .. " buttons are uniform column width",
        uniform)
end
eq("S30 left copy label states its direction",
    tpage.left.copyBtn:GetText(), "Copy >")
-- The right copy label row RETIRES (1.0.25, §1i): the right
-- panel has no Copy button — the S26 census asserts its
-- field is nil.
-- The More-menu anchor rows RETIRE with the menu (1.0.25,
-- §1i): there is no menu and no More button to anchor to.
-- Captions derive from what the panels hold, at render time.
U.LoadLiveInto(tpage.left)
local capSbx = M.Clone(tpage.left.build)
capSbx.source = "sandbox"
tpage.right.catalog = tpage.left.catalog
tpage.right:SetBuild(capSbx)
U.RefreshAll("talents")
eq("S30 left column caption names its panel",
    tpage.colLeftCaption:GetText(), "< Live")
eq("S30 right column caption names its panel",
    tpage.colRightCaption:GetText(), "Sandbox >")
local cc = tpage.colLeftCaption.textColor or {}
check("S30 column captions are landmark gold",
    cc[1] == 1 and cc[2] == 0.82 and cc[3] == 0,
    string.format("got %s", table.concat(cc, ",")))
-- Panel tops keep their seats (title 10,-8; source 10,-26).
local tR = tpage.left.titleLabel:GetRect()
eq("S30 panel title keeps its inset", tR.left - lpR.left, 10)
eq("S30 panel title keeps its drop", tR.top - lpR.top, 8)
local sR = tpage.left.subLabel:GetRect()
eq("S30 panel source keeps its inset", sR.left - lpR.left, 10)
eq("S30 panel source keeps its drop", sR.top - lpR.top, 26)
-- The shift, as equalities: the old values are 1.0.20's
-- record; the new values are read from the built rects.
-- 1.0.21 dealt the freed 26 four ways; 1.0.25 (§1j) takes
-- the guide line's growth back out of the band's two
-- shares — its top rides down by the growth and its height
-- falls by the growth, its bottom unmoved — while the
-- tree's and the panel's shares stand at 26.
local regionR = tpage.left.treeRegion:GetRect()
local bandR = tpage.bandBox.scroll:GetRect()
local treeRose = 70 - (regionR.top - lpR.top)
local bandRose = 602 - (bandR.top - pageR.top)
local panelShrank = 500 - (lpR.bottom - lpR.top)
local bandGrew = (bandR.bottom - bandR.top) - 140
check("S30 the shift is one number dealt four ways",
    treeRose == 26 and panelShrank == 26
    and bandRose == 26 - (U.guideGrowth or 0)
    and bandGrew == bandRose,
    string.format("tree %d band %d panel %d grew %d",
        treeRose, bandRose, panelShrank, bandGrew))
eq("S30 band bottom still lands on the footer reserve",
    bandR.bottom - pageR.top, (U.WIN_H - 100) - 28)
check("S30 tree top took the old button row's room",
    (regionR.top - lpR.top) < 62,
    string.format("tree top at %d", regionR.top - lpR.top))

-- Binding by effect: each column's buttons work their own
-- panel (1.0.25, FIX-1025 §1i — the binding rows re-pin to
-- the surviving buttons: the left's Clear/Undo rows and
-- both Live rows retire with their buttons, and the
-- right-to-left Copy row retires with the right's Copy.
-- The left-to-right Copy proof is the surviving direction,
-- and §1g's conversion rides it: the copy of the live
-- build lands in the right panel as a sandbox).
tpage.right.clearBtn:FireScript("OnClick")
eq("S30 right column Clear empties the right panel",
    M.PointsPlaced(tpage.right.build), 0)
eq("S30 right column Clear leaves the left panel standing",
    M.PointsPlaced(tpage.left.build), 26)
tpage.right.undoBtn:FireScript("OnClick")
eq("S30 right column Undo restores its panel",
    M.PointsPlaced(tpage.right.build), 26)
tpage.right.clearBtn:FireScript("OnClick")
eq("S30 right panel emptied for the copy proof",
    M.PointsPlaced(tpage.right.build), 0)
tpage.left.copyBtn:FireScript("OnClick")
eq("S30 left column Copy lands its build in the right panel",
    M.PointsPlaced(tpage.right.build), 26)
eq("S30 left column Copy lands as a sandbox copy",
    tpage.right.build.source, "sandbox")
local restoreSbx = M.Clone(tpage.left.build)
restoreSbx.source = "sandbox"
tpage.right:SetBuild(restoreSbx)
U.RefreshAll("talents")

-- ---------- (b) the search spotlight ----------
local function sweep(name, panel, q)
    local cat = panel.catalog
    local allOK, why = true, ""
    for _, id in ipairs(cat.nodeOrder) do
        local node = cat.nodes[id]
        local tile = panel.tiles[id]
        local pick = panel.build.nodes[id]
        local entry = pick and node.entryByID[pick.entry] or node.entries[1]
        local want = q ~= "" and entry ~= nil and entry.name ~= nil
            and entry.name:lower():find(q, 1, true) ~= nil
        if want then
            if tile.alpha ~= 1 or not tile.searchBadge:IsShown() then
                allOK, why = false, "match " .. (entry.name or "?")
            end
        else
            local wantAlpha = (q ~= "") and 0.35 or 1
            if tile.alpha ~= wantAlpha or tile.searchBadge:IsShown() then
                allOK, why = false, "non-match " .. (entry and entry.name or "?")
            end
        end
    end
    check(name, allOK, why)
end
setQuery(tpage, "shadow")
sweep("S30 search sweep: matches lit and badged, the rest dimmed (talents left)",
    tpage.left, "shadow")
sweep("S30 search sweep: matches lit and badged, the rest dimmed (talents right)",
    tpage.right, "shadow")
local isbID = F.warlockByName["Improved Shadow Bolt"]
local isbTile = tpage.left.tiles[isbID]
check("S30 a matching tile exists for the badge rows", isbTile ~= nil)
if isbTile then
    eq("S30 badge atlas is the game's search-match atlas",
        isbTile.searchBadge.atlasName, "talents-search-match")
    local bp = isbTile.searchBadge.points[1] or {}
    check("S30 badge rides the tile's top-right corner",
        bp.point == "CENTER" and bp.rel == isbTile and bp.relPoint == "TOPRIGHT")
    eq("S30 badge size", isbTile.searchBadge:GetWidth(), 28)
    eq("S30 pulse atlas matches the badge",
        isbTile.searchPulse.atlasName, "talents-search-match")
    eq("S30 pulse wears the ADD blend", isbTile.searchPulse.blendMode, "ADD")
    local g = isbTile.searchPulseGroup
    check("S30 pulse group exists", g ~= nil)
    if g then
        eq("S30 pulse group loops", g.looping, "REPEAT")
        eq("S30 pulse has two animations", #g.animations, 2)
        local a1, a2 = g.animations[1], g.animations[2]
        check("S30 pulse breathes 0 to 0.5 to 0, a second each way",
            a1 ~= nil and a1.kind == "Alpha" and a1.fromAlpha == 0
            and a1.toAlpha == 0.5 and a1.duration == 1
            and a2 ~= nil and a2.kind == "Alpha" and a2.fromAlpha == 0.5
            and a2.toAlpha == 0 and a2.duration == 1)
        check("S30 pulse plays while its badge shows",
            g:IsPlaying() and isbTile.searchPulse:IsShown())
    end
    check("S30 harness SetAtlas records its argument (stub debt paid)",
        isbTile.searchBadge.atlasName ~= nil)
end
local suppTile = tpage.left.tiles[F.warlockByName["Suppression"]]
check("S30 a ranked non-match exists for the interference rows",
    suppTile ~= nil)
if suppTile then
    eq("S30 ranked non-match recedes by alpha only", suppTile.alpha, 0.35)
    check("S30 ranked non-match is NOT desaturated (dim is not a state)",
        suppTile.icon.desaturated == false)
    local vc = suppTile.icon.vertexColor or {}
    check("S30 ranked non-match keeps its full vertex colour",
        vc[1] == 1 and vc[2] == 1 and vc[3] == 1)
    check("S30 harness SetDesaturated records its argument (stub debt paid)",
        suppTile.icon.desaturated ~= nil)
end
local wrackTile = tpage.left.tiles[F.warlockByName["Wrack"]]
check("S30 an unranked non-match exists for the interference rows",
    wrackTile ~= nil)
if wrackTile then
    check("S30 unranked non-match keeps the unspent desaturation",
        wrackTile.icon.desaturated == true)
    eq("S30 unranked non-match also recedes", wrackTile.alpha, 0.35)
end
setQuery(tpage, "")
sweep("S30 clearing the query restores every tile (talents left)", tpage.left, "")
sweep("S30 clearing the query restores every tile (talents right)", tpage.right, "")
setQuery(tpage, "shadow")
setQuery(tpage, "corruption")
sweep("S30 a changed query re-derives the whole tree", tpage.left, "corruption")
setQuery(tpage, "")
-- The guide's next-point marker survives a search, on a
-- matching tile and on a dimmed one alike.
G.Unlock("talents")
tpage.right:OnTileClick(tpage.right.catalog.nodes[isbID], "LeftButton")
G.Lock("talents", tpage.right.build, "S30 guide")
U.RefreshAll("talents")
setQuery(tpage, "shadow")
local gTile = tpage.left.tiles[isbID]
check("S30 guide marker shows on a matching tile during search",
    gTile.highlight:IsShown() and gTile.searchBadge:IsShown())
setQuery(tpage, "corruption")
gTile = tpage.left.tiles[isbID]
check("S30 guide marker shows on a dimmed tile during search",
    gTile.highlight:IsShown() and not gTile.searchBadge:IsShown())
eq("S30 the guide's next tile recedes like any non-match", gTile.alpha, 0.35)
G.Unlock("talents")
setQuery(tpage, "")
U.RefreshAll("talents")
-- The same spotlight on the Legacy page, through the shared
-- tile path.
U.ShowPage("legacy")
U.LoadLiveInto(lpage.left)
local legSbx = M.Clone(lpage.left.build)
legSbx.source = "sandbox"
lpage.right.catalog = lpage.left.catalog
lpage.right:SetBuild(legSbx)
U.RefreshAll("legacy")
setQuery(lpage, "well")
sweep("S30 search sweep on the Legacy page (left)", lpage.left, "well")
sweep("S30 search sweep on the Legacy page (right)", lpage.right, "well")
setQuery(lpage, "")

-- ---------- (a) the sentence, through the client's route ----------
for _, pg in ipairs({ tpage, lpage }) do
    eq("S30 " .. pg.kind .. " sentence width comes through GetPoint",
        pg.guideText:GetWidth(), select(4, pg.searchBox:GetPoint(1)) - 18)
end
-- The Legacy locked-complete sentence — the one whose tail
-- Thaxtin found inside the search box on 1.0.20.
G.Unlock("legacy")
U.ToggleGuideFromBar(lpage)
contains("S30 legacy complete sentence composed",
    lpage.guideText:GetText(), "Follow complete")
check("S30 legacy complete sentence is longer than its width",
    lpage.guideText:GetStringWidth() > lpage.guideText:GetWidth(),
    string.format("%d > %d", lpage.guideText:GetStringWidth(),
        lpage.guideText:GetWidth()))
check("S30 legacy complete sentence wraps inside the room above the buttons",
    lpage.guideText:GetStringHeight() <= 24,
    string.format("height %d", lpage.guideText:GetStringHeight()))
check("S30 legacy sentence right edge clears the search box",
    lpage.guideText:GetRect().right <= lpage.searchBox:GetRect().left,
    string.format("sentence right %d, box left %d",
        lpage.guideText:GetRect().right, lpage.searchBox:GetRect().left))
G.Unlock("legacy")
-- The Legacy Professions-next sentence — the true longest,
-- with its Progress tail.
local profGuide = M.Clone(lpage.left.build)
profGuide.source = "sandbox"
local okProf = M.TryAddPoint(lpage.left.catalog, profGuide,
    F.legacyByName["Bartering"])
check("S30 professions guide point placed", okProf)
G.Lock("legacy", profGuide, "S30 legacy guide")
U.RefreshAll("legacy")
contains("S30 professions sentence carries the Progress tail",
    lpage.guideText:GetText(), "Progress:")
check("S30 professions sentence is longer than its width",
    lpage.guideText:GetStringWidth() > lpage.guideText:GetWidth(),
    string.format("%d > %d", lpage.guideText:GetStringWidth(),
        lpage.guideText:GetWidth()))
check("S30 professions sentence wraps inside the room above the buttons",
    lpage.guideText:GetStringHeight() <= 24,
    string.format("height %d", lpage.guideText:GetStringHeight()))
check("S30 professions sentence right edge clears the search box",
    lpage.guideText:GetRect().right <= lpage.searchBox:GetRect().left)
G.Unlock("legacy")
U.RefreshAll("legacy")
-- A long Talents sentence (long source description).
G.Lock("talents", tpage.right.build,
    "Sandbox — copy of your live build, imported from a Wowhead Forever link, every point in place")
U.RefreshAll("talents")
contains("S30 talents long sentence composed",
    tpage.guideText:GetText(), "Following:")
check("S30 talents long sentence is longer than its width",
    tpage.guideText:GetStringWidth() > tpage.guideText:GetWidth(),
    string.format("%d > %d", tpage.guideText:GetStringWidth(),
        tpage.guideText:GetWidth()))
check("S30 talents long sentence wraps to two lines, no more",
    tpage.guideText:GetStringHeight() <= 24,
    string.format("height %d", tpage.guideText:GetStringHeight()))
check("S30 talents sentence right edge clears the search box",
    tpage.guideText:GetRect().right <= tpage.searchBox:GetRect().left)
G.Unlock("talents")
U.RefreshAll("talents")

-- (a2) The poison row and the hardening row rebuild the UI
-- with the search box presenting itself as the CLIENT does.
-- The bench stub records anchors into a .points field on the
-- widget — a field the client never sets and the addon must
-- never read (FIX-1021-DESKCHECK). These rows wrap CreateFrame
-- so each search EditBox presents NO .points field while its
-- geometry still answers through GetPoint/GetRect from a
-- shadow store — the client's presentation exactly: anchors
-- exist, the field does not. The pre-fix code fails the
-- poison rows by name (its width falls back to full width);
-- the fixed code passes them unchanged.
local function rebuildWithSearchBox(wrapFn)
    local realCF = _G.CreateFrame
    _G.CreateFrame = function(kind, name, parent, template)
        local w = realCF(kind, name, parent, template)
        if wrapFn and kind == "EditBox" and template == "InputBoxTemplate" then
            wrapFn(w)
        end
        return w
    end
    U.frame = nil
    U.Build()
    _G.CreateFrame = realCF
    return U.pages.legacy
end
local function presentNoPoints(w)
    local realSetPoint, realGetRect = w.SetPoint, w.GetRect
    w.SetPoint = function(self, ...)
        realSetPoint(self, ...)
        self._anchors = self.points
        self.points = nil
    end
    w.GetPoint = function(self, i)
        local pts = self._anchors or self.points
        local p = pts and pts[i or 1]
        if not p then return nil end
        return p.point, p.rel, p.relPoint, p.x, p.y
    end
    w.GetRect = function(self)
        local saved = self.points
        self.points = self._anchors or saved
        local r = realGetRect(self)
        self.points = saved
        return r
    end
end
local poisonPage = rebuildWithSearchBox(presentNoPoints)
check("S30 poison: the rebuilt search box presents no .points field",
    poisonPage.searchBox.points == nil)
eq("S30 poison: sentence width is still the reserved width",
    poisonPage.guideText:GetWidth(),
    select(4, poisonPage.searchBox:GetPoint(1)) - 18)
check("S30 poison: sentence right edge still clears the search box",
    poisonPage.guideText:GetRect().right
        <= poisonPage.searchBox:GetRect().left,
    string.format("sentence right %d, box left %d",
        poisonPage.guideText:GetRect().right,
        poisonPage.searchBox:GetRect().left))
-- The hardening: if the anchor ever becomes unreadable, the
-- fallback fires AND notes itself in the lean test log. (The
-- count reads the store's own log — the table Log.Note
-- writes — and counts across the whole log rather than by
-- index: the log is capped, so a fresh note can leave the
-- length unchanged while the oldest falls off; S15's rows
-- fill it to the cap.)
local function guideSentenceNotes()
    local n = 0
    for _, e in ipairs(ITCH.Store.db.log) do
        if e.kind == "guide-sentence" then n = n + 1 end
    end
    return n
end
local notesBefore = guideSentenceNotes()
local blindPage = rebuildWithSearchBox(function(w)
    w.GetPoint = function() return nil end
end)
eq("S30 hardening: an unreadable anchor falls back to full width",
    blindPage.guideText:GetWidth(), U.WIN_W - 16 - 40)
check("S30 hardening: the fallback notes itself in the lean log",
    guideSentenceNotes() > notesBefore)
-- Restore a normally built UI for anything after this section.
U.frame = nil
U.Build()
end)()

-- ===========================================================================
-- S31 — 1.0.22: arrows back to ASCII, the trees stand apart,
-- Expand inside its row (FIX-1022-BRIEF.md; source
-- FIX-1022-DESKCHECK.md). Three small items, every cause
-- proven at the desk before the build. (a) The glyph
-- ALLOWLIST SWEEP: the bench cannot prove a glyph renders —
-- the harness models a string as a byte count, and glyph
-- coverage has no representation in that model — so the
-- sweep is a tripwire, not a proof: it fails by name on any
-- non-ASCII character in the payload's string literals
-- outside the proven set {·, —} and the watched set {…, •},
-- which it NAMES in its output without failing on them.
-- (b) The tree separation asserted as RELATIONS read from
-- built geometry: inter-group gap against intra-group gap,
-- the last group's edge flush with the region's, Legacy's
-- exclusion proven a no-op. (c) Expand's rect DISJOINT from
-- the band scrollbar's rect in four states — the harness
-- now models the template scrollbar's geometry (the bar
-- rides its frame's right edge, head at the frame's top),
-- so the relation is read from built frames.
-- ===========================================================================
;(function()
local U = ITCH.UI
local A = ITCH.Adapter
local M = ITCH.Model

local function rectsOverlap(a, b)
    return a.left < b.right and b.left < a.right
        and a.top < b.bottom and b.top < a.bottom
end

-- ---------- (a) the glyph allowlist sweep ----------
local PROVEN_GLYPH = { [0x00B7] = true, [0x2014] = true }
local WATCHED_GLYPH = { [0x2026] = true, [0x2022] = true }
local sweepFiles = {
    "Core.lua", "Titan.lua", "Store.lua", "Log.lua", "Adapter.lua", "Model.lua", "EffectDB.lua",
    "EffectDB_Warlock.lua", "EffectDB_Legacy.lua", "Summary.lua",
    "Guide.lua", "ImportExport.lua", "UI.lua", "Minimap.lua", "FrameButtons.lua",
}
-- The payload's string literals, comments skipped: the sweep
-- judges what a player can be shown, not what the code says
-- about itself.
local function literalsOf(text)
    local lits, i, n = {}, 1, #text
    while i <= n do
        local c = text:sub(i, i)
        local two = text:sub(i, i + 1)
        if two == "--" then
            if text:sub(i, i + 3) == "--[[" then
                local j = text:find("]]", i + 4, true)
                i = j and (j + 2) or (n + 1)
            else
                local j = text:find("\n", i, true)
                i = j and (j + 1) or (n + 1)
            end
        elseif c == '"' or c == "'" then
            local j, buf = i + 1, {}
            while j <= n do
                local d = text:sub(j, j)
                if d == "\\" then
                    buf[#buf + 1] = text:sub(j, j + 1)
                    j = j + 2
                elseif d == c then
                    break
                else
                    buf[#buf + 1] = d
                    j = j + 1
                end
            end
            lits[#lits + 1] = table.concat(buf)
            i = j + 1
        elseif two == "[[" then
            local j = text:find("]]", i + 2, true)
            if j then
                lits[#lits + 1] = text:sub(i + 2, j - 1)
                i = j + 2
            else
                i = n + 1
            end
        else
            i = i + 1
        end
    end
    return lits
end
local function nonAsciiOf(s)
    local out, i, n = {}, 1, #s
    while i <= n do
        local b = s:byte(i)
        if b < 0x80 then
            i = i + 1
        elseif b >= 0xC2 and b < 0xE0 and i + 1 <= n then
            out[#out + 1] = { cp = (b - 0xC0) * 0x40 + (s:byte(i + 1) - 0x80),
                raw = s:sub(i, i + 1) }
            i = i + 2
        elseif b >= 0xE0 and b < 0xF0 and i + 2 <= n then
            out[#out + 1] = { cp = (b - 0xE0) * 0x1000
                + (s:byte(i + 1) - 0x80) * 0x40 + (s:byte(i + 2) - 0x80),
                raw = s:sub(i, i + 2) }
            i = i + 3
        elseif b >= 0xF0 and b < 0xF8 and i + 3 <= n then
            out[#out + 1] = { cp = (b - 0xF0) * 0x40000
                + (s:byte(i + 1) - 0x80) * 0x1000
                + (s:byte(i + 2) - 0x80) * 0x40 + (s:byte(i + 3) - 0x80),
                raw = s:sub(i, i + 3) }
            i = i + 4
        else
            out[#out + 1] = { cp = b, raw = s:sub(i, i) }
            i = i + 1
        end
    end
    return out
end
local offenders, watchedFound = {}, {}
for _, file in ipairs(sweepFiles) do
    local fh = io.open(file, "rb")
    local text = fh and fh:read("a") or ""
    if fh then fh:close() end
    for _, lit in ipairs(literalsOf(text)) do
        for _, ch in ipairs(nonAsciiOf(lit)) do
            if PROVEN_GLYPH[ch.cp] then
                -- live-sighted across every build; allowed silently
            elseif WATCHED_GLYPH[ch.cp] then
                watchedFound[ch.cp] = ch.raw
            else
                offenders[#offenders + 1] =
                    string.format("%s: %s (U+%04X)", file, ch.raw, ch.cp)
            end
        end
    end
end
check("S31 glyph sweep: no non-ASCII character outside the proven and watched lists",
    #offenders == 0, table.concat(offenders, "; "))
-- The watched set, NAMED in the row's output, not failed:
-- … (U+2026) and • (U+2022) are shipped and never faulted,
-- but never glyph-sighted in the record. Adding a character
-- to either list is a deliberate act — the moment a live
-- sighting gets demanded.
local watchedNames, watchedClosed = {}, true
for cp, raw in pairs(watchedFound) do
    if not WATCHED_GLYPH[cp] then watchedClosed = false end
    watchedNames[#watchedNames + 1] = string.format("%s (U+%04X)", raw, cp)
end
table.sort(watchedNames)
print("S31 glyph sweep: watched set present — "
    .. table.concat(watchedNames, ", "))
check("S31 glyph sweep: watched set is exactly the named set — "
    .. table.concat(watchedNames, ", "), watchedClosed)

-- The five restored sites, as built: the page-build path's
-- captions before anything loads (empty panels fall back to
-- their side names), and the Copy labels S30 pins after a
-- refresh.
U.frame = nil
U.Build()
local tpage = U.pages.talents
eq("S31 captions as built name the left panel in ASCII",
    tpage.colLeftCaption:GetText(), "< Left panel")
eq("S31 captions as built name the right panel in ASCII",
    tpage.colRightCaption:GetText(), "Right panel >")

-- ---------- (b) the trees stand apart ----------
F.InstallWarlockClient()
F.InstallLegacyClient()
U.ShowPage("talents")
tpage = U.pages.talents
U.LoadLiveInto(tpage.left)
local sb = M.Clone(tpage.left.build)
sb.source = "sandbox"
tpage.right.catalog = tpage.left.catalog
tpage.right:SetBuild(sb)
U.RefreshAll("talents")

local function groupSpans(panel)
    local regionR = panel.treeRegion:GetRect()
    local spans, order = {}, {}
    for nodeID, tile in pairs(panel.tiles) do
        local node = panel.catalog.nodes[nodeID]
        local gi = node and node.groupIndex
        if gi then
            local s = spans[gi]
            if not s then
                s = { left = math.huge, right = -math.huge, lefts = {} }
                spans[gi] = s
                order[#order + 1] = gi
            end
            local r = tile:GetRect()
            local l, rr = r.left - regionR.left, r.right - regionR.left
            if l < s.left then s.left = l end
            if rr > s.right then s.right = rr end
            s.lefts[l] = true
        end
    end
    table.sort(order)
    return spans, order, regionR
end
local function intraGroupGap(spans, order)
    local best = math.huge
    for _, gi in ipairs(order) do
        local ls = {}
        for l in pairs(spans[gi].lefts) do ls[#ls + 1] = l end
        table.sort(ls)
        for i = 2, #ls do
            local air = (ls[i] - ls[i - 1]) - 40
            if air < best then best = air end
        end
    end
    return best
end
local function tilesInsideRegion(panel)
    local regionR = panel.treeRegion:GetRect()
    for _, tile in pairs(panel.tiles) do
        local r = tile:GetRect()
        if not (r.left >= regionR.left and r.right <= regionR.right
            and r.top >= regionR.top and r.bottom <= regionR.bottom) then
            return false
        end
    end
    return true
end

for _, side in ipairs({ "left", "right" }) do
    local panel = tpage[side]
    local spans, order, regionR = groupSpans(panel)
    local intra = intraGroupGap(spans, order)
    local gapsOK, gapNote = true, {}
    for k = 2, #order do
        local gap = spans[order[k]].left - spans[order[k - 1]].right
        gapNote[#gapNote + 1] = gap
        if gap < 3 * intra or gap < 30 then gapsOK = false end
    end
    check("S31 warlock " .. side .. ": inter-group gaps read as boundaries (>= 3x the intra-group gap)",
        gapsOK, string.format("gaps %s vs intra %s",
            table.concat(gapNote, ","), tostring(intra)))
    eq("S31 warlock " .. side .. ": last group flush with the region's right edge",
        spans[order[#order]].right, regionR.right - regionR.left)
    check("S31 warlock " .. side .. ": every tile inside the region",
        tilesInsideRegion(panel))
end

-- Connector endpoints still land on the tile centres they
-- join, against the new group origins (the S27 relation,
-- re-run on the Warlock tree).
do
    local panel = tpage.left
    local cat = panel.catalog
    local regionR = panel.treeRegion:GetRect()
    local edgeCount = 0
    for _, id in ipairs(cat.nodeOrder) do
        edgeCount = edgeCount + #cat.nodes[id].edges
    end
    eq("S31 connector count == catalogue edges",
        #panel.edgeTextures, edgeCount)
    local endpointsOK, matched = true, 0
    for _, id in ipairs(cat.nodeOrder) do
        local node = cat.nodes[id]
        for _, edge in ipairs(node.edges) do
            local ta, tb = panel.tiles[id], panel.tiles[edge.target]
            if not ta or not tb then
                endpointsOK = false
            else
                local ax, ay = ta:GetCenter()
                local bx, by = tb:GetCenter()
                local mx = (ax + bx) / 2 - regionR.left
                local my = -(((ay + by) / 2) - regionR.top)
                local found = nil
                for _, tex in ipairs(panel.edgeTextures) do
                    local p = tex.points[#tex.points]
                    if p and math.abs(p.x - mx) <= 1
                        and math.abs(p.y - my) <= 1 then
                        found = tex break
                    end
                end
                if not found then endpointsOK = false
                else matched = matched + 1 end
            end
        end
    end
    check("S31 connector endpoints at the tile centres",
        endpointsOK and matched == edgeCount,
        "matched " .. matched .. " of " .. edgeCount)
end

-- Legacy: no slack, no change — the exclusion proven a
-- no-op on the capture fixture, not assumed.
F.InstallLegacyCaptureClient()
local capCat, capErr = A.FetchLegacyCatalog()
check("S31 capture legacy catalog returned", capCat ~= nil, capErr)
if capCat then
    local lpage = U.pages.legacy
    lpage.left.catalog = capCat
    lpage.left:SetBuild(M.BuildFromCatalog(capCat, "Live Legacy"))
    local lsb = M.Clone(lpage.left.build)
    lsb.source = "sandbox"
    lpage.right.catalog = capCat
    lpage.right:SetBuild(lsb)
    lpage.left:Refresh()
    lpage.right:Refresh()
    local spans, order = groupSpans(lpage.left)
    local gapNote, gapsFloor = {}, true
    for k = 2, #order do
        local gap = spans[order[k]].left - spans[order[k - 1]].right
        gapNote[#gapNote + 1] = gap
        if gap ~= 10 then gapsFloor = false end
    end
    check("S31 legacy: inter-group gaps stay at the 10px floor (no slack to spend)",
        gapsFloor, "gaps " .. table.concat(gapNote, ","))
    check("S31 legacy: every tile inside the region, unchanged",
        tilesInsideRegion(lpage.left))
end

-- ---------- (c) Expand inside its row ----------
local function expandRows(name, page)
    local pageR = page.frame:GetRect()
    local expand = page.expandBtn
    local scroll = page.bandBox.scroll
    local bar = scroll.ScrollBar
    local eR = expand:GetRect()
    -- The zone relations, from built rects: 2px clear of the
    -- panels above, 2px clear of the band's top below.
    eq(name .. ": expand top sits 2px below the panels' bottom",
        eR.top - pageR.top - (page.left.frame:GetRect().bottom - pageR.top), 2)
    eq(name .. ": expand bottom ends 2px before the band begins",
        (scroll:GetRect().top - pageR.top) - (eR.bottom - pageR.top), 2)
    for _, on in ipairs({ false, true }) do
        if on then U.SetBandExpanded(page, true) end
        local tag = on and "expanded" or "standing"
        for _, shown in ipairs({ true, false }) do
            if shown then bar:Show() else bar:Hide() end
            local bR, xR = bar:GetRect(), expand:GetRect()
            check(name .. ": expand disjoint from the scrollbar, "
                .. tag .. ", bar " .. (shown and "shown" or "hidden"),
                not rectsOverlap(xR, bR),
                string.format("expand %d,%d %d,%d bar %d,%d %d,%d",
                    xR.left, xR.top, xR.right, xR.bottom,
                    bR.left, bR.top, bR.right, bR.bottom))
            check(name .. ": scrollbar head starts below expand's bottom, "
                .. tag .. ", bar " .. (shown and "shown" or "hidden"),
                bR.top > xR.bottom and bR.top == scroll:GetRect().top,
                string.format("bar top %d, expand bottom %d, band top %d",
                    bR.top, xR.bottom, scroll:GetRect().top))
        end
        if on then U.SetBandExpanded(page, false) end
    end
    -- The button did not change seats across the states.
    eq(name .. ": expand rect is the standing rect after the round trip",
        expand:GetRect().top, eR.top)
end
expandRows("S31 talents", tpage)
-- The Legacy-shaped case: content that fits leaves the bar
-- hidden on its own, and Expand's rect is the same rect the
-- Talents page built — the fix did not move the button for
-- a bar that is not there.
do
    local lpage = U.pages.legacy
    check("S31 legacy: the band fits whole and its bar hides itself",
        lpage.bandBox.scroll.ScrollBar:IsShown() == false)
    local lt = lpage.expandBtn:GetRect().top - lpage.frame:GetRect().top
    local tt = tpage.expandBtn:GetRect().top - tpage.frame:GetRect().top
    eq("S31 legacy: expand sits at the same offset as on the talents page",
        lt, tt)
end
end)()

-- ===========================================================================
-- S32 — 1.0.23: tree nameplates, live headers, state colours,
-- box instructions, follow wording (FIX-1023-BRIEF.md, HQ
-- cleared whole 2026-12-20, both desk proposals accepted).
-- (a) The plates asserted as RELATIONS read from built
-- geometry: a plate's centre against its group's tile-span
-- centre, its width against the span plus one cell, label and
-- underline seated on the same span, colours read off the
-- built widgets against the brief's palette, tallies against
-- Model.Split — and moving with an edit while the other
-- panel's stand. (b) Headers composed at Refresh: the plain
-- text (escapes stripped) equals Model.AutoName's product for
-- the same first segment, through edits, on both panels; the
-- tie rule and the empty build name no tree, at the Model and
-- at the panel; a carried name and a save name hold the first
-- segment while their tails move; the stored label is never
-- rewritten. (c) The state colours as escape prefixes on both
-- seats, one panel changing state changing both. (d) The
-- blocks' texts equal the brief's words read from the built
-- frame; the frame's height is 300 + the seat; the note and
-- Close keep their bottom relation; the export box clears
-- the note; Save/Load stand in the taller frame. (e) The
-- follow row in its five states carries no "guide", the
-- no-lock sentence is Thaxtin's word for word, and the
-- payload sweep finds the old word only in the brief's named
-- survivors — the four historical What's New entries and the
-- one internal log tag.
-- ===========================================================================
;(function()
local U = ITCH.UI
local M = ITCH.Model
local G = ITCH.Guide
local Store = ITCH.Store
local tpage = U.pages.talents
local lpage = U.pages.legacy
local catW = tpage.left.catalog

local function plain(s)
    return (tostring(s or ""):gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function startsWith(s, prefix)
    return type(s) == "string" and s:sub(1, #prefix) == prefix
end
local function colourEq(name, got, want)
    check(name, got ~= nil and got[1] == want[1] and got[2] == want[2]
        and got[3] == want[3],
        "got " .. tostring(got and got[1]) .. "," .. tostring(got and got[2])
            .. "," .. tostring(got and got[3]))
end
local function resetTalents()
    G.Unlock("talents")
    U.LoadLiveInto(tpage.left)
    local sb = M.Clone(tpage.left.build)
    sb.source = "sandbox"
    sb.label = "Sandbox — copy of your live build"
    tpage.right:SetBuild(sb)
    U.RefreshAll("talents")
end
-- Add n points anywhere in one tree, gates respected by
-- repeated passes in catalogue order (the S3 pattern).
local function addToGroup(build, gi, n)
    local added, progress = 0, true
    while added < n and progress do
        progress = false
        for _, nodeID in ipairs(catW.nodeOrder) do
            if added >= n then break end
            if catW.nodes[nodeID].groupIndex == gi
                and M.TryAddPoint(catW, build, nodeID) then
                added = added + 1
                progress = true
            end
        end
    end
    return added
end

-- ---------- (a) the nameplates ----------
local ACCENTS = {
    { text = { 184 / 255, 148 / 255, 242 / 255 }, line = { 154 / 255, 118 / 255, 214 / 255 } },
    { text = { 229 / 255, 138 / 255, 194 / 255 }, line = { 192 / 255, 90 / 255, 150 / 255 } },
    { text = { 240 / 255, 154 / 255, 88 / 255 }, line = { 217 / 255, 124 / 255, 54 / 255 } },
}
local function plateRows(name, panel)
    local cat = panel.catalog
    local split = M.Split(panel.build, cat)
    for gi, group in ipairs(cat.groups) do
        local centres = {}
        for nodeID, tile in pairs(panel.tiles) do
            local node = cat.nodes[nodeID]
            if node and node.groupIndex == gi then
                local r = tile:GetRect()
                centres[#centres + 1] = (r.left + r.right) / 2
            end
        end
        table.sort(centres)
        local distinct = {}
        for _, c in ipairs(centres) do
            if distinct[#distinct] ~= c then
                distinct[#distinct + 1] = c
            end
        end
        local plate = panel.groupPlates and panel.groupPlates[gi]
        local label = panel.groupLabels and panel.groupLabels[gi]
        local under = panel.groupUnderlines and panel.groupUnderlines[gi]
        check(name .. " plate " .. gi .. " built",
            plate ~= nil and label ~= nil and under ~= nil)
        if plate and label and under then
            local pr, lr, ur = plate:GetRect(), label:GetRect(), under:GetRect()
            eq(name .. " plate " .. gi .. " centre == its tile span's centre",
                (pr.left + pr.right) / 2, (distinct[1] + distinct[#distinct]) / 2)
            eq(name .. " plate " .. gi .. " width == its label's seat width",
                pr.right - pr.left, lr.right - lr.left)
            eq(name .. " label " .. gi .. " centred on its plate",
                (lr.left + lr.right) / 2, (pr.left + pr.right) / 2)
            eq(name .. " underline " .. gi .. " spans its plate",
                ur.right - ur.left, pr.right - pr.left)
            colourEq(name .. " plate " .. gi .. " ground is the plate ground",
                plate.colorTexture, { 23 / 255, 23 / 255, 29 / 255 })
            colourEq(name .. " label " .. gi .. " wears the accent text colour",
                label.textColor, ACCENTS[gi].text)
            colourEq(name .. " underline " .. gi .. " wears the accent line colour",
                under.colorTexture, ACCENTS[gi].line)
            eq(name .. " label " .. gi .. " text is the name + cream tally",
                label:GetText(),
                group.name .. "|cffe8ddc0 · " .. tostring(split[gi]) .. "|r")
        end
    end
    -- The three plates stand as one centred block in the
    -- region: the slack at the left of the first plate equals
    -- the slack at the right of the last (the 1.0.22 slot
    -- arithmetic — flush on Talents, centred on Legacy).
    local region = panel.treeRegion:GetRect()
    local firstP = panel.groupPlates[1]:GetRect()
    local lastP = panel.groupPlates[#cat.groups]:GetRect()
    eq(name .. " plates centred as a block in the region",
        firstP.left - region.left, region.right - lastP.right)
end
resetTalents()
plateRows("S32 talents left", tpage.left)
plateRows("S32 talents right", tpage.right)
U.ShowPage("legacy")
U.RefreshAll("legacy")
plateRows("S32 legacy left", lpage.left)
plateRows("S32 legacy right", lpage.right)
U.ShowPage("talents")
-- The tally is realtime: five points into the sandbox's
-- Affliction move its plate's tally; the other trees' and the
-- other panel's stand.
resetTalents()
eq("S32 five Affliction points placed in the sandbox",
    addToGroup(tpage.right.build, 1, 5), 5)
U.RefreshAll("talents")
eq("S32 sandbox Affliction tally moved with the edit",
    tpage.right.groupLabels[1]:GetText(), "Affliction|cffe8ddc0 · 16|r")
eq("S32 sandbox Demonology tally unchanged by the edit",
    tpage.right.groupLabels[2]:GetText(), "Demonology|cffe8ddc0 · 15|r")
eq("S32 live Affliction tally unchanged by the sandbox edit",
    tpage.left.groupLabels[1]:GetText(), "Affliction|cffe8ddc0 · 11|r")
-- In the same edited state the sandbox header has moved too
-- (§1b's realtime row).
eq("S32 sandbox header moved with the edit",
    plain(tpage.right.titleLabel:GetText()), "Sandbox — Affliction — 16/15/0")
eq("S32 sandbox header == AutoName of the same build",
    plain(tpage.right.titleLabel:GetText()),
    M.AutoName(tpage.right.build, catW, "Sandbox"))

-- ---------- (b) + (c) headers and state colours ----------
resetTalents()
eq("S32 live header composed in full",
    plain(tpage.left.titleLabel:GetText()), "Live — Demonology — 11/15/0")
eq("S32 live header == AutoName of the same build",
    plain(tpage.left.titleLabel:GetText()),
    M.AutoName(tpage.left.build, catW, "Live"))
eq("S32 sandbox header composed in full",
    plain(tpage.right.titleLabel:GetText()), "Sandbox — Demonology — 11/15/0")
check("S32 live title carries the Live colour",
    startsWith(tpage.left.titleLabel:GetText(), "|cff7dd87dLive|r"))
check("S32 live sub-label carries the Live colour",
    startsWith(tpage.left.subLabel:GetText(), "|cff7dd87dLive|r"))
check("S32 sandbox title carries the Sandbox colour",
    startsWith(tpage.right.titleLabel:GetText(), "|cff8fd0ffSandbox|r"))
check("S32 sandbox sub-label carries the Sandbox colour",
    startsWith(tpage.right.subLabel:GetText(), "|cff8fd0ffSandbox|r"))
local prefixSandbox = tpage.right.titleLabel:GetText():sub(1, 10)
-- The tie rule, at the Model first: two trees level, no tree
-- named; an empty build names none either.
local function rootOf(gi)
    for _, nodeID in ipairs(catW.nodeOrder) do
        local node = catW.nodes[nodeID]
        if node.groupIndex == gi and (node.maxRanks or 1) >= 2 then
            local probe = M.NewBuild("probe", "sandbox")
            if M.TryAddPoint(catW, probe, nodeID) then return nodeID end
        end
    end
end
local r1, r2 = rootOf(1), rootOf(2)
local tied = M.NewBuild("Tied", "imported")
M.TryAddPoint(catW, tied, r1) M.TryAddPoint(catW, tied, r1)
M.TryAddPoint(catW, tied, r2) M.TryAddPoint(catW, tied, r2)
eq("S32 tied fixture split", table.concat(M.Split(tied, catW), "/"), "2/2/0")
eq("S32 AutoName names no tree on a tie",
    M.AutoName(tied, catW, "Imported"), "Imported — 2/2/0")
eq("S32 AutoName names no tree on an empty build",
    M.AutoName(M.NewBuild("E", "sandbox"), catW, "Sandbox"), "Sandbox — 0/0/0")
-- The tied build in a panel: its label holds the first
-- segment, its tail follows the tie rule, the stored label
-- is not rewritten, and both seats wear the Imported colour.
tpage.right:SetBuild(tied)
U.RefreshAll("talents")
eq("S32 tied header in the panel",
    plain(tpage.right.titleLabel:GetText()), "Tied — 2/2/0")
eq("S32 the header never rewrites the stored label",
    tpage.right.build.label, "Tied")
check("S32 imported title carries the Imported colour",
    startsWith(tpage.right.titleLabel:GetText(), "|cffe86a7dTied|r"))
check("S32 imported sub-label carries the Imported colour",
    startsWith(tpage.right.subLabel:GetText(), "|cffe86a7dImported|r"))
local prefixImported = tpage.right.titleLabel:GetText():sub(1, 10)
-- The carried name, round-tripped through ITCH's own string:
-- the name stands in the source's seat, and an edit moves
-- the tail while the name holds.
local str = U.ExportFrom(tpage.right, "itch")
check("S32 ITCH string produced from the tied build",
    type(str) == "string" and str:sub(1, 7) == "!ITCH1!")
local okImp = U.ImportInto(tpage.right, str)
check("S32 ITCH string imports back", okImp == true)
U.RefreshAll("talents")
eq("S32 carried name stands as the header's first segment",
    plain(tpage.right.titleLabel:GetText()), "Tied — 2/2/0")
eq("S32 one more Affliction point placed in the import",
    addToGroup(tpage.right.build, 1, 1), 1)
U.RefreshAll("talents")
eq("S32 carried name kept while its tail moves",
    plain(tpage.right.titleLabel:GetText()), "Tied — Affliction — 3/2/0")
-- An empty panel names no tree.
resetTalents()
tpage.right.clearBtn:FireScript("OnClick")
eq("S32 empty header names no tree",
    plain(tpage.right.titleLabel:GetText()), "Sandbox — 0/0/0")
-- A save: its name holds the first segment in the Saved
-- colour while its tail follows its points.
resetTalents()
local okSave = U.SavePanel(tpage.right, "S32 Save")
check("S32 save lands", okSave == true)
local okLoad = U.LoadSaveInto(tpage.right, "S32 Save", false)
check("S32 load lands", okLoad == true)
U.RefreshAll("talents")
eq("S32 saved header keeps its save name",
    plain(tpage.right.titleLabel:GetText()), "S32 Save — Demonology — 11/15/0")
check("S32 saved title carries the Saved colour",
    startsWith(tpage.right.titleLabel:GetText(), "|cffe8ddc0S32 Save|r"))
check("S32 saved sub-label carries the Saved colour",
    startsWith(tpage.right.subLabel:GetText(), "|cffe8ddc0Saved|r"))
local prefixSaved = tpage.right.titleLabel:GetText():sub(1, 10)
eq("S32 five Affliction points placed in the loaded save",
    addToGroup(tpage.right.build, 1, 5), 5)
U.RefreshAll("talents")
eq("S32 save name kept while its tail moves",
    plain(tpage.right.titleLabel:GetText()), "S32 Save — Affliction — 16/15/0")
check("S32 one panel, three states, three title colours",
    prefixSandbox ~= prefixImported and prefixImported ~= prefixSaved
        and prefixSandbox ~= prefixSaved,
    prefixSandbox .. " / " .. prefixImported .. " / " .. prefixSaved)
resetTalents()
end)()

-- ---------- S32 (d) the instruction blocks, (e) the follow wording ----------
;(function()
local U = ITCH.UI
local M = ITCH.Model
local G = ITCH.Guide
local tpage = U.pages.talents
local lpage = U.pages.legacy

-- (d) REWRITTEN (1.0.25, FIX-1025 §1a — the brief directs
-- the replacement): the blocks stand BELOW the working
-- parts now, at GameFontNormal; the working parts are back
-- at their pre-1.0.23 seats; the note joins the stack 10
-- below the last working part, reserving two lines; the
-- block seats 10 below the reserve; each frame is fitted
-- to its own stack (bottom + 12); the block-less popups
-- stand shorter than the transfer popups. The export block
-- is the brief's line-broken text; the import block's text
-- is byte-identical to 1.0.24's.
local EXPECTED_EXPORT = "This is this panel's build, written out so you can share it or keep it.\n\nWowhead — a link that opens this build on that site.\nIcy Veins — a link that opens this build on that site.\nMobalytics — a link that opens this build on that site.\nGame string — the game's own format, the one the game's screens use.\nITCH string — ITCH's own, and it carries the build's name with it.\n\nPick a format, copy the whole text, and paste it where you want it: into a browser to see the build, into a note to keep it, or into ITCH's Import box — on any character — to bring the build back in."
local EXPECTED_IMPORT = "Paste a build here and it lands in this panel.\n\nIt can be a link from the Wowhead Forever, Icy Veins or Mobalytics talent calculators, the game's own build string from the game's talent screens, or an ITCH string from ITCH's Export box.\n\nPaste the whole thing, then press Import. A build that breaks the tree's rules is refused, and the reason is shown here."
local pframe = U.popupTitle:GetParent()
local function childOf(kind, label)
    -- The popup frame accumulates every opener's widgets as
    -- children; the CURRENT popup's are the latest created,
    -- so the search runs newest-first.
    for i = #pframe.children, 1, -1 do
        local c = pframe.children[i]
        if c.kind == kind and (label == nil
            or (c._label and c._label:GetText() == label)) then
            return c
        end
    end
    return nil
end
U.OpenExport(tpage.left)
eq("S32 export block carries the brief's text", U.popupBlock:GetText(), EXPECTED_EXPORT)
eq("S32 export block stands at GameFontNormal",
    U.popupBlock.template, "GameFontNormal")
local ebExp = childOf("EditBox")
local fmtBtn = childOf("Button", "Wowhead")
eq("S32 export box back at its seat",
    ebExp and select(5, ebExp:GetPoint(1)), -120)
eq("S32 export format buttons back at their seat",
    fmtBtn and select(5, fmtBtn:GetPoint(1)), -44)
local noteR = U.popupNote:GetRect()
local blockR = U.popupBlock:GetRect()
local frameR = pframe:GetRect()
eq("S32 export note seats 10 under the box",
    noteR.top - ebExp:GetRect().bottom, 10)
eq("S32 export block seats 10 under the note's reserve",
    blockR.top - noteR.bottom, 10)
eq("S32 export frame fitted to its stack", pframe:GetHeight(),
    (blockR.top - frameR.top) + U.popupBlock:GetStringHeight() + 12)
local hExp = pframe:GetHeight()
U.OpenImport(tpage.left)
eq("S32 import block carries the brief's text", U.popupBlock:GetText(), EXPECTED_IMPORT)
local ebImp = childOf("EditBox")
local btnImp = childOf("Button", "Import")
eq("S32 import box back at its seat",
    ebImp and select(5, ebImp:GetPoint(1)), -44)
eq("S32 import button back at its seat",
    btnImp and select(5, btnImp:GetPoint(1)), -150)
local noteRi = U.popupNote:GetRect()
local blockRi = U.popupBlock:GetRect()
local frameRi = pframe:GetRect()
eq("S32 import note seats 10 under the button",
    noteRi.top - btnImp:GetRect().bottom, 10)
eq("S32 import block seats 10 under the note's reserve",
    blockRi.top - noteRi.bottom, 10)
eq("S32 import frame fitted to its stack", pframe:GetHeight(),
    (blockRi.top - frameRi.top) + U.popupBlock:GetStringHeight() + 12)
local hImp = pframe:GetHeight()
-- A refusal still reports in the note, and moves nothing.
local blockTopBefore = U.popupBlock:GetRect().top
ebImp:SetText("not a build at all")
btnImp:FireScript("OnClick")
check("S32 a refusal's reason still lands in the note",
    (U.popupNote:GetText() or "") ~= "", U.popupNote:GetText())
eq("S32 the block survives a refusal", U.popupBlock:GetText(), EXPECTED_IMPORT)
check("S32 the refusal moves neither block nor frame",
    U.popupBlock:GetRect().top == blockTopBefore
    and pframe:GetHeight() == hImp)
-- Save and Load: no block, fitted frames, standing shorter
-- than the transfer popups.
local okSaveOpen = pcall(function() U.OpenSave(tpage.left) end)
check("S32 save popup carries no block", okSaveOpen
    and U.popupBlock:GetText() == "")
local hSave = pframe:GetHeight()
eq("S32 save frame fitted to its stack", hSave,
    (U.popupNote:GetRect().bottom - pframe:GetRect().top) + 12)
check("S32 save stands shorter than the transfer popups",
    hSave < hImp and hSave < hExp,
    "save " .. hSave .. " vs import " .. hImp .. " / export " .. hExp)
local okLoadOpen = pcall(function() U.OpenLoad(tpage.left) end)
check("S32 load popup carries no block", okLoadOpen
    and U.popupBlock:GetText() == "")
local hLoad = pframe:GetHeight()
eq("S32 load frame fitted to its stack", hLoad,
    (U.popupNote:GetRect().bottom - pframe:GetRect().top) + 12)
pframe:Hide()
ITCH.Store.DeleteSave("talents", tpage.left.catalog.classFile, "S32 Save")

-- (e) The follow row in its five states; the no-lock
-- sentence is Thaxtin's word for word; Legacy's no-lock
-- state keeps its points sentence, untouched.
local function noOldWord(name, text)
    check(name, not tostring(text or ""):lower():find("guide", 1, true),
        tostring(text))
end
local function resetTalents()
    G.Unlock("talents")
    U.LoadLiveInto(tpage.left)
    local sb = M.Clone(tpage.left.build)
    sb.source = "sandbox"
    sb.label = "Sandbox — copy of your live build"
    tpage.right:SetBuild(sb)
    U.RefreshAll("talents")
end
resetTalents()
eq("S32 no-lock sentence is Thaxtin's, word for word",
    tpage.guideText:GetText(),
    "No build picked to follow yet. Press Follow on any build, and ITCH will point to the next talent that build takes as you level.")
noOldWord("S32 no-lock sentence carries no old word", tpage.guideText:GetText())
G.Unlock("legacy")
U.RefreshAll("legacy")
contains("S32 legacy no-lock keeps its points sentence",
    lpage.guideText:GetText(), "Legacy points:")
noOldWord("S32 legacy points sentence carries no old word", lpage.guideText:GetText())
-- Following, with a next point standing.
local catW = tpage.left.catalog
local guideBuild = M.Clone(tpage.left.build)
guideBuild.source = "sandbox"
do
    local added, progress = 0, true
    while added < 5 and progress do
        progress = false
        for _, nodeID in ipairs(catW.nodeOrder) do
            if added >= 5 then break end
            if catW.nodes[nodeID].groupIndex == 1
                and M.TryAddPoint(catW, guideBuild, nodeID) then
                added = added + 1
                progress = true
            end
        end
    end
end
G.Lock("talents", guideBuild, "S32 follow build")
U.RefreshAll("talents")
contains("S32 following sentence", tpage.guideText:GetText(), "Following: S32 follow build")
contains("S32 following sentence points to the next talent",
    tpage.guideText:GetText(), "Next point:")
noOldWord("S32 following sentence carries no old word", tpage.guideText:GetText())
-- Following, with no status (no panel holds the live build).
local sbOnly = M.Clone(tpage.right.build)
sbOnly.source = "sandbox"
tpage.left:SetBuild(sbOnly)
U.RefreshAll("talents")
eq("S32 following-without-status sentence", tpage.guideText:GetText(),
    "Following: S32 follow build — your live build in the left panel shows your progress toward it.")
noOldWord("S32 following-without-status carries no old word", tpage.guideText:GetText())
-- Diverged: an empty build locked over a spent live build.
resetTalents()
G.Lock("talents", M.NewBuild("Empty", "sandbox"), "S32 empty build")
U.RefreshAll("talents")
contains("S32 diverged sentence opens in follow words",
    tpage.guideText:GetText(), "Following problem — ")
contains("S32 diverged reason in follow words",
    tpage.guideText:GetText(), "the build you're following doesn't take at all")
contains("S32 diverged sentence closes in follow words",
    tpage.guideText:GetText(), "ITCH can't follow it until")
noOldWord("S32 diverged sentence carries no old word", tpage.guideText:GetText())
G.Unlock("talents")
resetTalents()
-- Complete, on the Legacy page (the S30 route: the live
-- build locked as its own target).
G.Unlock("legacy")
U.ToggleGuideFromBar(lpage)
contains("S32 complete sentence", lpage.guideText:GetText(), "Follow complete")
noOldWord("S32 complete sentence carries no old word", lpage.guideText:GetText())
G.Unlock("legacy")
U.RefreshAll("legacy")
-- The sweep: the old word survives in player-facing strings
-- only inside the brief's named set — the four historical
-- What's New entries and the one internal log tag — and
-- every member of the set is present.
local function literalsOf(text)
    local lits, i, n = {}, 1, #text
    while i <= n do
        local c = text:sub(i, i)
        local two = text:sub(i, i + 1)
        if two == "--" then
            if text:sub(i, i + 3) == "--[[" then
                local j = text:find("]]", i + 4, true)
                i = j and (j + 2) or (n + 1)
            else
                local j = text:find("\n", i, true)
                i = j and (j + 1) or (n + 1)
            end
        elseif c == '"' or c == "'" then
            local j, buf = i + 1, {}
            while j <= n do
                local d = text:sub(j, j)
                if d == "\\" then
                    buf[#buf + 1] = text:sub(j, j + 1)
                    j = j + 2
                elseif d == c then
                    break
                else
                    buf[#buf + 1] = d
                    j = j + 1
                end
            end
            lits[#lits + 1] = table.concat(buf)
            i = j + 1
        elseif two == "[[" then
            local j = text:find("]]", i + 2, true)
            if j then
                lits[#lits + 1] = text:sub(i + 2, j - 1)
                i = j + 2
            else
                i = n + 1
            end
        else
            i = i + 1
        end
    end
    return lits
end
local SURVIVORS = {
    ["guide-sentence"] = true,
    ["The guide sentence no longer runs into the search box. On the Legacy page a long guide sentence used to run right through the search box; it now wraps inside its own space, clear of the box, and nothing is hidden."] = true,
    ["The GAIN / LOSS heading sits at the top of its column now, centred over it, and its figures stand centred between the two summaries. The summary text lines up with the panels' own text instead of hugging the window's edge, a long guide sentence no longer runs underneath the search box, and the tabs at the top of the window are centred."] = true,
    ["The guide reads as one plain sentence that names the next point, its button says Lock or Unlock, and the level slider appears only while a guide is locked. Hovering a talent shows its name in gold, its rank, and what it does, in the same shape as the summary lines."] = true,
    ["Under the hood: ITCH's saved data — your settings, saved builds, guide and minimap button position — now lives under the addon's full name instead of the short one, so every Ideal addon's saved data is easy to tell apart. Everything you already have carries across automatically the first time this version loads. Nothing about how ITCH looks or works changes."] = true,
}
local sweepFiles = {
    "Core.lua", "Titan.lua", "Store.lua", "Log.lua", "Adapter.lua", "Model.lua", "EffectDB.lua",
    "EffectDB_Warlock.lua", "EffectDB_Legacy.lua", "Summary.lua",
    "Guide.lua", "ImportExport.lua", "UI.lua", "Minimap.lua", "FrameButtons.lua",
}
local offenders, survivorsFound = {}, 0
for _, file in ipairs(sweepFiles) do
    local fh = io.open(file, "rb")
    local text = fh and fh:read("a") or ""
    if fh then fh:close() end
    for _, lit in ipairs(literalsOf(text)) do
        if lit:lower():find("guide", 1, true) then
            if SURVIVORS[lit] then
                survivorsFound = survivorsFound + 1
            else
                offenders[#offenders + 1] = file .. ": " .. lit:sub(1, 60)
            end
        end
    end
end
check("S32 follow sweep: the old word survives only in the named set",
    #offenders == 0, table.concat(offenders, "; "))
eq("S32 follow sweep: every named survivor is present", survivorsFound, 5)
end)()

-- ===========================================================================
-- S33 — 1.0.24: the Icy Veins encoder verifies its own link
-- (FIX-1024-BRIEF.md, HQ cleared whole 2026-12-20). The
-- invariant: ITCH never emits a string ITCH refuses — by
-- construction, not by gate luck. Rows are RELATIONS — an
-- encoded string against the parser's own replay, a decoded
-- rank set against its source — except the two byte-identity
-- pins, labelled bookkeeping for the non-change claim.
;(function()
    local function sameOrder(a, b)
        if #a ~= #b then return false end
        for i = 1, #a do if a[i] ~= b[i] then return false end end
        return true
    end
    local baneID = F.warlockByName["Improved Bane of Agony"]

    -- The live-build fixture: Thaxtin's live build, 14 / 17 / 0,
    -- with its carried order verbatim — the sequence the real
    -- Icy Veins string below records (decoded at the desk
    -- against this fixture, 2026-12-20): all 17 Demonology
    -- placements before any Affliction point, its first
    -- Affliction placement Improved Bane of Agony. Constructed
    -- by direct assignment in the live read's shape, NOT
    -- through TryAddPoint, which would refuse the sequence —
    -- the same reason the order can only arrive from the
    -- client's record in the first place.
    local liveBuild = Model.NewBuild("Live", "live")
    local function setRank(build, name, rank)
        local id = F.warlockByName[name]
        build.nodes[id] = { entry = catalog.nodes[id].entries[1].entryID, rank = rank }
    end
    setRank(liveBuild, "Demonic Energies", 2)
    setRank(liveBuild, "Fel Vitality", 3)
    setRank(liveBuild, "Improved Voidwalker", 3)
    setRank(liveBuild, "Improved Health Funnel", 2)
    setRank(liveBuild, "Unholy Power", 2)
    setRank(liveBuild, "Demonic Embrace", 5)
    setRank(liveBuild, "Improved Bane of Agony", 2)
    setRank(liveBuild, "Improved Drains", 3)
    setRank(liveBuild, "Improved Life Tap", 2)
    setRank(liveBuild, "Soul Harvest", 2)
    setRank(liveBuild, "Improved Corruption", 5)
    local liveOrderNames = {
        "Demonic Energies", "Demonic Energies",
        "Fel Vitality", "Fel Vitality", "Fel Vitality",
        "Improved Voidwalker", "Improved Voidwalker", "Improved Voidwalker",
        "Improved Health Funnel", "Improved Health Funnel",
        "Unholy Power", "Unholy Power",
        "Demonic Embrace", "Demonic Embrace", "Demonic Embrace",
        "Demonic Embrace", "Demonic Embrace",
        "Improved Bane of Agony", "Improved Bane of Agony",
        "Improved Drains", "Improved Drains", "Improved Drains",
        "Improved Life Tap", "Improved Life Tap",
        "Soul Harvest", "Soul Harvest",
        "Improved Corruption", "Improved Corruption", "Improved Corruption",
        "Improved Corruption", "Improved Corruption",
    }
    for _, name in ipairs(liveOrderNames) do
        liveBuild.order[#liveBuild.order + 1] = F.warlockByName[name]
    end
    liveBuild.label = Model.AutoName(liveBuild, catalog, "Live")
    local liveSplit = Model.Split(liveBuild, catalog)
    check("S33 live-build fixture split is 14/17/0",
        liveSplit[1] == 14 and liveSplit[2] == 17 and liveSplit[3] == 0,
        liveSplit[1] .. "/" .. liveSplit[2] .. "/" .. liveSplit[3])
    local demoFirst = true
    for i = 1, 17 do
        if catalog.nodes[liveBuild.order[i]].groupIndex ~= 2 then demoFirst = false end
    end
    check("S33 live-build fixture carries its Demonology first",
        demoFirst and liveBuild.order[18] == baneID)

    -- The four real strings from the live test, as recorded.
    -- 1.0.26 re-base (FIX-1026 item 9): under the game's REAL
    -- conditions the Icy Veins string PARSES — its carried order
    -- is legal under the real thresholds, matching Thaxtin's
    -- live import. The old bench refusal was the modelled-gate
    -- artifact, exactly as the finding recorded.
    local realWow = "https://www.wowhead.com/forever/talent-calc/warlock/vkndmh20502302000000000-2052033200000000000-0000000000000000_t0"
    local realMob = "https://mobalytics.gg/wow-forever/talent-calculator?t=20502302000000000-2052033200000000000-0000000000000000"
    local realItch = "!ITCH1!TWARLOCK;26:1:2,30:1:3,31:1:3,32:1:2,33:1:2,34:1:5,45:1:2,46:1:3,47:1:2,48:1:2,50:1:5;;Live~9f86"
    local realIv = "https://www.icy-veins.com/wow-forever/warlock-talent-calculator#tc-oonnnmmmhhkkjjjjj77555004422222"
    local wowBuild, wowErr = IE.Parse(realWow, catalog)
    check("S33 real Wowhead string accepts", wowBuild ~= nil, wowErr)
    local wowSplit = wowBuild and Model.Split(wowBuild, catalog)
    check("S33 real Wowhead split is 14/17/0",
        wowSplit ~= nil and wowSplit[1] == 14 and wowSplit[2] == 17 and wowSplit[3] == 0)
    eq("S33 real strings put Bane of Agony at rank 2",
        wowBuild and Model.GetRank(wowBuild, baneID), 2)
    local mobBuild, mobErr33 = IE.Parse(realMob, catalog)
    check("S33 real Mobalytics agrees with Wowhead",
        mobBuild ~= nil and wowBuild ~= nil and buildsEqual(mobBuild, wowBuild), mobErr33)
    local itchBuild, itchErr = IE.Parse(realItch, catalog)
    check("S33 real ITCH string agrees with Wowhead",
        itchBuild ~= nil and wowBuild ~= nil and buildsEqual(itchBuild, wowBuild), itchErr)
    local rivBuild, rivErr = IE.Parse(realIv, catalog)
    check("S33 real Icy Veins string parses under real conditions",
        rivBuild ~= nil, rivErr)
    check("S33 real Icy Veins agrees with Wowhead",
        rivBuild ~= nil and wowBuild ~= nil and buildsEqual(rivBuild, wowBuild))

    -- The master row: for every build the suite can construct,
    -- the encoder's string parses back to the identical rank set.
    local function ivRoundTrip(name, build)
        local s, encErr = IE.Encode("icyveins", catalog, build)
        check("S33 " .. name .. ": icyveins encodes", s ~= nil, encErr)
        if not s then return nil end
        local back, parseErr = IE.Parse(s, catalog)
        check("S33 " .. name .. ": icyveins round-trips",
            back ~= nil and buildsEqual(back, build), parseErr)
        return back
    end
    local liveSnapshot = Model.Clone(liveBuild)
    local liveBack = ivRoundTrip("live-build fixture", liveBuild)
    -- 1.0.26 re-base: the carried order replays legal under the
    -- real thresholds (Improved Bane of Agony's row-3 condition
    -- requires 0), so verify-then-carried emits it VERBATIM and
    -- the fallback correctly never fires.
    check("S33 live-build fixture: carried order emitted verbatim",
        liveBack ~= nil and sameOrder(liveBack.order, liveBuild.order))
    check("S33 encoder leaves the build untouched",
        buildsEqual(liveBuild, liveSnapshot) and sameOrder(liveBuild.order, liveSnapshot.order))
    ivRoundTrip("S8 sandbox build", src)
    ivRoundTrip("committed scenario build", live)
    if wowBuild then ivRoundTrip("Wowhead import product", wowBuild) end
    if mobBuild then ivRoundTrip("Mobalytics import product", mobBuild) end
    if itchBuild then ivRoundTrip("ITCH import product", itchBuild) end

    -- A deep talent behind a REAL gate (1.0.26 re-base): Soul
    -- Siphon (Affliction row 5) requires 6 points spent in
    -- Affliction. Refused before, placeable once met.
    local deep = Model.NewBuild("Deep", "sandbox")
    local siphonID = F.warlockByName["Soul Siphon"]
    local earlyOK, earlyReason = Model.TryAddPoint(catalog, deep, siphonID)
    check("S33 deep talent refused before its real gate", not earlyOK)
    contains("S33 deep refusal names the real need", earlyReason,
        "needs 6 points spent in Affliction")
    addN(deep, "Improved Corruption", 5)
    addN(deep, "Improved Life Tap", 2)
    local deepOK, deepReason = Model.TryAddPoint(catalog, deep, siphonID)
    check("S33 deep talent placeable once its gate is met", deepOK, deepReason)
    Model.TryAddPoint(catalog, deep, siphonID)
    ivRoundTrip("single deep talent with its gate points", deep)

    -- A carried order scrambled into illegality over an
    -- unchanged rank set (1.0.26 re-base): Wrack — Affliction
    -- row 7, real gate 16, parent Siphon Life — moved to the
    -- front of a build that legally holds it, where the replay
    -- must refuse it and the encoder derive a legal sequence.
    -- (The old Bane-of-Agony scramble is legal under the real
    -- conditions and proves nothing now.)
    local wrackBuild = Model.NewBuild("Wrack build", "sandbox")
    local affIDs = {}
    for _, nodeID in ipairs(catalog.nodeOrder) do
        if catalog.nodes[nodeID].groupIndex == 1 then
            affIDs[#affIDs + 1] = nodeID
        end
    end
    local wProgress = true
    while wProgress do
        wProgress = false
        for _, nodeID in ipairs(affIDs) do
            if Model.GetRank(wrackBuild, nodeID) < catalog.nodes[nodeID].maxRanks then
                if Model.TryAddPoint(catalog, wrackBuild, nodeID) then
                    wProgress = true
                end
            end
        end
    end
    local wrackID3 = F.warlockByName["Wrack"]
    check("S33 wrack build holds the capstone",
        Model.GetRank(wrackBuild, wrackID3) == 1)
    local scrambled = Model.Clone(wrackBuild)
    local rest = {}
    for _, id in ipairs(wrackBuild.order) do
        if id ~= wrackID3 then rest[#rest + 1] = id end
    end
    scrambled.order = { wrackID3 }
    for _, id in ipairs(rest) do scrambled.order[#scrambled.order + 1] = id end
    local scrBack = ivRoundTrip("scrambled carried order", scrambled)
    check("S33 scrambled order: the emitted sequence is legal at its head",
        scrBack ~= nil and scrBack.order[1] ~= wrackID3)

    -- A partial carried order — fewer placements than points —
    -- which the verify step must catch and derive past.
    local partial = Model.Clone(src)
    partial.order = { src.order[1], src.order[2], src.order[3] }
    local partBack = ivRoundTrip("partial carried order", partial)
    eq("S33 partial order: the emitted sequence carries every point",
        partBack and #partBack.order, Model.PointsPlaced(src))

    -- Byte identity (pins, bookkeeping for the non-change
    -- claim): golden Icy Veins strings recorded from the
    -- PRE-fix encoder for two builds that round-trip today.
    -- The post-fix encoder reproduces them exactly — legal
    -- carried orders are emitted verbatim.
    eq("S33 pin: S8 sandbox Icy Veins string unchanged",
        IE.Encode("icyveins", catalog, src),
        "https://www.icy-veins.com/wow-forever/warlock-talent-calculator#tc-00111112222233hhjjjjjiii")
    if wowBuild then
        -- 1.0.26 re-pin: the byte string moves because the
        -- Wowhead import's carried order now replays legal under
        -- the real thresholds and is emitted verbatim, where the
        -- modelled gates forced DeriveOrder to re-sequence it.
        eq("S33 pin: Wowhead import Icy Veins string (real-gate re-pin)",
            IE.Encode("icyveins", catalog, wowBuild),
            "https://www.icy-veins.com/wow-forever/warlock-talent-calculator#tc-02457hjkmno02457hjkmno25jmn2j2j")
    end

    -- The decline branches: an unplaceable rank set and the
    -- zero-point build both get the can't-place error, never a
    -- string ITCH would refuse.
    local wrackAlone = Model.NewBuild("W", "sandbox")
    local wrackID2 = F.warlockByName["Wrack"]
    wrackAlone.nodes[wrackID2] = { entry = catalog.nodes[wrackID2].entries[1].entryID, rank = 1 }
    wrackAlone.order = { wrackID2 }
    local uStr, uErr = IE.Encode("icyveins", catalog, wrackAlone)
    check("S33 unplaceable set declines", uStr == nil, uStr)
    contains("S33 unplaceable decline reason", uErr, "can't be placed in any legal order")
    local emptyStr, emptyErr = IE.Encode("icyveins", catalog, Model.NewBuild("Empty", "sandbox"))
    check("S33 empty build declines rather than emit", emptyStr == nil, emptyStr)
    contains("S33 empty decline reason", emptyErr, "can't be placed in any legal order")
end)()

-- ===========================================================================
-- S34 — 1.0.25: the FIX-1025 round (HQ cleared whole
-- 2026-12-20; §1d struck, nine items standing). One block per
-- item, asserting the brief's bench rows as RELATIONS read
-- off the built window — seats against the stack, the tick
-- against the Auto button, the marker against the tile —
-- never copied constants where a relation exists. The
-- standing rows this round re-pinned or retired are named
-- where they stand (S20, S23, S24, S26, S27, S29, S30,
-- S32); this section is the items' own proof.
-- ===========================================================================
;(function()
local U = ITCH.UI
local M = ITCH.Model
local G = ITCH.Guide
local Store = ITCH.Store
local tpage = U.pages.talents
local lpage = U.pages.legacy
local pframe = U.popupTitle:GetParent()

local function stripCodes(t)
    return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function tipTextOf(btn)
    btn:FireScript("OnEnter")
    local parts = {}
    if U.nodeTip then
        for _, c in ipairs(U.nodeTip.children) do
            if c.kind == "FontString" and c:IsShown() then
                local t = c:GetText()
                if t and t ~= "" then parts[#parts + 1] = t end
            end
        end
    end
    btn:FireScript("OnLeave")
    return table.concat(parts, "\n")
end
local function pointOf(w)
    local p = (w and w.points and w.points[1]) or {}
    return p
end

-- ---------- §1a: the popup stack (the seats S32(d) asserts;
-- here: Legacy's export, Load's fitted rows, the note's jobs)
U.OpenExport(lpage.left)
local shownFormats = {}
local ebLeg
for i = #pframe.children, 1, -1 do
    local c = pframe.children[i]
    if c.kind == "EditBox" and not ebLeg then ebLeg = c end
    if c.kind == "Button" and c:IsShown() and c._label then
        local t = c._label:GetText()
        if t == "Wowhead" or t == "Icy Veins" or t == "Mobalytics"
            or t == "Game string" or t == "ITCH string" then
            shownFormats[#shownFormats + 1] = t
        end
    end
end
eq("S34 §1a legacy export offers the one format", #shownFormats, 1)
eq("S34 §1a legacy export's format is the ITCH string",
    shownFormats[1], "ITCH string")
eq("S34 §1a legacy export box at its seat",
    ebLeg and select(5, ebLeg:GetPoint(1)), -120)
eq("S34 §1a legacy export block carries the brief's text",
    U.popupBlock:GetText(),
    "This is this panel's build, written out so you can share it or keep it.\n\nWowhead — a link that opens this build on that site.\nIcy Veins — a link that opens this build on that site.\nMobalytics — a link that opens this build on that site.\nGame string — the game's own format, the one the game's screens use.\nITCH string — ITCH's own, and it carries the build's name with it.\n\nPick a format, copy the whole text, and paste it where you want it: into a browser to see the build, into a note to keep it, or into ITCH's Import box — on any character — to bring the build back in.")
-- Load fitted to its rows: two fresh saves, the note 10
-- under the LAST row, the frame fitted to the note.
local classKey = tpage.left.catalog.classFile
local b34 = M.NewBuild("S34 seed", "sandbox")
addN(b34, "Improved Corruption", 5)
addN(b34, "Improved Life Tap", 2)
addN(b34, "Improved Drains", 3)
addN(b34, "Demonic Energies", 2)
Store.SaveBuild("talents", classKey, "S34 One", b34)
Store.SaveBuild("talents", classKey, "S34 Two", b34)
U.OpenLoad(tpage.right)
local lastLoadBtn
for i = #pframe.children, 1, -1 do
    local c = pframe.children[i]
    if c.kind == "Button" and c:IsShown() and c._label
        and c._label:GetText() == "Load" then
        lastLoadBtn = c
        break
    end
end
check("S34 §1a load rows stand", lastLoadBtn ~= nil)
if lastLoadBtn then
    eq("S34 §1a load note seats 10 under the last row",
        U.popupNote:GetRect().top - lastLoadBtn:GetRect().bottom, 10)
end
eq("S34 §1a load frame fitted to its stack", pframe:GetHeight(),
    (U.popupNote:GetRect().bottom - pframe:GetRect().top) + 12)
pframe:Hide()

-- ---------- §1b: the minimap tick in the guide bar ----------
for _, pg in ipairs({ tpage, lpage }) do
    local tick = pg.minimapTick
    local auto = pg.autoBtn
    check("S34 §1b " .. pg.kind .. " tick's parent is the guide bar",
        tick ~= nil and tick:GetParent() == pg.guideBar)
    local tp = pointOf(tick)
    check("S34 §1b " .. pg.kind .. " tick anchors to Auto's right edge",
        tp.point == "TOPLEFT" and tp.rel == auto
        and tp.relPoint == "TOPRIGHT" and tp.x == 8 and tp.y == 1)
    local tr, ar = tick:GetRect(), auto:GetRect()
    eq("S34 §1b " .. pg.kind .. " tick stands 8 right of Auto",
        tr.left - ar.right, 8)
    eq("S34 §1b " .. pg.kind .. " tick top relation to Auto",
        tr.top, ar.top - 1)
    local lp2 = pointOf(pg.minimapTickLabel)
    check("S34 §1b " .. pg.kind .. " tick label keeps its relation",
        lp2.point == "TOPLEFT" and lp2.rel == tick
        and lp2.relPoint == "TOPRIGHT" and lp2.x == 2 and lp2.y == -4)
    eq("S34 §1b " .. pg.kind .. " tick label text",
        pg.minimapTickLabel:GetText(), "Show the minimap button")
    eq("S34 §1b " .. pg.kind .. " tick label font",
        pg.minimapTickLabel.template, "GameFontNormalSmall")
end
-- One key, two controls: a click writes the key and applies
-- visibility; a page shown re-syncs its tick from the key.
-- The button handle is this instance's own (Minimap.Create
-- returns it): the suite loads the addon more than once and
-- the ITCHMinimapButton global belongs to whichever instance
-- created one last, so the global is not this instance's
-- button.
local mBtn34 = ITCH.Minimap.Create()
Store.SetSetting("showMinimapButton", true)
ITCH.Minimap.ApplyVisibility()
tpage.minimapTick:SetChecked(false)
tpage.minimapTick:FireScript("OnClick")
eq("S34 §1b tick click writes the one key",
    Store.GetSetting("showMinimapButton"), false)
check("S34 §1b tick click hides the minimap button",
    not mBtn34:IsShown())
tpage.minimapTick:SetChecked(true)
tpage.minimapTick:FireScript("OnClick")
eq("S34 §1b tick click restores the key",
    Store.GetSetting("showMinimapButton"), true)
check("S34 §1b tick click shows the minimap button",
    mBtn34:IsShown())
Store.SetSetting("showMinimapButton", true)
lpage.minimapTick:SetChecked(false)
U.ShowPage("legacy")
check("S34 §1b a page's tick re-syncs when its page is shown",
    lpage.minimapTick:GetChecked() == true)
U.ShowPage("talents")

-- ---------- §1c: the house X on all four popups ----------
local mainX
for _, c in ipairs(U.frame.children) do
    if c.template == "UIPanelCloseButton" then mainX = c break end
end
check("S34 §1c the main window's X is found", mainX ~= nil)
local mainXP = pointOf(mainX)
eq("S34 §1c main X seat relation",
    mainXP.x, U.frame:GetWidth() - 34)
eq("S34 §1c main X drop", mainXP.y, -6)
for _, open in ipairs({ "OpenImport", "OpenExport", "OpenSave", "OpenLoad" }) do
    U[open](tpage.right)
    local x = U.popupCloseX
    check("S34 §1c " .. open .. ": the X is the popup's child",
        x ~= nil and x:GetParent() == pframe)
    local xp = pointOf(x)
    check("S34 §1c " .. open .. ": the X wears the main X's seat relation",
        xp.point == "TOPLEFT" and xp.rel == pframe
        and xp.relPoint == "TOPLEFT"
        and xp.x == pframe:GetWidth() - 34 and xp.y == -6)
    local labelledClose = false
    for _, c in ipairs(pframe.children) do
        if c.kind == "Button" and c._label
            and c._label:GetText() == "Close" then
            labelledClose = true
        end
    end
    check("S34 §1c " .. open .. ": no Close-labelled button stands",
        not labelledClose)
    check("S34 §1c " .. open .. ": the frame stands shown",
        pframe:IsShown())
    x:FireScript("OnClick")
    check("S34 §1c " .. open .. ": the X hides the frame",
        not pframe:IsShown())
end

-- ---------- §1e: the doubled tail ----------
local split34 = M.Split(b34, catalog)
check("S34 §1e seed build splits 10 / 2 / 0",
    split34[1] == 10 and split34[2] == 2 and split34[3] == 0,
    split34[1] .. "/" .. split34[2] .. "/" .. split34[3])
local suggested = M.AutoName(b34, catalog, "testing")
eq("S34 §1e the suggested name is the premise",
    suggested, "testing — Affliction — 10/2/0")
tpage.right.catalog = catalog
Store.SaveBuild("talents", classKey, suggested, b34)
U.LoadSaveInto(tpage.right, suggested, false)
local plainSug = stripCodes(tpage.right.titleLabel:GetText())
eq("S34 §1e header under the suggested name is the name, once",
    plainSug, suggested)
eq("S34 §1e the tail stands exactly once",
    select(2, plainSug:gsub(" — Affliction — ", "")), 1)
Store.SaveBuild("talents", classKey, "testing", b34)
U.LoadSaveInto(tpage.right, "testing", false)
eq("S34 §1e bare name gains the tail in the header",
    stripCodes(tpage.right.titleLabel:GetText()),
    "testing — Affliction — 10/2/0")
Store.SaveBuild("talents", classKey, "testing — Demonology — 14/17/0", b34)
U.LoadSaveInto(tpage.right, "testing — Demonology — 14/17/0", false)
eq("S34 §1e another build's tail stands whole and gains the true one",
    stripCodes(tpage.right.titleLabel:GetText()),
    "testing — Demonology — 14/17/0 — Affliction — 10/2/0")
local b34e = M.Clone(b34)
addN(b34e, "Soul Harvest", 1)
Store.SaveBuild("talents", classKey, suggested, b34e)
U.LoadSaveInto(tpage.right, suggested, false)
eq("S34 §1e an edited save gains its new tail after its stored name",
    stripCodes(tpage.right.titleLabel:GetText()),
    suggested .. " — Affliction — 11/2/0")
local listed = Store.ListSaves("talents", classKey)
local stillThere = false
for _, n in ipairs(listed) do if n == suggested then stillThere = true end end
check("S34 §1e the stored name itself is never rewritten", stillThere)
Store.DeleteSave("talents", classKey, suggested)
Store.DeleteSave("talents", classKey, "testing")
Store.DeleteSave("talents", classKey, "testing — Demonology — 14/17/0")
Store.DeleteSave("talents", classKey, "S34 One")
Store.DeleteSave("talents", classKey, "S34 Two")

-- ---------- §1f: Follow everywhere ----------
eq("S34 §1f follow button tooltip", tipTextOf(tpage.lockBtn),
    "Follow a build as you level, or unfollow it.")
eq("S34 §1f auto button tooltip", tipTextOf(tpage.autoBtn),
    "Auto On sets a build to follow by itself and keeps pointing to the next talent. Auto Off never unfollows.")
Store.SaveBuild("talents", classKey, "S34 Follow", b34)
U.LoadSaveInto(tpage.right, "S34 Follow", true)
eq("S34 §1f load-as-follow status",
    tpage.right.status, "Save \"S34 Follow\" set as the build to follow.")
G.Unlock("talents")
U.OpenLoad(tpage.right)
eq("S34 §1f load window's note", U.popupNote:GetText(),
    "Load puts the build in this panel. Follow sets it as the build to follow instead.")
pframe:Hide()
Store.DeleteSave("talents", classKey, "S34 Follow")
U.ShowPage("about")
-- 1.0.26 re-pin: About no longer describes the addon itself
-- (SOP §9), so the follow-words row becomes the shape row —
-- one-liner present, own-description absent.
contains("S34 §1f about carries the one-liner",
    U.aboutPage.box.text:GetText(), "Got Talent? We've got the answers!")
check("S34 §1f about describes nothing of itself",
    U.aboutPage.box.text:GetText():find("follow a build as you level", 1, true) == nil)
check("S34 §1f about text carries no old wording",
    not U.aboutPage.box.text:GetText():find("lock a build", 1, true))
U.ShowPage("talents")
-- The sweep: no player-facing string in the payload names
-- the feature with the old word, outside the named
-- survivors — three historical What's New entries and the
-- one talent whose game name carries it. (The scanner is
-- S32(e)'s, copied: it was local to that section.)
local function literalsOf(text)
    local lits, i, n = {}, 1, #text
    while i <= n do
        local c = text:sub(i, i)
        local two = text:sub(i, i + 1)
        if two == "--" then
            if text:sub(i, i + 3) == "--[[" then
                local j = text:find("]]", i + 4, true)
                i = j and (j + 2) or (n + 1)
            else
                local j = text:find("\n", i, true)
                i = j and (j + 1) or (n + 1)
            end
        elseif c == '"' or c == "'" then
            local j, buf = i + 1, {}
            while j <= n do
                local d = text:sub(j, j)
                if d == "\\" then
                    buf[#buf + 1] = text:sub(j, j + 1)
                    j = j + 2
                elseif d == c then
                    break
                else
                    buf[#buf + 1] = d
                    j = j + 1
                end
            end
            lits[#lits + 1] = table.concat(buf)
            i = j + 1
        elseif two == "[[" then
            local j = text:find("]]", i + 2, true)
            if j then
                lits[#lits + 1] = text:sub(i + 2, j - 1)
                i = j + 2
            else
                i = n + 1
            end
        else
            i = i + 1
        end
    end
    return lits
end
local LOCK_SURVIVORS = {
    ["Following a build is called following now, everywhere — the old word is gone from ITCH's sentences, buttons and notes. Lock a build and ITCH points to the next talent that build takes as you level."] = true,
    ["The guide reads as one plain sentence that names the next point, its button says Lock or Unlock, and the level slider appears only while a guide is locked. Hovering a talent shows its name in gold, its rank, and what it does, in the same shape as the summary lines."] = true,
    ["Lock a build to follow and ITCH shows your progress toward it and points to the next talent; a level slider shows which of its talents a character of a given level would have reached."] = true,
    ["Reduces the cooldown of your Felhunter's Spell Lock by %d sec."] = true,
}
local function hasLockWord(lit)
    for run in lit:lower():gmatch("[%a]+") do
        if run == "lock" or run == "locks" or run == "locked"
            or run == "locking" or run == "unlock"
            or run == "unlocks" or run == "unlocked" then
            return true
        end
    end
    return false
end
local sweepFiles = {
    "Core.lua", "Titan.lua", "Store.lua", "Log.lua", "Adapter.lua", "Model.lua", "EffectDB.lua",
    "EffectDB_Warlock.lua", "EffectDB_Legacy.lua", "Summary.lua",
    "Guide.lua", "ImportExport.lua", "UI.lua", "Minimap.lua", "FrameButtons.lua",
}
local offenders, survivorsFound = {}, 0
for _, file in ipairs(sweepFiles) do
    local fh = io.open(file, "rb")
    local text = fh and fh:read("a") or ""
    if fh then fh:close() end
    for _, lit in ipairs(literalsOf(text)) do
        if hasLockWord(lit) then
            if LOCK_SURVIVORS[lit] then
                survivorsFound = survivorsFound + 1
            else
                offenders[#offenders + 1] = file .. ": " .. lit:sub(1, 60)
            end
        end
    end
end
eq("S34 §1f sweep finds no site outside the survivors",
    #offenders, 0, table.concat(offenders, " | "))
eq("S34 §1f sweep finds every survivor", survivorsFound, 4)

-- ---------- §1g: the seat rule ----------
local liveSeat = M.NewBuild("Live", "live")
tpage.right:SetBuild(liveSeat)
eq("S34 §1g a live seating converts at the right panel's seat",
    tpage.right.build.source, "sandbox")
eq("S34 §1g the conversion wears the startup label",
    tpage.right.build.label, "Sandbox — copy of your live build")
check("S34 §1g the converted copy is editable",
    tpage.right:IsEditable())
local liveLegacySeat = M.NewBuild("Live Legacy", "live")
lpage.right:SetBuild(liveLegacySeat)
eq("S34 §1g the legacy conversion wears its startup label",
    lpage.right.build.label, "Sandbox — copy of your live Legacy")
tpage.left:SetBuild(M.NewBuild("Live", "live"))
eq("S34 §1g the left panel's seatings are untouched",
    tpage.left.build.source, "live")
local savedSeat = M.NewBuild("My Save", "saved")
tpage.right:SetBuild(savedSeat)
check("S34 §1g a save keeps its identity at the seat",
    tpage.right.build.source == "saved"
    and tpage.right.build.label == "My Save")
local impSeat = M.NewBuild("Imported — x", "imported")
tpage.right:SetBuild(impSeat)
check("S34 §1g an import keeps its identity at the seat",
    tpage.right.build.source == "imported"
    and tpage.right.build.label == "Imported — x")
-- Clicks: the right panel's click is an edit attempt; the
-- left's refusal stands.
U.LoadLiveInto(tpage.left)
local convCopy = M.Clone(tpage.left.build)
tpage.right.catalog = catalog
tpage.right:SetBuild(convCopy)
local isbNode = catalog.nodes[F.warlockByName["Improved Shadow Bolt"]]
local rankBefore = M.GetRank(tpage.right.build, isbNode.ID)
tpage.right:OnTileClick(isbNode, "LeftButton")
check("S34 §1g a right-panel click is judged by the edit rules",
    M.GetRank(tpage.right.build, isbNode.ID) == rankBefore + 1
    and tpage.right.status
        ~= "That panel holds your live build — copy it to the other panel to plan changes.",
    tpage.right.status)
local leftRankBefore = M.GetRank(tpage.left.build, isbNode.ID)
tpage.left:OnTileClick(isbNode, "LeftButton")
eq("S34 §1g the left panel's refusal stands",
    tpage.left.status,
    "That panel holds your live build — copy it to the other panel to plan changes.")
eq("S34 §1g the left panel's build is unedited",
    M.GetRank(tpage.left.build, isbNode.ID), leftRankBefore)
-- Copy across, under the rule: the copy of the live build
-- lands as the sandbox copy, points whole.
tpage.right:SetBuild(M.NewBuild("Empty", "sandbox"))
tpage.left.copyBtn:FireScript("OnClick")
eq("S34 §1g copy across lands as the sandbox copy",
    tpage.right.build.label, "Sandbox — copy of your live build")
eq("S34 §1g copy across carries the points whole",
    M.PointsPlaced(tpage.right.build), M.PointsPlaced(tpage.left.build))
-- The follow target is not a seating: locking the live
-- build itself, then seating around it, leaves the target
-- whole — the follow reads complete against it.
G.Lock("talents", tpage.left.build, "S34 live target")
tpage.right:SetBuild(M.Clone(tpage.left.build))
local tgt = G.Target("talents")
check("S34 §1g the follow target is never converted",
    tgt ~= nil and M.PointsPlaced(tgt) == M.PointsPlaced(tpage.left.build))
U.RefreshAll("talents")
contains("S34 §1g the follow still reads against the live build",
    tpage.guideText:GetText(), "Follow complete")
G.Unlock("talents")
U.RefreshAll("talents")

-- ---------- §1h: the next-point marker is the game's glow ----------
local guideBuild = M.Clone(tpage.left.build)
guideBuild.source = "sandbox"
do
    local added, progress = 0, true
    while added < 5 and progress do
        progress = false
        for _, nodeID in ipairs(catalog.nodeOrder) do
            if added >= 5 then break end
            if catalog.nodes[nodeID].groupIndex == 1
                and M.TryAddPoint(catalog, guideBuild, nodeID) then
                added = added + 1
                progress = true
            end
        end
    end
end
G.Lock("talents", guideBuild, "S34 follow build")
U.RefreshAll("talents")
local marked, markedCount, unmarked = nil, 0, nil
for _, tile in pairs(tpage.left.tiles) do
    if tile.highlight:IsShown() then
        marked = tile
        markedCount = markedCount + 1
    elseif not unmarked then
        unmarked = tile
    end
end
eq("S34 §1h exactly one tile wears the marker", markedCount, 1)
check("S34 §1h a marked tile stands", marked ~= nil)
if marked then
    local hl = marked.highlight
    eq("S34 §1h marker atlas is the search badge's (1.0.26 re-pin: the glow atlas does not exist on this client)",
        hl.atlasName, "talents-search-match")
    eq("S34 §1h marker pulse wears the ADD blend",
        marked.highlightPulseTex and marked.highlightPulseTex.blendMode, "ADD")
    check("S34 §1h marker is no stretched file texture",
        hl.texturePath == nil)
    check("S34 §1h marker does not blanket the tile",
        hl.allPoints ~= true)
    -- Corner badge (1.0.26): centre on the tile's TOP-LEFT
    -- corner — opposite the search badge's top-right, so the
    -- two marks read as two when both show.
    local hp = (hl.points and hl.points[1]) or {}
    check("S34 §1h marker seats on the tile's top-left corner",
        hp.point == "CENTER" and hp.rel == marked
        and hp.relPoint == "TOPLEFT" and hp.x == 0 and hp.y == 0)
    eq("S34 §1h marker badge size", hl:GetWidth(), 28)
    check("S34 §1h marker draws under the rank text",
        (hl.drawSubLevel or 0) < (marked.rankText.drawSubLevel or 0),
        "marker " .. tostring(hl.drawSubLevel)
        .. " vs rank " .. tostring(marked.rankText.drawSubLevel))
    local pulse = marked.highlightPulse
    check("S34 §1h the pulse is playing on the marked tile",
        pulse ~= nil and pulse.playing == true)
    if pulse then
        eq("S34 §1h the pulse repeats", pulse.looping, "REPEAT")
        eq("S34 §1h the pulse has its two fades", #pulse.animations, 2)
        local a1, a2 = pulse.animations[1], pulse.animations[2]
        check("S34 §1h the pulse is the search badge's register",
            a1 ~= nil and a2 ~= nil
            and a1.fromAlpha == 0 and a1.toAlpha == 0.5
            and a1.duration == 1 and a1.order == 1
            and a2.fromAlpha == 0.5 and a2.toAlpha == 0
            and a2.duration == 1 and a2.order == 2)
    end
end
if unmarked then
    check("S34 §1h an unmarked tile's marker sleeps",
        not unmarked.highlight:IsShown()
        and not (unmarked.highlightPulse
            and unmarked.highlightPulse.playing))
end
G.Unlock("talents")
U.RefreshAll("talents")
U.RefreshAll("legacy")
local anyLegacyTile
for _, tile in pairs(lpage.left.tiles) do anyLegacyTile = tile break end
check("S34 §1h legacy tiles are built through the same construction",
    anyLegacyTile ~= nil
    and anyLegacyTile.highlight.atlasName == "talents-search-match"
    and anyLegacyTile.highlightPulseTex.blendMode == "ADD")

-- ---------- §1i: the panel button stacks ----------
local stacks = {
    left = { "copyBtn", "exportBtn", "saveBtn" },
    right = { "clearBtn", "undoBtn", "importBtn", "exportBtn",
        "saveBtn", "loadBtn" },
}
local gone = {
    left = { "liveBtn", "clearBtn", "undoBtn", "moreBtn",
        "importBtn", "loadBtn" },
    right = { "liveBtn", "copyBtn", "moreBtn" },
}
for _, pg in ipairs({ tpage, lpage }) do
    for _, side in ipairs({ "left", "right" }) do
        local p = pg[side]
        local present = true
        for _, f in ipairs(stacks[side]) do
            if p[f] == nil then present = false end
        end
        check("S34 §1i " .. pg.kind .. " " .. side
            .. " stack stands whole", present)
        local absent = true
        for _, f in ipairs(gone[side]) do
            if p[f] ~= nil then absent = false end
        end
        check("S34 §1i " .. pg.kind .. " " .. side
            .. " removed buttons are gone", absent)
        -- Order down the column, and the centring relation:
        -- the margin above the first button equals the margin
        -- below the last, both read off the built buttons.
        local first = p[stacks[side][1]]
        local last = p[stacks[side][#stacks[side]]]
        local descending = true
        local prevY
        for _, f in ipairs(stacks[side]) do
            local y = pointOf(p[f]).y
            if prevY and not (y < prevY) then descending = false end
            prevY = y
        end
        check("S34 §1i " .. pg.kind .. " " .. side
            .. " stack stands in its order", descending)
        eq("S34 §1i " .. pg.kind .. " " .. side
            .. " stack is vertically centred",
            -pointOf(first).y,
            U.PANEL_H + pointOf(last).y - 22)
    end
end
check("S34 §1i the More construction is gone whole",
    U.moreMenu == nil and U.ToggleMoreMenu == nil
    and U.HideMoreMenu == nil)
-- Bindings: every opener button opens its own popup for its
-- own panel.
local binds = {
    { tpage.right.importBtn, "Import a build into the right panel" },
    { tpage.right.exportBtn, "Export the right panel's build" },
    { tpage.right.saveBtn, "Save the right panel's build" },
    { tpage.right.loadBtn, "Load a saved build into the right panel" },
    { tpage.left.exportBtn, "Export the left panel's build" },
    { tpage.left.saveBtn, "Save the left panel's build" },
}
for _, b in ipairs(binds) do
    b[1]:FireScript("OnClick")
    eq("S34 §1i binding opens its popup: " .. b[2],
        U.popupTitle:GetText(), b[2])
    pframe:Hide()
end
-- Tooltips: the brief's words on every stack button.
local tips = {
    { tpage.left.copyBtn, "Copy your live build into the right panel, as a sandbox copy you can plan in." },
    { tpage.left.exportBtn, "Write your live build out to share or keep." },
    { tpage.left.saveBtn, "Save your live build under a name." },
    { tpage.right.clearBtn, "Empty this panel. Undo brings the build back." },
    { tpage.right.undoBtn, "Take back the last change in this panel." },
    { tpage.right.importBtn, "Bring a build into this panel from a link or string." },
    { tpage.right.exportBtn, "Write this panel's build out to share or keep." },
    { tpage.right.saveBtn, "Save this panel's build under a name." },
    { tpage.right.loadBtn, "Load a saved build into this panel." },
    { lpage.left.copyBtn, "Copy your live build into the right panel, as a sandbox copy you can plan in." },
    { lpage.right.loadBtn, "Load a saved build into this panel." },
}
for _, t in ipairs(tips) do
    eq("S34 §1i tooltip: " .. t[2]:sub(1, 32), tipTextOf(t[1]), t[2])
end
eq("S34 §1i the left Copy keeps its arrow",
    tpage.left.copyBtn:GetText(), "Copy >")

-- ---------- §1j: the explanation line ----------
local EXPLAIN = "Follow keeps one build as your target, and ITCH marks where its next point goes. Auto picks that target for you, from the build in front of you."
for _, pg in ipairs({ tpage, lpage }) do
    local ex = pg.guideExplain
    check("S34 §1j " .. pg.kind .. " line stands in the guide bar",
        ex ~= nil and ex:GetParent() == pg.guideBar)
    eq("S34 §1j " .. pg.kind .. " line is the brief's text",
        ex and ex:GetText(), EXPLAIN)
    eq("S34 §1j " .. pg.kind .. " line font",
        ex and ex.template, "GameFontNormal")
    eq("S34 §1j " .. pg.kind .. " line spans the bar's width",
        ex and ex:GetWidth(), pg.guideBar:GetWidth())
    local oneLine = pg.frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    oneLine:SetWidth(ex:GetWidth())
    oneLine:SetText("x")
    eq("S34 §1j " .. pg.kind .. " line stands on one line",
        ex:GetStringHeight(), oneLine:GetStringHeight())
    oneLine:Hide()
    eq("S34 §1j " .. pg.kind .. " bar grew by the line plus its gap",
        pg.guideBar:GetHeight() - 66, ex:GetStringHeight() + 4)
    local barP = pointOf(pg.guideBar)
    local panP = pointOf(pg.left.frame)
    eq("S34 §1j " .. pg.kind .. " panels seat off the bar's bottom",
        panP.y, barP.y - pg.guideBar:GetHeight() - 6)
end
U.SetBandExpanded(tpage, false)
local growth = tpage.guideExplain:GetStringHeight() + 4
eq("S34 §1j the standing band yields the growth",
    tpage.bandBox.scroll:GetHeight(), U.BAND_H - growth)
eq("S34 §1j the band's bottom does not move",
    tpage.frame:GetRect().bottom
        - tpage.bandBox.scroll:GetRect().bottom, 28)
-- Static: the line is no follow state's business.
local beforeText = tpage.guideExplain:GetText()
G.Lock("talents", guideBuild, "S34 static check")
U.RefreshAll("talents")
check("S34 §1j the line stands in the locked state",
    tpage.guideExplain:IsShown()
    and tpage.guideExplain:GetText() == beforeText)
G.Unlock("talents")
U.RefreshAll("talents")
check("S34 §1j the line stands in the unlocked state",
    tpage.guideExplain:IsShown()
    and tpage.guideExplain:GetText() == beforeText)
end)()

-- ===========================================================================

-- ===========================================================================
-- S35 — 1.0.26: the FIX-1026 fix round (HQ cleared; rulings applied
-- exactly). One block per item, relations over copied constants.
-- ===========================================================================
;(function()
local U = ITCH.UI
local T = ITCH.Titan
local tpage = U.pages.talents
local lpage = U.pages.legacy

-- Item 1: slider group clear of the tick label, both tabs.
for _, pg in ipairs({ tpage, lpage }) do
    check("S35 item1 " .. pg.kind .. " tick label carries its width",
        pg.minimapTickLabel:GetWidth() > 0)
end
local tickRect = tpage.minimapTickLabel:GetRect()
local capRect = tpage.levelCaption:GetRect()
check("S35 item1 caption clear of tick label",
    capRect.left >= tickRect.right,
    "caption left " .. capRect.left .. " vs label right " .. tickRect.right)
check("S35 item1 slider group follows the caption",
    tpage.levelMinus:GetRect().left >= capRect.right
    and tpage.levelSlider:GetRect().left >= tpage.levelMinus:GetRect().right
    and tpage.levelPlus:GetRect().left >= tpage.levelSlider:GetRect().right)
check("S35 item1 legacy page has no level slider", lpage.levelCaption == nil)

-- Item 2: marker and search badge on opposite corners.
local anyTile
for _, tile in pairs(tpage.left.tiles) do anyTile = tile break end
check("S35 item2 marker/search corners differ",
    anyTile ~= nil
    and anyTile.highlight.points[1].relPoint == "TOPLEFT"
    and anyTile.searchBadge.points[1].relPoint == "TOPRIGHT"
    and anyTile.highlight.atlasName == anyTile.searchBadge.atlasName)

-- Item 3 + 10: dead-surface sweep over payload literals and the
-- .toc (comments skipped by the same scanner shape as S31).
local payloadFiles = {
    "Core.lua", "Titan.lua", "Store.lua", "Log.lua", "Adapter.lua",
    "Model.lua", "EffectDB.lua", "EffectDB_Warlock.lua",
    "EffectDB_Legacy.lua", "Summary.lua", "Guide.lua",
    "ImportExport.lua", "UI.lua", "Minimap.lua", "FrameButtons.lua",
}
local deadStrings = {
    "press Live", "greenglow", "Author: Thaxtin",
    "See what a build does — and what you'd gain or lose by changing it.",
    "See what a talent or Legacy build actually does",
    "Click: open the addon window.", "Drag: move this button",
    "ITCH Titan settings", "Titan Panel settings (ITCH's page)",
    "Left click does", "Right click does", "Middle click does",
    "Questions or bugs: leave a comment",
    "Lightweight buff, weapon-enchant",
    "Your gold, day by day",
}
local deadFound = {}
for _, file in ipairs(payloadFiles) do
    local fh = io.open(file, "rb")
    local text = fh and fh:read("a") or ""
    if fh then fh:close() end
    -- strip comment lines (the sweep judges player-facing text)
    local code = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if not line:match("^%s*%-%-") then code[#code + 1] = line end
    end
    local joined = table.concat(code, "\n")
    for _, dead in ipairs(deadStrings) do
        if joined:find(dead, 1, true) then
            deadFound[#deadFound + 1] = file .. ": " .. dead
        end
    end
end
check("S35 item3 no dead surface reappears", #deadFound == 0,
    table.concat(deadFound, "; "))
local tocFh = io.open("IdealTalentComparisonHelper.toc", "r")
local tocText = tocFh and tocFh:read("a") or ""
if tocFh then tocFh:close() end
contains("S35 item10 toc Notes carries the hook verbatim", tocText,
    "## Notes: Got Talent? We've got the answers!")
contains("S35 item10 toc version", tocText, "## Version: 1.0.26")
check("S35 item10 no DefaultState, no T marker",
    tocText:find("DefaultState", 1, true) == nil
    and tocText:find("1.0.26-T", 1, true) == nil)

-- Item 5: one skeleton, mirrored information block, exact lines.
local titanLines = T.TooltipLines({ "Left click: toggle panel", "Right click: Options" })
local minimapLines = T.TooltipLines({ "Left click: toggle panel", "Left click and hold: drag" })
eq("S35 item5 header acronym + version", titanLines[1], "ITCH 1.0.26")
eq("S35 item5 titan click lines exact",
    titanLines[#titanLines - 1] .. "|" .. titanLines[#titanLines],
    "Left click: toggle panel|Right click: Options")
eq("S35 item5 minimap click lines exact",
    minimapLines[#minimapLines - 1] .. "|" .. minimapLines[#minimapLines],
    "Left click: toggle panel|Left click and hold: drag")
local function infoBlock(lines)
    local out = {}
    for i = 2, #lines - 2 do out[#out + 1] = lines[i] end
    return table.concat(out, "\n")
end
eq("S35 item5 information block mirrored", infoBlock(titanLines), infoBlock(minimapLines))
check("S35 item5 information block is live",
    infoBlock(titanLines):find("Demonology 11/15/0", 1, true) ~= nil
    and infoBlock(titanLines):find("Legacy: Adventure 0/3/0", 1, true) ~= nil)
-- As built: minimap button hover and broker tooltip.
ITCH.Minimap.Create()
GameTooltip.lines = {}
_G.ITCHMinimapButton:FireScript("OnEnter")
eq("S35 item5 minimap tooltip as built",
    table.concat(GameTooltip.lines, "|"), table.concat(minimapLines, "|"))
local feed = T.GetFeedObject()
local brokerTip = { lines = {} }
function brokerTip:AddLine(text) self.lines[#self.lines + 1] = text end
feed.OnTooltipShow(brokerTip)
eq("S35 item5 titan tooltip as built",
    table.concat(brokerTip.lines, "|"), table.concat(titanLines, "|"))

-- Item 6: ITCH.Print called only from the slash handler.
local printCallers = 0
for _, file in ipairs(payloadFiles) do
    local fh = io.open(file, "rb")
    local text = fh and fh:read("a") or ""
    if fh then fh:close() end
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if not line:match("^%s*%-%-")
            and line:find("ITCH.Print(", 1, true)
            and not line:find("function ITCH.Print", 1, true) then
            printCallers = printCallers + 1
        end
    end
end
eq("S35 item6 Print has exactly the slash caller", printCallers, 1)
Harness.chatLog = {}
SlashCmdList["ITCH"]("nonsense")
eq("S35 item6 slash usage still answers", #Harness.chatLog, 1)
contains("S35 item6 slash usage text",
    Harness.chatLog[1] and Harness.chatLog[1].msg, "Usage: /itch")

-- Item 7: About exact line set, one-liner under the heading.
U.ShowPage("about")
local expectedAbout = {
    "|cffffd200Ideal Talent Comparison Helper 1.0.26|r",
    "Got Talent? We've got the answers!",
    "Thaxtin, author of the Ideal addons",
    "",
    "Open with /itch, the minimap button, or the Titan Panel readout.",
    "",
    "MIT License — Copyright (c) 2026 Thaxtin",
    "",
    "|cffffd200Other Ideal addons:|r",
    "https://www.curseforge.com/members/IdealThaxtin",
    "|cffffd200Ideal Reminder System (IRS)|r — Buff, weapon-enchant and item reminders for WoW Forever. Auto class presets, party Soulstone tracking, and click-to-add custom reminders — no IDs to type.",
    "|cffffd200Ideal Dungeon Level Explorer (IDLE)|r — dungeon timing at a glance: the level you can pick up ALL of a dungeon's quests, and the level you can realistically complete them all. Opens from its minimap button (the Dungeon Finder eye).",
    "|cffffd200Ideal Monster Observation Bank (IMOB)|r — Quietly learns the truth about WoW Forever mobs — what they cast, what they drop, and whether they run — from real fights, and banks it for your tooltips.",
    "|cffffd200Ideal Gold Overview, Live Display (IGOLD)|r — Goblin-grade accounting. Today's net, yesterday, this week and this month, every character's balance and the all-characters total.",
    "|cffffd200Ideal One-Click Purveyor, Evaluator & Net (IOPEN)|r — Shows whether the profession items in your bags are worth more disenchanted or sold — labelled prices on every bag tooltip, and one click to process them.",
    "",
    "What changed in each build: see the What's New tab.",
}
eq("S35 item7 about line count", #(U.aboutLines or {}), #expectedAbout)
local aboutExact = true
for i, line in ipairs(expectedAbout) do
    if (U.aboutLines or {})[i] ~= line then aboutExact = false end
end
check("S35 item7 about lines verbatim, in order", aboutExact)
U.ShowPage("talents")

-- Item 9: real gates in substance, currency-matched.
local wrack = catalog.nodes[F.warlockByName["Wrack"]]
check("S35 item9 Wrack gate is the real 16",
    wrack.gates[1] ~= nil and wrack.gates[1].required == 16
    and wrack.gates[1].currencyID == 3820)
local incin = catalog.nodes[F.warlockByName["Incinerate"]]
check("S35 item9 Destruction capstone gate is the real 30",
    incin.gates[1] ~= nil and incin.gates[1].required == 30)
local felDom = catalog.nodes[F.warlockByName["Fel Domination"]]
eq("S35 item9 zero-requirement condition is no gate", #felDom.gates, 0)
local impTap = catalog.nodes[F.warlockByName["Improved Life Tap"]]
eq("S35 item9 row-1 node carries no gate", #impTap.gates, 0)
check("S35 item9 tree currency recorded for the match",
    catalog.gateCurrencies ~= nil and catalog.gateCurrencies[3820] == true)
local allMatched = true
for _, node in pairs(catalog.nodes) do
    for _, g in ipairs(node.gates) do
        if g.currencyID ~= 3820 then allMatched = false end
    end
end
check("S35 item9 every surviving gate currency-matched", allMatched)

-- Items 11-12: frame buttons, guarded, tree-page parented.
local FB = ITCH.FrameButtons
check("S35 item11 attach with no Blizzard frames is silent",
    pcall(FB.TryAttach) and FB.GetButtons().talents == nil)
local fakeTalents = CreateFrame("Frame", nil, UIParent)
local fakeTree = CreateFrame("Frame", nil, UIParent)
_G.PlayerSpellsFrame = { TalentsFrame = fakeTalents }
_G.LegacySystemFrame = { TreePage = fakeTree }
FB.TryAttach()
local tb, lb = FB.GetButtons().talents, FB.GetButtons().legacy
check("S35 item11 talent button parented to TalentsFrame",
    tb ~= nil and tb:GetParent() == fakeTalents)
check("S35 item12 legacy button parented to TreePage",
    lb ~= nil and lb:GetParent() == fakeTree)
eq("S35 item11 button label is ITCH", tb and tb:GetText(), "ITCH")
eq("S35 item11 button wears Blizzard's template",
    tb and tb.template, "UIPanelButtonTemplate")
FB.TryAttach()
check("S35 item11 attach never duplicates", FB.GetButtons().talents == tb)
GameTooltip.lines = {}
tb:FireScript("OnEnter")
eq("S35 item11 tooltip carries the full name",
    GameTooltip.lines and GameTooltip.lines[1],
    "Ideal Talent Comparison Helper")
contains("S35 item11 tooltip click line",
    GameTooltip.lines and GameTooltip.lines[2], "talent tab")
tb:FireScript("OnClick")
eq("S35 item11 click opens the talent tab", U.currentPage, "talents")
lb:FireScript("OnClick")
eq("S35 item12 click opens the Legacy tab", U.currentPage, "legacy")
_G.PlayerSpellsFrame = nil
_G.LegacySystemFrame = nil
U.ShowPage("talents")

-- Item 13: resizable summary pane.
eq("S35 item13 default side width", U.BandSideWidth(), 554)
eq("S35 item13 widen clamps at the mid floor", U.ApplyBandWidth(900, false), 584)
eq("S35 item13 mid floor holds", U.BAND_COLS.mid.w, 140)
eq("S35 item13 DeltaBudget follows mid", ITCH.Summary.DeltaBudget, 20)
eq("S35 item13 narrow clamps at the side floor", U.ApplyBandWidth(100, false), 380)
check("S35 item13 sides stay equal",
    U.BAND_COLS.left.w == U.BAND_COLS.right.w
    and U.BAND_COLS.left.w * 2 + U.BAND_COLS.mid.w + 16 == 1324)
U.ApplyBandWidth(500, true)
eq("S35 item13 width persists through Store",
    Store.GetSetting("bandSideWidth"), 500)
U.RefreshBand("talents")
local row1 = tpage.bandRows[1]
check("S35 item13 row cells follow the width",
    row1 ~= nil and row1.leftText:GetWidth() == 500
    and row1.rightText:GetWidth() == 500
    and row1.midText:GetWidth() == U.BAND_COLS.mid.w)
check("S35 item13 handles stand on both pages",
    tpage.bandHandles ~= nil and #tpage.bandHandles == 2
    and lpage.bandHandles ~= nil and #lpage.bandHandles == 2)
U.ApplyBandWidth(554, true)
U.RefreshBand("talents")
U.RefreshBand("legacy")
eq("S35 item13 restored to standing geometry", U.BAND_COLS.mid.w, 200)
end)()

print(string.format("\nITCH suite: %d passed, %d failed", passed, failed))
for _, f in ipairs(failures) do print("  FAIL: " .. f) end
os.exit(failed > 0 and 1 or 0)

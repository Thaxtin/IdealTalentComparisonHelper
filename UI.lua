-- Ideal Talent Comparison Helper — UI.lua
-- The window: tabs (Talents | Legacy | What's New | About), two build
-- panels per tab, the guide row, and — under the panels — the summary
-- band: left summary | GAIN / LOSS | right summary, rows aligned line
-- for line (1.0.17, the redesign). Popups for import/export/save/load.
-- Every control drawn here is wired; features that don't exist in this
-- build (trainer actions) are drawn nowhere. Apply's popup is Apply.lua.
--
-- Layout discipline (the 0.2.0 lesson, kept): the tree zone and the
-- summary band are separate frames in separate zones — the summary can
-- never render under the tree. The band's Expand REFLOWS the window
-- (1.0.18, Thaxtin's live pass on 1.0.17: the overlay read as "trees
-- into text"): expanding grows the window taller and gives the band
-- the added height, the tree zone keeps its rect exactly, and
-- collapsing restores the standing geometry whole. Nothing is ever
-- hidden or covered to make room.

local _, ITCH = ...
local Model = ITCH.Model
local Summary = ITCH.Summary
local Guide = ITCH.Guide
local Store = ITCH.Store
local IE = ITCH.ImportExport
local DB = ITCH.EffectDB

local UI = {}
ITCH.UI = UI

-- Diagnostic notes (Log.lua, test builds) via the usual nil-guarded
-- local: with Log.lua removed (shipping shape) a note does nothing.
local function Note(kind, detail)
    local L = ITCH.Log
    if L then L.Note(kind, detail) end
end


-- Search text (1.0.1): a tile matches on its name OR its
-- description. Catalogued effect text where a row exists
-- (every rank rendered, so numbers search too); otherwise the
-- game's own spell description through the same guarded route
-- Apply uses (pcall + secret check), cached per spellID on
-- success only so unloaded spell data can fill in on a later
-- refresh. Legacy perks take the same path through the legacy
-- table. Choice nodes match on any of their entries.
local spellDescCache = {}
local spellDescRequested = {}
local function CleanDescText(text)
    if type(text) ~= "string" or text == "" then return nil end
    if type(issecretvalue) == "function" and issecretvalue(text) then
        return nil
    end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        :gsub("|T.-|t", "")
    if text == "" then return nil end
    return text
end
-- Ask the client to load a spell's data before anyone hovers
-- (live catch 2026-12-28, Legacy first hover): GetSpellDescription
-- answers nil until the spell data lands, so a description first
-- fetched ON hover shows on the second hover, not the first.
-- Peer shape: ForeverSkin Talents.lua RequestText (request once,
-- SPELL_DATA_LOAD_RESULT answers); client SpellDocumentation:
-- "Listen for SPELL_DATA_LOAD_RESULT to be notified when load is
-- finished".
local function RequestSpellData(spellID)
    if not spellID or spellDescRequested[spellID] then return end
    local ns = _G.C_Spell
    if type(ns) ~= "table" then return end
    if type(ns.IsSpellDataCached) == "function" then
        local ok, cached = pcall(ns.IsSpellDataCached, spellID)
        if ok and cached then return end
    end
    if type(ns.RequestLoadSpellData) == "function" then
        spellDescRequested[spellID] = true
        pcall(ns.RequestLoadSpellData, spellID)
    end
end
local function GameDescription(entry)
    if not entry then return nil end
    -- The definition's own override text first (peer chain,
    -- ForeverSkin Data.Description: trait description, then
    -- overrideDescription, then the spell's): a talent whose
    -- spell carries no description of its own (Nightfall live
    -- catch 2026-12-28) still explains itself.
    local override = CleanDescText(entry.overrideDescription)
    if override then return override end
    if not entry.spellID then return nil end
    local cached = spellDescCache[entry.spellID]
    if cached then return cached end
    local ns = _G.C_Spell
    local fn = type(ns) == "table" and ns.GetSpellDescription or nil
    if type(fn) ~= "function" then return nil end
    local ok, text = pcall(fn, entry.spellID)
    text = ok and CleanDescText(text) or nil
    if text then
        spellDescCache[entry.spellID] = text
        return text
    end
    RequestSpellData(entry.spellID)
    return nil
end
-- The game's trait text for an entry at a rank, guarded like
-- every other read. Peer: ForeverSkin Data.Description leads
-- with C_Traits.GetTraitDescription(entryID, rank).
local function TraitDescription(entry, rank)
    if not entry or not entry.entryID then return nil end
    local ns = _G.C_Traits
    local fn = type(ns) == "table" and ns.GetTraitDescription or nil
    if type(fn) ~= "function" then return nil end
    local ok, text = pcall(fn, entry.entryID, rank or 1)
    return ok and CleanDescText(text) or nil
end
-- Prewarm every entry's description + spell data when a tree
-- renders, so the FIRST hover already has its text (Legacy
-- live catch 2026-12-28). Cache hits make repeats free;
-- RequestSpellData fires once per spell.
function UI.PrewarmDescriptions(catalog)
    if not catalog or not catalog.nodes then return end
    for _, node in pairs(catalog.nodes) do
        for _, entry in ipairs(node.entries or {}) do
            GameDescription(entry)
            if entry.spellID and not entry.icon then
                RequestSpellData(entry.spellID)
            end
        end
    end
end

local function EntrySearchText(catalog, entry)
    local parts = {}
    if entry.name then parts[#parts + 1] = entry.name end
    local row = DB and DB.Lookup(catalog and catalog.kind,
        catalog and catalog.classFile, entry.name)
    if row then
        for _, effect in ipairs(row.effects or {}) do
            if effect.perRankText then
                for _, text in pairs(effect.perRankText) do
                    parts[#parts + 1] = text
                end
            elseif effect.values then
                for rank in pairs(effect.values) do
                    local text = Summary.RenderEffect(effect, rank)
                    if text then parts[#parts + 1] = text end
                end
            elseif effect.text then
                parts[#parts + 1] = effect.text
            end
        end
    else
        local desc = GameDescription(entry)
        if desc then parts[#parts + 1] = desc end
    end
    return table.concat(parts, "\n"):lower()
end

function UI.SearchMatches(catalog, node, query)
    if not query or query == "" or not node then return false end
    local q = query:lower()
    for _, entry in ipairs(node.entries or {}) do
        if EntrySearchText(catalog, entry):find(q, 1, true) then
            return true
        end
    end
    return false
end

local WIN_W, WIN_H = 1380, 870
local PANEL_W, PANEL_H = 612, 474
-- Page frames anchor at the SOP content anchor TOPLEFT (8, -100)
-- under the banner plate (1.0.9). The redesign's geometry
-- (1.0.17): the window is sized around the trees — tiles are one
-- fixed size (40px, below at RenderTree), each tree drawn in its
-- own true proportions by scaling the catalogue's real posX/posY
-- into its slot (1.0.18), and the tree zone fits the widest tree
-- the catalogue holds: Legacy's twelve columns across its three
-- trees (12 x 48 + 2 x 10 group gaps = 596 = the panel's inner
-- width exactly). The panels are 612 wide with a 120px middle
-- column between them, which the summary band's GAIN / LOSS
-- column sits centred under. Panel height clears the SOP §14
-- floor (450).
-- 1.0.18 (the fix round, Thaxtin's live pass on 1.0.17): the
-- window stands taller — 790 -> 870, the +80 dealt out as +48 to
-- the panels and +32 to the band — so the collapsed band reads
-- 6-8 lines instead of 4-6. Zones, top to bottom: guide row,
-- panels, band heading, band — and everything still ends clear
-- of the footer.
local PAGE_W, PAGE_H = WIN_W - 16, WIN_H - 100
local TREE_Y, TREE_H = 44, 400        -- panel-relative
local STATUS_Y = 450
-- The summary band (page-relative): heading row, then the band
-- frame. Its bottom edge (576 + 166 = 742) clears the page's
-- footer zone (PAGE_H - 28 = 742) exactly, the S20 margin.
-- Expand asks for a further BAND_EXPAND_GROWTH of window (and
-- the band with it) — a request the screen rule below grants
-- in part, not an entitlement (1.0.20).
-- 1.0.21 (Treatment B, Thaxtin's pick on the mock): the
-- panels' button rows move to two columns in the strip
-- between the panels, and the freed 26 (the row's 22 plus 4
-- of its lower gap) shifts the whole stack up — TREE_Y
-- 70 -> 44, STATUS_Y 476 -> 450, PANEL_H 500 -> 474,
-- BANDHEAD_Y 582 -> 556, BAND_Y 602 -> 576, BAND_H 140 ->
-- 166 — one number dealt three ways, the band's bottom
-- unmoved at the footer reserve. See BuildPanelPage.
local BANDHEAD_Y = 556
local BAND_Y, BAND_H = 576, 166
local BAND_EXPAND_GROWTH = 376

-- The screen rule (1.0.20 — a standing rule of the window's
-- geometry, FIX-1020 §1a; Thaxtin's live pass on 1.0.19 found
-- the 1.0.18 expanded height — a raw WIN_H + BAND_EXPAND_GROWTH
-- = 1246 — running 271px off the bottom of his 1080 screen,
-- footer, minimap tick and Collapse button with it: no sizing
-- path had ever asked how tall the screen is):
--
--   The window never exceeds the screen, in any state. Its
--   height is the smaller of what the state asks for and the
--   screen's height less a margin of 40, read live at the
--   moment of sizing through UIParent:GetHeight() — the route
--   Forever Talent Manager ships — never cached, so a changed
--   display is honoured on the next sizing. The band is the
--   window's only elastic zone: its height is the window's
--   height less the fixed stack (WIN_H - BAND_H = 704) in
--   every state, and it never goes below 28 (two rows) — if
--   the screen is so short the cap would take the band under
--   28, the margin yields first and the window takes the
--   fixed stack plus 28. One sizing path serves both call
--   sites (the initial build and SetBandExpanded); desired
--   heights are unchanged (870 standing, +376 expanded as a
--   request). On a 1080 screen: standing 870, band 166;
--   expanded 1040, band 336. On an 800-tall screen: 760 and
--   56 in both states. (The stack was 730 through 1.0.20;
--   1.0.21's Treatment B shift grew the band by the freed 26
--   and the derived stack fell by the same 26 — the rule's
--   text, margin and floor are untouched.)
local SCREEN_MARGIN = 40
local BAND_MIN_H = 28
local FIXED_STACK = WIN_H - BAND_H
local function SizedWindowHeight(desired)
    local screenH = UIParent and UIParent:GetHeight()
    local h = desired
    if screenH and screenH > 0 then
        h = math.min(h, screenH - SCREEN_MARGIN)
    end
    if h < FIXED_STACK + BAND_MIN_H then
        h = FIXED_STACK + BAND_MIN_H
    end
    return h
end

-- Text tiers (family SOP §10, 1.0.9): landmark gold for headings
-- and names, body cream for everything a player reads. A label
-- nobody coloured is a defect, not a default.
local GOLD = { 1, 0.82, 0 }          -- landmark gold, |cffffd200
local CREAM = { 0.92, 0.90, 0.84 }   -- body cream

-- House kit edge (SOP §7): the hairline gold every house
-- backdrop wears.
local HOUSE_EDGE = { 0.85, 0.65, 0.25 }

-- The middle column's figures (HQ's ruling on the redesign
-- brief, 2026-12-20): green for a gain, red for a loss, gold for
-- a change — a functional marking CONFINED to that column's
-- figures. These three colours appear nowhere else in the
-- window; every other surface keeps §10's three tiers.
local DELTA_GAIN = { 0.49, 0.79, 0.54 }
local DELTA_LOSS = { 0.88, 0.42, 0.33 }
local DELTA_CHANGE = { 1, 0.82, 0 }
local DELTA_SAME = { 0.45, 0.42, 0.35 }  -- the faint dash on an unchanged row

-- The tree nameplates' accents (1.0.23, FIX-1023 §1a — Treatment
-- A, Thaxtin's pick on the mock, 2026-12-20). The game gives
-- classic trees no colours of their own, so the mock assigned
-- them BY POSITION — catalogue group order, the same seats on
-- both tabs — and he judged them in these seats on Warlock.
-- Like the middle column's figures, these are a directed,
-- confined functional marking (HQ's note at the 1.0.23 gate):
-- the accent appears on the plate's name and its underline, and
-- nowhere else. The plate's ground is the mock's #17171d
-- against the panel's (0.04, 0.04, 0.05); the tally after the
-- name wears the mock's cream, #e8ddc0.
local PLATE_GROUND = { 23 / 255, 23 / 255, 29 / 255 }        -- #17171d
local TREE_ACCENTS = {
    { text = { 184 / 255, 148 / 255, 242 / 255 },            -- 1 violet  #b894f2
      line = { 154 / 255, 118 / 255, 214 / 255 } },          --           #9a76d6
    { text = { 229 / 255, 138 / 255, 194 / 255 },            -- 2 magenta #e58ac2
      line = { 192 / 255, 90 / 255, 150 / 255 } },           --           #c05a96
    { text = { 240 / 255, 154 / 255, 88 / 255 },             -- 3 ember   #f09a58
      line = { 217 / 255, 124 / 255, 54 / 255 } },           --           #d97c36
}
local TALLY_HEX = "e8ddc0"

-- The state word's colours (1.0.23, FIX-1023 §1c — the desk's
-- mapping, argued in the brief against the gold furniture and
-- the tree accents, for Thaxtin's live judgement). One mapping
-- keys on the build's source and colours both seats the state
-- word leads: the panel title's first segment and the
-- sub-label's leading word. Live's green is the game's own
-- convention for the real, active thing, and nothing else on
-- the panel wears it; the band's gain figures are the only
-- other green in the window, doing a different job in a
-- different zone.
local STATE_HEX = {
    live = "7dd87d", sandbox = "8fd0ff",
    imported = "e86a7d", saved = "e8ddc0",
}

-- The transfer boxes' explanations (1.0.23, FIX-1023 §1d —
-- HQ-gated text; 1.0.25, FIX-1025 §1a: the blocks move BELOW
-- the working parts at GameFontNormal, and the export block
-- is line-broken — one format per line, the five entries
-- reading as the list the five buttons offer. The only
-- wording movements from the 1.0.23 block are the ones the
-- brief flags: the three link formats' shared "each make"
-- drops per site line, "is" drops on the Game string and
-- ITCH string lines, and the Game string's inner dash
-- becomes a comma; the intro and closing paragraphs stand
-- unchanged. The import block's text does not move at all.)
-- The block explains; the note reports.
local EXPORT_BLOCK = "This is this panel's build, written out so you can share it or keep it.\n\n"
    .. "Wowhead — a link that opens this build on that site.\n"
    .. "Icy Veins — a link that opens this build on that site.\n"
    .. "Mobalytics — a link that opens this build on that site.\n"
    .. "Game string — the game's own format, the one the game's screens use.\n"
    .. "ITCH string — ITCH's own, and it carries the build's name with it.\n\n"
    .. "Pick a format, copy the whole text, and paste it where you want it: into a browser to see the build, "
    .. "into a note to keep it, or into ITCH's Import box — on any character — to bring the build back in."
local IMPORT_BLOCK = "Paste a build here and it lands in this panel.\n\n"
    .. "It can be a link from the Wowhead Forever, Icy Veins or Mobalytics talent calculators, "
    .. "the game's own build string from the game's talent screens, or an ITCH string from ITCH's Export box.\n\n"
    .. "Paste the whole thing, then press Import. A build that breaks the tree's rules is refused, "
    .. "and the reason is shown here."

-- The guide bar's explanation line (1.0.25, FIX-1025 §1j —
-- the brief's exact text, HQ-cleared; Thaxtin, live on
-- 1.0.24: "gotta be honest though still dunno how auto
-- works... or follow either"). Follow and Auto are the
-- addon's two headline controls and were explained only in
-- tooltips; this line stands in the bar under the controls,
-- in the open, on both tabs, in every follow state. It must
-- stand on ONE line at its font — the bar's growth derives
-- from its measured height (see UI.Build), and a wrapped
-- second line would break the geometry it funds.
local GUIDE_EXPLAIN_TEXT = "Follow keeps one build as your target, and ITCH marks where its next point goes. Auto picks that target for you, from the build in front of you."

UI.WIN_W, UI.WIN_H = WIN_W, WIN_H
UI.PANEL_W, UI.PANEL_H = PANEL_W, PANEL_H
UI.TREE_Y, UI.TREE_H = TREE_Y, TREE_H
UI.BAND_Y, UI.BAND_H = BAND_Y, BAND_H
UI.BAND_EXPAND_GROWTH = BAND_EXPAND_GROWTH

-- ---------------------------------------------------------------------------
-- Small builders. All anchoring is TOPLEFT->TOPLEFT with explicit sizes
-- so layout is deterministic (and assertable headlessly).
-- ---------------------------------------------------------------------------
local function MakeFrame(parent, w, h, x, y, template)
    local f = CreateFrame("Frame", nil, parent, template)
    f:SetSize(w, h)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return f
end
UI.MakeFrame = MakeFrame

-- Labels default to body cream (SOP §10); pass gold = true for the
-- landmark labels (headings, names that act as headings).
local function MakeLabel(parent, text, x, y, template, gold)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if gold then
        fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    else
        fs:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
    end
    fs:SetText(text or "")
    return fs
end
UI.MakeLabel = MakeLabel

-- Buttons wear the house kit whole (SOP §7 — IRS's MakeButton is
-- the reference construction): BackdropTemplate + the house
-- backdrop, a pale-gold GameFontNormal label, the kit's
-- highlight/pushed pair. No stock button templates anywhere on
-- the panel (1.0.17 completes the kit adoption the tabs began in
-- 1.0.10). An optional tooltip — plain words saying what the
-- button does, the Lazy Talents discipline: controls explain
-- themselves — is served by ITCH's own tip frame, never
-- GameTooltip (see the node tooltip note at RenderTree).
local function MakeButton(parent, text, w, x, y, onClick, tipText)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w, 22)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(0.23, 0.06, 0.05, 1)
    b:SetBackdropBorderColor(HOUSE_EDGE[1], HOUSE_EDGE[2], HOUSE_EDGE[3], 1)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetAllPoints(b)
    fs:SetTextColor(1, 0.87, 0.60)
    b:SetFontString(fs)
    b._label = fs
    local hi = b:CreateTexture()
    hi:SetAllPoints(b)
    hi:SetColorTexture(1, 0.85, 0.4, 0.16)
    b:SetHighlightTexture(hi)
    local pu = b:CreateTexture()
    pu:SetAllPoints(b)
    pu:SetColorTexture(0, 0, 0, 0.28)
    b:SetPushedTexture(pu)
    b:SetText(text or "")
    fs:SetText(text or "")
    if onClick then b:SetScript("OnClick", onClick) end
    if tipText then
        b:SetScript("OnEnter", function(self)
            UI.ShowTipLines(self, { { tipText, CREAM[1], CREAM[2], CREAM[3] } })
        end)
        b:SetScript("OnLeave", function() UI.HideNodeTip() end)
    end
    return b
end
UI.MakeButton = MakeButton

-- A kit button's text lives in its font string as well as the
-- button: keep both in step when a state button changes its words.
local function SetButtonText(b, text)
    if not b then return end
    b:SetText(text)
    if b._label then b._label:SetText(text) end
end
UI.SetButtonText = SetButtonText

-- Tabs wear the house kit whole (SOP §§7–8, 1.0.10 — IRS's
-- MakeButton and tab construction are the reference): a
-- BackdropTemplate button in the house backdrop, a pale-gold
-- GameFontNormal label, the kit's highlight/pushed pair, and the
-- gold underline only the active tab wears. ShowPage drives the
-- selection pair — underline visibility and label shade — so
-- every tab stays clickable and the active one reads at a glance.
local TAB_W, TAB_H, TAB_PITCH = 104, 24, 110
local function MakeTabButton(parent, text, x, y, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(TAB_W, TAB_H)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(0.23, 0.06, 0.05, 1)
    b:SetBackdropBorderColor(HOUSE_EDGE[1], HOUSE_EDGE[2], HOUSE_EDGE[3], 1)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetAllPoints(b)
    fs:SetTextColor(1, 0.87, 0.60)
    b:SetFontString(fs)
    b._label = fs
    local hi = b:CreateTexture()
    hi:SetAllPoints(b)
    hi:SetColorTexture(1, 0.85, 0.4, 0.16)
    b:SetHighlightTexture(hi)
    local pu = b:CreateTexture()
    pu:SetAllPoints(b)
    pu:SetColorTexture(0, 0, 0, 0.28)
    b:SetPushedTexture(pu)
    b:SetText(text or "")
    local u = b:CreateTexture(nil, "ARTWORK")
    u:SetSize(TAB_W - 4, 2)
    u:SetPoint("BOTTOM", b, "BOTTOM", 0, 2)
    u:SetColorTexture(1, 0.82, 0.35, 1)
    u:Hide()
    b._tabUnderline = u
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end
UI.MakeTabButton = MakeTabButton

local UpdateScrollBar -- forward declaration (defined below)

local function MakeScrollText(parent, w, h, x, y)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetSize(w, h)
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(w - 18, h)
    scroll:SetScrollChild(content)
    local text = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    text:SetWidth(w - 22)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    -- Scroll text is body text: cream (SOP §10). Landmarks inside
    -- it (About names, What's New versions) ride inline gold codes.
    text:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
    text:SetText("")
    local box = { scroll = scroll, content = content, text = text, w = w, h = h }
    UpdateScrollBar(box)
    return box
end
UI.MakeScrollText = MakeScrollText

-- The template's scrollbar shows exactly when the content overflows
-- its frame and hides when everything fits whole (SOP §8, 1.0.9):
-- a wheel-only region reads as finished at its last visible row.
UpdateScrollBar = function(box)
    local bar = box.scroll and box.scroll.ScrollBar
    if not bar then return end
    if box.content:GetHeight() > box.scroll:GetHeight() then
        bar:Show()
    else
        bar:Hide()
    end
end
UI.UpdateScrollBar = UpdateScrollBar

local function SetScrollText(box, lines)
    box.text:SetText(table.concat(lines or {}, "\n"))
    -- The scroll child is sized to the text's rendered height, so
    -- the scroll range is the text's own — never padded, never short.
    local h = box.text:GetStringHeight() or box.h
    box.content:SetSize(box.w - 18, h)
    if box.scroll.UpdateScrollChildRect then box.scroll:UpdateScrollChildRect() end
    UpdateScrollBar(box)
end
UI.SetScrollText = SetScrollText

-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------
local Panel = {}
Panel.__index = Panel
UI.Panel = Panel

function Panel.new(parent, kind, side, x, y, column)
    local p = setmetatable({}, Panel)
    p.kind, p.side = kind, side
    p.catalog, p.build = nil, nil
    p.undoStack = {}
    p.status = ""
    p.searchText = ""
    p.tiles = {}
    p.isGuideTarget = false

    local f = MakeFrame(parent, PANEL_W, PANEL_H, x, y, "BackdropTemplate")
    p.frame = f
    -- The panel ground (1.0.21 — Thaxtin: "just dark not
    -- transparent", and gold edges "like the family colors"):
    -- flat WHITE8X8 at the §2 sheet's colour but FULL alpha,
    -- so the ground is opaque by construction — the DialogBox
    -- background texture it replaces carries baked-in alpha
    -- below 1.0 on this client (IRS's recorded 1.6.7 root
    -- cause), which is why the world ghosted through. The
    -- edge is the house kit's hairline at panel scale: the
    -- same WHITE8X8 edge and HOUSE_EDGE gold MakeButton and
    -- MakeTabButton wear (SOP §7). The tree region stays
    -- backdropless; its ground is now this flat dark.
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    f:SetBackdropColor(0.04, 0.04, 0.05, 1.0)
    f:SetBackdropBorderColor(HOUSE_EDGE[1], HOUSE_EDGE[2], HOUSE_EDGE[3], 1)

    -- The panel's build name is a heading: landmark gold (SOP §10).
    p.titleLabel = MakeLabel(f, "", 10, -8, nil, true)
    p.subLabel = MakeLabel(f, "", 10, -26, "GameFontNormalSmall")

    -- The panel buttons (1.0.25, FIX-1025 §1i — Thaxtin's
    -- simplification, settled with him live on 1.0.24: "get
    -- rid of live and any associated buttons altogether the
    -- one on the left is always live", then precise: "on the
    -- left you'd only need copy undo export and save... on
    -- the right you'd just remove the live button itself
    -- because the copy button would do it... you could also
    -- get rid of the more and let all buttons breathe on
    -- their own"; the settled package — HQ's recommendation,
    -- his tap — takes the right panel's Copy and the left
    -- panel's Undo out with them). The symmetry was the
    -- complication: the left panel is the truth panel — it
    -- always holds the live build and nothing seats into it —
    -- and the right is the workbench, the only panel that
    -- takes seatings and edits. So the Live buttons die on
    -- both sides (a panel cannot load what it already always
    -- is) and the More menu dies with them: Import, Export,
    -- Save and Load stand as their own buttons. What stands:
    -- LEFT: Copy, Export, Save. RIGHT: Clear, Undo, Import,
    -- Export, Save, Load — the dead menu's own order, each
    -- opener bound to the right panel. The right's Copy dies
    -- because §1g leaves it one job — pushing a live-sourced
    -- build across into the panel that must never hold one,
    -- where the seat converts it anyway; the left's Undo dies
    -- because its stack can never fill (Undo restores a
    -- panel's own seatings and edits, and the left takes
    -- neither). Clear and Undo keep their handlers and
    -- tooltips verbatim — the 1.0.12 fix rides along. The
    -- stacks stand in the same columns, uniform 54 wide at
    -- the standing 26 pitch, but vertically centred: the
    -- first button's offset derives from the stack's own
    -- span, so the margin above the first button equals the
    -- margin below the last. One construction, both tabs —
    -- the Legacy tab takes the identical treatment.
    local copyFn = function(self)
        local other = UI.GetOtherPanel(self)
        if other and self.build then
            other:SetBuild(Model.Clone(self.build), "sandbox")
            other.status = "Copied from the " .. self.side .. " panel."
            other:Refresh()
        end
    end
    local clearFn = function(self)
        -- Clear empties the PANEL — it never touched the game's
        -- build, only what this pane displays. The old handler
        -- gated on IsEditable, which the live panel never is, so
        -- the left panel's Clear was dead on both tabs (Thaxtin's
        -- live catch, 2026-12-20) while the right panel's worked.
        -- Editing the live build in place stays refused where it
        -- belongs (OnTileClick); clearing the pane is not editing.
        -- Undo restores whatever was cleared, live build included.
        if self.build then
            self:PushUndo()
            self.build = Model.NewBuild("Sandbox", "sandbox")
            self.status = "Cleared."
            self:Refresh()
        end
    end
    local undoFn = function(self) self:Undo() end
    local defs
    if side == "left" then
        defs = {
            { field = "copyBtn", text = "Copy >", fn = copyFn,
                tip = "Copy your live build into the right panel, as a sandbox copy you can plan in." },
            { field = "exportBtn", text = "Export",
                fn = function(self) UI.OpenExport(self) end,
                tip = "Write your live build out to share or keep." },
            { field = "saveBtn", text = "Save",
                fn = function(self) UI.OpenSave(self) end,
                tip = "Save your live build under a name." },
        }
    else
        defs = {
            { field = "clearBtn", text = "Clear", fn = clearFn,
                tip = "Empty this panel. Undo brings the build back." },
            { field = "undoBtn", text = "Undo", fn = undoFn,
                tip = "Take back the last change in this panel." },
            { field = "importBtn", text = "Import",
                fn = function(self) UI.OpenImport(self) end,
                tip = "Bring a build into this panel from a link or string." },
            { field = "exportBtn", text = "Export",
                fn = function(self) UI.OpenExport(self) end,
                tip = "Write this panel's build out to share or keep." },
            { field = "saveBtn", text = "Save",
                fn = function(self) UI.OpenSave(self) end,
                tip = "Save this panel's build under a name." },
            { field = "loadBtn", text = "Load",
                fn = function(self) UI.OpenLoad(self) end,
                tip = "Load a saved build into this panel." },
        }
    end
    local span = (#defs - 1) * 26 + 22
    local by = -((PANEL_H - span) / 2)
    local function PB(text, fn, tip)
        local b = MakeButton(column, text, 54, 0, by, function() fn(p) end, tip)
        by = by - 26
        return b
    end
    for _, def in ipairs(defs) do
        p[def.field] = PB(def.text, def.fn, def.tip)
    end

    -- Tree region: its own frame at a fixed rect.
    p.treeRegion = MakeFrame(f, PANEL_W - 16, TREE_H, 8, -TREE_Y)
    -- Status line
    p.statusLabel = MakeLabel(f, "", 10, -STATUS_Y, "GameFontNormalSmall")
    p.statusLabel:SetWidth(PANEL_W - 20)
    p.statusLabel:SetWordWrap(true)

    return p
end

function Panel:IsEditable()
    return self.build ~= nil and self.build.source ~= "live"
end

function Panel:PushUndo()
    if not self.build then return end
    self.undoStack[#self.undoStack + 1] = Model.Clone(self.build)
    if #self.undoStack > 50 then table.remove(self.undoStack, 1) end
end

function Panel:Undo()
    local prev = table.remove(self.undoStack)
    if prev then
        self.build = prev
        self.status = "Undone."
    else
        self.status = "Nothing to undo."
    end
    self:Refresh()
end

function Panel:SetBuild(build, sourceIfNew)
    if sourceIfNew and build.source == nil then build.source = sourceIfNew end
    -- The seat rule (1.0.25, FIX-1025 §1g — Thaxtin's live
    -- catches on 1.0.24: a copy of his live build seated in
    -- the right panel still wearing the name Live, read-only
    -- there, with no road back short of /reload). A build
    -- whose source is "live" may only ever be SEATED in the
    -- left panel: when a live-sourced build would seat in
    -- the right panel, the seat converts it to the sandbox
    -- copy first load builds by hand — a clone with source
    -- "sandbox" and the startup label for the panel's kind.
    -- Enforcement at the seat, not at the buttons, because
    -- the seat is the one point every path passes: the left
    -- panel's Copy across and the right panel's Load and
    -- Import seatings inherit the rule without knowing it
    -- (§1i's cross-note: the Live-button path died with the
    -- buttons). Builds of any other source keep their
    -- identity whole; the left panel's seatings are
    -- untouched; the follow target is not a seating and is
    -- never converted.
    if build.source == "live" and self.side == "right" then
        local converted = Model.Clone(build)
        converted.source = "sandbox"
        converted.label = self.kind == "legacy"
            and "Sandbox — copy of your live Legacy"
            or "Sandbox — copy of your live build"
        build = converted
    end
    self.build = build
    self.undoStack = {}
    if self.isGuideTarget and not Guide.IsLocked(self.kind) then
        self.isGuideTarget = false
    end
end

-- ---------------------------------------------------------------------------
-- Tree rendering
-- ---------------------------------------------------------------------------
-- The cell pitch; RenderTree places one fixed 40px tile centred
-- in each cell (1.0.17 — fixed tiles, no fit-scaling; see
-- RenderTree). A row is the tile plus a gap — the rank text
-- rides the tile's foot, the game's own talent-frame shape —
-- not the tile plus a label line under it.
local CELL_W, CELL_H = 48, 48

-- Node tooltip (1.0.14–1.0.16 — Thaxtin's live catches, three
-- builds running: "tooltips still behind the panel").
-- 1.0.12 raised GameTooltip above the panel while ITCH showed
-- it, and the bench certified the raise — but live, the client
-- re-levels GameTooltip when it shows, so the raise never held
-- and the tooltips stayed behind the panel. The harness stub
-- had modelled the level as sticky — it kept whatever the code
-- last set, which is the one thing the real client does not do
-- with GameTooltip. The stub lesson again: a stub that models
-- the code's assumption instead of the client's behaviour
-- certifies the assumption.
--
-- 1.0.14 stopped borrowing the game's tooltip and drew ITCH's
-- own frame — but parented it to the SCREEN (UIParent) at the
-- panel's level + 100, and live it still went behind. 1.0.15
-- re-asserted that offset from the panel's current level on
-- every hover, on the theory that the panel's level climbs as
-- it is clicked and dragged; live, behind again.
--
-- The Lab then measured the client instead of the desk
-- theorising about it (IPROBE draw-order probe, run live on
-- 1.0.15: FINDINGS-2026-12-20-itch-draworder.md). The
-- verdict: PARENTAGE is the gate. A frame parented to the
-- screen renders above the panel's bare backdrop at best —
-- the panel's CHILDREN cover it at any strata and any level
-- (the probe's screen-parented frame at level 1100 still
-- passed under the panel's buttons). A frame parented to the
-- panel enters the panel's own layer stack, where its level
-- relative to the panel's orders it against the panel's
-- content: the probe's panel child at + 10 sat on top of
-- everything. And the panel's own level never moved — 100
-- before the drag and 100 after — so 1.0.15's premise was
-- disproven by measurement, and its per-hover re-assert is
-- removed whole in this build. Every failed construction was
-- screen-parented; that, and nothing else, was the fault.
--
-- So the tooltip is a CHILD OF THE PANEL (UI.frame) — the
-- probe's proven shape. Its strata is inherited from the
-- panel and is never set on either frame. Its level is set
-- once, at build, as a PANEL-RELATIVE offset: + 100 for the
-- tooltip, + 99 for its opaque WHITE8X8 underlay one level
-- below (the DialogBox background textures carry baked-in
-- alpha on this client, so a textured backdrop alone is
-- never fully opaque). As a child, the frame's level competes
-- inside the panel's stack, and + 100 clears every child the
-- tooltip can overlap, with headroom to spare — the probe
-- needed only + 10. Shown on tile enter and hidden on tile
-- leave, anchored beside the hovered tile and clamped to the
-- screen. It never takes the mouse, so drifting onto it can
-- never fire the tile's leave and flicker. The CONTENT is
-- what TileTooltip has always composed — name, rank, the
-- node's own summary lines, the click hints — same words,
-- same order, same colours; only the canvas changed, and now
-- its parent. (1.0.17 restyles the content only: the summary
-- lines render in the band's icon · name · effect format. The
-- construction — parentage, levels set once at build, strata
-- never set — is untouched.)
local TIP_W, TIP_PAD = 260, 10
local nodeTip, nodeTipUnderlay = nil, nil
local shownTip = nil -- { anchor, panel, node } while a tile tip stands
local nodeTipText = {} -- pooled FontStrings, one per line

local function BuildNodeTip()
    if nodeTip then return nodeTip end
    -- Parented to the panel itself (1.0.16): inside the
    -- panel's own layer stack, the level set here is a
    -- panel-relative offset — read from the panel once, at
    -- build, and never re-asserted (the panel's level does
    -- not move; the probe read 100 before and after a drag).
    -- The strata is the panel's by inheritance; neither frame
    -- ever sets its own.
    local base = UI.frame and UI.frame:GetFrameLevel() or 100
    local tip = CreateFrame("Frame", nil, UI.frame, "BackdropTemplate")
    tip:SetFrameLevel(base + 100)
    tip:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    tip:SetClampedToScreen(true)
    tip:EnableMouse(false)
    tip:Hide()
    -- IRS's opaque underlay, one level below the frame it serves,
    -- shown and hidden in lockstep with it.
    local under = CreateFrame("Frame", nil, UI.frame, "BackdropTemplate")
    under:SetFrameLevel(base + 99)
    under:SetAllPoints(tip)
    under:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    under:SetBackdropColor(0.02, 0.02, 0.02, 1.0)
    under:EnableMouse(false)
    under:Hide()
    nodeTip, nodeTipUnderlay = tip, under
    UI.nodeTip, UI.nodeTipUnderlay = tip, under
    return tip
end

function UI.HideNodeTip()
    shownTip = nil
    if nodeTip then nodeTip:Hide() end
    if nodeTipUnderlay then nodeTipUnderlay:Hide() end
end

local function TipLine(i, text, r, g, b)
    local fs = nodeTipText[i]
    if not fs then
        fs = nodeTip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        nodeTipText[i] = fs
    end
    fs:SetText(text)
    fs:SetTextColor(r, g, b)
    return fs
end

-- Show a set of composed lines on ITCH's own tip frame, beside
-- the anchor widget: to the anchor's right when the anchor sits
-- in the window's left half, to its left otherwise, so the tip
-- never covers the widget it describes; SetClampedToScreen
-- keeps it on the screen itself. The frame is the 1.0.16
-- construction — a child of the panel, levels set once at
-- build, strata inherited and never set. The tile tooltip and
-- the buttons' plain-words tooltips share this one canvas.
function UI.ShowTipLines(anchor, lines)
    local tip = BuildNodeTip()
    local y = TIP_PAD
    for i, L in ipairs(lines) do
        local fs = TipLine(i, L[1], L[2], L[3], L[4])
        fs:ClearAllPoints()
        fs:SetWidth(TIP_W - 2 * TIP_PAD)
        fs:SetPoint("TOPLEFT", tip, "TOPLEFT", TIP_PAD, -y)
        fs:Show()
        y = y + (fs:GetStringHeight() or 12)
    end
    for i = #lines + 1, #nodeTipText do nodeTipText[i]:Hide() end
    tip:SetSize(TIP_W, y + TIP_PAD)
    tip:ClearAllPoints()
    local cx = anchor.GetCenter and anchor:GetCenter()
    local wx = UI.frame and UI.frame:GetCenter()
    if cx and wx and cx < wx then
        tip:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
    else
        tip:SetPoint("TOPLEFT", anchor, "TOPLEFT", -(TIP_W + 6), 0)
    end
    nodeTipUnderlay:Show()
    tip:Show()
end

-- Tooltip lines for one tile, composed apart from showing them
-- so the suite can pin the words (S44).
function UI.TileTooltipLines(panel, node)
        local build = panel.build
        local pick = build and build.nodes[node.ID]
        local rank = pick and pick.rank or 0
        local entry = pick and node.entryByID[pick.entry] or node.entries[1]
        -- The lines (restyled 1.0.17, construction untouched):
        -- the talent's name in landmark gold, its rank, then the
        -- talent's own lines in the summary's own format — icon,
        -- name in gold, effect (Summary.DisplayText) — then the
        -- click hints in plain words on an editable panel (with
        -- the choice hint on a multi-entry node).
        local lines = {}
        lines[#lines + 1] = { (entry and entry.name) or "Talent",
            GOLD[1], GOLD[2], GOLD[3] }
        lines[#lines + 1] = { string.format("Rank %d/%d", rank,
            (entry and entry.maxRanks) or node.maxRanks or 0), 1, 1, 1 }
        -- Description at EVERY rank (live catch 2026-12-28):
        -- a 0-rank talent showed name+rank only, exactly when
        -- the player needs it explained. Current effect when
        -- pointed, next-rank effect when a next rank exists
        -- (rank 0 shows rank 1). Uncatalogued stays honest
        -- via Summary's own line.
        -- Icon retry at hover time (Nightfall live catch
        -- 2026-12-28): an icon unread at catalog time because
        -- the spell data had not landed fills in here once it
        -- has, instead of staying missing for the session.
        if entry and not entry.icon and entry.spellID then
            local ns = _G.C_Spell
            if type(ns) == "table"
                and type(ns.GetSpellTexture) == "function" then
                local ok, tex = pcall(ns.GetSpellTexture,
                    entry.spellID)
                if ok and tex and not (type(issecretvalue)
                        == "function" and issecretvalue(tex)) then
                    entry.icon = tex
                end
            end
            if not entry.icon then
                RequestSpellData(entry.spellID)
            end
        end
        if build then
            local maxR = (entry and entry.maxRanks)
                or node.maxRanks or 0
            -- Never zero description lines (Nightfall live
            -- catch 2026-12-28: name+rank only, no icon, no
            -- description): a maxRanks read as 0, or a rank
            -- past it, must not silence the tooltip. The
            -- catalogue row's own maxRank is the next witness.
            if maxR < 1 then
                local row = DB and DB.Lookup(
                    panel.catalog and panel.catalog.kind,
                    panel.catalog and panel.catalog.classFile,
                    entry and entry.name)
                maxR = (row and row.maxRank) or math.max(rank, 1)
            end
            local descLines = 0
            local function effectLines(atRank, prefix)
                atRank = math.max(1, math.min(atRank, maxR))
                local one = Model.NewBuild("x", "sandbox")
                -- entryID, not ID (live catch 2026-12-28): entries
                -- carry entryID everywhere (Adapter/Model); reading
                -- entry.ID gave nil for unpicked nodes, so their
                -- lines lost the entry -- and its icon -- while
                -- picked talents kept theirs. Icons on some lines,
                -- none on others, was this one field name.
                one.nodes[node.ID] = {
                    entry = (pick and pick.entry)
                        or (entry and entry.entryID),
                    rank = atRank }
                -- ONE description line per rank (live catch
                -- 2026-12-28): a multi-effect talent (Improved
                -- Imp: Firebolt + Fire Shield) rendered one
                -- repeated-name line per effect, reading as a
                -- duplicated description -- several talents do
                -- this. Summary.BuildLines stays one record per
                -- effect (the summary band wants that); the
                -- tooltip joins this rank's effect bodies into
                -- a single line, name and icon once, identical
                -- bodies deduped. 0 rank therefore shows one
                -- line; pointed shows current + Next rank, each
                -- one line, distinct where the numbers move.
                local bodies, seen, lineName = {}, {}, nil
                for _, line in ipairs(
                        Summary.BuildLines(panel.catalog, one)) do
                    -- Uncatalogued (nearly every Legacy perk --
                    -- only Well Rested is catalogued) falls back
                    -- to the game's own spell description, the
                    -- same guarded route search uses
                    -- (GameDescription above; Apply's
                    -- DefaultDescribe shape). The honest
                    -- not-yet-catalogued line stands only when
                    -- the game gives no description either.
                    local body = line.body or line.text
                    if line.kind == "uncatalogued" then
                        local desc = TraitDescription(entry, atRank)
                            or GameDescription(entry)
                        if desc then body = desc end
                    end
                    body = body:gsub("^%s+", "")
                    if body ~= "" and not seen[body] then
                        seen[body] = true
                        bodies[#bodies + 1] = body
                    end
                    lineName = lineName or line.name
                end
                if #bodies > 0 then
                    -- One layout every line (desk call
                    -- 2026-12-28): icon first where the spell
                    -- icon is known, then any Next-rank prefix,
                    -- gold name, effect -- summary style. Icon
                    -- unknown: no icon, same layout otherwise.
                    local esc = entry
                        and Summary.IconEscape(entry.icon)
                    descLines = descLines + 1
                    lines[#lines + 1] = {
                        (esc and (esc .. " ") or "") .. prefix
                        .. "|cffffd200" .. (lineName or "")
                        .. "|r " .. table.concat(bodies, " "),
                        CREAM[1], CREAM[2], CREAM[3] }
                end
            end
            if rank > 0 then effectLines(rank, "") end
            if rank < maxR then
                effectLines(rank + 1,
                    rank > 0 and "Next rank: " or "")
            end
            if descLines == 0 then
                -- BuildLines gave nothing (entry unreadable to
                -- the summary): the tooltip still explains
                -- itself -- trait text, game text, or the
                -- honest line -- icon first, same layout.
                local desc = TraitDescription(entry,
                        math.max(rank, 1))
                    or GameDescription(entry)
                    or "effect not yet catalogued."
                local esc = entry
                    and Summary.IconEscape(entry.icon)
                lines[#lines + 1] = {
                    (esc and (esc .. " ") or "")
                    .. "|cffffd200"
                    .. ((entry and entry.name) or "Talent")
                    .. "|r " .. desc,
                    CREAM[1], CREAM[2], CREAM[3] }
            end
        end
        if panel:IsEditable() then
            lines[#lines + 1] = { "Left-click: add a point · Right-click: remove", 0.7, 0.7, 0.7 }
            if #node.entries > 1 then
                lines[#lines + 1] = { "Shift-click: switch the choice", 0.7, 0.7, 0.7 }
            end
        end
        return lines
end

local function TileTooltip(panel, node)
    return function(self)
        shownTip = { anchor = self, panel = panel, node = node }
        UI.ShowTipLines(self, UI.TileTooltipLines(panel, node))
    end
end
-- Spell data landing under a standing tooltip rebuilds it in
-- place (Legacy first-hover catch): the text that arrived
-- late joins the hover already on screen, no hover-off/on.
local spellLoadEvents = CreateFrame("Frame")
pcall(function()
    spellLoadEvents:RegisterEvent("SPELL_DATA_LOAD_RESULT")
end)
spellLoadEvents:SetScript("OnEvent", function(_, _, spellID)
    if not shownTip or not nodeTip or not nodeTip:IsShown() then
        return
    end
    local node = shownTip.node
    for _, entry in ipairs(node.entries or {}) do
        if entry.spellID == spellID then
            UI.ShowTipLines(shownTip.anchor,
                UI.TileTooltipLines(shownTip.panel, node))
            return
        end
    end
end)

function Panel:RenderTree()
    local region = self.treeRegion
    for _, tile in pairs(self.tiles) do tile:Hide() end
    self.tiles = {}
    if self.edgeTextures then
        for _, t in ipairs(self.edgeTextures) do t:Hide() end
    end
    self.edgeTextures = {}
    if not self.catalog or not self.build then return end
    local catalog, build = self.catalog, self.build
    UI.PrewarmDescriptions(catalog)

    -- Guide overlays for this panel.
    local guideStatus = UI.guideStatus[self.kind]
    local nextNode = nil
    if guideStatus and guideStatus.ok
        and (self.build.source == "live" or self.isGuideTarget) then
        nextNode = guideStatus.nextNode
    end
    local greyed = {}
    if self.isGuideTarget and Guide.IsLocked(self.kind) then
        local level = Guide.GetLevel(self.kind, ITCH.Adapter.PlayerLevel())
        greyed = Guide.GreyedAtLevel(catalog, build, level)
    end

    -- Lay out groups side by side in their slots (1.0.18 — the
    -- trees are drawn in the game's own shape, Thaxtin's live
    -- pass on 1.0.17: "something isn't right with those tree
    -- structures"). 1.0.17 mapped the sorted unique posX/posY
    -- values to sequential indices and placed tiles on a uniform
    -- grid — the game's uneven spacing and per-tree offsets were
    -- discarded at the mapping, so every tree came out a tidy
    -- grid that doesn't read like the game's. Now each tree's
    -- REAL positions are scaled into its slot: horizontally,
    -- the group's own posX range maps linearly across its slot
    -- (groups stand side by side, so x is per-group); vertically,
    -- posY maps on the CATALOGUE's shared frame — the game's
    -- trees share one row grid, so a tree that starts lower in
    -- the game starts lower here, and its offsets survive.
    -- Uneven gaps stay uneven, in the same proportions.
    local groupCols, groupMinX, groupMaxX = {}, {}, {}
    local catMinY, catMaxY = nil, nil
    for gi, group in ipairs(catalog.groups) do
        local seenX = {}
        local nCols = 0
        for _, nodeID in ipairs(catalog.nodeOrder) do
            local node = catalog.nodes[nodeID]
            if node.groupIndex == gi then
                if not seenX[node.posX] then
                    seenX[node.posX] = true
                    nCols = nCols + 1
                end
                if not groupMinX[gi] or node.posX < groupMinX[gi] then groupMinX[gi] = node.posX end
                if not groupMaxX[gi] or node.posX > groupMaxX[gi] then groupMaxX[gi] = node.posX end
                if not catMinY or node.posY < catMinY then catMinY = node.posY end
                if not catMaxY or node.posY > catMaxY then catMaxY = node.posY end
            end
        end
        groupCols[gi] = nCols
    end
    catMinY, catMaxY = catMinY or 0, catMaxY or 0

    -- Fixed tiles (1.0.17 — the redesign reverses 1.0.12's
    -- fit-scaling, which was a cleanup fix for a slab layout).
    -- Tiles are ONE fixed size — 40px, the size Talents Forever
    -- ships — and never scale down to fit a leftover rectangle;
    -- in the zoned layout the window is sized around the trees
    -- instead (see the constants at the head of this file: the
    -- tree zone fits the widest catalogue shape, Legacy's twelve
    -- columns, exactly, and the tallest, Warlock's seven rows).
    -- What scales in 1.0.18 is the PLACEMENT, never the tile:
    -- node centres land inside their zone with a half-tile
    -- margin, and every tile lands inside the region by
    -- construction on both real catalogue shapes; the suite
    -- asserts exactly that, widest trees included — the S23
    -- discipline carried to the scaled geometry.
    local cellW, cellH = CELL_W, CELL_H
    local tileSize = 40
    self.cellW, self.cellH, self.tileSize = cellW, cellH, tileSize

    -- The groups stand apart (1.0.22 — Thaxtin's live pass on
    -- 1.0.21: "the talent trees can be separated a tad so they
    -- look like 3 separate trees there is room… can be
    -- separated quite a bit actually"). The slots are packed
    -- first at the 10px floor gap; whatever region width the
    -- packed slots leave over — the Warlock tree's 48px, sat
    -- unused at the region's right edge — is spent evenly
    -- into the inter-group gaps, so the last group lands
    -- flush with the region's right edge and the boundary
    -- between trees reads wider than the spacing inside one.
    -- Legacy's twelve columns fill the region exactly: slack
    -- zero, its gaps stay at the floor. Nothing inside a slot
    -- changes — tiles, labels and connectors all derive from
    -- groupX and the slot width, so they follow by
    -- construction.
    local nGroups = #catalog.groups
    local packedW = 0
    for gi in ipairs(catalog.groups) do
        packedW = packedW + (groupCols[gi] or 0) * cellW
    end
    if nGroups > 1 then packedW = packedW + 10 * (nGroups - 1) end
    local groupGap = 10
    if nGroups > 1 then
        local slack = region:GetWidth() - packedW
        if slack > 0 then groupGap = 10 + slack / (nGroups - 1) end
    end
    local groupX = {}
    local x = 0
    for gi in ipairs(catalog.groups) do
        groupX[gi] = x
        x = x + (groupCols[gi] or 0) * cellW + groupGap
    end

    -- The placement itself: a node's centre in region
    -- coordinates (y down from the region's top). The vertical
    -- zone starts below the group nameplates (20 — the band
    -- grew from 16 in 1.0.23: a plate carrying a full-size
    -- name over its 2px underline needs the room, FIX-1023
    -- §1a) and runs to the region's bottom edge. Placement
    -- derives from these two numbers, so tiles and connectors
    -- follow the taller band by construction.
    local zoneTop, zoneH = 20, TREE_H - 20
    local rangeY = catMaxY - catMinY
    local function NodeCentre(node)
        local gi = node.groupIndex
        local zoneX = groupX[gi] or 0
        local zoneW = (groupCols[gi] or 0) * cellW
        local rangeX = (groupMaxX[gi] or 0) - (groupMinX[gi] or 0)
        local cx
        if rangeX > 0 then
            cx = zoneX + tileSize / 2
                + (node.posX - groupMinX[gi]) * (zoneW - tileSize) / rangeX
        else
            cx = zoneX + zoneW / 2
        end
        local cy
        if rangeY > 0 then
            cy = zoneTop + tileSize / 2
                + (node.posY - catMinY) * (zoneH - tileSize) / rangeY
        else
            cy = zoneTop + zoneH / 2
        end
        return cx, cy
    end

    -- The nameplates (1.0.23, FIX-1023 §1a — Treatment A,
    -- Thaxtin's pick: "then A it is"). Each tree's name rides a
    -- plate spanning its slot: the mock's dark ground, the name
    -- CENTRED on the plate at the panel's full label size in
    -- the tree's accent, a 2px accent underline along the
    -- plate's bottom edge, and the tree's points tally after
    -- the name in cream — the same Model.Split numbers the
    -- sub-label prints, so the tally moves in realtime because
    -- RenderTree recomposes the labels on every Refresh. The
    -- accents go by catalogue position (TREE_ACCENTS), the
    -- seats he judged on Warlock, on both tabs.
    self.groupLabels = self.groupLabels or {}
    self.groupPlates = self.groupPlates or {}
    self.groupUnderlines = self.groupUnderlines or {}
    for _, l in ipairs(self.groupLabels) do l:Hide() end
    for _, t in ipairs(self.groupPlates) do t:Hide() end
    for _, t in ipairs(self.groupUnderlines) do t:Hide() end
    local splitNow = Model.Split(build, catalog)
    for gi, group in ipairs(catalog.groups) do
        local slotW = (groupCols[gi] or 0) * cellW
        local accent = TREE_ACCENTS[gi] or TREE_ACCENTS[1]
        local plate = self.groupPlates[gi]
        if not plate then
            plate = region:CreateTexture(nil, "BACKGROUND")
            plate:SetColorTexture(PLATE_GROUND[1], PLATE_GROUND[2],
                PLATE_GROUND[3], 1)
            self.groupPlates[gi] = plate
        end
        plate:SetPoint("TOPLEFT", region, "TOPLEFT", groupX[gi], 0)
        plate:SetSize(slotW, 20)
        plate:Show()
        local underline = self.groupUnderlines[gi]
        if not underline then
            underline = region:CreateTexture(nil, "ARTWORK")
            self.groupUnderlines[gi] = underline
        end
        underline:SetColorTexture(accent.line[1], accent.line[2],
            accent.line[3], 1)
        underline:SetPoint("TOPLEFT", region, "TOPLEFT", groupX[gi], -18)
        underline:SetSize(slotW, 2)
        underline:Show()
        local label = self.groupLabels[gi]
        if not label then
            label = region:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            self.groupLabels[gi] = label
        end
        label:SetPoint("TOPLEFT", region, "TOPLEFT", groupX[gi], -3)
        label:SetWidth(slotW)
        label:SetJustifyH("CENTER")
        label:SetTextColor(accent.text[1], accent.text[2], accent.text[3])
        label:SetText(group.name .. "|cff" .. TALLY_HEX .. " · "
            .. tostring(splitNow[gi] or 0) .. "|r")
        label:Show()
    end

    local tileCenter = {}
    for _, nodeID in ipairs(catalog.nodeOrder) do
        local node = catalog.nodes[nodeID]
        local ncx, ncy = NodeCentre(node)
        local tx = math.floor(ncx - tileSize / 2 + 0.5)
        local ty = -math.floor(ncy - tileSize / 2 + 0.5)
        local tile = CreateFrame("Button", nil, region)
        tile:SetSize(tileSize, tileSize)
        tile:SetPoint("TOPLEFT", region, "TOPLEFT", tx, ty)
        tile:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local icon = tile:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(tile)
        local entry = build.nodes[nodeID] and node.entryByID[build.nodes[nodeID].entry]
            or node.entries[1]
        if entry and entry.icon then icon:SetTexture(entry.icon) end
        tile.icon = icon
        local rankText = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        -- The rank rides the tile's foot (1.0.12), the game's own
        -- talent-frame shape — a row is the tile plus a gap now,
        -- not the tile plus a label line under it, which is what
        -- the fit math above is built on.
        rankText:SetPoint("BOTTOM", tile, "BOTTOM", 0, 1)
        rankText:SetWidth(tileSize)
        rankText:SetJustifyH("CENTER")
        -- The rank text rides OVERLAY 2 (1.0.25, FIX-1025 §1h):
        -- above the next-point marker's pulse, so the pulse
        -- never washes the rank at the tile's foot.
        rankText:SetDrawLayer("OVERLAY", 2)
        tile.rankText = rankText
        -- The guide's next-point marker (1.0.26, FIX-1026 item
        -- 2). The 1.0.25 marker wore an atlas that does not exist
        -- on the Forever client and rendered as nothing —
        -- Thaxtin live: "shadowbolt is showing nothing". It is
        -- rebuilt on the search badge's construction below, the
        -- one live-proven since 1.0.21: the game's own
        -- talents-search-match atlas, a dedicated texture plus an
        -- ADD-blend pulse texture driven by a repeating
        -- AnimationGroup (alpha 0 -> 0.5 -> 0, one second each
        -- way). Placement is the tile's TOP-LEFT corner — the
        -- search badge holds top-right, so when both show on one
        -- tile they read as two marks, never one (the brief's
        -- distinguishability rule; corner is the stated choice).
        -- Rank text stays OVERLAY 2, above the marker.
        local hl = tile:CreateTexture(nil, "OVERLAY")
        hl:SetAtlas("talents-search-match")
        hl:SetSize(28, 28)
        hl:SetPoint("CENTER", tile, "TOPLEFT", 0, 0)
        hl:SetDrawLayer("OVERLAY", 0)
        hl:Hide()
        tile.highlight = hl
        local hlPulseTex = tile:CreateTexture(nil, "OVERLAY")
        hlPulseTex:SetAtlas("talents-search-match")
        hlPulseTex:SetBlendMode("ADD")
        hlPulseTex:SetSize(28, 28)
        hlPulseTex:SetPoint("CENTER", tile, "TOPLEFT", 0, 0)
        hlPulseTex:SetDrawLayer("OVERLAY", 0)
        hlPulseTex:SetAlpha(0)
        hlPulseTex:Hide()
        tile.highlightPulseTex = hlPulseTex
        local hlPulse = hlPulseTex:CreateAnimationGroup()
        hlPulse:SetLooping("REPEAT")
        local hlUp = hlPulse:CreateAnimation("Alpha")
        hlUp:SetOrder(1)
        hlUp:SetFromAlpha(0)
        hlUp:SetToAlpha(0.5)
        hlUp:SetDuration(1)
        local hlDown = hlPulse:CreateAnimation("Alpha")
        hlDown:SetOrder(2)
        hlDown:SetFromAlpha(0.5)
        hlDown:SetToAlpha(0)
        hlDown:SetDuration(1)
        tile.highlightPulse = hlPulse
        -- The search badge (1.0.21 — SEARCH-PRESENTATION-STUDY:
        -- Thaxtin, from his screenshots of the game's own
        -- talent frame: search should light up "like standard
        -- blizzard UI with the flashy"). A DEDICATED texture —
        -- tile.highlight keeps its one job as the guide's
        -- next-point marker, and the pale action-button border
        -- stops being the search mark with this build. The art
        -- is the game's own: the atlas its talent template
        -- ships for exactly this purpose, worn at the tile's
        -- top-right corner, Blizzard's placement. The pulse is
        -- a second texture, same atlas, ADD blend, driven by a
        -- repeating AnimationGroup (alpha 0 -> 0.5 -> 0, one
        -- second each way — the template's construction, built
        -- in code), playing while the badge shows. That an
        -- addon texture can SetAtlas this atlas on this client
        -- is a NAMED LIVE-CHECK item (the brief's §4, first on
        -- the list) — ITCH already SetAtlases a game atlas from
        -- addon code on the minimap button and it renders live;
        -- if this one does not resolve, the fallback is a
        -- family-drawn magnifier, decided on that evidence.
        local badge = tile:CreateTexture(nil, "OVERLAY")
        badge:SetAtlas("talents-search-match")
        badge:SetSize(28, 28)
        badge:SetPoint("CENTER", tile, "TOPRIGHT", 0, 0)
        badge:Hide()
        tile.searchBadge = badge
        local pulse = tile:CreateTexture(nil, "OVERLAY")
        pulse:SetAtlas("talents-search-match")
        pulse:SetBlendMode("ADD")
        pulse:SetSize(28, 28)
        pulse:SetPoint("CENTER", tile, "TOPRIGHT", 0, 0)
        pulse:SetAlpha(0)
        pulse:Hide()
        tile.searchPulse = pulse
        local pulseGroup = pulse:CreateAnimationGroup()
        pulseGroup:SetLooping("REPEAT")
        local pulseUp = pulseGroup:CreateAnimation("Alpha")
        pulseUp:SetOrder(1)
        pulseUp:SetFromAlpha(0)
        pulseUp:SetToAlpha(0.5)
        pulseUp:SetDuration(1)
        local pulseDown = pulseGroup:CreateAnimation("Alpha")
        pulseDown:SetOrder(2)
        pulseDown:SetFromAlpha(0.5)
        pulseDown:SetToAlpha(0)
        pulseDown:SetDuration(1)
        tile.searchPulseGroup = pulseGroup
        tile:SetScript("OnEnter", TileTooltip(self, node))
        tile:SetScript("OnLeave", function() UI.HideNodeTip() end)
        local panel = self
        tile:SetScript("OnClick", function(_, button)
            panel:OnTileClick(node, button)
        end)
        self.tiles[nodeID] = tile
        tileCenter[nodeID] = { x = tx + tileSize / 2, y = -ty + tileSize / 2 }
        self:UpdateTile(node)
        if greyed[nodeID] then
            icon:SetVertexColor(0.35, 0.35, 0.35)
            icon:SetDesaturated(true)
        end
        if nextNode == nodeID then
            hl:Show()
            tile.highlightPulseTex:Show()
            tile.highlightPulse:Play()
        end
    end

    -- Connector lines (1.0.17 — Thaxtin, on the redesign mock:
    -- "need to have clear connections between the talent
    -- nodes", so the tree reads as a tree). One line for every
    -- edge in the catalogue — the edges the Adapter already
    -- reads with every node, stored on the parent pointing at
    -- the child in the probe-settled shape; no new game reads,
    -- no new data. The lines ride the region's BORDER draw
    -- layer, under the tiles. (1.0.19: 1.0.18 wrote "LOW" here
    -- — a frame-strata name in a draw-layer slot; the client
    -- validates the layer against the closed draw-layer set
    -- {BACKGROUND, BORDER, ARTWORK, OVERLAY, HIGHLIGHT} and
    -- threw on every refresh, aborting the render mid-loop.
    -- BORDER is the "one layer up" from BACKGROUND the 1.0.18
    -- brief wanted, in the vocabulary the slot speaks. See
    -- FIX-1019-DESKCHECK.md.) A path the build has spent
    -- points along —
    -- parent and child both held — draws brighter than an
    -- unspent path (the mock's item 11). 1.0.18 makes them read
    -- at a glance (Thaxtin's live pass: the 2px lines on the
    -- BACKGROUND layer at 0.6 alpha were a squint): 3px thick,
    -- one layer up, spent paths fully opaque, unspent paths
    -- brightened. Endpoints are the scaled tile centres, as the
    -- tiles are placed above.
    for _, nodeID in ipairs(catalog.nodeOrder) do
        local node = catalog.nodes[nodeID]
        for _, edge in ipairs(node.edges) do
            local a, b = tileCenter[nodeID], tileCenter[edge.target]
            if a and b then
                local tex = region:CreateTexture(nil, "BORDER")
                local dx, dy = b.x - a.x, b.y - a.y
                local len = math.sqrt(dx * dx + dy * dy)
                tex:SetTexture("Interface\\Buttons\\WHITE8x8")
                local parentPick = build.nodes[nodeID]
                local childPick = build.nodes[edge.target]
                if parentPick and (parentPick.rank or 0) > 0
                    and childPick and (childPick.rank or 0) > 0 then
                    tex:SetVertexColor(0.85, 0.74, 0.38, 1.0)
                else
                    tex:SetVertexColor(0.58, 0.55, 0.46, 0.85)
                end
                tex:SetSize(len, 3)
                tex:SetPoint("CENTER", region, "TOPLEFT", (a.x + b.x) / 2, -(a.y + b.y) / 2)
                if tex.SetRotation then
                    tex:SetRotation(math.atan2(dy, dx))
                end
                self.edgeTextures[#self.edgeTextures + 1] = tex
            end
        end
    end
end

function Panel:UpdateTile(node)
    local tile = self.tiles[node.ID]
    if not tile then return end
    local pick = self.build.nodes[node.ID]
    local rank = pick and pick.rank or 0
    local entry = pick and node.entryByID[pick.entry] or node.entries[1]
    if entry and entry.icon then tile.icon:SetTexture(entry.icon) end
    tile.rankText:SetText(string.format("%d/%d", rank,
        (entry and entry.maxRanks) or node.maxRanks or 0))
    if rank <= 0 then
        tile.icon:SetDesaturated(true)
        tile.icon:SetVertexColor(0.55, 0.55, 0.55)
    else
        tile.icon:SetDesaturated(false)
        tile.icon:SetVertexColor(1, 1, 1)
    end
    -- Search presentation (1.0.21 — the study's §4): TOTAL.
    -- Every call sets this tile's search state in both
    -- directions — alpha and badge — so a typed character, a
    -- deleted character and an emptied box all re-derive the
    -- whole tree's presentation from the current query through
    -- this one path, and clearing needs no code of its own.
    -- (Before this build UpdateTile only ever SHOWED its mark
    -- and was honest only because tiles are rebuilt whole.)
    -- A match stands at full alpha wearing the badge, its
    -- pulse playing; a non-match under an active query recedes
    -- to whole-tile alpha 0.35 — the peers' mechanism (Lazy
    -- Talents ships 0.35) — NEVER desaturation, which already
    -- means unspent here (above) and greyed-by-level in
    -- RenderTree: a ranked talent that doesn't match must not
    -- render like an unranked one. The connectors are region
    -- children, not tile children, so the alpha never reaches
    -- them; they stand while the tiles recede, by the study's
    -- proposal. tile.highlight is not touched here — the
    -- guide's marker is RenderTree's to show, and it keeps
    -- working during a search, on a matching tile and a
    -- dimmed one alike.
    local q = self.searchText
    local match = UI.SearchMatches(self.catalog, node, q)
    if match then
        tile:SetAlpha(1)
        tile.searchBadge:Show()
        tile.searchPulse:Show()
        if not tile.searchPulseGroup:IsPlaying() then
            tile.searchPulseGroup:Play()
        end
    else
        tile:SetAlpha((q and q ~= "") and 0.35 or 1)
        tile.searchBadge:Hide()
        tile.searchPulse:Hide()
        tile.searchPulseGroup:Stop()
    end
end

function Panel:OnTileClick(node, button)
    -- The live-build refusal stands for the LEFT panel only
    -- (1.0.25, FIX-1025 §1g): the seat rule at SetBuild means
    -- the right panel never holds a live-sourced build — what
    -- seats there converts to a sandbox copy at the seat — so
    -- a right-panel click is an ordinary edit attempt judged
    -- by the edit rules below, and this refusal can no longer
    -- fire there. On the left it stands exactly as it did:
    -- the live build is read, never edited, and the road to
    -- planning is the Copy button.
    if not self:IsEditable() and self.side == "left" then
        self.status = "That panel holds your live build — copy it to the other panel to plan changes."
        self:Refresh()
        return
    end
    local shift = IsShiftKeyDown and IsShiftKeyDown()
    if shift and #node.entries > 1 then
        local pick = self.build.nodes[node.ID]
        local current = pick and pick.entry or Model.EntryForAdd(self.build, node)
        local nextEntry = nil
        for i, e in ipairs(node.entries) do
            if e.entryID == current then
                nextEntry = node.entries[(i % #node.entries) + 1]
                break
            end
        end
        self:PushUndo()
        local ok, reason = Model.TrySwitchChoice(self.catalog, self.build, node.ID,
            nextEntry and nextEntry.entryID)
        if not ok then
            table.remove(self.undoStack)
            self.status = reason
        else
            self.status = "Choice switched: " .. (nextEntry.name or "")
        end
        self:Refresh()
        return
    end
    if button == "RightButton" then
        self:PushUndo()
        local ok, reason = Model.TryRemovePoint(self.catalog, self.build, node.ID)
        if not ok then
            table.remove(self.undoStack)
            self.status = reason
        else
            self.status = ""
        end
    else
        self:PushUndo()
        local ok, reason = Model.TryAddPoint(self.catalog, self.build, node.ID,
            Model.EntryForAdd(self.build, node))
        if not ok then
            table.remove(self.undoStack)
            self.status = reason
        else
            self.status = ""
        end
    end
    self:Refresh()
end

-- The first segment of an imported build's header (1.0.23,
-- FIX-1023 §1b): the source the build arrived with. An imported
-- build's stored label is either AutoName's product — "<source>
-- — <tree> — a/b/c", or "<source> — a/b/c" since the tie rule —
-- or an ITCH string's carried name standing alone. The header
-- recomposes the tail from the build's current points, so the
-- stored label is read for its first segment only; a carried
-- name is the whole label.
local function ImportFirstSegment(label)
    if type(label) ~= "string" or label == "" then return nil end
    local first = label:match("^(.-) — .- — %d+/%d+/%d+$")
        or label:match("^(.-) — %d+/%d+/%d+$")
    return first or label
end

-- ---------------------------------------------------------------------------
-- Panel refresh
-- ---------------------------------------------------------------------------
function Panel:Refresh()
    if not self.build then
        self.titleLabel:SetText("")
        self.subLabel:SetText("")
        -- The status line paints in the no-build state too
        -- (1.0.11): that is precisely when the status matters —
        -- a failed read's reason lives in self.status, and the
        -- old early return above this line is why the
        -- 2026-12-20 failure could never reach the screen.
        self.statusLabel:SetText(self.status or "")
        UI.RefreshBand(self.kind)
        return
    end
    local srcNames = {
        live = "Live", sandbox = "Sandbox", imported = "Imported", saved = "Saved",
    }
    -- The header is COMPOSED here, at every Refresh (1.0.23,
    -- FIX-1023 §1b — Thaxtin: the left pane should state what
    -- the spec is "just like the right pane with wowhead, icy
    -- veins etc", and the sandbox should get "the same
    -- treatment changing in realtime"). One shape for every
    -- panel — <first segment> — <top tree> — <a / b / c> — the
    -- tail recomputed from the build's points by the one
    -- composition (Model.AutoName, tie rule included), so the
    -- header moves with every edit because Refresh does. The
    -- first segment: the state word for Live and Sandbox; for
    -- an import, the source it arrived with (or the name an
    -- ITCH string carried, which stands in the source's seat);
    -- for a save, its save name — a name the player chose is
    -- the build's identity. The stored build.label is NOT
    -- rewritten: it still seeds the Save dialog's suggestion
    -- and the ITCH string's carried name, and stored names
    -- never rewrite.
    -- The state word wears its colour in both seats it leads
    -- (§1c): this title's first segment and the sub-label's
    -- leading word, one mapping keyed on the build's source.
    local srcWord = srcNames[self.build.source] or self.build.source or ""
    local stateHex = STATE_HEX[self.build.source]
    local function coloured(word)
        if stateHex and word ~= "" then
            return "|cff" .. stateHex .. word .. "|r"
        end
        return word
    end
    local firstSeg
    if self.build.source == "live" or self.build.source == "sandbox" then
        firstSeg = srcWord
    elseif self.build.source == "imported" then
        firstSeg = ImportFirstSegment(self.build.label) or srcWord
    else
        firstSeg = self.build.label or srcWord
        -- The doubled tail (1.0.25, FIX-1025 §1e — Thaxtin's
        -- live pass on 1.0.24: the save accepted under its
        -- suggested name printed the tail twice, once inside
        -- the stored name and once appended by the
        -- composition). The tail AutoName is about to append
        -- for THIS build is recomputed — AutoName with an
        -- empty first segment returns exactly the appended
        -- part — and when the stored label ends with that
        -- exact string, the first segment is the label minus
        -- it: the composition appends it back, the header
        -- equals the stored name, the tail stands once, and
        -- the colour boundary falls where a bare-named save
        -- of the same build already puts it. Recompute-and-
        -- compare, not a suffix pattern: a pattern cannot
        -- tell this build's tail from another build's and
        -- would silently shorten a name a player chose. A
        -- bare name, another build's tail, or an edited save
        -- whose points no longer match its name stands whole
        -- and gains the true tail, as the composition always
        -- did. Stored names are never rewritten — the check
        -- lives in the header composition only.
        if self.catalog and type(self.build.label) == "string" then
            local suffix = Model.AutoName(self.build, self.catalog, "")
            if suffix ~= "" and #self.build.label > #suffix
                and self.build.label:sub(-#suffix) == suffix then
                firstSeg = self.build.label:sub(1,
                    #self.build.label - #suffix)
            end
        end
    end
    if self.catalog then
        local composed = Model.AutoName(self.build, self.catalog, firstSeg)
        self.titleLabel:SetText(coloured(firstSeg)
            .. composed:sub(#firstSeg + 1))
    else
        -- No catalogue (the aborted-load state): no tail can
        -- be composed; the stored label stands as it did.
        self.titleLabel:SetText(self.build.label or "")
    end
    local placed = Model.PointsPlaced(self.build)
    -- A panel can hold a build with no catalogue when a load
    -- aborted mid-sequence (1.0.19: the state the connector
    -- throw left the right panel in — Copy then walked this
    -- Refresh into Model.Split with a nil catalogue and threw
    -- in turn). The split renders empty instead of throwing:
    -- the same precondition ImportInto guards explicitly, and
    -- RenderTree below already guards it the same way.
    local split = ""
    if self.catalog then
        split = Model.SplitString(self.build, self.catalog)
    end
    local orderNote = self.build.orderDerived and " · point order derived" or ""
    self.subLabel:SetText(string.format("%s · %d points placed · %s%s",
        coloured(srcWord),
        placed, split, orderNote))
    self.statusLabel:SetText(self.status or "")
    self:RenderTree()
    UI.RefreshBand(self.kind)
    UI.RefreshGuideBar(self.kind)
end

function UI.GetOtherPanel(panel)
    local page = UI.pages[panel.kind]
    if not page then return nil end
    return panel.side == "left" and page.right or page.left
end

-- ---------------------------------------------------------------------------
-- Live loading
-- ---------------------------------------------------------------------------
function UI.FetchCatalog(kind)
    if kind == "legacy" then
        return ITCH.Adapter.FetchLegacyCatalog()
    end
    return ITCH.Adapter.FetchClassCatalog()
end

-- ---------------------------------------------------------------------------
-- Read triggering (1.0.11 — the read restart; the study's timing
-- and failure behaviour). The 1.0.10 read happened at exactly two
-- moments — window open and button click — so one bad moment was
-- the whole failure, repeated identically by every click. Now:
--   * PRE-READ at login / entering world, delayed so the trait
--     system has settled (Lazy's login+3s, Talents Forever's
--     entering-world+2s shape): the catalog is normally already
--     in hand before the window is ever opened.
--   * COMBAT: the class-talent read does not run in combat (FTM
--     refuses, Lazy queues). A read asked for in combat defers
--     to PLAYER_REGEN_ENABLED, and the panel says so.
--   * FRESH AT USE: opening the window uses the pre-read only
--     while it is current; the Live button always re-runs the
--     full chain (it is a real retry, never the cached failure).
--   * STAYING CURRENT: the peer-consensus trait event set
--     invalidates the pre-read and refreshes shown panels,
--     bursts coalesced through a zero-delay timer (Adventurer).
-- ---------------------------------------------------------------------------
UI.preRead = {}        -- kind -> { catalog=, err=, stamp= }
UI.preReadStamp = 0    -- bumped by every trait event
UI.combatDeferred = false

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end
UI.InCombat = InCombat

local function DoPreRead()
    if InCombat() then
        UI.combatDeferred = true
        return
    end
    for _, kind in ipairs({ "talents", "legacy" }) do
        local catalog, err = UI.FetchCatalog(kind)
        UI.preRead[kind] = { catalog = catalog, err = err, stamp = UI.preReadStamp }
    end
end
UI.DoPreRead = DoPreRead

-- Reload the live panels of any loaded page (the event path; the
-- pre-read invalidation above is what makes the reload honest).
local function ReloadLivePanels()
    if not UI.frame then return end
    for _, kind in ipairs({ "talents", "legacy" }) do
        local page = UI.pages[kind]
        if page and page.loaded then
            for _, p in ipairs({ page.left, page.right }) do
                if p.build and p.build.source == "live" then
                    UI.LoadLiveInto(p)
                end
            end
            UI.RefreshAll(kind)
        end
    end
end

local refreshQueued = false
local function QueueLiveRefresh()
    if refreshQueued then return end
    refreshQueued = true
    local function run()
        refreshQueued = false
        ReloadLivePanels()
    end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(0, run)
    else
        run()
    end
end
UI.QueueLiveRefresh = QueueLiveRefresh

local readEvents = CreateFrame("Frame")
UI.readEvents = readEvents
for _, ev in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
    "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED",
    "TRAIT_TREE_CURRENCY_INFO_UPDATED", "CHARACTER_POINTS_CHANGED",
    "PLAYER_TALENT_UPDATE", "PLAYER_LEVEL_UP",
    "ACTIVE_COMBAT_CONFIG_CHANGED",
}) do
    -- Registered one by one under pcall (the peers' shape): an
    -- event this client build doesn't carry must not stop the
    -- rest from registering.
    pcall(function() readEvents:RegisterEvent(ev) end)
end
readEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        if C_Timer and type(C_Timer.After) == "function" then
            C_Timer.After(2, DoPreRead)
        else
            DoPreRead()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if UI.combatDeferred then
            UI.combatDeferred = false
            DoPreRead()
            QueueLiveRefresh()
        end
    else
        UI.preReadStamp = UI.preReadStamp + 1
        QueueLiveRefresh()
    end
end)

function UI.LoadLiveInto(panel, usePreRead)
    -- Combat deferral (talents only — Legacy's read is untouched
    -- by the restart and worked in combat states the talent read
    -- didn't; the deferral the study proved is the talent one).
    if panel.kind == "talents" and InCombat() then
        UI.combatDeferred = true
        Note("error", "talent read deferred: asked during combat")
        panel.status = "In combat — your build will load when combat ends."
        panel:Refresh()
        return false
    end
    local catalog, err
    local pre = usePreRead and UI.preRead[panel.kind]
    if pre and pre.catalog and pre.stamp == UI.preReadStamp then
        catalog = pre.catalog
    else
        catalog, err = UI.FetchCatalog(panel.kind)
        UI.preRead[panel.kind] =
            { catalog = catalog, err = err, stamp = UI.preReadStamp }
    end
    if not catalog then
        panel.status = "Couldn't read your " ..
            (panel.kind == "legacy" and "Legacy trees" or "talents") .. ": " .. (err or "")
        panel:Refresh()
        return false
    end
    panel.catalog = catalog
    panel:SetBuild(Model.BuildFromCatalog(catalog,
        panel.kind == "legacy" and "Live Legacy" or "Live"))
    panel.isGuideTarget = false
    -- A partial read — or a read taken while uncommitted changes
    -- sit in the game's own window — says so on the panel. The
    -- build itself is shown either way (1.0.11: partial renders).
    local notes = {}
    if catalog.partial then
        notes[#notes + 1] = string.format(
            "%d talents couldn't be read — the rest of your build is shown.",
            #(catalog.skipped or {}))
    end
    if catalog.stagedChanges then
        notes[#notes + 1] =
            "You have unapplied changes in the game's talent window — showing your committed build."
    end
    panel.status = table.concat(notes, " ")
    panel:Refresh()
    return true
end

-- Keep both panels of a page on the same catalog (the tree is the same;
-- only the builds differ).
function UI.ShareCatalog(page, catalog)
    page.left.catalog = catalog
    page.right.catalog = catalog
end

-- ---------------------------------------------------------------------------
-- Import / export / save / load — logic first (the popups call these).
-- ---------------------------------------------------------------------------
function UI.ImportInto(panel, text)
    if not panel.catalog then
        panel.status = "Load a build first so ITCH knows the tree."
        panel:Refresh()
        return false
    end
    local build, noteOrErr = IE.Parse(text, panel.catalog)
    if not build then
        panel.status = "Import refused: " .. (noteOrErr or "unreadable string")
        panel:Refresh()
        return false, noteOrErr
    end
    panel:PushUndo()
    panel:SetBuild(build)
    panel.status = "Imported." .. (noteOrErr and (" Note: " .. noteOrErr .. ".") or "")
    panel:Refresh()
    return true
end

-- ExportFrom(panel, format) -> string, name | nil, errorText
-- The second return is the build's export name (1.0.7, scope ledger
-- L54 — IE.ExportName): the popup shows it with the string for every
-- format. Only the ITCH string carries the name inside it; the
-- foreign formats show it as the popup's label only.
function UI.ExportFrom(panel, format)
    if not panel.catalog or not panel.build then
        return nil, "no build in this panel"
    end
    local name = IE.ExportName(panel.catalog, panel.build)
    if format == "gamestring" then
        -- The game's string is generated by the game itself and only
        -- exists for the live configuration.
        if panel.build.source ~= "live" then
            return nil, "the game's own string can only be made from your live build — it is generated by the game"
        end
        local s = ITCH.Adapter.GameExportString(panel.catalog.configID)
        if not s then return nil, "the game didn't return a build string" end
        return s, name
    end
    local s, err = IE.Encode(format, panel.catalog, panel.build)
    if not s then return nil, err end
    return s, name
end

function UI.SavePanel(panel, name)
    if not panel.build then return false, "no build in this panel" end
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then
        name = Model.AutoName(panel.build, panel.catalog, "Saved")
    end
    local rec = Model.ToRecord(panel.build)
    local ok = Store.SaveBuild(panel.kind, panel.catalog.classFile, name, rec)
    if ok then
        panel.status = "Saved as \"" .. name .. "\"."
        panel:Refresh()
    end
    return ok, name
end

function UI.LoadSaveInto(panel, name, asGuide)
    local rec = Store.GetSave(panel.kind, panel.catalog.classFile, name)
    if not rec then
        panel.status = "That save no longer exists."
        panel:Refresh()
        return false
    end
    local build = Model.FromRecord(rec, name)
    local ok, reason = Model.Validate(panel.catalog, build)
    if not ok then
        panel.status = "That save doesn't fit this tree anymore: " .. reason
        panel:Refresh()
        return false
    end
    if asGuide then
        Guide.Lock(panel.kind, build, "save \"" .. name .. "\"", panel.catalog)
        panel.status = "Save \"" .. name .. "\" set as the build to follow."
    else
        panel:PushUndo()
        panel:SetBuild(build)
        panel.status = "Loaded save \"" .. name .. "\"."
    end
    panel:Refresh()
    UI.RefreshAll(panel.kind)
    return true
end

-- ---------------------------------------------------------------------------
-- Guide wiring
-- ---------------------------------------------------------------------------
UI.guideStatus = { talents = nil, legacy = nil }

-- Lock / Unlock from the guide row (1.0.17): the row's button
-- locks the build the guide would follow — the panel that does
-- NOT hold the live build when exactly one panel does (the plan
-- beside your live build); when only the live build is loaded
-- it locks that (Thaxtin's approved mock locks the live build
-- itself); otherwise the right panel's build, else the left's.
function UI.ToggleGuideFromBar(page)
    local kind = page.kind
    if Guide.IsLocked(kind) then
        Guide.Unlock(kind)
        page.left.isGuideTarget = false
        page.right.isGuideTarget = false
    else
        local cand = nil
        local leftLive = page.left.build and page.left.build.source == "live"
        local rightLive = page.right.build and page.right.build.source == "live"
        if leftLive and not rightLive and page.right.build then
            cand = page.right
        elseif rightLive and not leftLive and page.left.build then
            cand = page.left
        elseif page.right.build then
            cand = page.right
        elseif page.left.build then
            cand = page.left
        end
        if cand then
            local desc = cand.build.source == "live" and "your live build"
                or cand.build.label or "a build"
            Guide.Lock(kind, cand.build, desc, cand.catalog)
            cand.isGuideTarget = true
            local other = UI.GetOtherPanel(cand)
            if other then other.isGuideTarget = false end
        end
    end
    UI.RefreshAll(kind)
end

-- The More menu (1.0.17–1.0.24) is REMOVED whole (1.0.25,
-- FIX-1025 §1i): its four entries stand as the right panel's
-- own buttons now, in the menu's order, bound to the right
-- panel — see Panel.new. GetMoreMenu, ToggleMoreMenu and
-- HideMoreMenu die with it, and with them FIX-1025's struck
-- §1d (the menu's outside-click dismissal), whose subject no
-- longer exists.

function UI.RefreshGuide(kind)
    local page = UI.pages[kind]
    if not page then return end
    -- The live build for status: whichever panel currently holds it.
    local livePanel = nil
    for _, p in ipairs({ page.left, page.right }) do
        if p.build and p.build.source == "live" then livePanel = p break end
    end
    if not livePanel or not livePanel.catalog then
        UI.guideStatus[kind] = nil
        if kind == "talents" then UI.RefreshSubtitle() end
        return
    end
    UI.guideStatus[kind] = Guide.Status(kind, livePanel.catalog, livePanel.build)
    if kind == "talents" then UI.RefreshSubtitle() end
end

-- Functional subtitle (Thaxtin ruling 2026-12-26: subtitle under
-- title ALL functional): live spec split, follow state, next
-- point. Reads the talents page live panel + guide status; before
-- the page loads it states the follow state alone, never a pitch.
function UI.RefreshSubtitle()
    if not UI.subtitleLabel then return end
    local parts = {}
    local page = UI.pages and UI.pages.talents
    local livePanel = nil
    if page then
        for _, p in ipairs({ page.left, page.right }) do
            if p.build and p.build.source == "live" then
                livePanel = p break
            end
        end
    end
    if livePanel and livePanel.catalog
            and Model.PointsPlaced(livePanel.build) > 0 then
        local split, names = Model.Split(livePanel.build, livePanel.catalog)
        local bestGi, best, digits = 1, -1, {}
        for gi in ipairs(livePanel.catalog.groups) do
            digits[#digits + 1] = tostring(split[gi])
            if split[gi] > best then best, bestGi = split[gi], gi end
        end
        parts[#parts + 1] = (names[bestGi] or "") .. " " ..
            table.concat(digits, "/")
    end
    if Guide.IsLocked("talents") then
        local desc = (Store.GetGuide("talents") or {}).sourceDesc or "a build"
        local st = UI.guideStatus and UI.guideStatus.talents
        local follow = "Following: " .. desc
        if st and st.complete then
            follow = follow .. " · complete"
        elseif st and st.nextNode and page then
            local catalog = page.left.catalog or page.right.catalog
            local name = catalog and Model.NodeName(catalog, st.nextNode)
            if name then follow = follow .. " · Next point: " .. name end
        end
        parts[#parts + 1] = follow
    else
        parts[#parts + 1] = "Not following a build"
    end
    UI.subtitleLabel:SetText(table.concat(parts, " · "))
end

function UI.RefreshGuideBar(kind)
    local page = UI.pages[kind]
    if not page or not page.guideText then return end
    UI.RefreshGuide(kind)
    local st = UI.guideStatus[kind]
    local locked = Guide.IsLocked(kind)
    -- The state buttons carry the settled words (scope ledger
    -- L42, as amended 1.0.25 by FIX-1025 §1f): Follow or
    -- Unfollow by state, Auto: On / Auto: Off. Follow and Auto
    -- stay separate states.
    SetButtonText(page.lockBtn, locked and "Unfollow" or "Follow")
    local auto = Guide.IsAuto(kind)
    SetButtonText(page.autoBtn, "Auto: " .. (auto and "On" or "Off"))
    -- The level slider is shown ONLY while a guide is locked
    -- (the approved mock, item 3): with no guide there is
    -- nothing for it to grey (L25–L26 behaviour unchanged).
    if page.levelWidgets then
        local showLevel = locked and not (st and st.classMismatch)
        for _, w in ipairs(page.levelWidgets) do w:SetShown(showLevel) end
    end
    if kind == "talents" and page.levelValue and locked then
        local lvl = Guide.GetLevel(kind, ITCH.Adapter.PlayerLevel())
        page.levelValue:SetText(tostring(lvl))
        page.levelSlider:SetValue(lvl)
    end
    -- The follow row is ONE plain sentence a stranger can read
    -- (1.0.17): what is being followed, and the next point.
    -- The wording is follow throughout (1.0.23, FIX-1023 §1e —
    -- Thaxtin, three times over: "still dont understand the
    -- guide terminology"; the no-lock sentence is his, picked
    -- word for word).
    if not locked then
        page.guideText:SetText(kind == "legacy"
            and UI.LegacyPointsLine(page)
            or "No build picked to follow yet. Press Follow on any build, and ITCH will point to the next talent that build takes as you level.")
        return
    end
    local desc = (Store.GetGuide(kind) or {}).sourceDesc or "a build"
    if not st then
        page.guideText:SetText("Following: " .. desc ..
            " — your live build in the left panel shows your progress toward it.")
        return
    end
    if st.classMismatch then
        page.guideText:SetText("Following: " .. desc ..
            (st.guideClassName
                and " — that build is for another class (" ..
                    st.guideClassName .. "), so ITCH can't point to" ..
                    " its next point on this character."
                or " — that build doesn't fit this character's" ..
                    " class tree, so ITCH can't point to its next" ..
                    " point here."))
        return
    end
    if st.divergence then
        page.guideText:SetText("Following problem — " .. st.divergence ..
            ". ITCH can't follow it until your live build is inside it again.")
        return
    end
    local text = "Following: " .. desc
    if st.complete then
        text = text .. " · Follow complete — every point in it is in your live build."
    elseif st.nextNode then
        local catalog = (page.left.catalog or page.right.catalog)
        local name = catalog and Model.NodeName(catalog, st.nextNode) or "?"
        text = text .. " · Next point: " .. name .. " (highlighted in both panels)."
    end
    if kind == "legacy" then
        text = text .. " " .. UI.LegacyPointsLine(page)
        if st.nextNode then
            local catalog = (page.left.catalog or page.right.catalog)
            local node = catalog and catalog.nodes[st.nextNode]
            if node and catalog.groups[node.groupIndex]
                and catalog.groups[node.groupIndex].name == "Professions" then
                local profs = ITCH.Adapter.FetchProfessions()
                local parts = {}
                for _, pr in ipairs(profs) do
                    parts[#parts + 1] = string.format("%s %d/%d", pr.name, pr.rank, pr.maxRank)
                end
                if #parts > 0 then
                    text = text .. " Progress: " .. table.concat(parts, " · ")
                end
            end
        end
    end
    page.guideText:SetText(text)
end

function UI.LegacyPointsLine(page)
    local catalog = page.left.catalog or page.right.catalog
    if not catalog then return "" end
    local cap = catalog.cap and tostring(catalog.cap) or "?"
    return string.format("Legacy points: %d spent on this character · %d unspent · per-character cap %s (read live).",
        catalog.spent or 0, catalog.unspent or 0, cap)
end

-- ---------------------------------------------------------------------------
-- The summary band (1.0.17 — the redesign; L17 as amended). One
-- band under the panels in three columns — left summary | GAIN /
-- LOSS | right summary — rows aligned line for line by
-- construction: each row is one frame holding the row's three
-- cells, so a wrapped line grows its own row and the columns
-- can never drift apart. The recomputation and gained/lost/
-- changed keying are the compare block's, unchanged (Summary.
-- BandRows over Summary.BuildLines); only the home moved — the
-- under-panel Compare block is gone, and its 1.0.13 heading
-- derivation (name the panels from what they hold at render
-- time, never assume) lives on in the band's column headings.
-- ---------------------------------------------------------------------------
-- Column geometry inside the band's scroll child. The scroll
-- frame spans the panels' own span (page x 10..1354), so child
-- x = 0 is the left panel's left edge and the right panel ends
-- at child 1344. 1.0.18 (Thaxtin's live pass on 1.0.17 — the
-- figures grouped with the left summary, and the band's text
-- hugged the border): two corrections, both by construction.
-- The 18px scrollbar reserve comes off the band AS A WHOLE —
-- 9px inside each outer edge — where 1.0.17 took it out of the
-- right cell alone and left the band's centre ~9px left of the
-- panels' centre; and both summary cells carry the same 10px
-- inset every panel text carries (title, buttons, status all
-- sit at panel x 10), where the band's text started flush with
-- the border.
-- 1.0.20 (FIX-1020 §1b): the middle column widens from 104 to
-- 200 — it had been fitted to the gap between the panels and
-- never to its text, and its figures wrapped over the next
-- row (the middle cell wrapped like the side cells while the
-- row-height formula never counted it). The cost is 48px from
-- each side cell (602 -> 554); side lines wrap a little sooner,
-- a cost the layout already absorbs because side rows grow for
-- wrapped lines. What does NOT move: the middle cell
-- (572..772) still centres at 672, the exact midpoint of the
-- gap between the panels (612..732 in child coordinates), and
-- the 8px gutters between the cells. The left cell spans
-- 10..564, the right 780..1334 — the band's outer edges are
-- where they always were.
local BAND_COLS = {
    left = { x = 10, w = 554 },
    mid = { x = 572, w = 200 },
    right = { x = 780, w = 554 },
}
UI.BAND_COLS = BAND_COLS
-- The producer's budget rides this column: floor(mid width / 7)
-- = 28 characters, the bench's per-character model. Summary has
-- never heard of BAND_COLS — UI owns the width and hands
-- Summary the number (FIX-1020 §1b).
Summary.DeltaBudget = math.floor(BAND_COLS.mid.w / 7)
-- Fixed wide summary band (1.0.34, Thaxtin live 2026-12-24:
-- "just keep it wide no reason to make it narrower"). The
-- 1.0.26 drag handles are scrapped; the band stands at the
-- proven geometry (side 554, mid 200) on both tabs. Wider
-- sides (ceiling was 584) would narrow the middle column to
-- its 140 floor and re-squish the gain/loss figures the 200
-- width was bought for in 1.0.20. A bandSideWidth value in an
-- old save is simply never read again.
local BAND_CONTENT_W = PAGE_W - 20
local DELTA_COLOURS = { gain = DELTA_GAIN, loss = DELTA_LOSS, change = DELTA_CHANGE }

local function BandPanelName(panel, fallback)
    if not panel.build then return fallback end
    local srcNames = {
        live = "Live", sandbox = "Sandbox", imported = "Imported", saved = "Saved",
    }
    return srcNames[panel.build.source] or panel.build.source or fallback
end

local function BandCellText(line, q)
    if not line then return "" end
    -- Display text: the line's icon and its name in gold
    -- (Summary.DisplayText). The search still matches the plain
    -- words — never the markup — as the per-panel summary's did.
    local t = Summary.DisplayText(line)
    if q and q ~= "" and line.text:lower():find(q, 1, true) then
        t = "|cffffff00>> " .. t .. "|r"
    end
    return t
end

local function BandRowMatches(row, q)
    if not q or q == "" then return false end
    if row.left and row.left.text:lower():find(q, 1, true) then return true end
    if row.right and row.right.text:lower():find(q, 1, true) then return true end
    return false
end

function UI.RefreshBand(kind)
    local page = UI.pages[kind]
    if not page or not page.bandBox then return end
    local a, b = page.left, page.right
    page.bandLeftTitle:SetText(BandPanelName(a, "Left panel") .. " — Summary")
    page.bandRightTitle:SetText(BandPanelName(b, "Right panel") .. " — Summary")
    -- The middle columns' captions derive the same way, at the
    -- same moment (1.0.21): each names the panel its column
    -- works, from what that panel holds now, the arrow
    -- pointing at its panel.
    if page.colLeftCaption then
        page.colLeftCaption:SetText("< " .. BandPanelName(a, "Left panel"))
    end
    if page.colRightCaption then
        page.colRightCaption:SetText(BandPanelName(b, "Right panel") .. " >")
    end
    local rows
    -- b.catalog joins the not-ready condition in 1.0.19: a
    -- panel can hold a build with no catalogue (the post-abort
    -- state Panel:Refresh's split guard now tolerates), and
    -- BuildLines on a nil catalogue throws in Summary — the
    -- band's own not-ready message is the honest render.
    if not a.build or not b.build or not a.catalog or not b.catalog then
        rows = { { message = "Load builds into both panels to compare them." } }
    else
        local linesA = Summary.BuildLines(a.catalog, a.build)
        local linesB = Summary.BuildLines(b.catalog, b.build)
        if #linesA == 0 and #linesB == 0 then
            rows = { { message = "No points placed — nothing to summarise." } }
        else
            rows = Summary.BandRows(linesA, linesB)
        end
    end
    local content = page.bandBox.content
    local q = a.searchText
    local y = 0
    for i, row in ipairs(rows) do
        local rf = page.bandRows[i]
        if not rf then
            rf = { frame = CreateFrame("Frame", nil, content) }
            local function cell(col, justify, wrap)
                local fs = rf.frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                fs:SetPoint("TOPLEFT", rf.frame, "TOPLEFT", col.x, 0)
                fs:SetWidth(col.w)
                fs:SetJustifyH(justify)
                fs:SetWordWrap(wrap)
                fs:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
                return fs
            end
            -- The middle cell never wraps (1.0.20, FIX-1020 §1b):
            -- its figure is one line by construction — produced
            -- under the column's budget — so its height can no
            -- longer exceed the row the side cells set. The side
            -- cells keep wrapping; the row-height formula below
            -- counts them, as it always has.
            rf.leftText = cell(BAND_COLS.left, "LEFT", true)
            rf.midText = cell(BAND_COLS.mid, "CENTER", false)
            rf.rightText = cell(BAND_COLS.right, "LEFT", true)
            page.bandRows[i] = rf
        end
        -- Cell geometry re-seats from BAND_COLS on every refresh
        -- (1.0.26 item 13): rows built under an older width
        -- follow a drag without a rebuild.
        for _, pair in ipairs({
            { rf.leftText, BAND_COLS.left }, { rf.midText, BAND_COLS.mid },
            { rf.rightText, BAND_COLS.right } }) do
            pair[1]:ClearAllPoints()
            pair[1]:SetPoint("TOPLEFT", rf.frame, "TOPLEFT", pair[2].x, 0)
            pair[1]:SetWidth(pair[2].w)
        end
        rf.frame:ClearAllPoints()
        rf.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        rf.frame:SetSize(BAND_CONTENT_W, 14)
        rf.frame:Show()
        if row.message then
            rf.leftText:SetText(row.message)
            rf.midText:SetText("")
            rf.rightText:SetText("")
            rf.row = nil
        else
            rf.leftText:SetText(BandCellText(row.left, q))
            rf.rightText:SetText(BandCellText(row.right, q))
            if row.kind == "same" then
                -- A same line shows nothing of its own; the
                -- faint dash holds the row for the eye (the
                -- approved mock, item 6).
                rf.midText:SetText("—")
                rf.midText:SetTextColor(DELTA_SAME[1], DELTA_SAME[2], DELTA_SAME[3])
            else
                local dt = row.delta or ""
                -- Search reaches the middle column's rows by
                -- their line (L27): a row either side matches
                -- lights its figure too.
                if BandRowMatches(row, q) then
                    dt = "|cffffff00" .. dt .. "|r"
                end
                rf.midText:SetText(dt)
                local c = DELTA_COLOURS[row.deltaKind] or CREAM
                rf.midText:SetTextColor(c[1], c[2], c[3])
            end
            rf.row = row
        end
        local h = math.max(rf.leftText:GetStringHeight() or 12,
            rf.rightText:GetStringHeight() or 12, 14)
        rf.frame:SetSize(BAND_CONTENT_W, h)
        y = y + h + 2
    end
    for i = #rows + 1, #page.bandRows do page.bandRows[i].frame:Hide() end
    content:SetSize(BAND_CONTENT_W, math.max(y, page.bandBox.h))
    if page.bandBox.scroll.UpdateScrollChildRect then
        page.bandBox.scroll:UpdateScrollChildRect()
    end
    UpdateScrollBar(page.bandBox)
end

-- Expand (L16, kept on the band by HQ's ruling on the brief):
-- the band grows taller and shows more lines; the tiles never
-- rescale. 1.0.18 makes it a REFLOW, not an overlay (Thaxtin's
-- live pass on 1.0.17: the old build hid both tree regions and
-- re-anchored the band over the panel boxes — "trees into
-- text"). Expanding grows the WINDOW and gives the band the
-- room: the band's top edge stays where it was, its bottom edge
-- moves down with the window to the footer reserve line, and
-- the tree zone is not touched — both panels keep their rects,
-- both tree regions stay shown. The footer is bottom-anchored
-- and follows on its own; the minimap tick, top-anchored from
-- a height computed at build, is re-anchored to the same
-- distance above the new bottom. Collapsing restores the
-- standing geometry exactly.
-- 1.0.20: the growth runs through the screen rule (above) —
-- the desired height is a request, the rule decides how much
-- of it the screen grants, and the band takes the window's
-- height less the fixed stack in BOTH states, so the band is
-- a pure consequence of the window the rule allowed.
function UI.SetBandExpanded(page, on)
    if not page or not page.bandBox then return end
    page.expanded = on and true or false
    local scroll = page.bandBox.scroll
    -- The window hangs from a CENTRE anchor: resizing it in
    -- place would grow it around its centre and push the whole
    -- window — trees included — up the screen by half the
    -- growth. The centre offset steps by half the height change
    -- instead, so the window's top edge, and everything hung
    -- from it, stays exactly where it was; only the bottom edge
    -- travels. (After a drag the anchor is still CENTRE, with
    -- the dragged offsets — GetPoint reads them as they stand.)
    local desired = page.expanded and (WIN_H + BAND_EXPAND_GROWTH) or WIN_H
    local targetH = SizedWindowHeight(desired)
    local delta = targetH - UI.frame:GetHeight()
    if delta ~= 0 then
        local point, rel, relPoint, xOfs, yOfs = UI.frame:GetPoint(1)
        UI.frame:SetSize(WIN_W, targetH)
        if point == "CENTER" then
            UI.frame:ClearAllPoints()
            UI.frame:SetPoint(point, rel, relPoint, xOfs,
                (yOfs or 0) - delta / 2)
        end
    end
    scroll:SetSize(PAGE_W - 20, targetH - FIXED_STACK)
    SetButtonText(page.expandBtn, page.expanded and "Collapse" or "Expand")
    -- The minimap tick no longer re-anchors here (1.0.25,
    -- FIX-1025 §1b): it lives in each page's guide bar now,
    -- parented to the bar, and a window resize cannot reach
    -- it — the overlap that forced this re-anchor (the
    -- expanded band rising over the footer's tick) cannot
    -- recur, the tick having left the footer reserve whole.
    page.bandBox.h = scroll:GetHeight()
    UI.RefreshBand(page.kind)
end

function UI.RefreshAll(kind)
    local page = UI.pages[kind]
    if not page then return end
    -- The guide-target seat is DERIVED here, every refresh, never
    -- remembered from the lock moment (1.0.32, Thaxtin live: level
    -- slider at 2 and 60 changed nothing). isGuideTarget used to be
    -- set only by the Follow/Auto click that locked, so a guide
    -- locked in an earlier session — restored from the save — had
    -- no target panel and the slider greyed nothing. The seat is
    -- the plan panel: the non-live build in front of the player
    -- (right first, mirroring ToggleGuideFromBar's candidate), or
    -- the live panel when it is the only build seated. Unlocked:
    -- no seat, nothing greys.
    local target = nil
    if Guide.IsLocked(kind) then
        if page.right.build and page.right.build.source ~= "live" then
            target = page.right
        elseif page.left.build and page.left.build.source ~= "live" then
            target = page.left
        elseif page.right.build then
            target = page.right
        elseif page.left.build then
            target = page.left
        end
    end
    page.left.isGuideTarget = target == page.left
    page.right.isGuideTarget = target == page.right
    UI.RefreshGuide(kind)
    page.left:Refresh()
    page.right:Refresh()
    UI.RefreshBand(kind)
    UI.RefreshGuideBar(kind)
end

-- ---------------------------------------------------------------------------
-- Popup (import / export / save / load share one shell)
-- ---------------------------------------------------------------------------
local popup = nil

local function GetPopup()
    if popup then return popup end
    local f = CreateFrame("Frame", "ITCHPopup", UI.frame, "BackdropTemplate")
    f:SetSize(560, 300)
    f:SetPoint("TOPLEFT", UI.frame, "TOPLEFT", 340, -200)
    -- The popup rides the main panel's strata (TOOLTIP, 1.0.11)
    -- at a higher level, so it draws above the panel it belongs
    -- to — FULLSCREEN_DIALOG would now sit UNDER the panel.
    f:SetFrameStrata("TOOLTIP")
    f:SetToplevel(true)
    f:SetFrameLevel(120)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:Hide()
    popup = { frame = f, children = {} }
    -- Popup titles are landmarks: gold (SOP §10).
    popup.title = MakeLabel(f, "", 14, -10, "GameFontNormalLarge", true)
    UI.popupTitle = popup.title
    -- The house X (1.0.25, FIX-1025 §1c): all four popups
    -- close from a UIPanelCloseButton at the main panel X's
    -- own seat relation — TOPLEFT at (frame width − 34, −6),
    -- the seat UI.Build gives the main window's X. It hides
    -- the popup frame and does nothing else; the old Close
    -- button — a labelled house-kit button at the frame's
    -- bottom right — is removed.
    local closeX = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeX:SetPoint("TOPLEFT", f, "TOPLEFT", 560 - 34, -6)
    closeX:SetScript("OnClick", function() f:Hide() end)
    popup.closeX = closeX
    UI.popupCloseX = closeX
    -- The instruction block (1.0.23, FIX-1023 §1d; reseated
    -- 1.0.25, FIX-1025 §1a): the block stands BELOW the
    -- working parts now, at GameFontNormal — the size
    -- players read everywhere else in the window — seated
    -- per popup by PopupFit from the stack itself. Its two
    -- heights are measured once here, at the block's own
    -- width and font, on a scratch FontString; the note's
    -- reserve — two lines at the note's own font and width —
    -- is measured the same way. The 1.0.23 arrangement (one
    -- shared seat, the taller of the two blocks, a frame
    -- grown by it, Save and Load inheriting the tall frame)
    -- is gone whole: UI.popupSeatH dies with it. The block
    -- explains; the note reports.
    popup.block = MakeLabel(f, "", 14, -38, "GameFontNormal")
    popup.block:SetWidth(532)
    popup.block:SetWordWrap(true)
    UI.popupBlock = popup.block
    local scratch = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    scratch:SetWidth(532)
    scratch:SetWordWrap(true)
    scratch:SetText(EXPORT_BLOCK)
    popup.exportBlockH = scratch:GetStringHeight()
    scratch:SetText(IMPORT_BLOCK)
    popup.importBlockH = scratch:GetStringHeight()
    scratch:Hide()
    local noteScratch = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    noteScratch:SetWidth(532)
    noteScratch:SetWordWrap(true)
    noteScratch:SetText("line one\nline two")
    popup.noteReserveH = noteScratch:GetStringHeight()
    noteScratch:Hide()
    popup.note = MakeLabel(f, "", 14, -248, "GameFontNormalSmall")
    popup.note:SetWidth(532)
    popup.note:SetWordWrap(true)
    popup.note:SetHeight(popup.noteReserveH)
    UI.popupNote = popup.note
    return popup
end

local function PopupReset(title)
    local p = GetPopup()
    for _, c in ipairs(p.children) do c:Hide() end
    p.children = {}
    p.title:SetText(title)
    p.block:SetText("")
    p.note:SetText("")
    p.frame:Show()
    return p
end

local function PopupTrack(p, w)
    p.children[#p.children + 1] = w
    w:Show()
    return w
end

-- Seats the note (and the block, when the popup carries
-- one) and fits the frame to the stack (1.0.25, FIX-1025
-- §1a): the note joins the stack 10 below the last working
-- part's bottom, RESERVING two lines at its own font
-- whether or not its text fills them — a refusal reason
-- appearing can never shove the block or grow the frame —
-- and the block seats 10 below the note's reserve. The
-- frame's height is the stack's bottom plus a 12 margin,
-- computed per popup per opening; nothing in a popup is
-- anchored to the frame's bottom any more, so the four
-- popups stand at different heights, each fitted to its
-- own contents.
local function PopupFit(p, noteTop, blockH)
    p.note:ClearAllPoints()
    p.note:SetPoint("TOPLEFT", p.frame, "TOPLEFT", 14, noteTop)
    local bottom = noteTop - p.noteReserveH
    if blockH then
        local blockTop = bottom - 10
        p.block:ClearAllPoints()
        p.block:SetPoint("TOPLEFT", p.frame, "TOPLEFT", 14, blockTop)
        bottom = blockTop - blockH
    end
    p.frame:SetSize(560, -bottom + 12)
end

local function MakeEditBox(parent, w, x, y, multiline)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(w, multiline and 90 or 24)
    eb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    eb:SetAutoFocus(false)
    if multiline then eb:SetMultiLine(true) end
    return eb
end

function UI.OpenImport(panel)
    local p = PopupReset("Import a build into the " .. panel.side .. " panel")
    -- The working parts stand at their pre-1.0.23 seats
    -- (1.0.25, FIX-1025 §1a): the box at −44, the button at
    -- −150. The explanation stands in the block BELOW them;
    -- the note starts blank and carries only a refusal's
    -- reason. The note seats 10 below the button's bottom
    -- (−172), the block 10 below the note's reserve.
    p.block:SetText(IMPORT_BLOCK)
    local eb = PopupTrack(p, MakeEditBox(p.frame, 532, 14, -44, true))
    eb:SetText("")
    PopupTrack(p, MakeButton(p.frame, "Import", 90, 14, -150, function()
        local ok, err = UI.ImportInto(panel, eb:GetText())
        if ok then
            p.frame:Hide()
        else
            p.note:SetText(err or "Import refused.")
        end
    end))
    PopupFit(p, -182, p.importBlockH)
end

function UI.OpenExport(panel)
    local p = PopupReset("Export the " .. panel.side .. " panel's build")
    -- The working parts stand at their pre-1.0.23 seats
    -- (1.0.25, FIX-1025 §1a): the format buttons at −44, the
    -- box at −120. The explanation stands in the block BELOW
    -- them; the note keeps its ready-to-copy report. The note
    -- seats 10 below the box's bottom (−210), the block 10
    -- below the note's reserve.
    p.block:SetText(EXPORT_BLOCK)
    local eb = PopupTrack(p, MakeEditBox(p.frame, 532, 14, -120, true))
    local formats = panel.kind == "legacy"
        and { { "itch", "ITCH string" } }
        or { { "wowhead", "Wowhead" }, { "icyveins", "Icy Veins" },
             { "mobalytics", "Mobalytics" }, { "gamestring", "Game string" },
             { "itch", "ITCH string" } }
    local x = 14
    for _, fdef in ipairs(formats) do
        local fmt = fdef[1]
        PopupTrack(p, MakeButton(p.frame, fdef[2], 96, x, -44, function()
            local s, nameOrErr = UI.ExportFrom(panel, fmt)
            if s then
                eb:SetText(s)
                eb:HighlightText()
                p.note:SetText("Ready to copy — \"" .. (nameOrErr or "") .. "\".")
            else
                eb:SetText("")
                p.note:SetText(nameOrErr or "Export failed.")
            end
        end))
        x = x + 100
    end
    local shownName = panel.build and IE.ExportName(panel.catalog, panel.build) or ""
    p.note:SetText("This build's name: \"" .. shownName ..
        "\". Pick a format; the text appears in the box for copying." ..
        (panel.kind == "talents" and " The game's own string can only be made from the live build." or ""))
    PopupFit(p, -220, p.exportBlockH)
end

function UI.OpenSave(panel)
    local p = PopupReset("Save the " .. panel.side .. " panel's build")
    -- Working parts at their pre-1.0.23 seats (1.0.25,
    -- FIX-1025 §1a): the name box at −44, the Save button at
    -- −84. No block: the note seats 10 below the button's
    -- bottom (−106) and the frame fits the stack.
    local eb = PopupTrack(p, MakeEditBox(p.frame, 532, 14, -44, false))
    eb:SetText(Model.AutoName(panel.build, panel.catalog, "Saved"))
    eb:HighlightText()
    PopupTrack(p, MakeButton(p.frame, "Save", 90, 14, -84, function()
        local ok, nameOrErr = UI.SavePanel(panel, eb:GetText())
        if ok then
            p.frame:Hide()
        else
            p.note:SetText(nameOrErr or "Save failed.")
        end
    end))
    p.note:SetText("The name is a suggestion (source, main tree, split) — change it to anything you like. Saves are kept per class.")
    PopupFit(p, -116, nil)
end

function UI.OpenLoad(panel)
    local p = PopupReset("Load a saved build into the " .. panel.side .. " panel")
    -- Rows at their pre-1.0.23 seats (1.0.25, FIX-1025 §1a):
    -- the first at −44, the standing 26 pitch, the standing
    -- cap. No block: the note seats 10 below the LAST row's
    -- bottom and the frame fits the stack — with no saves at
    -- all, the note takes the seat the first row would have
    -- taken.
    local names = Store.ListSaves(panel.kind, panel.catalog.classFile)
    if #names == 0 then
        p.note:SetText("No saved builds for this " ..
            (panel.kind == "legacy" and "tab" or "class") .. " yet — Save a build first.")
        PopupFit(p, -44, nil)
        return
    end
    local y = -44
    local noteTop = -44
    for _, name in ipairs(names) do
        local row = PopupTrack(p, MakeLabel(p.frame, name, 14, y))
        row:SetWidth(250)
        PopupTrack(p, MakeButton(p.frame, "Load", 60, 280, y, function()
            if UI.LoadSaveInto(panel, name, false) then p.frame:Hide() end
        end))
        PopupTrack(p, MakeButton(p.frame, "Follow", 60, 344, y, function()
            if UI.LoadSaveInto(panel, name, true) then p.frame:Hide() end
        end))
        PopupTrack(p, MakeButton(p.frame, "Delete", 60, 408, y, function()
            Store.DeleteSave(panel.kind, panel.catalog.classFile, name)
            UI.OpenLoad(panel)
        end))
        noteTop = y - 32
        y = y - 26
        if y < -230 then break end
    end
    p.note:SetText("Load puts the build in this panel. Follow sets it as the build to follow instead.")
    PopupFit(p, noteTop, nil)
end

-- ---------------------------------------------------------------------------
-- Pages + window
-- ---------------------------------------------------------------------------
UI.pages = {}

local function BuildGuideBar(page, kind, withLevel)
    -- The bar's height is the standing 66 plus the explanation
    -- line's growth (1.0.25, FIX-1025 §1j): UI.Build measures
    -- the line before the pages are built and stores the
    -- growth on UI.guideGrowth; everything below the bar seats
    -- from the bar's bottom, so the growth propagates by
    -- relation (see BuildPanelPage and UI.Build).
    local bar = MakeFrame(page.frame, PAGE_W - 20,
        66 + (UI.guideGrowth or 0), 10, -4)
    page.guideBar = bar
    page.guideText = MakeLabel(bar, "", 0, 0, "GameFontNormal")
    -- The sentence's width reserves the search box (1.0.18,
    -- Thaxtin's live pass on 1.0.17: a long guide sentence ran
    -- the page's full width and disappeared under the search
    -- box). The reservation is computed from the search box's
    -- own anchor — its left edge in page coordinates, less a
    -- small gap, less the bar's own offset — one source of
    -- truth, so the two can never drift apart. The sentence
    -- wraps inside that width; its words never change.
    -- 1.0.21 (FIX-1021-DESKCHECK): the 1.0.18 build read that
    -- anchor from a .points field on the search box — a field
    -- nobody sets, not the client and not this addon; only the test
    -- bench's stub records anchors into a .points field, so
    -- the bench computed the reserved width and the live
    -- client never did: the read was nil, the guard failed
    -- soft, and the sentence kept the pre-fix full width —
    -- the fix was inert from the day it shipped, and
    -- Thaxtin's eyes caught its tail inside the search box on
    -- 1.0.20. The anchor now comes through the client's own
    -- route, GetPoint — the call this file already uses for
    -- the window's centre anchor in SetBandExpanded. The box
    -- is created and anchored in BuildPanelPage before this
    -- runs, so GetPoint cannot return nil here by
    -- construction; if the fallback ever does fire, it notes
    -- itself in the lean test log instead of failing silent —
    -- the class this fault belongs to is "silent fail-soft on
    -- a missing input", and a note converts any future member
    -- from invisible to reported.
    local sentenceW = PAGE_W - 40
    local sbX
    if page.searchBox then
        local _, _, _, xOfs = page.searchBox:GetPoint(1)
        sbX = xOfs
    end
    if sbX then
        sentenceW = sbX - 8 - 10
    else
        Note("guide-sentence",
            "search box anchor unreadable; follow sentence kept full width")
    end
    page.guideText:SetWidth(sentenceW)
    page.guideText:SetWordWrap(true)

    -- The guide row's two state buttons (1.0.17): Lock/Unlock by
    -- state and Auto: On / Auto: Off, under the one plain
    -- sentence RefreshGuideBar composes.
    page.lockBtn = MakeButton(bar, "Follow", 76, 0, -38, function()
        UI.ToggleGuideFromBar(page)
    end, "Follow a build as you level, or unfollow it.")
    page.autoBtn = MakeButton(bar, "Auto: Off", 84, 84, -38, function()
        local on = not Guide.IsAuto(kind)
        local lockBuild, lockDesc, lockCatalog
        if on and not Guide.IsLocked(kind) then
            local cand = page.right.build and page.right.build.source ~= "live"
                and page.right or page.left
            if cand.build then
                lockBuild = cand.build
                lockDesc = (cand.build.label or "build") .. " (" .. cand.side .. " panel)"
                lockCatalog = cand.catalog
            end
        end
        Guide.SetAuto(kind, on, lockBuild, lockDesc, lockCatalog)
        if lockBuild then
            local cand = page.right.build and page.right.build.source ~= "live"
                and page.right or page.left
            cand.isGuideTarget = true
        end
        UI.RefreshAll(kind)
    end, "Auto On sets a build to follow by itself and keeps pointing to the next talent. Auto Off never unfollows.")

    -- The minimap tick (1.0.25, FIX-1025 §1b — it leaves the
    -- window's footer reserve, where it sat overlapped by the
    -- expanded summary band and held the band's last line
    -- hostage, and takes the family's census seat for a
    -- setting that belongs to a page: beside the controls it
    -- governs nothing but is found with). The tick anchors to
    -- the Auto button's own right edge — its TOPRIGHT + (8, 1)
    -- — so the relation is read off the built buttons, never
    -- a copied coordinate; its label keeps the relation it
    -- has always had to the tick (left = tick's right + 2,
    -- top = tick's top − 4). Built per panel page, in this
    -- one construction, so both tabs carry it identically.
    -- Both instances read and write the one store key
    -- showMinimapButton — the same key, default and
    -- ApplyVisibility call the footer tick made — and each
    -- page's tick re-syncs from the key when its page is
    -- shown (UI.ShowPage), so the two can never disagree.
    local tick = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
    tick:SetSize(24, 24)
    tick:SetPoint("TOPLEFT", page.autoBtn, "TOPRIGHT", 8, 1)
    tick:SetChecked(Store.GetSetting("showMinimapButton") and true or false)
    tick:SetScript("OnClick", function(self)
        Store.SetSetting("showMinimapButton", self:GetChecked() and true or false)
        if ITCH.Minimap then ITCH.Minimap.ApplyVisibility() end
    end)
    page.minimapTick = tick
    local tickLabel = MakeLabel(bar, "Show the minimap button", 0, 0,
        "GameFontNormalSmall")
    tickLabel:ClearAllPoints()
    tickLabel:SetPoint("TOPLEFT", tick, "TOPRIGHT", 2, -4)
    -- The label carries its rendered width (1.0.26, FIX-1026
    -- item 1) so its right edge is a real relation the level
    -- slider group can anchor off — the overprint fix below.
    tickLabel:SetWidth(tickLabel:GetStringWidth())
    page.minimapTickLabel = tickLabel

    if withLevel then
        -- The level slider group: built once, shown only while a
        -- guide is locked (RefreshGuideBar drives the group).
        -- 1.0.26 (FIX-1026 item 1, Thaxtin's live catch "cant
        -- read tick lol"): the group anchors off the tick
        -- label's RIGHT EDGE, relation read off the built
        -- widgets, never a copied coordinate — the fixed-x seats
        -- it replaces (caption 184, minus 324, slider 348, plus
        -- 512, value 536) printed straight over the label in
        -- FOLLOWING state. Internal spacing is the group's own.
        local widgets = {}
        local lbl = MakeLabel(bar, "See this build at level:", 0, 0, "GameFontNormalSmall")
        lbl:ClearAllPoints()
        lbl:SetPoint("TOPLEFT", tickLabel, "TOPRIGHT", 12, -1)
        lbl:SetWidth(lbl:GetStringWidth())
        page.levelCaption = lbl
        widgets[#widgets + 1] = lbl
        page.levelMinus = MakeButton(bar, "-", 20, 0, 0, function()
            local lvl = math.max(1, Guide.GetLevel(kind, ITCH.Adapter.PlayerLevel()) - 1)
            Guide.SetLevel(kind, lvl)
            UI.RefreshAll(kind)
        end)
        page.levelMinus:ClearAllPoints()
        page.levelMinus:SetPoint("TOPLEFT", lbl, "TOPRIGHT", 8, 4)
        widgets[#widgets + 1] = page.levelMinus
        local slider = CreateFrame("Slider", nil, bar, "OptionsSliderTemplate")
        slider:SetSize(160, 16)
        slider:SetPoint("TOPLEFT", page.levelMinus, "TOPRIGHT", 4, -2)
        slider:SetMinMaxValues(1, 60)
        slider:SetValueStep(1)
        slider:SetValue(ITCH.Adapter.PlayerLevel())
        slider:SetScript("OnValueChanged", function(self, value)
            value = math.floor(value + 0.5)
            if Guide.GetLevel(kind, -1) ~= value then
                Guide.SetLevel(kind, value)
                UI.RefreshAll(kind)
            end
        end)
        page.levelSlider = slider
        widgets[#widgets + 1] = slider
        page.levelPlus = MakeButton(bar, "+", 20, 0, 0, function()
            local lvl = math.min(60, Guide.GetLevel(kind, ITCH.Adapter.PlayerLevel()) + 1)
            Guide.SetLevel(kind, lvl)
            UI.RefreshAll(kind)
        end)
        page.levelPlus:ClearAllPoints()
        page.levelPlus:SetPoint("TOPLEFT", slider, "TOPRIGHT", 4, 2)
        widgets[#widgets + 1] = page.levelPlus
        page.levelValue = MakeLabel(bar, tostring(ITCH.Adapter.PlayerLevel()), 0, 0)
        page.levelValue:ClearAllPoints()
        page.levelValue:SetPoint("TOPLEFT", page.levelPlus, "TOPRIGHT", 4, -4)
        widgets[#widgets + 1] = page.levelValue
        page.levelWidgets = widgets
        for _, w in ipairs(widgets) do w:Hide() end
    end

    -- The explanation line (1.0.25, FIX-1025 §1j): static —
    -- RefreshGuideBar never touches it — standing in every
    -- follow state, on both tabs through this one
    -- construction. GameFontNormal, left-aligned at the bar's
    -- left edge, its top 4 below the controls row's bottom
    -- (the row seats at −38 with the house kit's 22 height,
    -- so its bottom is −60 and the line's top is −64),
    -- spanning the bar's full inner width read from the bar
    -- itself at build. The text is GUIDE_EXPLAIN_TEXT, the
    -- brief's exact words; it stands on one line at this
    -- font — the bar's growth was measured from it in
    -- UI.Build before this page was built.
    local explain = MakeLabel(bar, GUIDE_EXPLAIN_TEXT, 0, -64,
        "GameFontNormal")
    explain:SetWidth(bar:GetWidth())
    explain:SetWordWrap(true)
    page.guideExplain = explain
end

local function BuildPanelPage(kind, withLevel)
    local pageFrame = MakeFrame(UI.frame, PAGE_W, PAGE_H, 8, -100)
    local page = { kind = kind, frame = pageFrame, expanded = false }

    -- Search (1.0.17): quiet at the right of the tab row (the
    -- approved mock, item 9) — anchored in the page frame's top
    -- band, right of where the tabs end. It highlights matching
    -- talents on both panels' trees AND matching summary lines,
    -- the middle column's rows included (L27).
    MakeLabel(pageFrame, "Search:", PAGE_W - 252, 10, "GameFontNormalSmall")
    local eb = CreateFrame("EditBox", nil, pageFrame, "InputBoxTemplate")
    eb:SetSize(180, 24)
    eb:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", PAGE_W - 202, 6)
    eb:SetAutoFocus(false)
    local clearX = CreateFrame("Button", nil, eb)
    clearX:SetSize(16, 16)
    clearX:SetPoint("RIGHT", eb, "RIGHT", -4, 0)
    local clearLabel = clearX:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    clearLabel:SetPoint("CENTER", clearX, "CENTER", 0, 0)
    clearLabel:SetText("x")
    clearX:Hide()
    clearX:SetScript("OnClick", function()
        eb:SetText("")
        eb:SetFocus()
    end)
    page.searchClear = clearX
    eb:SetScript("OnTextChanged", function(self)
        local raw = self:GetText() or ""
        if raw ~= "" then clearX:Show() else clearX:Hide() end
        local q = raw:lower()
        page.left.searchText = q
        page.right.searchText = q
        page.left:Refresh()
        page.right:Refresh()
    end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    page.searchBox = eb

    BuildGuideBar(page, kind, withLevel)
    -- The panels' and columns' top seat (1.0.25, FIX-1025
    -- §1j): the guide bar's bottom plus the standing 6 gap.
    -- The bar seats at page y −4 with height 66 + growth, so
    -- its bottom is −70 − growth and the panels seat at
    -- −(76 + growth) — the 1.0.21 seat of −76 is this
    -- relation's instance at growth zero. Everything below
    -- (the band's heading and the band itself) shifts by the
    -- same growth at its own seat below.
    local panelTop = -(76 + (UI.guideGrowth or 0))
    local growth = UI.guideGrowth or 0
    -- The middle strip's two button columns (1.0.21 —
    -- Treatment B, Thaxtin's pick on the mock: the strip
    -- between the panels looked bare and each panel's top was
    -- crowded, so ALL the panels' buttons move to the middle,
    -- and the freed height shifts the layout up — the shift
    -- itself is in the geometry constants at the head of this
    -- file). The strip is page x 622..742 (120 wide — the
    -- panels are sized around the widest tree, so the columns
    -- fit the strip, never the other way round; PANEL_W does
    -- not move). Each column is 54 wide: the left at page x
    -- 625, the right at page x 685 — 3px clear of each panel,
    -- a 6px gutter between the columns — and its top sits at
    -- page y -76, level with the panel tops. The left column
    -- works the left panel, the right column the right; each
    -- stands adjacent to its own panel. The columns are built
    -- BEFORE the panels: Panel.new parents its five buttons
    -- to the panel's column. A caption at each column's top
    -- names the panel it works, with the arrow pointing at
    -- that panel — RefreshBand derives the name from what the
    -- panel holds at render time (the band headings' own
    -- derivation), so the caption never names a build the
    -- panel no longer holds. Landmark gold, as a heading.
    page.leftColumn = MakeFrame(pageFrame, 54, PANEL_H, 625, panelTop)
    page.rightColumn = MakeFrame(pageFrame, 54, PANEL_H, 685, panelTop)
    page.colLeftCaption = MakeLabel(page.leftColumn, "", 0, 0,
        "GameFontNormalSmall", true)
    page.colRightCaption = MakeLabel(page.rightColumn, "", 0, 0,
        "GameFontNormalSmall", true)
    page.left = Panel.new(pageFrame, kind, "left", 10, panelTop, page.leftColumn)
    page.right = Panel.new(pageFrame, kind, "right",
        PAGE_W - PANEL_W - 10, panelTop, page.rightColumn)
    page.colLeftCaption:SetText("< " .. BandPanelName(page.left, "Left panel"))
    page.colRightCaption:SetText(BandPanelName(page.right, "Right panel") .. " >")

    -- The summary band (1.0.17): heading row + the three-column
    -- scroll band under the panels. The column headings are
    -- landmarks (gold, SOP §10); RefreshBand derives their text
    -- from what the panels hold at render time.
    page.bandLeftTitle = MakeLabel(pageFrame, "", 10, -(BANDHEAD_Y + growth), nil, true)
    -- The GAIN / LOSS heading heads its column (1.0.18,
    -- Thaxtin's live pass on 1.0.17: it sat at the window's
    -- bottom, and expanded it was stranded hundreds of pixels
    -- under the figures it names). It lives in the heading row
    -- directly above the band — the band's top edge never
    -- moves, in either state, so the heading never strands —
    -- and it is centred on the middle column: the label spans
    -- the column's own width (the scroll frame's offset plus
    -- the column's place inside it) with its text centred.
    page.bandMidTitle = MakeLabel(pageFrame, "GAIN / LOSS",
        10 + BAND_COLS.mid.x, -(BANDHEAD_Y + growth), nil, true)
    page.bandMidTitle:SetWidth(BAND_COLS.mid.w)
    page.bandMidTitle:SetJustifyH("CENTER")
    page.bandRightTitle = MakeLabel(pageFrame, "",
        PAGE_W - PANEL_W - 10, -(BANDHEAD_Y + growth), nil, true)
    -- Expand stays inside its own row (1.0.22 — Thaxtin's
    -- live pass on 1.0.21: the band scrollbar's head sat on
    -- the button's right end). The heading-row zone runs
    -- from the panels' bottom to the band's top; anchored
    -- off BANDHEAD_Y the 22-tall button dipped 4px past the
    -- band's top edge, into the scrollbar head's corner. The
    -- anchor now derives from BAND_Y — band top less the
    -- button's height less 2 — so the code states the
    -- relation: the button ends 2px before the band begins,
    -- in both states (SetBandExpanded never moves either).
    page.expandBtn = MakeButton(pageFrame, "Expand", 64,
        PAGE_W - 74, -((BAND_Y + growth) - 22 - 2), function()
            UI.SetBandExpanded(page, not page.expanded)
        end, "Grow the summary band taller, to read more lines at once. The trees keep their size.")
    -- The band's first height comes off the window the screen
    -- rule actually granted (the frame is sized before the
    -- pages are built): window height less the fixed stack,
    -- the same derivation SetBandExpanded applies (1.0.20).
    -- Since 1.0.25 (§1j) the fixed stack carries the guide
    -- line's growth, so the standing band stands that much
    -- shorter than BAND_H — its bottom unmoved, the growth
    -- coming out of the band exactly as the brief settles.
    local bandH = UI.frame and (UI.frame:GetHeight() - FIXED_STACK) or BAND_H
    local scroll = CreateFrame("ScrollFrame", nil, pageFrame, "UIPanelScrollFrameTemplate")
    scroll:SetSize(PAGE_W - 20, bandH)
    scroll:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", 10, -(BAND_Y + growth))
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(BAND_CONTENT_W, bandH)
    scroll:SetScrollChild(content)
    page.bandBox = { scroll = scroll, content = content, w = PAGE_W - 20, h = bandH }
    page.bandRows = {}
    UpdateScrollBar(page.bandBox)
    UI.pages[kind] = page
    return page
end

local function BuildTextPage(name)
    local pageFrame = MakeFrame(UI.frame, PAGE_W, PAGE_H, 8, -100)
    local box = MakeScrollText(pageFrame, PAGE_W - 20, PAGE_H - 86, 10, -58)
    pageFrame:Hide()
    return { frame = pageFrame, box = box }
end

-- About (SOP §9 shape, conformance 1.0.1): nothing on the page
-- describes the addon itself. Top to bottom: heading (full name +
-- .toc version, gold); the settled one-liner directly under the
-- title; "Thaxtin, author of the Ideal addons"; the open line;
-- the merged CurseForge pointer with ITCH's own address in a
-- gold-box field; the MIT line; "Other Ideal addons:" (gold)
-- with the author address in a gold-box field; the published
-- family list copied verbatim from SOP §9 master order (names
-- gold |cffffd200, descriptions cream); the What's New pointer.
-- Gold-box construction copied: IdealReminderSystem/Options.lua
-- MakeCopyField (SOP §9, live-proven IGOLD 1.1.2-T) -- Backdrop-
-- Template EditBox, WHITE8X8, dark face, gold border, pale-gold
-- text, OnEditFocusGained + OnMouseUp HighlightText, OnTextChanged
-- snap-back lock, focus-loss restore, Escape clears focus.
local ABOUT_CF_URL =
    "https://www.curseforge.com/wow/addons/ideal-talent-comparison-helper"
local ABOUT_AUTHOR_URL =
    "https://www.curseforge.com/members/IdealThaxtin"
local ABOUT_FAMILY = {
    { "Ideal Reminder System (IRS)",
      "Buff, weapon-enchant and item reminders for WoW Forever. Auto class presets, party Soulstone tracking, and click-to-add custom reminders — no IDs to type." },
    { "Ideal Dungeon Level Explorer (IDLE)",
      "dungeon timing at a glance: the level you can pick up ALL of a dungeon's quests, and the level you can realistically complete them all. Opens from its minimap button (the Dungeon Finder eye)." },
    { "Ideal Monster Observation Bank (IMOB)",
      "Quietly learns the truth about WoW Forever mobs — what they cast, what they drop, and whether they run — from real fights, and banks it for your tooltips." },
    { "Ideal Gold Overview, Live Display (IGOLD)",
      "Goblin-grade accounting. Today's net, yesterday, this week and this month, every character's balance and the all-characters total." },
    { "Ideal One-Click Purveyor, Evaluator & Net (IOPEN)",
      "Shows whether the profession items in your bags are worth more disenchanted or sold — labelled prices on every bag tooltip, and one click to process them." },
    { "Ideal Detailed Analysis & Threat Analyzer (IDATA)",
      "Damage, threat and loot-roll meters, with threat on every nameplate." },
    { "Ideal Echoed Chat History, On Return (IECHO)",
      "Restores your chat history in the chat window after a reload or relog — in colour, with a gold divider marking where restored lines end and live chat begins." },
}
UI.ABOUT_FAMILY = ABOUT_FAMILY
UI.ABOUT_CF_URL = ABOUT_CF_URL
UI.ABOUT_AUTHOR_URL = ABOUT_AUTHOR_URL

local function MakeCopyField(parent, text, x, y, w)
    local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    e:SetSize(w, 20)
    e:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    e:SetAutoFocus(false)
    e:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    })
    e:SetBackdropColor(0.05, 0.04, 0.03, 1)
    e:SetBackdropBorderColor(0.85, 0.65, 0.25, 1)
    e:SetFontObject("GameFontNormal")
    e:SetTextColor(1, 0.87, 0.60)
    e:SetTextInsets(6, 6, 0, 0)
    e:SetText(text)
    e:SetCursorPosition(0)
    e:SetScript("OnEditFocusGained", function(self)
        self:HighlightText()
    end)
    e:SetScript("OnMouseUp", function(self)
        self:HighlightText()
    end)
    e:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    e:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    e:SetScript("OnEditFocusLost", function(self)
        self:SetText(text)
        self:SetCursorPosition(0)
    end)
    e:SetScript("OnTextChanged", function(self, userInput)
        if userInput and self:GetText() ~= text then
            self:SetText(text)
            self:HighlightText()
        end
    end)
    return e
end
UI.MakeCopyField = MakeCopyField

local function FillAbout()
    local page = UI.aboutPage
    local lines = {}
    lines[#lines + 1] = "|cffffd200" .. ITCH.NAME .. " " .. ITCH.VERSION .. "|r"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Got Talent? We've got the answers!"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Thaxtin, author of the Ideal addons"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "Open with /itch, the minimap button, or the Titan Panel readout."
    lines[#lines + 1] = ""
    lines[#lines + 1] = "For full instructions, questions, or to report a problem, see this addon's page on CurseForge:"
    lines[#lines + 1] = ABOUT_CF_URL
    lines[#lines + 1] = ""
    lines[#lines + 1] = "MIT License — Copyright (c) 2026 Thaxtin"
    lines[#lines + 1] = ""
    lines[#lines + 1] = "|cffffd200Other Ideal addons:|r"
    lines[#lines + 1] = ABOUT_AUTHOR_URL
    for _, entry in ipairs(ABOUT_FAMILY) do
        lines[#lines + 1] = "|cffffd200" .. entry[1] .. "|r — " .. entry[2]
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "What changed in each build: see the What's New tab."
    UI.aboutLines = lines
    -- The scroll-text FontString carries the same words as a
    -- record (suite/gate read it); flow labels render them.
    page.box.text:SetText(table.concat(lines, "\n"))
    page.box.text:Hide()
    if page.built then return end
    page.built = true
    -- Flow layout inside the scroll content (IRS About shape):
    -- wrapped labels and the two gold boxes stack by measured
    -- height; the scroll child grows to fit.
    local content = page.box.content
    local w = page.box.w - 22
    local y = 0
    local function flowLabel(text, gold, gap)
        local fs = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        fs:SetWidth(w)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        if gold then fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        else fs:SetTextColor(CREAM[1], CREAM[2], CREAM[3]) end
        fs:SetText(text)
        local h = fs:GetStringHeight()
        if type(h) ~= "number" or h <= 0 then h = 14 end
        y = y - h - (gap or 12)
        return fs
    end
    flowLabel(ITCH.NAME .. " " .. ITCH.VERSION, true)
    flowLabel("Got Talent? We've got the answers!")
    flowLabel("Thaxtin, author of the Ideal addons")
    flowLabel("Open with /itch, the minimap button, or the Titan Panel readout.")
    flowLabel("For full instructions, questions, or to report a problem, see this addon's page on CurseForge:", false, 6)
    page.cfField = MakeCopyField(content, ABOUT_CF_URL, 0, y, w)
    y = y - 20 - 12
    flowLabel("MIT License — Copyright (c) 2026 Thaxtin")
    flowLabel("Other Ideal addons:", true, 6)
    page.authorField = MakeCopyField(content, ABOUT_AUTHOR_URL, 0, y, w)
    y = y - 20 - 12
    for _, entry in ipairs(ABOUT_FAMILY) do
        flowLabel("|cffffd200" .. entry[1] .. "|r — " .. entry[2], false, 8)
    end
    flowLabel("What changed in each build: see the What's New tab.")
    page.box.content:SetSize(page.box.w - 18, -y)
    if page.box.scroll.UpdateScrollChildRect then
        page.box.scroll:UpdateScrollChildRect()
    end
    UpdateScrollBar(page.box)
end

local function FillWhatsNew()
    local page = UI.whatsNewPage
    local lines = {}
    for _, entry in ipairs(ITCH.WHATS_NEW) do
        -- Two-tier text (SOP §11): the version line is a landmark
        -- (gold), the entries are body cream.
        lines[#lines + 1] = "|cffffd200Version " .. entry.version .. "|r"
        for _, l in ipairs(entry.lines) do
            lines[#lines + 1] = "• " .. l
        end
        lines[#lines + 1] = ""
    end
    SetScrollText(page.box, lines)
end

local TAB_DEFS = {
    { id = "talents", label = "Talents" },
    { id = "legacy", label = "Legacy" },
    { id = "whatsnew", label = "What's New" },
    { id = "about", label = "About" },
}

function UI.ShowPage(id)
    UI.currentPage = id
    for _, def in ipairs(TAB_DEFS) do
        local page = UI.PageFrame(def.id)
        if page then page:Hide() end
        -- Selection is the SOP §8 pair (1.0.10): the active tab
        -- wears the gold underline and the bright label; the rest
        -- sit at the dimmer shade. Every tab stays clickable —
        -- clicking the active tab is a harmless no-op.
        local b = UI.tabButtons[def.id]
        if b then
            local active = def.id == id
            if b._tabUnderline then b._tabUnderline:SetShown(active) end
            if b._label then
                if active then b._label:SetTextColor(1, 0.87, 0.60)
                else b._label:SetTextColor(0.70, 0.64, 0.55) end
            end
        end
    end
    local page = UI.PageFrame(id)
    if page then page:Show() end
    if id == "talents" or id == "legacy" then
        -- The page's minimap tick re-syncs from the one store
        -- key when its page is shown (1.0.25, FIX-1025 §1b):
        -- the two pages' ticks are two controls over one key,
        -- and a page shown after the other page's tick moved
        -- reads the key afresh rather than trusting its own
        -- last state.
        local pg = UI.pages[id]
        if pg and pg.minimapTick then
            pg.minimapTick:SetChecked(
                Store.GetSetting("showMinimapButton") and true or false)
        end
        UI.EnsurePageLoaded(id)
        UI.RefreshAll(id)
        -- The band opens at its top (SOP §8's reset, the same
        -- the text pages use): every show or tab change returns
        -- its scroll to 0.
        if pg and pg.bandBox then pg.bandBox.scroll:SetVerticalScroll(0) end
    elseif id == "about" then
        FillAbout()
        -- The page opens at its own top (SOP §9): the scroll
        -- resets on every show, so the first thing seen is the
        -- addon's own name, never a page left partway down.
        UI.aboutPage.box.scroll:SetVerticalScroll(0)
    elseif id == "whatsnew" then
        FillWhatsNew()
        UI.whatsNewPage.box.scroll:SetVerticalScroll(0)
    end
end

function UI.PageFrame(id)
    if id == "talents" then return UI.pages.talents and UI.pages.talents.frame end
    if id == "legacy" then return UI.pages.legacy and UI.pages.legacy.frame end
    if id == "whatsnew" then return UI.whatsNewPage and UI.whatsNewPage.frame end
    if id == "about" then return UI.aboutPage and UI.aboutPage.frame end
    return nil
end

function UI.EnsurePageLoaded(kind)
    local page = UI.pages[kind]
    if not page or page.loaded then return end
    if UI.LoadLiveInto(page.left, true) then
        UI.ShareCatalog(page, page.left.catalog)
        local sandbox = Model.Clone(page.left.build)
        sandbox.source = "sandbox"
        sandbox.label = kind == "legacy" and "Sandbox — copy of your live Legacy" or "Sandbox — copy of your live build"
        page.right.catalog = page.left.catalog
        page.right:SetBuild(sandbox)
        page.loaded = true
        -- Auto On: the guide's next point is highlighted as soon as the
        -- window opens (RefreshGuide runs in RefreshAll).
        UI.RefreshAll(kind)
    end
end

function UI.Build()
    if UI.frame then return UI.frame end
    local f = CreateFrame("Frame", "ITCHMainFrame", UIParent, "BackdropTemplate")
    -- The guide line's measurement (1.0.25, FIX-1025 §1j):
    -- the explanation line's height at its own font and at
    -- the guide bar's width, taken once on a scratch
    -- FontString before anything is sized — the line stands
    -- on one line, so this is one line's height. The growth
    -- (the height plus the 4 gap over the controls row) is
    -- added to FIXED_STACK here, before the screen rule's
    -- first call below consumes it, and every later consumer
    -- — the bar's own height, the panels' seat, the band's
    -- seats and heights — reads the grown stack or the
    -- stored growth, so the whole window's geometry carries
    -- the line by relation from this one measurement.
    local scratch = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    scratch:SetWidth(PAGE_W - 20)
    scratch:SetWordWrap(true)
    scratch:SetText(GUIDE_EXPLAIN_TEXT)
    UI.guideLineH = scratch:GetStringHeight()
    UI.guideGrowth = UI.guideLineH + 4
    -- Derived from the base stack, never accumulated: the
    -- window can be built more than once in a session's
    -- testing, and the grown stack must come out identical
    -- on every build.
    FIXED_STACK = (WIN_H - BAND_H) + UI.guideGrowth
    scratch:SetText("")
    scratch:Hide()
    -- The screen rule's first call site: the standing height is
    -- a request the rule caps against the live screen (1.0.20).
    f:SetSize(WIN_W, SizedWindowHeight(WIN_H))
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    -- Frame layering (1.0.11): the twins' shipped construction,
    -- copied from IRS (Options.lua, its Fault 3 fix, hardened over
    -- two builds). DIALOG strata did NOT beat Forever's
    -- nameplates — player and pet names drew across the panel
    -- (Thaxtin's 2026-12-20 ITCH screenshots show the same fault).
    -- TOOLTIP strata at frame level 100 sits above the nameplates.
    -- (The 1.0.11 tail of this comment — GameTooltip "still renders
    -- above the panel in practice" — was wrong, live-proven on
    -- 1.0.11: node tooltips rendered UNDER the panel. 1.0.12's
    -- raise of GameTooltip did not hold live either — the client
    -- re-levels it on show — so 1.0.14 draws ITCH's own node
    -- tooltip frame at panel level + 100; see the node tooltip
    -- construction above RenderTree.)
    f:SetFrameStrata("TOOLTIP")
    f:SetToplevel(true)
    f:SetFrameLevel(100)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:SetClampedToScreen(true)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 8, right = 8, top = 8, bottom = 8 },
    })
    f:Hide()
    UI.frame = f

    -- The inner sheet (1.0.21 — SOP §2's construction verbatim,
    -- IDLE.lua / IRS Options.lua): a colour texture
    -- (0.04, 0.04, 0.05, 0.97) on BACKGROUND, inset 18 on every
    -- side. ITCH has carried no sheet anywhere until this
    -- build; adding it at the SOP's own value is conformity,
    -- and it darkens every zone the sheet underlies — the
    -- band's ground included (the band gains no backdrop of
    -- its own). The window frame's own backdrop above is NOT
    -- touched: the sheet darkens the interior inside it. The
    -- panels' own grounds went flat, dark and opaque in the
    -- same build (Panel.new) — Thaxtin's "just dark not
    -- transparent", with the family gold on the tree boxes'
    -- edges.
    local sheet = f:CreateTexture(nil, "BACKGROUND")
    sheet:SetPoint("TOPLEFT", 18, -18)
    sheet:SetPoint("BOTTOMRIGHT", -18, 18)
    sheet:SetColorTexture(0.04, 0.04, 0.05, 0.97)
    UI.sheet = sheet

    -- Panel watermark (family carve-out, 2026-12-19): the ghosted
    -- IdealMark at the settled parameters, construction copied from
    -- IRS/IDLE. ARTWORK sublevel 7 is the proven seat on this client:
    -- it paints over the panel's backdrop stack and under the text
    -- (font strings are OVERLAY) and the child frames.
    local watermark = f:CreateTexture(nil, "ARTWORK")
    watermark:SetSize(300, 300)
    watermark:SetPoint("CENTER", f, "CENTER", 0, -20)
    watermark:SetTexture("Interface\\AddOns\\IdealTalentComparisonHelper\\IdealMark")
    watermark:SetVertexColor(1, 0.82, 0.35)
    watermark:SetAlpha(0.14)
    watermark:SetDrawLayer("ARTWORK", 7)
    UI.watermark = watermark

    -- Banner plate (family SOP §4, 1.0.9): IdealBanner.tga shown
    -- as three texcoord slices of the one file, all height 52 —
    -- fixed 104px caps, the centre stretched cap to cap.
    -- Construction copied from IDLE (IdealDungeonLevelExplorer.lua)
    -- and IRS (Options.lua), which are identical. No ornaments
    -- over the plate: the title alone floats on it (SOP §5). IdealBanner.tga is a NEW file in the folder: this
    -- build needs a full client restart on install to catalogue it.
    local bannerPath = "Interface\\AddOns\\IdealTalentComparisonHelper\\IdealBanner"
    local function BannerSlice(l, r)
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetTexture(bannerPath)
        t:SetTexCoord(l, r, 0, 1)
        t:SetHeight(52)
        return t
    end
    local bLeft = BannerSlice(0, 0.125)
    bLeft:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -8)
    bLeft:SetWidth(104)
    local bRight = BannerSlice(0.875, 1)
    bRight:SetPoint("TOPRIGHT", f, "TOPRIGHT", -20, -8)
    bRight:SetWidth(104)
    local bCenter = BannerSlice(0.125, 0.875)
    bCenter:SetPoint("TOPLEFT", bLeft, "TOPRIGHT", 0, 0)
    bCenter:SetPoint("TOPRIGHT", bRight, "TOPLEFT", 0, 0)
    UI.bannerSlices = { left = bLeft, center = bCenter, right = bRight }

    -- Title (SOP §5): the full name + version read from the .toc,
    -- in Cinzel Bold 20pt — set defensively: if the font ever
    -- fails to load, the title falls back to GameFontNormalLarge
    -- instead of going blank. (The twins' construction verbatim.)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    UI.titleCinzel = title:SetFont(
        "Interface\\AddOns\\IdealTalentComparisonHelper\\CinzelBold.ttf", 20, "")
    if not UI.titleCinzel then
        title:SetFontObject("GameFontNormalLarge")
    end
    title:SetPoint("TOP", f, "TOP", 0, -17)
    title:SetText(ITCH.NAME .. " v" .. ITCH.VERSION)
    title:SetTextColor(0.83, 0.69, 0.22) -- metallic gold (SOP §5)
    UI.titleLabel = title

    -- Subtitle slot (SOP §5; Thaxtin 2026-12-26: functional
    -- subtitle under title, ALL addons): live spec / follow /
    -- next point, driven by UI.RefreshSubtitle. Never a pitch.
    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sub:SetPoint("TOP", title, "BOTTOM", 0, -2)
    sub:SetText("")
    sub:SetTextColor(1, 0.87, 0.60)
    UI.subtitleLabel = sub
    UI.RefreshSubtitle()

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPLEFT", f, "TOPLEFT", WIN_W - 34, -6)
    close:SetScript("OnClick", function() UI.Hide() end)

    UI.tabButtons = {}
    -- The tab row is CENTRED in the panel (1.0.18 — Thaxtin's
    -- ask, ruled by HQ as a dated ITCH-scoped amendment to SOP
    -- §8: placement only; the house kit, the selection pair and
    -- the inside-the-panel placement all stand). The row's total
    -- width — three pitches plus the last tab — is centred on
    -- the window's width; the row's y, height and pitch are
    -- §8's, unchanged.
    local tx = math.floor((WIN_W - ((#TAB_DEFS - 1) * TAB_PITCH + TAB_W)) / 2)
    for _, def in ipairs(TAB_DEFS) do
        local id = def.id
        local b = MakeTabButton(f, def.label, tx, -68, function() UI.ShowPage(id) end)
        UI.tabButtons[id] = b
        tx = tx + TAB_PITCH
    end

    BuildPanelPage("talents", true)
    BuildPanelPage("legacy", false)
    UI.pages.talents.frame:Hide()
    UI.pages.legacy.frame:Hide()
    UI.whatsNewPage = BuildTextPage("whatsnew")
    UI.aboutPage = BuildTextPage("about")

    -- The minimap tick is NOT built here any more (1.0.25,
    -- FIX-1025 §1b): it moved into each panel page's guide
    -- bar (BuildGuideBar), beside the Auto button — the
    -- window-level UI.minimapTick / UI.minimapTickLabel
    -- exposures go with the old seat. The footer reserve's
    -- left holds nothing now; the footer's own seat does not
    -- move (nothing reflows — the tick was never part of a
    -- stack).

    -- Footer (family SOP §12, FINAL form — Thaxtin via HQ,
    -- 2026-12-19; landed 1.0.17): the credit, then the addon's
    -- own name and slash, nothing else — the About page already
    -- lists the other addons. Signature dim gold, bottom centre,
    -- and WIDTH-LIMITED to the panel, so the string can never
    -- run past the panel's edges (Thaxtin's IOPEN catch); the
    -- suite asserts the rendered width against the limit.
    local footer = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    footer:SetPoint("BOTTOM", f, "BOTTOM", 0, 8)
    footer:SetWidth(WIN_W - 100)
    footer:SetText("An Ideal addon by Thaxtin — Ideal Talent Comparison Helper (/itch)")
    footer:SetTextColor(0.62, 0.53, 0.36)
    UI.footerLabel = footer

    -- Live-panel freshness on trait changes lives with the read
    -- triggers now (the readEvents frame in the Live loading
    -- section, 1.0.11): the peer-consensus event set invalidates
    -- the pre-read and reloads live panels — the single
    -- TRAIT_CONFIG_UPDATED hook this build used to register here
    -- could never rescue a failed first load, because the latch
    -- it guarded was the thing that had failed.
    return f
end

function UI.Show(page)
    UI.Build()
    UI.frame:Show()
    UI.frame:Raise()
    UI.ShowPage(page or UI.currentPage or "talents")
end

function UI.Hide()
    if UI.frame then UI.frame:Hide() end
end

function UI.Toggle(page)
    UI.Build()
    if UI.frame:IsShown() and (not page or page == UI.currentPage) then
        UI.Hide()
    else
        UI.Show(page)
        -- Opening the panel is proof the player is looking; re-read
        -- the Titan bar then too (1.0.30: a login-timing blank must
        -- not survive the first open). Guarded — Titan.lua loads
        -- before UI.lua, but the feed may be absent entirely.
        if ITCH.Titan and ITCH.Titan.RefreshBar then
            ITCH.Titan.RefreshBar()
        end
    end
end

-- ITCH regression harness — WoW API stubs for headless Lua 5.4.
-- Geometry model: every frame records TOPLEFT-anchored points and a
-- size; absolute rects are computed in "distance from screen top-left,
-- y down" coordinates so overlap assertions are meaningful. WoW offsets
-- follow the client convention (negative y = downward), converted here.

unpack = table.unpack
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local Harness = {}
_G.Harness = Harness

Harness.chatLog = {}
Harness.chatWindows = { [1] = "General" } -- tests may add [2] = "Test"

-- ---------------------------------------------------------------------------
-- Widget stub
-- ---------------------------------------------------------------------------
local Widget = {}
Widget.__index = Widget

Harness.allWidgets = {}
local function NewWidget(kind, name, parent)
    local w = setmetatable({}, Widget)
    w.kind = kind
    w.name = name
    w.parent = parent
    w.children = {}
    w.points = {}
    w.w, w.h = 0, 0
    w.shown = true
    w.scripts = {}
    w.text = ""
    w.checked = false
    w.value = 0
    w.events = {}
    if parent then parent.children[#parent.children + 1] = w end
    if name then _G[name] = w end
    Harness.allWidgets[#Harness.allWidgets + 1] = w
    return w
end
Harness.NewWidget = NewWidget

function Widget:SetRotation(rad) self.rotation = rad end
function Widget:SetSize(w, h) self.w, self.h = w or 0, h or 0 end
function Widget:SetWidth(w) self.w = w or 0 end
function Widget:SetHeight(h) self.h = h or 0 end
function Widget:GetSize() return self.w, self.h end
function Widget:GetWidth() return self.w end
function Widget:GetHeight() return self.h end
function Widget:SetPoint(point, rel, relPoint, x, y)
    -- The client's three-argument form — SetPoint(point, x, y),
    -- anchored to the widget's parent — is the form the
    -- family's SOP §2 sheet construction ships in (IDLE.lua /
    -- IRS Options.lua: sheet:SetPoint("TOPLEFT", 18, -18)).
    -- Model it (1.0.21): without this branch the sheet's
    -- anchors record the offsets as the relative frame and
    -- the rect model breaks on a number.
    if type(rel) == "number" then
        x, y = rel, relPoint
        rel, relPoint = self.parent, point
    end
    if type(rel) == "string" then rel = _G[rel] end
    self.points[#self.points + 1] = {
        point = point, rel = rel, relPoint = relPoint or point,
        x = x or 0, y = y or 0,
    }
end
function Widget:ClearAllPoints() self.points = {} end
-- The client's GetPoint: point, relativeTo, relativePoint,
-- xOfs, yOfs for the i-th anchor (1.0.18 — UI.SetBandExpanded
-- reads the window's CENTRE anchor to step its offset when the
-- window grows, keeping the top edge where it was).
function Widget:GetPoint(i)
    local p = self.points[i or 1]
    if not p then return nil end
    return p.point, p.rel, p.relPoint, p.x, p.y
end
function Widget:SetAllPoints(rel)
    if type(rel) == "string" then rel = _G[rel] end
    self.points = { { point = "TOPLEFT", rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 } }
    if rel then self.w, self.h = rel.w, rel.h end
end
-- Absolute rect: { left=, top=, right=, bottom= } in y-down coordinates.
function Widget:GetRect()
    -- A widget anchored at both corners against the same
    -- parent — the §2 sheet (TOPLEFT + BOTTOMRIGHT, inset 18)
    -- — spans between its anchors: the client's two-anchor
    -- geometry (1.0.21). No other widget in the payload
    -- anchors BOTTOMRIGHT, so the branch reaches only the
    -- construction it models.
    local firstP, lastP = self.points[1], self.points[#self.points]
    if firstP and lastP and firstP ~= lastP
        and firstP.point == "TOPLEFT" and lastP.point == "BOTTOMRIGHT"
        and firstP.rel and firstP.rel == lastP.rel then
        local rr = firstP.rel:GetRect()
        return {
            left = rr.left + firstP.x, top = rr.top - firstP.y,
            right = rr.right + lastP.x, bottom = rr.bottom - lastP.y,
        }
    end
    local p = self.points[#self.points]
    if not p or not p.rel then
        return { left = 0, top = 0, right = self.w, bottom = self.h }
    end
    local r = p.rel:GetRect()
    local left, top
    if p.point == "CENTER" and p.relPoint == "CENTER" then
        left = (r.left + r.right) / 2 + p.x - self.w / 2
        top = (r.top + r.bottom) / 2 - p.y - self.h / 2
    elseif p.point == "CENTER" and p.relPoint == "TOPLEFT" then
        -- The connector lines' anchor (UI.lua): the texture's
        -- centre sits at the relative frame's top-left + offset.
        left = r.left + p.x - self.w / 2
        top = r.top - p.y - self.h / 2
    elseif p.point == "CENTER" and p.relPoint == "TOPRIGHT" then
        -- The search badge/pulse anchor (UI.lua): centre at the
        -- relative frame's top-right + offset.
        left = r.right + p.x - self.w / 2
        top = r.top - p.y - self.h / 2
    elseif p.point == "TOPLEFT" and p.relPoint == "TOPLEFT" then
        left = r.left + p.x
        top = r.top - p.y
    elseif p.point == "TOPLEFT" and p.relPoint == "CENTER" then
        left = (r.left + r.right) / 2 + p.x
        top = (r.top + r.bottom) / 2 - p.y
    elseif p.point == "TOPLEFT" and p.relPoint == "TOPRIGHT" then
        -- The guide bar's minimap tick anchors to the Auto
        -- button's right edge, and its label to the tick's
        -- (1.0.25, FIX-1025 §1b): the client's geometry for
        -- the pair is the relative frame's right edge plus x,
        -- its top less y. Modelled when §1b first needed it;
        -- the only earlier users of the pair (the node
        -- tooltip, the banner centre slice) assert no rect
        -- through it, so the branch moves no standing row.
        left = r.right + p.x
        top = r.top - p.y
    else
        left = r.left + p.x
        top = r.top - p.y
    end
    local rect = { left = left, top = top, right = left + self.w, bottom = top + self.h }
    if self.rotation then
        -- A rotated texture's rect is the axis-aligned box of its
        -- rotated corners, about the same centre. (The UI's
        -- connector lines are sized, centred, then rotated; the
        -- unmodelled rotation left their rects lying unrotated,
        -- which the real capture's geometry exposed.)
        local cx, cy = (rect.left + rect.right) / 2, (rect.top + rect.bottom) / 2
        local c = math.abs(math.cos(self.rotation))
        local s = math.abs(math.sin(self.rotation))
        local w2, h2 = self.w * c + self.h * s, self.w * s + self.h * c
        rect = { left = cx - w2 / 2, right = cx + w2 / 2,
            top = cy - h2 / 2, bottom = cy + h2 / 2 }
    end
    return rect
end
function Widget:GetCenter()
    local r = self:GetRect()
    return (r.left + r.right) / 2, (r.top + r.bottom) / 2
end
function Widget:GetEffectiveScale() return 1 end

function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:SetShown(v) self.shown = v and true or false end
function Widget:IsShown() return self.shown end
function Widget:SetText(t) self.text = t or "" end
function Widget:GetText() return self.text end
function Widget:SetScript(name, fn) self.scripts[name] = fn end
function Widget:GetScript(name) return self.scripts[name] end
function Widget:HookScript(name, fn) self.scripts[name] = fn end
function Widget:FireScript(name, ...)
    local fn = self.scripts[name]
    if fn then return fn(self, ...) end
end
-- Events are RECORDED and deliverable (1.0.11): the old no-op stub
-- made event timing and readiness — the read restart's whole
-- trigger design — unexercisable on the bench (the study's
-- harness note). Harness.FireEvent delivers an event to every
-- widget that registered it and carries an OnEvent script, the
-- client's shape.
function Widget:RegisterEvent(event) self.events[event] = true end
function Widget:RegisterUnitEvent(event) self.events[event] = true end
function Widget:UnregisterEvent(event) self.events[event] = nil end
function Harness.FireEvent(event, ...)
    for _, w in ipairs(Harness.allWidgets) do
        if w.events and w.events[event] and w.scripts and w.scripts.OnEvent then
            w.scripts.OnEvent(w, event, ...)
        end
    end
end
function Widget:RegisterForClicks(...) self.clicks = { ... } end
function Widget:RegisterForDrag() end
-- NOTE: no backdrop methods on the base Widget. On the real client the
-- backdrop API (SetBackdrop & family) exists only on frames created
-- with the BackdropTemplate mixin; _G.CreateFrame below grants these
-- methods per-instance only when the template names BackdropTemplate.
-- (1.0.0 shipped a window that crashed on first open because this stub
-- used to provide SetBackdrop unconditionally.)
function Widget:SetToplevel() end
function Widget:SetFrameStrata(s) self.strata = s end
function Widget:SetFrameLevel(n) self.level = n end
function Widget:GetParent() return self.parent end
-- Frame level/strata read back (1.0.12): the tooltip-layer rows
-- assert a frame's effective level against the panel's through
-- the client's own getters — so the stub returns what was set
-- (an unset level reads 0, an unset strata "MEDIUM", the
-- client's defaults for an ordinary frame). The stub keeps a
-- set level sticky, which is true of ordinary frames — and was
-- exactly the wrong model for GameTooltip, whose level the
-- client re-sets on show. That mismatch is why 1.0.12's raise
-- passed here and failed live; S25 tripwires GameTooltip
-- instead of trusting it.
function Widget:GetFrameLevel() return self.level or 0 end
function Widget:GetFrameStrata() return self.strata or "MEDIUM" end
-- Draw order against the panel (1.0.16): the Lab's live probe
-- (FINDINGS-2026-12-20-itch-draworder, run on ITCH 1.0.15)
-- settled what this stub must model — PARENTAGE is the gate.
-- A frame parented to the screen (UIParent) renders above the
-- panel's bare backdrop at best: the panel's CHILDREN cover it
-- at any strata and any level (the probe's screen-parented
-- frame at level 1100 still passed under the panel's buttons).
-- A frame parented INTO the panel enters the panel's own
-- layer stack, where its level relative to the panel's orders
-- it against the panel's content — the probe's panel child at
-- + 10 sat on top of everything. The probe also read the
-- panel's level at 100 before AND after a drag: the panel
-- does not climb, which is why 1.0.15's RaiseWindow model is
-- GONE from this harness — it modelled a move the client
-- never makes, and the row built on it certified a mechanism
-- that does not exist. DrawsOverPanel encodes the probe's
-- rule: a frame draws over the panel's content iff it stands
-- in the panel's own stack (the panel is in its parent chain)
-- at a level above the panel's own. Anything screen-parented
-- fails at any level — that failure is a row S25 asserts.
function Harness.DrawsOverPanel(frame, panel)
    if not frame or not panel then return false end
    local f = frame
    while f do
        if f == panel then
            return frame:GetFrameLevel() > panel:GetFrameLevel()
        end
        f = f.parent
    end
    return false
end
function Widget:SetMovable() end
-- Records its argument: a frame the code never clamps reads back nil,
-- so a suite row asserting == true can genuinely fail (1.0.8).
function Widget:SetClampedToScreen(v) self.clampedToScreen = v and true or false end
function Widget:EnableMouse() end
function Widget:StartMoving() end
function Widget:StopMovingOrSizing() end
function Widget:Raise() end
function Widget:SetAutoFocus() end
function Widget:SetMultiLine() end
function Widget:HighlightText() end
function Widget:ClearFocus() end
function Widget:SetFocus() end
function Widget:SetChecked(v) self.checked = v and true or false end
function Widget:GetChecked() return self.checked end
function Widget:SetMinMaxValues(lo, hi) self.minV, self.maxV = lo, hi end
function Widget:SetValueStep() end
function Widget:SetValue(v)
    if self.value ~= v then
        self.value = v
        if self.scripts.OnValueChanged then
            self.scripts.OnValueChanged(self, v)
        end
    else
        self.value = v
    end
end
function Widget:GetValue() return self.value end
function Widget:SetScrollChild(child) self.scrollChild = child end
function Widget:UpdateScrollChildRect() end
-- Records its argument (1.0.9): the About/What's New scroll-reset rows
-- assert ShowPage returned the scroll to 0, so a no-op stub would
-- certify a reset that never happened.
function Widget:SetVerticalScroll(v) self.verticalScroll = v or 0 end
function Widget:GetVerticalScroll() return self.verticalScroll or 0 end
-- Records its argument (1.0.20, FIX-1020 §1b): the band's wrap
-- rows assert the middle cell's wrap is OFF and the side cells'
-- ON — the middle figure is one line by construction, and a
-- no-op stub would certify a wrap state that was never set
-- (the SetVerticalScroll precedent above; the diagnosis named
-- this stub as one of the instruments never pointed at the
-- middle column).
function Widget:SetWordWrap(wrap) self.wordWrap = wrap end
function Widget:SetJustifyH() end
function Widget:SetFontObject(name) self.fontObject = name end
-- Font/text-colour/texcoord recording (1.0.9): the banner, title and
-- text-tier rows assert what the construction actually set. SetFont
-- answers Harness.fontOK (default true) so the title's defensive
-- fallback can be exercised by flipping it to false.
function Widget:SetFont(path, size, flags)
    self.font = { path = path, size = size, flags = flags }
    return Harness.fontOK ~= false
end
function Widget:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a } end
function Widget:GetTextColor()
    local c = self.textColor or {}
    return c[1], c[2], c[3], c[4]
end
function Widget:SetTexCoord(l, r, t, b) self.texCoord = { l, r, t, b } end
function Widget:SetEnabled(v) self.enabled = v end
function Widget:IsEnabled() return self.enabled ~= false end
function Widget:GetStringHeight()
    local width = self.w > 0 and self.w or 400
    local charsPerLine = math.max(10, math.floor(width / 7))
    local lines = 0
    for line in (self.text .. "\n"):gmatch("(.-)\n") do
        lines = lines + math.max(1, math.ceil(#line / charsPerLine))
    end
    return math.max(lines, 1) * 12
end
-- Rendered width on the same per-character model as
-- GetStringHeight (1.0.17): ~7px per character at GameFontNormal,
-- ~6px at GameFontNormalSmall. The footer-width row asserts a
-- rendered string against the panel — a stub that answered 0
-- would certify any string as fitting.
function Widget:GetStringWidth()
    local per = self.template == "GameFontNormalSmall" and 6 or 7
    return #self.text * per
end
function Widget:AddMessage(msg)
    Harness.chatLog[#Harness.chatLog + 1] = { frame = self.name, msg = msg }
end
function Widget:SetOwner() end
function Widget:AddLine(text, r, g, b, wrap)
    self.lines = self.lines or {}
    self.lines[#self.lines + 1] = text
end

-- The client validates CreateTexture's draw-layer argument
-- against a closed set — BACKGROUND, BORDER, ARTWORK, OVERLAY,
-- HIGHLIGHT — and throws a bad-argument error on anything
-- outside it ("LOW" is a frame strata, not a draw layer; 1.0.18
-- shipped it in the connector call and the live client refused
-- it on every refresh — FIX-1019-DESKCHECK.md). The stub models
-- the client's validation, not the code's assumption (the
-- family stub-semantics rule: a stub that mirrors the
-- assumption certifies the assumption). A nil layer stays
-- legal — the client applies its default.
local DRAW_LAYERS = {
    BACKGROUND = true, BORDER = true, ARTWORK = true,
    OVERLAY = true, HIGHLIGHT = true,
}
function Widget:CreateTexture(_, layer)
    if layer ~= nil and not DRAW_LAYERS[layer] then
        error("bad argument #3 to 'CreateTexture' (Usage: "
            .. "local texture = self:CreateTexture(params); "
            .. tostring(layer) .. " is not a draw layer)", 2)
    end
    local t = NewWidget("Texture", nil, self)
    t.layer = layer
    return t
end
function Widget:CreateFontString(_, layer, template)
    local fs = NewWidget("FontString", nil, self)
    fs.layer = layer
    fs.template = template
    return fs
end
-- Texture methods. SetTexture/SetVertexColor/SetAlpha/SetDrawLayer
-- record what they were given (1.0.8) so the panel-watermark row can
-- assert the constructed path and parameters — and fail if the
-- construction changes or disappears.
function Widget:SetTexture(path) self.texturePath = path end
-- House-kit recording (1.0.10): the tab rows assert the kit's
-- construction — the registered font string, the highlight/pushed
-- pair and every colour texture — so the stubs record what they
-- were given rather than swallowing it.
function Widget:SetFontString(fs) self.fontString = fs end
function Widget:GetFontString() return self.fontString end
function Widget:SetHighlightTexture(t) self.highlightTexture = t end
function Widget:SetPushedTexture(t) self.pushedTexture = t end
function Widget:SetColorTexture(r, g, b, a) self.colorTexture = { r, g, b, a } end
-- Records its argument (1.0.21, SEARCH-PRESENTATION-STUDY §5 —
-- a stub debt the search build pays first): the badge rows
-- assert the atlas the code named; the old bare no-op would
-- certify any atlas, or none. Same for SetDesaturated: the
-- non-interference rows assert a ranked non-match keeps
-- SetDesaturated(false) under an active query, which a no-op
-- stub cannot see either way. SetBlendMode joins them: the
-- pulse's ADD blend is construction, recorded like the rest.
function Widget:SetAtlas(name) self.atlasName = name end
function Widget:SetVertexColor(r, g, b, a) self.vertexColor = { r, g, b, a } end
function Widget:SetAlpha(a) self.alpha = a end
function Widget:SetDrawLayer(layer, subLevel)
    self.drawLayer, self.drawSubLevel = layer, subLevel
end
function Widget:SetDesaturated(v) self.desaturated = v and true or false end
function Widget:SetBlendMode(mode) self.blendMode = mode end
function Widget:SetRotation() end

-- Animation groups (1.0.21): the search badge's pulse is a
-- group built in code on the pulse texture — two Alpha
-- animations, looping, played while the badge shows (the
-- game's own template construction, via the client's
-- SimpleAnimatableObject route the peers also use). The stub
-- records the construction — animations with their kinds,
-- orders, durations and from/to alphas, the looping mode,
-- and the play state — so the bench asserts what was built;
-- a no-op stub would certify a pulse that does not exist.
local AnimGroup = {}
AnimGroup.__index = AnimGroup
local Anim = {}
Anim.__index = Anim
function Anim:SetDuration(d) self.duration = d end
function Anim:SetOrder(n) self.order = n end
function Anim:SetFromAlpha(a) self.fromAlpha = a end
function Anim:SetToAlpha(a) self.toAlpha = a end
function Anim:SetSmoothing(s) self.smoothing = s end
function AnimGroup:CreateAnimation(kind)
    local a = setmetatable({ kind = kind }, Anim)
    self.animations[#self.animations + 1] = a
    return a
end
function AnimGroup:SetLooping(mode) self.looping = mode end
function AnimGroup:GetLooping() return self.looping end
function AnimGroup:Play() self.playing = true end
function AnimGroup:Stop() self.playing = false end
function AnimGroup:IsPlaying() return self.playing == true end
function Widget:CreateAnimationGroup()
    local g = setmetatable({ animations = {}, playing = false }, AnimGroup)
    self.animGroups = self.animGroups or {}
    self.animGroups[#self.animGroups + 1] = g
    return g
end

-- ---------------------------------------------------------------------------
-- Global WoW environment
-- ---------------------------------------------------------------------------
_G.UIParent = NewWidget("Frame", "UIParent", nil)
UIParent.w, UIParent.h = 1920, 1080
_G.Minimap = NewWidget("Frame", "Minimap", UIParent)
Minimap.w, Minimap.h = 140, 140
Minimap:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 1700, -20)
_G.GameTooltip = NewWidget("Frame", "GameTooltip", nil)
-- The client's GameTooltip lives in TOOLTIP strata (a client
-- fact, not a convenience): model it. It still serves the
-- surfaces that legitimately use it (the minimap button's
-- tooltip, S14) — but ITCH's node tooltips are its own frame
-- since 1.0.14, and S25 wraps this widget's methods in a
-- tripwire so any node-hover touch fails the suite.
_G.GameTooltip.strata = "TOOLTIP"
_G.DEFAULT_CHAT_FRAME = NewWidget("Frame", "ChatFrame1", nil)
for i = 1, 10 do
    if not _G["ChatFrame" .. i] then
        _G["ChatFrame" .. i] = NewWidget("Frame", "ChatFrame" .. i, nil)
    end
end

-- BackdropTemplate-gated methods, granted per-instance by CreateFrame.
local BackdropImpl = {}
function BackdropImpl.SetBackdrop(self, info) self.backdropInfo = info end
function BackdropImpl.GetBackdrop(self) return self.backdropInfo end
function BackdropImpl.SetBackdropColor(self, r, g, b, a)
    self.backdropColor = { r, g, b, a }
end
function BackdropImpl.GetBackdropColor(self)
    local c = self.backdropColor or {}
    return c[1], c[2], c[3], c[4]
end
function BackdropImpl.SetBackdropBorderColor(self, r, g, b, a)
    self.backdropBorderColor = { r, g, b, a }
end
function BackdropImpl.GetBackdropBorderColor(self)
    local c = self.backdropBorderColor or {}
    return c[1], c[2], c[3], c[4]
end
function BackdropImpl.ApplyBackdrop(self) end
Harness.BackdropImpl = BackdropImpl

function _G.CreateFrame(kind, name, parent, template)
    local w = NewWidget(kind, name, parent)
    w.template = template
    if type(template) == "string"
        and template:find("BackdropTemplate", 1, true) then
        w.hasBackdropTemplate = true
        for method, fn in pairs(BackdropImpl) do w[method] = fn end
    end
    -- UIPanelScrollFrameTemplate carries a ScrollBar child on the
    -- client (1.0.9): model it, so the scrollbar-visibility rows read
    -- the same field the addon code drives (scroll.ScrollBar).
    if type(template) == "string"
        and template:find("UIPanelScrollFrameTemplate", 1, true) then
        w.ScrollBar = NewWidget("Slider", nil, w)
        -- The template's bar rides the scroll frame's right edge
        -- for the frame's full height, its head (the up-arrow
        -- button) at the frame's top (1.0.22 — FIX-1022
        -- Finding 3, read off Thaxtin's screenshot and the
        -- template's standard construction): model the bar's
        -- rect as that right-edge strip, derived from the
        -- frame's own rect at read time, so the rect follows
        -- the frame when the band resizes. 16 wide, the
        -- template's standard bar width.
        local bar = w.ScrollBar
        bar.GetRect = function(self)
            local fr = self.parent:GetRect()
            return {
                left = fr.right - 16, top = fr.top,
                right = fr.right, bottom = fr.bottom,
            }
        end
    end
    return w
end

function _G.FCF_GetChatWindowInfo(i)
    return Harness.chatWindows[i]
end

-- Timers (1.0.11): C_Timer.After queues; Harness.FlushTimers runs
-- the queue dry (bounded). The read restart's delayed pre-read and
-- its zero-delay event coalescing are exercised through this.
Harness.timers = {}
_G.C_Timer = {
    After = function(_, fn)
        if type(fn) == "function" then
            Harness.timers[#Harness.timers + 1] = fn
        end
    end,
}
function Harness.FlushTimers()
    local guard = 0
    while #Harness.timers > 0 and guard < 200 do
        guard = guard + 1
        local fn = table.remove(Harness.timers, 1)
        fn()
    end
end

-- Combat state (1.0.11): tests set Harness.inCombat; the read
-- restart's deferral reads it through the client's own function.
function _G.InCombatLockdown()
    return Harness.inCombat == true
end

-- canaccessvalue: plain Lua values are all accessible; a value the
-- fixtures marked secret is not (the predicate Lazy's Safe pairs
-- with issecretvalue, and the Adapter's gates now check both).
function _G.canaccessvalue(v)
    if v == nil then return true end
    return Harness.secrets[v] ~= true
end

function _G.GetCursorPosition() return 0, 0 end
function _G.IsShiftKeyDown() return Harness.shiftDown or false end
_G.SlashCmdList = {}

-- Client state, installed by fixtures.
Harness.client = nil
function _G.UnitClass()
    local c = Harness.client
    return c.className, c.classFile, c.classID
end
function _G.UnitLevel() return Harness.client.level end

-- Addon metadata: the harness models the client's GetAddOnMetadata by
-- reading the addon's real .toc (parsed in LoadAddon below), so the
-- .toc stays the single source of truth in tests exactly as live.
Harness.addonMeta = {}
function _G.GetAddOnMetadata(_, field)
    return Harness.addonMeta[field]
end

-- Secret values: plain Lua has none, so the harness models them as a
-- set of marked values. issecretvalue answers membership; fixtures
-- mark a value with Harness.MakeSecret and clear with ClearSecrets.
-- (Marked numbers/strings are interned values — a fixture marks a
-- value only when no other field in that fixture carries it.)
Harness.secrets = {}
function Harness.MakeSecret(v)
    if v ~= nil then Harness.secrets[v] = true end
    return v
end
function Harness.ClearSecrets()
    Harness.secrets = {}
end
function _G.issecretvalue(v)
    if v == nil then return false end
    return Harness.secrets[v] == true
end

-- Addon loader: loads the addon's files in .toc order into one namespace.
function Harness.LoadAddon(dir)
    -- The .toc is the metadata source: parse its Version/Title for
    -- the GetAddOnMetadata model above before any addon file loads
    -- (Core.lua reads its version from it at load time).
    local tocFile = io.open(dir .. "/IdealTalentComparisonHelper.toc", "r")
    if tocFile then
        for line in tocFile:lines() do
            local key, value = line:match("^##%s*([%w%-]+):%s*(.-)%s*$")
            if key == "Version" or key == "Title" then
                Harness.addonMeta[key] = value
            end
        end
        tocFile:close()
    end
    local ITCH = {}
    local files = {
        "Core.lua", "Titan.lua", "Store.lua", "Log.lua", "Adapter.lua", "Model.lua", "EffectDB.lua",
        "EffectDB_Warlock.lua", "EffectDB_Legacy.lua", "Summary.lua",
        "Guide.lua", "ImportExport.lua", "UI.lua", "Minimap.lua", "FrameButtons.lua",
    }
    for _, file in ipairs(files) do
        local chunk, err = loadfile(dir .. "/" .. file)
        if not chunk then error("loadfile " .. file .. ": " .. tostring(err)) end
        chunk("IdealTalentComparisonHelper", ITCH)
    end
    return ITCH
end

return Harness

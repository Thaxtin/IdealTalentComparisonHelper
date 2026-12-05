-- Ideal Talent Comparison Helper (ITCH) — Guide.lua
-- The locked guide build + Auto offer, for talents AND Legacy.
--
-- Settled behaviour (Jason, 2026-12-01/02):
--   * Lock: pin a build as the guide for this character + spec group.
--     A locked build is a REFERENCE even with Auto off.
--   * Auto On: ALSO locks the build. Auto Off: NEVER unlocks it.
--   * NOTHING pops up on level-up / point-earned. Ever. (Never in a
--     dungeon either.) The offer happens only when the player OPENS
--     the talent window with a point actually spendable.
--   * The offer places ONE point toward the guide, through the game's
--     own confirmation, then waits. (TF's follow-mode history: silently
--     auto-placing caused real incidents, twice — ask-first, always.)
--   * Auto only ever offers a point the game actually lets you spend —
--     the budget comes from the tree currency, never from level math,
--     so Legacy-granted early points are respected (gap 3.9).
--
-- DIVERGENCE (gap 3.1 — defined before any point is offered):
--   On window open, first check live ⊆ guide (Model.IsSubset).
--   * Subset: offer the next guide point (the first order step whose
--     live rank is below the guide rank).
--   * NOT a subset: NO point is offered. The player gets a plain notice:
--     "You've spent points outside this guide" + Keep guide / Update
--     guide to match what I have / Unlock. Guiding from a false premise
--     is the feature's worst failure; it is designed out here.
--   * Staged (uncommitted) changes present: stay silent (gap 3.6).
--   * In combat: stay silent.
--   * Order-less guide (hasOrder=false): a derived order is computed by
--     prerequisite-respecting fill and SHOWN as derived; if no legal
--     order exists, the build cannot be locked until fixed — explained,
--     not silently refused (gap 3.2).
--
-- LEGACY differences: no level anything. Auto offers the next point only
-- when a Legacy point has actually been EARNED and is spendable, and the
-- guide view shows real progress toward the next earning step in the
-- plan (Adapter.FetchLegacyProgress — e.g. "Tailoring 108/150").

ITCH.Guide = {}
local G = ITCH.Guide

function G.OnLogin()
    -- State itself lives in Store (per character + spec group); nothing
    -- to compute until the talent window opens.
end

function G.State()
    return ITCH.Store.GuideState(ITCH.Adapter.GetSpecGroup())
end

-- Lock/Unlock button. Locking validates that a legal order exists (or
-- derives + discloses one). Returns true or false + reason.
function G.SetLocked(build, locked)
    local st = G.State()
    if locked then
        if not build.hasOrder and not build.derivedOrder then
            -- TODO (build pass): derive order via prerequisite-respecting
            -- fill over the live catalog; set build.derivedOrder = true.
            return false, "This build doesn't record the order its points were taken in, and ITCH couldn't work out a legal order for it, so it can't be followed as a guide yet."
        end
        st.buildID = build.id
        st.locked = true
    else
        st.locked = false
        st.auto = false -- unlocking clears the guide entirely; Auto with
                        -- no guide is meaningless. (Auto Off alone never
                        -- does this — see SetAuto.)
    end
    return true
end

-- Auto On/Off button. The label literally reads "Auto On" / "Auto Off".
-- Auto On locks too; Auto Off never unlocks (settled asymmetry).
function G.SetAuto(build, on)
    local st = G.State()
    if on then
        local ok, err = G.SetLocked(build, true)
        if not ok then return false, err end
        st.auto = true
    else
        st.auto = false
    end
    return true
end

-- Called when the game's talent window opens (event wiring is a
-- TODO-PROBE: the Forever talent-frame show event/hook). Returns an
-- offer { nodeID=, talentName= } or nil + reason-key for silence/notice.
function G.CheckOffer(kind)
    local st = G.State()
    if not st.auto or not st.locked or not st.buildID then return nil, "noguide" end
    if ITCH.Adapter.InCombat() then return nil, "combat" end
    if ITCH.Adapter.HasStagedChanges() then return nil, "staged" end
    -- Foundation stub: subset check + next-step selection land in the
    -- Guide build pass, exactly per the header's state table.
    return nil, "stub"
end

-- The 4-state table every future change must preserve:
--   locked=F auto=F : no guide. Nothing offered, nothing shown as guide.
--   locked=T auto=F : guide is reference only. Next-point marker shown
--                     in ITCH's panes; no offer on window open.
--   locked=T auto=T : reference + offer on talent-window open (above).
--   locked=F auto=T : IMPOSSIBLE — SetAuto(true) locks first, and
--                     SetLocked(false) clears auto. Do not allow it.

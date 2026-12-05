-- Ideal Talent Comparison Helper (ITCH) — Apply.lua
-- Spending real points. MAIN PAGE ONLY — sandbox panes never apply; they
-- export/copy a build to the main page and apply happens there.
--
-- The flow is MYTalent's, the best in the peer set (steal it nearly
-- verbatim — talents CODE-REVIEW §6.1):
--   1. PRE-FLIGHT: wrong class / no config / can't edit / in combat /
--      STAGED CHANGES PRESENT -> refuse, with the reason. Compute live
--      vs target per node: any node where live > target is a CONFLICT.
--   2. ADD-ONLY: conflicts abort the whole apply. ITCH never removes
--      points. If the target is not a superset of live, the user is told
--      a respec is needed first (the diff column header says this too,
--      before they ever reach for Apply — gap 3.7).
--   3. CONFIRMATION: a dialog with EXACT counts (live spent -> target
--      spent -> points to add) plus the line "Points can't be taken back
--      by ITCH afterwards — undoing this means respeccing."
--   4. EXECUTION: repeated PurchaseRank passes (passes, so prerequisites
--      / gates open as points land — LegacyManager/Legacy Swap pattern),
--      then one commit.
--   5. FAILURE: attempt rollback; report honestly what landed and
--      whether the rollback held (MYT's dialog wording is the model).
--   6. VERIFY-AFTER: re-read the live tree and diff per node against the
--      target; report any difference by name.
-- Every step is written to the capped apply log (Store.LogApply).

ITCH.Apply = {}
local Ap = ITCH.Apply

-- Pre-flight. Returns plan { additions = {nodeID,...}, addCount = n }
-- or nil + plain-language reason.
function Ap.Preflight(liveRanks, target)
    if ITCH.Adapter.InCombat() then
        return nil, "You can't change talents in combat."
    end
    if ITCH.Adapter.HasStagedChanges() then
        return nil, "You have unconfirmed talent changes open. Confirm or undo them in the talent window first."
    end
    if not ITCH.Adapter.CanEditTalents() then
        return nil, "The game won't let you change talents here right now."
    end
    local additions, addCount = {}, 0
    for nodeID, r in pairs(target.ranks) do
        local live = liveRanks[nodeID]
        local liveRank = live and live.rank or 0
        if live and live.entry ~= r.entry then
            return nil, "One of your chosen talents would have to change to a different option. ITCH only adds points — respec first if you want that change."
        end
        if liveRank > (r.rank or 0) then
            return nil, "This build has fewer points in a talent you already have. ITCH only adds points — respec first if you want that change."
        end
        if (r.rank or 0) > liveRank then
            additions[#additions + 1] = nodeID
            addCount = addCount + ((r.rank or 0) - liveRank)
        end
    end
    -- Live nodes missing from the target are also conflicts (add-only
    -- means the target must cover everything already spent).
    for nodeID, live in pairs(liveRanks) do
        if (live.rank or 0) > 0 and not target.ranks[nodeID] then
            return nil, "This build leaves out a talent you already have points in. ITCH only adds points — respec first if you want that change."
        end
    end
    if addCount == 0 then
        return nil, "Your current build already matches this one — nothing to add."
    end
    return { additions = additions, addCount = addCount }
end

-- Confirmation + execution + verify. The UI calls this after showing
-- the confirmation dialog (StaticPopup wiring lands in the UI pass;
-- TODO-PROBE: StaticPopup template behaviour on Forever).
function Ap.Execute(liveRanks, target, catalog)
    local plan, err = Ap.Preflight(liveRanks, target)
    if not plan then ITCH.Print(err) return false end
    -- Foundation stub: purchase passes / commit / rollback / verify are
    -- implemented in the Apply build pass against Adapter calls, in the
    -- exact order documented in the header. Nothing here may spend a
    -- point until the TODO-PROBE items for PurchaseRank/CommitConfig
    -- argument shapes are verified in the live client.
    ITCH.Store.LogApply({ when = time(), addCount = plan.addCount, stub = true })
    ITCH.Print("Apply is not active yet in this foundation build.")
    return false
end

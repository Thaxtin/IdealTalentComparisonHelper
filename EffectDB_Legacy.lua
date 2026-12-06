-- Ideal Talent Comparison Helper — EffectDB_Legacy.lua
-- Legacy perk effect data, seeded ONLY from verified research on file.
-- The Legacy research (deep dive 2026-12-02; hotspot re-research
-- 2026-12-04, Pass B; Legacy alts report 2026-11-23) verifies the
-- system's structure (3 trees, 21 perks, 69 ranks, 5/10 point gates,
-- 16-point per-character cap read live) and exactly ONE perk's per-rank
-- numbers to the two-source standard:
--
--   Well Rested (Adventure): client text quoted independently by The
--   Forever Era and ForeverWow, consistent with raiddex's in-game
--   tooltip tables — rested XP accumulates 4/8/12/16/20% faster and
--   the rested cap rises by the same 4/8/12/16/20%.
--
-- Every other perk renders "effect not yet catalogued" until its
-- numbers are verified to the same standard. Nothing is guessed, and
-- nothing is taken from a peer addon's bundled data.

local _, ITCH = ...

ITCH.EffectDB.RegisterLegacy({
    ["Well Rested"] = {
        maxRank = 5,
        source = "client text via The Forever Era + ForeverWow (two independent quotes), raiddex tooltip tables consistent — Legacy research 2026-11-23 / 2026-12-04",
        confidence = "two-source-web",
        build = 71139,
        effects = {
            { text = "Rested experience accumulates %d%% faster.", values = { [1] = { 4 }, [2] = { 8 }, [3] = { 12 }, [4] = { 16 }, [5] = { 20 } } },
            { text = "Your rested experience cap is increased by %d%%.", values = { [1] = { 4 }, [2] = { 8 }, [3] = { 12 }, [4] = { 16 }, [5] = { 20 } } },
        },
    },
})

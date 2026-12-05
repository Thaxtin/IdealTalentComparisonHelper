-- Ideal Talent Comparison Helper (ITCH) — EffectDB_Warlock.lua
-- The Warlock effect database: the heart of ITCH, and the ONLY part no
-- peer addon has (none of the eight planners reviewed totals effects).
--
-- FORMAT (Talents Forever's rt style — format string + per-rank values —
-- but actually totalled by Summary.lua):
--
--   ITCH.EffectDB.WARLOCK[nodeID] = {
--       spellID = 12345,          -- join key to the LIVE node (see below)
--       verifiedBuild = nil,      -- client build this row was checked
--                                 -- against; nil until seeded for real
--       effects = {               -- ONE ROW PER EFFECT, never merged:
--           { text = "Your %s damage is increased by %d%%.",
--             scope = "Immolate", values = { 1, 2, 3, 4, 5 } },
--       },
--   }
--
-- values[rank] may be a number (substituted into %d), a non-empty string
-- (the pre-rendered line for that rank — for two-number or conditional
-- effects), an empty string (text-only row), or ABSENT — meaning that
-- rank is not verified for that effect and must render as "not yet
-- catalogued", never as a guessed number.
--
-- Rules burned in by Jason's summary-honesty decisions (2026-12-01):
--   * One line per effect with the REAL numbers at the chosen rank.
--     NEVER merge unlike effects into a combined line ("your pet's
--     damage up X%" is false when it covers one pet only). Combining is
--     allowed ONLY for the same stat with the exact same scope — and the
--     verified Warlock audit found ZERO such pairs, so expect none.
--   * Multi-effect talents get multiple rows (e.g. a talent that buffs
--     one spell's damage AND adds a proc chance = two lines).
--   * Conditional scaling is first-class text ("up to 36% — 4% per
--     active effect"), never flattened to a single number.
--   * Gained ACTIVE spells are summarised by name + cost/cooldown,
--     WITHOUT damage ranges — balance hotfixes move those numbers
--     without changing any talent's structure (gap analysis 3.4).
--     (Fixed per-tick/per-cast numbers that are part of the effect's
--     verified wording, e.g. Wrack's 45 per tick, are kept.)
--
-- SEEDING — READ BEFORE ADDING ANY ROW:
--   * Source = Forever sites / the talentsforever dataset / live client
--     tooltips, verified talent by talent.
--   * NEVER seed from Talents Forever's bundled Data.lua: the Warlock
--     combo audit (2026-12-01) proved it contaminated — it contains at
--     least six talents that do not exist in Forever (Improved Curse of
--     Weakness, Dark Pact, Improved Healthstone, Improved Spellstone,
--     Improved Firebolt, Improved Immolate) plus stale wording.
--   * Runtime integrity: Summary.lua joins rows to live nodes by
--     spellID. A row whose live spell does not match renders as
--     "not yet catalogued" — never with stale numbers (gap 3.3).
--
-- FIRST SEED (test build 0.1.0, 2026-12-05): the 12 talents verified by
--   ~/workspace/research_notes/wow-forever-warlock-talent-tooltip-verif-20261202-0047/report.md
-- and re-verified 2026-12-04 by
--   ~/workspace/research_notes/itch-hotspot-reresearch-20261204/pass-a-warlock-talents.md
-- Those reports verify talent NAMES and wording, not nodeIDs or
-- spellIDs, so the seeded rows are keyed by NAME under .byName and
-- carry spellID = nil. When a live capture supplies real nodeIDs and
-- spellIDs, rows move to nodeID keys with the spellID filled in, and
-- the spell-match join takes over. Each row states its confidence:
--   "confirmed"    — two genuinely independent sources agree on every
--                    seeded rank (or the live game itself, for Wrack).
--   "maxrank-only" — only the maximum rank is confirmed by a second
--                    independent source; lower ranks are deliberately
--                    ABSENT from values and render "not yet catalogued".
-- verifiedBuild is the client build the source data was checked
-- against: 71139 for the web-verified rows, 71309 for Wrack (Jason's
-- in-game tooltip screenshot, 2026-12-05 — the live game outranks the
-- web sources, which disagreed 60 vs 61 vs a scaled figure).

ITCH.EffectDB = ITCH.EffectDB or {}
ITCH.EffectDB.WARLOCK = {
    byName = {

    -- ============================ Affliction ============================

    ["Siphon Life"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever + wowforevertalent.online verbatim (pass A, 2026-12-04)",
        effects = {
            { text = "Gain Siphon Life: transfers %d health from the target to you every 3 sec, lasting 30 sec. (150 Mana, 30 yd range, instant)",
              values = { 11 } },
        },
    },

    ["Soul Siphon"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever + Blizzard's own hotfix text (specific-list wording); Icy Veins corroborates rank 1 (pass A)",
        -- Two numbers per rank (per-effect % and cap): values carry the
        -- pre-rendered line for each rank.
        effects = {
            { text = "Increases the damage done or health drained by your Drain Life, Drain Soul, and Wrack spells by %d%% per each of your Corruption, Siphon Life, and Bane of Agony effects active on the target, up to a maximum increase of %d%%.",
              values = {
                  "Increases the damage done or health drained by your Drain Life, Drain Soul, and Wrack spells by 4% per each of your Corruption, Siphon Life, and Bane of Agony effects active on the target, up to a maximum increase of 12%.",
                  "Increases the damage done or health drained by your Drain Life, Drain Soul, and Wrack spells by 8% per each of your Corruption, Siphon Life, and Bane of Agony effects active on the target, up to a maximum increase of 24%.",
                  "Increases the damage done or health drained by your Drain Life, Drain Soul, and Wrack spells by 12% per each of your Corruption, Siphon Life, and Bane of Agony effects active on the target, up to a maximum increase of 36%.",
              } },
        },
    },

    ["Wrack"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71309, confidence = "confirmed",
        source = "LIVE in-game tooltip (Jason's screenshot, Thaxtin, 2026-12-05); effect wording also talentsforever + eternadex (pass A)",
        effects = {
            { text = "Gain Wrack: tears the target apart from within for 6 sec, inflicting %d Shadow damage every 1 sec. (200 Mana, 30 yd range, channeled)",
              values = { 45 } },
            { text = "While you channel Wrack, your Siphon Life, Corruption, and Bane of Agony effects on the target deal their periodic damage 100% faster.",
              values = { "" } },
        },
    },

    -- ============================ Demonology ============================

    ["Improved Health Funnel"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "maxrank-only",
        source = "rank 2: talentsforever + wowforevertalent.online; rank 1 (20/15/50) rests on talentsforever alone — NOT seeded (pass A)",
        effects = {
            { text = "Health Funnel transfers %d%% more health.",
              values = { [2] = 40 } },
            { text = "Health Funnel costs %d%% less of your health.",
              values = { [2] = 30 } },
            { text = "Health Funnel generates %d%% less threat.",
              values = { [2] = 100 } },
            { text = "Health Funnel can be used regardless of your demon's health.",
              values = { [2] = "" } },
        },
    },

    ["Demonic Pact"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "identical text on talentsforever, forevertalents.net, eternadex, wowforevertalent.online (pass A)",
        effects = {
            { text = "Your Demonic Sacrifice effect is no longer cancelled by summoning a different Demon pet. Resummoning the sacrificed pet will still cancel the effect.",
              values = { "" } },
        },
    },

    -- ============================ Destruction ===========================

    ["Destructive Reach"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "maxrank-only",
        source = "rank 2 (20%): talentsforever + wowforevertalent.online; rank 1 (10%) rests on talentsforever alone — NOT seeded (pass A)",
        effects = {
            { text = "Increases the range of your Destruction spells by %d%%.",
              values = { [2] = 20 } },
        },
    },

    ["Shadowburn"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever + wowforevertalent.online verbatim (pass A); damage range omitted per the gained-actives rule (gap 3.4)",
        effects = {
            { text = "Gain Shadowburn: instantly blasts the target for Shadow damage. (105 Mana, 30 yd range, instant, 15 sec cooldown, costs a Soul Shard)",
              values = { "" } },
            { text = "If a non-trivial target dies within 8 sec of being hit with your Shadowburn, you gain a Soul Shard.",
              values = { "" } },
        },
    },

    ["Intensity"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "maxrank-only",
        source = "rank 3 (70%): talentsforever + wowforevertalent.online; ranks 1-2 (23/47) rest on talentsforever alone — NOT seeded (pass A)",
        effects = {
            { text = "Your Destruction spells have a %d%% chance to not lose casting time when you take damage.",
              values = { [3] = 70 } },
        },
    },

    ["Bane of Havoc"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "identical text on talentsforever, eternadex, wowforevertalent.online (pass A)",
        effects = {
            { text = "Gain Bane of Havoc: afflicts the target for 5 min, causing %d%% of all damage you do to other targets to also be dealt to the cursed target. Limited to 1 target, and only one Bane per Warlock can be active on any one target. (5%% of base mana, 30 yd range, instant)",
              values = { 15 } },
        },
    },

    ["Fire and Brimstone"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever + eternadex agree on all three ranks (pass A)",
        effects = {
            { text = "Increases the critical strike chance of your Conflagrate spell by %d%%.",
              values = { 8, 17, 25 } },
        },
    },

    ["Incinerate"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever + wowforevertalent.online agree (pass A); damage range omitted per the gained-actives rule (gap 3.4)",
        effects = {
            { text = "Gain Incinerate: deals Fire damage to your target. (205 Mana, 30 yd range, 2.5 sec cast)",
              values = { "" } },
            { text = "Incinerate deals %d%% additional damage if the target is afflicted by Immolate.",
              values = { 25 } },
        },
    },

    ["Aftermath"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "maxrank-only",
        source = "rank 5: talentsforever + wowforevertalent.online verbatim; ranks 1-4 rest on talentsforever alone — NOT seeded (pass A)",
        effects = {
            { text = "Increases the initial damage of your Immolate spell by %d%%.",
              values = { [5] = 50 } },
            { text = "Your Conflagrate spell has a %d%% chance to Daze the target, reducing the target's movement speed by 50%% for 5 sec.",
              values = { [5] = 100 } },
        },
    },

    },
}
ITCH.EffectDB.LEGACY = {
    -- Legacy perks join the same way (nodeID -> spellID + effect rows).
    -- 69 ranks total across the three Legacy trees — the cheap half of
    -- the database. Seeded in the Legacy phase of the build plan.
}

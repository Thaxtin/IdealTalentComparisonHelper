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
-- values[rank] may be a number (substituted into %d, or into %s for
-- decimal values such as cast-time seconds), a non-empty string (the
-- pre-rendered line for that rank — for two-number or conditional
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
-- SEED HISTORY:
--   * First seed (0.1.0, 2026-12-05): the 12 talents verified by
--     ~/workspace/research_notes/wow-forever-warlock-talent-tooltip-verif-20261202-0047/report.md
--     and re-verified 2026-12-04 by
--     ~/workspace/research_notes/itch-hotspot-reresearch-20261204/pass-a-warlock-talents.md
--   * Full catalogue seed (0.2.0, 2026-12-05): the remaining 39 talents
--     from ~/workspace/research_notes/itch-warlock-full-catalogue-20261205/report.md
--     — every one confirmed by TWO genuinely independent pipelines
--     (talentsforever's client extraction, build 71139, and the
--     official WoW Forever export republished by forevertalents.net,
--     build 70790) — plus Demonic Brand's threat/brand rows only: its
--     pet-attack clause is DISPUTED between the two pipelines and is
--     deliberately NOT seeded. The same pass closed the four partial
--     talents: Improved Health Funnel rank 1, Intensity rank 2 and
--     Aftermath ranks 2-5 are now two-source on the web leg, and
--     Destructive Reach rank 1 / Intensity rank 1 / Aftermath rank 1
--     were read LIVE by Jason in game (2026-12-05, build 71309).
-- Those reports verify talent NAMES and wording, not nodeIDs or
-- spellIDs, so the seeded rows are keyed by NAME under .byName and
-- carry spellID = nil. When a live capture supplies real nodeIDs and
-- spellIDs, rows move to nodeID keys with the spellID filled in, and
-- the spell-match join takes over. Each row states its confidence:
--   "confirmed"    — two genuinely independent sources agree on every
--                    seeded rank (or the live game itself, for Wrack).
--   "partial"      — the seeded rows are confirmed, but a known part
--                    of the talent is disputed and held back (Demonic
--                    Brand's pet-attack clause).
--   "maxrank-only" — only the maximum rank is confirmed by a second
--                    independent source; lower ranks are deliberately
--                    ABSENT from values and render "not yet catalogued".
-- verifiedBuild is the client build the source data was checked
-- against: 71139 for the web-verified rows, 71309 where Jason read
-- the talent live in game (the live game outranks the web sources).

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

    ["Improved Life Tap"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the amount of Mana awarded by your Life Tap spell by %d%%.",
              values = { 10, 20 } },
        },
    },

    ["Suppression"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Improves your chance to hit by %d%%.",
              values = { 1, 2, 3, 4, 5 } },
            { text = "Reduces all threat you generate by %d%%.",
              values = { 4, 8, 12, 16, 20 } },
        },
    },

    ["Improved Corruption"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Reduces the casting time of your Corruption spell by %s sec.",
              values = { 0.4, 0.8, 1.2, 1.6, 2 } },
            { text = "Increases the damage your Corruption spell deals by %d%%.",
              values = { 2, 4, 6, 8, 10 } },
        },
    },

    ["Grim Reach"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the range of your Affliction spells by %d%%.",
              values = { 10, 20 } },
        },
    },

    ["Soul Harvest"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Killing a non-trivial target afflicted by your Drain Soul increases your Mana regeneration by %d%% for 10 sec.",
              values = { 50, 100 } },
            { text = "Allows %d%% of your normal Mana regeneration to continue while casting during that effect.",
              values = { 50, 100 } },
        },
    },

    ["Improved Drains"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases Health drained, damage done, or Mana drained by your Drain Life, Drain Soul, and Drain Mana spells by %d%%.",
              values = { 7, 13, 20 } },
        },
    },

    ["Improved Bane of Agony"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the damage done by your Bane of Agony by %d%%.",
              values = { 5, 10 } },
        },
    },

    ["Fel Concentration"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Your Drain Life, Drain Mana, Drain Soul, and Wrack spells have a %d%% chance to not lose casting time when you take damage.",
              values = { 23, 47, 70 } },
        },
    },

    ["Amplify Curse"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Gain Amplify Curse: increases the effect of your next Curse of Weakness or Bane of Agony by 50%, or your next Curse of Exhaustion by 20%. Lasts 30 sec. (Instant, 3 min cooldown)",
              values = { "" } },
        },
    },

    ["Pandemic"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the critical strike damage bonus of your Corruption, Bane of Agony, Bane of Doom, Drain Soul, Drain Life, Siphon Life, and Wrack spells by %d%%.",
              values = { 33, 67, 100 } },
        },
    },

    ["Malevolence"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the critical effect chance of your Shadow spells by %d%%.",
              values = { 1, 2, 3, 4, 5 } },
        },
    },

    ["Nightfall"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Your Corruption, Drain Soul, Drain Life, and Wrack spells have a %d%% chance to cause you to enter a Shadow Trance after damaging the opponent. The Shadow Trance reduces the casting time of your next Shadow Bolt spell by 100%%.",
              values = { 2, 4 } },
        },
    },

    ["Curse of Exhaustion"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Gain Curse of Exhaustion: reduces the target's movement speed by 30% for 12 sec. Only one Curse per Warlock can be active on any one target. (8% of base mana, 30 yd range, instant)",
              values = { "" } },
        },
    },

    ["Shadow Mastery"] = {
        tree = "Affliction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the damage dealt or life drained by your Shadow spells by %d%%.",
              values = { 2, 4, 6, 8, 10 } },
        },
    },

    -- ============================ Demonology ============================

    ["Improved Health Funnel"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "rank 2: talentsforever + wowforevertalent.online (pass A); rank 1 (20/15/50 + use-regardless clause): talentsforever + official export — two-source on the web leg (full catalogue pass, 2026-12-05); the live leg for rank 1 is unreadable on Thaxtin, who already holds rank 2",
        effects = {
            { text = "Health Funnel transfers %d%% more health.",
              values = { 20, 40 } },
            { text = "Health Funnel costs %d%% less of your health.",
              values = { 15, 30 } },
            { text = "Health Funnel generates %d%% less threat.",
              values = { 50, 100 } },
            { text = "Health Funnel can be used regardless of your demon's health.",
              values = { "", "" } },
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

    ["Improved Imp"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the damage of your Imp's Firebolt spell by %d%%.",
              values = { 10, 20, 30 } },
            { text = "Increases the effect of your Imp's Fire Shield spell by %d%%.",
              values = { 10, 20, 30 } },
        },
    },

    ["Demonic Embrace"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases your total Stamina by %d%%.",
              values = { 3, 6, 9, 12, 15 } },
        },
    },

    ["Unholy Power"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases all damage done by your Imp, Voidwalker, Succubus, Incubus, and Felhunter pets by %d%%.",
              values = { 2, 4, 6, 8, 10 } },
        },
    },

    ["Demonic Aegis"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the effectiveness of your Demon Skin and Demon Armor spells by %d%%.",
              values = { 15, 30 } },
        },
    },

    ["Improved Voidwalker"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the effectiveness of your Voidwalker's Torment, Consume Shadows, Sacrifice, and Suffering spells by %d%%.",
              values = { 10, 20, 30 } },
        },
    },

    ["Fel Vitality"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the maximum health and Mana of your Imp, Voidwalker, Succubus, Incubus, and Felhunter by %d%%.",
              values = { 5, 10, 15 } },
            { text = "Increases your maximum Mana by %d%%.",
              values = { 5, 10, 15 } },
        },
    },

    ["Demonic Energies"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "You heal your pet for %d%% of all spell damage you deal.",
              values = { 8, 15 } },
            { text = "When you gain Mana from Life Tap, your summoned demon gains %d%% of the Mana you gain.",
              values = { 50, 100 } },
        },
    },

    ["Improved Sayaad"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the effect of your Succubus' and Incubus' Lash of Pain and Soothing Kiss spells by %d%%.",
              values = { 10, 20, 30 } },
            { text = "Increases the duration of your Succubus' and Incubus' Seduction and Lesser Invisibility spells by %d%%.",
              values = { 10, 20, 30 } },
        },
    },

    ["Demonic Sacrifice"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), all four sub-effects verbatim in both (full catalogue pass, 2026-12-05)",
        -- One line per demon sacrificed: the scopes differ, never merged.
        effects = {
            { text = "Gain Demonic Sacrifice: sacrifice your summoned Demon for an effect that lasts 2 hrs; the effect is canceled if any Demon is summoned. (Instant)",
              values = { "" } },
            { text = "Imp sacrificed: increases your Shadow damage by 15%.",
              values = { "" } },
            { text = "Voidwalker sacrificed: restores 2% of your total Mana every 4 sec.",
              values = { "" } },
            { text = "Succubus or Incubus sacrificed: increases your Fire damage by 15%.",
              values = { "" } },
            { text = "Felhunter sacrificed: restores 3% of your total Health every 4 sec.",
              values = { "" } },
        },
    },

    ["Master Summoner"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Reduces the casting time of your Imp, Voidwalker, Succubus, Incubus, and Felhunter Summoning spells by %d sec.",
              values = { 2, 4 } },
            { text = "Reduces the Mana cost of those Summoning spells by %d%%.",
              values = { 20, 40 } },
        },
    },

    ["Decimation"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Reduces the cooldown of your Soul Fire spell by %d%%.",
              values = { 45, 90 } },
            -- Two numbers per rank (damage % and cast-time %):
            -- values carry the pre-rendered line for each rank.
            { text = "When you cast Shadow Bolt or Searing Pain on an enemy below 35% health, they deal %d%% increased damage, and for the next 10 sec your Soul Fire spell has its cast time reduced by %d%% and costs no Soul Shards.",
              values = {
                  "When you cast Shadow Bolt or Searing Pain on an enemy below 35% health, they deal 3% increased damage, and for the next 10 sec your Soul Fire spell has its cast time reduced by 20% and costs no Soul Shards.",
                  "When you cast Shadow Bolt or Searing Pain on an enemy below 35% health, they deal 6% increased damage, and for the next 10 sec your Soul Fire spell has its cast time reduced by 40% and costs no Soul Shards.",
              } },
        },
    },

    ["Fel Domination"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Gain Fel Domination: your next Imp, Voidwalker, Succubus, Incubus, or Felhunter Summon spell has its casting time reduced by 5.5 sec and its Mana cost reduced by 50%. (Instant, 5 min cooldown)",
              values = { "" } },
        },
    },

    ["Demonic Brand"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "partial",
        source = "threat/brand rows: talentsforever (71139) + official export (70790) agree. The pet-attack clause is DISPUTED (present in the 71139 client extraction, absent from the 70790 official export) and is deliberately NOT seeded — it renders as part of no line until the live game settles it (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Your Searing Pain generates %d%% less threat and brands the target for 10 sec.",
              values = { 17, 33, 50 } },
            { text = "If Shadow damage is dealt by the brand, it has high threat.",
              values = { "", "", "" } },
        },
    },

    ["Improved Felhunter"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the Attack Power reduction of your Felhunter's Tainted Blood, the healing of its Devour Magic, and the detection level of its Paranoia by %d%%.",
              values = { 10, 20, 30 } },
            { text = "Reduces the cooldown of your Felhunter's Spell Lock by %d sec.",
              values = { 2, 4, 6 } },
        },
    },

    ["Soul Link"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Gain Soul Link: 30% of all damage taken by you is taken by your Demon instead, as long as the Demon is active. (20% of base mana, 100 yd range, instant)",
              values = { "" } },
            { text = "While Soul Link is active, both the Demon and you inflict 3% more damage.",
              values = { "" } },
        },
    },

    ["Demonic Knowledge"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases your spell damage and your Demon pet's spell damage by up to %d%% of your level while you have a summoned Demon pet active.",
              values = { 33, 67, 100 } },
        },
    },

    ["Master Demonologist"] = {
        tree = "Demonology", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), all four per-demon progressions in both (full catalogue pass, 2026-12-05)",
        -- One line per demon: the scopes differ, never merged.
        effects = {
            { text = "With an Imp active, you and your demon deal %d%% more Fire damage.",
              values = { 2, 4, 6, 8, 10 } },
            { text = "With a Voidwalker active, you and your demon take %d%% less Physical damage.",
              values = { 2, 4, 6, 8, 10 } },
            { text = "With a Succubus or Incubus active, you and your demon deal %d%% more Shadow damage.",
              values = { 2, 4, 6, 8, 10 } },
            { text = "With a Felhunter active, you and your demon take %d%% less Magic damage.",
              values = { 2, 4, 6, 8, 10 } },
        },
    },

    -- ============================ Destruction ===========================

    ["Destructive Reach"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71309, confidence = "confirmed",
        source = "rank 1 (10%): LIVE in-game tooltip read by Jason, 2026-12-05 (build 71309), and talentsforever + official export agree; rank 2 (20%): talentsforever + wowforevertalent.online (pass A) + official export",
        effects = {
            { text = "Increases the range of your Destruction spells by %d%%.",
              values = { 10, 20 } },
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
        verifiedBuild = 71309, confidence = "confirmed",
        source = "rank 1 (23%): LIVE in-game tooltip read by Jason, 2026-12-05 (build 71309); rank 2 (47%): talentsforever + official export, two-source web leg (full catalogue pass); rank 3 (70%): talentsforever + wowforevertalent.online (pass A)",
        effects = {
            { text = "Your Destruction spells have a %d%% chance to not lose casting time when you take damage.",
              values = { 23, 47, 70 } },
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
        verifiedBuild = 71309, confidence = "confirmed",
        source = "rank 1: LIVE in-game tooltip read by Jason, 2026-12-05 (build 71309); rank 5: talentsforever + wowforevertalent.online verbatim (pass A); ranks 2-4: talentsforever + official export, two-source web leg (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the initial damage of your Immolate spell by %d%%.",
              values = { 10, 20, 30, 40, 50 } },
            { text = "Your Conflagrate spell has a %d%% chance to Daze the target, reducing the target's movement speed by 50%% for 5 sec.",
              values = { 20, 40, 60, 80, 100 } },
        },
    },

    ["Improved Shadow Bolt"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Your Shadow Bolt critical strikes increase Shadow damage taken by the target from your attacks by %d%% for 12 sec.",
              values = { 4, 8, 12, 16, 20 } },
        },
    },

    ["Bane"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Reduces the casting time of your Shadow Bolt, Immolate, and Incinerate spells by %s sec.",
              values = { 0.1, 0.2, 0.3, 0.4, 0.5 } },
            { text = "Reduces the casting time of your Soul Fire spell by %s sec.",
              values = { 0.4, 0.8, 1.2, 1.6, 2 } },
        },
    },

    ["Molten Skin"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Reduces all damage taken by %d%%.",
              values = { 2, 4, 6, 8, 10 } },
        },
    },

    ["Cataclysm"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Reduces the Mana cost of your Destruction spells by %d%%.",
              values = { 3, 6, 10 } },
        },
    },

    ["Ruin"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the critical strike damage bonus of your Destruction spells by %d%%.",
              values = { 20, 40, 60, 80, 100 } },
        },
    },

    ["Agonizing Flames"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Increases the critical strike chance of your Searing Pain spell by %d%%.",
              values = { 3, 7, 10 } },
            { text = "Increases the damage done by all your Destruction spells by %d%%.",
              values = { 3, 7, 10 } },
        },
    },

    ["Conflagrate"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790) agree on everything the summary line uses; the damage range drifts between snapshots (88-110 vs 84-106) and is omitted per the gained-actives rule (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Gain Conflagrate: ignites a target already afflicted by your Immolate, dealing Fire damage and consuming your Immolate effect. (100 Mana, 30 yd range, instant, 10 sec cooldown)",
              values = { "" } },
        },
    },

    ["Pyroclasm"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), two independent pipelines (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Your Soul Fire spell has a %d%% chance to Stun the target for 3 sec.",
              values = { 13, 26 } },
            { text = "Your Rain of Fire and Hellfire spells have a %d%% chance over their duration to Stun targets they damage for 3 sec.",
              values = { 13, 26 } },
        },
    },

    ["Shadow and Flame"] = {
        tree = "Destruction", spellID = nil,
        verifiedBuild = 71139, confidence = "confirmed",
        source = "talentsforever (71139) + official export via forevertalents.net (70790), all four progressions at all five ranks in both (full catalogue pass, 2026-12-05)",
        effects = {
            { text = "Hitting an enemy with Conflagrate increases all Shadow damage you deal by %d%% for 20 sec.",
              values = { 4, 8, 12, 16, 20 } },
            { text = "Hitting an enemy with Shadowburn increases all Fire damage you deal by %d%% for 20 sec.",
              values = { 4, 8, 12, 16, 20 } },
            { text = "Your Conflagrate has a %d%% chance not to consume Immolate.",
              values = { 20, 40, 60, 80, 100 } },
            { text = "Your Shadowburn has a %d%% chance to instantly refund a Soul Shard.",
              values = { 20, 40, 60, 80, 100 } },
        },
    },

    },
}
ITCH.EffectDB.LEGACY = {
    -- Legacy perks join the same way (nodeID -> spellID + effect rows).
    -- 69 ranks total across the three Legacy trees — the cheap half of
    -- the database. Seeded in the Legacy phase of the build plan.
}

-- Ideal Talent Comparison Helper — EffectDB_Warlock.lua
-- Warlock effect data. Seeded ONLY from verified research on file:
--   * the full-catalogue pass (2026-12-05): talentsforever (client
--     build 71139) + the official WoW Forever export via
--     forevertalents.net (build 70790) — two genuinely independent
--     pipelines agreeing per rank ("confirmed");
--   * the 2026-12-02 tooltip verification report (same two pipelines);
--   * Jason's live in-game tooltip reads, 2026-12-05, client build
--     71309 ("live-verified"): Wrack, Destructive Reach rank 1,
--     Intensity rank 1, Aftermath rank 1, Demonic Brand rank 1 pet row.
-- Ranks a source could not settle are ABSENT (they render "not yet
-- catalogued"), never guessed. Gained actives are summarised by name +
-- cost/cooldown with flat effect values; damage RANGES are omitted by
-- the settled summary rule. NOT seeded from Talents Forever's bundled
-- addon data (a contaminated beta snapshot — research, 2026-12-01).

local _, ITCH = ...

local AB = "talentsforever 71139 + official export (forevertalents.net) 70790"

ITCH.EffectDB.RegisterTalents("WARLOCK", {

-- =======================================================================
-- Affliction
-- =======================================================================

["Improved Life Tap"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the amount of Mana awarded by your Life Tap spell by %d%%.", values = { [1] = { 10 }, [2] = { 20 } } },
} },
["Suppression"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Improves your chance to hit by %d%%.", values = { [1] = { 1 }, [2] = { 2 }, [3] = { 3 }, [4] = { 4 }, [5] = { 5 } } },
    { text = "Reduces all threat you generate by %d%%.", values = { [1] = { 4 }, [2] = { 8 }, [3] = { 12 }, [4] = { 16 }, [5] = { 20 } } },
} },
["Improved Corruption"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Reduces the casting time of your Corruption spell by %s sec.", values = { [1] = { 0.4 }, [2] = { 0.8 }, [3] = { 1.2 }, [4] = { 1.6 }, [5] = { 2 } } },
    { text = "Increases the damage your Corruption spell deals by %d%%.", values = { [1] = { 2 }, [2] = { 4 }, [3] = { 6 }, [4] = { 8 }, [5] = { 10 } } },
} },
["Grim Reach"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the range of your Affliction spells by %d%%.", values = { [1] = { 10 }, [2] = { 20 } } },
} },
["Soul Harvest"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Killing a non-trivial target afflicted by your Drain Soul increases your Mana regeneration by %d%% for 10 sec.", values = { [1] = { 50 }, [2] = { 100 } } },
    { text = "Allows %d%% of your normal Mana regeneration to continue while casting during that effect.", values = { [1] = { 50 }, [2] = { 100 } } },
} },
["Improved Drains"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases Health drained, damage done, or Mana drained by your Drain Life, Drain Soul, and Drain Mana spells by %d%%.", values = { [1] = { 7 }, [2] = { 13 }, [3] = { 20 } } },
} },
["Improved Bane of Agony"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the damage done by your Bane of Agony by %d%%.", values = { [1] = { 5 }, [2] = { 10 } } },
} },
["Fel Concentration"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Your Drain Life, Drain Mana, Drain Soul, and Wrack spells have a %d%% chance to not lose casting time when you take damage.", values = { [1] = { 23 }, [2] = { 47 }, [3] = { 70 } } },
} },
["Amplify Curse"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Amplify Curse: increases the effect of your next Curse of Weakness or Bane of Agony by 50%, or your next Curse of Exhaustion by 20%. Lasts 30 sec. (Instant, 3 min cooldown)" },
} },
["Pandemic"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the critical strike damage bonus of your Corruption, Bane of Agony, Bane of Doom, Drain Soul, Drain Life, Siphon Life, and Wrack spells by %d%%.", values = { [1] = { 33 }, [2] = { 67 }, [3] = { 100 } } },
} },
["Malevolence"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the critical effect chance of your Shadow spells by %d%%.", values = { [1] = { 1 }, [2] = { 2 }, [3] = { 3 }, [4] = { 4 }, [5] = { 5 } } },
} },
["Nightfall"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Your Corruption, Drain Soul, Drain Life, and Wrack spells have a %d%% chance to cause you to enter a Shadow Trance after damaging the opponent. The Shadow Trance reduces the casting time of your next Shadow Bolt spell by 100%%.", values = { [1] = { 2 }, [2] = { 4 } } },
} },
["Curse of Exhaustion"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Curse of Exhaustion: reduces the target's movement speed by 30% for 12 sec. Only one Curse per Warlock can be active on any one target. (8% of base mana, 30 yd range, instant)" },
} },
["Siphon Life"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Siphon Life: transfers health from the target to you every 3 sec for 30 sec. (150 Mana, 30 yd range, instant)" },
} },
["Soul Siphon"] = { maxRank = 3, source = AB .. " + Blizzard Forever hotfix list 2026-12-01 (current wording)", confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the damage done or health drained by your Drain Life, Drain Soul, and Wrack spells by %d%% per each of your Corruption, Siphon Life, and Bane of Agony effects active on the target, up to a maximum increase of %d%%.", values = { [1] = { 4, 12 }, [2] = { 8, 24 }, [3] = { 12, 36 } } },
} },
["Shadow Mastery"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the damage dealt or life drained by your Shadow spells by %d%%.", values = { [1] = { 2 }, [2] = { 4 }, [3] = { 6 }, [4] = { 8 }, [5] = { 10 } } },
} },
["Wrack"] = { maxRank = 1, source = "live in-game tooltip read by Jason, 2026-12-05", confidence = "live-verified", build = 71309, effects = {
    { text = "Gain Wrack: tears the target apart from within for 6 sec, inflicting 45 Shadow damage every 1 sec. While channeling, your Siphon Life, Corruption, and Bane of Agony effects on the target deal their periodic damage 100% faster. (200 Mana, 30 yd range, channeled)" },
} },

-- =======================================================================
-- Demonology
-- =======================================================================

["Improved Health Funnel"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139,
    rankConfidence = { [1] = "two-source-web (live leg unreadable: already rank 2 on the test character)" }, effects = {
    { text = "Increases the amount of health transferred by your Health Funnel spell by %d%%.", values = { [1] = { 20 }, [2] = { 40 } } },
    { text = "Reduces the health cost of your Health Funnel spell by %d%%.", values = { [1] = { 15 }, [2] = { 30 } } },
    { text = "Reduces all threat your Health Funnel generates by %d%%.", values = { [1] = { 50 }, [2] = { 100 } } },
    { text = "Allows Health Funnel to be used regardless of your demon's health." },
} },
["Improved Imp"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the damage of your Imp's Firebolt spell by %d%%.", values = { [1] = { 10 }, [2] = { 20 }, [3] = { 30 } } },
    { text = "Increases the effect of your Imp's Fire Shield spell by %d%%.", values = { [1] = { 10 }, [2] = { 20 }, [3] = { 30 } } },
} },
["Demonic Embrace"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases your total Stamina by %d%%.", values = { [1] = { 3 }, [2] = { 6 }, [3] = { 9 }, [4] = { 12 }, [5] = { 15 } } },
} },
["Unholy Power"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases all damage done by your Imp, Voidwalker, Succubus, Incubus, and Felhunter pets by %d%%.", values = { [1] = { 2 }, [2] = { 4 }, [3] = { 6 }, [4] = { 8 }, [5] = { 10 } } },
} },
["Demonic Aegis"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the effectiveness of your Demon Skin and Demon Armor spells by %d%%.", values = { [1] = { 15 }, [2] = { 30 } } },
} },
["Improved Voidwalker"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the effectiveness of your Voidwalker's Torment, Consume Shadows, Sacrifice, and Suffering spells by %d%%.", values = { [1] = { 10 }, [2] = { 20 }, [3] = { 30 } } },
} },
["Fel Vitality"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the maximum health and Mana of your Imp, Voidwalker, Succubus, Incubus, and Felhunter by %d%%.", values = { [1] = { 5 }, [2] = { 10 }, [3] = { 15 } } },
    { text = "Increases your maximum Mana by %d%%.", values = { [1] = { 5 }, [2] = { 10 }, [3] = { 15 } } },
} },
["Demonic Energies"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "You heal your pet for %d%% of all spell damage you deal.", values = { [1] = { 8 }, [2] = { 15 } } },
    { text = "When you gain Mana from Life Tap, your summoned demon gains %d%% of the Mana you gain.", values = { [1] = { 50 }, [2] = { 100 } } },
} },
["Improved Sayaad"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the effect of your Succubus' and Incubus' Lash of Pain and Soothing Kiss spells by %d%%.", values = { [1] = { 10 }, [2] = { 20 }, [3] = { 30 } } },
    { text = "Increases the duration of your Succubus' and Incubus' Seduction and Lesser Invisibility spells by %d%%.", values = { [1] = { 10 }, [2] = { 20 }, [3] = { 30 } } },
} },
["Demonic Sacrifice"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Demonic Sacrifice: sacrifice your summoned Demon for an effect that lasts 2 hrs; the effect is canceled if any Demon is summoned. (Instant)" },
    { text = "Imp sacrificed: increases your Shadow damage by 15%." },
    { text = "Voidwalker sacrificed: restores 2% of your total Mana every 4 sec." },
    { text = "Succubus or Incubus sacrificed: increases your Fire damage by 15%." },
    { text = "Felhunter sacrificed: restores 3% of your total Health every 4 sec." },
} },
["Master Summoner"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Reduces the casting time of your Imp, Voidwalker, Succubus, Incubus, and Felhunter Summoning spells by %d sec.", values = { [1] = { 2 }, [2] = { 4 } } },
    { text = "Reduces the Mana cost of those Summoning spells by %d%%.", values = { [1] = { 20 }, [2] = { 40 } } },
} },
["Decimation"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Reduces the cooldown of your Soul Fire spell by %d%%.", values = { [1] = { 45 }, [2] = { 90 } } },
    { text = "When you cast Shadow Bolt or Searing Pain on an enemy below 35%% health, they deal %d%% increased damage, and for the next 10 sec your Soul Fire spell has its cast time reduced by %d%% and costs no Soul Shards.", values = { [1] = { 3, 20 }, [2] = { 6, 40 } } },
} },
["Fel Domination"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Fel Domination: your next Imp, Voidwalker, Succubus, Incubus, or Felhunter Summon spell has its casting time reduced by 5.5 sec and its Mana cost reduced by 50%. (Instant, 5 min cooldown)" },
} },
["Demonic Brand"] = { maxRank = 3, source = AB .. "; pet row rank 1 live-verified (Jason, 2026-12-05, build 71309)", confidence = "partial", build = 71139,
    partialRanks = { [2] = true, [3] = true },
    rankConfidence = { [1] = "live-verified (71309)", [2] = "two-source-web (pet row unverified)", [3] = "two-source-web (pet row unverified)" }, effects = {
    { text = "Your Searing Pain generates %d%% less threat and brands the target for 10 sec.", values = { [1] = { 17 }, [2] = { 33 }, [3] = { 50 } } },
    { text = "If Shadow damage is dealt by the brand, it has high threat." },
    { perRankText = { [1] = "Your pet's next 2 attacks against the target deal 34 to 37 Fire or Shadow damage based on the pet." } },
} },
["Improved Felhunter"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the Attack Power reduction of your Felhunter's Tainted Blood, the healing of its Devour Magic, and the detection level of its Paranoia by %d%%.", values = { [1] = { 10 }, [2] = { 20 }, [3] = { 30 } } },
    { text = "Reduces the cooldown of your Felhunter's Spell Lock by %d sec.", values = { [1] = { 2 }, [2] = { 4 }, [3] = { 6 } } },
} },
["Soul Link"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Soul Link: 30% of all damage taken by you is taken by your Demon instead, as long as the Demon is active. (20% of base mana, 100 yd range, instant)" },
    { text = "While Soul Link is active, both the Demon and you inflict 3% more damage." },
} },
["Demonic Knowledge"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases your spell damage and your Demon pet's spell damage by up to %d%% of your level while you have a summoned Demon pet active.", values = { [1] = { 33 }, [2] = { 67 }, [3] = { 100 } } },
} },
["Master Demonologist"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "With an Imp active, you and your demon deal %d%% more Fire damage.", values = { [1] = { 2 }, [2] = { 4 }, [3] = { 6 }, [4] = { 8 }, [5] = { 10 } } },
    { text = "With a Voidwalker active, you and your demon take %d%% less Physical damage.", values = { [1] = { 2 }, [2] = { 4 }, [3] = { 6 }, [4] = { 8 }, [5] = { 10 } } },
    { text = "With a Succubus or Incubus active, you and your demon deal %d%% more Shadow damage.", values = { [1] = { 2 }, [2] = { 4 }, [3] = { 6 }, [4] = { 8 }, [5] = { 10 } } },
    { text = "With a Felhunter active, you and your demon take %d%% less Magic damage.", values = { [1] = { 2 }, [2] = { 4 }, [3] = { 6 }, [4] = { 8 }, [5] = { 10 } } },
} },
["Demonic Pact"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Your Demonic Sacrifice effect is no longer cancelled by summoning a different Demon pet. Resummoning the sacrificed pet will still cancel the effect." },
} },

-- =======================================================================
-- Destruction
-- =======================================================================

["Improved Shadow Bolt"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Your Shadow Bolt critical strikes increase Shadow damage taken by the target from your attacks by %d%% for 12 sec.", values = { [1] = { 4 }, [2] = { 8 }, [3] = { 12 }, [4] = { 16 }, [5] = { 20 } } },
} },
["Bane"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Reduces the casting time of your Shadow Bolt, Immolate, and Incinerate spells by %s sec.", values = { [1] = { 0.1 }, [2] = { 0.2 }, [3] = { 0.3 }, [4] = { 0.4 }, [5] = { 0.5 } } },
    { text = "Reduces the casting time of your Soul Fire spell by %s sec.", values = { [1] = { 0.4 }, [2] = { 0.8 }, [3] = { 1.2 }, [4] = { 1.6 }, [5] = { 2 } } },
} },
["Destructive Reach"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139,
    rankConfidence = { [1] = "live-verified (71309)" }, effects = {
    { text = "Increases the range of your Destruction spells by %d%%.", values = { [1] = { 10 }, [2] = { 20 } } },
} },
["Aftermath"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139,
    rankConfidence = { [1] = "live-verified (71309)", [2] = "two-source-web", [3] = "two-source-web", [4] = "two-source-web" }, effects = {
    { text = "Increases the initial damage of your Immolate spell by %d%%.", values = { [1] = { 10 }, [2] = { 20 }, [3] = { 30 }, [4] = { 40 }, [5] = { 50 } } },
    { text = "Your Conflagrate spell has a %d%% chance to Daze the target, reducing their movement speed by 50%% for 5 sec.", values = { [1] = { 20 }, [2] = { 40 }, [3] = { 60 }, [4] = { 80 }, [5] = { 100 } } },
} },
["Molten Skin"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Reduces all damage taken by %d%%.", values = { [1] = { 2 }, [2] = { 4 }, [3] = { 6 }, [4] = { 8 }, [5] = { 10 } } },
} },
["Cataclysm"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Reduces the Mana cost of your Destruction spells by %d%%.", values = { [1] = { 3 }, [2] = { 6 }, [3] = { 10 } } },
} },
["Shadowburn"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Shadowburn: instantly blasts the target with Shadow damage. If a non-trivial target dies within 8 sec of being hit with Shadowburn, you gain a Soul Shard. (105 Mana, 30 yd range, instant, 15 sec cooldown, costs a Soul Shard)" },
} },
["Intensity"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139,
    rankConfidence = { [1] = "live-verified (71309)", [2] = "two-source-web" }, effects = {
    { text = "Gives your Destruction spells a %d%% chance to not lose casting time when you take damage.", values = { [1] = { 23 }, [2] = { 47 }, [3] = { 70 } } },
} },
["Ruin"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the critical strike damage bonus of your Destruction spells by %d%%.", values = { [1] = { 20 }, [2] = { 40 }, [3] = { 60 }, [4] = { 80 }, [5] = { 100 } } },
} },
["Agonizing Flames"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the critical strike chance of your Searing Pain spell by %d%%.", values = { [1] = { 3 }, [2] = { 7 }, [3] = { 10 } } },
    { text = "Increases the damage done by all your Destruction spells by %d%%.", values = { [1] = { 3 }, [2] = { 7 }, [3] = { 10 } } },
} },
["Conflagrate"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Conflagrate: ignites a target already afflicted by your Immolate, dealing Fire damage and consuming your Immolate effect. (100 Mana, 30 yd range, instant, 10 sec cooldown)" },
} },
["Bane of Havoc"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Bane of Havoc: afflicts the target for 5 min, causing 15% of all damage you deal to other targets to also be dealt to the cursed target. Limited to 1 target, and only one Bane per Warlock can be active on any one target. (5% of base mana, 30 yd range, instant)" },
} },
["Fire and Brimstone"] = { maxRank = 3, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Increases the critical strike chance of your Conflagrate spell by %d%%.", values = { [1] = { 8 }, [2] = { 17 }, [3] = { 25 } } },
} },
["Pyroclasm"] = { maxRank = 2, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Your Soul Fire spell has a %d%% chance to Stun the target for 3 sec.", values = { [1] = { 13 }, [2] = { 26 } } },
    { text = "Your Rain of Fire and Hellfire spells have a %d%% chance over their duration to Stun targets they damage for 3 sec.", values = { [1] = { 13 }, [2] = { 26 } } },
} },
["Shadow and Flame"] = { maxRank = 5, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Hitting an enemy with Conflagrate increases all Shadow damage you deal by %d%% for 20 sec.", values = { [1] = { 4 }, [2] = { 8 }, [3] = { 12 }, [4] = { 16 }, [5] = { 20 } } },
    { text = "Hitting an enemy with Shadowburn increases all Fire damage you deal by %d%% for 20 sec.", values = { [1] = { 4 }, [2] = { 8 }, [3] = { 12 }, [4] = { 16 }, [5] = { 20 } } },
    { text = "Your Conflagrate has a %d%% chance not to consume Immolate.", values = { [1] = { 20 }, [2] = { 40 }, [3] = { 60 }, [4] = { 80 }, [5] = { 100 } } },
    { text = "Your Shadowburn has a %d%% chance to instantly refund a Soul Shard.", values = { [1] = { 20 }, [2] = { 40 }, [3] = { 60 }, [4] = { 80 }, [5] = { 100 } } },
} },
["Incinerate"] = { maxRank = 1, source = AB, confidence = "confirmed", build = 71139, effects = {
    { text = "Gain Incinerate: deals Fire damage to your target, and an additional 25% damage if the target is afflicted by Immolate. (205 Mana, 30 yd range, 2.5 sec cast)" },
} },
})

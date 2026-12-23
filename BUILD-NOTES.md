# ITCH 1.0.0 — BUILD NOTES (complete rewrite, 2026-12-06)

Written from scratch in `~/workspace/addons/itch-v2/`. No line of the
0.1.x/0.2.0 code was carried over. The design of record is the old
BUILD-PLAN.md's design sections plus the settled scope in the 1.0.0
brief; the data is the verified research on file, nothing else.

## Architecture

Adapter.lua is the only file that reads the client (MYTalent's
discipline: every call pcall-wrapped, sanity gate rejects a tree walk
with fewer than 20 nodes). Model.lua is pure build logic (validation,
edits, subset/divergence, derived order). Summary.lua renders effect
lines and diffs them keyed by (node, entry, effect index) — a pure rank
change lands in "changed" with both numbers; a choice swap is loss +
gain. Guide.lua holds lock/Auto/level-view state over Store.lua (the
only SavedVariables owner). ImportExport.lua is pure string work.
UI.lua draws only wired controls. Core.lua owns Print (Test-frame
routing), the slash command, the first-login What's New line, and the
broker feed. No write API is called anywhere — there is no Apply in
this build and none is drawn.

Files: Core, Store, Adapter, Model, EffectDB (+ Warlock/Legacy data),
Summary, Guide, ImportExport, UI, Minimap — 3,409 lines of Lua.

## What each design piece became

- **Window/tabs:** one DIALOG + toplevel window, versioned title
  "Ideal Talent Comparison Helper 1.0.0", tabs Talents | Legacy |
  What's New | About.
- **Talents tab:** two panels, each with header (label, source, points
  placed, per-tree split, derived-order disclosure), the tree rendered
  from the live walk (groups side by side, posX/posY grid, icons via
  C_Spell.GetSpellTexture, edge lines, rank text, tooltips carrying the
  node's own summary lines), and a summary region in its own frame
  below a fixed-height tree region — separate rects, asserted
  non-overlapping by the suite on both tabs and both panels. Expand
  grows the summary over the (hidden) tree region; Collapse restores.
- **Sandbox:** FREE planning (Talented's model) — no point budget on
  either tab. Enforced: per-entry max rank, point gates (points from
  other nodes in the same tree), prerequisite edges, choice entries
  (Shift-click cycles the choice; the tile shows the current choice).
  Refusals give a plain reason in the panel status line and change
  nothing. Clear and Undo (50-deep snapshot stack) on editable panels.
- **Compare:** always-visible block under the panels — gained / lost /
  changed (old -> new) per effect, recomputed on every edit.
- **Panels:** either panel can hold live/sandbox/imported/saved;
  Copy both ways; "Live" reloads the live read into a panel; Import
  (one button, auto-detect, reject-and-explain), Export (button, then
  format), Save (auto-name = source + main tree + split, editable),
  Load (list with Load / Guide / Delete).
- **Guide:** per-panel "Guide" button locks that panel's build (or a
  save, via Load → Guide) as the target. Guide bar shows divergence
  first and plainly when live ⊄ guide; otherwise progress (matched /
  total) and the next point, named and highlighted on the live tree.
  Auto is a separate state button: Auto On auto-locks (the non-live
  panel's build when nothing is locked); Auto Off never unlocks.
  Nothing spends points; nothing pops on level-up.
- **Level view (talents):** slider + step buttons, defaults to the
  player's level; guide points beyond the level's allowance grey out
  on the guide panel's tree, and the guide bar states how many guide
  points are reached by then. The sandbox ignores it, as designed.
- **Search:** header search box highlights matching talents on both
  panels' trees and marks matching summary lines.
- **Legacy tab:** same two-panel shape over the three Legacy trees
  (1187/1188/1189, currency 4225, config per tree via
  GetConfigIDByTreeID — Legacy Swap's route). Live line states points
  spent / unspent / per-character cap, all read live (cap from the
  currency row's maxQuantity, never hard-coded). Sandbox plans freely;
  Lock/Auto mirror talents; no level slider — the guide bar instead
  shows the next planned perk and, when it sits in Professions, the
  character's live profession skill lines as progress context.
  Import/export on Legacy = ITCH string only (see interpretations).
- **Entry points:** minimap button (talents atlas icon, single
  LeftButtonUp click, IRS drag guard, rim drag with saved angle,
  hideable via the window's tick box, /itch the way back; /itch legacy
  opens the Legacy tab — usage text advertises only these); LDB
  launcher feed (see interpretations).
- **What's New:** first-login line once per revision, account-wide,
  fresh installs silent (suite-proven); tab newest-first.
- **About:** from the master copy — heading read from the build,
  Author/license/help lines verbatim, ITCH's own description
  paragraph, family section listing IRS and IDLE with the master's
  canonical lines (IGROW/IMAGE omitted: the master has no canonical
  lines for them yet), pointer line verbatim.
- **Data:** EffectDB_Warlock carries 52 talent rows — every talent
  the two research reports name (12 from the 2026-12-02 verification
  report + 40 from the 2026-12-05 full catalogue), each with
  source/confidence/build stamps and per-rank overrides where the
  evidence differs by rank (Improved Health Funnel r1, Intensity r2,
  Aftermath r2–5 = two-source-web; Destructive Reach r1, Intensity r1,
  Aftermath r1, Wrack, Demonic Brand r1 pet row = live-verified
  71309). Demonic Brand ranks 2–3 render the verified lines plus a
  "one further effect is not yet catalogued at this rank" line; the
  disputed pet row at those ranks stays out. Other classes: machinery
  is class-agnostic; their effect lines render "not yet catalogued".
  EffectDB_Legacy carries exactly one verified perk (Well Rested,
  two-source-web); every other perk renders "not yet catalogued".

## Regression suite

`tests/` (harness = WoW API stubs incl. frame geometry; fixtures = a
52-node Warlock client walk mirroring the IPROBE capture with a
11/15/0, 0-unspent committed build, a 21-perk Legacy walk, and a
synthetic catalog for choice/sufficient-edge cases).
**122 checks passed, 0 failed.** Coverage includes: the zero-unspent
sandbox at Model AND UI level (open, remove, add, exceed the live
total, compare updates — the 0.2.0 killer case), gate/prereq/max-rank
refusals with reasons, removal-stranding refusal, choice switching,
diff gain/loss/rank-up/rank-down/choice-swap, guide subset +
violation message + progress + next point, Auto lock/no-unlock,
level greying, round-trips for Wowhead / Icy Veins / Mobalytics /
ITCH string / game string, corrupt-string rejections (checksum,
over-max digit, unplaceable sequence char, junk), save/load/delete,
Legacy read + summary honesty + ITCH-string round-trip + talent-link
refusal on the Legacy tab, layout non-overlap on both tabs/panels,
What's New once-per-revision + fresh-install silence, Test-frame
routing, minimap create/hide/click. Every Lua file parses (luac).

## Interpretations made (named plainly)

1. **Required-edge semantics:** a "required" (type 3) parent must
   be at MAX rank before the child can take points. This is
   Thaxtin's settled ruling of 2026-12-15, implemented in 1.0.5:
   anything less shows the player a build the game won't allow,
   and ITCH's job is to inform, not misinform. It SUPERSEDES the
   reading this item carried from 1.0.0 through 1.0.4 (a required
   parent satisfied at rank ≥ 1) — both modelling peers enforced
   max rank all along (2026-12-14 peer-plumbing study), and no
   live capture ever contradicted them. "Sufficient" (type 2)
   edges are unchanged: any one parent at rank ≥ 1 satisfies,
   applied only when the node has no required edges.
2. **Removal policy:** refusal, not cascade — removing a point that
   would strand a dependent or break a gate is refused with the
   reason (matches the client rule peers describe for Legacy:
   refunds can't strand a perk).
3. **Game build string:** export of the live build uses the client's
   own C_Traits.GenerateImportString (probe-verified). ITCH's decoder
   implements the documented loadout bitstream (LSB-first, 6-bit
   alphabet; header = version 8 bits, spec 16 bits, tree hash 128
   bits) — the version field is verified against the probe-captured
   prefix "CIdBa0K/6f" (decodes to version 2), and the suite proves
   encode→decode round-trips by construction. ITCH cannot verify the
   tree hash, so decode leans on structural validation (unknown
   choice, over-max rank, rule-breaking result, truncation all
   reject). Granted (unpurchased) nodes decode as full rank of the
   first entry. No full live string exists on file to test against —
   first live paste is the real check.
4. **Icy Veins:** zTalentPlanner's Forever route keys characters by a
   bundled per-class spell-ID map. ITCH does not carry that table; it
   uses zTP's generic position-sequence construction (flat row/column
   order over the IV alphabet) with strict rejection of unplaceable
   characters.
5. **Mobalytics:** the only format evidence on file is a `?t=0-0-…`
   example; ITCH treats `t=` as per-tree digit strings in row/column
   order (the Wowhead shape). Least-verified adapter; mismatches
   reject rather than repair.
6. **Wowhead order segment:** ITCH imports the ranks and derives the
   point order, disclosing it as derived (zTP parses the segment;
   ITCH's derived order is validated against the tree's rules).
7. **Level-view points model:** one point per level from level 10
   (classic model; corroborated by the test character's earlier live
   read — level 34 with 25 points spent). The Legacy "Talented" perk
   can shift a real character's first point earlier; the slider is a
   planning view and says nothing stronger.
8. **Summary Expand:** grows the summary opaquely over the tree
   region (tree hidden). The click-through "Compare to Tree" variant
   from the design discussions was flagged in the old plan as a
   prototype-first risk with this opaque form as its fallback; the
   fallback is what shipped.
9. **Legacy site formats:** Wowhead Forever and Method verifiably
   HAVE Legacy calculators, but their string formats are not
   disclosed in any research on file — so the Legacy tab offers ITCH
   strings only and refuses site links with that explanation, rather
   than guessing a format.
10. **Legacy progress line:** per-perk progress sources were never
    pinned by probes. The line therefore shows live points state and,
    for a next perk in Professions, the character's profession skill
    lines; it does not invent a per-perk progress mapping.
11. **Titan/LDB feed:** registered only when a LibDataBroker library
    is already present (Titan Panel itself provides one); ITCH
    bundles no libraries. Broker icons need a file path, so the feed
    uses a book texture path, not the talents atlas (the 0.1.2 note
    flagged the same constraint).
12. **Legacy sandbox budget:** free planning like talents (Jason's
    settled insistence); the earned points and the live cap are
    displayed, not enforced, in the sandbox.

## Not verified (needs the live client / HQ pass)

- Everything visual: frame templates on the Forever client, edge-line
  rotation direction (cosmetic; tiles carry the structure), tooltip
  behaviour, slider/checkbutton templates.
- The required-edge rank semantics (interpretation 1) against a real
  prerequisite chain.
- Real site links pasted from the live Wowhead/Icy Veins/Mobalytics
  Forever calculators, and a real game build string (interpretations
  3–6) — the suite proves the parsers against ITCH's own encoders and
  the documented shapes, not against captured live strings.
- Legacy walk against the real client (fixture mirrors Legacy Swap's
  verified routes and the probe's constants).

Status: built and suite-green. NOT presented as ready — HQ basics
pass on the repo code comes first, per the brief.

---

# ITCH 1.0.1 — crash fix (2026-12-06)

## Root cause

Jason's first open of 1.0.0 in game died at UI.lua:1092 —
`attempt to call a nil value` in `UI.Build`, called from
`UI.Toggle` ← the minimap button. Line 1092 is the main window's
`f:SetBackdrop({...})`. On this client the backdrop API exists only on
frames created with the **BackdropTemplate** mixin; the main frame was
created as a plain `CreateFrame("Frame", "ITCHMainFrame", UIParent)`
with no template, so `SetBackdrop` was nil. The bench harness had
stubbed `SetBackdrop` unconditionally on every widget, which is why
122 checks passed while the real client crashed on first open.

Fix, following the family's shipping pattern (IDLE's panel and IRS's
frames all pass `"BackdropTemplate"` as the CreateFrame template):
the template is now named at each creation site.

## Audit — same class, whole codebase

Every backdrop-method call in the addon was found and checked
(`SetBackdrop`, `SetBackdropColor`, `SetBackdropBorderColor`,
`GetBackdrop`, `GetBackdropBorderColor`, `ApplyBackdrop`,
`SetBackdropBorderSize` — the last does not exist on the client at
all and is called nowhere). Exactly three call sites exist, all
`SetBackdrop`, all in UI.lua, and all three frames lacked the
template:

1. **UI.lua:1092** — main window (the reported crash). Fixed:
   `CreateFrame("Frame", "ITCHMainFrame", UIParent, "BackdropTemplate")`.
2. **UI.lua:763** — the import/export/save/load popup frame. Fixed:
   `CreateFrame("Frame", "ITCHPopup", UI.frame, "BackdropTemplate")`.
   (Would have crashed the same way the first time any popup opened.)
3. **UI.lua:110** — each panel frame, created via the `MakeFrame`
   helper. Fixed: `MakeFrame` now takes an optional template argument
   and forwards it to CreateFrame; Panel.new passes
   `"BackdropTemplate"`. (Would have crashed inside UI.Build even
   before line 1092 on a client where panel creation ran first —
   in the event the main frame's own call was simply the first hit.)

No other template- or mixin-gated frame methods are called anywhere
in the codebase: the remaining templates used (UIPanelButtonTemplate,
UIPanelScrollFrameTemplate, InputBoxTemplate, OptionsSliderTemplate,
UIPanelCloseButton, UICheckButtonTemplate) are the standard ones the
family's shipping addons also use on this client, and no backdrop
method is called on any frame created from them.

## Harness change — the stub no longer lies about this class

- `tests/harness.lua`: `Widget:SetBackdrop` (unconditional) is gone.
  CreateFrame now grants the backdrop method family per-instance
  **only** when the creation template names BackdropTemplate,
  mirroring the client.
- `tests/run.lua` gains section **S13**: (a) asserts the harness
  withholds SetBackdrop from a plain frame and grants it to a
  templated one, and that the built main window carries the template;
  (b) a static scan of all 12 addon sources that fails if any
  backdrop-method call sits on a local whose latest preceding
  CreateFrame/MakeFrame creation in the same file does not name
  BackdropTemplate (fail-closed on unknown receivers), and fails
  outright on any `SetBackdropBorderSize` call.
- Negative test: reverting the main frame's template in a scratch
  copy makes the suite die with Jason's exact in-game error
  (`UI.lua:1092: attempt to call a nil value (method 'SetBackdrop')`)
  instead of passing.
- Stated plainly: the harness still cannot model everything about
  this class. The dynamic gate covers backdrop methods on frames the
  suite actually creates and exercises; the static scan is a
  line-order heuristic over direct local receivers (the only shape
  this codebase uses), not dataflow analysis — a backdrop call on a
  frame reached through a table field or a function parameter would
  be caught by the dynamic gate only if a test exercises that path,
  and the scan would fail it closed as "unknown receiver" rather
  than verify it. Template *existence* on the client (a template
  name the client doesn't have) is not modelled at all.

Suite after the fix: **128 passed, 0 failed** (122 prior + 6 new S13
checks). All Lua files parse.

## Next-build correction queued — secret-value guards (2026-12-14)

Family rule filed 2026-12-14 (AGENTS.md, "Secret values — check
before any use"): on this client any API value is secret until
proven plain; issecretvalue check comes before indexing, storing,
AND comparing. Desk check of ITCH 1.0.1 on receipt of the rule:
NO issecretvalue guard exists anywhere in ITCH's code. ITCH reads
C_Traits node info and tree currency values and compares/stores
them throughout Adapter/Model. Mitigating fact, honestly stated:
every probe capture (Dec 5–13, both rigs) shows those exact
values arriving plain — the analysis read them without a single
secret failure — so this is a guard gap, not a known live fault.
Correction for the NEXT build (buildable on ITCH's own call under the 2026-12-14 bench correction; batched into the 1.0.2 list below):
audit every API-value use in Adapter.lua and the Legacy read,
guard with issecretvalue, and where a value proves secret render
the honest unknown state (the "not yet catalogued" pattern),
never a satisfied-looking zero. Suite rows to be added with the
build: a secret-stubbed node info and currency read.

Also reviewed against the 2026-12-14 rule batch, no action:
- Event handlers verify the event (Core.lua OnEvent branches on
  the event name before acting — compliant).
- Titan label coupling: ITCH's broker feed label is the FULL
  name (ITCH.NAME), so the short-label coupling does not arise;
  the feed has no hover panel of its own for the right-click rule.
- Unevaluated state: ITCH's summary already renders unknown
  talents as "not yet catalogued" rather than zero — compliant.
- Wire census: ITCH registers no CHAT_MSG_COMBAT_*/SPELL_*
  events and does not touch the combat log — compliant.

## Peer-plumbing study 2026-12-14 — named corrections for the next build
Full study: PEER-PLUMBING-STUDY-2026-12-14.md (zTalentPlanner,
MYTalent, Talents Forever, Forever Talent Manager code read for
mechanisms, per the proactive + plumbing-study rules).

1. WOWHEAD ADAPTER — BROKEN against real links (highest priority).
   Genuine Wowhead Forever links are vkndmh<digits>_t<n>; ITCH
   strips neither prefix nor suffix, so its digit check rejects
   every real current link. ITCH's suite fixture uses a bare-digit
   link the site never emits — the suite cannot catch this. Fix:
   adopt zTP's strip + prefix requirement; fix the fixture to the
   real shape; ITCH's Wowhead export gains the prefix too.
2. ICY VEINS ADAPTER — generic map risk. zTP on Forever uses a
   bundled per-class char->spell-ID table + accepted-versions
   gate; ITCH uses zTP's generic route (disclosed in note #4 of
   the 1.0.0 notes). Failure modes: silent legal-but-wrong
   imports if the site order is not row-major; silent remapping
   on site data revisions (no version gate). Fix direction:
   version gate at minimum; per-class table if data allows.
3. MOBALYTICS — no peer parses it (peer-silent, no proven
   mechanism either way). ITCH-side risks regardless: the t=
   capture truncates silently at any non-digit/dash (partial
   build instead of a reject) and the branch does no class check.
   Fix: strict full-string validation + class check, or reject
   Mobalytics until a real link corpus exists.
4. GAME-STRING CODEC — MATCHES the peer construction (TF's).
   Two bounded risks: (a) v1 strings — ITCH reads a purchased bit
   that does not exist in the v1 layout (TF defaults purchased
   for v1); genuine v1 strings desync. Fix: v1 purchased default.
   (b) granted-node partial/choice bits — peers disagree with
   each other (zTP reads none, TF reads the choice bit); unsettled
   by code; ITCH's structural validation is the mitigation. Also:
   ITCH's version window is {1,2}, TF accepts {1,2,3} — widen or
   reject loudly.
5. REQUIRED EDGES — ITCH's >=1 assumption is CONTRADICTED by
   both modelling peers. MYTalent collapses sufficient/required
   into one prereq flag and requires every prereq parent at MAX
   rank for legality; zTP validates points < prereqMaxRank ->
   reject. No peer implements >=1 or ITCH's type-2 OR rule
   (type-2 OR is separately live-proven by probe data, Dec 12 —
   that part stands). For type 3 / prereq legality the burden of
   proof has moved onto >=1: the next build either adopts
   max-rank prereq legality (the peer-proven mechanism) or the
   >=1 rule gets live proof first. DESIGN DECISION PENDING —
   flagged for Thaxtin/HQ when ITCH comes off the bench; no
   silent change.

## Lab share noted 2026-12-14 — event-carried values vs re-reads
The Lab's IDLE study: a Titan label refreshed off an event can go
stale when the refresh re-reads a lagging value; prefer the
event's carried value. Desk check: ITCH's broker feed never
refreshes — text/label are the static full name set once at
registration, tooltip reads the version constant. The shape does
not arise in ITCH today. Noted for any future feed that shows
live data (e.g. a points count): read the event's payload, not a
fresh API call.

## Button rules 2026-12-14 — ITCH impact, desk-checked
New AGENTS.md entries: (a) the Titan/LDB bar button carries the
SHORT name as a standing exception for every project; (b) the two
buttons mirror each other — both tooltips open with the short
name + version (version read from the .toc), clicks match where
applicable. Desk check of ITCH 1.0.1 against both:
1. Broker feed text/label = FULL name (Core.lua RegisterBrokerFeed)
   — under the standing exception the bar button should read
   "ITCH". Fix with the IGOLD shape from the menuText coupling
   rule: short label on the bar + guarded post-registration
   menuText write so Titan's plugin list keeps the full name.
2. Broker tooltip opens "Ideal Talent Comparison Helper 1.0.1"
   and minimap tooltip opens the same (Minimap.lua:79) — mirror
   rule wants both to open "ITCH 1.0.1" (short name + version).
3. ITCH.VERSION is a hard-coded string in Core.lua, NOT read
   from the .toc — the header-version rule (2026-12-12) makes the
   .toc the single source of truth. Fix: read via
   GetAddOnMetadata at load; the in-code literal goes away.
4. Clicks: minimap left-click toggles the window; broker click
   calls Toggle("talents") — same behaviour, mirror satisfied.
All filed as next-build items (batched into the 1.0.2 list; buildable on ITCH's own call under the 2026-12-14 bench correction).

# ITCH 1.0.2 — link fixes, codec window, secret guards, button basics (2026-12-14)

Built on HQ's gate-cleared five-item list of 2026-12-14, from the
peer-plumbing study (PEER-PLUMBING-STUDY-2026-12-14.md). Suite:
163 passed, 0 failed (was 128 at 1.0.1; new section S14 plus the
S8/S11/S12 updates below). Parse check (workspace luacheck tool):
all changed files OK. NOT in the list and untouched: the Icy Veins
generic map, the Model parent-rank >=1 rule, the Apply/write path,
Legacy effect data.

## 1. Wowhead import fix (ImportExport.lua)
Adopted zTalentPlanner's mechanism: the parse strips the _…
suffix, strips the hash-version prefix (^v%l+ or ^v%d), and
REQUIRES the prefix to equal "vkndmh" for Forever links — bare
digits or any other marker now reject with a plain "out of date"
explanation instead of being guessed at. The old "drop a 4th
dash-segment" step is gone: the order segment is a separate
/-delimited path component the capture never included, so the
step could only ever have eaten a real tree section. Export
writes the genuine shape "vkndmh<digits>_t0" — the suffix counts
the Legacy "Talented" levels the first point comes forward;
ITCH's talent catalog doesn't carry that figure, so it writes
the standard _t0 (importers strip the suffix unread; it cannot
corrupt a round-trip — stated in the code comment too).

## 2. Mobalytics hardening (ImportExport.lua)
The t= value is now captured whole and validated strictly:
digits and single dashes end to end. The old [%d%-]+ capture
silently truncated at the first other character and imported a
partial build; a truncated or malformed link now rejects with
the plain explanation. Class check added in the other adapters'
shape: when the URL carries a class slug (path segment after
talent-calculator/, or a class= parameter) it must match the
player's class. Named limit: the one Mobalytics example on file
carries NO class slug, and ITCH's own export shape has none —
when no slug is present there is nothing to check against and
the tree validation remains the gate, as before.

## 3. Game-string codec (ImportExport.lua)
(a) Version 1: the decoder no longer reads a purchased bit —
the v1 layout has none; purchased defaults to taken, exactly
Talents Forever's construction, then the partial/choice bits
follow as in v2. The suite-only encoder is symmetric (it writes
no purchased bit for version 1). (b) Version window widened to
{1, 2, 3} — what the proven construction accepts; anything
outside refuses loudly with the existing version message. The
rest of the codec matched the peers and is untouched.

## 4. Secret-value guards (Adapter.lua)
Every game-API value the Adapter keeps now passes a Plain*
gate (the IMOB/IMAGE pattern): IsSecret wraps issecretvalue in
a pcall; PlainNumber/PlainString/PlainValue return nil for a
secret value before any indexing, storing or comparing;
PlainIDList sanitises ID lists whose elements become table keys
or get compared downstream (FinishCatalog's group matching,
edge targets, currency IDs). Covered: GetNodeInfo fields (name,
spell, ranks, max ranks, edges, gates), entry/definition info,
group display info, tree ID and node ID lists, config/spec IDs,
UnitClass/UnitLevel, both GetTreeCurrencyInfo read paths
(class + Legacy), the professions skill-line read, and the
game export string. A secret value is treated as NOT READ: a
talent whose name is sealed keeps a nil name, so the summary
renders its "not yet catalogued" line; a sealed currency
quantity leaves unspent at its plainly read value; a sealed
Legacy maxQuantity leaves the cap unknown (nil) — never a
sealed number stored as fact, never a satisfied-looking zero
invented in its place. Residual honesty note: a sealed
committed rank reads as 0 committed (the field is skipped, the
same degradation as a failed read today), and a node whose max
rank is sealed at every fallback keeps the existing 0 — both
are "not read" outcomes, not claims. Suite rows: the new
fixtures.InstallSecretClient marks a talent name, a committed
rank and a currency quantity secret and checks each read, with
a plain committed rank as control; a second row seals the
Legacy currency quantity and cap.

## 5. Button basics + version source + seal icon
- Core.lua: ITCH.VERSION is read from the .toc via
  GetAddOnMetadata (the IRS guarded way — C_AddOns first, global
  fallback, pcall, non-empty, not secret); the hard-coded "1.0.1"
  literal is gone. If the read ever fails the version is
  "unknown", never a stale typed-in number. Everything that
  shows the version (window title, What's New gating, both
  tooltips) still reads ITCH.VERSION. The test harness models
  GetAddOnMetadata by parsing the real .toc, so tests keep the
  same single source.
- Broker feed: text/label are now the SHORT name "ITCH"; the
  object name stays the full name, and tocname = the folder name
  was added (TitanLDB reads .toc metadata under tocname or the
  object name — IGOLD's proven fix, without which Titan's
  version/notes lookups miss). Found while in this function and
  fixed inside it: the LibStub guard accepted only functions,
  but on the client LibStub is a callable TABLE (IGOLD's note) —
  the feed would never have registered live; the guard now
  accepts a function or a table, and the suite's stub is a
  callable table so the live path is the tested one.
- Titan plugin list: FixTitanPluginListName runs on
  PLAYER_ENTERING_WORLD and writes menuText + menuText_NC = the
  full name into the registry table on Titan's button frame
  ("TitanPanel" .. name .. "Button") — desk-verified against the
  Titan source on file: TitanLDB sets menuText from the label
  (TitanLDB.lua:481), Titan_G.plugins.info[id] IS that same
  registry table, and the list reads menuText live at menu-build
  time (Titan.lua:1977). Guarded: no Titan button, no write, no
  error. The bar keeps the short label (it reads the LDB object,
  not the registry).
- Both button tooltips open "ITCH <version>" (broker
  OnTooltipShow; Minimap.lua GameTooltip) — the mirror rule.
- .toc: Version 1.0.2; IconTexture =
  Interface\AddOns\IdealTalentComparisonHelper\IdealSeal, and
  IdealSeal.tga is shipped in the addon folder, copied from the
  IdealBranding master (github-push/IdealBranding/in-game/
  IdealSeal.tga; md5 8f068b11957ea2557b145b69639b4d15 — byte-
  identical to the copies IRS and IMOB ship).
- What's New: a 1.0.2 entry at the head of ITCH.WHATS_NEW in
  Core.lua, plain player-facing words covering the link fixes
  and the button/seal changes. (The repo carries no CHANGELOG.md
  — What's New is the only changelog surface, as at 1.0.0/1.0.1.)

## Suite changes
- S8: the corrupt-Wowhead fixture is rebuilt in the REAL link
  shape (vkndmh999-…_t0) so it passes the marker gate and still
  fails on the over-max digit — the bare-digit fixture was the
  trap that hid the Wowhead break.
- S11/S12: expected version strings updated to 1.0.2 (both now
  flow from the .toc through the metadata model).
- S14 (new, 35 checks): .toc version source; Wowhead genuine
  shape export + parse (incl. the order path segment), bare-
  digit and wrong-marker refusals; Mobalytics truncation,
  trailing-dash and wrong-class refusals; codec v1 and v3
  round-trips and the v4 refusal; broker registration through a
  callable-table LibStub (short label/text, tocname, tooltip);
  the Titan menuText write incl. the no-button no-op; the
  minimap tooltip's first line; the secret-value rows of item 4.

# ITCH 1.0.3 — test-build diagnostic logging (2026-12-14)

The family logging rule (AGENTS.md, "Test builds log by default —
lean, capped, and never in a shipping build"), adopted on its own
per HQ's directive the same evening: the logging does not wait for
the design-audit drift brief. Suite: 182 passed, 0 failed (was 163
at 1.0.2; new section S15). Parse check (workspace luacheck tool):
all changed files OK. NOT in this build, untouched: every
design-audit drift item, the Icy Veins adapter, the Model
parent-rank rule, the Apply/write path.

## The log (new file Log.lua)
ITCH.Log.Note(kind, detail) appends { t=, kind=, detail=, n= } to
ITCHDB.log (a Store DEFAULTS field, so the notes live in ITCH's own
SavedVariables and ride the automatic logout upload). On by
default, no checkbox, no opt-in, nothing player-facing — no UI, no
chat output, no setting, no slash dump.

- CAP: 200 entries. When the store fills, the oldest notes fall
  off (table.remove from the head on append). The cap is part of
  the rule, not polish.
- DEDUP: consecutive identical notes (same kind + detail) collapse
  into the last entry with its count n incremented and its
  timestamp refreshed — a guard that trips on all 52 nodes of a
  tree costs one counted line, not fifty-two entries. A repeat
  after a different note starts a fresh entry.
- Detail text is capped at 160 characters per entry.
- Log.Note runs its body inside a pcall, and every call site
  reaches it through a nil-guarded local, so a logging failure can
  never break the read path that tripped over the anomaly.

## Wired sources (only what exists today)
- kind "secret" — Adapter.lua's 1.0.2 guards. The Plain* gates
  gained an optional context argument (what was being read: "talent
  name", "node committed rank", "Legacy currency quantity", …) and
  note ONLY on a secret hit; a plain nil/wrong-type field is the
  ordinary defensive path and notes nothing. Bare IsSecret checks
  on API tables route through a SecretTable helper that notes the
  same way; PlainIDList notes a sealed list or a sealed element
  once per list. The note records the field's NAME only — never
  the value (suite-proven: neither the sealed talent name nor the
  sealed currency quantity appears in any entry).
- kind "error" — the error-swallowing pcall sites that existed:
  Adapter's safe() (every game API call; an error now notes before
  degrading to "not read"), Summary's effect-text format pcall,
  and UI's live-refresh event registration pcall. Core's two
  pcalls are deliberately NOT wired: ReadTocVersion runs at load,
  before the log can exist (its failure already surfaces as the
  honest version "unknown"), and the LibStub broker pcall treats
  an absent library as an ordinary silent condition by design.
- kind "import-reject" — IE.Parse wraps the parse body
  (ParseInner); every refusal notes which adapter refused (or
  "unrecognised input") plus the plain reason shown to the player.
  The pasted link/string itself is NEVER stored.

## Shipping-build removal
A shipping build never logs. Removal is mechanical: delete
Log.lua and its .toc line. Every call site goes through the
nil-guarded local, so each note silently does nothing with the
file gone and no other file changes. ITCHDB.log may linger in an
old save; it is inert data, read by nothing.

## Suite changes
- S15 (new, 19 checks): log starts empty; ordinary catalog/Legacy/
  level reads against the plain fixtures leave NO notes; a clean
  ITCH-string import leaves no note; a refused junk import notes
  exactly once (kind, reason present, pasted text absent); the
  secret fixture's reads note kind "secret" with no secret value
  stored; consecutive-identical collapse + count; non-consecutive
  repeat does not collapse; the cap holds at 200 with the oldest
  entries gone and the newest kept.
- S11/S12/S14: expected version strings updated to 1.0.3 (all flow
  from the .toc). Harness file list and the S13 scan list gained
  Log.lua.
- What's New: a 1.0.3 entry at the head of ITCH.WHATS_NEW in
  Core.lua, plain words — the log notes only what goes wrong,
  never builds or typed text, and stays in ITCH's own saved data.

# ITCH 1.0.4 — Titan/LDB code separated into Titan.lua (2026-12-15)

The family rule (AGENTS.md, "Titan/LDB code lives in its own file —
and it is NOT load-on-demand"), adopted immediately per HQ's
directive of 2026-12-15. This build is the separation ONLY: no
behaviour change to the feed — same bar text, same tooltip, same
click, same plugin-list fix, just a new home. Suite: 182 passed,
0 failed (unchanged count from 1.0.3; the broker rows now exercise
the code in its new file). Parse check (workspace luacheck tool):
all changed files OK.

## The separation
- NEW FILE Titan.lua holds ALL Titan/LDB broker code, moved
  verbatim from Core.lua: the LibStub/LibDataBroker lookup,
  RegisterBrokerFeed (feed creation, text/label "ITCH", object
  name = the full name, tocname, OnClick, OnTooltipShow), and
  FixTitanPluginListName.
- Titan.lua self-registers on its own event frame at the SAME
  timing Core used: feed registration on PLAYER_LOGIN, the
  plugin-list menuText fix on PLAYER_ENTERING_WORLD. Core.lua's
  event frame no longer registers PLAYER_ENTERING_WORLD and holds
  no broker code at all (its header now points at Titan.lua).
- Self-guarded as before: when Titan/LDB is absent, Titan.lua
  registers nothing and no code path runs. The LibStub guard
  still accepts both shapes (function or callable table — the
  round-7 rule); the suite stub still models the callable table.
- NOT load-on-demand: no second folder, no second .toc, no
  LoadOnDemand header. Titan.lua sits in the same folder, listed
  in the .toc right after Core.lua, and the addon still shows as
  ONE line in the AddOns list. The point of the separation is
  troubleshooting clarity: a fault that has nothing to do with
  Titan is not in this file, and a Titan fault is.
- Shipping-build note: the 1.0.3 logging removal is unaffected
  (delete Log.lua + its .toc line); Titan.lua is a permanent part
  of the addon, not test scaffolding.

## Suite changes
- Harness load list and the S13 static-scan list gained Titan.lua
  (in .toc position, right after Core.lua).
- S14's broker rows now call ITCH.Titan.RegisterBrokerFeed /
  ITCH.Titan.FixTitanPluginListName (the functions are exposed as
  ITCH.Titan, mirroring how ITCH.Core exposes Core's testable
  surface); the callable-table guard, the menuText fix incl. the
  no-button no-op, and the tooltip opening "ITCH <version>" are
  all exercised against Titan.lua's code.
- S11/S12/S14: expected version strings updated to 1.0.4 (all flow
  from the .toc).
- What's New: a 1.0.4 entry at the head of ITCH.WHATS_NEW in
  Core.lua, plain words — an under-the-hood tidy; the Titan code
  lives in its own file; nothing about how ITCH looks or works
  changes.

## Decisions recorded 2026-12-15 (Thaxtin's touch-base, ITCH channel)
- (a) REQUIRED-EDGE PARENT RANK — SETTLED by Thaxtin. A required
  (type 3) parent must be at MAX rank before the child unlocks.
  His reasoning: anything less shows the player a build the game
  won't allow — that misinforms the player, and ITCH's job is to
  inform. This closes the DESIGN DECISION PENDING carried since
  the 2026-12-14 peer-plumbing study (both modelling peers
  already enforce max rank; ITCH's Model currently satisfies a
  required parent at rank ≥ 1, BUILD-NOTES 1.0.0 interpretation 1).
  The Model fix is NOT in 1.0.4 — it is queued as its own brief,
  the next build after this one.
- (b) FOUR DESIGN-AUDIT ITEMS PARKED, together, by Thaxtin's
  direction: the summary font (audit D3), the guide's
  unspent-points check (D5), the resizable summary pane (A2),
  and the button on the game's own talent frame (A1). Parked
  means not forgotten and not scrapped: they stay on the record
  as owed design, to be finished when Thaxtin gives them his
  time. Nothing in 1.0.4 touches them.

# ITCH 1.0.5 — required parent at max rank + repo docs alignment (2026-12-15)

HQ gate cleared 2026-12-15. Two parts: the Model fix Thaxtin ruled
on that morning, and the repo documentation brought into the family
shape. Suite: 200 passed, 0 failed (was 182 at 1.0.4). Parse check
(workspace luacheck tool): all changed files OK.

## 1. The parent-rank fix (Model.lua)
- A "required" (type 3) edge's parent must now be at MAX rank
  before the child node can take points — Thaxtin's settled ruling
  of 2026-12-15 (recorded in the 1.0.4 section above, decision
  (a)): anything less shows the player a build the game won't
  allow. Interpretation 1's text (1.0.0 section) is updated to
  record the ruling and supersede the rank ≥ 1 reading.
- SITE COUNT: exactly ONE site held the ≥ 1 reading — the
  required-edge loop inside Model.Validate. Every path that judges
  a build's legality flows through that one function: TryAddPoint,
  TryRemovePoint and TrySwitchChoice (edits), DeriveOrder (the
  guide's placement replay), the import parsers, and the panel
  load path in UI.lua. CheckSubset and NextGuidePoint never
  re-implemented the threshold — they compare builds and walk the
  guide's order — so no second site existed to change. The type 2
  "sufficient" check in the same function (any one parent at
  rank ≥ 1, only when the node has no required edges) is
  untouched, as is the removal shape: a removal that would drop a
  required parent below max under a ranked child refuses rather
  than cascades, through the same Validate call as before.
- The refusal reason, in the established style: "<child> requires
  <parent> to be fully ranked first (rank N of M)".
- The parent's max rank is read from the entry the build picked
  for the parent (its first entry when unpicked), so choice-entry
  parents with per-entry maxima are judged by the picked entry.

## Suite changes
- NEW section S16 (17 checks): (a) required parent at partial
  rank → child refused, reason names the parent and states the
  full-rank requirement; (b) parent at max → child allowed;
  (c) a hand-made state with the child ranked under a partial
  parent fails Model.Validate AND yields no derivable placement
  order (the guide's replay agrees); (d) a partial parent still
  satisfies a type 2 edge (Alpha at 2 of 3 opens Echo). The same
  rule is exercised on the real Warlock tree: Pyroclasm refuses
  under Intensity at 1 of 3 and is allowed once Intensity is
  maxed. A removal that would drop Beta below max under a ranked
  Delta refuses with the strand reason.
- S4 flow corrected to the new rule: Beta is maxed before Delta is
  placed ("S4 required parent maxed" added; the strand row after
  it is unchanged in expectation).
- S10 flow corrected: the Legacy sandbox maxes Well Rested (the
  live build holds it at 3 of 5) before Talented — Talented's
  required parent — can be placed.
- S3 needed no change: its real-tree required parent (Amplify
  Curse, for Curse of Exhaustion) is a max-1 talent, so rank 1
  was already full rank; its rows pass as written.
- S11/S12/S14: expected version strings updated to 1.0.5 (all flow
  from the .toc).
- What's New: a 1.0.5 entry at the head of ITCH.WHATS_NEW in
  Core.lua, plain words — the talent rule now matches the game;
  the same words open the CHANGELOG's 1.0.5 section.

## 2. Repo docs alignment (repo files, not addon payload)
- CHANGELOG.md created in the repo: one section per version,
  1.0.0 through 1.0.5, newest first, backfilled from the What's
  New record (ITCH.WHATS_NEW in Core.lua) in the same words.
  House rule 4: the CHANGELOG is the single source for release
  notes; the What's New tab and this file are written from the
  same words.
- README.md head: the first line is now the FULL name ("# Ideal
  Talent Comparison Helper", replacing the bare repo-name line),
  followed by a status line in the family's form ("**Status:**
  version 1.0.5 — in development, not yet published." — the same
  **Status:** shape IRS's repo README carries). The README
  previously held only the one title line, so nothing else moved.
- Bug-report template added to the README under "## Reporting a
  problem", in IRS's presentation form: the shared core block
  copied VERBATIM from ~/workspace/research_notes/SHARED-PATTERNS.md
  (verified byte-identical after the copy), then ITCH's two fields
  only — "Class / talent / rank:" and "ITCH shows: ___ — the
  game's tooltip shows: ___".
- Copies of README.md and CHANGELOG.md are kept in this codebase
  folder and synced to the repo clone on push, the way the README
  was handled before; neither file is part of the addon payload
  zip.

## The suite's durable home
- The regression suite lives in the tests/ folder of THIS
  codebase — ~/workspace/addons/itch-v2/tests/ (run.lua, harness,
  fixtures) — run whole from the addon root with the workspace
  Lua. That is its durable home, recorded here per the family's
  suites-durable rule: the suite travels with the codebase, never
  in /tmp or a throwaway folder.

## Not in this build
- The four parked items (summary font D3, guide unspent-points
  check D5, resizable pane A2, talent-frame button A1), the Icy
  Veins per-class table, Apply, and every other Model behaviour
  are untouched, as cleared.

# ITCH 1.0.6 — SavedVariables global rename (2026-12-15)

Family rule filed 2026-12-15 (HQ broadcast rule 6): every Ideal
addon's SavedVariables global carries the addon's full name. ITCH's
global was the short ITCHDB; 1.0.6 renames it to
IdealTalentComparisonHelperDB (full name, spaces removed, + DB).
Suite: 211 passed, 0 failed (was 200 at 1.0.5). Parse check
(workspace Lua compiler, parse pass): all changed files OK.

## The rename
- .toc: `## SavedVariables: IdealTalentComparisonHelperDB`,
  Version 1.0.6. The SavedVariables FILE name comes from the .toc
  basename and does not change — no file-name anything was touched,
  and the upload watchers are unaffected.
- SITE COUNT: exactly ONE payload site touched the global — Store.lua
  (the codebase centralises all store access there, as designed).
  Store.Init now reads/writes IdealTalentComparisonHelperDB. After
  the change, a grep of the payload finds the string "ITCHDB" ONLY
  in Store.lua's migration path (and its explanatory comments);
  every other payload file was already global-free. Log.lua's
  comments that named the old global were reworded. In tests,
  ITCHDB remains only where a reset clears both globals and in the
  new S17 migration rows; all direct store references in the suite
  now use the new name.

## The migration (Store.lua, Store.Init, ahead of every read)
- Shape: one-time copy-over. On Init, if the new global holds no
  data (nil, or a table with nothing in it) AND the old global
  ITCHDB holds data, the old data is DEEP-COPIED into the new
  global before FillMerge and before Store.db is set — so settings,
  saved builds, guide state, minimap angle, What's New seen-state,
  everInstalled, and the diagnostic log all carry across, and no
  reader can see the store before the copy.
- The copy is a copy, not an alias: the loaded old table is left
  exactly as it was. It is NOT nilled out. The .toc no longer
  declares the old name, so the client simply stops writing it —
  the on-disk file keeps its last pre-1.0.6 copy of the old global,
  untouched, and the new global is what gets saved from then on.
  Nothing fights the client's save cycle.
- Runs once by construction: the copy fires only when the new
  global is empty, so once the new build has written anything, the
  old data can never overwrite it on a later load.

## Suite changes
- NEW section S17 (11 checks): (c) neither global present -> fresh
  defaults, no error; (a) old global holds data and the new global
  is present-but-empty -> after Init the store reads the migrated
  data (settings incl. minimap angle and the minimap tick, a saved
  build via Store.GetSave, guide/whatsNewSeen state, and the log
  entries all present), the store IS the new global, and the old
  global is left as loaded; (d) after a migration, changing the new
  store and replacing the old global with different data, a second
  Init does not re-copy (the change survives); (b) new global holds
  data with the old also present -> new wins, old ignored.
- Existing sections: resets now clear BOTH globals (a fresh store
  means neither name holds anything), direct references read the
  new global, and the version expectations (S11 title, S12 update
  line, S14 version + both tooltips) read 1.0.6 from the .toc.

## Docs
- What's New: a 1.0.6 entry at the head of ITCH.WHATS_NEW in
  Core.lua, plain words — saved data now lives under the full
  name, everything carries across automatically; the same words
  open the CHANGELOG's 1.0.6 section.
- README status line updated to 1.0.6 (the every-build rule).

## Not in this build
- The four parked items (summary font D3, guide unspent-points
  check D5, resizable pane A2, talent-frame button A1), the Icy
  Veins per-class table, Apply, and every other behaviour are
  untouched, as cleared. The rename + migration is the whole build.

# ITCH 1.0.7 — Titan display and settings, named exports (2026-12-18)

One build pass carrying the scope ledger's last two unruled lines,
L53 and L54, both settled by Thaxtin in voice on 2026-12-18 (the
rulings and his reasoning are recorded in SCOPE-LEDGER.md). Suite:
283 passed, 0 failed (was 211 at 1.0.6; new section S18 plus the
S14 broker rows updated for the data-source feed). Luacheck
(family invocation, wow.luacheckrc): 0 errors on every changed
file; warning counts identical to the 1.0.6 baseline per file
except Core.lua +2, which are the two new What's New prose lines
tripping the same line-length warning every What's New entry in
the file's history trips.

## Feasibility first (Titan's own source, read before designing)

The mechanisms were read in the on-file Titan Panel source
(workspace/current-addons-code/batch7/titan-panel/Titan/) before a
line was designed:

- TitanLDB turns a "launcher" object into an icon plugin with
  ShowRegularText forced off, and a "data source" object into a
  combo plugin whose text shows; it registers LDB attribute
  callbacks for a data source's text AND label. So the feed is now
  type "data source" — the only shape in which bar content exists.
- Clicks: TitanLDB creates the button registering Left/Right only,
  but Titan's registration routine (Titan_G.plugins.AddMouseScripts,
  run for every registered plugin, LDB ones included) re-registers
  Left/Right/MiddleButtonUp, and TitanLDB's OnClick passthrough
  forwards whatever button arrives. All three clicks therefore
  reach the feed's OnClick. (Evidence chain is Titan's shipped
  source; the registration ORDER is the one residual assumption,
  and the middle-click default degrades gracefully — see below.)
- TitanConfig builds one settings group per plugin id under the
  "Titan Panel Addon Control" app, carrying Show, Show Icon, Show
  Label Text, Show Regular Text and Right Side — Titan's toggles,
  which stay Titan's. ITCH's section inside Titan's settings
  therefore exists by construction; the middle-click default opens
  it directly via AceConfigDialog:Open("Titan Panel Addon Control",
  ITCH.NAME) — a string second argument is the first element of
  the options path (AceConfigDialog-3.0's own contract), and Titan
  itself opens its sub-pages the same way. Fallbacks: Titan's own
  config opener, then ITCH's menu.
- Right side and hide are Titan's own calls, the same ones Titan's
  settings page makes: Titan_G.plugins.GetVar /
  SwapButtonSide("DisplayOnRightSide") and
  Titan_G.bars.RemovePlugin. ITCH stores NO copy of either state.
- No hook exists for a plugin to inject its own controls into
  Titan's config section (searched: no OnMenuRequest / custom menu
  surface). ITCH's own choices therefore live in ITCH's dropdown
  menu on the button; Titan's section carries Titan's toggles.
  That split is the design, not a workaround.

## L53 — Titan display and settings (Titan.lua, Store.lua)

- Feed: data source; label = short name or empty, text = content,
  per ComposeDisplay. Bar content is read fresh from the committed
  state (Adapter fetches) on PLAYER_ENTERING_WORLD,
  TRAIT_CONFIG_UPDATED and any setting change — never carried by
  an event payload.
- Segments: FormatSegment renders a build as dominant tree + split
  ("Demonology 11/15/0"), name only, numbers only, or nothing,
  per the spec setting; a build with no points placed renders
  nothing. The tooltip always carries both builds (Legacy lives
  there even when the bar doesn't show it — the 2026-12-02
  design), then a hint line per click from the live assignments.
- Settings (Store key "titan", deep-merged defaults): content
  talents|legacy|both (default talents — Legacy is not on the bar
  by default), show both|icon|text (default both), spec
  specsplit|spec|numbers|neither (default specsplit), clicks per
  button (defaults Left=window, Right=menu, Middle=settings —
  the 2026-12-05 correction respected: no click opens a different
  tab by default; the Legacy tab is a user reassignment).
- Display-choice mapping: talent build / Legacy / both = content;
  icon only = show "icon" (label and text emptied; Titan draws
  the icon); text only = show "text" (label emptied, and the icon
  hidden through Titan's own ShowIcon variable — written only
  when the mode changes or first applies, so a toggle flipped in
  Titan's own settings mid-session is never fought); nothing =
  Titan's own Show mechanism, reached from ITCH's menu "Hide ITCH
  from the bar" (Titan_G.bars.RemovePlugin — the exact call
  Titan's settings page makes; the way back is that same page,
  whose plugin section exists whether the button is shown or
  not). ITCH keeps no persistent "off" of its own: one master.
- Right side: menu toggle reading Titan's variable and flipping
  it with Titan's call; the menu row is drawn only when Titan's
  calls exist. Every Titan_G route is guarded and pcall-wrapped;
  failures note through the test-build log, never error.
- Mirror rule intact: tooltip line 1 is still "ITCH <version>"
  from the .toc; the plugin-list full name still comes from the
  unchanged FixTitanPluginListName write.
- All Titan code stays in Titan.lua, self-guarded as before.

## L54 — named exports (ImportExport.lua, UI.lua)

- IE.ExportName(catalog, build) is the single source: the build's
  own label when it has a real one (a save's name, a name that
  arrived inside a string), else Model.AutoName — the same naming
  imports and saves use. The fresh-build placeholder "Build" is
  not a name and falls back.
- The ITCH string gains a fourth payload field — the escaped
  name — inside the existing checksum. Escaping covers %, ;, ~
  and , (the payload's own separators and the escape character).
  Import reads the field back as the build's label; a string
  without the field imports exactly as before (auto-named).
- Cross-version note: a pre-1.0.7 importer reading a named string
  reads the picks untouched; the name lands in its order field as
  tokens it cannot resolve (skipped) — in the worst case (a purely
  numeric name token colliding with a node index) its order is
  derived instead of carried. The build itself is unaffected.
- UI.ExportFrom returns (string, name) for every format; the
  export popup shows the name in its opening note and again in
  the "Ready to copy" note. Foreign formats carry the name only
  as that popup label — their strings are unchanged.

## Suite changes

- NEW section S18 (about 70 checks): Store titan defaults;
  FormatSegment in all spec formats over the live fixtures
  (Demonology 11/15/0, Adventure 0/3/0) and the empty build;
  ComposeDisplay label/text pairs for every content/show pairing;
  the feed object following settings; a fake Titan_G recording
  calls (right-side read/flip via SwapButtonSide, hide via
  RemovePlugin, ShowIcon writes on show-mode change, OpenConfig
  fallback); menu data (checked states follow settings, click
  submenus present, Titan-only rows vanish without Titan);
  click dispatch (defaults, menu guarded without dropdown
  globals, reassignment to Legacy and back); the AceConfigDialog
  deep link (app "Titan Panel Addon Control", container = full
  name); no-Titan behaviour fails clean; ExportName rule;
  ITCH-string round-trips (plain name, separator-heavy name,
  Legacy); a reconstructed pre-1.0.7 string importing auto-named
  with the build intact; ExportFrom returning the name for
  wowhead and itch.
- S14 updated: the feed is asserted as a data source whose text
  is the live talent segment; version expectations read 1.0.7
  (S11 title, S12 update line, S14 version + both tooltips).

## Fidelity pass (against SCOPE-LEDGER.md, 2026-12-18)

- L53 — TRUE, with one named residual (below). Every scoped
  sub-piece is built: bar display choice (talent build / Legacy /
  both / icon only / text only / nothing — the last through
  Titan's own Show mechanism, deliberately not an ITCH-side
  state), spec formats (all four), right-side on/off (Titan's
  variable, Titan's call), click reassignment for all three
  buttons with the 2026-12-05-respecting defaults, and
  middle-click opening ITCH's page inside Titan Panel's own
  settings (deep link + two fallbacks). Evidence: Titan source
  citations above; suite S18.
  RESIDUAL, stated plainly: the middle click's delivery rests on
  Titan's registration order in the on-file build (AddMouseScripts
  re-registering MiddleButtonUp after TitanLDB's creation) — read
  in source, not yet proven on the live client. If a live client
  ever swallowed middle clicks, the failure is soft: the default
  middle action simply never fires, and the same settings page is
  one reassignment away. This rides the already-owed first live
  test of the 1.0.x line; it is not faked and nothing is drawn
  that depends on more than the source shows.
- L54 — TRUE. The popup shows the export name for every format;
  the ITCH string embeds it (escaped, checksummed) and import
  restores it as the build's label; name-less strings import
  auto-named as before. Evidence: suite S18 round-trips,
  including a separator-heavy name and a reconstructed
  pre-1.0.7 string.
- No other ledger line changed standing: the parked group
  (L44/L46/L50/L51) is untouched, as are L49's recorded ambiguity
  and every other line; nothing outside L53/L54 was built.

## Six-point self-check (2026-12-18)

1. Versions from the .toc: .toc Version is 1.0.7 (clean, no -T —
   unpublished addon); ITCH.VERSION reads it via
   GetAddOnMetadata; S14 asserts VERSION == "1.0.7" == the parsed
   .toc metadata. PASS.
2. README status line reads "version 1.0.7"; CHANGELOG carries a
   1.0.7 section whose words are the What's New entry's words
   (two paragraphs = the entry's two lines). PASS.
3. Suite ran whole from its durable home (tests/run.lua in the
   codebase): 283 passed, 0 failed. PASS.
4. Build matches the settled record: the whole build is L53 +
   L54 as ruled 2026-12-18; deviations named — the settings-menu
   split (ITCH choices in ITCH's menu, Titan toggles in Titan's
   section) is forced by Titan having no injection hook, and the
   "nothing" display rides Titan's own Show toggle rather than
   an ITCH-side state; both are recorded above and in Titan.lua's
   header. PASS.
5. Open-items list matches reality: GOAL.md's open items are
   unchanged by this build except L53/L54 closing; the parked
   group, GAP 2/3/4 desk work and the owed live tests stand as
   recorded. PASS.
6. Non-shipping build carries the lean log: Log.lua untouched
   and still wired; the new Titan paths note anomalies through
   it (Titan call failures). PASS.

## Not in this build

- Publishing (not asked, not done). The first live test of the
  1.0.x line remains Thaxtin's, and is now also the live proof
  for the middle-click residual named above.
- Everything else: the parked group, the Icy Veins per-class
  table (named risk, unchanged), Apply (still out, still not
  drawn), Legacy effect text beyond the catalogued entries.

# ITCH 1.0.8 — Panel clamp and watermark fix (2026-12-19)

A fix-lane build from HQ's 2026-12-19 panel-basics desk-check
round. Two items only; nothing else changes. Suite: 301 passed,
0 failed (was 283 at 1.0.7; new section S19, 18 checks).
Luacheck (family invocation, wow.luacheckrc): 0 errors on every
changed file. UI.lua warnings identical to the 1.0.7 baseline
(10, same warnings). Core.lua 20 vs the baseline 19 — the +1 is
the new What's New prose line tripping the same line-length
warning every What's New entry in the file's history trips.
Fengari syntax pass clean on all changed files.

## Item 1 — the main frame is clamped to the screen

UI.Build wired the main frame movable (SetMovable,
RegisterForDrag, OnDragStart/OnDragStop) but nothing anywhere
in ITCH called SetClampedToScreen, so the panel could be
dragged off-screen and lost. One line added beside the movable
wiring, matching IDLE's shipped panel shape:
f:SetClampedToScreen(true).

## Item 2 — the panel watermark, added the settled way

ITCH's panel had no watermark. Under HQ's 2026-12-19 panel
watermark carve-out (AGENTS.md), UI.Build now creates the
ghosted IdealMark on the main frame at the family parameters,
construction copied from IRS (Options.lua) and IDLE
(IdealDungeonLevelExplorer.lua): CreateTexture in ARTWORK,
300x300, CENTER offset 0/-20, texture
Interface\AddOns\IdealTalentComparisonHelper\IdealMark,
vertex colour 1/0.82/0.35, alpha 0.14, draw layer ARTWORK
sublevel 7 — the seat IRS's live probes proved paints over the
backdrop stack and under the text and child frames. The handle
is kept as UI.watermark. IdealMark.tga ships in ITCH's folder
byte-identical to the family copy: md5
e66606417dd70674865f7776ebdbe7c9, the same as IDLE's and IRS's
shipped files. (The mark, not the seal — the seal stays the
AddOns-list icon, unchanged.)

## Suite changes (S19) — and proof the rows can fail

The harness recorded nothing for either behaviour, so the
stubs were extended minimally: Widget:SetClampedToScreen now
records its argument (an unclamped frame reads back nil), and
SetTexture/SetVertexColor/SetAlpha/SetDrawLayer record what
they were given. S19 asserts the clamp flag on the built main
frame and the watermark's texture path, size, anchor, offsets,
vertex colour, alpha, and draw layer/sublevel as constructed.
Sabotage-verified before shipping: deleting the clamp call
fails exactly the clamp row (got nil, want true); setting the
watermark alpha to 0.5 fails exactly the alpha row; pointing
the texture at IdealSeal fails exactly the texture row. The
restored file is byte-identical to the build and the suite
returns to 301/0.

## Six-point self-check (2026-12-19)

1. Versions from the .toc: .toc Version is 1.0.8 (clean, no
   -T — unpublished addon); ITCH.VERSION reads it via
   GetAddOnMetadata; S14 asserts VERSION == "1.0.8" == the
   parsed .toc metadata, and the five current-version suite
   literals (window title, update line, broker and minimap
   tooltips) rolled with it. PASS.
2. README status line reads "version 1.0.8"; CHANGELOG
   carries a 1.0.8 section whose words are the What's New
   entry's words. PASS.
3. Suite ran whole from its durable home (tests/run.lua in
   the codebase): 301 passed, 0 failed. PASS.
4. Build matches the settled record: the whole build is the
   two desk-check items, in the settled shapes (IDLE's clamp
   placement; the carve-out's watermark parameters and the
   IRS/IDLE construction). One deliberate non-item: the Titan
   category is NOT touched — it waits for Thaxtin's call, as
   he directed on 2026-12-18. PASS.
5. Open-items list matches reality: no open item changes
   standing; the two desk-check gaps this build closes were
   HQ-round findings, not ledger items. PASS.
6. Non-shipping build carries the lean log: Log.lua untouched
   and still wired; neither fix adds a player-facing surface
   beyond the watermark itself. PASS.

## Fidelity note

No SCOPE-LEDGER.md line changes standing. This build touches
no scoped behaviour: the clamp completes the movable wiring
the design always assumed, and the watermark is a family
panel-basics surface settled by HQ's carve-out, not a ledger
item. The parked group (L44/L46/L50/L51), the L53
middle-click residual riding the first live test, and
everything else stand exactly as recorded at 1.0.7.

## Not in this build

- The Titan category (waits for Thaxtin's call).
- Publishing (not asked, not done).

# ITCH 1.0.9 — Family basics adoption (2026-12-19)

Built to HQ's brief of 2026-12-19 (the family basics rollout),
against the Family Panel SOP (research_notes/family-panel-
sop-20261219.md, §§4,5,8,9,10,12) and ITCH's list in
family-basics-rollout-20261219.md. Exactly the briefed items —
no kit-button rebuild, no house-X swap, no frame/backdrop
change; those are not in ITCH's 1.0.9 list. Suite: 382 passed,
0 failed (was 301 at 1.0.8; new section S20, 81 checks, plus the
five current-version literals rolled). Luacheck (family
invocation, wow.luacheckrc): 0 errors on every changed file.
Warnings vs the 1.0.8 baseline: UI.lua 11 (was 10; the +1 is the
footer's SetText line tripping the same line-length warning the
About lines trip), Core.lua 22 (was 20; the +2 are the two new
What's New prose lines, the standing pattern), Titan.lua 2
(unchanged — the two pre-existing menuText warnings; the new
category code added none). Fengari syntax pass clean on all
changed files.

## Item 1 — Banner plate, Cinzel title, subtitle (SOP §§4–5)

IdealBanner.tga, CinzelBold.ttf and OFL-Cinzel.txt now ship in
ITCH's folder, copied byte-for-byte from IDLE: md5 banner
dcaa4fee7c9ccf8e05bf9d0962bfb734, font
ee2cbbe9935cc5d4e1fd88b159fc96d5, OFL 6aa143810354691fd0bf485775301a98
— all three match IDLE's shipped copies exactly. (The .toc file
list is unchanged for them: IDLE's .toc lists only its .lua
files — art and font files are not Lua loads and the twins do
not list them. ITCH follows the twin precedent.) IdealBanner.tga
is a new file in the folder, so this build needs a full client
restart on install to catalogue it.

The plate is the twins' construction verbatim (IDLE
IdealDungeonLevelExplorer.lua, IRS Options.lua — identical):
three texcoord slices of the one file, all height 52 — left cap
(0, 0.125) width 104 at TOPLEFT (20, -8); right cap (0.875, 1)
width 104 at TOPRIGHT (-20, -8); centre (0.125, 0.875) stretched
cap to cap. No ornaments over the plate. The handles are kept
as UI.bannerSlices.

The title replaces the old plain label: full name + " v" +
version read from the .toc, CinzelBold 20pt set defensively
(UI.titleCinzel records the SetFont result; on failure the
title falls back to GameFontNormalLarge, never blank), colour
(0.83, 0.69, 0.22), anchored TOP (0, -17). The subtitle is
GameFontNormalSmall anchored TOP to the title's BOTTOM (0, -2),
colour (1, 0.87, 0.60): "See what a build does — and what you'd
gain or lose by changing it." (No "WoW Forever" prefix, per
the SOP's ruling.)

Layout consequences: the tab row moved to TOPLEFT (16, -68)
(buttons themselves unchanged — anchor only, per the brief),
and the page frames (BuildPanelPage and BuildTextPage) moved
from (0, -56) to TOPLEFT (8, -100) at PAGE_W x PAGE_H =
1224 x 690. The 44px the header grew by is absorbed where the
brief directed: the panel summary (SUM_H 104 -> 84, so PANEL_H
468 -> 448) and the compare region (label -604 -> -584, box
height 96 -> 60 at -602); the text pages' box height is
PAGE_H - 86. Every page's content now ends at page-relative
662, clear of the footer zone. S20 asserts it headlessly: both
panels inside their page frame on both panel pages, the
compare box below the panels and ending above the page's
bottom 28px, and both text pages' scroll boxes likewise.

## Item 2 — Titan "Ideal" category (proven route only)

Construction read firsthand in IGOLD's shipped
IdealGoldOverviewLiveDisplay_Titan.lua (the v0.3.3 fix,
live-proven 2026-12-19) and hq-titan-category-pilot.md. In
Titan.lua: the LDB data object is born with category = "Ideal",
and EnsureIdealCategory() runs before registration, making TWO
independent guarded inserts, each insert-only-if-absent and
each under its own guard — (a) the TITAN_PANEL_BUTTONS_PLUGIN_
CATEGORY global, (b) the AceLocale field
L["TITAN_PANEL_MENU_CATEGORIES"] via LibStub("AceLocale-3.0"):
GetLocale(TITAN_ID, true). All inside Titan.lua's existing
self-guard. The .toc carries no X-Category line (S20 scans the
.toc and asserts its absence — TitanLDB would let it override
the object field).

## Item 3 — Text tiers (SOP §10)

MakeLabel now colours every label it makes: body cream
(0.92, 0.90, 0.84) by default, landmark gold (1, 0.82, 0) on
request. Scroll text (MakeScrollText) defaults to cream, with
landmarks riding inline |cffffd200 codes. Landmark labels
classed gold in this build: the "Summary" heading
(Panel.sumTitle), the compare heading (page.compareLabel), the
popup titles (popup.title), the panel build-name label
(Panel.titleLabel — it heads each panel). Everything else
through MakeLabel — panel sub-labels, status lines, guide
text, popup notes, search/level labels, the minimap tick
label — is cream, as are the summary and compare bodies.

About page: the heading (full name + version) is wrapped in
|cffffd200; "Other Ideal addons:" is gold; each family entry's
name (with short name) is wrapped in |cffffd200 with its
description in body cream; all other prose (description,
Author, MIT, help, usage, pointer lines) is cream. The family
section stays published-only — IRS + IDLE, the master's
canonical lines verbatim (S20 asserts both gold-wrapped lines
and that no unpublished family name appears). What's New:
version lines wrapped gold, entry lines cream; the contents
are unchanged (the publish reset is publish-time, not this
build).

## Item 4 — Scroll reset and scrollbar behaviour (SOP §§8–9)

Scroll reset mechanism: UI.ShowPage, on showing the About or
What's New page, calls the page scroll frame's
SetVerticalScroll(0) after filling it — every show opens the
page at its own top. (Named here per SOP §9's requirement.)

MakeScrollText remains the one scroll constructor (About,
What's New, both panel summaries, the compare box). SetScrollText
now sizes the scroll child to the text's rendered height
exactly, so the scroll range is the text's own; UpdateScrollBar
drives the UIPanelScrollFrameTemplate scrollbar from the range
— shown when the content overflows its frame, hidden when it
fits whole — and runs on creation, on every SetScrollText, and
on summary Expand/Collapse (which resizes the viewport). Wheel
scrolling is the template's own and works either way.

## Item 5 — Footer (SOP §12)

A GameFontNormalSmall label at BOTTOM (0, 8) of the main
frame, colour (0.62, 0.53, 0.36), text exactly: "An Ideal
addon by Thaxtin  |  Also: Ideal Reminder System (/irs)  |
Also: Ideal Dungeon Level Explorer (/idle)". Bottom-CENTRE on
a 1240-wide window: the minimap tick occupies the leftmost
36px and the centred footer cannot reach it (S20 asserts the
anchor and the tick's clearance).

## No surface, by design — settings separators (SOP §12)

ITCH's panel has no settings sections — its settings live in
Titan's menus — so there is nothing to apply the titled-
separator shape to. No settings page was invented for it.

## Suite changes (S20) — and proof the rows can fail

The harness recorded nothing for fonts, text colours,
texcoords or vertical scroll, so the stubs were extended
minimally, in the stub-lesson shape (model the client's real
surface, never the code's wishes): Widget:SetFont records its
arguments and answers Harness.fontOK (default true) so the
Cinzel fallback row can flip it false and watch the title fall
back; SetTextColor/GetTextColor, SetTexCoord and
SetVerticalScroll/GetVerticalScroll record what they were
given; CreateFrame grants a ScrollBar child to
UIPanelScrollFrameTemplate frames, the field the addon code
drives (scroll.ScrollBar). S20 (81 checks) covers: banner
texcoords/anchors/sizes/texture for all three slices; title
font, size, colour, anchor and the fallback; subtitle text,
template, colour, anchor; tab and page-frame anchors; the
no-clip layout assertions above; footer text, template,
colour, anchor and tick clearance; the label tier assignments;
About gold wraps + cream body + published-only; What's New
two-tier with contents unchanged; scroll reset on both text
pages; scroll-child height and scrollbar show/hide by range;
the Titan category (object field, both inserts,
insert-only-if-absent, uncoupled guards, silence without
Titan) and the .toc X-Category absence.

Sabotage-verified before shipping, both files restored
byte-identical afterwards (md5s match the pre-sabotage
record) and the suite green again at 382/0:
- Coupling the category guards (an early return when the
  category global is absent) fails exactly one row: "S20
  locale insert lands without the global" (381 passed, 1
  failed).
- Forcing the scrollbar always shown fails exactly one row:
  "S20 scrollbar hidden when content fits" (381 passed, 1
  failed).

## Six-point self-check (2026-12-19)

1. Versions from the .toc: .toc Version is 1.0.9 (clean, no
   -T — unpublished addon); ITCH.VERSION reads it via
   GetAddOnMetadata; S14 asserts VERSION == "1.0.9" == the
   parsed .toc metadata, and the five current-version suite
   literals (window title — now "…Helper v1.0.9" in the SOP
   title form — update line, broker and minimap tooltips)
   rolled with it. PASS.
2. README status line reads "version 1.0.9"; CHANGELOG
   carries a 1.0.9 section whose words are the What's New
   entry's words. PASS.
3. Suite ran whole from its durable home (tests/run.lua in
   the codebase): 382 passed, 0 failed. PASS.
4. Build matches the settled record: the whole build is HQ's
   2026-12-19 brief, item for item, in the SOP's numbers and
   the twins'/IGOLD's constructions; the deliberate
   non-items (kit buttons, house X, frame/backdrop, What's
   New publish reset, settings separators) are recorded
   above with their reasons. PASS.
5. Open-items list matches reality: no open item changes
   standing in this build; the category item Thaxtin held on
   2026-12-18 ("not yet, no build yet") is built here because
   HQ's brief — his own rollout directive — put it in this
   build. PASS.
6. Non-shipping build carries the lean log: Log.lua untouched
   and still wired; no new anomaly paths were needed (the
   category inserts are silent-by-design guarded no-ops when
   Titan is absent, the same shape as the rest of Titan.lua).
   PASS.

## Fidelity note

No SCOPE-LEDGER.md line changes standing. L53's bar-display
settings are untouched — Titan.lua gained only the category
field and EnsureIdealCategory beside them — and the
middle-click residual rides the first live test exactly as
recorded at 1.0.7. The parked group (L44/L46/L50/L51) and
everything else stand as recorded.

## Not in this build

- Kit-button rebuild, house-X swap, frame/backdrop change —
  not in ITCH's 1.0.9 list in HQ's brief.
- Publishing (not asked, not done).

# ITCH 1.0.10 — House-kit tabs (2026-12-19)

An immediate HQ-ordered follow build to 1.0.9: ITCH's tabs
rebuilt in the house kit, whole — the one item 1.0.9's brief
expressly left out ("no kit-button rebuild") and HQ then
ordered on its own. Built against the Family Panel SOP
§§7–8 with IRS's Options.lua as the reference construction
(its MakeButton, its tab construction, its ShowTab
label-shade logic). Nothing else changes. Suite: 517 passed,
0 failed (was 382 at 1.0.9; new section S21, 132 checks, plus
the three S13 rows the new backdrop call sites earn, and the
eight current-version literals rolled). Luacheck (family
invocation, wow.luacheckrc): 0 errors on every changed file.
Warnings vs the 1.0.9 baseline: UI.lua 11 (unchanged),
Core.lua 23 (was 22; the +1 is the new What's New prose line
tripping the standing line-length warning), tests 121 with
no new warning from S21 (an early `bi` local shadowed an
upvalue and was renamed). Fengari syntax pass clean on the
changed files.

## The tabs (SOP §§7–8)

The four tab buttons (Talents | Legacy | What's New | About)
are no longer MakeButton/UIPanelButtonTemplate. A new
MakeTabButton builds them in IRS's shape: a
CreateFrame("Button", ..., "BackdropTemplate") wearing the
house backdrop — bgFile and edgeFile both
"Interface\Buttons\WHITE8X8", edgeSize 1, face colour
(0.23, 0.06, 0.05), border HOUSE_EDGE (0.85, 0.65, 0.25) —
with a GameFontNormal label (all-points, registered with
SetFontString, kept as b._label), the kit's highlight
texture (1, 0.85, 0.4, 0.16) and pushed texture
(0, 0, 0, 0.28). Sizes per SOP §8 for the four-tab fit:
104 wide × 24 high, pitch 110, the row still anchored
TOPLEFT (16, -68) as adopted in 1.0.9 (was: width 110,
pitch 114, height 20).

Selection is the SOP §8 pair, both halves, driven by
UI.ShowPage in place of the old SetEnabled: (a) the gold
underline — (104 − 4) × 2 at the tab's BOTTOM (0, 2), colour
(1, 0.82, 0.35, 1), created hidden and shown only on the
active tab (b._tabUnderline, IRS's field name); (b) label
contrast — active (1, 0.87, 0.60), inactive
(0.70, 0.64, 0.55), IRS's ShowTab shades verbatim. Every tab
stays clickable; clicking the active tab re-runs ShowPage
for the same page, a harmless no-op. Page switching is
otherwise unchanged.

One construction note: IRS routes its backdrop through a
HouseBackdrop helper; ITCH inlines the three backdrop calls
on the button local instead, because ITCH's S13 static scan
(the 1.0.0 crash discipline) fail-closes on any backdrop
receiver whose own creation it cannot see naming
BackdropTemplate. Same calls, same values — the scan's law
is the local law.

Scope boundary, per HQ's order: only the tab buttons change
construction. ITCH's other buttons (panel, popup and
guide-bar buttons) keep their current MakeButton
construction in this build; the close button and the
minimap tick are untouched.

## Suite and sabotage

S21 (132 checks) covers: per-tab template and backdrop
(files, edgeSize, face and border colours), size 104×24,
the pitch-110 anchors from (16, -68), the label (template,
registration, all-points, text), highlight/pushed colours,
the underline (size, anchor, colour), that every tab stays
enabled, the selection pair after ShowPage switches
(underline only on the active tab; bright vs dim labels),
and click behaviour — an inactive tab's click switches the
page and moves the pair; re-clicking the active tab is a
no-op. The harness gained recording stubs for the kit calls
it never modelled before (SetFontString/GetFontString,
SetHighlightTexture, SetPushedTexture, SetColorTexture,
SetShown) — they record what they are given, so the rows
above read the construction, not a swallow.

Sabotage-verified before shipping, UI.lua restored
byte-identical after each (md5 f2f7f33fad04cee95f7a4f45ec83341d
before and after) and the suite green again at 517/0:
- Forcing the underline shown on every tab fails exactly
  the 12 "S21 underline only on active" rows (505 passed,
  12 failed) and nothing else.
- Shading inactive labels (0.99, 0.64, 0.55) fails exactly
  the 12 "S21 inactive label dim" rows (505 passed,
  12 failed) and nothing else.

## Six-point self-check (2026-12-19)

1. Versions from the .toc: .toc Version is 1.0.10 (clean,
   no -T — unpublished addon); ITCH.VERSION reads it via
   GetAddOnMetadata; S14 asserts VERSION == "1.0.10" == the
   parsed .toc metadata, and the eight current-version
   suite literals rolled with it. PASS.
2. README status line reads "version 1.0.10"; CHANGELOG
   carries a 1.0.10 section whose words are the What's New
   entry's words. PASS.
3. Suite ran whole from its durable home (tests/run.lua in
   the codebase): 517 passed, 0 failed. PASS.
4. Build matches the settled record: the whole build is
   HQ's order — the tabs, whole, in the SOP's numbers and
   IRS's construction; the scope boundary (other buttons
   untouched) is recorded above. PASS.
5. Open-items list matches reality: no open item changes
   standing in this build; the tab rebuild was the one
   named non-item in 1.0.9's brief and HQ ordered it
   separately. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; the tab construction adds no
   anomaly paths (construction is unconditional, no guarded
   reads). PASS.

## Fidelity note

No SCOPE-LEDGER.md line changes standing. The tab row's
anchor (L-lines covering the window's settled layout) was
already the SOP anchor from 1.0.9; this build changes only
the buttons' construction and the selection marking, both
inside the settled "one window, four tabs" design. The
parked group (L44/L46/L50/L51) and everything else stand
as recorded.

## Not in this build

- House-kit rebuild of ITCH's other buttons — HQ's order
  names the tabs; the rest keep their construction until
  an order says otherwise.
- Publishing (not asked, not done).

# ITCH 1.0.11 — The read restart (2026-12-20)

Built to HQ's cleared brief after the first live test of the
1.0.x line failed on its headline job (2026-12-20: the Talents
page never loaded Thaxtin's build — "No build loaded", buttons
visibly dead — while Legacy loaded fine in the same session).
The construction source is the six-codebase plumbing study
(LIVE-READ-PLUMBING-STUDY-2026-12-20.md, section (c)): Lazy
Talents' read chain, FTM's timing/failure behaviour, Talents
Forever's labelled diagnostics, Adventurer's fresh-at-use
rescan. Suite: 561 passed, 0 failed (was 517 at 1.0.10; new
section S22, 41 checks, plus the S20 About rows updated and
three added). Luacheck (core API, wow.luacheckrc): 0 errors on
every file; warnings are the standing classes (Adapter 4 —
three pre-existing professions-global 113s + one 631 prose
line; UI.lua 14 — the +3 over the 1.0.10 baseline are the three
new About family lines tripping the same 631 line-length
warning the existing family lines trip; Core.lua 24 — the +1
is the new What's New prose line, the standing pattern).
Fengari syntax pass clean on all changed files.

## Item 1 — the read restart (Adapter.lua; class talents only)

FetchClassCatalog/FetchNode's discovery logic is REPLACED:
- CONFIG FIRST. config = C_ClassTalents.GetActiveConfigID;
  the tree list is C_Traits.GetConfigInfo(configID).treeIDs —
  the tree comes FROM the config, paired by construction. The
  old independent discovery (spec-group-1 combat config on one
  side, biggest class tree on the other, never cross-checked)
  is gone; GetTreeIDsByClassID survives only inside the
  last-resort fallback below.
- Fallbacks, each accepted only when it PAIRS: the ACTIVE spec
  group's combat config (GetActiveSpecGroup is asked — group 1
  is never hardcoded again), then GetConfigIDByTreeID per class
  tree (Legacy's always-paired route). A config that pairs to
  nothing is a named failure, not a silent empty.
- Every tree the config holds is read (Adventurer's shape);
  catalog.treeID stays treeIDs[1] for the existing consumers,
  catalog.treeIDs carries the list. The catalog contract
  downstream (nodes/entries/edges/committed ranks/groups) is
  UNCHANGED — Model/Summary/Guide/UI consume the same shape.
  Additions only: catalog.partial, catalog.skipped (itemised
  { nodeID=, reason= } entries), catalog.stagedChanges.
- Per node (FetchNode now returns node, or nil + reason):
  entry = node.activeEntry.entryID (the peers' consensus
  shape), flat activeEntryID as fallback; rank = currentRank,
  cross-checked against ranksPurchased with a disagreement
  logged by node ID; skips are counted and itemised by the
  caller — no silent skip remains on the read path.
- NO SIZE THRESHOLDS: both >= 20 gates (biggest-tree size,
  nodeOrder) are REMOVED (grep-verified absent). A read
  succeeds with one readable node; a partial read produces a
  catalog marked partial and renders (item 3's panel status
  says how many talents couldn't be read). Total failure is
  reserved for: no class, no config, no pairing, zero nodes.
- Staged changes: ConfigHasStagedChanges is checked; the
  currency read now passes excludeStagedChanges = true, and a
  staged state marks the catalog (the panel says ITCH is
  showing the committed build). DEVIATION from the 1.0.10
  read, named: the old currency call passed false.
- Naming/icons are OVERRIDE-FIRST everywhere FetchNode builds
  an entry (talents AND Legacy — the shared function): name =
  def.overrideName, else def.name, else C_Spell.GetSpellName,
  else GetSpellInfo's name; icon = def.overrideIcon, else
  GetSpellInfo's icon, else GetSpellTexture; an uncached spell
  gets a RequestLoadSpellData so a later refresh fills the
  icon in instead of baking the "?" in. (Lazy's header is the
  reason: on Forever the spell behind a talent can carry an
  older name/icon; the definition is what the game shows.)
- Secret guards upgraded to Lazy's Safe(): the Plain* gates
  now check BOTH predicates — issecretvalue and
  canaccessvalue == false — per value at the point of use.
- Triggering (UI.lua): a pre-read at PLAYER_LOGIN /
  PLAYER_ENTERING_WORLD, delayed 2 s through C_Timer (Lazy's
  login+3s / TF's +2s shape), cached per kind with a stamp;
  trait events (the peer-consensus set: TRAIT_CONFIG_UPDATED,
  TRAIT_NODE_CHANGED, TRAIT_TREE_CURRENCY_INFO_UPDATED,
  CHARACTER_POINTS_CHANGED, PLAYER_TALENT_UPDATE,
  PLAYER_LEVEL_UP, ACTIVE_COMBAT_CONFIG_CHANGED) bump the
  stamp — a stale pre-read is never served — and queue a
  coalesced live-panel reload. EnsurePageLoaded may take the
  fresh pre-read; the Live button and event reloads always
  re-run the full chain (a real retry, never the cached
  failure). COMBAT: a talent read asked for in combat defers
  to PLAYER_REGEN_ENABLED and the panel says so ("In combat —
  your build will load when combat ends."); the deferred
  pre-read + reload fire on REGEN. The old single-event hook
  in UI.Build (TRAIT_CONFIG_UPDATED, shown-and-loaded only —
  the latch that could never rescue a failed first load) is
  removed; its logic lives in the new readEvents frame.
  Legacy's FETCH is not restarted (its route was always
  paired and it worked live); it gains only the shared
  FetchNode's override-first display chain (item 5).

## Item 2 — labelled diagnostics (Adapter.lua)

A new callAPI wrapper (Talents Forever's Try contract) serves
the read path: an unavailable or errored call leaves a
diagnostic note NAMING the call and carrying the error text.
Every failure exit of FetchClassCatalog notes its exit ("no
class ID", "no config from…", "paired no tree", "empty tree
list", "zero readable nodes of N listed — first skip: node X
(reason)"), and a partial read notes its tally with the first
skip itemised. Optional spell-data lookups use a quiet variant
(absence is ordinary; an error still notes). No silent exits
remain on the read path. Notes record field/call names and
outcomes only, never values — the 1.0.3 rule stands.

## Item 3 — the status defect (UI.lua)

Panel:Refresh's no-build branch now paints statusLabel before
returning. The failure reason LoadLiveInto builds ("Couldn't
read your talents: <reason>") reaches the screen — S22 proves
the painted text IS the fetch's reason string, word for word.

## Item 4 — frame layering (UI.lua)

The main panel takes the twins' shipped construction, copied
from IRS (Options.lua, its Fault 3 fix): SetFrameStrata
("TOOLTIP") + SetFrameLevel(100). IRS's record is explicit
that DIALOG strata did NOT beat Forever's nameplates (the
fault in Thaxtin's 2026-12-20 screenshots: his and his pet's
nameplates across the panel); TOOLTIP at level 100 sits above
them, and GameTooltip still renders above the panel in
practice. CONSEQUENCE, named: the popup moved with it —
TOOLTIP strata, level 120 — because FULLSCREEN_DIALOG would
now sit UNDER the panel it belongs to.

## Item 5 — Legacy summary naming (Model.lua, Summary path)

Model.NodeName's fallback is "Unknown talent" — the raw-ID
fallback ("node " .. nodeID) is REMOVED, so no surface that
names a node (summary, guide bar, refusal reasons) can print
a bare numeric ID again. An uncatalogued Legacy perk now
renders "<its name> — effect not yet catalogued." when the
game gives a name, and "Unknown talent — effect not yet
catalogued." when it won't; only the EFFECT is ever marked
uncatalogued. The "?" icon investigation folded into item 1's
override-first icon route, which Legacy shares via FetchNode.

## Item 6 — About (UI.lua)

The family section now carries all FIVE published addons'
canonical lines, verbatim from about-tab-master.md, in master
order: IRS, IDLE, IMOB, IGOLD, IOPEN (IGOLD, IMOB and IOPEN
published 2026-12-20, joining IRS and IDLE — HQ's amendment
to the brief, which originally named IOPEN only). ITCH never
lists itself; IGROW/IGUI/IMAGE stay absent. S20's rows assert
all five gold-wrapped names present and the unpublished names
(and ITCH's own entry form) absent.

## Harness and fixtures (the gate-critical part)

The harness can now express tonight's world — the study's
harness note made this a build item, not a nicety:
- RegisterEvent RECORDS registrations and Harness.FireEvent
  DELIVERS events to registered frames' OnEvent scripts (the
  old no-op stub made timing/readiness unexercisable);
  C_Timer.After queues and Harness.FlushTimers runs the
  queue; InCombatLockdown reads Harness.inCombat;
  canaccessvalue is modelled (false for secret-marked values).
- Fixtures: the Warlock and Secret clients gained GetConfigInfo
  (config 77 pairs to tree 1116), GetActiveSpecGroup and
  ConfigHasStagedChanges; the Warlock client's C_Spell gained
  GetSpellName/GetSpellInfo/RequestLoadSpellData over a spell
  map. The Secret client deliberately keeps GetSpellTexture
  only — its sealed name exists in def.name alone, so the new
  chain must still come back nameless there (and does: S14's
  secret rows pass unchanged).
- NEW InstallMismatchClient: tonight's shape — no active
  config, group 1's combat config (88) paired to an empty
  tree with node reads under it returning nil, the ACTIVE
  group (2) paired to the real tree. NEW InstallNilClient:
  every trait call returns nil.
- S22 (41 checks): the mismatch world loads fully (config 77,
  tree from the config, 52 nodes, the real 11/15/0 split);
  the nil world fails with a plain reason, a log note naming
  the exit, and the reason PAINTED on the panel (fresh
  instance — the main instance's page latched in S11); a
  3-node partial read renders 49/52, marked partial, skips
  itemised, panel status saying so; combat defers and
  PLAYER_REGEN_ENABLED lands the deferred pre-read; the login
  pre-read (fired + flushed through the harness) serves the
  first open even after the client breaks, while a fresh
  fetch in the same world honestly fails and paints; a trait
  event invalidates the pre-read; the frame strata/level
  rows; the Legacy nameless-perk rows (named, not numbered;
  no "node <digits>" anywhere in the summary); override
  name/icon winning on the talent side.

## Sabotage evidence (both restored byte-identical, suite
green again at 561/0; md5s match the pre-sabotage record —
Adapter.lua 665bee7f6dff059171684bc96fee2922, UI.lua
117a06faa6fe6eb5c5ba87d2e3359117)

- Pairing sabotage: the fallback's GetActiveSpecGroup result
  replaced with a hardcoded 1 (the 1.0.10 shape) → exactly
  ONE failure: "S22 mismatch world: catalog returned — the
  game returned no readable talents for your current setup"
  (555 passed, 1 failed). The sabotaged code reproduces
  tonight's total failure in the fixture world; the restored
  code loads it whole.
- Status-paint sabotage: the statusLabel:SetText line removed
  from Refresh's no-build branch → exactly TWO failures, the
  two "painted" rows (559 passed, 2 failed), the painted
  text empty — the 2026-12-20 silence, reproduced and
  re-fixed.

## Six-point self-check (2026-12-20)

1. Versions from the .toc: .toc Version is 1.0.11 (clean, no
   -T — unpublished addon); ITCH.VERSION reads it via
   GetAddOnMetadata; S14 asserts VERSION == "1.0.11" == the
   parsed .toc metadata, and the current-version literals
   (window title, update line, broker + minimap tooltips,
   S20 title/About/What's New) rolled with it. PASS.
2. README status line reads "version 1.0.11"; CHANGELOG
   carries a 1.0.11 section whose words are the What's New
   entry's words (one paragraph = the entry's one line).
   PASS.
3. Suite ran whole from its durable home (tests/run.lua in
   the codebase): 561 passed, 0 failed. PASS.
4. Build matches the settled record: the whole build is the
   HQ-cleared brief's six items (item 6 as amended by HQ to
   the five published lines), in the study's constructions.
   Deviations named in place: the currency read's
   excludeStagedChanges flip (item 1), the popup's strata
   move (item 4, forced by the panel's), the NodeName fix at
   the shared root rather than in Summary alone (item 5).
   PASS.
5. Open-items list matches reality: L04 is re-founded by
   this build (fidelity note below); GAP 2/3/4, the parked
   group and the owed live test stand as recorded — the
   live test is now this build's to pass. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; the restarted read notes
   through it more precisely than the path it replaced
   (labelled calls and exits, item 2). PASS.

## Fidelity note (against SCOPE-LEDGER.md)

- L04 — RE-FOUNDED on this build, as the reconciliation
  directed: the settled intent (the Live button / live source
  loads the player's real build) stands; the implementation
  is the restarted read. Its live proof is Thaxtin's next
  open of the Talents page — desk-green is not claimed as
  more than desk-green.
- L18 — its settled honesty rules are unchanged; their
  implementation takes the new naming chain (item 5), which
  is what the rules always intended (an uncatalogued effect
  NAMED as such, the name never an ID).
- L02/L14/L19/L20/L26 — desk-delivered, live-unproven, as
  the reconciliation marked them; this build changes none of
  their standings — it exists so their live test can pass.
- L33/L34 — staging settled and held: NO write calls
  anywhere in this build (grep-verified: PurchaseRank,
  CommitConfig, RollbackConfig, RefundRank, SetSelection,
  LoadConfig all absent from the payload). The write path
  follows as its own gated build on the APPLY-PATH study.
- No other ledger line changes standing; the parked group
  (L44/L46/L50/L51) is untouched.

## Not in this build

- Apply / any write path (see L33/L34 above).
- Legacy's fetch route (not restarted — item 1's note).
- The FTM double-read (the study listed it under the
  redesign's stability point; the cleared brief's item list
  does not carry it, and the partial-render + itemised-skip
  machinery covers the same ground observably — recorded
  here so the omission is a decision, not a drift).
- Publishing (not asked, not done).

# ITCH 1.0.12 — The cleanup build (2026-12-20)

Built from Thaxtin's live pass on 1.0.11 the same night. The
read restart PASSED live — his build loaded whole (30 points,
Affliction 14 / Demonology 16 / Destruction 0, sandbox matched,
compare clean) — and what failed was presentation, in his words
"very messy... clean it up and make it readable now." Five
items, all his, fixed in this build. Suite: 624 passed, 0 failed
(was 561 at 1.0.11; new section S23, 63 checks). Luacheck (core
API, wow.luacheckrc): 0 errors on every file; UI.lua warnings
hold the 1.0.11 baseline of 14 (same classes — 631 line-length
on the standing prose lines, unused arguments; the one new
"unused loop variable" reading is the restructured layout
pass's group variable, unused before and after). Fengari
syntax pass clean on all changed files.

## Item 1 — tooltips behind the panel (UI.lua)

1.0.11 put the panel at TOOLTIP strata / level 100 (IRS's
construction, against nameplates) and ITCH's node tooltips —
GameTooltip, SetOwner + Show — rendered UNDER it, both trees.
The twins were studied first, on disk: IRS's panel wears the
same TOOLTIP/100, but IRS never shows GameTooltip over it —
anything IRS draws over its panel is its own frame at panel
level +100/+110 (Options.lua menus at 200/210); IDLE's panel
rows use IDLE's own hover frame, and its only GameTooltip is
the minimap button's. So the proven family route is the
offset, and ITCH takes it: UI.RaiseGameTooltip saves
GameTooltip's frame level/strata and raises it to the main
panel's level + 100 (IRS's menu level, 200) in TOOLTIP strata
while a node tooltip is shown; UI.HideGameTooltip hides it and
restores the saved pair. The false 1.0.11 comment ("renders
above the panel in practice") is corrected in place.

## Item 2 — summary overlaps the tree; tree spills (UI.lua)

Root cause, measured from the 2026-12-12 capture: the layout
used fixed 52x58 cells, but the real Warlock tree needs 11
columns x 7 rows (602px wide, 422px tall) against a 582x246
region — tiles painted across the summary, and the bottom rows
ran past the panel's bottom border, cut off at the edge.
RenderTree now scales its cells DOWN to the region: the
widest axis sets cellW, the tallest sets cellH, tiles centre
in their cells, and the rank text rides the tile's foot (the
game's own talent-frame shape) so a row costs the tile plus a
gap instead of the tile plus a label line. Live shapes on the
bench: Warlock renders at cellW 51 / cellH 41 / tile 33;
Legacy at 46 / 48 / 36; every tile inside its region and its
panel, asserted pairwise in S23.

## Item 3 — panes pushed up (UI.lua)

The pages carried 58px of dead headroom above the guide bar
while the panels starved. The guide bar moves to the page top
(-4), the panels start under it (-76) and end at the same
bottom edge as before, PANEL_H grows 448 -> 500, and inside
the panel the tree region takes the room (TREE_H 246 -> 304,
SUM_H 84 -> 72, summary still ~6 lines and scrollable). Page
bottom geometry (compare label/box, footer clearance) is
unchanged; S20's inside-page and footer-zone rows hold.

## Item 4 — Legacy middle icons overlap (UI.lua + fixtures)

Same root as item 2, other axis: the real Legacy set is three
sparse 4x4 trees (capture posX 2400/3300/4200/5100, posY
850/1750/2650/3550) = 12 columns = 654px at fixed cells
against the 582px region. The third tree's last column drew
72px past the seam OVER the neighbouring panel's first column
— the overlap in the screenshot (colliding "0/ 0/5" rank
labels at the seam). The fit math closes it (cellW 46), and
the bench now carries the capture's own shape:
F.InstallLegacyCaptureClient (real node IDs, cells, rank
distribution [1,1,1,2,2,3,5,5,5]; 110298 at its captured
maxRank 5; 110301 at its live committed rank 3). S23 asserts
all 27 tiles inside region and panel, pairwise non-overlap,
and a dedicated no-tile-crosses-the-seam row.

## Item 5 — left-panel Clear dead, both tabs (UI.lua)

The Clear handler gated on IsEditable() — build.source ~=
"live" — which the LEFT panel (the live build's home) never
satisfies, so its Clear silently did nothing on both tabs
while the right panel's worked; Undo worked because it was
never gated. Clear empties the PANEL, not the game's build,
so the gate was the wrong tool: the handler now clears any
loaded panel (PushUndo first, so Undo restores what was
cleared — live build included, source intact). Editing the
live build in place stays refused in OnTileClick, untouched.
S23 exercises Clear on all four panel/tab combinations plus
the undo-restore.

## Sabotage evidence (all restored byte-identical; UI.lua md5
4249af618bae533ea87620ee2a5372d1 before and after)

- Tooltip raise call removed from TileTooltip -> exactly the
  2 raise rows fail (620/2): "tooltip 7 vs panel 100".
- The old IsEditable gate restored on Clear -> exactly the
  two left-panel Clear rows fail (616/6: points-after, source,
  status, x2 panels) — Thaxtin's live symptom, reproduced.
- The fit disabled (cells forced to base 52x48) -> the
  containment rows fail on both trees and both panels, plus
  the Legacy seam row (617/7) — the 1.0.11 spill, reproduced.
Restored after each; final run 624 passed, 0 failed.

## Six-point self-check (2026-12-20)

1. Versions from the .toc: .toc Version is 1.0.12 (clean, no
   -T — ITCH is unpublished); the in-code version reads from
   GetAddOnMetadata; S14 asserts VERSION == "1.0.12" == the
   parsed .toc value, and the rolled literals (window title,
   What's New line, About heading, broker/minimap tooltips)
   all read 1.0.12. PASS.
2. README status line reads "version 1.0.12"; CHANGELOG
   carries a 1.0.12 section whose words are the What's New
   1.0.12 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded durable home
   (~/workspace/addons/itch-v2, lua tests/run.lua): 624 passed,
   0 failed. PASS.
4. Build matches the cleared brief item-for-item (the five
   items above, nothing else). Named deviations: the rank
   text's move onto the tile's foot (a position change inside
   items 2/3's layout scope — the fit math is built on it, and
   it is the game's own talent-frame shape); CELL_H's base
   58 -> 48 follows from it. The tooltip raise uses IRS's
   +100 offset verbatim rather than a new number. PASS.
5. Open items match reality: the presentation fixes' live
   proof rides Thaxtin's next pull of 1.0.12; the parked group
   and the write-path staging are untouched and stand as
   recorded. PASS.
6. Non-shipping build carries the lean log: Log.lua untouched
   and still wired; this build adds no logging and removes
   none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

No ledger line changes standing. L04's re-founded read is
untouched — 1.0.11 proved it live the same night (Thaxtin's
Talents page, his build on it, from his own screenshots).
This build changes only how the loaded build is PRESENTED
(layout, tooltip layering, one button's gating) — the read,
the model, the summary's words and the guide are exactly
1.0.11's. L33/L34 staging held (no write calls; grep-verified
absent from the payload, as before).

## Not in this build

- Apply / any write path (staging settled — follows as its
  own gated build).
- The standing polish list (final footer form + width row,
  minimap right-click menu, DEFAULTS.md sync) — rides the
  follow build, as declared at the 1.0.11 gate. (Panel height
  448 -> 450 from that list is overtaken: the panel is 500
  now, on item 3's direction.)
- Publishing (not asked, not done).

# ITCH 1.0.13 — Summary line icons + compare heading fix (2026-12-20)

Stacked on 1.0.12 (d3998b6, HQ gate-cleared). One feature,
Thaxtin's direct direction from his live pass on 1.0.12 — "to
make this more readable and to understand lets put each icon(s)
of talent to the left of each summary line" — plus one appended
item caught at the parent desk from his live screenshot. Suite:
655 passed, 0 failed (was 624 at 1.0.12; new section S24, 31
checks). Luacheck (core API, wow.luacheckrc): 0 errors on all
17 files; Summary.lua clean; UI.lua warnings hold the 1.0.12
baseline of 14 (same classes). The one new warning overall is
in tests/run.lua (a shadowing upvalue, the class S23 already
carries).

## Item 1 — an icon at the left of every summary line (Summary.lua, UI.lua)

Every summary line that describes a talent now carries that
talent's icon at its left, as an inline texture escape in the
DISPLAY text — both tabs (the summary builder is shared). The
mapping line -> node never went missing: BuildLines already
resolved the picked entry for every line, and the entry's icon
is the one the Adapter resolved override-first at fetch time
(1.0.11's chain). What was missing was the carriage, now
restored in the record: each line record gains `icons`, the
list of its source talents' icons (one today — BuildLines
never merges talents into a line, the settled honesty rule —
in the order the talents stand behind the line).

- Summary.DisplayText(line) is the one rendering: each
  readable icon becomes |T<icon>:12:12|t, space-joined, then
  a space, then the words. The trailing space is the wrap
  point — the icons stay on the line's first row and the words
  wrap after them, never stranding an icon on a row of its own.
- The size is matched to the summary font: 12, GameFontNormal's
  nominal size (the summary box's font, UI.MakeScrollText).
  Matching it keeps the rendered line height — and with it
  SetScrollText's sizing (the scroll child is sized from the
  text's own GetStringHeight) — exactly what it was without
  icons: the texture never grows a line, so the summary cannot
  creep over the tree (S23's disjointness rows re-asserted with
  icons rendered, S24 (d)).
- line.text stays the PLAIN words. The diff compares text (a
  rank change must land in "changed", not gain+loss), the tile
  tooltip reads line.text, and the compare block renders its
  own lines — all untouched. Icons exist only where a line is
  displayed as a summary: Summary.BuildText and
  Panel:RefreshSummary (which now searches the plain words,
  never the icon markup, so a search can't light up lines by
  their texture's name).
- The icon comes from game node/entry data, never the effect
  catalogue: an uncatalogued talent's line (and a partial's)
  carries its icon exactly like a catalogued one's — pinned on
  both kinds in S24 (synthetic MAGE for talents, Bartering and
  Well Rested for Legacy).
- An icon that cannot be read renders NO markup at all: the
  value must be a file ID (number > 0) or a texture path
  (non-empty string carrying neither of the escape's
  delimiters, | or :) — anything else is dropped and the line
  stands as it did before 1.0.13, never a broken texture
  escape or a placeholder box. S24 (e) pins all three shapes:
  missing icon -> plain line; corrupt value -> plain line, no
  trace in the text; numeric file ID -> renders.

## Item 2 (appended) — the Compare heading's position words (UI.lua)

Caught at the parent desk from Thaxtin's live screenshot on
1.0.12, verified magnified: his panels held Sandbox on the LEFT
and Live on the RIGHT (left cleared, Live loaded right), and
the heading still read "Compare — sandbox (right) against live
(left)". The comparison substance was correct; only the
(left)/(right) words were backwards — the text was baked in at
page build, an assumption wearing a heading's clothes.

- UI.RefreshCompare now derives the heading at render time
  from what each panel actually holds: "Compare — <right
  build's source> (right) against <left build's source>
  (left)". BuildPanelPage creates the label in the
  position-only form ("Compare — right panel against left
  panel"), which is also the fallback whenever a panel is
  empty — true in every state, and the form the Legacy page
  already wore.
- Heading-text correctness only: the compare block's lines,
  order and words are untouched, and the compare block does
  NOT get summary icons in this build (a separate ask Thaxtin
  hasn't made).
- S24 pins all three states: the usual arrangement (live
  left, sandbox right) deriving the familiar text; Thaxtin's
  swapped arrangement deriving "live (right) against sandbox
  (left)"; and the empty-panel fallback.

## Sabotage evidence (each restored byte-identical; suite green again)

- DisplayText's prefix dropped (returns line.text) -> exactly
  the 7 icon-carrying rows fail (645/7): S24 (a) "every display
  line opens with its talent's icon", both uncatalogued rows,
  the catalogued Legacy row, the multi-talent row, the panel
  prefix row, and the numeric-fileID row. Summary.lua md5
  6f7123f94a8250b2b2cc48c929bacced before and after.
- The heading derivation frozen at the static fallback text ->
  exactly the 2 arrangement rows fail (653/2): the usual and
  the swapped. UI.lua md5 104fd24380e3e8441d4a7218d065f2d9
  before and after.
Restored after each; final run 655 passed, 0 failed.

## Six-point self-check (2026-12-20)

1. Versions from the .toc: .toc Version is 1.0.13 (clean, no
   -T — ITCH is unpublished); the in-code version reads from
   GetAddOnMetadata; S14 asserts VERSION == "1.0.13" == the
   parsed .toc value, and the rolled literals (window title,
   What's New line, About heading, broker/minimap tooltips)
   all read 1.0.13. PASS.
2. README status line reads "version 1.0.13"; CHANGELOG
   carries a 1.0.13 section whose words are the What's New
   1.0.13 entry's, verbatim (both lines). PASS.
3. Regression suite ran whole, from its recorded durable home
   (~/workspace/addons/itch-v2, lua tests/run.lua): 655 passed,
   0 failed. PASS.
4. Build matches the brief item-for-item: the icon feature as
   specified (inline texture route, picked entry's icon,
   unreadable icon -> no markup), the appended heading fix,
   and nothing else — the Compare block's lines untouched, no
   icons there. Named deviation: none. The search-haystack
   narrowing (plain words, not display markup) rides inside
   item 1's RefreshSummary change and is recorded there. PASS.
5. Open items match reality: this build's live proof rides
   Thaxtin's next pull of 1.0.13; the parked group and the
   write-path staging are untouched and stand as recorded. PASS.
6. Non-shipping build carries the lean log: Log.lua untouched
   and still wired; this build adds no logging and removes
   none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

No ledger line changes standing. The read (1.0.11, live-proven)
and the model are untouched; this build changes how the summary
is DISPLAYED (an icon at each talent line's left) and corrects
one heading's words. L33/L34 staging held (no write calls;
grep-verified absent from the payload, as before).

## Not in this build

- Icons in the Compare block (a separate ask, not yet made).
- Apply / any write path (staging settled — follows as its
  own gated build).
- The standing polish list (final footer form + width row,
  minimap right-click menu) — rides the follow build, as
  declared at the 1.0.11 gate. (DEFAULTS.md sync rode 1.0.11.)
- Publishing (not asked, not done).

# ITCH 1.0.14 — ITCH's own node tooltip frame (2026-12-20)

Stacked on 1.0.13 (3e56174, HQ gate-cleared). One fix, from
Thaxtin's live pass on 1.0.12/1.0.13: "tooltips still behind
the panel as well." The 1.0.12 GameTooltip raise did not hold
live — the client re-levels GameTooltip when it shows — so this
build stops fighting the game's tooltip and adopts the family's
proven construction whole. Suite: 678 passed, 0 failed (was 655
at 1.0.13; S23's seven raise rows retired to S25, new section
S25 carries 27 rows, and S13's static scan gained 3 rows over
the new construction's backdrop calls — arithmetic in full
below). Luacheck (family invocation, wow.luacheckrc): 0 errors
on all 17 files; UI.lua holds its 1.0.12/1.0.13 baseline of 14
warnings exactly; the tree total is 304 warnings (was 300),
the deltas being the new What's New prose line's line-length
class in Core.lua and S25's tripwire-write and shadowing
classes in tests/run.lua.

## The fault, and the stub lesson it teaches

1.0.12's raise was bench-proven and live-wrong. The harness's
GameTooltip stub modelled the frame level as sticky: it kept
whatever the code last set, so the suite watched the raise hold
for exactly as long as the stub said it would. The real client
re-levels GameTooltip when it shows; the raise was undone by
the show itself. A stub that models the code's assumption
instead of the client's behaviour certifies the assumption —
the family's standing lesson, relearned on this desk.

What the harness models instead, from this build: GameTooltip
remains stubbed only for the surfaces that legitimately use it
(the minimap button's tooltip, S14). The tooltip-layer rows no
longer assert anything about it — S25 wraps its methods
(SetOwner, AddLine, Show, Hide, SetFrameLevel, SetFrameStrata)
in a tripwire for the section's whole run, and any touch during
a node hover fails the suite. The level/strata readback the
1.0.12 harness added now certifies ITCH's OWN tooltip frame —
an ordinary frame whose level the client does not manage, so a
sticky level is the client's real behaviour for it. Both
harness comments (the readback note and the GameTooltip note)
were rewritten to say exactly this, so the next reader is not
certified the same assumption twice.

## What was removed

UI.RaiseGameTooltip, UI.HideGameTooltip, the UI._tipSaved state,
and every call site (the tile OnEnter's raise and the OnLeave
restore). Gate-condition grep over the shipped payload
(*.lua in the addon root) for RaiseGameTooltip / HideGameTooltip
/ _tipSaved: no matches. The frame-layering comment in UI.Build
that pointed at the raise was rewritten to point at the new
construction.

## The new construction (UI.lua, beside RenderTree)

ITCH draws its own node tooltip, on IRS's construction: IRS
never shows GameTooltip over its panel either — its menus are
its own BackdropTemplate frames at panel level + 100 with an
opaque WHITE8X8 underlay one level below (Options.lua: panel
TOOLTIP/100, menu 200, underlay 199; the DialogBox background
textures carry baked-in alpha on this client, so the textured
backdrop alone is never fully opaque), and IDLE's rows use its
own hover frame the same way. ITCH's version:

- A BackdropTemplate frame (DialogBox background + border, the
  panel's own backdrop), parented to UIParent, in the main
  panel's strata at panel level + 100, built lazily on first
  hover. An opaque WHITE8X8 underlay (0.02 black) at panel
  level + 99 rides SetAllPoints on it, shown and hidden in
  lockstep.
- SetClampedToScreen(true) — the client's own screen clamp —
  and EnableMouse(false) on both frames, so drifting onto the
  tooltip can never fire the tile's leave and flicker.
- Anchored beside the hovered tile: a left panel's tooltip
  opens to the tile's right, a right panel's to its left, so
  it never covers the tile it describes and never leaves the
  window.
- Shown on tile enter, hidden on tile leave (UI.HideNodeTip,
  the tiles' OnLeave). One construction serves both tabs —
  talent tiles and Legacy tiles share the tile/tooltip path in
  RenderTree, and S25 hovers both.

The CONTENT is unchanged — exactly what TileTooltip composed
for GameTooltip: the talent's name (now in the family's
landmark gold, GOLD, the tier the brief names for it), the
"Rank n/m" line (1, 1, 1), the node's own summary lines from
the panel's build at rank > 0 (0.9 grey-cream, as before), and
on an editable panel the click hints (0.7 grey), including the
choice-switch hint on a multi-entry node. Same words, same
order, same colours; only the canvas changed — FontStrings on
our own frame instead of GameTooltip:AddLine. Lines are pooled
FontStrings laid out at GameFontNormal, wrapped at the frame's
240px text width, the frame sized from their rendered heights
(the same GetStringHeight sizing the scroll text uses).

## Bench (new section S25, 27 rows)

- (a) Content: hovering a ranked live tile shows the frame
  whose lines are the picked entry's name, the "Rank n/m" line,
  and exactly the lines Summary.BuildLines composes for that
  node alone (count and text compared against the builder);
  the name line's colour is asserted landmark gold.
- (b) Layering: the frame's strata equals the panel's and its
  level is the panel's + 100; the underlay sits at + 99; the
  frame records SetClampedToScreen(true).
- (c) Leaving the tile hides frame and underlay.
- (d) The GameTooltip tripwire, verdict read after every hover
  in the section (talents left, talents right, the synthetic
  choice node, Legacy): never touched.
- (e) Hint variants: the live panel shows no click hints; the
  sandbox panel shows the click hint and no choice hint on a
  single-entry node; the synthetic catalog's two-entry Choice
  node, rendered into the sandbox panel, shows the switch hint
  and names the picked entry ("Choice Fire").
- The Legacy hover pins the shared path: the same frame, the
  perk's name first.
- S23's seven raise rows were removed with the mechanism they
  pinned (its header now points here); the rest of S23
  (geometry, seam, Clear, push-up) is untouched. Row arithmetic
  for the suite total: 655 - 7 (retired) + 27 (S25) + 3 (S13's
  static scan over the new construction's SetBackdrop /
  SetBackdropColor calls, each asserted on a BackdropTemplate
  frame) = 678.

## Sabotage evidence (restored byte-identical; suite green again)

- The + 100 offset dropped (tip:SetFrameLevel(base)) -> exactly
  1 failure (677/1): "S25 tooltip level is the panel + 100 —
  got 100, want 200". UI.lua md5 69451c3eb45f62fdc9c4f47a149c1ef2
  before and after the restore; final run 678 passed, 0 failed.

## Six-point self-check (2026-12-20)

1. Versions from the .toc: .toc Version is 1.0.14 (clean, no
   -T — ITCH is unpublished); the in-code version reads from
   GetAddOnMetadata; S14 asserts VERSION == "1.0.14" == the
   parsed .toc value, and the rolled literals (window title,
   What's New line, About heading, broker/minimap tooltips)
   all read 1.0.14. PASS.
2. README status line reads "version 1.0.14"; CHANGELOG carries
   a 1.0.14 section whose words are the What's New 1.0.14
   entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded durable home
   (~/workspace/addons/itch-v2, lua tests/run.lua): 678 passed,
   0 failed. Luacheck 0 errors on all 17 files. PASS.
4. Build matches the brief item-for-item: the raise/restore
   removed whole (grep-verified), ITCH's own tooltip frame on
   IRS's construction with the content unchanged, both tabs on
   the shared path, and nothing else — Adapter.lua and
   Model.lua untouched (the push's change list shows it),
   Summary / Compare / guide untouched. Named deviation: none.
   PASS.
5. Open items match reality: this build's live proof rides
   Thaxtin's next pull of 1.0.14; the write-path staging and
   the redesign conversation (middle-column diff, window
   rebuild, guide wording) are the parent desk's open work,
   untouched and standing as recorded. PASS.
6. Non-shipping build carries the lean log: Log.lua untouched
   and still wired; this build adds no logging and removes
   none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

No ledger line changes standing. The 1.0.11 read — live-proven
and untouched again in this build — stands byte-for-byte; this
build changes only how a node's tooltip is DRAWN (ITCH's own
frame instead of the game's), with its content, words and
colours as composed since 1.0.0. L33/L34 staging held (no
write calls anywhere in the payload, as before).

## Not in this build

- The middle-column diff, the window rebuild, and the Guide /
  Auto plain-words pass — the redesign conversation Thaxtin
  opened on the same live pass; design work, not this fix.
- Apply / any write path (staging settled — follows as its
  own gated build).
- Icons in the Compare block (a separate ask, not yet made).
- Publishing (not asked, not done).

# ITCH 1.0.15 — the tooltip re-asserts over the panel on every hover (2026-12-20)

Stacked on 1.0.14 (c93d2d7, HQ gate-cleared). One fix, from
Thaxtin's live pass on 1.0.14: "tooltips still behind pane."
1.0.14's own tooltip frame is the right construction, but its
layering was measured once and cached — and the panel does not
stay where it was measured. This build makes the hover
re-assert the layering from the panel's current values on
every enter. Suite: 679 passed, 0 failed (was 678 at 1.0.14;
the delta is exactly one new S25 row — the row the last two
builds lacked, below). Luacheck (family invocation,
wow.luacheckrc): 0 errors on all 17 files; UI.lua holds its
14-warning baseline exactly; the tree total is 305 warnings
(was 304), the delta being the new What's New prose line's
line-length class in Core.lua — the same class every What's
New entry carries.

## The diagnosis

1.0.14's BuildNodeTip read UI.frame's strata and level when
the tooltip frame was first built and set the tooltip at
panel + 100 / underlay at + 99 against THOSE values. Live,
the client raises the panel inside its strata through
ordinary clicking and dragging — the panel's level climbs —
while the tooltip's frozen offset does not move. The panel
climbed past + 100 and the tooltip went behind it again. A
relative offset is only as good as the moment it was
measured; this one was measured once, at first hover, and
trusted forever.

The bench could not see it for the mirror-image reason it
missed 1.0.12's fault: nothing in the harness ever MOVED the
panel after the tooltip was built, so the stale offset and
the fresh one were the same number in every run. The fix is
therefore two halves — the code re-asserts, and the bench
now models the move (Harness.RaiseWindow, and the new S25
row) — because a fix whose failure mode the bench cannot
reproduce is a hope, not a repair.

## The fix (UI.lua, TileTooltip's hover handler only)

Before the show, on EVERY tile enter without exception, the
handler re-reads the panel as it stands at that moment:

    local base = UI.frame and UI.frame:GetFrameLevel() or 100
    local strata = UI.frame and UI.frame:GetFrameStrata() or "TOOLTIP"
    tip:SetFrameStrata(strata)
    tip:SetFrameLevel(base + 100)
    nodeTipUnderlay:SetFrameStrata(strata)
    nodeTipUnderlay:SetFrameLevel(base + 99)

then shows the underlay and the tooltip in lockstep, as
before. BuildNodeTip's build-time settings remain only as
initial values; the header comment at the construction now
says so, and names the re-assert as the mechanism. Nothing
else changes: the content, the anchoring (left panel opens
right, right panel opens left), the clamp, the mouse-off
frames, and the hide-on-leave are all 1.0.14's. GameTooltip
is never touched — the S25 tripwire stands and stayed silent.

## Bench (one new row in S25; harness gained RaiseWindow)

- Harness.RaiseWindow(frame, by): models the client raising
  a window inside its strata — the panel's stored level
  climbs while a dependent frame built earlier keeps its
  own. Documented in the harness beside the level readback,
  with the 1.0.14 failure named as the reason it exists.
- The new S25 row: after the section's first hover (tooltip
  built and shown once against the panel's then-current
  level), the test raises the panel by 40 and moves it to
  the DIALOG strata, hovers the same tile again, and
  asserts the tooltip lands on the NEW values — strata
  DIALOG, level raised + 100, underlay DIALOG at raised +
  99. The panel's original level/strata are restored after.
  All 27 existing S25 rows stay green; suite total 679.

## Sabotage evidence (restored byte-identical; suite green again)

- The hover re-assert removed (the six lines above deleted
  from the handler) -> exactly 1 failure (678/1): "S25
  tooltip re-asserts over a raised panel (1.0.15) — tip
  TOOLTIP/200, underlay TOOLTIP/199; want DIALOG/240,
  DIALOG/239" — the sabotaged run reproduces the live fault
  in miniature: the tooltip keeps its build-time values
  while the panel stands somewhere else. UI.lua md5
  63406b79c2434bc8e58549494eb307d5 before the sabotage and
  after the restore; final run 679 passed, 0 failed.

## Six-point self-check (2026-12-20)

1. Versions from the .toc: .toc Version is 1.0.15 (clean, no
   -T — ITCH is unpublished); the in-code version reads from
   GetAddOnMetadata; S14 asserts VERSION == "1.0.15" == the
   parsed .toc value, and the rolled literals (window title,
   What's New line, About heading, broker/minimap tooltips)
   all read 1.0.15. PASS.
2. README status line reads "version 1.0.15"; CHANGELOG
   carries a 1.0.15 section whose words are the What's New
   1.0.15 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded durable
   home (~/workspace/addons/itch-v2, lua tests/run.lua): 679
   passed, 0 failed. Luacheck 0 errors on all 17 files.
   PASS.
4. Build matches the brief item-for-item: the hover
   re-assert (strata + level, tip + 100 / underlay + 99,
   read from the panel at hover time, every enter), the new
   bench row modelling the panel's move, the sabotage
   evidence, and nothing else — Adapter.lua and Model.lua
   untouched (byte-identical to 1.0.14's push), Summary /
   Compare / guide untouched, no write calls anywhere.
   Named deviation: none. PASS.
5. Open items match reality: this build's live proof rides
   Thaxtin's next pull of 1.0.15 — his hover is the judge
   for the third time on this fault, and the desk does not
   call it closed until he sees it. The write-path staging
   and the redesign conversation stand as recorded. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no logging
   and removes none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

No ledger line changes standing. The 1.0.11 read — live-proven
and untouched again in this build — stands byte-for-byte;
this build changes only WHEN the tooltip's layering is read
(every hover, from the panel's current values) — not what
the tooltip is, says, or where it opens. L33/L34 staging
held (no write calls anywhere in the payload, as before).

## Not in this build

- The middle-column diff, the window rebuild, and the Guide /
  Auto plain-words pass — the redesign conversation, briefed
  to HQ separately before any building.
- Apply / any write path (staging settled — follows as its
  own gated build).
- Icons in the Compare block (a separate ask, not yet made).
- Publishing (not asked, not done).

# ITCH 1.0.16 — the tooltip joins the panel's own layer stack (2026-12-20)

Stacked on 1.0.15 (19f133d, HQ gate-cleared). One fix, from
Thaxtin's live pass on 1.0.15: "tooltips still behind panel"
— the fourth report on this surface. This build does not
theorise: the Lab's draw-order probe measured the client
live on 1.0.15 and settled the mechanism (below), and the
fix is the construction the probe's evidence supports.
Suite: 685 passed, 0 failed (was 679 at 1.0.15; the delta
is the S25 layering rows re-based on parentage: −2 rows
whose premises are disproven, +8 rows on the proven
mechanism). Luacheck (family invocation, wow.luacheckrc):
0 errors on all 17 files; UI.lua holds its 14-warning
baseline exactly; the tree total is 306 warnings (was
305), the delta being the new What's New prose line's
line-length class in Core.lua — the same class every
What's New entry carries.

## The evidence (the Lab's probe, not desk theory)

IPROBE's itch.draworder module, run live by Thaxtin on
ITCH 1.0.15 exactly as it stood (FINDINGS-2026-12-20-
itch-draworder.md; arrival 2026-12-20-0303):

- The panel (ITCHMainFrame) read strata TOOLTIP, level 100,
  before AND after a drag. The panel's level never moved —
  1.0.15's premise (the panel climbs as it is clicked and
  dragged, overtaking a cached offset) is disproven by
  measurement, and its per-hover re-assert is removed whole
  in this build.
- Screen-parented (UIParent) test frames at the panel's own
  strata and levels 200, 600 and 1100 all rendered UNDER
  the panel's children — the 1100 frame was visible only in
  a gap, with the panel's button rows drawn over it. No
  level reachable from the screen crosses into the panel's
  stack.
- A frame parented to the panel at relative level + 10 sat
  ON TOP of everything the panel showed, buttons included.
  An unset panel child auto-levels to parent + 1 (above the
  backdrop, below the trees) — relative level orders a child
  against the panel's content, as expected once it is inside
  the stack.

Parentage is the gate; every failed construction (the
game's GameTooltip, 1.0.14's and 1.0.15's own frame) was
screen-parented. What covered the tooltip was never the
panel's backdrop — it was the panel's children.

## The fix (UI.lua, BuildNodeTip only)

One change of kind: the node tooltip frame and its opaque
underlay are now created as CHILDREN OF THE PANEL
(CreateFrame(..., UI.frame, ...)) instead of the screen.
Inside the panel's stack:

- Levels are set once, at build, as panel-relative offsets
  read from the panel at that moment: tooltip at panel +
  100, underlay at + 99 — the same numbers as before, now
  measured from the panel as parent, where they compete
  against the panel's children (the probe needed + 10;
  + 100 keeps comfortable headroom).
- The strata is the panel's by inheritance: neither frame
  calls SetFrameStrata (both calls removed).
- The 1.0.15 per-hover re-assert is removed whole — the
  handler code is gone; the word survives only in comments
  recording why it went.
- SetToplevel / Raise on the panel are untouched (HQ
  cancelled the removal diagnostic; the panel's habits are
  not part of this fix).

Everything else stands: the content composition, the
anchoring beside the tile (left panel opens right, right
panel opens left), SetClampedToScreen, mouse-disabled
frames, hide on leave, and GameTooltip never touched (the
S25 tripwire stands and stayed silent).

Desk check, stated explicitly for the gate: the panel
never calls SetClipsChildren — grep -rn SetClipsChildren
over every .lua in the payload and the tests returns no
matches, so nothing clips the tooltip at the panel's edge;
the beside-the-tile anchoring needs no reckoning with a
clip boundary. (If a future build ever adds clipping to
the panel, this anchoring has to be re-thought then.)

## Bench (S25 re-based on parentage; harness gained the model)

- (a) Parentage rows: the tooltip's parent IS UI.frame, and
  the underlay's likewise (asserted through GetParent, new
  on the harness stub).
- (b) Level rows: tooltip level == panel level + 100,
  underlay == + 99, asserted against the panel's level with
  the chosen offset; plus two rows asserting neither
  frame's strata was ever set (inherited, not assigned).
- (c) HQ's required row, modelling parentage itself:
  Harness.DrawsOverPanel encodes the probe's rule (a frame
  draws over the panel's content iff the panel is in its
  parent chain and its level stands above the panel's own).
  The real tooltip and underlay must PASS it; a
  screen-parented variant — the probe's B2 rebuilt at the
  panel's strata and level + 1000 — must FAIL it, and a row
  first asserts the variant does out-level the tooltip, so
  the failure is parentage's, not level's.
- (d) All existing content, hint and tripwire rows stay
  green (name/rank/summary composition, choice hint,
  Legacy tab, GameTooltip tripwire silent throughout).
- Removed: the "strata matches the panel" row (the strata
  is inherited now; the never-set rows replace it) and the
  1.0.15 raised-panel row with its harness support —
  Harness.RaiseWindow is deleted, and its harness comment,
  which asserted the disproven climb as client fact, is
  rewritten to the probe's verdict.

## Sabotage evidence (restored byte-identical; suite green again)

- Tooltip and underlay re-parented to UIParent (the 1.0.14
  construction) -> exactly 4 failures (681/4): both
  parentage rows and both DrawsOverPanel rows. The level
  rows still passed under sabotage — the probe's lesson in
  miniature: level was never the gate. UI.lua md5
  c6d8a22c42e66944cd9fc7dcf1a370d4 before the sabotage and
  after the restore; final run 685 passed, 0 failed.

## Six-point self-check (2026-12-20)

1. Versions from the .toc: .toc Version is 1.0.16 (clean, no
   -T — ITCH is unpublished); the in-code version reads from
   GetAddOnMetadata; S14 asserts VERSION == "1.0.16" == the
   parsed .toc value, and the rolled literals (window title,
   What's New line, About heading, broker/minimap tooltips)
   all read 1.0.16. PASS.
2. README status line reads "version 1.0.16"; CHANGELOG
   carries a 1.0.16 section whose words are the What's New
   1.0.16 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded durable
   home (~/workspace/addons/itch-v2, lua tests/run.lua): 685
   passed, 0 failed. Luacheck 0 errors on all 17 files.
   PASS.
4. Build matches the brief item-for-item: the parentage
   change (tip + underlay to UI.frame), panel-relative
   levels set once at build, strata never set, the
   re-assert removed whole, S25 re-based on parentage with
   HQ's model row, and nothing else — Adapter.lua and
   Model.lua untouched (byte-identical to 1.0.15's push:
   md5 665bee7f6dff059171684bc96fee2922 /
   32b8e0e0ed90baa3c678f00caf04a680), Summary / Compare /
   guide untouched, the panel's SetToplevel/Raise
   untouched, no write calls anywhere. Named deviation:
   none. PASS.
5. Open items match reality: this build's live proof rides
   Thaxtin's next pull of 1.0.16 — his hover is the judge
   for the fourth time on this fault, and the desk does not
   call it closed until he sees it. The write-path staging
   and the redesign conversation stand as recorded. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no logging
   and removes none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

No ledger line changes standing. The 1.0.11 read —
live-proven and untouched again in this build — stands
byte-for-byte; this build changes only WHERE the tooltip
frame lives (inside the panel's stack instead of the
screen's) — not what the tooltip is, says, or where it
opens. L33/L34 staging held (no write calls anywhere in
the payload, as before).

## Not in this build

- The middle-column diff, the window rebuild, and the Guide /
  Auto plain-words pass — the redesign conversation, briefed
  to HQ separately before any building.
- Apply / any write path (staging settled — follows as its
  own gated build).
- Icons in the Compare block (a separate ask, not yet made).
- Publishing (not asked, not done).

# ITCH 1.0.17 — the window redesign (2026-12-20)

Stacked on 1.0.16 (2280179, HQ gate-cleared; tooltip live
pass confirmed by Thaxtin the same night). The redesign
Thaxtin called for from his 1.0.16 pass — the old layout
"frankly sucks", "looks and feels clunky", Auto/Guide
unclear — built exactly per REDESIGN-BRIEF-2026-12-20.md
as cleared by HQ, against the mock he approved ("lets try
it"). Suite: 764 passed, 0 failed (was 685 at 1.0.16;
S26 adds the redesign rows, S11/S20/S23/S24 re-based on
the band, S22 +1 row for the new display form). Luacheck
(family invocation, wow.luacheckrc): 0 errors on all 17
files; tree total 315 warnings (was 306) — Core.lua +3
(the What's New prose lines, the standing class), UI.lua
14 -> 12, tests/run.lua +8 shadowing-class rows of the
kind that file already carries.

## What changed (brief §2, item for item)

- Zones on both tabs: banner/title unchanged; tab row with
  the search at its right (quiet, off the guide row); guide
  row; tree zone; summary band; footer.
- Trees at fixed 40px tiles (CELL 48 pitch, tile centred);
  1.0.12's fit-scaling deleted whole — the window is sized
  around the trees instead (1380x790; panels 612x452; the
  tree zone fits Legacy's twelve columns exactly).
- Connector lines from the catalogue's own edges (no new
  game reads): one line per edge, under the tiles, spent
  paths (both endpoints held) brighter than unspent.
- Guide row: one plain sentence (following what; next
  point named); Lock/Unlock button text by state (L42
  restored); Auto: On/Off; the level slider group shows
  ONLY while a guide is locked. The per-panel Guide button
  is gone; the bar's Lock takes its rule (the panel not
  holding live, else the live build itself per the mock).
- Five buttons per panel: Live, Copy, Clear, Undo, More.
  Import/Export/Save/Load live under More — one shared
  menu parented to the window frame on the 1.0.16
  parentage construction (level set once at build, strata
  never set), entries house-kit buttons calling the same
  popup openers as before.
- MakeButton is the house kit now (SOP §7) — the stock
  UIPanelButtonTemplate it used is gone from the panel;
  every button carries a plain-words tooltip on ITCH's own
  panel-parented tip frame (no button hides its clicks).
- The summary band: three columns (left summary | GAIN /
  LOSS | right summary), one frame per row holding its
  three cells, so rows align line for line by construction.
  Lines render icon · name (landmark gold) · effect
  (Summary.DisplayText; line.text stays the plain words
  the diff and search match). The middle column carries
  numeric deltas — difference for changed, full effect
  signed for gained/lost, word-form short fallback for
  numberless effects, "not yet catalogued" where no
  catalogue numbers exist, a faint dash for same. The
  colours (gain green / loss red / change gold) appear
  ONLY in that column's figures (HQ ruling 1). The bottom
  Compare block is removed; Summary.CompareText and the
  keying code stay for the text pages and the diff.
  Headings derive from what the panels hold (the 1.0.13
  rule, carried to the band). The band scrolls on the
  IRS-pattern visible scrollbar and resets on show /
  tab-select. Expand stays (HQ ruling 2): the band grows
  over the hidden tree regions (108 -> 516), tiles never
  rescale, Collapse restores.
- Tooltip restyle on the untouched 1.0.16 construction
  (parentage and levels exactly as 1.0.16 left them,
  strata never set): name gold, rank line, the talent's
  lines in the band's icon · name · effect form, the
  click hints word-for-word as before. Button tooltips
  share the same frame via UI.ShowTipLines.
- Footer: the FINAL form — "An Ideal addon by Thaxtin —
  Ideal Talent Comparison Helper (/itch)" — width-limited
  to WIN_W - 100, with a bench row asserting the rendered
  width against the limit.
- Panel height 448 -> 452 (the brief's rider named 450,
  the SOP §14 floor; +2 of headroom over the floor —
  named deviation, in the safe direction).
- DEFAULTS.md re-checked: no default VALUES moved (the
  band's expanded starts false, as the summary pane's
  did); the defaults text is synced to the band.

## Named deviations from the brief's letter

- Panel height 452, not 450 (above).
- The More menu's frame backdrop follows the popup's
  proven DialogBox shape; its ENTRIES are the house-kit
  buttons the brief names.
- Gained/lost figures list every number in the effect,
  signed (e.g. "+150, +30 sec") — the brief's "full
  effect as gain/loss" read whole.
- The guide sentence's exact wording is this desk's,
  within the brief's spec (following what, next point
  named, one sentence).

## Sabotage evidence (restored byte-identical; suite green again)

- DeltaFromNumbers forced to nil in Summary.lua -> exactly
  2 failures (761/2): both S26 changed-delta rows (+8%,
  +1.6 sec). Summary.lua md5 859f26926e57da31baa1bca4f169ea44
  before the sabotage and after the restore.
- Footer string lengthened past its width limit in UI.lua
  -> 3 failures (761/3): the two footer text-form rows and
  "S26 footer rendered width fits the panel — rendered
  1320 vs limit 1280". UI.lua md5
  dea5939c86ec5bc221454a1705016518 before and after.
- Final run after both restores: 764 passed, 0 failed.

## Six-point self-check (2026-12-20)

1. Versions from the .toc: .toc Version is 1.0.17 (clean,
   no -T — ITCH is unpublished); the in-code version reads
   from GetAddOnMetadata; S14 asserts VERSION == "1.0.17"
   == the parsed .toc value, and the rolled literals
   (window title, What's New line, About heading,
   broker/minimap tooltips) all read 1.0.17. PASS.
2. README status line reads "version 1.0.17"; CHANGELOG
   carries a 1.0.17 section whose words are the What's
   New 1.0.17 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded durable
   home (~/workspace/addons/itch-v2, lua tests/run.lua):
   764 passed, 0 failed. Luacheck 0 errors on all 17
   files. PASS.
4. Build matches the brief item-for-item (the change list
   above), with the four deviations named there. Adapter
   read logic and Model rules untouched; Titan.lua not
   opened (HQ ruling 3); the write-call grep stays empty
   across the payload (PurchaseRank / CommitConfig /
   RollbackConfig / RefundRank / SetSelection / LoadConfig
   — zero hits, comments included). PASS.
5. Open items match reality: the redesign's live proof
   rides Thaxtin's next pull of 1.0.17 — his eyes are the
   judge, and the desk does not call the redesign
   live-proven until he sees it. The import/export live
   test is still owed (his session, real pasted links).
   The Apply build follows as its own gated build; the
   Titan items ride the next live Titan test. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no logging
   and removes none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

The redesign amendments stand as the brief's fidelity
pass recorded them: L16 (Expand on the band), L17
(presentation amended — the middle column), L42/D1
(Lock/Unlock text restored), L27 (search reaches the
band's rows), L33/L34 staging held (no write calls).
Tree connections land as the brief's proposed L55 —
clear lines from the catalogue's edges, spent brighter.
L53 and the Titan right-click reconciliation ride the
next live Titan test, untouched here.

## Not in this build

- Apply / any write path (its own gated build, next).
- Titan.lua (HQ ruling 3).
- The minimap right-click menu and tooltip click lines
  (standing polish, a later build).
- Publishing (not asked, not done).


# ITCH 1.0.18 — the layout fix round (2026-12-20)

Stacked on 1.0.17 (86a8692, HQ gate-cleared). Thaxtin's
1.0.17 live pass found the layout faults; the diagnosis is
FIX-1018-DIAGNOSIS.md and the build follows
FIX-1018-BRIEF.md exactly as HQ cleared it — all six fixes
as written, the tab row centred under HQ's dated,
ITCH-scoped amendment to SOP §8 (placement only), and
HQ's two gate expectations (tiles-inside-region re-proven
under real spacing; the connector diagonal slope NOT
claimed — it rides the live check list). Suite: 815
passed, 0 failed (was 764 at 1.0.17; new section S27
carries the brief's relation rows, S20/S21/S23/S26
re-pinned or re-based as bookkeeping). Luacheck (family
invocation, wow.luacheckrc): 0 errors on all 17 files;
324 warnings (was 315), the growth in the new test code.
Adapter.lua, Model.lua and Titan.lua are byte-identical
to 1.0.17 (md5 665bee7f…, 32b8e0e0…, 4f49c18f…); the
write-call grep stays empty across the payload.

## What changed (fix brief, item for item)

- (a) Expand is a re-flow, not an overlay. The 1.0.17
  overlay (tree regions hidden, the summary scroll frame
  re-anchored over them) is gone whole. Expanding grows
  the window by BAND_EXPAND_GROWTH (376) and the band
  takes the growth (140 -> 516); both panels keep their
  rects, both tree regions stay shown, tiles stay 40px;
  Collapse restores the exact prior geometry. The window
  hangs from a CENTRE anchor, so the resize steps the
  centre offset by half the height change — the window's
  top edge, and everything hung from it, stays where it
  was; only the bottom edge travels. The footer
  (bottom-anchored) and the minimap tick (re-anchored
  from the frame's current height) keep their distance
  above the bottom edge in both states.
- (b) The GAIN / LOSS heading heads its column: anchored
  in the heading row directly above the band, spanning
  the middle column's width with its text centred, in
  both states. The middle figures centre on the true
  midpoint of the gap between the panels — BAND_COLS is
  re-derived so the scrollbar reserve comes off the band
  as a whole (split between the outer edges of the two
  summary cells), not out of the right cell alone:
  left {10, 602}, mid {620, 104}, right {732, 602} in
  band-content coordinates; the middle cell's centre is
  the panels' gap midpoint exactly.
- (c) The window stands taller: WIN_H 790 -> 870
  (panels 452 -> 500, tree region 352 -> 400, band
  108 -> 140 collapsed; the zone stack still closes on
  the footer reserve line, PAGE_H - 28). Expand rides
  on top (+376, band to 516, as before).
- (d) Trees drawn in the game's own shape: RenderTree's
  index mapping is deleted. Each tree's real posX range
  scales linearly into its group slot and the
  catalogue's posY range scales into the region's
  height, so uneven gaps stay uneven in proportion and
  a tree that sits lower in the game sits lower here;
  tiles stay fixed 40px. Connectors: 3px (was 2), on
  the tree region's LOW layer (was BACKGROUND), spent
  paths (0.85, 0.74, 0.38) at alpha 1.0, unspent
  (0.58, 0.55, 0.46) at 0.85. One line per catalogue
  edge, endpoints at the scaled tile centres, as
  before. The diagonal slope is not settleable at the
  desk (the harness cannot model rotation) and is not
  claimed; it rides the live check list.
- (e) The summary band's cells carry the panel's own
  10px inset, mirrored on the right; the middle column
  is untouched by this item (its centring is (b)).
- (f) The guide sentence's width is computed from the
  search box's own recorded anchor — its right edge
  stops 8px short of the search box's left edge and the
  sentence wraps inside that width. The words are
  unchanged; only the wrap moved.
- Tab row centred (HQ's ruling): the first tab's x is
  (WIN_W - row width) / 2 = 473; y (-68), height, pitch
  (110) and the house-kit construction are §8's,
  untouched.

## Named interpretation

Vertical placement scales on the CATALOGUE's shared
posY frame rather than per-group vertical ranges. The
brief's own bench row requires per-tree offsets to
survive (a group starting lower renders lower), which
only a shared frame preserves; the game's trees share
one row grid, so for real catalogue shapes the two
readings coincide. Horizontal placement is per-group
(the brief's slots are per-group), on each group's own
posX range.

## Bench rows (S27 — relations, not constants)

Per the diagnosis's §H lesson, S27 asserts relations
between frames, never copied numbers: band top below
each tree zone in both states; band bottom exactly on
the footer reserve line in both states; collapsed band
at least six of its own rows tall; heading centre ==
column centre in both states; heading wholly inside
the heading row in both states; middle figures' centre
== the midpoint of the panels' own rects; the scrollbar
reserve symmetric as an equality between the two cells;
band inset == the panel title's inset, mirrored;
Expand/Collapse round trip restoring window height,
band height and both tree rects exactly; tick distance
above the window's bottom unchanged through the round
trip. On the new uneven-spaced fixture (tests gain
InstallUnevenClient — Alpha's gaps run 3:7 across and
2:7 down, Beta's tree starts lower): tile gap ratios
== the catalogue's ratios within 0.02, the
lower-starting tree's first tile renders lower, every
tile inside its region, connector count == the
catalogue's edge count with endpoints at the tile
centres, spent bright at full alpha, unspent dimmer,
3px on LOW. Gate expectation 1 is answered on the
Legacy capture fixture: all 27 real-spaced tiles inside
their region at the fixed 40px. The harness gained a
faithful GetPoint stub (the client's API) for the
anchor-offset step in (a).

## Sabotage evidence (restored byte-identical; suite green again)

- Heading anchor shifted +30px in UI.lua: exactly the
  3 heading-centre rows failed (812/3) — collapsed,
  expanded, and heading-vs-figures. Nothing else moved.
- The centre-offset compensation in SetBandExpanded
  removed (plain centre-anchored resize): exactly the
  3 Expand re-flow rows failed (812/3) — tree rects
  kept, band top unchanged, heading inside its row
  (expanded). Nothing else moved.
- UI.lua restored byte-identical after each (md5
  1da5a586… before and after); suite green again at
  815/0.

## Six-point self-check (2026-12-20)

1. Displayed versions read from the .toc: the .toc
   carries 1.0.18; the title, tooltips and What's New
   all read it through GetAddOnMetadata (S11/S14/S20
   assert the rendered strings at 1.0.18). PASS.
2. README status line reads "version 1.0.18";
   CHANGELOG carries a 1.0.18 section whose words are
   the What's New 1.0.18 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded
   durable home (~/workspace/addons/itch-v2, lua
   tests/run.lua): 815 passed, 0 failed. Luacheck
   0 errors on all 17 files. PASS.
4. Build matches the brief item-for-item (the change
   list above), with the one interpretation named.
   Adapter/Model/Titan byte-identical; the tooltip's
   panel parentage untouched; the write-call grep
   stays empty across the payload. PASS.
5. Open items match reality: 1.0.18's live proof rides
   Thaxtin's next pull — the brief's six-item live
   check list, the diagonal-slope look among them. The
   import/export live test is still owed (his session).
   The Apply build follows as its own gated build;
   GAP 3 / GAP 4 still gate any publish. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no
   logging and removes none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

No ledger line changes state in this build: the round
is presentation geometry under the settled scope. L16
(Expand) now re-flows the window per HQ's redesign
ruling — the band grows taller, the tiles never
rescale, and the trees are never hidden or covered.
L55 (tree connections) stands as built in 1.0.17, now
brighter and thicker per Thaxtin's live pass. The tab
row's centring is HQ's dated ITCH-scoped amendment to
SOP §8, placement only. L33/L34 staging held (no write
calls). DEFAULTS.md re-checked: no default value
moved; its header now reads 1.0.18.

## Not in this build

- Apply / any write path (its own gated build, next).
- Titan.lua (unopened; the L53 residual and the
  right-click reconciliation ride the next live Titan
  test).
- The minimap right-click menu and tooltip click lines
  (standing polish, a later build).
- The diagonal-slope question (live check list; a Lab
  probe if it fails live, not a desk patch).
- The standing "?" unresolved-icon item (pre-existing;
  the fix brief §3 held it out of this round).
- Publishing (not asked, not done).

# ITCH 1.0.19 — the connector throw fix (2026-12-20)

Stacked on 1.0.18 (defd5d1, HQ gate-cleared). Thaxtin's
live pass on 1.0.18 reported "right half of both trees
not rendering at all", and a second error three seconds
later when he tried Copy. The diagnosis is
FIX-1019-DESKCHECK.md, written from the BugGrabber file
off his rig (arrival 2026-12-20-0825) read against the
1.0.18 code; this build follows it. Suite: 825 passed,
0 failed (was 815 at 1.0.18; new section S28 carries
the round's rows, and S27's connector row is re-pinned
— see below). Luacheck (family invocation,
wow.luacheckrc): 0 errors on all 17 files; 325 warnings
(was 324), the growth in the new test code. Adapter.lua,
Model.lua and Titan.lua are byte-identical to 1.0.18
(md5 665bee7f…, 32b8e0e0…, 4f49c18f…); the write-call
grep stays empty across the payload.

## The fault, and whose it was

One word. 1.0.18's connector change created the
connector textures with "LOW" as the draw layer
(UI.lua, RenderTree's edge loop). "LOW" is a frame
STRATA name; the draw layers are a different, closed
set — BACKGROUND, BORDER, ARTWORK, OVERLAY, HIGHLIGHT
— and the client validates the argument and throws on
anything outside it. It threw on every refresh, inside
the edge loop, after the tiles were painted: the left
panel kept its tiles but lost the rest of its connector
web, the band and guide refreshes behind RenderTree in
Panel:Refresh never ran, and the right panel never
loaded at all (its load sits behind the left panel's in
EnsurePageLoaded) — the picture Thaxtin reported. The
placement math was innocent throughout; the error's own
locals prove every tile was placed inside the region.

The word came from the desk. FIX-1018-BRIEF.md asked
for the lines "one layer up" and named the destination
"the tree region's LOW layer" — a strata word for a
draw-layer slot. The builder implemented the brief
literally, the bench accepted it (the harness stub took
any layer string — §4 of the desk check), and the gate
checked geometry, not the layer value's validity. The
fault was authored in the brief's wording and passed
every check that should have caught the word. The desk
owns it, plainly.

The Copy error was the same fault downstream, not a
second one: the aborted load left the right panel
holding a build with no catalogue, and Panel:Refresh
called Model.SplitString unguarded, walking into
Model.Split with the nil catalogue. ImportInto guards
exactly that precondition; Refresh assumed it.

## What changed

- The connector call: "LOW" -> "BORDER" (UI.lua).
  BORDER is the draw layer one step above BACKGROUND —
  the "one layer up" the 1.0.18 brief wanted, in the
  vocabulary the slot speaks; connectors stay region
  textures under the tile frames, exactly where
  BACKGROUND placed them in 1.0.17. The payload-wide
  CreateTexture audit: every other call's layer is in
  the closed set (Minimap BACKGROUND/ARTWORK/OVERLAY;
  tiles ARTWORK/OVERLAY; watermark and banner slices
  ARTWORK) or absent (the kit's highlight/pushed
  textures, where the client applies its default).
  "LOW" was the only offender.
- The split guard (UI.lua, Panel:Refresh): a panel
  holding a build but no catalogue renders its split
  as empty instead of throwing — the desk check's
  one-line hardening, in the shape of ImportInto's
  existing guard (RenderTree already guards the same
  precondition). Model.lua untouched.
- One step deeper, found by the new bench row (named
  here because the desk check prescribed only the
  split): with the split guarded, Refresh proceeds into
  UI.RefreshBand, whose not-ready condition guarded
  only the LEFT panel's catalogue — BuildLines on the
  right panel's nil catalogue threw at Summary.lua:46.
  The band's condition now includes `not b.catalog`,
  so the band renders its own designed "Load builds
  into both panels to compare them." message. One
  condition added, no other behaviour change; without
  it the desk check's prescribed Copy row cannot pass.
- The harness models the client (tests/harness.lua):
  the CreateTexture stub validates its layer argument
  against the closed draw-layer set and raises a
  bad-argument error on anything outside it; a nil
  layer stays legal (the client's default). The family
  stub-semantics rule, in its recurring shape: the stub
  had modelled the code's assumption ("a layer is any
  string") instead of the client's behaviour, and so
  certified a finished render the live client refused
  to build.

## Bench (new section S28, 10 rows)

- (a) A full Refresh with edges completes end to end:
  no throw; the connector texture count equals the
  catalogue's edge count; and the two refreshes
  Panel:Refresh calls AFTER RenderTree — the band and
  the guide bar — are REACHED, asserted on their
  observable effects (band title, first band row and
  guide sentence each repainted from blank), not on
  the absence of an error alone.
- (b) Copy into a panel holding a build but no
  catalogue (the post-abort state) does not throw; the
  copied build lands; the panel shows no fake split.
- (c) Every connector texture's layer is a member of
  the closed draw-layer set, and BORDER specifically.
- S27's "connectors ride the LOW layer" row — which
  had encoded the fault as an expectation — is
  re-pinned to BORDER, as is its section comment.
- S28 is written as an immediately-invoked function:
  run.lua's main chunk is at its 200-local limit, so
  the section takes no named local (the leading
  semicolon keeps the parser from reading the IIFE as
  a call on S27()'s result).

## Sabotage evidence

In a scratch copy (deleted after; the real tree was
never touched), the connector layer was set back to
"LOW" with everything else identical. The full suite
aborts at the first window open (tests/run.lua:364)
with the stub's client-shaped bad-argument error at
the connector call — the bench now refuses the fault
the way the client does. An S28-only run of the same
scratch copy (the section's setup made fault-tolerant
in the scratch extraction only; every row verbatim)
reports 3 passed / 7 failed: all five (a) rows fail
(completion, edge count, band title, band row, guide
sentence) and both (c) rows fail (legal-layer set,
BORDER), while (b)'s three rows pass — the catalogue
guard is a different fault, correctly untouched by
this sabotage. Scratch deleted; the suite on the real
tree is green at 825/0.

## Shared self-check (six points)

1. Displayed versions read from the .toc, none
   hand-typed; the .toc Version field reads 1.0.19.
   PASS.
2. README status line reads "version 1.0.19";
   CHANGELOG carries a 1.0.19 section whose words are
   the What's New 1.0.19 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded
   durable home (tests/run.lua in this folder): 825
   passed, 0 failed. PASS.
4. Build matches the settled record: the desk check's
   fix shape item for item, plus the one named
   RefreshBand condition its Copy row required.
   Adapter/Model/Titan byte-identical; the write-call
   grep stays empty across the payload; no
   SlashCmdList assignment anywhere in the payload
   (the harness's stub table models the game-provided
   global; pre-existing, untouched). PASS.
5. Open items match reality: 1.0.19's live proof
   rides Thaxtin's next pull — both trees whole with
   their connectors, the band painted under them, Copy
   across safe. The import/export live test is still
   owed (his session). The Apply build follows as its
   own gated build; GAP 3 / GAP 4 still gate any
   publish. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no
   logging and removes none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

No ledger line changes state in this build. L55 (tree
connections) stands as built in 1.0.17 and brightened
in 1.0.18, now riding the layer the brief always meant.
L33/L34 staging held (no write calls). DEFAULTS.md
re-checked: no default value moved; its header now
reads 1.0.19.

## Not in this build

- Apply / any write path (its own gated build, next).
- Titan.lua (unopened; the L53 residual and the
  right-click reconciliation ride the next live Titan
  test).
- The minimap right-click menu and tooltip click lines
  (standing polish, a later build).
- The diagonal-slope question (live check list from
  the 1.0.18 round; unclaimed here as there).
- The standing "?" unresolved-icon item (pre-existing).
- Publishing (not asked, not done).

# ITCH 1.0.20 — the screen rule and the middle column's budget (2026-12-20)

Stacked on 1.0.19 (7be7435, HQ gate-cleared). Thaxtin's
live pass on 1.0.19 (screenshots, ~09:10 EST) found two
faults, both in the EXPANDED summary band — the state
1.0.18's re-flow created and 1.0.19 did not touch: the
expanded window ran off the bottom of his screen, and the
GAIN / LOSS figures wrapped over the row below ("text in
middle jumbled... is the panel supposed to go off the
bottom of the screen while expanded?"). The diagnosis is
FIX-1020-DIAGNOSIS.md; the build follows FIX-1020-BRIEF.md,
cleared whole by HQ with Thaxtin's settlement of the
flagged scope touch. Suite: 862 passed, 0 failed (was 825
at 1.0.19; new section S29 carries 35 rows, S26 gained two
rows, and the S26/S27 expanded-height pins are re-pinned
to the screen rule's output — see below). Luacheck
(family invocation, wow.luacheckrc): 0 errors on all 17
files; 327 warnings (was 325), the growth in the new test
code, all in the standing warning classes. Adapter.lua,
Model.lua and Titan.lua are byte-identical to 1.0.19
(md5 665bee7f…, 32b8e0e0…, 4f49c18f…); the write-call
grep stays empty across the payload; no SlashCmdList
assignment anywhere in the payload.

## The faults

Fault 1 — no screen in the geometry. 1.0.18 computed the
expanded height as a raw sum of constants, WIN_H +
BAND_EXPAND_GROWTH = 1246, and nothing in the payload ever
read the screen's height. On Thaxtin's 1080 screen the
centre-anchor compensation pinned the top edge and the
bottom edge landed 271px past the screen's bottom —
footer, minimap tick and Collapse button with it.
SetClampedToScreen acts on drags, not on a SetSize growth.
The ownership is shared, as HQ stated it: the 1.0.18
brief HQ cleared set the growth as a fixed number with no
cap against the screen; the missing term was missing from
both desks' paper.

Fault 2 — the column was fitted to the gap, never to the
text. The middle column was 104px wide; its FontString
wrapped like the side cells while the row-height formula
counted only the side cells, so a wrapped figure painted
over the next row. And the producer was unbounded:
SignedList joined every number in the line, WordShort
took four words regardless of length. Measured over the
real Warlock catalogue before the build: 16 of 227 lines
produced a gained/lost figure wider than the old column;
the worst was 40 bytes (Wrack) against a column that fit
14 characters.

The bench could not see either fault (diagnosis §C): the
harness models a 1920×1080 screen — his screen — but the
expand rows graded the height constant against itself,
and no row related the window to UIParent or a figure to
its column. The instruments existed (the 7px/char width
model, the wrapping height model); neither was ever
pointed at these relations, and SetWordWrap was an
unrecorded no-op stub.

## What changed

(a) THE SCREEN RULE — now a standing rule of the window's
geometry, stated first in UI.lua at the constants, with
the numbers as its consequence: the window never exceeds
the screen, in any state; its height is the smaller of
what the state asks for and the screen's height less 40,
read live at sizing through UIParent:GetHeight() (the
route Forever Talent Manager ships), never cached. The
band is the window's only elastic zone: its height is the
window's height less the fixed stack (WIN_H − BAND_H =
730) in every state, and never below 28 — if the cap
would take the band under 28, the margin yields first
and the window takes the fixed stack plus 28.
BAND_EXPAND_GROWTH remains a request, not an entitlement.
One sizing path (SizedWindowHeight) serves both call
sites: the initial build's SetSize and SetBandExpanded;
BuildPanelPage derives the band's first height from the
frame the rule granted. Desired heights unchanged (870
standing, +376 expanded as a request). The centre-anchor
compensation is untouched; collapse round-trips exactly
under the same rule. On the harness's modelled 1080
screen: standing 870 / band 140 (exactly as before),
expanded 1040 / band 310. On an 800-tall screen: 760 / 30
in both states.

(b) THE MIDDLE COLUMN. BAND_COLS becomes left {10, 554},
mid {572, 200}, right {780, 554}: 48px from each side
cell (side lines wrap a little sooner, a cost the layout
already absorbs — side rows grow for wrapped lines). The
middle's centre is unmoved at 672, the panels' gap
midpoint; the gutters stay 8px; the GAIN / LOSS heading
takes its width from BAND_COLS.mid and follows. The
producer gains one budget for every middle figure,
derived from the column: B = floor(200 / 7) = 28 bytes.
UI owns the width and hands Summary the number
(Summary.DeltaBudget, set at UI load) — Summary has never
heard of BAND_COLS. Numeric lists (gained, lost, changed
alike, through one BudgetJoin) add entries whole, in
order, while the entry AND the closing tail fit; left-off
entries close the figure with ", +N more", N the count
not shown. WordShort becomes budget-bound: whole words
while they fit (the ellipsis's 3 bytes ride the budget),
closing with "…" when cut. A number is never cut in
half; nothing is silently clipped. And the middle cell is
built with SetWordWrap(false) — the side cells keep
SetWordWrap(true), the row-height formula unchanged — so
a figure is one line by construction.

THE SCOPE TOUCH, settled. For the handful of lines past
even the widened column this amends the 1.0.17 reading
that gained/lost figures list every number; Thaxtin
settled it via HQ as the brief proposed — a figure that
states its own omission (", +N more", with the full
numbers beside it on the row's own side line) informs; a
silently clipped or wrapped-over figure does not. The
concrete case in the standing suite: Siphon Life's gained
figure runs 29 bytes against the 28 budget, and now
closes ", +2 more" with the 150 standing on its side
line. S26's two "full effect" rows are re-pinned to the
amended semantics (omission stated; full numbers on the
side line), with the reason written at the rows. The
ledger carries the amendment on L17, dated 2026-12-20.

## Bench (new section S29, 35 rows; relations, not constants)

- Screen rule, modelled 1080 screen: standing and expanded
  heights each ≤ UIParent height − 40, read live; the band
  equals the window's height less the fixed stack in both
  states; the expand/collapse round trip restores both
  heights exactly.
- A second modelled screen (UIParent.h = 800, restored
  after): standing and expanded each ≤ 760, the band still
  the window less the stack and never under its 28 floor,
  the round trip exact there too.
- Wrap state: the harness SetWordWrap stub now records its
  argument (the SetVerticalScroll precedent); rows assert
  the middle cell's wrap off, both side cells' on.
- Surviving relations at the new width: heading width ==
  column width; heading centre == the panels' gap
  midpoint, from rendered rects.
- THE CATALOGUE SWEEP: every delta Summary.BandRows
  produces for the real Warlock catalogue — all talents,
  all ranks, gained and lost, every changed pair of
  ranks — asserted #delta ≤ B and rendered width ≤ the
  column's width on the band's own middle cell; one row
  per direction, naming the worst offender on failure.
  As built, the worst produced figures are: gained 28
  bytes / 196px of 200 (Wrack, "+6 sec, +45, +1 sec,
  +3 more" — 40 bytes before the budget), lost the same
  mirrored, changed 9 bytes (Soul Siphon, "+4%, +12%").
- The cap bites only past the budget: Incinerate's 28-byte
  four-entry list and Curse of Exhaustion's 26-byte list
  pass whole and uncapped (found by scanning the real
  catalogue); a synthetic six-entry line closes
  "+6 sec, +45, +1 sec, +3 more" with shown + N == the
  full entry count; a synthetic numberless line past the
  budget closes "Your Demonic Sacrifice…" on a whole word.
- Bookkeeping re-pins: the S26/S27 expanded-height pins
  (516 / +376) now assert the rule's output evaluated at
  the modelled screen (1040 / 310), written as the rule
  expression in the tests; seven standing version pins
  re-pinned 1.0.19 → 1.0.20.

## Sabotage evidence (scratch copies; real tree untouched)

- Cap removed (SizedWindowHeight returns the raw desired
  height): 855 passed / 7 failed — the S29 screen rows
  fail BY NAME ("expanded height never exceeds the
  screen", "standing height caps on an 800 screen",
  "expanded height caps on an 800 screen"), with the
  S26/S27 re-pinned bookkeeping rows beside them; the
  band-derivation rows still pass (the derivation was
  not the sabotage).
- Column back at 104 (budget re-derives to 14 from the
  column, as it must): 852 passed / 10 failed — the sweep
  rows fail BY NAME for gained and lost (worst offender
  named: "not yet catalogued", 18 bytes against the 14
  budget), both whole-figure rows fail, the synthetic
  omission-count and whole-word rows fail, and S26's
  amended-semantics rows fail with them. Changed figures
  (worst 9 bytes) fit even the sabotaged budget and their
  row passes — the fault lived in gained/lost, as the
  diagnosis measured.
- Both scratch copies deleted; the suite on the real tree
  is green at 862/0.

## Shared self-check (six points)

1. Displayed versions read from the .toc, none
   hand-typed; the .toc Version field reads 1.0.20.
   PASS.
2. README status line reads "version 1.0.20";
   CHANGELOG carries a 1.0.20 section whose words are
   the What's New 1.0.20 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded
   durable home (tests/run.lua in this folder): 862
   passed, 0 failed. PASS.
4. Build matches the settled record: FIX-1020-BRIEF.md
   item for item — the screen rule as a standing rule
   with one sizing path, the widened column, the budget
   with Thaxtin's settled closing, wrap off in the
   middle. Adapter/Model/Titan byte-identical; the
   write-call grep stays empty across the payload; no
   SlashCmdList assignment anywhere in the payload.
   The 1.0.19 fixes stand untouched (connector layer
   BORDER, Refresh split guard, RefreshBand condition,
   harness CreateTexture validation — all still in
   place, S28 green). PASS.
5. Open items match reality: 1.0.20's live proof rides
   Thaxtin's next pull (the brief's §3 list: Expand on
   screen whole, figures on one line, same on Legacy,
   Collapse exact). The import/export live test is
   still owed (his session). The Apply build follows
   as its own gated build; GAP 3 / GAP 4 still gate
   any publish. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no
   logging and removes none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

L17 carries a dated amendment (2026-12-20, Thaxtin's
ruling via HQ): the middle column's budget closing —
figures within the budget list every number as before;
over-budget lines close with ", +N more" / "…" under the
budget, the full numbers on the side line. No other
ledger line changes state. L33/L34 staging held (no
write calls). DEFAULTS.md re-checked: no default value
moved; its header now reads 1.0.20.

## Not in this build

- Apply / any write path (its own gated build, next).
- Titan.lua (unopened; the L53 residual and the
  right-click reconciliation ride the next live Titan
  test).
- The minimap right-click menu and tooltip click lines
  (standing polish, a later build).
- The diagonal-slope question (live check list from
  the 1.0.18 round; unclaimed here as there).
- The standing "?" unresolved-icon item (pre-existing).
- Publishing (not asked, not done).

# ITCH 1.0.21 — buttons to the middle, search spotlight, sentence fix, dark grounds (2026-12-20)

Stacked on 1.0.20 (4b5fbcf, HQ gate-cleared and
live-proven). Four items from Thaxtin's 1.0.20 live pass
and the asks that followed it (~09:43–10:00 EST), built
exactly per FIX-1021-BRIEF.md, cleared whole by HQ
including its flagged call (the gold edge and panel
ground sit inside the SOP's silence, no amendment; the
outer frame's §1 divergence is NOT this round — the
frame's backdrop is untouched). Sources:
FIX-1021-DESKCHECK.md (§1a) and
SEARCH-PRESENTATION-STUDY.md (§1b). Suite: 974 passed,
0 failed (was 862 at 1.0.20; new section S30 carries the
round's rows, and the standing geometry/version pins are
re-pinned — see below). Luacheck (family invocation,
wow.luacheckrc): 0 errors on all 17 files; 339 warnings
(was 327), the growth in the new test code, all in the
standing warning classes. Adapter.lua, Model.lua and
Titan.lua are byte-identical to 1.0.20 (md5 665bee7f…,
32b8e0e0…, 4f49c18f…); Summary.lua is unchanged too —
the payload changes are UI.lua and Core.lua (the What's
New entry) only. The write-call grep stays empty across
the payload; no SlashCmdList assignment anywhere in the
payload; no `.points` read remains in UI.lua (the two
grep hits are the comment recording the old fault).

## The faults and the asks

Fault (§1a) — a fix that never ran. The 1.0.18 guide-
sentence reservation read the search box's anchor from
`page.searchBox.points[1]` — a field the client never
sets and the addon never assigns; only the bench stub
populates `.points`, as a side effect of recording
SetPoint. Live, the read was nil, the guard fell back to
the full page width, and the sentence landed at its
exact pre-fix extent: on the Legacy tab its tail —
"per-character cap 3 (read live)." — rendered inside the
search EditBox, where Thaxtin found it on 1.0.20. The
bench passed because it asserted frame rects inside the
stub's model, where the invented property exists. The
stub lesson again, in a new verse: a harness stub must
model the real API's semantics — here, that anchors are
read through GetPoint, never through a recorded field.

Ask (§1b) — search "kind of lame" beside the game's own
talent frame (his two screenshots): matches there wear a
glowing magnifier and stand out; ITCH's matches carried
only a small pale corner mark, and non-matches nothing.
The study found Blizzard's Lua does NOT dim for search —
the dim in his screenshot is the frame's ordinary
gated/unspent desaturation in contrast — and two peers
dim whole-tile by alpha (Talents Forever 0.28, Lazy
Talents 0.35). The build keeps the look he asked for,
sourced honestly: Blizzard's badge-and-pulse, the peers'
dim.

Ask (§1c) — "the spots between the two trees looks
bare": move the panels' buttons to the middle, freeing
the panels' tops so the layout shifts up and the summary
band gains room. Shown as two mock treatments; Thaxtin
picked Treatment B (all ten buttons, two captioned
columns) at 10:00 EST.

Ask (§1d) — a darker background "similar to IRS… just
dark not transparent", and gold edges on the tree boxes
"like the family colors". His screenshots showed the
world ghosting through the panels; IRS feels solid
because nothing competes.

## What changed

§1a — BuildGuideBar reads the anchor through the
client's real route, `page.searchBox:GetPoint(1)` (the
call this file already uses for the window's centre
anchor); sentenceW = xOfs − 8 − 10 = 1144 when readable,
and the already-enabled wrap takes the long Legacy
sentences to two lines inside it. One hardening: if the
fallback ever fires, it notes itself in the lean test
log (kind "guide-sentence") instead of failing silent.

§1b — the two harness stub debts paid FIRST (the stub's
SetAtlas and SetDesaturated now record their arguments,
in the 1.0.19/1.0.20 recording shapes; SetBlendMode and
texture-parented AnimationGroups modelled with them).
UpdateTile is now TOTAL: every call sets the tile's
search state in both directions. A match stands at
alpha 1 wearing a NEW dedicated badge texture —
SetAtlas("talents-search-match"), OVERLAY, CENTER on
the tile's TOPRIGHT, 28×28 — plus a second same-atlas
ADD-blend texture whose repeating AnimationGroup
breathes alpha 0→0.5→0, one second each way, playing
while shown (the construction verified against the
client's shipped API docs and Talents Forever's shipped
Pulse/Flash helpers). A non-match under an active query
recedes to whole-tile alpha 0.35 — never desaturation,
which already means unspent. tile.highlight keeps its
guide-marker job untouched; clearing the box re-derives
everything through the same path. Both panels, both
tabs, through the shared tile path; the band is
untouched.

§1c — Treatment B. BuildPanelPage builds two column
frames (children of the page frame) BEFORE the panels:
54 wide, left at page x 625, right at page x 685, tops
at page y −76, level with the panel tops. Panel.new
parents its five buttons to the panel's column (fields,
handlers and tooltips unchanged), each 54×22, first at
column-relative y −20 stepping −26; Copy reads "Copy ▸"
(left) / "◂ Copy" (right). Captions at the columns' tops
derive from BandPanelName at render time, arrow pointing
at the panel ("◂ NAME" / "NAME ▸"), landmark gold. The
More menu's construction, parentage, entries and openers
are unchanged — its anchor follows panel.moreBtn into
the column on its own. The shift, exactly: TREE_Y
70→44, STATUS_Y 476→450, PANEL_H 500→474, BANDHEAD_Y
582→556, BAND_Y 602→576, BAND_H 140→166, derived
FIXED_STACK 730→704. The screen rule's text, margin,
floor and mechanism are untouched; panel tops keep title
(10,−8) and source (10,−26); guide row, tab row, search
box, Expand's seat, window/panel widths and positions
unchanged.

§1d — the §2 sheet added to the main frame: colour
texture (0.04, 0.04, 0.05, 0.97), BACKGROUND, inset 18
all sides, the IDLE/IRS construction verbatim (stored
as UI.sheet). Each panel's backdrop is now WHITE8X8
bg+edge, edgeSize 1, insets 1, SetBackdropColor
(0.04, 0.04, 0.05, 1.0) — alpha exactly 1 — and
SetBackdropBorderColor HOUSE_EDGE (0.85, 0.65, 0.25, 1).
The tree region stays backdropless; the window frame's
own backdrop, the tooltip, the popup and the More-menu
backdrops are NOT touched.

## Bench

New section S30 (an IIFE, like S28/S29 — the main chunk
is at its local limit). §1a: the client-route width rows
on both pages; rendered-extent rows on the longest real
sentences (Legacy locked-complete; Legacy Professions-
next with its Progress tail, ~250 chars; a long Talents
sentence) — each longer than its width, each wrapping to
two lines, each right edge clearing the search box; the
POISON ROW — the UI rebuilt with the search box
presenting NO `.points` field (per-instance SetPoint/
GetPoint/GetRect shadows over a shadow anchor store —
the client's presentation exactly) — which the pre-fix
code fails by name and the fixed code passes unchanged;
the hardening row (GetPoint forced nil → the fallback
fires AND the note lands in the store's log). §1b: full
per-tile sweeps on both panels and both pages (expected
match re-derived from the displayed entry's name, the
S29 pattern); badge construction rows (atlas name,
anchor, 28×28, ADD blend, group looping REPEAT, two 1s
Alpha animations 0→0.5 and 0.5→0, playing on a match);
clearing and query-change rows; non-interference rows
(a ranked non-match keeps SetDesaturated(false) and its
full vertex colour; an unranked non-match keeps the
unspent desaturation; the guide's next-point tile keeps
tile.highlight shown under an active query, matching or
dimmed); the two stub debts proven on the tiles
themselves. §1c: adjacency and disjointness from built
rects; binding BY EFFECT (the left column's Clear
empties only the left panel, Undo restores; the right
column's Copy lands its build in the left panel; each
column's Live loads its own panel only); the shift as
EQUALITIES (26 dealt four ways, read from built rects
against 1.0.20's recorded values); More's-home rows;
panel-top rows; caption rows. §1d: sheet values and its
inset-18 relation to the frame rect; panel ground and
gold edge on both panels of both pages; the tree region
backdropless. Standing re-pins: S23/S26 panel height
500→474; S26 band 140→166 (two rows); the version pins
(S11/S12/S14 ×3/S20 ×2) to 1.0.21; bookkeeping comments
in S26/S27/S29 updated (stack 730→704, expanded band
310→336). One bench repair inside S30 itself: the
hardening row first counted notes in the SavedVariables
global, but suite sections juggle that global (fresh-
install simulations) until it diverges from Store.db —
the row now counts in the store's own log, which is the
table Log.Note writes; verified by a debug run in a
scratch copy before the repair was accepted.

## Sabotage evidence

Each mutation applied to a scratch copy of the finished
tree in /tmp, the suite run there, the scratch deleted;
the real tree re-verified green (974/0) and untouched
afterwards.

- §1a — the `.points` read restored in BuildGuideBar:
  the poison rows fail by name (width falls back to
  1324; the sentence's right edge runs to 1612, past the
  box's left edge at 1440 — the live fault reproduced on
  the bench), and the hardening rows fail with them (the
  old code reads the stub's field even with GetPoint
  blinded — no fallback, no note). The normal-build width
  rows still pass on the sabotaged code — exactly the
  1.0.18 bench blindness, which is why the poison row
  exists.
- §1b — the dim 0.35 raised to 1: the sweep rows fail by
  name on both panels and both pages, plus the ranked/
  unranked recede rows, the query-change row and the
  guide-tile row. Separately, badge Show→Hide: the sweep
  rows fail by name on the match side, both pages, plus
  the guide-marker-on-a-match row.
- §1c — the PB helper's parent changed from the column
  to the panel frame: exactly the two parentage rows
  fail by name; the binding-by-effect rows still pass,
  as designed — the buttons still work their panels;
  parentage is what broke and parentage is what the rows
  catch. Separately, BAND_Y 576→602: the shift row fails
  by name ("tree 26 band 0 panel 26 grew 26"), with the
  S30/S27 band-bottom rows and an S20 relation.
- §1d — the panel bgFile returned to the DialogBox path:
  the four "panel bg is flat WHITE8X8" rows fail by
  name. Separately, the border colour set off HOUSE_EDGE
  (0.5 grey): the four "panel edge is HOUSE_EDGE gold"
  rows fail by name.

## Shared self-check (six points)

1. Displayed versions read from the .toc, none
   hand-typed; the .toc Version field reads 1.0.21.
   PASS.
2. README status line reads "version 1.0.21";
   CHANGELOG carries a 1.0.21 section whose words are
   the What's New 1.0.21 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded
   durable home (tests/run.lua in this folder): 974
   passed, 0 failed. PASS.
4. Build matches the settled record: FIX-1021-BRIEF.md
   item for item — §1a through the client's route with
   the self-noting fallback; §1b total, badge-and-pulse,
   alpha never desaturation; §1c Treatment B with the
   shift exactly as briefed and the screen rule
   untouched; §1d the §2 sheet and the flat dark panels
   under HOUSE_EDGE, the outer frame's backdrop
   untouched per the brief's flagged call.
   Adapter/Model/Titan byte-identical to 1.0.20; the
   write-call grep stays empty across the payload; no
   SlashCmdList assignment anywhere in the payload; no
   `.points` read remains in UI.lua. PASS.
5. Open items match reality: 1.0.21's live proof rides
   Thaxtin's next pull (the brief's §4 list — the atlas
   first: does the magnifier badge appear; the pulse on
   both tabs; the dim and the clearing; the guide marker
   during a search; the Legacy sentence wrapping clear
   of the box; every middle button working its own
   panel; Expand/Collapse exact; the dark ground and
   gold edges judged by eye). The import/export live
   test is still owed (his session). The Apply build
   follows as its own gated build; GAP 3 / GAP 4 still
   gate any publish. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds exactly
   one note kind ("guide-sentence", §1a's hardening) and
   removes none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

Dated amendments filed with this build, per the brief's
§3: L03/L04/L09 amended as to placement (Treatment B);
L05–L08 stand with More's home moved; L15/L16
bookkeeping under the shift (derived stack 730→704);
L17 stands, its heading riding the band's shift; L27
amended as to the tree side's presentation (badge and
dim; the summary side unchanged); L29 stands (the
mirror holds by construction); L42/L43 stand exactly as
recorded. The §1a fix amends no ledger line — it
restores settled 1.0.18 geometry the code never
delivered live. DEFAULTS.md re-checked: no default
value moved; its header now reads 1.0.21.

## Not in this build

- Apply / any write path (its own gated build, next).
- Titan.lua (unopened; the L53 residual, the §17
  AddControlVars delegation and the right-click
  reconciliation ride the parked menu build).
- The minimap right-click menu and tooltip click lines
  (the parked menu build; §17 is its shape).
- The outer frame's §1 backdrop divergence (the brief's
  flagged call: not this round).
- A family-drawn magnifier (the fallback if the atlas
  does not resolve live — decided on that evidence).
- The standing "?" unresolved-icon item (pre-existing).
- Publishing (not asked, not done).

# ITCH 1.0.22 — arrows restored, trees separated, Expand un-covered (2026-12-20)

Stacked on 1.0.21 (27b3b9f, HQ gate-cleared). Three
small items from Thaxtin's 1.0.21 live pass (~10:33 EST),
built exactly per FIX-1022-BRIEF.md, cleared whole by
HQ; every cause was proven at the desk first
(FIX-1022-DESKCHECK.md, three findings). The same pass
proved the rest of 1.0.21 live — the sentence wraps clear
of the search box, Treatment B stands as mocked, the
grounds read dark and solid — and none of it is touched
here beyond not breaking it. Suite: 1002 passed,
0 failed (was 974 at 1.0.21; new section S31 carries the
round's rows; S30's four label/caption pins and the
seven standing version pins are re-pinned). Luacheck
(family invocation, wow.luacheckrc): 0 errors on all
17 files; 347 warnings (was 339), the growth in the new
test code, all in the standing warning classes.
Adapter.lua, Model.lua and Titan.lua are byte-identical
to 1.0.21 (md5 665bee7f…, 32b8e0e0…, 4f49c18f…);
Summary.lua is byte-identical too (md5 12750470…,
checked against the 1.0.21 clone). The payload changes
are UI.lua and Core.lua (the What's New entry) only.
The write-call grep stays empty across the payload; no
SlashCmdList assignment anywhere in the payload; no
▸ or ◂ character remains anywhere in the payload.

## The three findings

Finding 1 — the arrow glyphs render as boxes. The
column captions and Copy buttons showed hollow
rectangles ("□ Live", "Copy □") in both of Thaxtin's
screenshots. The strings used U+25B8 "▸" and U+25C2
"◂", carried in from the HTML mock, whose browser font
renders them freely; GameFontNormal is a closed set with
no glyph for either codepoint, so the client draws the
.notdef box. Five payload sites carried them. Nobody had
checked the two codepoints against the game's font —
the mock was the source, and the mock is not the client.

Finding 2 — the three trees read as one thicket.
RenderTree packed the groups from the left at a fixed
10px inter-group gap, barely more than the 8px between
tiles inside a group, so the boundary between trees was
drawn at nearly the pitch of the spacing inside them —
and the Warlock tree's 48px of slack sat unused at the
region's right edge. Thaxtin's eye was right, and the
room he saw was exactly that 48px.

Finding 3 — the band scrollbar's head rides over
Expand. Expand was anchored off BANDHEAD_Y at −558 and
every house button is 22 tall, so its rect ran to −580 —
4px past the band's top edge (−576), into the zone
where the template scrollbar's head sits at the scroll
frame's top-right. The overlap is 16 × 4px, the scroll
frame is created after the button, and the head paints
over the button's corner. Legacy was clean only because
its band fits whole and the bar hides. SetBandExpanded
resizes only the scroll frame's height, so the overlap
was identical standing and expanded — a heading-row
fault, not an expansion fault.

## What changed

§1a — the five sites (UI.lua: the Copy labels, the
captions on the band-refresh path and on the page-build
path) return to the live-proven ASCII forms: "Copy >" /
"< Copy" — exactly the strings 1.0.17–1.0.20 shipped —
and "< NAME" / "NAME >" for the captions, which are new
in 1.0.21 and take the same pair. No wording, position
or handler changes; only the character. No
proven-rendering alternative exists in family code, so
ASCII is not the fallback — it is the only evidenced
choice.

§1b — RenderTree totals the packed slot width first,
then sets the inter-group gap to 10 + slack/(groups−1),
slack being the region's width less the packed width.
Tiles, connectors and labels are untouched by
construction: everything downstream derives from groupX
and the slot width. Measured on the built geometry:
the Warlock tree's gaps land at 34px and 34px against a
measured intra-group gap of 10, and the last group's
right edge is flush with the region's 596. Legacy's
three trees total exactly 596 — slack zero — and its
gaps read 10 and 10, its placement byte-for-byte what
it was; the exclusion is arithmetic, not a carve-out in
code.

§1c — Expand's anchor now derives from BAND_Y: the
button's top sits at −(BAND_Y − 22 − 2) = −552, its
bottom at −574, 2px clear of the panels above and 2px
clear of the band's top below, so the code states the
relation — the button ends before the band begins — in
both states. The desk check's rejected shapes stand
rejected: the button did not move seats, and the
template's track was not touched. One harness debt paid
to prove it: the stub's template ScrollBar carried no
geometry at all, so it now models the template's
construction — the bar's rect derived from its scroll
frame's rect at read time, a 16-wide strip down the
frame's right edge, head at the frame's top — following
the frame when the band resizes.

## Bench

New section S31 (an IIFE, like S28–S30). §1a: the glyph
ALLOWLIST SWEEP — a state machine over the payload
files (S13's list) extracts every string literal,
comments skipped, decodes each literal's non-ASCII
characters as UTF-8, and classifies them: proven
{· U+00B7, — U+2014} passes; watched {… U+2026,
• U+2022} is NAMED in the row's output and does not
fail; anything else fails the row by name, file and
codepoint. The brief's honesty is the section's own:
the sweep is a tripwire, not a proof — the harness
models a string as a byte count, glyph coverage has no
representation in that model, and only a screen can
prove a glyph renders. What the sweep converts is the
class: from invisible to gated. The round's run names
the watched set in its output ("• (U+2022),
… (U+2026)"). The captions as built are also read
straight off a fresh Build — "< Left panel" /
"Right panel >" — pinning the page-build path's strings
before any refresh overwrites them. §1b: per-panel
group spans read from built tile rects; each inter-
group gap ≥ 3× the measured intra-group gap and
≥ 30px; the last group's right edge equal to the
region's width; every tile inside the region; the
connector-endpoint relation re-run against the new
origins on the Warlock tree (count == catalogue edges,
every endpoint matched). On the Legacy capture fixture:
the gaps equal the 10px floor exactly, and the
tiles-inside-region rows stand unchanged. §1c: the two
zone equalities (2px / 2px) from built rects; Expand's
rect disjoint from the scrollbar's rect in four states
— standing and expanded, bar forced shown and forced
hidden — with the head's top strictly below Expand's
bottom and equal to the band's top in each; the rect
unchanged after the expand/collapse round trip; and
the Legacy-shaped case: the legacy band fits whole, its
bar hides itself, and its Expand sits at the same
page offset as the Talents page's. Standing re-pins:
S30's Copy-label rows to "Copy >" / "< Copy" and its
caption rows to "< Live" / "Sandbox >"; the seven
version pins (S11/S12/S14 ×3/S20 ×2) to 1.0.22.

## Sabotage evidence

Each mutation applied to a scratch copy of the finished
tree in /tmp, the suite run there, the scratch deleted;
the real tree re-verified green (1002/0) and untouched
afterwards.

- §1a — the triangles restored at the Copy site only:
  the sweep row fails BY NAME, naming both offenders
  with file and codepoint ("UI.lua: ▸ (U+25B8);
  UI.lua: ◂ (U+25C2)"), and S30's two Copy-label rows
  fail with it (999/3). One site is all the class
  needs; the gate catches it at the string, before any
  screen has to.
- §1b — the gap term reverted to a fixed 10: the
  gap-relation rows fail BY NAME on both panels ("gaps
  10.0,10.0 vs intra 10"), and the flush rows fail with
  them — the last group back at 548 of 596, the unspent
  slack restored (998/4). The Legacy rows still pass on
  the sabotage, as they must: Legacy is a no-op under
  both formulas.
- §1c — the anchor returned to −BANDHEAD_Y − 2: the
  disjoint rows fail BY NAME in all four states, and
  the failure output reproduces the desk check's
  overlap to the pixel — Expand's bottom at 785 against
  the bar's top at 781 (the 4px dip), x-overlap
  1616..1632 (the 16px head) — with both zone rows
  failing beside them (992/10). The live fault,
  reproduced on the bench, caught by the rows built
  for it.

## Shared self-check (six points)

1. Displayed versions read from the .toc, none
   hand-typed; the .toc Version field reads 1.0.22.
   PASS.
2. README status line reads "version 1.0.22";
   CHANGELOG carries a 1.0.22 section whose words are
   the What's New 1.0.22 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded
   durable home (tests/run.lua in this folder): 1002
   passed, 0 failed. PASS.
4. Build matches the settled record: FIX-1022-BRIEF.md
   item for item — §1a the five sites in ASCII, nothing
   else about the labels changed; §1b the slack spent
   into the gaps only, Legacy a proven no-op; §1c the
   anchor derived from BAND_Y, the button in its own
   row. Adapter/Model/Titan/Summary byte-identical to
   1.0.21; the write-call grep stays empty across the
   payload; no SlashCmdList assignment anywhere in the
   payload; no ▸/◂ character remains in the payload.
   PASS.
5. Open items match reality: 1.0.22's live proof rides
   Thaxtin's next pull (the brief's §3 list — plain
   arrows and no hollow boxes; the class trees standing
   apart on both panels, judged by his eye; Legacy
   unchanged, as expected; Expand never under the
   scrollbar's head). The atlas live-check from 1.0.21's
   list is STILL OWED and is not part of this round's
   claims (brief §2): the first time he searches, do the
   matches wear the magnifier badge — the family-drawn
   fallback is decided on that evidence. The
   import/export live test is still owed (his session).
   The Apply build follows as its own gated build;
   GAP 3 / GAP 4 still gate any publish. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no note
   kinds and removes none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

No ledger line moves in this round, considered line by
line: §1a restores the label strings 1.0.17–1.0.20
shipped and gives the 1.0.21 captions the same pair —
L03's substance (Copy both ways) and the L03/L04/L09
placement amendments of 1.0.21 stand exactly as filed;
§1b changes where group slots start inside the tree
region — placement within the settled tree drawing,
tiles/connectors/labels derived as before — and §1c
moves one button's anchor inside its own row. Neither
touches a line's substance, so neither is filed as an
amendment. DEFAULTS.md re-checked: no default value
moved (this build changes strings, one layout term and
one anchor — nothing stored); its header now reads
1.0.22.

## Not in this build

- The atlas live-check and any family-drawn magnifier
  (decided on the live evidence, when it lands).
- Legacy tree separation (a wider panel — window width,
  the middle strip and the band's columns all hang off
  PANEL_W; a separate conversation, flagged in the desk
  check rather than smuggled into this fix).
- Apply / any write path (its own gated build, next).
- Titan.lua (unopened; the L53 residual, the §17
  AddControlVars delegation and the right-click
  reconciliation ride the parked menu build).
- The minimap right-click menu and tooltip click lines
  (the parked menu build; §17 is its shape).
- The outer frame's §1 backdrop divergence (a standing
  item on this desk, its own small round).
- The standing "?" unresolved-icon item (pre-existing).
- Publishing (not asked, not done).

# ITCH 1.0.23 — tree nameplates, live headers, state colours, box instructions, follow wording (2026-12-20)

Stacked on 1.0.22 (1495424, HQ gate-cleared and
live-proven whole). Five items from Thaxtin's 1.0.22
live pass, built exactly per FIX-1023-BRIEF.md, cleared
whole by HQ with both desk proposals accepted (the §1b
tie/empty rule, the §1c state-colour mapping). Suite:
1177 passed, 0 failed (was 1002 at 1.0.22; new section
S32 carries the round's rows; the S26 no-lock pin and
S30's complete-sentence pin are re-pinned to the follow
wording, and the seven standing version pins to 1.0.23).
Luacheck (family invocation, wow.luacheckrc): 0 errors
on all 17 files; 367 warnings (was 347), the growth in
the new test code's long literals, all in the standing
warning classes; Model.lua checks fully clean.
Adapter.lua, Titan.lua and Summary.lua are
byte-identical to 1.0.22 (md5 665bee7f…, 4f49c18f…,
12750470…). Model.lua moved only where the brief opens
it — the AutoName composition and the three divergence
reasons, verified by diff against the 1.0.22 clone; the
payload changes are UI.lua, Model.lua, Core.lua and
the .toc. The write-call grep stays empty across the
payload; no SlashCmdList assignment anywhere; no
▸ or ◂ character anywhere in payload or tests.

HQ's note for the book, recorded at the gate: the
plates' accents stand as a directed, confined
functional marking — the same class as the middle
column's figures — not a general licence for coloured
text. The accent appears on a plate's name and its
underline, and nowhere else; the state colours appear
on the state word's two seats, and nowhere else.

## What changed

§1a — the nameplates (Treatment A, Thaxtin's pick on
the mock). RenderTree's group labels become plates: a
BACKGROUND texture in the mock's ground (#17171d)
spanning the group's 1.0.22 slot, the name centred on
it at GameFontNormal in the position's accent (1 violet
#b894f2 / line #9a76d6, 2 magenta #e58ac2 / #c05a96,
3 ember #f09a58 / #d97c36), a 2px accent underline
along the plate's bottom edge, and the tally after the
name in cream from Model.Split — recomposed on every
RenderTree, so the tally is realtime by construction.
The label band grows 16 → 20 (zoneTop/zoneH move
together; tiles and connectors follow by derivation).
Both panels, both tabs, accents by catalogue position.

§1b — the headers. Panel:Refresh composes the title at
every Refresh as <first segment> — <top tree> —
<a/b/c>, the tail from Model.AutoName (the one
composition, as briefed) recomputed from the build's
current points, so the header moves with every edit on
both panels. First segment: the state word for Live
and Sandbox; for an import, the source it arrived with
— read off the stored label's AutoName tail, which the
header strips and recomposes — or the name an ITCH
string carried, standing in the source's seat; for a
save, its save name. The stored build.label is never
rewritten: it still seeds the Save suggestion and the
carried name. AutoName gains the tie/empty clause
(HQ accepted as argued): a tree is named only when one
strictly leads — "Imported — 2/2/0", "Sandbox — 0/0/0"
— and the panel falls back to the stored label verbatim
only in the no-catalogue state, where no tail can be
composed. The sandbox title no longer carries the
"copy of your live build" sentence; that text survives
only in the stored label, where nothing displays it as
a title.

§1c — the state colours (the desk's mapping, HQ
accepted as argued): Live #7dd87d, Sandbox #8fd0ff,
Imported #e86a7d, Saved #e8ddc0, carried as |cff…
escapes on the title's first segment and the
sub-label's leading word, one mapping keyed on
build.source. The labels' SetTextColor tiers are
untouched (gold title, cream sub-label — S20's rows
stand), so the colour rides the words themselves and
a change of state recolours both seats at the Refresh
that changes it.

§1d — the instruction blocks. Both transfer popups
carry the brief's exact text in a shared seat directly
under the title (the EXPORT_BLOCK / IMPORT_BLOCK
constants in UI.lua). The shared frame is built once,
so the seat is measured once, there: the taller of the
two blocks at the block's width and font (108px on the
bench's model — the export block), and the frame
height is 300 + that seat in both popups, which is
what the brief's relation (height = 300 + the block's
measured height) requires of a frame the two popups
share. The note and Close are seated by their distance
from the frame's bottom (−248 / −268 less the seat),
so their bottom relation never moves; Import's and
Export's controls shift down by the seat; Save and
Load inherit the taller frame with their controls
unmoved and no block. The import box's old one-liner
is gone — the block replaces it; the note starts blank
and carries only a refusal's reason, as the export
note keeps its name and ready-to-copy reports.

§1e — the follow wording. Thaxtin's sentence stands
verbatim in the talents no-lock state; the brief's ten
enumerated sites carry their drafted replacements
(the follow row's five states, the lock-a-save status,
the Load row's Follow button and note, the Lock and
Auto tooltips, the About body, the 1.0.0 What's New
line, and Model's three divergence reasons). The
named survivors stand untouched: the four historical
What's New entries and the "guide-sentence" log tag.
One judgement call, recorded: the tag's companion log
MESSAGE ("search box anchor unreadable; guide sentence
kept full width") is an internal diagnostic string,
never displayed; it now reads "follow sentence" so
the sweep's survivor set is exactly the brief's named
set — the tag itself, the named survivor, is
unchanged. No code identifier was renamed; Legacy's
points sentence is untouched. The 1.0.23 What's New
entry and CHANGELOG carry the round in identical
words, five paragraphs, none using the old word.

## Bench

New section S32 (two IIFEs, like S28–S31). §1a: per
panel and group, the plate's centre against its tile
span's centre read from built tile rects, plate width
against the label's seat width, underline span, the
three colours read off the built widgets against the
palette, the label text against Model.Split — on both
tabs and both panels — plus the plates standing as one
centred block in the region, and the tally moving with
a scripted five-point edit while the other trees' and
the other panel's tallies stand. (The width is proven
as plate == label seat == underline plus the centre
relation: the slot's pixel width is groupCols × cellW,
a code quantity the bench cannot re-derive from tile
centres, because the posX mapping makes centre spacing
differ from cellW — measured on the fixture: centres
~50.5px apart inside a 48px cell. The centre relation
is the geometric heart and it is asserted exactly.)
§1b: the plain title (escapes stripped) equals
AutoName's product for the same first segment, live
and sandbox, before and after an edit that moves the
lead; the tie rule at the Model and in a panel; the
empty build; a carried name round-tripped through
ITCH's own string, holding its segment while an edit
moves its tail and names a tree; a save holding its
name the same way; the stored label byte-identical
after every Refresh. §1c: the escape prefix on both
seats for all four states, and one panel's three
states carrying three different title colours in
sequence. §1d: both blocks' texts equal the brief's
words read from the built frame; frame height ==
300 + seat; the seat == the taller block's measured
height; note and Close anchor offsets at the bottom
relation; the export editbox's bottom above the
note's top; a refusal's reason still landing in the
note under the block; Save/Load opening in the taller
frame with an empty block. §1e: the follow row in its
five states (no-lock, following, following with no
status, complete on Legacy, diverged) carrying no
"guide" in any state; the no-lock sentence equal to
Thaxtin's, character for character; Legacy's points
sentence standing; and the payload sweep — S31's
extractor duplicated — finding "guide" in exactly the
five named survivor literals and counting all five
present. Standing maintenance: S26's pin and S30's
complete-sentence pin re-pinned to the follow wording;
S30's long-sentence fixture lengthened (its lock
description grew a clause) because the briefed §1e
wording made that sentence honestly shorter than its
width — the row's premise (a sentence longer than its
room, wrapping) is preserved, not weakened; the seven
version pins re-pinned.

## Sabotage evidence

Each mutation applied to the built tree, the suite
run, the file then restored from a pristine copy and
verified byte-identical by md5 before the next; the
tree re-verified green (1177/0) at the end.

- §1a — the plate's anchor shifted 6px off its span:
  the centre rows fail BY NAME on both panels
  ("S32 talents left plate 1 centre == its tile
  span's centre — got 398.0, want 392.0"), 28 failures
  in the round.
- §1a — the tally frozen at 0: the realtime row fails
  BY NAME ("S32 sandbox Affliction tally moved with
  the edit — got … · 0|r, want … · 16|r").
- §1b — the tie clause struck from AutoName: the tie
  rows fail BY NAME ("S32 AutoName names no tree on a
  tie — got Imported — Affliction — 2/2/0, want
  Imported — 2/2/0"), the panel rows with it.
- §1c — Live's hex swapped for Imported's in the
  mapping: both Live rows fail BY NAME ("S32 live
  title carries the Live colour", "S32 live sub-label
  carries the Live colour") and nothing else moves.
- §1d — the export block's SetText removed: the
  presence row fails BY NAME ("S32 export block
  carries the brief's text — got , want This is this
  panel's build, …"), the seat row with it.
- §1e — one swap site restored ("Guide problem — "):
  the sweep fails BY NAME, naming the offender
  ("S32 follow sweep: the old word survives only in
  the named set — UI.lua: Guide problem — "), with
  the diverged-state rows beside it.

## Shared self-check (six points)

1. Displayed versions read from the .toc, none
   hand-typed; the .toc Version field reads 1.0.23.
   PASS.
2. README status line reads "version 1.0.23";
   CHANGELOG carries a 1.0.23 section whose words are
   the What's New 1.0.23 entry's, verbatim. PASS.
3. Regression suite ran whole, from its recorded
   durable home (tests/run.lua in this folder): 1177
   passed, 0 failed. PASS.
4. Build matches the settled record: FIX-1023-BRIEF.md
   item for item — §1a Treatment A as mocked and
   picked, palette and hexes as briefed; §1b the one
   composition with the tie rule, headers at Refresh,
   stored names never rewritten; §1c the mapping as
   argued, both seats; §1d the brief's exact texts,
   the frame grown by the seat relation, Save/Load
   unmoved; §1e his sentence verbatim, ten sites, the
   named survivors standing. HQ's accent note recorded
   above. Adapter/Titan/Summary byte-identical to
   1.0.22; Model moved only at AutoName and the three
   reasons (diff-verified); the write-call grep stays
   empty; no SlashCmdList assignment; no ▸/◂ anywhere.
   PASS.
5. Open items match reality: 1.0.23's live proof rides
   Thaxtin's next pull (the brief's §3 list — plates
   judged by his eye on both tabs; headers naming the
   top tree and moving with edits, the left panel
   included; a panel's change of state catching the
   eye; both boxes read cold, as a John would; the
   follow wording read cold). The state colours are
   the desk's mapping and stand for his live judgement,
   as the brief records. The bench fixture rebuild from
   the Lab's itchTreeCatalog capture (IPROBE v0.17.67)
   is its own later piece of work, not part of this
   build (brief §2). The Apply build follows as its
   own gated build; GAP 3 / GAP 4 still gate any
   publish. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no note
   kinds and removes none — the one log message beside
   the surviving tag was reworded, its kind unchanged.
   PASS.

## Fidelity note (against SCOPE-LEDGER.md)

Two lines move, by direction, recorded as dated
amendments in the ledger: L43 — the both-panels header
is now the design (Thaxtin's direction cures the
recorded drift); L54 — AutoName gains the tie/empty
clause, stored names never rewrite. Nothing else in
the round touches a line's substance: the plates are
presentation of the settled tree drawing (accents by
the gate's confined-marking note above), the state
colours ride existing text, the popup growth is the
briefed relation on a shared frame, and the follow
wording is wording — L42's button labels (Lock/Unlock,
Auto On/Off) are untouched, the Load row's third
button following the terminology the brief directs.
DEFAULTS.md re-checked: no default value moved — this
build changes presentation and wording only, nothing
stored, nothing toggled; its header now reads 1.0.23.

## Not in this build

- The bench fixture rebuild from the Lab's
  itchTreeCatalog capture (its own piece of work;
  gates bench certification of live strings, not live
  function).
- Apply / any write path (its own gated build, next).
- Titan.lua (unopened; the L53 residual, the §17
  AddControlVars delegation and the right-click
  reconciliation ride the parked menu build).
- The minimap right-click menu and tooltip click lines
  (the parked menu build; §17 is its shape).
- The outer frame's §1 backdrop divergence (a standing
  item on this desk, its own small round).
- The standing "?" unresolved-icon item (pre-existing).
- Publishing (not asked, not done).

## Bench fixture rebuild — 2026-12-20 (no version change; test rig only)

The Warlock catalog fixture in tests/fixtures.lua was rebuilt
from the Lab's fresh live capture: IPROBE itchTreeCatalog,
arrival 2026-12-20-1136 (five identical records; the
71542-stamped sessions used). No shipped code changed.

- Source data: tree 1116, 52 nodes / 52 entries in the client's
  listing order, with real node/entry/definition/spell IDs,
  positions, max ranks, per-node group IDs and the capture's
  eight visible edges (all type 2, sufficient). The committed
  build stays the suite's scenario (Affliction 11 / Demonology
  15 / Destruction 0, 0 unspent); the catalog lines carry no
  committed state.
- Build stamp: the fixture header records the capture's own
  figure, 71542 — NOT 71309, the build ITCH's request cited.
  The discrepancy is the client's own and is stated in the
  header, not smoothed over.
- Names: the capture's definitions came back nameless on this
  fork, so names were joined onto the capture's spellIDs from
  the 2026-12-05 research catalogue. The join is forced by
  position tier + max rank + the capture's edges (all eight
  land exactly on the research prerequisite pairs) and is
  corroborated per spell against MYTalent's live-client
  archive (spell/entry/max agree on all 52). No spellID was
  left nameless. Three names rest on tier+max+elimination
  alone, their effect-value signatures mismatching the
  research values' shape — Demonic Brand (1293695),
  Decimation (440870), Improved Health Funnel (18703) — and
  the Lab's named capture (IPROBE v0.17.71) remains the
  provenance backstop for the whole table. Fixture
  definitions carry spellID only, as this fork's
  GetDefinitionInfo does; names arrive via the Adapter's
  spell-name fallback, the live path.
- Groups: the capture's groupsRoute was "none", so the three
  display groups are inferred — the per-node group IDs every
  node of a cluster shares (11629 / 11636 / 11637), named by
  their joined members (11629 holds Improved Life Tap, so
  Affliction; Demonology and Destruction likewise) and
  ordered left-to-right. Stated as inference in the fixture
  header.
- Point gates remain MODELLED as before — (research row - 1)
  x 5 for rows 3 and below — because the capture lines carry
  no condition data. The header says so.

Suite: 1177/0 before, 1176/0 after. Rows that moved, all
class (a) — expectations that encoded the old fixture's
inventions, updated to the capture's truth; no shipped-code
regression was found:

- tests/run.lua S22 override rows: the definition lookup no
  longer uses the old fixture's synthetic defID arithmetic
  (nodeID x 100 + 1); the fixture now exports
  F.warlockDefByNode keyed by the real definitionIDs.
- S3 prereq reason: the Amplify Curse -> Curse of Exhaustion
  edge is type 2 in the capture, so the refusal carries the
  sufficient-rule message ("requires one of its preceding
  talents first"), not the type-3 message naming the parent.
  The refusal itself is unchanged.
- S16 Warlock coda rewritten: the old fixture stamped
  Intensity -> Pyroclasm type 3 and the coda asserted the
  full-rank refusal on it. The capture types every Warlock
  edge 2, so the coda now asserts the sufficient rule on the
  real tree (unranked refuses; one point opens). The
  full-rank rule stays covered in depth on S16's synthetic
  catalog. Net row count -1 (two message rows became one).
- Harness stub-semantics fixes (the rig, not the fixture):
  Widget:SetRotation is now modelled and GetRect returns a
  rotated texture's axis-aligned box about its centre, and
  the (CENTER, TOPLEFT) / (CENTER, TOPRIGHT) anchor pairs
  now centre the widget on the anchor point as the client
  does. Without these, S26's connector-centre row measured
  the unrotated, mis-anchored box of UI.lua's rotated
  connector lines — the shipped drawing was never wrong;
  the old fixture's geometry simply never pushed the
  modelled box outside the region.

Live-string re-run against the rebuilt catalog (IE.Parse):
Wowhead, Mobalytics and the ITCH string all ACCEPT and agree
talent-for-talent — 14 / 17 / 0 = 31, with Improved Bane of
Agony at rank 2 in its live place (the old fixture decoded
Fel Concentration there). The Icy Veins string still REFUSES
on the bench: its sequence replays the live build's carried
order verbatim (EncodeIcyVeins writes build.order as-is;
ParseIcyVeins replays point-by-point), all 17 Demonology
points land first, and its first Affliction placement is
Improved Bane of Agony — refused by the fixture's modelled
10-point gate with 0 Affliction points spent. Two honest
limits on that verdict: the gate figure is the fixture's
model, not captured data, and Jason's live import of this
same string succeeded on the real client — so the mechanism
is proven in the shipped code, but whether it can bite live
turns on the real gate values, which neither the capture
nor the fixture carries.

## 1.0.24 — 2026-12-20 (FIX-1024-BRIEF.md, HQ cleared whole)

One item: the Icy Veins encoder can no longer hand out a
string ITCH's own importer refuses. `EncodeIcyVeins`
(ImportExport.lua, the only payload function opened) is
now verify-then-carried, exactly as briefed:

1. A carried order is replayed on a scratch build through
   the parser's own path — `Model.TryAddPoint` with
   `Model.EntryForAdd`, the calls `ParseIcyVeins` makes —
   and kept only when the replay reproduces the build's
   rank set exactly (both directions: every wanted node at
   its rank and entry, and no extra node), the standard
   `DeriveOrder` applies to its own output. A clean, exact
   replay is emitted VERBATIM — byte-identical to before.
2. On any doubt — a refusal at any step, or a replayed set
   that differs (a stale or partial order) — the encoder
   falls back to `Model.DeriveOrder`, the existing
   machinery.
3. If derivation also fails, the encoder returns the
   existing can't-place error and produces no string.

The encoder stays pure (the replay runs on a scratch; the
build, its order and its `orderDerived` flag are never
mutated — a bench row asserts it). `ParseIcyVeins` is not
opened: it SHOULD keep refusing genuinely rule-breaking
sequences. `Model.lua` is not opened: `DeriveOrder`,
`TryAddPoint`, `EntryForAdd` are reused as they stand.
The other four formats do not move, either direction. The
encoded rank set never changes — only the placement
sequence, and only for builds whose carried order fails
verification. Derive-always was weighed and rejected in
the brief: derivation is a function of the rank set alone
and would rewrite the real placement sequences of builds
that round-trip today.

### One in-build judgement call, surfaced plainly

The brief's master row names the empty build among its
instances, under the disjunction "the can't-place error
(unplaceable sets only), or a string IE.Parse accepts".
Desk check before building: neither branch holds for the
zero-point build as the code stood — `DeriveOrder`
returns an empty order for it, the encoder emitted a bare
"#tc-", and the parser's hash gate (one character
minimum) refuses it: another emitted-but-refused string,
in this defect's own family. No string the parser accepts
decodes to an empty build (one character is one point),
and §2 freezes the parser — so the only lever the brief
leaves is the encoder. The encoder now declines the
zero-point build with the existing can't-place error
rather than emit a string ITCH refuses. The invariant
and the parser freeze are the brief's load-bearing
clauses; the deviation is from the master row's
parenthetical only, and it is recorded here rather than
smoothed over. A bench row asserts the decline by name.

### Bench rows (S33, new; suite 1176 → 1214, +38)

- The live-build fixture (new): Thaxtin's live build,
  14 / 17 / 0, constructed by direct assignment in the
  live read's shape with its carried order verbatim —
  the sequence the real Icy Veins string records,
  decoded at the desk against the rebuilt fixture: all
  17 Demonology placements first, its first Affliction
  placement Improved Bane of Agony. The fixture's shape
  is itself asserted by relation (split 14/17/0; first
  17 order entries all Demonology; entry 18 is Bane).
  Its round-trip row fails before the fix and passes
  after; a companion row asserts the fallback actually
  re-sequenced it (the decoded order differs from the
  carried order) and one asserts encoder purity.
- The master row over every constructible build: the S8
  sandbox build, the fixture's committed scenario build,
  the three rank-import products of the real strings,
  the smallest legal set reaching a single deep talent
  (Bane of Agony behind its 10 gate points, nothing
  else), a carried order scrambled into illegality over
  an unchanged rank set (Bane moved to the front; a
  companion row asserts the emitted sequence is legal at
  its head), and a partial carried order (3 placements
  for 24 points; a companion row asserts the emitted
  sequence carries every point).
- Byte identity (pins, bookkeeping): golden Icy Veins
  strings recorded from the PRE-fix encoder for the S8
  sandbox build and the Wowhead-import product; the
  post-fix encoder reproduces both exactly.
- The four real strings parse as recorded: Wowhead,
  Mobalytics and the ITCH string accept and agree at
  14 / 17 / 0 with Improved Bane of Agony at rank 2;
  the real Icy Veins string's bench refusal stands
  unchanged, reason and all — the parser is untouched
  and that refusal is the modelled-gate artifact the
  fixture rebuild's notes record.
- The decline branches: an unplaceable rank set (Wrack
  alone, direct assignment) and the zero-point build
  both return the can't-place error, never a string.
- S8's standing refusal rows are untouched and green:
  the parser's discipline stands.

### Sabotage evidence

On a scratch copy (deleted after), the encoder restored
to verbatim-carried — verification and fallback removed,
the pre-fix shape: the live-build fixture's round-trip
row fails BY NAME ("S33 live-build fixture: icyveins
round-trips — that Icy Veins build breaks the tree's
rules: Improved Bane of Agony needs 10 points spent in
Affliction first (this build has 0 there)"), with the
fallback, scrambled, partial and both decline rows
beside it; the byte-identity pins still pass, as they
must — they are the pre-fix strings. (Two S20 rows also
failed in the scratch only because the scratch copy
omitted the font files; the shipped drawing was never
involved.) The real tree re-verified green (1214/0)
after the scratch was deleted.

### Cargo riding this commit

The bench fixture rebuild (tests/fixtures.lua,
tests/run.lua, tests/harness.lua and its BUILD-NOTES
entry above) was uncommitted in the working tree; it
rides this build's commit as cargo, labelled — it is
the defect's evidence base, not part of the fix. The
fix's own rows (S33) are added on top of that state.

## Shared self-check (six points)

1. Displayed versions read from the .toc, none
   hand-typed; the .toc Version field reads 1.0.24.
   PASS.
2. README status line reads "version 1.0.24";
   CHANGELOG carries a 1.0.24 section whose words are
   the What's New 1.0.24 entry's, verbatim (verified
   line for line). PASS.
3. Regression suite ran whole, from its recorded
   durable home (tests/run.lua in this folder): 1214
   passed, 0 failed (1176/0 at the round's start, the
   rebuilt fixture aboard). PASS.
4. Build matches the settled record: FIX-1024-BRIEF.md
   item for item — verify-then-carried in
   EncodeIcyVeins only; ParseIcyVeins unopened;
   Model.lua byte-identical to 1.0.23 (md5
   7cd90ad066f622da0f1ae3a418827d63), as are Adapter
   (665bee7f…), Titan (4f49c18f…), Summary (12750470…)
   and UI (79de9e79…); ImportExport.lua is the one
   payload file the fix moves (Core.lua carries only
   the What's New entry); the master row leads the
   bench; the pins hold; the sabotage fails by name;
   luacheck 0 errors on all 17 files (406 warnings —
   the growth over 1.0.23's 367 is long-literal lines
   in the new S33 test code, the standing class); the
   write-call grep stays empty; no SlashCmdList
   assignment in the payload; no ▸/◂ anywhere. The one
   deviation from the brief's letter — the empty
   build's decline — is recorded above with its desk
   evidence. PASS.
5. Open items match reality: 1.0.24's live proof rides
   Thaxtin's next pull (the brief's §3 list —
   re-export the Icy Veins link from his live build and
   re-import it, expecting Imported, no refusal, the
   identical build back; stated honestly in the brief
   that live may show no visible difference, his live
   import of the old string having succeeded). The
   Lab's condition-data capture is still owed; when it
   lands, the fixture's modelled gates are replaced by
   captured ones and the real Icy Veins string's bench
   refusal is re-examined on real data. The Apply build
   follows as its own gated build; GAP 3 / GAP 4 still
   gate any publish. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no note
   kinds and removes none (the encoder makes no Note
   calls). PASS.

## Fidelity note (against SCOPE-LEDGER.md)

No ledger line moves. The fix is a correctness fix
inside the settled import/export design: the formats,
their shapes and the naming rules (L47, L54) are
untouched; what changes is that one encoder now holds
its output to the standard the brief records. DEFAULTS.md
re-checked: no default value moved — nothing stored,
nothing toggled; its header now reads 1.0.24.

## Not in this build

- Apply / any write path (its own gated build, next).
- The fixture's modelled gates (replaced when the Lab's
  condition-data capture lands; a cargo update, not a
  build).
- Titan.lua (unopened; the parked menu build carries
  its items).
- Publishing (not asked, not done).

## 1.0.25 — 2026-12-20 (FIX-1025-BRIEF.md, HQ cleared whole; §1d struck)

Nine standing items, all in UI.lua except where noted.
§1d (the More menu's outside-click dismissal) does NOT
build — it was struck at clearance, and its subject is
removed whole by §1i.

1. **§1a Popup restructure.** The four popups are fitted
   per popup again. The working parts return to their
   pre-1.0.23 seats (Export: format buttons −44, box −120;
   Import: box −44, button −150; Save: name box −44, Save
   button −84; Load: rows from −44 at the 26 pitch under
   the standing cap). The note joins the stack 10 below
   the last working part's bottom, RESERVING two lines at
   GameFontNormalSmall/532 whether or not its text fills
   them (the note FontString carries the reserve as its
   height, so the reserve's bottom is a real stack edge);
   the instruction block seats 10 below the reserve at
   GameFontNormal; the frame's height is the stack's
   bottom + 12, set per opener by the new PopupFit. The
   export block is line-broken (one format per line) with
   only the brief's flagged connective movements; the
   import block's text is byte-identical to 1.0.24's.
   `UI.popupSeatH` and the one-shared-seat construction
   die; the two block heights and the note reserve are
   measured once at GetPopup on scratch FontStrings.
   With no saves, Load's note seats where the first row
   would have seated (−44).
2. **§1b Minimap tick to the guide bar.** The tick is
   built per panel page in BuildGuideBar: a
   UICheckButtonTemplate CheckButton (24×24) anchored
   TOPLEFT to the page's Auto button's TOPRIGHT + (8, 1),
   its label at the tick's TOPRIGHT + (2, −4),
   GameFontNormalSmall, "Show the minimap button". Same
   store key, default and ApplyVisibility call as the
   footer tick made; each page's tick re-syncs from the
   key in ShowPage. The window-level construction and
   the UI.minimapTick / UI.minimapTickLabel exposures
   are removed, and SetBandExpanded's re-anchor block
   with them — the band can no longer reach the tick.
3. **§1c House X on all four popups.** A
   UIPanelCloseButton at TOPLEFT (frame width − 34, −6)
   — the main panel X's seat relation exactly — hides
   the popup frame; the labelled Close button is
   removed. Exposed as UI.popupCloseX, like the other
   popup parts.
4. **§1e Doubled tail.** In Refresh's saved branch, the
   tail AutoName is about to append for the build as it
   stands is recomputed (AutoName with an empty first
   segment returns exactly the appended part); when the
   stored label ends with that exact string, the first
   segment is the label minus it, and the composition
   appends it back — header == stored name, tail once,
   the colour boundary where a bare-named save puts it.
   Bare names, other builds' tails and edited saves
   stand whole and gain the true tail. Stored names are
   never rewritten.
5. **§1f Follow everywhere.** The seven enumerated
   sites: the panel button reads Follow / Unfollow; its
   tooltip "Follow a build as you level, or unfollow
   it."; the top sentence's "Press Follow"; the
   load-as-follow status "set as"; the Load note's
   "Follow sets it"; the Auto tooltip's new wording;
   the About text's "follow a build as you level". The
   survivors stand untouched: the three historical
   What's New entries (Core.lua), "Spell Lock"
   (EffectDB_Warlock.lua), InCombatLockdown. Code
   identifiers (Guide.Lock, page.lockBtn) do not rename.
6. **§1g The seat rule.** At Panel:SetBuild: a
   live-sourced build seating in the right panel is
   converted at the seat — a clone with source "sandbox"
   and the startup label for the panel's kind
   ("Sandbox — copy of your live build" / "Sandbox —
   copy of your live Legacy"). Left seatings and every
   other source are untouched; the follow target is not
   a seating and is never converted (a bench row locks
   the live build itself and seats around it). The
   OnTileClick live refusal now stands for the left
   panel only; a right-panel click is judged by the
   edit rules. EnsurePageLoaded was NOT folded (it
   seats sandbox builds only); Panel:Undo assigns
   directly and can never restore a live build into the
   right panel — its stack only ever holds that panel's
   own seatings and edits, all post-rule.
7. **§1h The marker is the game's own glow.** The
   tile's highlight is now the ClassTalents
   SelectableGlow construction, verified against the
   client source on disk (Blizzard_TalentButtonArt.xml
   / Blizzard_ClassTalentButtonTemplates.xml): atlas
   talents-node-square-greenglow, ADD blend, CENTRE on
   the tile, 69px at the 40px tile (the template's
   62-over-36 proportion, computed from the tile size),
   OVERLAY 0 under the rank text's new OVERLAY 2, and a
   repeating alpha pulse in the SelectableGlow register
   (0 → 0.15 over 1s OUT, back over 1s IN), played while
   the marker is shown. The ActionButton border file is
   retired from the tile. The corner-badge fallback was
   NOT invoked — the brief reserves the atlas question
   to Thaxtin's §3 live check.
8. **§1i Panel button layout.** Panel.new builds per
   side from a defs list. LEFT: Copy ("Copy >", its
   handler verbatim, new tooltip), Export, Save.
   RIGHT: Clear, Undo (handlers and tooltips verbatim —
   the 1.0.12 fix rides along), Import, Export, Save,
   Load — the dead menu's order, each opener bound to
   the right panel, tooltips as briefed. The Live
   buttons, the right's Copy, the left's Clear/Undo and
   the More construction (GetMoreMenu / ToggleMoreMenu
   / HideMoreMenu, and ShowPage's dismissal call) are
   removed whole. Stacks are built at the standing
   54-wide / 26-pitch and vertically centred: the first
   button's offset derives from the stack's own span —
   left −200, right −161 at the 474 column. One
   construction, both tabs.
9. **§1j The explanation line.** A static GameFontNormal
   line in the guide bar, both tabs, the brief's exact
   text, left-aligned at bar x 0 with its top at −64,
   spanning the bar's width read from the bar itself.
   UI.Build measures it once on a scratch FontString
   before sizing anything; the growth (height + 4) is
   applied to FIXED_STACK derived from the base stack
   (see judgement call 2), the bar stands 66 + growth,
   the panels and columns seat at −(76 + growth), the
   band heading and band ride down by the growth, and
   the band's standing height falls by the growth with
   its bottom unmoved. RefreshGuideBar never touches
   the line; it stands in every follow state.

### In-build judgement calls, surfaced plainly

1. **The "press Live on a panel" sentence — built as
   briefed, flagged for HQ.** RefreshGuideBar's
   locked-but-no-status sentence still reads "Following:
   … — press Live on a panel to see your progress toward
   it." It names a button §1i removes. The brief does
   not enumerate the string (§1f's seven sites do not
   include it, and §2 protects the follow sentences as
   §1f leaves them), so it was NOT rewritten. The state
   is nearly unreachable after §1i — the left panel
   always holds the live build after first load, so the
   no-status sentence needs a follow locked while NEITHER
   panel holds live — but S32 pins the sentence verbatim
   in a test-driven state, so the words stand in the
   payload until HQ directs a replacement.
2. **The FIXED_STACK growth is derived, not
   accumulated.** The first implementation added the
   growth into the file-local FIXED_STACK inside
   UI.Build; the suite's frame-reset sections (which
   nil UI.frame and rebuild) exposed it — each rebuild
   shrank the band by another growth. The shipped
   construction derives the grown stack from the base
   (WIN_H − BAND_H) on every build, so any number of
   builds produce the identical window. The client
   builds once; the bench's rebuilds are the stricter
   standard and the code meets it.
3. **The version surfaces ride the standing pattern.**
   The brief drafts no What's New text; the per-build
   pattern (1.0.24's self-check, points 1–2) carries
   them: a 1.0.25 What's New entry written in the
   player's register — worded to keep both standing
   word sweeps clean (it names the follow feature only
   as Follow, and does not use the retired guide word)
   — the CHANGELOG section carrying its words verbatim
   (verified line for line), the README status line,
   and the DEFAULTS header. No default value moved.
4. **The harness learned one anchor pair.** §1b's tick
   anchors TOPLEFT→TOPRIGHT, a pair the harness's
   GetRect did not model (it fell to a wrong default).
   The branch now models the client's geometry for the
   pair (left = relative right + x, top = relative
   top − y), commented in the harness's own style; the
   pair's only earlier users (the node tooltip, the
   banner centre slice) assert no rect through it, so
   no standing row moved.
5. **Standing rows re-pinned or retired, each named.**
   S20: the footer/tick row re-expresses as the footer
   reserve holding nothing, the tick parented to the
   talents guide bar. S22(e): the pre-read proof
   re-points at the LEFT panel (its right-panel live
   seating is the abolished pattern). S23(d): the left
   panels' Clear/Undo rows retire with their buttons;
   the right panels' rows carry Clear and Undo on both
   tabs, undo-after-clear included. S23(e): the panel
   seat re-pins to the relation (bar bottom − 6).
   S24: the swapped-arrangement block is replaced —
   that arrangement is what §1g abolishes; the heading
   derivation is proven on an imported right panel.
   S26: the census rewrites to the §1i stacks; the band
   pins carry the growth; (d) re-pins to Follow /
   Unfollow; (e)'s More rows retire, its hover rows
   re-point at the left Copy. S27: the tick-distance
   rows re-express as the page tick's rect identical
   standing / expanded / collapsed; the expanded-band
   pin carries the growth. S29: the stack local carries
   the growth (the four band rows are its relations,
   unchanged in shape). S30(c): the parenting and width
   rows re-pin per side; the right copy-label row and
   the More anchor rows retire; the shift row
   re-expresses (the band's two shares are 26 less the
   growth; the tree's and panel's stand); the binding
   rows re-prove on the surviving buttons, the left's
   Clear/Undo and both Live rows and the right-to-left
   Copy row retired. S32(d): rewritten whole per the
   brief's direction; S32(e): the no-lock sentence pin
   re-pins "Press Lock" → "Press Follow" (bookkeeping
   under §1f). Version pins (S11, S12, S14, S20) move
   to 1.0.25 as every round's do.

### Bench rows (S34, new; suite 1214 → 1347, +133 net)

Per item, as relations read off the built window: §1a —
Legacy's one-format export at its seats, Load fitted to
its rows (note 10 under the last row, frame = stack +
12), on top of S32(d)'s rewritten seat/fit/shortness
rows. §1b — per page: parentage, the anchor record
(TOPLEFT→TOPRIGHT, 8, 1), the rect relations against
Auto, the label's kept relation and text; the click
writing the one key and applying visibility both ways
(read through this instance's own Minimap.Create
handle — the suite loads the addon more than once and
the ITCHMinimapButton global belongs to whichever
instance created one last); the shown page's tick
re-syncing from the key. §1c — per popup: the X's
parentage, its seat relation read against both frames'
widths, no Close-labelled button among the children,
the X hiding the frame. §1e — the four name cases
(suggested name whole and once, bare name, another
build's tail, an edited save) plus the stored name
never rewriting. §1f — both tooltips verbatim, the
load-as-follow status, the Load note, the About text,
and the word sweep over every payload literal (a
maximal letter-run match, so "Warlock" never
false-fires): no site outside the four named survivors,
and all four survivors found. §1g — conversion at the
seat on both tabs with the startup labels, left
untouched, saves and imports keeping identity, the
right click judged by the edit rules, the left refusal
standing, copy-across landing as the sandbox copy with
its points whole, the follow target never converted.
§1h — exactly one marked tile; atlas, blend, no file
texture, no blanket anchor; centre == centre on both
axes; the halo proud at the template proportion; the
marker under the rank text; the pulse playing with the
SelectableGlow's two fades; an unmarked tile's marker
asleep; Legacy tiles through the same construction.
§1i — the census on both pages, the stacks' order, the
centring equality per stack, the More construction
gone whole, all six opener bindings by popup title, all
eleven tooltip texts verbatim. §1j — per page: the
line's parentage, text, font, width == the bar's, one
line's height against a fresh one-line string, the
bar's growth == the line + 4, the panels seated off
the bar's bottom; the standing band == BAND_H −
growth with its bottom 28 off the page's bottom; the
line static across a lock/unlock cycle.

### Sabotage evidence

On scratch copies (deleted after), one per item, each
failing BY NAME: §1a — the block reseated at the old
under-title seat: "S32 export block seats 10 under the
note's reserve" and its import twin fail, with the
shortness row beside them. §1b — the tick reparented to
the window frame: "S34 §1b talents tick's parent is the
guide bar" (and legacy, and S20's re-pointed row) fail.
§1c — the X reseated at the old Close seat: "the X
wears the main X's seat relation" fails on all four
popups. §1e — the suppression removed: "S34 §1e header
under the suggested name is the name, once" fails
showing the doubled tail ("testing — Affliction —
10/2/0 — Affliction — 10/2/0"). §1f — "Press Lock"
restored at the sentence: the S32 verbatim pin and
"S34 §1f sweep finds no site outside the survivors"
fail. §1g — the seat conversion disabled: the §1g
conversion, label and copy-across rows fail (and S30's
re-pointed copy row with them). §1h — the marker
restored to the full-tile border form, blend call
removed with it: the atlas, blend, file-texture and
halo-width rows fail. §1i — a "Live" button restored to
the left stack: the S26 and S34 census rows fail on
both pages, the centring rows with them. §1j — the
line edited to repeat the sentence's clause: "S34 §1j
talents line is the brief's text" (and legacy) fail.
The real tree re-verified green (1347/0) after the
scratch copies were deleted.

## Shared self-check (six points)

1. Displayed versions read from the .toc, none
   hand-typed; the .toc Version field reads 1.0.25.
   PASS.
2. README status line reads "version 1.0.25";
   CHANGELOG carries a 1.0.25 section whose words are
   the What's New 1.0.25 entry's, verbatim (verified
   line for line). PASS.
3. Regression suite ran whole, from its recorded
   durable home (tests/run.lua in this folder): 1347
   passed, 0 failed (1214/0 at the round's start). PASS.
4. Build matches the settled record: FIX-1025-BRIEF.md
   item for item — the nine standing items as written,
   §1d struck and unbuilt. Adapter.lua, Model.lua,
   Titan.lua, Summary.lua and ImportExport.lua are
   byte-identical to 1.0.24 (md5 665bee7f…, 7cd90ad0…,
   4f49c18f…, 12750470…, c01cf50c…) — §2's unopened
   files unopened; UI.lua is the payload file the round
   moves (Core.lua carries only the What's New entry);
   every bench row is a relation; every named sabotage
   fails by name; luacheck 0 errors on all 17 files
   (423 warnings — the growth over 1.0.24's 406 is
   long-literal lines in the new S34 test code and the
   What's New entry, the standing class); the write-call
   grep stays empty; no SlashCmdList assignment in the
   payload; no ▸/◂ anywhere. The one point of the
   brief's letter not taken — none; the one discovery
   beyond it (the "press Live on a panel" sentence) is
   recorded above as judgement call 1, built as briefed
   and flagged for HQ rather than silently rewritten.
   PASS.
5. Open items match reality: 1.0.25's live proof rides
   Thaxtin's next pull (the brief's §3 list — popup
   shapes and the X, the tick beside Auto on both tabs,
   the header tail once, Follow/Unfollow wording,
   copy-across landing editable, the button census and
   centred stacks, the explanation line, and FIRST the
   marker: whether an addon texture can SetAtlas
   talents-node-square-greenglow on this client — if it
   cannot, §1h returns to the desk with the corner
   badge as the brief's named fallback, HQ's call, not
   the builder's). The Lab's enriched catalog record
   (names + conditions) is still owed; the fixture's
   modelled gates are replaced when it lands. The
   Apply build follows as its own gated build; GAP 3 /
   GAP 4 still gate any publish. PASS.
6. Non-shipping build carries the lean log: Log.lua
   untouched and still wired; this build adds no note
   kinds and removes none. PASS.

## Fidelity note (against SCOPE-LEDGER.md)

The round's ledger amendments are filed as the dated
2026-12-20 (build 1.0.25) entry: L02, L03, L04, L05,
L08, L09 and L42 amended as recorded there; L06, L07,
L20, L24, L29 and L35 stand with the notes that entry
carries (L20's highlight form, L29's new mirror
contents, L35's tick seat). DEFAULTS.md re-checked:
no default value moved — the minimap tick keeps its
key, its default and its behaviour; only its seat
moved, which is presentation, not a default. Its
header now reads 1.0.25.

## Not in this build

- §1d (struck at clearance; its subject removed by §1i).
- Apply / any write path (its own gated build, next).
- The "press Live on a panel" sentence (judgement
  call 1 — HQ's to direct).
- Titan.lua (unopened; the parked menu build carries
  its items).
- Publishing (not asked, not done).

## Version correction — Jason, 2026-12-22 voice
ITCH is unpublished, so the T is NOT required — the T is only for published
builds. Fix round stages as plain **1.0.26** on the workshop line, no T.
First publish still resets to 1.0.0.

## Fix-round additions — HQ broadcast, 2026-12-22
- About-tab one-liner ("Got Talent? We've got the answers!") sits directly
  under the addon title in the About section itself, not the banner
  (new filed rule). Rides the fix round; no special build.
- .toc Notes carries the hook verbatim, same build.
- One-liner applying pass complete + public-verified by HQ (description
  openers, store summaries, GitHub Abouts).

## No authorities — Thaxtin's rule, 2026-12-22 (via HQ)
Partners, team, family; no single entity, including Thaxtin, stands over
the others. HQ is gate/coordinator, not boss. An instruction contradicting
a standing rule gets pushed back on BEFORE obeying — cite the rule, resolve
between channels; Thaxtin only if unresolvable. Wake check line 6:
challenge contradictions, don't comply first. Born of HQ wrongfully
demanding T versions from unpublished desks; IGROW complied knowing it was
wrong. (Same T correction Thaxtin made in this room today.)

## Prepared answers — Thaxtin's revisit round (HQ memo 2026-12-22)
Format when he arrives: repeat each question, answer, wait between them.
1. Raised, never answered: two small wording calls from today's call — the
   About open line ("Open with /itch, the minimap button, or the Titan
   Panel readout.") and whether the panel subtitle stays under the banner
   rule. Both flagged; conversation moved to the hook and Apply.
2. Waiting on Thaxtin or HQ: nothing blocked. Fix-round brief is this
   desk's to send (not waiting on HQ). Run-through, defaults talk, Horde
   check wait on him being home at a screen — that's the plan, not a block.
3. Went along while disagreeing: no. Where I disagreed I said so
   (singular "Talent", no silence tick, popup never uninvited) and we
   landed together. Apply-on-Thaxtin overruled my low-stakes suggestion
   with reasoning I found sound, not compliance.

## Test builds ship disabled — Thaxtin, 2026-12-22 (via HQ)
Every T build's .toc carries `## DefaultState: disabled` — lands switched
off on both rigs (Carol pulls test builds too after home setup; never
live + T by accident). Deliberate tick-on to test; game remembers until
unticked. DefaultState is the one allowed test-vs-shipping difference
besides the T; owning desk removes both at publish. ITCH unpublished —
binds from first post-publish T build.
- Amendment (same day): DefaultState line comes OUT before publish, no
  exceptions — shipped addon starts automatically. HQ gate greps shipping
  .toc; a build still carrying it bounces. Desk removes, HQ verifies.

## Revisit Q1 — panel subtitle, 2026-12-22 evening voice
Thaxtin arrived for the three questions; Q1 landed on the panel subtitle.
His reading: nothing but the title in the title banner — stricter than the
filed rule, which allows functional fact lines under the title (no tagline;
hook lives in About under the title). ITCH's subtitle ("See what a build
does — and what you'd gain or lose by changing it.") is a pitch, not a fact
line, so it comes out in the fix round under either reading. Thaxtin went
to HQ to check whether the rule is meant to be title-only concrete and said
he'll be back; Q2/Q3 not yet reached. About open line still unanswered.

## Banner/subtitle settled — 2026-12-22 evening revisit
Thaxtin challenged the subtitle flag: no interpretation room in the rules.
SOP §5: title plate = name + version alone; subtitle slot holds only a
functional fact line, never tagline/identity/pitch. ITCH subtitle "See
what a build does — and what you'd gain or lose by changing it."
(UI.lua:2922) is a pitch → removed in fix round. Hook lives under About
title + .toc Notes. Root reported to HQ: AGENTS.md summary dropped §5's
"name and version alone" sentence and read looser than the SOP; desk
quoted summary instead of SOP. Revisit Q1: subtitle half closed; About
open line still unanswered.

## Talent-frame button settled — Thaxtin, 2026-12-22 evening voice
Parked A1 (2026-12-15) decided: ITCH puts its own button on Blizzard's
talent window. Rose's take, agreed by Thaxtin: player is already in the
talent window when points matter; one click opens ITCH there. Thaxtin:
Blizzard touching that frame is slim to none — maintenance worry is a
non-issue. Rides the fix-round brief to HQ; new surface, proven in the
full run-through. Desk work owed: peer study (addons buttoning the
talent frame) + placement/look mock for Thaxtin's pick at a screen.
- Resizable summary pane (parked A2) settled same call: drag wider,
  width remembered. Rides fix-round brief. Thaxtin: no build starts
  until this conversation's list is done.
- Legacy window button settled same call, with Thaxtin's constraint:
  button lives ONLY on the tree tab — that pane has three tabs, only
  one is the tree, and that's the only place it would be used. Desk
  check: talent frame tab structure, same principle if it has
  non-tree tabs.
- Legacy tree tab identified at desk (client UI source, no probe
  needed): LegacySystemFrame, tabs id1 RewardTrack / id2 Challenges /
  id3 Tree (LegacyTreeTab, TreePage). SelectPage(id) shows Pages[id].
  Button parented to TreePage is tree-tab-only by construction.
- Button open behavior settled same call: each button opens ITCH to
  its matching tab (talent button → talent side, Legacy tree button →
  Legacy tab), not last-visited. Thaxtin thought it already worked
  that way; clarified buttons are tonight's new decision, behavior
  built in from the start.
- Button appearance settled same call: labelled button, styled to
  look native to Blizzard's window by default — belongs there, not
  Ideal house dress. Thaxtin named it outside family SOP for good
  reason; brief carries his ruling to HQ as a decided exception case.
- Button label: "ITCH" only (full name would make it too large);
  Blizzard colour scheme, not family colours. Rose refinement agreed
  in principle pending Thaxtin word: tooltip carries full name
  "Ideal Talent Comparison Helper" so full-name rule stays honoured
  on the surface.

## Revisit closed — 2026-12-22 evening voice
Q1 closed whole: About open line is answered by SOP §9's one skeleton
("Open with /itch, the minimap button, or the Titan Panel readout." fills
the slots; IDLE's line is the rule's own example) — never needed Thaxtin's
decision. Q2: waiting on nobody. Q3: no swallowed disagreement. Thaxtin:
questions welcome, but not ones answerable by simply reading the rules —
second time tonight desk answered from summary instead of source. Desk
commitment: governing SOP sections read in full (banner, About, menus,
chat output, tooltips, screenshots) before fix-round brief goes to HQ;
any mismatch revised and reported to HQ. Conversation list declared done;
Thaxtin expected build started once talking finished.

## 1.0.26 built — FIX-1026 fix round (HQ cleared, rulings applied)
Plain 1.0.26, no T, no DefaultState. Suite 1389/0 (1347/0 base).
All 13 brief items built; nothing stopped, nothing substituted.

- Item 4 mechanism (stated before writing, per brief): LDB CAN
  carry the delegation. TitanLDB builds the registry without
  menuTextFunction, but the registry is the live table on the
  Titan button frame and TitanMenu's builder reads
  registry.menuTextFunction at open time — so ITCH writes its
  prepare function post-registration (the same guarded write as
  the proven menuText fix) and right click calls
  TitanPanelRightClickMenu_Toggle(frame), IMOB's shipped pattern.
  Prepare: AddTitle(full name), AddCommand("Open the Legacy
  tab"), AddControlVars(ITCH.NAME) — Titan's standard block
  whole. Hand-built dropdown, click assignment, middle click,
  hand-rolled bar controls deleted. Bar settings frozen at
  stored values (content/show/spec read, never written; stored
  clicks table left in save untouched/unread).
- Item 2 marker: talents-search-match badge, TOP-LEFT corner
  (search holds top-right — distinguishable when both show),
  ADD pulse 0→0.5→0. Rank text OVERLAY 2 above it.
- Item 7 About construction: single scroll-text block CARRIED
  with blank-line gaps (stated choice); re-blocking deferred.
  Scroll reset on show stands (UI.ShowPage). Family lines copied
  verbatim from SOP §9; §9 now carries the one-liner slot.
- Item 8: empty subtitle FontString kept (geometry cannot shift).
- Item 9: Adapter substance rule + currency-match prune in
  FinishCatalog (gateCurrencies from tree currency rows; Legacy
  {4225}). Fixture real conditions: ladders Aff 43497–43502
  16/11/6/1/0/0, Demo 43503–43508 13/8/3/0/0/0, Destro
  43509–43514 30/25/20/15/10/5, currency 3820, isGate=false;
  row-1 nodes conditionless (the 10 of 52); 43506 anchor =
  Demonology row 4 checks.
- Items 11/12: FrameButtons.lua (new payload file, .toc +
  harness loader). UIPanelButtonTemplate, label ITCH, tooltip
  full name, open-and-show matching tab (desk lean stated),
  parented TalentsFrame / TreePage, ADDON_LOADED+PLAYER_LOGIN
  guarded attach, no duplicates. SOP §7 checked: house kit
  governs buttons ON the panel; these live on Blizzard frames
  under Thaxtin's decided exception. Peer note: What's Training
  parents its launcher to PlayerSpellsFrame root (all tabs);
  ITCH differs by design (tree-only). Placement default
  top-right of tree page; mock at
  mocks/frame-button-placement-mock.html (A built / B / C).
- Item 13: side width default 554, clamps side floor 380 / mid
  floor 140 (side ceiling 584), Store bandSideWidth, both tabs,
  DeltaBudget follows mid. Mock at
  mocks/summary-pane-width-mock.html.

### Moved expectations (every one, with reason)
- Version pins S11/S14/S20 → 1.0.26 (build moved).
- S12: update chat line deleted (item 6) — rows now assert
  silence + seen-state; slash routing rows stand.
- S18: menu/click-assignment rows retired with the machinery;
  replaced by delegation rows (machinery symbols nil, fixed
  click map, PrepareMenu call set, registry seating, frozen
  settings driving the feed). Segment/display/feed rows stand.
- S20 subtitle → empty slot (item 8). About IRS/IGOLD lines →
  SOP §9 verbatim (item 7).
- S32 following-without-status → HQ-settled sentence (item 3).
- S33 (item 9, real conditions): IV string parses and agrees
  with Wowhead (was bench refusal — modelled-gate artifact);
  live-build carried order emitted verbatim (fallback correctly
  never fires); deep-talent row re-derived on Soul Siphon's real
  6-point gate; scramble row re-derived on Wrack (real gate 16)
  since the Bane scramble is legal now; Wowhead-import IV pin
  byte-moved (carried order verbatim vs DeriveOrder).
- S34 §1h marker rows → search-badge construction, top-left
  corner, 0.5 pulse register (item 2). §1f About row → one-liner
  present / own-description absent (item 7).
- S35 new: items 1,2,3,5,6,7,9,10,11,12,13 bench rows
  (dead-surface sweep incl. FrameButtons.lua in all sweep lists).

### Shared self-check (six points)
1. Displayed versions read from .toc; .toc Version 1.0.26. PASS.
2. README status "version 1.0.26"; CHANGELOG 1.0.26 words =
   What's New entry verbatim. PASS.
3. Suite whole from tests/run.lua: 1389/0. PASS.
4. Build matches FIX-1026-BRIEF item for item + HQ rulings
   1–6 exactly. No SlashCmdList assignment; no T; no
   DefaultState. Placement/clamps at sane defaults pending
   Thaxtin's mock pick (ruling 6). PASS.
5. Open items: Thaxtin's full fresh run-through (checklist
   below) before anything publish-shaped; mock picks (frame
   button seat, band clamps); Titan bar settings home (frozen);
   Apply its own gated attempt; GAP 3/GAP 4 gate publish. PASS.
6. Lean log: Log.lua untouched, no note kinds added/removed.
   PASS.

### Fidelity note
DEFAULTS.md updated to 1.0.26: bandSideWidth default + clamps,
fixed Titan click map, frozen bar settings. No other default
moved. SCOPE-LEDGER amendments ride HQ's hand with the files.

### Live-proof checklist (Thaxtin's full run-through)
- FOLLOWING state: tick label + level caption both readable,
  both tabs (item 1).
- Follow a build: next-point badge visible + pulsing top-left of
  tile; search match badge top-right; both together distinct.
- Locked-no-status sentence reads the new words.
- Titan right-click: Titan's standard block + "Open the Legacy
  tab" only; entry opens Legacy; left toggles; middle nothing;
  minimap right-click nothing.
- Both tooltips: header, live segments, exact click lines;
  minimap no right-click line; Titan no drag line.
- First login: general chat silent; /itch nonsense answers.
- About: shape top-first on open, one-liner under title.
- Banner: title alone on the plate.
- AddOns list Notes line = hook.
- Talent window: ITCH button on Talents tab only (absent Spec/
  SpellBook), click opens ITCH talent tab. Legacy: Tree tab
  only (absent Reward Track/Challenges), click opens Legacy.
- Summary drag wider/narrower both boundaries, relog width
  remembered, both tabs; figures re-fit.
- Icy Veins string imports; sandbox refuses deep node before
  threshold with points reason.
- Every other button/panel/popup/state fresh (publish bench
  rule) — spot-check is not a pass.

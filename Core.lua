-- Ideal Talent Comparison Helper — Core.lua
-- Namespace, version, chat output, slash command, and the What's
-- New seen-state bookkeeping (no chat line since 1.0.26). The Titan/LibDataBroker launcher feed lives in its
-- own file, Titan.lua (family rule, 2026-12-15).
-- No game-state logic lives here; Adapter.lua is the only file that reads
-- the client's trait data, and Store.lua owns every SavedVariable.

local ADDON_NAME, ITCH = ...

ITCH.NAME = "Ideal Talent Comparison Helper"
ITCH.SHORT = "ITCH"

-- The version is read from the .toc (single source of truth — the
-- number shown can never drift from the build), the guarded way IRS
-- reads it. If the metadata read ever fails, the version is honestly
-- "unknown", never a stale typed-in number.
local function IsSecretValue(v)
    if type(issecretvalue) == "function" then
        local ok, s = pcall(issecretvalue, v)
        return ok and s == true
    end
    return false
end

local function ReadTocVersion()
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata)
        or _G.GetAddOnMetadata
    if type(getMeta) == "function" then
        local ok, v = pcall(getMeta, ADDON_NAME, "Version")
        if ok and type(v) == "string" and v ~= "" and not IsSecretValue(v) then
            return v
        end
    end
    return nil
end

ITCH.VERSION = ReadTocVersion() or "unknown"

-- ---------------------------------------------------------------------------
-- Chat output. House convention for test builds: when a chat frame named
-- "Test" exists, ITCH's own chat lines go there so they stay readable
-- instead of flying past in the main chat; otherwise the default frame.
-- ---------------------------------------------------------------------------
local function FindTestFrame()
    if type(FCF_GetChatWindowInfo) ~= "function" then return nil end
    for i = 1, 10 do
        local name = FCF_GetChatWindowInfo(i)
        if name == "Test" then
            return _G["ChatFrame" .. i]
        end
    end
    return nil
end

function ITCH.Print(msg)
    local frame = FindTestFrame() or DEFAULT_CHAT_FRAME
    if frame and frame.AddMessage then
        frame:AddMessage("|cff66ccff" .. ITCH.NAME .. ":|r " .. tostring(msg))
    end
end

-- ---------------------------------------------------------------------------
-- What's New — seen-state bookkeeping, once per revision,
-- account-wide. Fresh installs record the current version as
-- already seen. Nothing prints to chat (SOP §18 as amended
-- 2026-12-21 evening; the update line was deleted in 1.0.26).
-- ---------------------------------------------------------------------------
ITCH.WHATS_NEW = {
    {
        version = "1.0.38",
        lines = {
            "Small wording fix in the Apply offer — it counts your waiting points properly now.",
        },
    },
    {
        version = "1.0.37",
        lines = {
            "The Apply offer reads clean now: one entry per talent with its ranks grouped, definition once, and the popup never grows taller than your talent window.",
        },
    },
    {
        version = "1.0.36",
        lines = {
            "Apply is here: open your talent window with points waiting and ITCH offers to spend them toward your followed build — every point listed, explained, and confirmed by you first. Never in combat, never uninvited.",
        },
    },
    {
        version = "1.0.35",
        lines = {
            "A followed build from another class now says so plainly instead of pointing at an unknown talent — and it points again when you're back on the right character.",
        },
    },
    {
        version = "1.0.34",
        lines = {
            "The summary band stays wide, fixed — the drag divider is gone. Narrower never helped anyone read it.",
        },
    },
    {
        version = "1.0.33",
        lines = {
            "The Titan Panel readout now fills in on load by itself — no menu visit needed to wake it.",
        },
    },
    {
        version = "1.0.32",
        lines = {
            "Run-through fixes: the level slider greys the followed build again, the next-point marker shows in both panels, the search box has a clear X, About spacing evens out, and the Titan menu wears solid black on purpose.",
        },
    },
    {
        version = "1.0.31",
        lines = {
            "Menu dress corrected to the family scheme: gold header, cream entries, our minimap menu solid black — and Titan's menu keeps Titan's own background again.",
        },
    },
    {
        version = "1.0.30",
        lines = {
            "The Titan Panel readout fills in again — your spec on the bar, not just in the tooltip. Right-click either button, Titan or minimap, to choose how it reads: spec with numbers, spec without numbers, or off. The tooltip follows the same choice.",
        },
    },
    {
        version = "1.0.29",
        lines = {
            "The ITCH button on the Legacy tree page now sits to the right of Apply Changes, mirroring the talent window.",
        },
    },
    {
        version = "1.0.28",
        lines = {
            "The ITCH button on the game's talent window now matches Apply Changes beside it — same size, same lettering, same dark dress — so it sits on that window like it belongs there. The Legacy tree button wears the same dress.",
        },
    },
    {
        version = "1.0.27",
        lines = {
            "The ITCH button on the game's talent window has moved to the bottom bar, right beside Apply Changes, wearing the game's own button dress — no longer tucked behind the search box. The Legacy tree button sits at the bottom of that page the same way.",
        },
    },
    {
        version = "1.0.26",
        lines = {
            "The next point ITCH points to is marked on the tile again — with the same pulsing badge the search uses, worn on the opposite corner so the two never read as one. The glow the last build tried does not exist on this client, so it showed nothing; this badge is the game's own art and renders.",
            "ITCH now puts its own small button on the game's talent window and on the Legacy tree tab. It is dressed like the game's own buttons so it belongs there, and one click opens ITCH on the matching tab — talents from the talent window, Legacy from the Legacy window.",
            "The summary columns can be dragged wider or narrower by the handles between them, and ITCH remembers the width. The two summaries stay the same width as each other, and the gain / loss figures re-fit themselves to the middle column.",
            "The Titan Panel button's right-click menu is Titan's own standard menu now, with one ITCH entry on top — Open the Legacy tab. The old settings maze is gone; left click still toggles the window. Both button tooltips — Titan and minimap — now show your live talent and Legacy builds and say exactly what each click does.",
            "Small honesty fixes: the minimap tick and the level slider no longer print over each other, the About page follows the family shape with the addon's one-liner under its title, the banner carries the name and version alone, and ITCH no longer prints an update line into your chat. Under the hood, the talent rules now use the game's real points thresholds, read from the tree itself.",
        },
    },
    {
        version = "1.0.25",
        lines = {
            "The Import and Export windows are laid out the way you asked: the working parts stand at the top, the explanation sits below them in a bigger, readable type — in Export, one format per line — and every one of the four windows is only as tall as what's in it. The Close button is gone; all four windows close from the X in the upper right, like the main window.",
            "The panel buttons are cut back to what each panel is for. The left panel — always your live build — carries Copy, Export and Save. The right panel carries Clear, Undo, Import, Export, Save and Load as its own buttons; the More menu is gone, and so are the Live buttons. The stacks sit centred in their columns, on the Legacy tab just the same.",
            "Following a build is Follow everywhere now: the button says Follow and Unfollow, and a plain line under it and Auto says what the two of them do, so nobody has to hover to find out.",
            "Copy your live build into the right panel and it lands as what it is — a sandbox copy of your live build — ready to plan in straight away. A build you saved under the suggested name shows that name once in its header, not twice.",
            "The next point ITCH points to wears a ring of light now — the game's own glow for the talent that can be taken next — and the talent's picture stays right there inside it, so you can see what it is, not just where.",
        },
    },
    {
        version = "1.0.24",
        lines = {
            "The Icy Veins export checks its own link now. Before ITCH hands you an Icy Veins link, it plays the build's points back through the tree's rules — the same check the importer makes — so a link ITCH makes is a link ITCH, and the site, can always read back.",
            "If a build's recorded order wouldn't pass that check — a live build's own record can read that way — ITCH writes the points in an order the tree accepts instead. The talents and ranks in the link never change, only the order they are written in; builds that already exported fine produce exactly the link they did before.",
        },
    },
    {
        version = "1.0.23",
        lines = {
            "Each talent tree wears a nameplate now. The tree's name stands centred on a dark plate in a colour of its own, with the points you have in that tree beside it — and the count changes as you add and remove points, on both tabs.",
            "The line at the top of each panel says what the build is, in full. It names the build's state or where it came from, the tree it leans on most, and how its points split across the trees — and it updates as you edit, on the left panel just as on the right. When two trees are tied, or the build is empty, no tree is named: the header never claims a lean the build doesn't have.",
            "The state word wears a colour now, so a panel's change of state catches the eye: green for Live, blue for Sandbox, red for Imported, and the panel's own cream for Saved. The word leads both the panel's title and the line under it.",
            "The Import and Export boxes explain themselves now. Each one says what it is for, what can go in it or come out of it, and what to do — in plain words, at the top of the box.",
            "Following a build is called following now, everywhere — the old word is gone from ITCH's sentences, buttons and notes. Lock a build and ITCH points to the next talent that build takes as you level.",
        },
    },
    {
        version = "1.0.22",
        lines = {
            "The direction arrows are plain > and < again. The middle strip's column headings and Copy buttons used triangle characters the game's font cannot draw, so they showed as hollow boxes; they now use the plain arrow characters, which render everywhere.",
            "The three talent trees stand apart now. Each tree used to be packed against the next with barely more space between them than between the talents inside one, and the leftover room sat unused at the right; the trees now spread into that room, with clear gaps between them, so each reads as its own tree. The Legacy trees are unchanged — they already fill their space exactly, with no room to spare.",
            "The Expand button no longer sits under the summary scrollbar. The band's scrollbar used to start on top of the button's corner; the button now sits wholly inside its own row, clear of the bar in both the standing and expanded views.",
        },
    },
    {
        version = "1.0.21",
        lines = {
            "The guide sentence no longer runs into the search box. On the Legacy page a long guide sentence used to run right through the search box; it now wraps inside its own space, clear of the box, and nothing is hidden.",
            "Search lights up the way the game's own talent window does. Type in the search box and the talents that match wear the game's magnifier badge, gently pulsing, while the rest fade back; clear the box and everything returns to full brightness.",
            "All the panel buttons moved to the middle. Live, Copy, Clear, Undo and More now stand in two columns in the strip between the panels — the left column works the left panel, the right column the right — and the layout shifted up into the freed room: the trees start higher, and the summary below reads more lines at a glance.",
            "The panels are dark and solid now, with gold edges. Nothing of the world behind the window ghosts through them any more, and each tree box wears a hairline of the family's gold.",
        },
    },
    {
        version = "1.0.20",
        lines = {
            "The window can no longer grow past your screen. Pressing Expand on a 1080-tall screen used to push the window's bottom — footer, minimap tick and the Collapse button — off the screen entirely; the window now never stands taller than the screen allows, in either state, and Collapse still returns it to exactly its standing size.",
            "The GAIN / LOSS column is wider, and every figure in it stays on its own line. A figure too long for the column now ends by saying how many more numbers there are — never cut off mid-number, never spilled over the row below — and the full numbers still stand on the summary line beside it, in full.",
        },
    },
    {
        version = "1.0.19",
        lines = {
            "Both talent trees draw whole again. A fault in the lines drawn between the talents stopped the window mid-draw, so the second panel's tree and the summary under the panels never appeared. The lines are drawn the way the game allows now, and the window finishes its draw every time — both trees, their connections, and the summary below.",
            "Copying a build into a panel that has nothing loaded yet no longer raises an error.",
        },
    },
    {
        version = "1.0.18",
        lines = {
            "The window stands taller, and the summary under the trees shows more of its lines at a glance. Pressing Expand grows the whole window taller still — the trees stay exactly where they were, fully visible, and the summary gets the new room below them. Collapse puts everything back the way it was.",
            "The talent trees are drawn in the game's own shape — the same uneven spacing and proportions the game's talent window shows — and the lines connecting the talents are thicker and brighter, so a path you have spent points along reads at a glance.",
            "The GAIN / LOSS heading sits at the top of its column now, centred over it, and its figures stand centred between the two summaries. The summary text lines up with the panels' own text instead of hugging the window's edge, a long guide sentence no longer runs underneath the search box, and the tabs at the top of the window are centred.",
        },
    },
    {
        version = "1.0.17",
        lines = {
            "The window is rebuilt around the two things ITCH does that no other talent addon does: the plain-English summary of what a build does, and the gain and loss between two builds. The comparison now sits between the two summaries as its own column, showing the actual numbers — a talent that hits harder shows how much harder, line for line.",
            "The talent trees are drawn at one clear size, with the connections between talents shown: a path you have spent points along burns brighter than one you haven't. Each panel keeps five everyday buttons — Live, Copy, Clear, Undo and More — with Import, Export, Save and Load under More.",
            "The guide reads as one plain sentence that names the next point, its button says Lock or Unlock, and the level slider appears only while a guide is locked. Hovering a talent shows its name in gold, its rank, and what it does, in the same shape as the summary lines.",
        },
    },
    {
        version = "1.0.16",
        lines = {
            "The tooltip that appears when you hover a talent or a Legacy perk is now part of the window itself, so it always draws on top of the window.",
        },
    },
    {
        version = "1.0.15",
        lines = {
            "The tooltip that appears when you hover a talent or a Legacy perk now re-checks the window's height every time it appears, so it always draws on top of the window.",
        },
    },
    {
        version = "1.0.14",
        lines = {
            "Hovering a talent or a Legacy perk now shows its tooltip on a small panel of the addon's own that always draws on top of the window — its name, its rank and what it does, readable over the panel instead of hidden behind it.",
        },
    },
    {
        version = "1.0.13",
        lines = {
            "Each summary line now shows the talent's picture beside it — the same icon the tree shows — so you can match a line to its talent at a glance, on the Talents and Legacy tabs alike.",
            "The Compare heading now names the two builds by the panels they are actually in — if you swap which side holds your live build, the heading says so.",
        },
    },
    {
        version = "1.0.12",
        lines = {
            "The layout is cleaned up after a live pass: talent and Legacy tooltips read over the panel now instead of behind it, the trees fit inside their panels — no more icons spilling past the edges or crowding each other — the panes sit higher, using the room at the top of the page, and Clear works on both panels now, not just the right one.",
        },
    },
    {
        version = "1.0.11",
        lines = {
            "The talent read is rebuilt from the ground up, on the same construction the working talent addons use: ITCH now takes your talent tree from your active build itself, so the two always match, reads your build at login instead of waiting for the window to open, and shows a partial read — marked as partial — instead of nothing. If a read ever fails, the panel now says why, in plain words, instead of sitting blank. Nameplates no longer draw across the window, and the Legacy summary names every perk — an uncatalogued perk shows its name, with only its effect marked not yet catalogued. The About page now lists all five published Ideal addons.",
        },
    },
    {
        version = "1.0.10",
        lines = {
            "The four tabs — Talents, Legacy, What's New and About — wear the family's house style now: deep red-brown buttons with a hairline gold edge, the same kit its sibling addons use. The tab you're on carries a gold underline and brighter letters, so you can always see where you are at a glance.",
        },
    },
    {
        version = "1.0.9",
        lines = {
            "The window wears the family dress now: the red-and-gold banner plate across the top, the addon's name in engraved gold letters with its one-line description beneath it, and the family footer along the bottom. Headings and names are gold and everything you read is cream — the family's three text tiers, same as its sibling addons.",
            "Titan Panel now files ITCH under the family's own \"Ideal\" heading in its plugin menu. The About and What's New pages open at their tops, and a scrollbar appears only when there is more to read than fits the page.",
        },
    },
    {
        version = "1.0.8",
        lines = {
            "Two small panel fixes. The window can no longer be dragged off the edge of the screen and lost — it stops at the screen edge now, the way its sibling addons do. And the panel now carries the Ideal mark ghosted behind its pages, the same watermark the rest of the family wears.",
        },
    },
    {
        version = "1.0.7",
        lines = {
            "Titan Panel grows up: the bar button is now a real display. Choose what it shows — your talent build, your Legacy, or both — how your spec is written (spec name and split, name only, numbers only, or neither), and whether it shows icon and text, icon only, or text only, all from the button's own right-click menu, which is also where you choose what the left, right and middle clicks each do.",
            "The middle click opens ITCH's own page inside Titan Panel's settings, where Titan's toggles for the button live (including which side of the bar it sits on and hiding it). Exports are named now, too: the export box shows the build's name alongside its string, and an ITCH string carries the name inside it, so a build you import arrives wearing the name it was sent with.",
        },
    },
    {
        version = "1.0.6",
        lines = {
            "Under the hood: ITCH's saved data — your settings, saved builds, guide and minimap button position — now lives under the addon's full name instead of the short one, so every Ideal addon's saved data is easy to tell apart. Everything you already have carries across automatically the first time this version loads. Nothing about how ITCH looks or works changes.",
        },
    },
    {
        version = "1.0.5",
        lines = {
            "Talent rules corrected to match the game: a talent whose parent talent must be learned first now waits until that parent is at full rank. ITCH used to accept a single point in the parent, which could show a build the game wouldn't actually allow. If a saved or imported build breaks the rule, ITCH refuses it and says why, as always.",
        },
    },
    {
        version = "1.0.4",
        lines = {
            "Under the hood: the Titan Panel code now lives in its own file, separate from the rest of ITCH, so a problem is easier to pin to the right place. The bar button, its tooltip and its clicks work exactly as before. Nothing about how ITCH looks or works changes.",
        },
    },
    {
        version = "1.0.3",
        lines = {
            "Under the hood: ITCH now keeps a small diagnostic log in test builds so problems are easier to track down. It notes only things that go wrong — a value the game won't let ITCH read, a link ITCH has to refuse — never your builds or anything you type, and it stays in ITCH's own saved data. Nothing about how ITCH looks or works changes.",
        },
    },
    {
        version = "1.0.2",
        lines = {
            "Wowhead Forever links work again: links copied from the current Wowhead calculator were being refused, and links ITCH exported were missing the marker those links carry — both now use the real link shape. Mobalytics links are checked strictly end to end, so a half-copied link is refused with an explanation instead of importing half a build, and the game's own build strings from older versions read correctly.",
            "Titan Panel: the bar button now shows the short name ITCH (Titan's plugin list still shows the full name), and both button tooltips — Titan and minimap — open with ITCH and the version. The AddOns list now shows the coloured Ideal seal. Nothing about your saved builds changes.",
        },
    },
    {
        version = "1.0.1",
        lines = {
            "Fixed a crash that stopped the window opening at all in 1.0.0: the window, its panels and its popup were missing a frame template the client requires before it will draw their backgrounds. All three now carry it, and the test bench checks for this class of mistake. Nothing else changed.",
        },
    },
    {
        version = "1.0.0",
        lines = {
            "Complete rewrite. The Talents tab now shows your real tree in two panels: your live build beside a free-planning sandbox (no point limit — plan any build, the tree's own rules still apply), with a plain-English summary under each panel and a gain / loss / changed comparison between them.",
            "Lock a build to follow and ITCH shows your progress toward it and points to the next talent; a level slider shows which of its talents a character of a given level would have reached.",
            "Import and export on both tabs: Wowhead Forever, Icy Veins and Mobalytics links, the game's own build string, and ITCH's own string. Builds can be saved per class.",
            "New Legacy tab: your three Legacy trees in the same two-panel shape, with a free-planning sandbox, summaries, and comparison. Effect lines for Legacy perks are being catalogued — anything not yet verified says so instead of guessing.",
            "Minimap button (the game's talents icon) opens the window; it can be hidden from the tick box at the bottom of the window, and /itch always brings the window back.",
        },
    },
}

local function CheckWhatsNew()
    local db = ITCH.Store and ITCH.Store.db
    if not db then return end
    db.whatsNewSeen = db.whatsNewSeen or {}
    if not db.everInstalled then
        -- Fresh install: stay silent, mark the shipped version as seen.
        db.everInstalled = true
        db.whatsNewSeen[ITCH.VERSION] = true
        return
    end
    if not db.whatsNewSeen[ITCH.VERSION] then
        -- 1.0.26 (SOP §18, 2026-12-21 evening amendment): the
        -- once-per-update chat line is deleted outright, no
        -- settings tick. The seen-state bookkeeping stays — the
        -- What's New tab still needs it — but nothing prints.
        db.whatsNewSeen[ITCH.VERSION] = true
    end
end

-- ---------------------------------------------------------------------------
-- Slash command. The usage text advertises only what exists in this build.
-- ---------------------------------------------------------------------------
SLASH_ITCH1 = "/itch"
SlashCmdList["ITCH"] = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd = msg:lower()
    if cmd == "" or cmd == "talents" then
        ITCH.UI.Toggle("talents")
    elseif cmd == "legacy" then
        ITCH.UI.Toggle("legacy")
    else
        ITCH.Print("Usage: /itch — open the window · /itch legacy — open on the Legacy tab")
    end
end

-- ---------------------------------------------------------------------------
-- Events. (The Titan feed's own events live in Titan.lua, which
-- registers and fixes the plugin list on its own timing.)
-- ---------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        ITCH.Store.Init()
    elseif event == "PLAYER_LOGIN" then
        CheckWhatsNew()
        if ITCH.Minimap then ITCH.Minimap.ApplyVisibility() end
    end
end)

ITCH.Core = {
    CheckWhatsNew = CheckWhatsNew,
}

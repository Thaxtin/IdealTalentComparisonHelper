# Ideal Talent Comparison Helper — shipped defaults (as of 1.0.26)

The defaults record owed under the house rule "Defaults are the product"
(2026-12-19). Read from the code — Store.lua's DEFAULTS table and the
UI/Guide initial state — not from memory. This is the list the publish
defaults talk walks. Updated whenever a build changes a default.

## First run / fresh install
- The window starts hidden. Nothing pops up, ever — no first-run nag.
- What's New is silent on a fresh install (the one-line notice fires
  only on the first login after an UPDATE; seen-state starts empty,
  everInstalled starts false).
- No builds are saved and no guide is set (saves and guide start
  empty/nil on both the Talents and Legacy sides).

## The window
- Opens on the Talents tab.
- Left panel holds your LIVE build; right panel holds a sandbox copy
  of your live build ("Sandbox — copy of your live build"). The
  sandbox is free planning — no point budget is enforced there.
- The summary band under the panels starts at its normal height
  (its Expand is available; expanded starts false on both tabs).
  Its side summary cells start 554 wide (bandSideWidth) and can be
  dragged between 380 and 584; the width is remembered.
  Trees render at one fixed tile size; Expand never rescales them.
- The panel opens centred, movable, clamped to the screen.

## Minimap button
- Shown (showMinimapButton = true), at angle 135 on the ring.
- The hide tick sits on the panel; /itch opens the window whether
  the button is shown or not.

## Guide
- No guide locked by default. Locking a guide keeps Auto as it was,
  which starts OFF (auto = false). Auto On auto-locks; Auto Off
  never unlocks (settled behaviour).
- The guide level starts at the player's own level (the slider's
  fallback is the live player level).

## Titan Panel feed (only when a broker library is present)
- Bar content: talents (content = "talents").
- Display: icon + text (show = "both").
- Spec format: spec + point split (spec = "specsplit").
- Clicks are FIXED since 1.0.26 (SOP §17): left toggles the
  panel, right opens Titan's own standard menu (with ITCH's one
  entry, "Open the Legacy tab"), middle does nothing. Bar
  content/display/spec above are frozen at their stored values —
  the menu that set them is gone; their home is an open call.
- Titan's own per-plugin toggles (show/hide the plugin, icon, right
  side) are Titan's settings, not ITCH's — ITCH stores no copies.

## Test-build only (not a player default)
- The diagnostic log ships in test builds only (lean, capped,
  anomalies only) and is removed entirely from any shipping build.

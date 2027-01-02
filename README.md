# Antiquity Curator

An Elder Scrolls Online addon that puts every antiquity lead you hold in one
sortable list, so you can see at a glance **which leads to do first**.

The game's Antiquities codex has no way to sort your leads. With dozens of them
it is hard to tell which ones are about to run out, which are worth the trip,
and which you have already dug up enough times to finish the codex.

![The Antiquity Curator tab in the Journal: a list of 79 leads sorted by expiry,
with the zone, time left, reward and codex progress of each, and the checkbox that
hides leads the character lacks the skill for](img/journal-tab.png)

## Install

Download it from
[ESOUI](https://www.esoui.com/downloads/info5286-AntiquityCurator.html), or take
the zip from the
[latest GitHub release](https://github.com/mounirlamouri/eso-antiquity-curator/releases/latest)
and extract it into `Documents\Elder Scrolls Online\live\AddOns`.

## Where it lives

- **A Journal tab**, right after Antiquities, in the keyboard UI. Its icon
  carries a red timer while a lead expires very soon (see Reminders).
- **A floating window**, in gamepad mode, when the "Open in the Journal" setting
  is off, or if a game patch ever stops the tab from being added.

`/curator` (or the keybind) opens whichever applies; `/curator window` always
opens the window.

## What the list shows

| Column    | What it means | Read from |
|-----------|---------------|-----------|
| Antiquity | Name, coloured by quality | `GetAntiquityName`, `GetAntiquityQuality` |
| Zone      | Where to scry it ("Any Zone" for zone 0) | `GetAntiquityZoneId` |
| Expires   | Time left on the lead: red under 2 days, yellow under 7 (both configurable). "No expiry" for a lead the game gives no time limit, which reminders ignore | `GetAntiquityLeadTimeRemainingSeconds` |
| Reward    | Furnishing, treasure (with sell value), mythic, motif, recipe, equipment, collectible... For a set fragment, the set's reward and how many fragments you have | `GetAntiquityRewardId`, `GetAntiquitySetRewardId` |
| Done      | Times recovered against codex entries: `1/3`, `4/3` once past the codex. Green when never dug up, grey once the codex is complete | `GetNumAntiquitiesRecovered`, `GetNumAntiquityLoreEntries` |

Every column sorts. Filters: all leads, scryable in this zone, expiring soon,
furnishings, treasures, motifs, set fragments, never dug up; plus a free-text
search. A checkbox, off by default, combines with them to hide the leads the
current character lacks the skills to scry.

The line under the list counts every lead you hold, whatever the filters leave
out. When the checkbox hides some, it ends with how many: the rows that
unticking it would bring back. Reminders and `/curator expiring` ignore the
checkbox, since another character may be able to do those leads.

Hovering a row adds difficulty (in red when your Scrying skill is too low),
scrying progress once started and codex entries found. Hovering its reward shows
the game's own tooltip for it instead, with a line saying whether your character
already knows the motif. Click a row to track it
and open the map; right-click to scry or link the reward in chat.

![A lead's tooltip: Stone-Nest Pendulum, its reward, Advanced difficulty, 2 of 3
codex entries and recovered 2 times](img/tooltip.png)

![The reward's tooltip: the game's own item card for Fool's Gold Pile, a gallery
furnishing, beside its highlighted row in the list](img/reward-tooltip.png)

`/curator expiring` lists the leads running out soon in chat. The gear button
next to the search box, or `/curator settings`, opens the settings.

## Reminders

Reminders speak of two bands, set by the same two sliders that colour the
Expires column: leads under the "Very soon/urgent" threshold (2 days by default,
expired leads included) expire **very soon**, in red; leads under the "Soon"
threshold (7 days) expire **soon**, in yellow. Leads further out only count in
totals. Reminders end with the time left on the first lead to expire.

- **At login**, one chat line when any lead is in either band:
  "[Antiquity Curator] 2 leads expiring very soon, 4 soon (earliest in 1d 4h).
  Type /curator to see your leads." Nothing when both bands are empty. Every
  login shows it; a `/reloadui` does not repeat it.
- **On arriving in a zone** where you hold leads, one chat line:
  "[Antiquity Curator] Glenumbra: 3 leads, 1 expiring very soon, 1 soon
  (earliest in 1d 4h)". The zone you log in
  to gets its line right after the login line. Each zone speaks once per
  session, so wayshrine hops, delves and subzones do not repeat it. Leads
  scryable in any zone are left out of zone lines, or every zone would announce
  them.
- **A centre-screen warning**, through the game's own announcement queue, only
  for leads expiring very soon: "2 leads expire very soon (earliest in 1d 4h)" at
  login (the lead's name when there is one), "Glenumbra: Breton Well expires very
  soon (in 1d 4h)" on arriving in a zone.
- **A badge on the Journal tab's icon** while at least one lead expires very
  soon: the red timer the game puts on mail about to expire, not its "new"
  marker. It follows leads gained, dug up or expired, also while the Journal is
  open.

![The Journal's tab bar with the Antiquity Curator tab open: a red timer on the
corner of its vase icon](img/journal-tab-badge.png)

![The centre-screen warning: "2 leads expire very soon (earliest in 7d
12h)"](img/centre-screen-warning.png)

After a loading screen, reminders wait 4 seconds: before that the chat windows
may not exist and lead timers may not be loaded. With LibDebugLogger installed,
each check logs the leads it counted and every line it sent.

Settings, under "Reminders": chat at login (on), chat on arriving in a zone
(on), only zones with leads expiring soon (off), centre-screen warning for
leads expiring very soon (on), alert icon on the Journal tab (on).

## Where a lead comes from

Not shown: the game has no API for it. It would take a hand-made table of every
lead's source, kept up to date with each patch.

## Requirements

- [LibAddonMenu-2.0](https://www.esoui.com/downloads/info7-LibAddonMenu.html),
  optional, for the settings panel.

## Development

Tests run outside the game with [lupa](https://pypi.org/project/lupa/)
(`py -3 -m pip install lupa`):

```
py -3 tests/run.py                 # Classify.lua unit tests; reminders, chat lines, the Journal tab's badge and row tooltips against a stubbed game
py -3 tests/check_syntax.py        # every .lua compiles as Lua 5.1, every .xml parses
py -3 tests/check_globals.py       # fails if the addon leaks a global
py -3 tests/check_localization.py  # every translation matches en.lua
py -3 tests/check_strings.py       # every SI_ACUR_* id used is defined in en.lua
py -3 package.py --dry-run         # fails if the manifest lists a missing file
py -3 install.py                   # copy into live/AddOns
py -3 package.py                   # build dist/AntiquityCurator-<version>.zip
```

GitHub Actions runs the five `tests/` scripts and `package.py --dry-run` on
every push and pull request (`.github/workflows/tests.yml`).

Layout of `AntiquityCurator/`:

| File | Role |
|------|------|
| `Constants.lua` | Namespace, enums, saved-variable defaults |
| `Chat.lua` | The one way to print a chat line, starting with the addon's name |
| `Classify.lua` | Reward kinds, urgency, codex progress, filters, sort keys, reminder bands and message shapes. No game API, unit tested |
| `Model.lua` | Reads leads from the antiquity API into plain entries |
| `UI.xml`, `UI.lua` | The list (a `ZO_SortFilterList`), shared by the window and the Journal tab |
| `Journal.lua` | Adds the Journal tab and its badge |
| `Localization/` | English, French, German, Spanish, Russian, Japanese and Chinese. Holds only what the game does not say: where it has the same word, the code uses the game's own `SI_*` string |
| `Textures/` | The tab icon, drawn by `tools/make_icons.py` |
| `Reminders.lua` | Login and zone-arrival reminders in chat and centre screen |
| `Settings.lua` | LibAddonMenu panel |
| `AntiquityCurator.lua` | Boot, events, slash commands |

## License

GPL-3.0, see [LICENSE](LICENSE). Copyright (C) 2026 Mounir Lamouri.

This add-on is not created by, affiliated with or sponsored by ZeniMax Media
Inc. or its affiliates. The Elder Scrolls and related logos are registered
trademarks or trademarks of ZeniMax Media Inc.

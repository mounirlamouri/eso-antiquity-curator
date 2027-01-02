-- Opens and closes a stubbed keyboard Journal and checks when the tab's badge
-- shows: which leads count, what makes it follow a change while the Journal is
-- open, and that the tab survives without it. How it looks can only be seen in
-- the client. Run with: py -3 tests/run.py
-- run.py provides LoadAddonFile(name).

local failures, checks = 0, 0

local function checkEqual(label, actual, expected)
    checks = checks + 1
    if actual == expected then
        print(string.format("  ok    %s", label))
    else
        failures = failures + 1
        print(string.format("  FAIL  %s  -> got %s, want %s", label, tostring(actual), tostring(expected)))
    end
end

--------------------------------------------------------------------------------
-- The game
--------------------------------------------------------------------------------

local ACUR = AntiquityCurator
local DAY = ACUR.DAY
local ICON = "EsoUI/Art/Miscellaneous/timerRed_32.dds"
local function Nothing() end

SCENE_SHOWING, SCENE_SHOWN = "showing", "shown"
SCENE_GROUP_SHOWING, SCENE_GROUP_SHOWN, SCENE_GROUP_HIDDEN = "showing", "shown", "hidden"
MENU_CATEGORY_JOURNAL = 1
FRAGMENT_GROUP = {}
ZO_FadeSceneFragment = { New = Nothing }

local now = 1000000
function GetTimeStamp() return now end

-- What the game holds: id -> when the lead runs out, or false for never.
local held = {}
function DoesAntiquityHaveLead(antiquityId) return held[antiquityId] ~= nil end

local reads, readError = 0, nil
ACUR.Model = {
    BuildLeads = function()
        reads = reads + 1
        if readError then error(readError) end
        local leads = {}
        for antiquityId, expiresAt in pairs(held) do
            -- Like the game: 0 seconds once expired, and for a lead that never does.
            local seconds = expiresAt and math.max(expiresAt - now, 0) or 0
            leads[#leads + 1] = {
                antiquityId = antiquityId, zoneId = 0, name = "Lead",
                expiresAt = ACUR.Classify.ExpiresAt(now, seconds),
            }
        end
        return leads
    end,
}

local listRefreshes, listOpens
ACUR.UI = {
    CreateJournalView = function() return { Open = function() listOpens = listOpens + 1 end } end,
    Refresh = function() listRefreshes = listRefreshes + 1 end,
    RefreshVisible = Nothing,
}

local updates -- what is registered for update: name -> { ms, callback }
EVENT_MANAGER = {
    RegisterForUpdate = function(_, name, ms, callback) updates[name] = { ms = ms, callback = callback } end,
    UnregisterForUpdate = function(_, name) updates[name] = nil end,
}

local scene, sceneGroup, bar, iconData, groupInfo

local function CallbackObject()
    local object = { callbacks = {} }
    function object:RegisterCallback(_, callback) table.insert(self.callbacks, callback) end
    function object:Fire(state)
        self.state = state
        for _, callback in ipairs(self.callbacks) do callback(nil, state) end
    end
    return object
end

ZO_Scene = { New = function()
    scene = CallbackObject()
    scene.AddFragment, scene.AddFragmentGroup = Nothing, Nothing
    return scene
end }

-- MenuBarButton:RefreshStatus for every tab (zo_menubar.lua).
local function DrawBar()
    bar = {}
    for _, tab in ipairs(iconData) do
        bar[tab.descriptor] = tab.statusIcon and tab.statusIcon() or false
    end
end

SCENE_MANAGER = {
    GetSceneGroup = function() return sceneGroup end,
    IsSceneGroupShowing = function() return sceneGroup.state == "showing" or sceneGroup.state == "shown" end,
}

-- The addon loading, then its settings. `breakGame` can take something away.
local options
local function Load(breakGame)
    held, reads, readError, updates, listRefreshes, listOpens = {}, 0, nil, {}, 0, 0
    iconData = { { descriptor = "questJournal" }, { descriptor = "antiquityJournalKeyboard" }, { descriptor = "loreLibrary" } }
    sceneGroup = CallbackObject()
    sceneGroup.AddScene = Nothing
    -- The game's own callback, registered first, builds the bar.
    sceneGroup:RegisterCallback("StateChange", function(_, state)
        if state == SCENE_GROUP_SHOWING then DrawBar() end
    end)
    groupInfo = { menuBarIconData = iconData, sceneGroupBarFragment = {} }
    MAIN_MENU_KEYBOARD = {
        sceneGroupInfo = { journalSceneGroup = groupInfo },
        categoryInfo = { [MENU_CATEGORY_JOURNAL] = {} },
        AddRawScene = Nothing,
        UpdateSceneGroupButtons = DrawBar,
    }
    if breakGame then breakGame() end

    ACUR.db = { urgentDays = 2, soonDays = 7, remindTabBadge = true }
    LoadAddonFile("Journal.lua")
    AntiquityCuratorJournal = {}
    ACUR.Journal.Initialize()

    LibAddonMenu2 = {
        RegisterAddonPanel = function() return {} end,
        RegisterOptionControls = function(_, _, controls) options = controls end,
    }
    LoadAddonFile("Settings.lua")
    ACUR.Settings.Initialize()
end

local function Set(name, value)
    for _, option in ipairs(options) do
        if option.name == GetString(name) then return option.setFunc(value) end
    end
    error("no such setting")
end

local function Open() sceneGroup:Fire(SCENE_GROUP_SHOWING); sceneGroup:Fire(SCENE_GROUP_SHOWN) end
local function Close() sceneGroup:Fire(SCENE_GROUP_HIDDEN) end
local function Badge() return bar[ACUR.Journal.SCENE_NAME] end
local function Wait(seconds)
    now = now + seconds
    for _, update in pairs(updates) do update.callback() end
end

--------------------------------------------------------------------------------

print("\njournal badge: opening the Journal")
do
    Load()
    checkEqual("the tab follows Antiquities", iconData[3].descriptor, ACUR.Journal.SCENE_NAME)
    held = { now + 5 * DAY, false }
    Open()
    checkEqual("no badge for a soon lead and one that never expires", Badge(), false)
    checkEqual("the game's tabs are left alone", bar.antiquityJournalKeyboard, false)
    Close()
    now = now + 3 * DAY + 1
    Open()
    checkEqual("badge once the lead became urgent meanwhile", Badge(), ICON)
    Close()
    held = {}
    Open()
    checkEqual("none once it is gone", Badge(), false)
    checkEqual("one read of the leads each time", reads, 3)
end

print("\njournal badge: while the Journal is open")
do
    Load()
    held = { now + 2 * DAY + 10 }
    Open()
    checkEqual("not urgent yet", Badge(), false)
    Wait(30)
    checkEqual("time passes the threshold", Badge(), ICON)
    checkEqual("without reading the leads again", reads, 1)

    held = {}
    ACUR.Journal.OnLeadsChanged()
    checkEqual("dug up", Badge(), false)
    held = { now + DAY }
    ACUR.Journal.OnLeadsChanged()
    checkEqual("gained", Badge(), ICON)

    Wait(DAY + 1)
    checkEqual("an expired lead still held keeps it", Badge(), ICON)
    checkEqual("the list is left alone", listRefreshes, 0)
    held = {}
    Wait(30)
    checkEqual("gone without an event", Badge(), false)
    checkEqual("the list follows too", listRefreshes, 1)

    held = { now + DAY }
    scene:Fire(SCENE_SHOWING)
    checkEqual("showing the tab reads the list", listOpens, 1)
    checkEqual("and does not touch the tab bar yet", Badge(), false)
    scene:Fire(SCENE_SHOWN)
    checkEqual("once shown the badge agrees with the list", Badge(), ICON)
end

print("\njournal badge: while the Journal is closed")
do
    Load()
    held = { now + DAY }
    local drawn = 0
    MAIN_MENU_KEYBOARD.UpdateSceneGroupButtons = function() drawn = drawn + 1 end
    ACUR.Journal.OnLeadsChanged()
    checkEqual("a lead event before the first opening reads nothing", reads, 0)
    Open()
    checkEqual("checks every 30 seconds when open", updates.AntiquityCuratorBadge.ms, 30000)
    Close()
    checkEqual("and stops when closed", next(updates), nil)
    ACUR.Journal.OnLeadsChanged()
    checkEqual("a lead event leaves the hidden bar alone", drawn, 0)
end

print("\njournal badge: settings")
do
    Load()
    held = { now + 5 * DAY }
    Open()
    Set(SI_ACUR_SET_URGENT, 6)
    checkEqual("raising the urgent threshold shows it", Badge(), ICON)
    Set(SI_ACUR_SET_URGENT, 4)
    checkEqual("lowering it hides it", Badge(), false)
    Set(SI_ACUR_SET_URGENT, 5)
    checkEqual("and back", Badge(), ICON)
    Set(SI_ACUR_SET_REMIND_BADGE, false)
    checkEqual("turned off", Badge(), false)
    Close()
    reads = 0
    Open()
    checkEqual("still off when opened again", Badge(), false)
    checkEqual("without reading the leads", reads, 0)
    Set(SI_ACUR_SET_REMIND_BADGE, true)
    checkEqual("turned on again", Badge(), ICON)
end

print("\njournal badge: when the game changes")
do
    Load(function() MAIN_MENU_KEYBOARD.UpdateSceneGroupButtons = nil end)
    held = { now + DAY }
    Open()
    checkEqual("the tab stays without the update function", ACUR.Journal.IsAvailable(), true)
    checkEqual("without a badge", Badge(), false)
    ACUR.Journal.OnLeadsChanged()

    Load()
    readError = "no such function"
    Open()
    checkEqual("an error reading leads does not break the tab bar", Badge(), false)

    Load(function() MAIN_MENU_KEYBOARD.sceneGroupInfo = nil end)
    checkEqual("no tab at all without the main menu's internals", ACUR.Journal.IsAvailable(), false)
    ACUR.Journal.OnLeadsChanged()
    Set(SI_ACUR_SET_URGENT, 6)
    checkEqual("and lead events and settings still work", ACUR.db.urgentDays, 6)
end

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    error(string.format("%d of %d checks failed", failures, checks))
end

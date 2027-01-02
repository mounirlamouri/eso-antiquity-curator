local ACUR = AntiquityCurator

-- A tab in the keyboard Journal, right after Antiquities.
--
-- The game builds the Journal in keyboardingamescenes.lua: a scene group,
-- "journalSceneGroup", plus a list of tab icons handed to
-- MAIN_MENU_KEYBOARD:AddSceneGroup. There is no API for adding a tab, so this
-- does by hand what that code does for the game's own tabs: a scene, added to
-- the group, registered with the main menu, with an icon in the tab list.
--
-- It relies on main-menu internals (sceneGroupInfo, AddRawScene). Every one is
-- checked first; if a patch changes them the tab is simply not added and
-- /curator falls back to the floating window.
local Journal = {}
ACUR.Journal = Journal

Journal.SCENE_NAME = "antiquityCuratorKeyboard"

local SCENE_GROUP = "journalSceneGroup"
local AFTER_TAB = "antiquityJournalKeyboard"

-- The badge on the tab icon: what the game puts on mail about to expire, in the
-- same list where new mail gets its "new" marker (mailinbox_keyboard.lua).
local BADGE_ICON = "EsoUI/Art/Miscellaneous/timerRed_32.dds"
-- How often time alone can change the badge while the Journal is open: as often
-- as the list redraws its countdowns (UI.lua).
local BADGE_TICK_MS = 30 * 1000

local available = false
local hasBadge = false
local view
-- The leads the badge looks at, read when first needed; nil to read them again.
local badgeLeads

local function GetJournalInfo()
    local menu = MAIN_MENU_KEYBOARD
    if not (menu and menu.sceneGroupInfo and menu.categoryInfo and type(menu.AddRawScene) == "function") then
        return nil
    end
    local groupInfo = menu.sceneGroupInfo[SCENE_GROUP]
    local categoryInfo = menu.categoryInfo[MENU_CATEGORY_JOURNAL]
    local sceneGroup = SCENE_MANAGER:GetSceneGroup(SCENE_GROUP)
    if not (groupInfo and groupInfo.menuBarIconData and groupInfo.sceneGroupBarFragment and categoryInfo and sceneGroup) then
        return nil
    end
    return menu, groupInfo, categoryInfo, sceneGroup
end

local function CreateScene(panel)
    local scene = ZO_Scene:New(Journal.SCENE_NAME, SCENE_MANAGER)

    -- The same frame the Antiquities tab is shown in (keyboardingamescenes.lua),
    -- minus the category tree underlay, which this tab has no use for.
    scene:AddFragmentGroup(FRAGMENT_GROUP.MOUSE_DRIVEN_UI_WINDOW)
    scene:AddFragmentGroup(FRAGMENT_GROUP.FRAME_TARGET_STANDARD_RIGHT_PANEL)
    scene:AddFragmentGroup(FRAGMENT_GROUP.PLAYER_PROGRESS_BAR_KEYBOARD_CURRENT)
    scene:AddFragment(ZO_FadeSceneFragment:New(panel))
    scene:AddFragment(FRAME_EMOTE_FRAGMENT_JOURNAL)
    scene:AddFragment(RIGHT_BG_FRAGMENT)
    scene:AddFragment(TITLE_FRAGMENT)
    scene:AddFragment(JOURNAL_TITLE_FRAGMENT)
    scene:AddFragment(CODEX_WINDOW_SOUNDS)

    scene:RegisterCallback("StateChange", function(_, newState)
        if newState == SCENE_SHOWING then
            view:Open()
        elseif newState == SCENE_SHOWN then
            -- The list has just read the leads again, so the badge does too.
            -- Not before the scene is shown: until then the tab bar may have no
            -- tab selected, and updating it would select the first one.
            Journal.OnLeadsChanged()
        end
    end)
    return scene
end

-- The icon is drawn by tools/make_icons.py.
local function InsertTab(menuBarIconData)
    local tab = {
        categoryName = SI_ACUR_TITLE,
        descriptor   = Journal.SCENE_NAME,
        normal    = "AntiquityCurator/Textures/tab_up.dds",
        pressed   = "AntiquityCurator/Textures/tab_down.dds",
        highlight = "AntiquityCurator/Textures/tab_over.dds",
    }

    -- Right after Antiquities; at the end if that tab ever moves away.
    local position = #menuBarIconData + 1
    for index, iconData in ipairs(menuBarIconData) do
        if iconData.descriptor == AFTER_TAB then
            position = index + 1
            break
        end
    end
    table.insert(menuBarIconData, position, tab)
    return tab
end

--------------------------------------------------------------------------------
-- The badge: shown while a lead is in the reminders' very-soon band
--------------------------------------------------------------------------------

local function HasVerySoonLead()
    local db = ACUR.db
    badgeLeads = badgeLeads or ACUR.Model.BuildLeads()
    return ACUR.Classify.HasVerySoonLeads(badgeLeads, GetTimeStamp(), db.urgentDays, db.soonDays)
end

-- The tab's `statusIcon`. The game calls it for every tab it adds or updates,
-- so an error here would take the game's own Journal tabs down with this one.
local function BadgeIcon()
    if not ACUR.db.remindTabBadge then return nil end
    local ok, verySoon = pcall(HasVerySoonLead)
    return ok and verySoon and BADGE_ICON or nil
end

-- Redraws the tab bar if it is on screen. When it is not there is nothing to
-- do: the game builds it anew, asking BadgeIcon, each time the Journal opens.
function Journal.RefreshBadge()
    if hasBadge and SCENE_MANAGER:IsSceneGroupShowing(SCENE_GROUP) then
        MAIN_MENU_KEYBOARD:UpdateSceneGroupButtons(SCENE_GROUP)
    end
end

function Journal.OnLeadsChanged()
    badgeLeads = nil
    Journal.RefreshBadge()
end

-- A lead crossed a threshold, or ran out. This looks at the leads as last read:
-- read again, one that ran out but is still held would have 0 seconds left,
-- like one that never expires. One no longer held is gone from the list too,
-- should the game have sent no event for it.
local function OnBadgeTick()
    if not badgeLeads then return end
    for _, entry in ipairs(badgeLeads) do
        if not DoesAntiquityHaveLead(entry.antiquityId) then
            ACUR.UI.Refresh()
            Journal.OnLeadsChanged()
            return
        end
    end
    Journal.RefreshBadge()
end

-- Without what it needs from the game, the tab simply has no badge.
local function AddBadge(menu, sceneGroup, tab)
    if type(menu.UpdateSceneGroupButtons) ~= "function" or type(sceneGroup.RegisterCallback) ~= "function" then
        return
    end

    local name = ACUR.name .. "Badge"
    sceneGroup:RegisterCallback("StateChange", function(_, newState)
        if newState == SCENE_GROUP_SHOWING then
            EVENT_MANAGER:RegisterForUpdate(name, BADGE_TICK_MS, OnBadgeTick)
        elseif newState == SCENE_GROUP_HIDDEN then
            EVENT_MANAGER:UnregisterForUpdate(name)
            badgeLeads = nil
        end
    end)
    tab.statusIcon = BadgeIcon
    hasBadge = true
end

function Journal.Initialize()
    local menu, groupInfo, categoryInfo, sceneGroup = GetJournalInfo()
    if not menu then return end

    local panel = AntiquityCuratorJournal
    view = ACUR.UI.CreateJournalView(panel)
    local scene = CreateScene(panel)

    sceneGroup:AddScene(Journal.SCENE_NAME)
    menu:AddRawScene(Journal.SCENE_NAME, MENU_CATEGORY_JOURNAL, categoryInfo, SCENE_GROUP)
    local tab = InsertTab(groupInfo.menuBarIconData)
    -- The tab bar itself; AddSceneGroup gave it to the game's tabs only.
    scene:AddFragment(groupInfo.sceneGroupBarFragment)

    available = true
    AddBadge(menu, sceneGroup, tab)
end

function Journal.IsAvailable()
    return available
end

function Journal.Toggle()
    MAIN_MENU_KEYBOARD:ToggleScene(Journal.SCENE_NAME)
end

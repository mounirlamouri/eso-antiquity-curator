-- Hovers and clicks a row's Reward column with a stubbed game: which tooltip
-- shows, what it is given, and that the row still reacts. How the tooltips look
-- can only be seen in the client. Run with: py -3 tests/run.py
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

local calls = {}
local function Record(...) calls[#calls + 1] = table.concat({ ... }, " ") end
local function Take()
    local taken = table.concat(calls, "; ")
    calls = {}
    return taken
end

-- UI.lua reads many strings and constants as it loads; any will do.
function GetString(id) return tostring(id) end
function zo_strformat(id) return tostring(id) end
ZO_SortFilterList = { Subclass = function() return {} end }
ZO_ERROR_COLOR = { Colorize = function(_, text) return text end }
ZO_SUCCEEDED_TEXT = { Colorize = function(_, text) return "green " .. text end }
ZO_TOOLTIP_DEFAULT_COLOR = { UnpackRGB = function() return 1, 1, 1 end }
SI_LORE_LIBRARY_IN_LIBRARY, SI_LORE_LIBRARY_USE_TO_LEARN = "known", "unknown"
RIGHT, LEFT = 8, 2
MOUSE_BUTTON_INDEX_LEFT, MOUSE_BUTTON_INDEX_RIGHT = 1, 2

REWARD_ENTRY_TYPE_ITEM, REWARD_ENTRY_TYPE_COLLECTIBLE, REWARD_ENTRY_TYPE_ADD_CURRENCY = 1, 2, 3
REWARD_ENTRY_TYPE_REWARD_LIST, REWARD_ENTRY_TYPE_CHOICE = 4, 5
local ITEM_ID, COLLECTIBLE_ID, CURRENCY_ID, LIST_ID, CHOICE_ID, UNKNOWN_ID = 11, 12, 13, 14, 15, 16
local rewardTypes = { [11] = 1, [12] = 2, [13] = 3, [14] = 4, [15] = 5 }
function GetRewardType(rewardId) return rewardTypes[rewardId] end

local motifKnown = false
function IsItemLinkBookPartOfCollection(link) return link == "motif" end
function IsItemLinkBookKnown() return motifKnown end

local function Tooltip(name)
    return {
        name = name,
        SetReward = function(_, rewardId, quantity) Record(name, "reward", rewardId, "x" .. quantity) end,
        AddLine = function(_, text) Record(name, "line", text) end,
        AddVerticalPadding = function() end,
        HideComparativeTooltips = function() end,
    }
end
ItemTooltip, InformationTooltip = Tooltip("item"), Tooltip("info")
function InitializeTooltip(tooltip) Record(tooltip.name, "show") end
function SetTooltipText(tooltip) Record(tooltip.name, "text") end
function ClearTooltip(tooltip) Record(tooltip.name, "clear") end
function SetTrackedAntiquityId(antiquityId) Record("track", antiquityId) end
WORLD_MAP_MANAGER = { ShowAntiquityOnMap = function() end }

LoadAddonFile("UI.lua")

--------------------------------------------------------------------------------

local ACUR = AntiquityCurator
local UI = ACUR.UI

local function RewardCell(rewardId, rewardKind, link)
    local row = {
        view = {
            Row_OnMouseEnter = function() Record("highlight") end,
            Row_OnMouseExit = function() Record("unhighlight") end,
        },
        data = {
            antiquityId = 7, name = "Lamp", rewardId = rewardId, rewardKind = rewardKind, rewardName = "",
            reward = { link = link }, difficulty = 1, goalsDone = 0, goalsTotal = 1, loreTotal = 0, numRecovered = 0,
        },
    }
    return { GetParent = function() return row end }, row
end

local function Hover(...)
    UI.Reward_OnMouseEnter((RewardCell(...)))
    return Take()
end

print("\nreward tooltip")
do
    local LEAD = "highlight; info show; info text"
    checkEqual("item", Hover(ITEM_ID, ACUR.REWARD_FURNISHING, "furnishing"), "highlight; item show; item reward 11 x1")
    checkEqual("collectible", Hover(COLLECTIBLE_ID, ACUR.REWARD_COLLECTIBLE), "highlight; item show; item reward 12 x1")
    checkEqual("currency", Hover(CURRENCY_ID, ACUR.REWARD_CURRENCY), "highlight; item show; item reward 13 x1")
    checkEqual("one of several", Hover(LIST_ID, ACUR.REWARD_OTHER), "highlight; info show; info reward 14 x1")
    checkEqual("a choice", Hover(CHOICE_ID, ACUR.REWARD_OTHER), "highlight; info show; info reward 15 x1")
    checkEqual("no reward keeps the lead tooltip", Hover(0, ACUR.REWARD_NONE), LEAD)
    checkEqual("so does a reward the game does not know", Hover(UNKNOWN_ID, ACUR.REWARD_OTHER), LEAD)

    checkEqual("motif not known", Hover(ITEM_ID, ACUR.REWARD_MOTIF, "motif"),
        "highlight; item show; item reward 11 x1; item line green unknown")
    motifKnown = true
    checkEqual("the same motif once learned", Hover(ITEM_ID, ACUR.REWARD_MOTIF, "motif"),
        "highlight; item show; item reward 11 x1; item line known")

    local cell, row = RewardCell(ITEM_ID, ACUR.REWARD_FURNISHING, "furnishing")
    UI.Reward_OnMouseExit(cell)
    checkEqual("leaving clears both tooltips", Take(), "unhighlight; info clear; item clear")
    UI.Row_OnMouseEnter(row)
    checkEqual("the rest of the row keeps the lead tooltip", Take(), LEAD)
    UI.Reward_OnMouseUp(cell, MOUSE_BUTTON_INDEX_LEFT, true)
    checkEqual("a click still tracks the lead", Take(), "track 7")
    UI.Reward_OnMouseUp(cell, MOUSE_BUTTON_INDEX_LEFT, false)
    checkEqual("a click released elsewhere does not", Take(), "")
end

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    error(string.format("%d of %d checks failed", failures, checks))
end

-- Drives Reminders.lua through logins, reloads and zone changes with a stubbed
-- game: when it reads the leads, what it sends, and what it does not repeat.
-- Then the other chat lines, from AntiquityCurator.lua.
-- The stubs are not the game: zo_strformat here only knows <<n>> and
-- <<n[one/many]>>. Run with: py -3 tests/run.py
-- run.py provides LoadAddonFile(name).

local failures, checks = 0, 0

local function checkSent(label, actual, expected)
    checks = checks + 1
    local got, want = table.concat(actual, "\n        "), table.concat(expected, "\n        ")
    if got == want then
        print(string.format("  ok    %s", label))
    else
        failures = failures + 1
        print(string.format("  FAIL  %s\n     got:\n        %s\n     want:\n        %s", label, got, want))
    end
end

--------------------------------------------------------------------------------
-- The game
--------------------------------------------------------------------------------

EVENT_PLAYER_ACTIVATED, EVENT_PLAYER_DEACTIVATED, EVENT_ZONE_CHANGED, EVENT_ANTIQUITIES_UPDATED = 1, 2, 3, 4
CSA_CATEGORY_LARGE_TEXT, CENTER_SCREEN_ANNOUNCE_TYPE_DISPLAY_ANNOUNCEMENT = 1, 2
SOUNDS = { DISPLAY_ANNOUNCEMENT = "sound" }

local strings = {}
function ZO_CreateStringId(id, text) _G[id] = id; strings[id] = text end
function GetString(id) return strings[id] end
function zo_strformat(id, ...)
    local args = { ... }
    local text = strings[id]
    text = text:gsub("<<(%d)%[([^/]*)/([^%]]*)%]>>", function(n, one, many)
        return args[tonumber(n)] == 1 and one or many
    end)
    return (text:gsub("<<(%d)>>", function(n) return tostring(args[tonumber(n)]) end))
end
function ZO_GenerateCommaSeparatedListWithoutAnd(list) return table.concat(list, ", ") end
-- Nearest whole day, so the minutes that pass in a test do not show.
function ZO_FormatTimeLargestTwo(seconds) return string.format("%.0fd", seconds / (24 * 60 * 60)) end
function ZO_PreHook(name, hook)
    local original = _G[name]
    _G[name] = function(...) if not hook(...) then return original(...) end end
end

local sent, logged = {}, {}
local function Plain(text) return (text:gsub("|c%x%x%x%x%x%x", ""):gsub("|r", "")) end

local chatReady = true
CHAT_ROUTER = {}
function CHAT_ROUTER:AddSystemMessage(text)
    -- Like the game: no window yet, no message and no error.
    if chatReady then sent[#sent + 1] = "chat: " .. Plain(text) end
end
CENTER_SCREEN_ANNOUNCE = {}
function CENTER_SCREEN_ANNOUNCE:CreateMessageParams()
    return { SetText = function(self, text) self.text = text end, SetCSAType = function() end }
end
function CENTER_SCREEN_ANNOUNCE:AddMessageWithParams(params) sent[#sent + 1] = "screen: " .. Plain(params.text) end

local handlers, timers = {}, {}
EVENT_MANAGER = {}
function EVENT_MANAGER:RegisterForEvent(_, event, handler) handlers[event] = handler end
function zo_callLater(callback) timers[#timers + 1] = callback end

local now, zone, leads = 1000000, 3, {}
function GetTimeStamp() return now end

LibDebugLogger = function()
    return { Info = function(_, format, ...) logged[#logged + 1] = string.format(format, ...) end }
end

LoadAddonFile("Localization/en.lua")
LoadAddonFile("Chat.lua")

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

local ACUR = AntiquityCurator
local DAY = ACUR.DAY

ACUR.Model = {
    CurrentZoneId = function() return zone end,
    BuildLeads = function() return leads end,
}

local function Lead(name, zoneId, zoneName, days)
    local expiresAt, noExpiry = ACUR.Classify.ExpiresAt(now, days * DAY)
    return { name = name, zoneId = zoneId, zoneName = zoneName, expiresAt = expiresAt, noExpiry = noExpiry }
end

local function NewDb()
    ACUR.db = {
        urgentDays = 2, soonDays = 7,
        remindLoginChat = true, remindZoneChat = true, remindZoneOnlyExpiring = false, remindCenterScreen = true,
        reminderSession = { reloadAt = 0, loginShown = false, zones = {} },
    }
end

local function LoadUI() -- a login: fresh Lua state, same saved variables
    handlers, timers = {}, {}
    ReloadUI = function() end
    LoadAddonFile("Reminders.lua")
    ACUR.Reminders.Initialize()
end

local function Reload()
    ReloadUI("ingame")
    now = now + 20
    LoadUI()
end

local function RunTimers()
    local due = timers
    timers = {}
    for _, callback in ipairs(due) do callback() end
end

local function Take()
    local taken = sent
    sent = {}
    return taken
end

local function Activate() handlers[EVENT_PLAYER_ACTIVATED]() end

local function Travel(zoneId)
    handlers[EVENT_PLAYER_DEACTIVATED]()
    zone = zoneId
    Activate()
    RunTimers()
end

-- How every chat line starts, unlike the centre-screen ones.
local CHAT = "chat: [Antiquity Curator] "
local LOGIN_SOON = CHAT .. "1 lead expiring soon (in 5d). Type /curator to see your leads."

--------------------------------------------------------------------------------

print("\nreminders: login")
do
    NewDb(); LoadUI()
    zone = 3
    leads = { Lead("Coin", 19, "Stormhaven", 5) }
    chatReady = false
    Activate()
    checkSent("nothing is sent during the activation", Take(), {})
    chatReady = true
    RunTimers()
    checkSent("a soon lead gets the login line once chat exists", Take(), { LOGIN_SOON })
    checkSent("the log says what was read and sent", logged, {
        "login",
        "1 leads: 0 very soon (2 days), 1 soon (7 days), 0 with no timer",
        "chat: 1 lead expiring |cE8C15Asoon|r (in 5d). Type /curator to see your leads.",
    })

    now = now + 10 * 60
    Reload(); Activate(); RunTimers()
    checkSent("a /reloadui does not repeat it", Take(), {})
    now = now + 2 * 60 * 60
    Reload(); Activate(); RunTimers()
    checkSent("nor does a second one, hours later", Take(), {})

    -- Regression: logging out and back in within 30 minutes said nothing.
    now = now + 60
    LoadUI(); Activate(); RunTimers()
    checkSent("logging back in a minute later does", Take(), { LOGIN_SOON })

    ReloadUI("ingame")
    now = now + ACUR.RELOAD_MAX_SECONDS + 1
    LoadUI(); Activate(); RunTimers()
    checkSent("so does a login after a reload that crashed", Take(), { LOGIN_SOON })
end

print("\nreminders: a login that said nothing")
do
    -- Regression: a login that showed nothing kept the next reloads silent too.
    NewDb(); LoadUI()
    zone = 3
    leads = {}
    Activate(); RunTimers()
    checkSent("no leads, nothing sent", Take(), {})
    leads = { Lead("Coin", 19, "Stormhaven", 5) }
    now = now + 5 * 60
    Reload(); Activate(); RunTimers()
    checkSent("a reload 5 minutes later still reminds", Take(), { LOGIN_SOON })
end

print("\nreminders: lead timers that arrive late")
do
    NewDb(); LoadUI()
    zone = 3
    leads = { Lead("Coin", 3, "Glenumbra", 0) }
    Activate(); RunTimers()
    checkSent("a timer of 0 is in no band", Take(), { CHAT .. "Glenumbra: 1 lead" })
    leads = { Lead("Coin", 3, "Glenumbra", 5) }
    now = now + 5
    handlers[EVENT_ANTIQUITIES_UPDATED](); RunTimers()
    checkSent("the login line follows the data", Take(), { LOGIN_SOON })
    handlers[EVENT_ANTIQUITIES_UPDATED](); RunTimers()
    checkSent("only once", Take(), {})

    NewDb(); LoadUI()
    leads = {}
    Activate(); RunTimers(); Take()
    leads = { Lead("Coin", 19, "Stormhaven", 5) }
    now = now + ACUR.REMINDER_LOGIN_RETRY_SECONDS + 1
    handlers[EVENT_ANTIQUITIES_UPDATED](); RunTimers()
    checkSent("a change long after login is not a login reminder", Take(), {})
end

print("\nreminders: zones and warnings")
do
    NewDb(); LoadUI()
    zone = 3
    leads = {
        Lead("Breton Well", 3, "Glenumbra", 1), Lead("Coin", 3, "Glenumbra", 5),
        Lead("Urn", 19, "Stormhaven", 1), Lead("Rune", 0, "Any zone", 20), Lead("Pot", 20, "Rivenspire", 20),
    }
    Activate(); RunTimers()
    checkSent("login line first, then the zone's", Take(), {
        CHAT .. "2 leads expiring very soon, 1 soon (earliest in 1d). Type /curator to see your leads.",
        "screen: 2 leads expire very soon (earliest in 1d)",
        CHAT .. "Glenumbra: 2 leads, 1 expiring very soon, 1 soon (earliest in 1d)",
        "screen: Glenumbra: Breton Well expires very soon (in 1d)",
    })
    handlers[EVENT_ZONE_CHANGED]()
    checkSent("a subzone change says nothing", Take(), {})
    zone = 19
    handlers[EVENT_ZONE_CHANGED]()
    checkSent("walking into a zone speaks at once", Take(), {
        CHAT .. "Stormhaven: 1 lead, 1 expiring very soon (in 1d)", "screen: Stormhaven: Urn expires very soon (in 1d)",
    })
    Travel(3)
    checkSent("a zone speaks once per session", Take(), {})
    Reload(); Activate(); RunTimers()
    checkSent("also after a /reloadui", Take(), {})
    ACUR.db.remindZoneOnlyExpiring = true
    Travel(20)
    checkSent("only-expiring skips a zone with no banded lead", Take(), {})

    NewDb(); LoadUI()
    zone = 3
    leads = { Lead("Breton Well", 3, "Glenumbra", 1) }
    ACUR.db.remindLoginChat = false
    Activate(); RunTimers()
    checkSent("the zone warning replaces a login warning it covers", Take(), {
        CHAT .. "Glenumbra: 1 lead, 1 expiring very soon (in 1d)", "screen: Glenumbra: Breton Well expires very soon (in 1d)",
    })
    handlers[EVENT_ANTIQUITIES_UPDATED](); RunTimers()
    checkSent("and the login warning does not follow later", Take(), {})
end

print("\nreminders: zones after logging back in")
do
    NewDb(); LoadUI()
    zone = 3
    leads = { Lead("Pot", 3, "Glenumbra", 20) }
    Activate(); RunTimers()
    checkSent("the zone line", Take(), { CHAT .. "Glenumbra: 1 lead" })
    LoadUI(); Activate(); RunTimers()
    checkSent("again after logging back in", Take(), { CHAT .. "Glenumbra: 1 lead" })
end

print("\nreminders: a second loading screen before the check")
do
    NewDb(); LoadUI()
    zone = 3
    leads = { Lead("Coin", 19, "Stormhaven", 5) }
    Activate()
    handlers[EVENT_PLAYER_DEACTIVATED]()
    RunTimers()
    checkSent("nothing behind the loading screen", Take(), {})
    Activate(); RunTimers()
    checkSent("the login line comes after it", Take(), { LOGIN_SOON })
end

print("\nchat: the other lines")
do
    -- Load the addon the way the game does, with a Journal tab that fails.
    EVENT_ADD_ON_LOADED = 5
    function EVENT_MANAGER:UnregisterForEvent() end
    SLASH_COMMANDS = {}
    zo_strlower, zo_strtrim = string.lower, function(text) return text end
    local function Nothing() end
    ACUR.UI = { Initialize = Nothing }
    ACUR.Settings = { Initialize = Nothing }
    ACUR.Journal = { Initialize = function() error("no menu", 0) end }
    ACUR.Reminders = { Initialize = Nothing }
    NewDb()
    local db = ACUR.db
    ZO_SavedVars = { NewAccountWide = function() return db end }
    LoadAddonFile("AntiquityCurator.lua")
    handlers[EVENT_ADD_ON_LOADED](EVENT_ADD_ON_LOADED, "AntiquityCurator")
    checkSent("the Journal error", Take(), {
        CHAT .. "Could not add the Journal tab, using the floating window (no menu)",
    })

    local slash = SLASH_COMMANDS["/curator"]
    leads = { Lead("Coin", 19, "Stormhaven", 5), Lead("Urn", 3, "Glenumbra", 1), Lead("Pot", 3, "Glenumbra", 20) }
    -- Reminders and this command cover leads the list's checkbox hides.
    leads[1].skillTooLow, db.hideSkillTooLow = true, true
    slash("expiring")
    checkSent("/curator expiring", Take(), {
        CHAT .. "Urn (Glenumbra): 1d left", CHAT .. "Coin (Stormhaven): 5d left",
    })
    leads = {}
    slash("expiring")
    checkSent("/curator expiring with nothing to say", Take(), { CHAT .. "No lead expires within 7 days." })
    slash("help")
    checkSent("the help", Take(), {
        CHAT .. "/curator - open the leads list (Journal tab, or the window)",
        CHAT .. "/curator window - toggle the floating window",
        CHAT .. "/curator expiring - list leads running out soon in chat",
        CHAT .. "/curator settings - open the settings panel",
    })
end

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    error(string.format("%d of %d checks failed", failures, checks))
end

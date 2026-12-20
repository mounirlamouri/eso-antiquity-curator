local ACUR = AntiquityCurator

-- Reminds the player of leads about to run out:
--   - one chat line at login when any lead expires very soon or soon;
--   - one chat line the first time each session they arrive in a zone where
--     they hold leads;
--   - a centre-screen warning, at login and on arriving in a zone, when leads
--     there expire very soon.
-- What to say is decided in Classify.lua (bands, counts, which zone speaks,
-- one name or a count); this file reads the game and says it.
local Reminders = {}
ACUR.Reminders = Reminders

local Classify = ACUR.Classify

-- UI-load state, reset by /reloadui. Whatever must survive a reload lives in
-- ACUR.db.reminderSession instead.
local isActive = false        -- between EVENT_PLAYER_ACTIVATED and EVENT_PLAYER_DEACTIVATED
local sessionChecked = false  -- the first activation of this UI load has run
local lastZoneId = nil        -- zone last looked at, so subzone changes cost nothing

--------------------------------------------------------------------------------
-- Text
--------------------------------------------------------------------------------

-- "very soon" in red and "soon" in yellow, like the list's Expires column.
local function BandText(band)
    if band == ACUR.BAND_VERY_SOON then
        return ACUR.COLOR.urgent .. GetString(SI_ACUR_BAND_VERY_SOON) .. ACUR.COLOR.r
    end
    return ACUR.COLOR.soon .. GetString(SI_ACUR_BAND_SOON) .. ACUR.COLOR.r
end

-- The band parts of a chat line: "2 leads expiring very soon", "4 soon".
-- `longFormat` is the string for a part that does not follow another.
local function ClauseTexts(counts, longFormat)
    local texts = {}
    for _, clause in ipairs(Classify.ReminderClauses(counts)) do
        local format = clause.short and SI_ACUR_REMIND_SHORT_CLAUSE or longFormat
        texts[#texts + 1] = zo_strformat(format, clause.count, BandText(clause.band))
    end
    return texts
end

local function ShowChat(text)
    CHAT_ROUTER:AddSystemMessage(text)
end

-- Built like the game's own "Lead Acquired" announcement
-- (centerscreenannouncehandlers.lua), with the type and sound the game uses
-- for scripted announcements (EVENT_DISPLAY_ANNOUNCEMENT).
local function ShowWarning(text)
    local messageParams = CENTER_SCREEN_ANNOUNCE:CreateMessageParams(CSA_CATEGORY_LARGE_TEXT, SOUNDS.DISPLAY_ANNOUNCEMENT)
    messageParams:SetText(text)
    messageParams:SetCSAType(CENTER_SCREEN_ANNOUNCE_TYPE_DISPLAY_ANNOUNCEMENT)
    CENTER_SCREEN_ANNOUNCE:AddMessageWithParams(messageParams)
end

-- Texts produced during an activation wait `delayMs`, then `show` runs on
-- each in order. Kept for the next activation if another loading screen
-- started meanwhile.
local function NewDelayedQueue(delayMs, show)
    local queue = { items = {}, scheduled = false }

    local function Flush()
        queue.scheduled = false
        if not isActive then return end
        for _, text in ipairs(queue.items) do
            show(text)
        end
        ZO_ClearTable(queue.items)
    end

    function queue.Add(text)
        table.insert(queue.items, text)
    end

    function queue.Schedule()
        if queue.scheduled or #queue.items == 0 then return end
        queue.scheduled = true
        zo_callLater(Flush, delayMs)
    end

    return queue
end

local chatQueue = NewDelayedQueue(ACUR.REMINDER_CHAT_DELAY_MS, ShowChat)
local warningQueue = NewDelayedQueue(ACUR.REMINDER_WARNING_DELAY_MS, ShowWarning)

-- `afterLoading`: the text comes from an activation, so it waits (see the
-- delays in Constants.lua); otherwise (walking into a zone) it shows at once.
local function Say(text, afterLoading)
    if afterLoading then
        chatQueue.Add(text)
    else
        ShowChat(text)
    end
end

local function Warn(text, afterLoading)
    if afterLoading then
        warningQueue.Add(text)
    else
        ShowWarning(text)
    end
end

--------------------------------------------------------------------------------
-- Reminders
--------------------------------------------------------------------------------

local function BuildCounts()
    local db = ACUR.db
    return Classify.ReminderCounts(ACUR.Model.BuildLeads(), GetTimeStamp(), db.urgentDays, db.soonDays)
end

-- `zoneCounts`: the leads of the zone you log in to, whose own warning
-- RemindForZone queues right after this one.
local function RemindAtLogin(overall, zoneCounts)
    local db = ACUR.db
    if db.remindLoginChat and Classify.HasBandedLeads(overall) then
        local clauses = ZO_GenerateCommaSeparatedListWithoutAnd(ClauseTexts(overall, SI_ACUR_REMIND_LOGIN_CLAUSE))
        Say(zo_strformat(SI_ACUR_REMIND_LOGIN, GetString(SI_ACUR_TITLE), clauses), true)
    end

    if db.remindCenterScreen and not Classify.ZoneWarningCoversLogin(overall, zoneCounts) then
        local shape = Classify.WarningShape(overall)
        if shape == ACUR.WARNING_ONE then
            Warn(zo_strformat(SI_ACUR_WARN_ONE, overall.verySoonName, BandText(ACUR.BAND_VERY_SOON)), true)
        elseif shape == ACUR.WARNING_COUNT then
            Warn(zo_strformat(SI_ACUR_WARN_COUNT, overall.verySoon, BandText(ACUR.BAND_VERY_SOON)), true)
        end
    end
end

-- Announces the zone the player is in, once per zone per session. `byZone`
-- comes from the caller when it already counted the leads.
local function RemindForZone(byZone, afterLoading)
    local zoneId = ACUR.Model.CurrentZoneId()
    if not zoneId or zoneId == 0 or zoneId == lastZoneId then return end
    lastZoneId = zoneId

    local db = ACUR.db
    local announced = db.reminderSession.zones
    if announced[zoneId] then return end
    if not (db.remindZoneChat or db.remindCenterScreen) then return end

    if not byZone then
        local _
        _, byZone = BuildCounts()
    end
    local counts = byZone[zoneId]
    if not counts then return end

    local spoke = false
    if Classify.ShouldAnnounceZone(counts, db.remindZoneChat, db.remindZoneOnlyExpiring) then
        local parts = { zo_strformat(SI_ACUR_REMIND_ZONE, counts.zoneName, counts.total) }
        for _, text in ipairs(ClauseTexts(counts, SI_ACUR_REMIND_ZONE_CLAUSE)) do
            parts[#parts + 1] = text
        end
        Say(ZO_GenerateCommaSeparatedListWithoutAnd(parts), afterLoading)
        spoke = true
    end

    if db.remindCenterScreen then
        local shape = Classify.WarningShape(counts)
        local veryText = BandText(ACUR.BAND_VERY_SOON)
        if shape == ACUR.WARNING_ONE then
            Warn(zo_strformat(SI_ACUR_WARN_ZONE_ONE, counts.zoneName, counts.verySoonName, veryText), afterLoading)
            spoke = true
        elseif shape == ACUR.WARNING_COUNT then
            Warn(zo_strformat(SI_ACUR_WARN_ZONE_COUNT, counts.zoneName, counts.verySoon, veryText), afterLoading)
            spoke = true
        end
    end

    -- A zone that said nothing stays unannounced, so coming back after
    -- picking up a lead there still gets a line.
    if spoke then
        announced[zoneId] = true
    end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local function OnPlayerActivated()
    isActive = true
    local byZone

    if not sessionChecked then
        sessionChecked = true
        local session = ACUR.db.reminderSession
        if Classify.IsNewReminderSession(GetTimeStamp(), session.startedAt, ACUR.REMINDER_SESSION_GAP) then
            session.startedAt = GetTimeStamp()
            ZO_ClearTable(session.zones)
            local overall
            overall, byZone = BuildCounts()
            -- The zone's warning follows below: it cannot have been announced
            -- (the session's zones were just cleared) nor looked at yet.
            RemindAtLogin(overall, byZone[ACUR.Model.CurrentZoneId()])
        end
    end

    -- After the login line, so the zone you log in to comes second.
    RemindForZone(byZone, true)
    chatQueue.Schedule()
    warningQueue.Schedule()
end

local function OnPlayerDeactivated()
    isActive = false
end

-- Walking into another zone without a loading screen. Subzone changes land
-- here too; RemindForZone ignores them when the zone id stays the same.
local function OnZoneChanged()
    if isActive then
        RemindForZone(nil, false)
    end
end

function Reminders.Initialize()
    local name = ACUR.name .. "Reminders"
    EVENT_MANAGER:RegisterForEvent(name, EVENT_PLAYER_ACTIVATED, OnPlayerActivated)
    EVENT_MANAGER:RegisterForEvent(name, EVENT_PLAYER_DEACTIVATED, OnPlayerDeactivated)
    EVENT_MANAGER:RegisterForEvent(name, EVENT_ZONE_CHANGED, OnZoneChanged)
end

-- Exercises Classify.lua, which decides reward kinds, urgency and filtering
-- from plain values. Run with: py -3 tests/run.py

local failures, checks = 0, 0

local function check(label, condition, detail)
    checks = checks + 1
    if condition then
        print(string.format("  ok    %s", label))
    else
        failures = failures + 1
        print(string.format("  FAIL  %s%s", label, detail and ("  -> " .. detail) or ""))
    end
end

local function checkEqual(label, actual, expected)
    check(label, actual == expected, string.format("got %s, want %s", tostring(actual), tostring(expected)))
end

local ACUR = AntiquityCurator
local Classify = ACUR.Classify
local DAY = ACUR.DAY

--------------------------------------------------------------------------------

print("\nreward kind")
do
    checkEqual("no reward", Classify.RewardKind({ source = "none" }), ACUR.REWARD_NONE)
    checkEqual("nil reward", Classify.RewardKind(nil), ACUR.REWARD_NONE)
    checkEqual("furnishing", Classify.RewardKind({ source = "item", itemKind = "furnishing" }), ACUR.REWARD_FURNISHING)
    checkEqual("treasure", Classify.RewardKind({ source = "item", itemKind = "treasure" }), ACUR.REWARD_TREASURE)
    checkEqual("gear", Classify.RewardKind({ source = "item", itemKind = "gear" }), ACUR.REWARD_GEAR)
    checkEqual("mythic beats gear", Classify.RewardKind({ source = "item", itemKind = "gear", mythic = true }), ACUR.REWARD_MYTHIC)
    checkEqual("collectible", Classify.RewardKind({ source = "collectible" }), ACUR.REWARD_COLLECTIBLE)
    checkEqual("currency", Classify.RewardKind({ source = "currency" }), ACUR.REWARD_CURRENCY)
    checkEqual("reward list", Classify.RewardKind({ source = "list" }), ACUR.REWARD_OTHER)
    checkEqual("motif", Classify.RewardKind({ source = "item", itemKind = "motif" }), ACUR.REWARD_MOTIF)
    checkEqual("recipe", Classify.RewardKind({ source = "item", itemKind = "recipe" }), ACUR.REWARD_RECIPE)
    checkEqual("odd item", Classify.RewardKind({ source = "item", itemKind = "other" }), ACUR.REWARD_OTHER)
end

print("\nreward order")
do
    check("mythic sorts before treasure",
        Classify.RewardOrder(ACUR.REWARD_MYTHIC) < Classify.RewardOrder(ACUR.REWARD_TREASURE))
    check("none sorts last",
        Classify.RewardOrder(ACUR.REWARD_NONE) > Classify.RewardOrder(ACUR.REWARD_OTHER))
    checkEqual("unknown kind falls back to other",
        Classify.RewardOrder("nonsense"), Classify.RewardOrder(ACUR.REWARD_OTHER))
end

print("\nsort keys")
do
    -- Regression: name and expiresAt named each other as tiebreakers, and the
    -- game's ZO_TableOrderingFunction tail-calls into the tiebreaker, so a tie
    -- on both (an entry compared with itself) looped forever and froze the
    -- client when the Expires header was clicked.
    local keys = Classify.SORT_KEYS
    local columns = { "name", "zoneName", "expiresAt", "rewardOrder", "numRecovered" }
    for _, column in ipairs(columns) do
        local seen, key, steps = {}, column, 0
        while key and not seen[key] and keys[key] do
            seen[key] = true
            key = keys[key].tiebreaker
            steps = steps + 1
        end
        check(column .. ": tiebreak chain ends without a loop", key == nil,
            key and (seen[key] and ("loops back to " .. key) or ("unknown key " .. key)))
        check(column .. ": chain ends on the unique antiquityId", seen.antiquityId == true)
    end
    check("the default sort is a real column", keys[ACUR.defaults.sortKey] ~= nil,
        tostring(ACUR.defaults.sortKey))
end

print("\ncodex progress")
do
    checkEqual("never dug", Classify.CodexProgress(0, 3), ACUR.CODEX_NEW)
    checkEqual("one of three", Classify.CodexProgress(1, 3), ACUR.CODEX_PARTIAL)
    checkEqual("three of three", Classify.CodexProgress(3, 3), ACUR.CODEX_COMPLETE)
    checkEqual("past the codex", Classify.CodexProgress(4, 3), ACUR.CODEX_COMPLETE)
    checkEqual("no codex entries", Classify.CodexProgress(2, 0), ACUR.CODEX_NONE)
    checkEqual("no codex, never dug", Classify.CodexProgress(0, 0), ACUR.CODEX_NEW)
end

print("\nurgency")
do
    checkEqual("expired", Classify.Urgency(0, 2, 7), ACUR.URGENCY_EXPIRED)
    checkEqual("negative is expired", Classify.Urgency(-5, 2, 7), ACUR.URGENCY_EXPIRED)
    checkEqual("one day is urgent", Classify.Urgency(DAY, 2, 7), ACUR.URGENCY_URGENT)
    checkEqual("exactly two days is urgent", Classify.Urgency(2 * DAY, 2, 7), ACUR.URGENCY_URGENT)
    checkEqual("three days is soon", Classify.Urgency(3 * DAY, 2, 7), ACUR.URGENCY_SOON)
    checkEqual("eight days is fine", Classify.Urgency(8 * DAY, 2, 7), ACUR.URGENCY_OK)
end

print("\nfilters")
do
    local now = 1000000
    local context = { zoneId = 101, soonDays = 7, now = now }
    local inZone = { zoneId = 101, expiresAt = now + 20 * DAY, rewardKind = ACUR.REWARD_FURNISHING, numRecovered = 2 }
    local anyZone = { zoneId = 0, expiresAt = now + 3 * DAY, rewardKind = ACUR.REWARD_TREASURE, numRecovered = 0 }
    local elsewhere = { zoneId = 202, expiresAt = now + 30 * DAY, rewardKind = ACUR.REWARD_MYTHIC, isFragment = true, numRecovered = 0 }

    check("all keeps everything", Classify.PassesFilter(elsewhere, ACUR.FILTER_ALL, context))
    check("zone keeps this zone", Classify.PassesFilter(inZone, ACUR.FILTER_CURRENT_ZONE, context))
    check("zone keeps any-zone antiquities", Classify.PassesFilter(anyZone, ACUR.FILTER_CURRENT_ZONE, context))
    check("zone drops other zones", not Classify.PassesFilter(elsewhere, ACUR.FILTER_CURRENT_ZONE, context))
    check("expiring keeps 3 days", Classify.PassesFilter(anyZone, ACUR.FILTER_EXPIRING, context))
    check("expiring drops 20 days", not Classify.PassesFilter(inZone, ACUR.FILTER_EXPIRING, context))
    check("furnishing", Classify.PassesFilter(inZone, ACUR.FILTER_FURNISHING, context))
    check("treasure", Classify.PassesFilter(anyZone, ACUR.FILTER_TREASURE, context))
    check("motifs keeps a motif", Classify.PassesFilter({ rewardKind = ACUR.REWARD_MOTIF }, ACUR.FILTER_MOTIFS, context))
    check("motifs drops a furnishing", not Classify.PassesFilter(inZone, ACUR.FILTER_MOTIFS, context))
    check("fragments", Classify.PassesFilter(elsewhere, ACUR.FILTER_FRAGMENTS, context))
    check("non-fragment dropped", not Classify.PassesFilter(inZone, ACUR.FILTER_FRAGMENTS, context))
    check("never done keeps 0", Classify.PassesFilter(anyZone, ACUR.FILTER_NEVER_DONE, context))
    check("never done drops 2", not Classify.PassesFilter(inZone, ACUR.FILTER_NEVER_DONE, context))
end

print("\nsearch")
do
    local entry = { name = "Ancient Dwarven Lamp", zoneName = "Vvardenfell", rewardName = "", setName = "" }
    check("empty search keeps", Classify.MatchesSearch(entry, ""))
    check("case-insensitive name", Classify.MatchesSearch(entry, "dwarven"))
    check("zone", Classify.MatchesSearch(entry, "vvarden"))
    check("no match", not Classify.MatchesSearch(entry, "skyrim"))
    check("pattern characters are literal", not Classify.MatchesSearch(entry, "a.c"))
end

print("\nhiding leads the character lacks the skills for")
do
    local now = 1000000
    local entries = {
        { name = "Easy lamp", zoneId = 101, expiresAt = now + 3 * DAY },
        { name = "Hard lamp", zoneId = 101, expiresAt = now + 3 * DAY, skillTooLow = true },
        { name = "Hard urn",  zoneId = 202, expiresAt = now + 30 * DAY, skillTooLow = true },
        { name = "Easy urn",  zoneId = 202, expiresAt = now + 30 * DAY, skillTooLow = false },
    }
    local function Select(hide, filterId, search)
        local shown, hidden = Classify.SelectEntries(entries, {
            filterId = filterId or ACUR.FILTER_ALL, search = search or "", hideSkillTooLow = hide,
            context = { zoneId = 101, soonDays = 7, now = now },
        })
        local names = {}
        for index, entry in ipairs(shown) do names[index] = entry.name end
        return table.concat(names, ", "), hidden
    end
    local function checkSelect(label, wantNames, wantHidden, ...)
        local names, hidden = Select(...)
        checkEqual(label, names, wantNames)
        checkEqual(label .. ": count", hidden, wantHidden)
    end

    checkEqual("off by default", ACUR.defaults.hideSkillTooLow, false)
    checkSelect("off hides nothing", "Easy lamp, Hard lamp, Hard urn, Easy urn", 0, false)
    checkSelect("on hides skill-too-low leads", "Easy lamp, Easy urn", 2, true)
    checkSelect("combines with the filter", "Easy lamp", 1, true, ACUR.FILTER_EXPIRING)
    checkSelect("combines with the search", "Easy urn", 1, true, nil, "urn")
    checkSelect("counts only what it hides itself", "", 0, true, ACUR.FILTER_EXPIRING, "urn")

    local summary = Classify.Summarize(entries, now, 2, 7)
    checkEqual("the summary still counts every lead", summary.total, 4)
    checkEqual("and every expiring one", summary.soon, 2)
    checkEqual("so do reminders", Classify.ReminderCounts(entries, now, 2, 7).soon, 2)
end

print("\nsummary")
do
    local now = 0
    local entries = {
        { expiresAt = -1 },          -- expired: counts as urgent
        { expiresAt = DAY },         -- urgent
        { expiresAt = 5 * DAY },     -- soon
        { expiresAt = 20 * DAY },    -- fine
    }
    local summary = Classify.Summarize(entries, now, 2, 7)
    checkEqual("total", summary.total, 4)
    checkEqual("urgent", summary.urgent, 2)
    checkEqual("soon", summary.soon, 1)
end

print("\nleads with no expiry")
do
    -- The game returns 0 from GetAntiquityLeadTimeRemainingSeconds for a lead
    -- that never expires; it used to show as Expired and would have become a
    -- "very soon" reminder at every login.
    local now = 1000000
    local expiresAt, noExpiry = Classify.ExpiresAt(now, 0)
    checkEqual("0 seconds left never expires", expiresAt, math.huge)
    checkEqual("0 seconds left is flagged", noExpiry, true)
    checkEqual("negative seconds left never expires", (Classify.ExpiresAt(now, -3)), math.huge)
    checkEqual("nil seconds left never expires", (Classify.ExpiresAt(now, nil)), math.huge)
    local realAt, realFlag = Classify.ExpiresAt(now, 3 * DAY)
    checkEqual("a real time left adds to now", realAt, now + 3 * DAY)
    checkEqual("a real time left is not flagged", realFlag, false)

    local secondsLeft = expiresAt - now
    checkEqual("infinite time left is OK", Classify.Urgency(secondsLeft, 2, 7), ACUR.URGENCY_OK)
    checkEqual("infinite time left has no band", Classify.Band(secondsLeft, 2, 7), nil)
    checkEqual("a real lead that ran out is still expired", Classify.Urgency(realAt - (now + 4 * DAY), 2, 7), ACUR.URGENCY_EXPIRED)

    local never = { name = "Eternal", zoneId = 3, zoneName = "Glenumbra", expiresAt = expiresAt, noExpiry = true }
    local soon = { name = "Soon", zoneId = 3, zoneName = "Glenumbra", expiresAt = now + 4 * DAY }
    local overall, byZone = Classify.ReminderCounts({ never, soon }, now, 2, 7)
    checkEqual("no-expiry lead counts in the total", overall.total, 2)
    checkEqual("no-expiry lead is not very soon", overall.verySoon, 0)
    checkEqual("only the real lead is soon", overall.soon, 1)
    checkEqual("only the real lead sets the earliest", overall.earliestSeconds, soon.expiresAt - now)
    checkEqual("no-expiry lead counts in its zone's total", byZone[3].total, 2)
    checkEqual("no-expiry lead is in no zone band", byZone[3].verySoon, 0)

    local summary = Classify.Summarize({ never }, now, 2, 7)
    checkEqual("summary: total", summary.total, 1)
    checkEqual("summary: not urgent", summary.urgent, 0)
    checkEqual("summary: not soon", summary.soon, 0)

    check("expiring filter drops it",
        not Classify.PassesFilter(never, ACUR.FILTER_EXPIRING, { zoneId = 3, soonDays = 7, now = now }))

    -- What ZO_TableOrderingFunction does with isNumeric expiresAt: compare
    -- with < and >, and on neither go to the tiebreaker (name).
    check("sorts after any real time", soon.expiresAt < never.expiresAt and not (never.expiresAt < soon.expiresAt))
    check("two no-expiry leads tie, so the tiebreaker decides",
        not (math.huge < math.huge) and not (math.huge > math.huge))
    check("expiresAt stays a number for the sort", type(tonumber(never.expiresAt)) == "number")
end

print("\nreminder bands")
do
    checkEqual("expired is very soon", Classify.Band(-5, 2, 7), ACUR.BAND_VERY_SOON)
    checkEqual("zero is very soon", Classify.Band(0, 2, 7), ACUR.BAND_VERY_SOON)
    checkEqual("one day is very soon", Classify.Band(DAY, 2, 7), ACUR.BAND_VERY_SOON)
    checkEqual("exactly two days is very soon", Classify.Band(2 * DAY, 2, 7), ACUR.BAND_VERY_SOON)
    checkEqual("three days is soon", Classify.Band(3 * DAY, 2, 7), ACUR.BAND_SOON)
    checkEqual("exactly seven days is soon", Classify.Band(7 * DAY, 2, 7), ACUR.BAND_SOON)
    checkEqual("eight days is in no band", Classify.Band(8 * DAY, 2, 7), nil)
    checkEqual("thresholds follow the settings", Classify.Band(3 * DAY, 4, 7), ACUR.BAND_VERY_SOON)
end

print("\nreminder counts")
do
    local now = 1000
    local entries = {
        { name = "Breton Well",   zoneId = 3,   zoneName = "Glenumbra",  expiresAt = now + DAY },       -- very soon
        { name = "Old Coin",      zoneId = 3,   zoneName = "Glenumbra",  expiresAt = now + 4 * DAY },   -- soon
        { name = "Pottery",       zoneId = 3,   zoneName = "Glenumbra",  expiresAt = now + 20 * DAY },  -- no band
        { name = "Lost Lamp",     zoneId = 19,  zoneName = "Stormhaven", expiresAt = now - 10 },        -- expired: very soon
        { name = "Stormhaven Urn", zoneId = 19, zoneName = "Stormhaven", expiresAt = now + 2 * DAY },   -- very soon
        { name = "Anywhere Rune", zoneId = 0,   zoneName = "Any zone",   expiresAt = now + 3 * DAY },   -- soon, no zone
        { name = "Far Off",       zoneId = 0,   zoneName = "Any zone",   expiresAt = now + 30 * DAY },  -- no band, no zone
    }
    local overall, byZone = Classify.ReminderCounts(entries, now, 2, 7)
    checkEqual("overall total", overall.total, 7)
    checkEqual("overall very soon (expired included)", overall.verySoon, 3)
    checkEqual("overall soon (any-zone lead included)", overall.soon, 2)

    local glenumbra, stormhaven = byZone[3], byZone[19]
    checkEqual("Glenumbra total", glenumbra.total, 3)
    checkEqual("Glenumbra very soon", glenumbra.verySoon, 1)
    checkEqual("Glenumbra soon", glenumbra.soon, 1)
    checkEqual("Glenumbra keeps its name", glenumbra.zoneName, "Glenumbra")
    checkEqual("Glenumbra names its one very-soon lead", glenumbra.verySoonName, "Breton Well")
    checkEqual("Stormhaven very soon", stormhaven.verySoon, 2)
    checkEqual("Stormhaven soon", stormhaven.soon, 0)
    checkEqual("zone 0 gets no zone entry", byZone[0], nil)

    local emptyOverall, emptyZones = Classify.ReminderCounts({}, now, 2, 7)
    checkEqual("no leads: total", emptyOverall.total, 0)
    checkEqual("no leads: no earliest", emptyOverall.earliestSeconds, nil)

    local timed, timedZones = Classify.ReminderCounts({
        { name = "Gone",  zoneId = 3,  zoneName = "Glenumbra",  expiresAt = now - DAY },
        { name = "Later", zoneId = 3,  zoneName = "Glenumbra",  expiresAt = now + 6 * DAY },
        { name = "First", zoneId = 3,  zoneName = "Glenumbra",  expiresAt = now + 5 * DAY },
        { name = "Any",   zoneId = 0,  zoneName = "Any zone",   expiresAt = now + 3 * DAY },
        { name = "Far",   zoneId = 20, zoneName = "Rivenspire", expiresAt = now + 20 * DAY },
    }, now, 2, 7)
    checkEqual("earliest overall, not the expired one", timed.earliestSeconds, 3 * DAY)
    checkEqual("earliest in the zone, whatever the order", timedZones[3].earliestSeconds, 5 * DAY)
    checkEqual("a zone with no lead in a band has none", timedZones[20].earliestSeconds, nil)
    -- "Gone" is very soon but has no time; a warning must not borrow a soon lead's.
    checkEqual("no very-soon time from an expired or soon lead", timed.verySoonSeconds, nil)
    local very = Classify.ReminderCounts({
        { name = "Two", zoneId = 3, zoneName = "Glenumbra", expiresAt = now + 1.5 * DAY },
        { name = "One", zoneId = 3, zoneName = "Glenumbra", expiresAt = now + DAY },
    }, now, 2, 7)
    checkEqual("earliest of the very-soon leads", very.verySoonSeconds, DAY)
    checkEqual("no leads: no zones", next(emptyZones), nil)
end

print("\njournal tab badge")
do
    local now = 1000000
    local function Badge(...)
        local entries = {}
        for i, seconds in ipairs({ ... }) do
            entries[i] = { zoneId = 0, name = "Lead", expiresAt = now + seconds }
        end
        return Classify.HasVerySoonLeads(entries, now, 2, 7)
    end
    checkEqual("no leads", Badge(), false)
    checkEqual("a soon lead is not enough", Badge(2 * DAY + 1, 5 * DAY), false)
    checkEqual("a lead at the urgent threshold", Badge(5 * DAY, 2 * DAY), true)
    checkEqual("an expired lead still held", Badge(-1), true)
    checkEqual("a lead that never expires", Badge(math.huge), false)
end

print("\nlogin reminder")
do
    check("very soon only", Classify.HasBandedLeads({ total = 3, verySoon = 1, soon = 0 }))
    check("soon only", Classify.HasBandedLeads({ total = 3, verySoon = 0, soon = 2 }))
    check("both bands empty says nothing", not Classify.HasBandedLeads({ total = 9, verySoon = 0, soon = 0 }))
    check("nil counts says nothing", not Classify.HasBandedLeads(nil))
end

print("\nzone announcement")
do
    local banded = { total = 3, verySoon = 1, soon = 0 }
    local quiet = { total = 2, verySoon = 0, soon = 0 }
    check("leads, setting on", Classify.ShouldAnnounceZone(quiet, true, false))
    check("setting off", not Classify.ShouldAnnounceZone(banded, false, false))
    check("no leads in the zone", not Classify.ShouldAnnounceZone(nil, true, false))
    check("empty counts", not Classify.ShouldAnnounceZone({ total = 0, verySoon = 0, soon = 0 }, true, false))
    check("only expiring: banded zone announces", Classify.ShouldAnnounceZone(banded, true, true))
    check("only expiring: quiet zone does not", not Classify.ShouldAnnounceZone(quiet, true, true))
    check("only expiring: soon counts", Classify.ShouldAnnounceZone({ total = 1, verySoon = 0, soon = 1 }, true, true))
end

print("\nchat clauses")
do
    local both = Classify.ReminderClauses({ verySoon = 2, soon = 4 })
    checkEqual("both: two clauses", #both, 2)
    checkEqual("both: very soon first", both[1].band, ACUR.BAND_VERY_SOON)
    checkEqual("both: very soon count", both[1].count, 2)
    checkEqual("both: very soon is long", both[1].short, false)
    checkEqual("both: soon second", both[2].band, ACUR.BAND_SOON)
    checkEqual("both: soon count", both[2].count, 4)
    checkEqual("both: soon is short", both[2].short, true)

    local soonOnly = Classify.ReminderClauses({ verySoon = 0, soon = 3 })
    checkEqual("soon only: one clause", #soonOnly, 1)
    checkEqual("soon only: band", soonOnly[1].band, ACUR.BAND_SOON)
    checkEqual("soon only: long form", soonOnly[1].short, false)

    local verySoonOnly = Classify.ReminderClauses({ verySoon = 1, soon = 0 })
    checkEqual("very soon only: one clause", #verySoonOnly, 1)
    checkEqual("very soon only: band", verySoonOnly[1].band, ACUR.BAND_VERY_SOON)

    checkEqual("neither: no clause", #Classify.ReminderClauses({ verySoon = 0, soon = 0 }), 0)
end

print("\ncentre-screen warning shape")
do
    checkEqual("no very-soon lead: no warning", Classify.WarningShape({ verySoon = 0, soon = 5 }), nil)
    checkEqual("nil counts: no warning", Classify.WarningShape(nil), nil)
    checkEqual("one: by name", Classify.WarningShape({ verySoon = 1, soon = 0 }), ACUR.WARNING_ONE)
    checkEqual("two: a count", Classify.WarningShape({ verySoon = 2, soon = 0 }), ACUR.WARNING_COUNT)
end

print("\nlogin warning vs login zone warning")
do
    local overall = { total = 5, verySoon = 2, soon = 1 }
    check("zone holds every very-soon lead: zone warning covers it",
        Classify.ZoneWarningCoversLogin(overall, { total = 3, verySoon = 2, soon = 0 }))
    check("one very-soon lead, in the login zone",
        Classify.ZoneWarningCoversLogin({ total = 1, verySoon = 1, soon = 0 }, { total = 1, verySoon = 1, soon = 0 }))
    check("zone holds only some: both warnings",
        not Classify.ZoneWarningCoversLogin(overall, { total = 3, verySoon = 1, soon = 0 }))
    check("zone has no very-soon lead: login warning",
        not Classify.ZoneWarningCoversLogin(overall, { total = 3, verySoon = 0, soon = 1 }))
    check("no leads in the login zone: login warning", not Classify.ZoneWarningCoversLogin(overall, nil))
    check("nothing very soon anywhere: nothing to cover",
        not Classify.ZoneWarningCoversLogin({ total = 2, verySoon = 0, soon = 0 }, { total = 2, verySoon = 0, soon = 0 }))

    -- End to end on counts: every very-soon lead in Glenumbra, one elsewhere only soon.
    local now = 0
    local overallCounts, byZone = Classify.ReminderCounts({
        { name = "Breton Well", zoneId = 3,  zoneName = "Glenumbra",  expiresAt = DAY },
        { name = "Urn",         zoneId = 19, zoneName = "Stormhaven", expiresAt = 5 * DAY },
        { name = "Rune",        zoneId = 0,  zoneName = "Any zone",   expiresAt = 3 * DAY },
    }, now, 2, 7)
    check("login in Glenumbra: only the zone warning", Classify.ZoneWarningCoversLogin(overallCounts, byZone[3]))
    check("login in Stormhaven: the login warning", not Classify.ZoneWarningCoversLogin(overallCounts, byZone[19]))
end

print("\nlogin or reload")
do
    local limit = ACUR.RELOAD_MAX_SECONDS
    local now = 50000
    check("no reload noted is a login", not Classify.IsReload(now, 0, limit))
    check("nil is a login", not Classify.IsReload(now, nil, limit))
    check("20 seconds after ReloadUI is the reload", Classify.IsReload(now, now - 20, limit))
    check("the same second is the reload", Classify.IsReload(now, now, limit))
    check("a note left by a crash is a login", not Classify.IsReload(now, now - limit - 1, limit))
    check("a note in the future (clock change) is a login", not Classify.IsReload(now, now + 60, limit))
end

print("\ntidy spaces")
do
    checkEqual("German days and hours", Classify.TidySpaces("33 Tage  12 h   "), "33 Tage 12 h")
    checkEqual("no-break spaces", Classify.TidySpaces("33 Tage  12\194\160h\194\160  "), "33 Tage 12 h")
    checkEqual("Chinese is left whole", Classify.TidySpaces("33天  12小时 "), "33天 12小时")
    checkEqual("nothing to tidy", Classify.TidySpaces("33d 12h"), "33d 12h")
end

print("\nreminder defaults")
do
    local defaults = ACUR.defaults
    checkEqual("login chat on", defaults.remindLoginChat, true)
    checkEqual("zone chat on", defaults.remindZoneChat, true)
    checkEqual("only expiring zones off", defaults.remindZoneOnlyExpiring, false)
    checkEqual("centre-screen warning on", defaults.remindCenterScreen, true)
    checkEqual("journal tab badge on", defaults.remindTabBadge, true)
    checkEqual("no reload noted", defaults.reminderSession.reloadAt, 0)
    checkEqual("login reminder not shown", defaults.reminderSession.loginShown, false)
end

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    error(string.format("%d of %d checks failed", failures, checks))
end

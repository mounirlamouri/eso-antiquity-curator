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

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    error(string.format("%d of %d checks failed", failures, checks))
end

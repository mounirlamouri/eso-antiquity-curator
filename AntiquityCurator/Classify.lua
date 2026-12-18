local ACUR = AntiquityCurator

-- Decisions about a lead that need no game API: what kind of reward it is, how
-- urgent it is, and whether a filter keeps it. Model.lua reads the game and
-- hands plain values to these, so they can be tested outside the client.
local Classify = {}
ACUR.Classify = Classify

--------------------------------------------------------------------------------
-- Reward kind
--------------------------------------------------------------------------------

-- `reward` is what Model.DescribeReward made of a reward id:
--   { source = "item" | "collectible" | "currency" | "list" | "none",
--     itemKind = "furnishing" | "treasure" | "gear" | "motif" | "recipe" | "other",  -- items only
--     mythic = true/false }                                      -- items only
function Classify.RewardKind(reward)
    if not reward or reward.source == "none" then
        return ACUR.REWARD_NONE
    end
    if reward.source == "collectible" then
        return ACUR.REWARD_COLLECTIBLE
    end
    if reward.source == "currency" then
        return ACUR.REWARD_CURRENCY
    end
    if reward.source == "item" then
        if reward.mythic then return ACUR.REWARD_MYTHIC end
        if reward.itemKind == "furnishing" then return ACUR.REWARD_FURNISHING end
        if reward.itemKind == "treasure" then return ACUR.REWARD_TREASURE end
        if reward.itemKind == "gear" then return ACUR.REWARD_GEAR end
        if reward.itemKind == "motif" then return ACUR.REWARD_MOTIF end
        if reward.itemKind == "recipe" then return ACUR.REWARD_RECIPE end
    end
    return ACUR.REWARD_OTHER
end

-- Sorting the reward column groups like with like, most sought-after first.
local REWARD_ORDER = {
    [ACUR.REWARD_MYTHIC]      = 1,
    [ACUR.REWARD_COLLECTIBLE] = 2,
    [ACUR.REWARD_FURNISHING]  = 3,
    [ACUR.REWARD_MOTIF]       = 4,
    [ACUR.REWARD_RECIPE]      = 5,
    [ACUR.REWARD_GEAR]        = 6,
    [ACUR.REWARD_TREASURE]    = 7,
    [ACUR.REWARD_CURRENCY]    = 8,
    [ACUR.REWARD_OTHER]       = 9,
    [ACUR.REWARD_NONE]        = 10,
}

function Classify.RewardOrder(kind)
    return REWARD_ORDER[kind] or REWARD_ORDER[ACUR.REWARD_OTHER]
end

--------------------------------------------------------------------------------
-- Sort keys
--------------------------------------------------------------------------------

-- For ZO_TableOrderingFunction. On a tie it moves to the key's tiebreaker
-- with a Lua tail call, so a loop of tiebreakers (a -> b -> a) never errors:
-- it spins forever and freezes the game. Every chain must end on a key with
-- no tiebreaker, and that last key must be unique per entry.
--
-- Chains: any column -> expiresAt -> name -> antiquityId (unique, stops).
Classify.SORT_KEYS = {
    zoneName     = { tiebreaker = "expiresAt" },
    rewardOrder  = { tiebreaker = "expiresAt", isNumeric = true },
    numRecovered = { tiebreaker = "expiresAt", isNumeric = true },
    expiresAt    = { tiebreaker = "name", isNumeric = true },
    name         = { tiebreaker = "antiquityId" },
    antiquityId  = { isNumeric = true },
}

--------------------------------------------------------------------------------
-- Codex progress
--------------------------------------------------------------------------------

function Classify.CodexProgress(numRecovered, numEntries)
    if numRecovered == 0 then
        return ACUR.CODEX_NEW
    end
    if not numEntries or numEntries == 0 then
        return ACUR.CODEX_NONE
    end
    if numRecovered >= numEntries then
        return ACUR.CODEX_COMPLETE
    end
    return ACUR.CODEX_PARTIAL
end

--------------------------------------------------------------------------------
-- Urgency
--------------------------------------------------------------------------------

function Classify.Urgency(secondsLeft, urgentDays, soonDays)
    if not secondsLeft or secondsLeft <= 0 then
        return ACUR.URGENCY_EXPIRED
    end
    if secondsLeft <= urgentDays * ACUR.DAY then
        return ACUR.URGENCY_URGENT
    end
    if secondsLeft <= soonDays * ACUR.DAY then
        return ACUR.URGENCY_SOON
    end
    return ACUR.URGENCY_OK
end

--------------------------------------------------------------------------------
-- Filters
--------------------------------------------------------------------------------

-- An antiquity with zone 0 can be scryed anywhere, so it is in every zone.
function Classify.IsInZone(entry, zoneId)
    return entry.zoneId == 0 or entry.zoneId == zoneId
end

-- `context` = { zoneId = current zone, soonDays = n, now = timestamp }
function Classify.PassesFilter(entry, filterId, context)
    if filterId == ACUR.FILTER_CURRENT_ZONE then
        return Classify.IsInZone(entry, context.zoneId)
    elseif filterId == ACUR.FILTER_EXPIRING then
        return (entry.expiresAt - context.now) <= context.soonDays * ACUR.DAY
    elseif filterId == ACUR.FILTER_FURNISHING then
        return entry.rewardKind == ACUR.REWARD_FURNISHING
    elseif filterId == ACUR.FILTER_TREASURE then
        return entry.rewardKind == ACUR.REWARD_TREASURE
    elseif filterId == ACUR.FILTER_MOTIFS then
        return entry.rewardKind == ACUR.REWARD_MOTIF
    elseif filterId == ACUR.FILTER_FRAGMENTS then
        return entry.isFragment == true
    elseif filterId == ACUR.FILTER_NEVER_DONE then
        return entry.numRecovered == 0
    end
    return true
end

-- Plain-text search across what the row shows.
function Classify.MatchesSearch(entry, needle)
    if not needle or needle == "" then return true end
    local haystack = string.lower(table.concat({
        entry.name or "", entry.zoneName or "", entry.rewardName or "", entry.setName or "",
    }, "\n"))
    return string.find(haystack, string.lower(needle), 1, true) ~= nil
end

--------------------------------------------------------------------------------
-- Summary line
--------------------------------------------------------------------------------

-- Counts for the line under the list: how many leads, how many urgent, how
-- many soon. Each lead counts once, in its tightest bucket.
function Classify.Summarize(entries, now, urgentDays, soonDays)
    local summary = { total = 0, urgent = 0, soon = 0 }
    for _, entry in ipairs(entries) do
        summary.total = summary.total + 1
        local urgency = Classify.Urgency(entry.expiresAt - now, urgentDays, soonDays)
        if urgency == ACUR.URGENCY_URGENT or urgency == ACUR.URGENCY_EXPIRED then
            summary.urgent = summary.urgent + 1
        elseif urgency == ACUR.URGENCY_SOON then
            summary.soon = summary.soon + 1
        end
    end
    return summary
end

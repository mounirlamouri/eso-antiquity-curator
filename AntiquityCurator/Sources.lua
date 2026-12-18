local ACUR = AntiquityCurator

-- Where a lead comes from. The game exposes no such data, so this has two
-- parts:
--
--  * a log, filled from EVENT_ANTIQUITY_LEAD_ACQUIRED, of the zone the player
--    was in when each lead dropped. It only knows leads acquired while the
--    addon was installed.
--  * a hand-made table, KNOWN, for antiquities whose leads come from somewhere
--    specific (a boss, fishing, a quest...). Empty for now; see README.
local Sources = {}
ACUR.Sources = Sources

-- [antiquityId] = SI_ string id describing where the lead drops.
-- Example once filled: [123] = SI_ACUR_SOURCE_FISHING,
Sources.KNOWN = {}

local function OnLeadAcquired(_, antiquityId)
    ACUR.db.leadLog[antiquityId] = {
        zoneId = ACUR.Model.CurrentZoneId(),
        at     = GetTimeStamp(),
    }
end

function Sources.Initialize()
    EVENT_MANAGER:RegisterForEvent(ACUR.name .. "Sources", EVENT_ANTIQUITY_LEAD_ACQUIRED, OnLeadAcquired)
end

-- { known = "text" or nil, loggedZoneId = n or nil, loggedAt = timestamp or nil }
function Sources.Describe(antiquityId)
    local known = Sources.KNOWN[antiquityId]
    local logged = ACUR.db and ACUR.db.leadLog[antiquityId]
    return {
        known        = known and GetString(known) or nil,
        loggedZoneId = logged and logged.zoneId or nil,
        loggedAt     = logged and logged.at or nil,
    }
end

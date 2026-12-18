local ACUR = AntiquityCurator

local Settings = {}
ACUR.Settings = Settings

Settings.PANEL_ID = "AntiquityCurator_Options"

function Settings.Initialize()
    local LAM = LibAddonMenu2
    if not LAM then return end

    local db, defaults = ACUR.db, ACUR.defaults

    Settings.panel = LAM:RegisterAddonPanel(Settings.PANEL_ID, {
        type        = "panel",
        name        = GetString(SI_ACUR_TITLE),
        displayName = GetString(SI_ACUR_TITLE),
        author      = "mawneer",
        version     = ACUR.version,
        slashCommand = "/curatorconfig",
        registerForRefresh  = true,
        registerForDefaults = true,
    })

    LAM:RegisterOptionControls(Settings.PANEL_ID, {
        { type = "header", name = GetString(SI_ACUR_SET_EXPIRY) },
        {
            type = "slider",
            name = GetString(SI_ACUR_SET_URGENT),
            tooltip = GetString(SI_ACUR_SET_URGENT_TT),
            min = 1, max = 14, step = 1,
            getFunc = function() return db.urgentDays end,
            setFunc = function(value)
                db.urgentDays = value
                if db.soonDays < value then db.soonDays = value end
                ACUR.UI.RefreshVisible()
            end,
            default = defaults.urgentDays,
        },
        {
            type = "slider",
            name = GetString(SI_ACUR_SET_SOON),
            tooltip = GetString(SI_ACUR_SET_SOON_TT),
            min = 1, max = 30, step = 1,
            getFunc = function() return db.soonDays end,
            setFunc = function(value)
                db.soonDays = math.max(value, db.urgentDays)
                ACUR.UI.RefreshVisible()
            end,
            default = defaults.soonDays,
        },

        { type = "header", name = GetString(SI_ACUR_SET_WINDOW) },
        {
            type = "checkbox",
            name = GetString(SI_ACUR_SET_USE_JOURNAL),
            tooltip = GetString(SI_ACUR_SET_USE_JOURNAL_TT),
            getFunc = function() return db.useJournal end,
            setFunc = function(value) db.useJournal = value end,
            disabled = function() return not ACUR.Journal.IsAvailable() end,
            default = defaults.useJournal,
        },
        {
            type = "checkbox",
            name = GetString(SI_ACUR_SET_LOCK),
            getFunc = function() return db.lockWindow end,
            setFunc = function(value)
                db.lockWindow = value
                ACUR.UI.SetLocked(value)
            end,
            default = defaults.lockWindow,
        },
        {
            type = "button",
            name = GetString(SI_ACUR_SET_RESET_POS),
            func = function() ACUR.UI.ResetPosition() end,
        },
        {
            type = "button",
            name = GetString(SI_ACUR_SET_FORGET_LOG),
            tooltip = GetString(SI_ACUR_SET_FORGET_LOG_TT),
            isDangerous = true,
            func = function()
                ZO_ClearTable(db.leadLog)
                ACUR.UI.Refresh()
            end,
        },
    })
end

function Settings.Open()
    if LibAddonMenu2 and Settings.panel then
        LibAddonMenu2:OpenToPanel(Settings.panel)
    end
end

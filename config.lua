Config = {}

-----------------------------------------------------------------------------
-- General
-----------------------------------------------------------------------------

Config.Debug = false   -- print diagnostics to server & client (F8) consoles

-----------------------------------------------------------------------------
-- Default runtime settings
-- These are the values used on a fresh install. Admins can change them
-- in-game via /idcheckadmin; changes are persisted (server KVP) and
-- override these defaults across restarts.
-----------------------------------------------------------------------------

Config.Defaults = {
    enabled    = true,         -- master on/off switch for the ID check key
    visibility = 'presser',    -- 'presser'        = only the presser sees the tags
                               -- 'everyone'       = everyone nearby sees all tags
                               -- 'presser_tagged' = presser sees all, tagged players see their own
    nameSource = 'character',  -- 'character' = ESX character name
                               -- 'account'   = FiveM account/player name
                               -- 'both'      = "Character (Account)"
    duration   = 7,            -- seconds the tags stay on screen
    range      = 10.0,         -- metres around the presser
    cooldown   = 5,            -- seconds between checks per player (0 to disable)
    animation  = true,         -- play the checking animation on the presser
    hideAdmins = true,         -- hide admin IDs/names from non-admin pressers
}

-- Bounds enforced on admin input (server-side clamp)
Config.Limits = {
    duration = { min = 1,   max = 60    },
    range    = { min = 1.0, max = 100.0 },
    cooldown = { min = 0,   max = 300   },
}

-----------------------------------------------------------------------------
-- Admin access
-- ESX groups that may open the admin menu AND are hidden when the
-- "hide admins" setting is enabled.
-----------------------------------------------------------------------------

Config.AdminGroups  = { 'admin', 'superadmin' }
Config.AdminCommand = 'idcheckadmin'

-----------------------------------------------------------------------------
-- Keybind
-- Players can rebind it under Settings > Key Bindings > FiveM.
-----------------------------------------------------------------------------

Config.Command    = 'idcheck'
Config.DefaultKey = 'Z'

-----------------------------------------------------------------------------
-- Animation played by the presser (tablet "checking" gesture)
-- Set prop = nil to play the animation without the tablet object.
-----------------------------------------------------------------------------

Config.Animation = {
    dict = 'amb@world_human_seat_wall_tablet@female@base',
    anim = 'base',
    flag = 49,    -- upper body + loop + allow movement
    prop = {
        model    = 'prop_cs_tablet',
        bone     = 28422,
        offset   = vector3(-0.05, 0.0, 0.0),
        rotation = vector3(20.0, -90.0, 0.0),
    },
}

-----------------------------------------------------------------------------
-- World offset of the tag relative to the player's position
-----------------------------------------------------------------------------

Config.OffsetX = 0.0
Config.OffsetY = 0.0
Config.OffsetZ = 1.10   -- height above the ped's root

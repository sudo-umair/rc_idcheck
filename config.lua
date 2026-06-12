Config = {}

-----------------------------------------------------------------------------
-- General
-----------------------------------------------------------------------------

Config.Framework = 'auto'   -- 'auto' | 'esx' | 'qb' — which framework to bind to ('auto' detects whichever is running)
Config.Debug     = false    -- print diagnostics to server & client (F8) consoles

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
    nameSource = 'character',  -- 'character' = RP character name (ESX/QBCore)
                               -- 'account'   = FiveM account/player name
                               -- 'both'      = "Character (Account)"
    renderMode = 'nui',        -- 'nui'    = styled HTML bubbles
                               -- 'native' = lightweight GTA 3D text
    duration   = 7,            -- seconds the tags stay on screen
    range      = 10.0,         -- metres around the presser
    cooldown   = 5,            -- seconds between checks per player (0 to disable)
    animation  = true,         -- play the checking animation on the presser
    animationId = 'tablet',    -- which Config.Animations preset to play (admin-selectable)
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
-- Framework groups that may open the admin menu AND are hidden when the
-- "hide admins" setting is enabled. The ace permission `rcidcheck.admin`
-- also grants access on any framework.
-----------------------------------------------------------------------------

Config.AdminGroups = {
    esx = { 'admin', 'superadmin' },
    qb  = { 'admin', 'god' },
}
Config.AdminCommand = 'idcheckadmin'

-----------------------------------------------------------------------------
-- Keybind
-- Players can rebind it under Settings > Key Bindings > FiveM.
-----------------------------------------------------------------------------

Config.Command    = 'idcheck'
Config.DefaultKey = 'Z'

-----------------------------------------------------------------------------
-- Animation presets played by the presser
-- The active preset is chosen in the admin menu (Defaults.animationId).
-- id    : internal value stored in settings (must be unique)
-- label : shown in the admin menu dropdown
-- prop  : optional handheld object; set to nil for prop-less animations
-----------------------------------------------------------------------------

Config.Animations = {
    {
        id    = 'tablet',
        label = 'Tablet check',
        dict  = 'amb@world_human_seat_wall_tablet@female@base',
        anim  = 'base',
        flag  = 49,    -- upper body + loop + allow movement
        prop  = {
            model    = 'prop_cs_tablet',
            bone     = 28422,
            offset   = vector3(-0.05, 0.0, 0.0),
            rotation = vector3(20.0, -90.0, 0.0),
        },
    },
    {
        id    = 'clipboard',
        label = 'Clipboard',
        dict  = 'amb@world_human_clipboard@male@idle_a',
        anim  = 'idle_c',
        flag  = 49,
        prop  = {
            model    = 'p_amb_clipboard_01',
            bone     = 36029,
            offset   = vector3(0.16, 0.08, 0.1),
            rotation = vector3(-130.0, -50.0, 0.0),
        },
    },
    {
        id    = 'phone',
        label = 'Phone check',
        dict  = 'cellphone@',
        anim  = 'cellphone_text_read_base',
        flag  = 49,
        prop  = {
            model    = 'prop_npc_phone_02',
            bone     = 28422,
            offset   = vector3(0.0, 0.0, 0.0),
            rotation = vector3(0.0, 0.0, 0.0),
        },
    },
    {
        id    = 'binoculars',
        label = 'Binoculars',
        dict  = 'amb@world_human_binoculars@male@idle_a',
        anim  = 'idle_c',
        flag  = 49,
        prop  = {
            model    = 'prop_binoc_01',
            bone     = 28422,
            offset   = vector3(0.0, 0.0, 0.0),
            rotation = vector3(0.0, 0.0, 0.0),
        },
    },
    {
        id    = 'salute',
        label = 'Salute (no prop)',
        dict  = 'mp_player_int_uppersalute',
        anim  = 'mp_player_int_salute',
        flag  = 49,
        prop  = nil,
    },
}

-----------------------------------------------------------------------------
-- Native 3D text style (used when render style is set to 'native')
-- Colours mirror the NUI bubble palette.
-----------------------------------------------------------------------------

Config.NativeText = {
    font  = 4,
    scale = 0.35,
    colour        = { 242, 243, 245 },   -- everyone else (white)
    presserColour = { 245, 197, 24 },    -- the player who pressed the key (yellow)
}

-----------------------------------------------------------------------------
-- World offset of the tag relative to the player's position
-----------------------------------------------------------------------------

Config.OffsetX = 0.0
Config.OffsetY = 0.0
Config.OffsetZ = 1.10   -- height above the ped's root

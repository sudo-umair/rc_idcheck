local active = {}            -- [serverId] = { name, presser, expires }
local drawDistance = 15.0    -- updated from each show payload (range + buffer)
local renderMode = 'nui'     -- updated from each show payload ('nui' | 'native')
local threadRunning = false
local lastPayload = ''

local animPlaying = false
local tabletProp = nil

-----------------------------------------------------------------------------
-- Keybind
-----------------------------------------------------------------------------

RegisterCommand(Config.Command, function()
    TriggerServerEvent('rc_idcheck:request')
end, false)
RegisterKeyMapping(Config.Command, 'Check nearby player IDs', 'keyboard', Config.DefaultKey)

-----------------------------------------------------------------------------
-- Animation (presser only — ped tasks & networked props sync to other players)
-----------------------------------------------------------------------------

-- preset id -> definition lookup
local animPresets = {}
for _, preset in ipairs(Config.Animations) do
    animPresets[preset.id] = preset
end

local function stopAnimation()
    if tabletProp and DoesEntityExist(tabletProp) then
        DeleteEntity(tabletProp)
    end
    tabletProp = nil

    if animPlaying then
        ClearPedTasks(PlayerPedId())
        animPlaying = false
    end
end

local function playAnimation(durationMs, animId)
    local cfg = animPresets[animId] or Config.Animations[1]
    if not cfg or animPlaying then return end

    local ped = PlayerPedId()

    RequestAnimDict(cfg.dict)
    local timeout = GetGameTimer() + 5000
    while not HasAnimDictLoaded(cfg.dict) and GetGameTimer() < timeout do
        Wait(10)
    end
    if not HasAnimDictLoaded(cfg.dict) then return end

    -- optional handheld prop (tablet)
    if cfg.prop and cfg.prop.model then
        local model = joaat(cfg.prop.model)
        RequestModel(model)
        timeout = GetGameTimer() + 5000
        while not HasModelLoaded(model) and GetGameTimer() < timeout do
            Wait(10)
        end
        if HasModelLoaded(model) then
            local coords = GetEntityCoords(ped)
            tabletProp = CreateObject(model, coords.x, coords.y, coords.z + 0.2, true, true, false)
            AttachEntityToEntity(
                tabletProp, ped, GetPedBoneIndex(ped, cfg.prop.bone),
                cfg.prop.offset.x, cfg.prop.offset.y, cfg.prop.offset.z,
                cfg.prop.rotation.x, cfg.prop.rotation.y, cfg.prop.rotation.z,
                true, true, false, true, 1, true
            )
            SetModelAsNoLongerNeeded(model)
        end
    end

    TaskPlayAnim(ped, cfg.dict, cfg.anim, 3.0, 3.0, -1, cfg.flag, 0.0, false, false, false)
    animPlaying = true

    SetTimeout(durationMs, stopAnimation)
end

-----------------------------------------------------------------------------
-- Render
-----------------------------------------------------------------------------

-- Collect the tags visible this frame, with the world position to draw at.
local function gatherTags()
    local now = GetGameTimer()
    local myCoords = GetEntityCoords(PlayerPedId())
    local entries = {}

    for serverId, tag in pairs(active) do
        if now >= tag.expires then
            active[serverId] = nil
        else
            local plyIdx = GetPlayerFromServerId(serverId)   -- player index (can be 0!), or -1 if not present
            local pedPtr = plyIdx ~= -1 and GetPlayerPed(plyIdx) or 0
            if pedPtr ~= 0 then
                local coords = GetEntityCoords(pedPtr)
                if #(coords - myCoords) <= drawDistance then
                    entries[#entries + 1] = {
                        serverId = serverId,
                        name     = tag.name,
                        presser  = tag.presser,
                        coords   = vector3(
                            coords.x + Config.OffsetX,
                            coords.y + Config.OffsetY,
                            coords.z + Config.OffsetZ
                        ),
                    }
                end
            end
        end
    end

    return entries
end

-- NUI path: the NUI side keeps one DOM element per serverId and only updates
-- positions, so per-frame updates never destroy/recreate elements (which
-- would replay the pop-in animation).
local function clearNui()
    if lastPayload ~= '' then
        SendNUIMessage({ action = 'render', tags = {} })
        lastPayload = ''
    end
end

local function renderNui(entries)
    local tags = {}
    for _, e in ipairs(entries) do
        local onScreen, sx, sy = GetScreenCoordFromWorldCoord(e.coords.x, e.coords.y, e.coords.z)
        if onScreen then
            tags[#tags + 1] = {
                key     = e.serverId,
                id      = e.serverId,
                name    = e.name,
                presser = e.presser,
                x       = sx,
                y       = sy,
            }
        end
    end

    local payload = json.encode(tags)
    if payload ~= lastPayload then
        if Config.Debug then
            print(('[rc_idcheck] SendNUIMessage tags=%d'):format(#tags))
        end
        SendNUIMessage({ action = 'render', tags = tags })
        lastPayload = payload
    end
end

-- Native path: classic GTA 3D text, drawn every frame.
local function drawNativeTag(coords, text, isPresser)
    local style = Config.NativeText
    local col = isPresser and style.presserColour or style.colour

    SetDrawOrigin(coords.x, coords.y, coords.z, 0)
    SetTextFont(style.font)
    SetTextScale(style.scale, style.scale)
    SetTextProportional(1)
    SetTextColour(col[1], col[2], col[3], 255)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

local function renderNative(entries)
    clearNui()   -- in case the admin switched modes while tags were on screen
    for _, e in ipairs(entries) do
        -- strip GTA text format tokens (~r~ etc.) so names can't inject colours
        local name = e.name:gsub('~', '')
        drawNativeTag(e.coords, ('[%d] %s'):format(e.serverId, name), e.presser)
    end
end

local function startThread()
    if threadRunning then return end
    threadRunning = true

    CreateThread(function()
        while next(active) ~= nil do
            local entries = gatherTags()
            if renderMode == 'native' then
                renderNative(entries)
            else
                renderNui(entries)
            end
            Wait(0)
        end

        -- nothing left to show
        clearNui()
        threadRunning = false
    end)
end

-----------------------------------------------------------------------------
-- Network
-----------------------------------------------------------------------------

RegisterNetEvent('rc_idcheck:show', function(payload)
    if type(payload) ~= 'table' or type(payload.tags) ~= 'table' then return end

    local duration = (payload.duration or Config.Defaults.duration) * 1000
    local expires = GetGameTimer() + duration
    drawDistance = (payload.range or Config.Defaults.range) + 5.0
    renderMode = payload.render or Config.Defaults.renderMode

    -- keyed by serverId so overlapping checks update tags instead of stacking duplicates
    for _, tag in ipairs(payload.tags) do
        if type(tag) == 'table' and tag.id then
            active[tag.id] = {
                name    = tag.name or '?',
                presser = tag.presser == true,
                expires = expires,
            }
        end
    end

    if payload.anim then
        playAnimation(duration, payload.anim)
    end

    startThread()
end)

-----------------------------------------------------------------------------
-- Admin settings menu
-- Compact ox_lib context menu: one row per setting showing its current
-- value; each change saves immediately (the server accepts partial tables).
-----------------------------------------------------------------------------

local ENUM_LABELS = {
    visibility = {
        order  = { 'presser', 'everyone', 'presser_tagged' },
        labels = {
            presser        = 'Only the presser',
            everyone       = 'Everyone nearby',
            presser_tagged = 'Presser sees all, tagged see their own',
        },
    },
    nameSource = {
        order  = { 'character', 'account', 'both' },
        labels = {
            character = 'Character (RP) name',
            account   = 'Account (FiveM) name',
            both      = 'Character + account name',
        },
    },
    renderMode = {
        order  = { 'nui', 'native' },
        labels = {
            nui    = 'NUI bubbles (styled)',
            native = 'Native 3D text (lightweight)',
        },
    },
    animationId = { order = {}, labels = {} },   -- filled from Config.Animations below
}
for _, preset in ipairs(Config.Animations) do
    local enum = ENUM_LABELS.animationId
    enum.order[#enum.order + 1] = preset.id
    enum.labels[preset.id] = preset.label
end

local openAdminMenu   -- forward declaration

-- save one setting, update the local copy, and refresh the menu
local function saveSetting(settings, key, value)
    settings[key] = value
    TriggerServerEvent('rc_idcheck:saveSettings', { [key] = value })
    openAdminMenu(settings)
end

-- toggle row: flips the value on click
local function toggleOption(settings, key, title)
    return {
        title       = title,
        description = settings[key] and 'On' or 'Off',
        icon        = settings[key] and 'toggle-on' or 'toggle-off',
        iconColor   = settings[key] and '#f5c518' or '#9ca3af',
        onSelect    = function()
            saveSetting(settings, key, not settings[key])
        end,
    }
end

-- enum row: opens a sub-menu listing the choices, current one marked
local function enumOption(settings, key, title, icon)
    local enum = ENUM_LABELS[key]
    return {
        title       = title,
        description = enum.labels[settings[key]] or tostring(settings[key]),
        icon        = icon,
        arrow       = true,
        onSelect    = function()
            local options = {}
            for _, value in ipairs(enum.order) do
                options[#options + 1] = {
                    title    = enum.labels[value],
                    icon     = settings[key] == value and 'circle-check' or 'circle',
                    onSelect = function()
                        saveSetting(settings, key, value)
                    end,
                }
            end
            lib.registerContext({
                id      = 'rc_idcheck_admin_' .. key,
                title   = title,
                menu    = 'rc_idcheck_admin',
                options = options,
            })
            lib.showContext('rc_idcheck_admin_' .. key)
        end,
    }
end

-- number row: opens a single-field prompt
local function numberOption(settings, key, title, icon, unit)
    local lim = Config.Limits[key]
    return {
        title       = title,
        description = ('%s %s'):format(settings[key], unit),
        icon        = icon,
        arrow       = true,
        onSelect    = function()
            local input = lib.inputDialog(title, {
                {
                    type = 'number',
                    label = ('%s (%s - %s %s)'):format(title, lim.min, lim.max, unit),
                    default = settings[key], placeholder = tostring(settings[key]),
                    min = lim.min, max = lim.max,
                },
            })
            local value = input and tonumber(input[1])
            if value then
                saveSetting(settings, key, math.min(math.max(value, lim.min), lim.max))
            else
                openAdminMenu(settings)   -- cancelled / empty: keep current, go back
            end
        end,
    }
end

openAdminMenu = function(settings)
    lib.registerContext({
        id      = 'rc_idcheck_admin',
        title   = 'ID Check — Admin Settings',
        options = {
            toggleOption(settings, 'enabled', 'Script enabled'),
            enumOption(settings, 'visibility', 'Visibility mode', 'eye'),
            enumOption(settings, 'nameSource', 'Name source', 'id-card'),
            enumOption(settings, 'renderMode', 'Render style', 'paintbrush'),
            numberOption(settings, 'duration', 'Display duration', 'clock', 'seconds'),
            numberOption(settings, 'range', 'Check range', 'ruler-horizontal', 'metres'),
            numberOption(settings, 'cooldown', 'Cooldown', 'hourglass-half', 'seconds'),
            toggleOption(settings, 'animation', 'Play animation on the presser'),
            enumOption(settings, 'animationId', 'Animation style', 'person-walking'),
            toggleOption(settings, 'hideAdmins', 'Hide admins from non-admin ID checks'),
        },
    })

    lib.showContext('rc_idcheck_admin')
end

RegisterNetEvent('rc_idcheck:openAdmin', function(settings)
    openAdminMenu(settings)
end)

-----------------------------------------------------------------------------
-- Cleanup
-----------------------------------------------------------------------------

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    stopAnimation()
end)

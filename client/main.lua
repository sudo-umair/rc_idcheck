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
-----------------------------------------------------------------------------

RegisterNetEvent('rc_idcheck:openAdmin', function(settings)
    -- animation dropdown options from the config presets
    local animOptions = {}
    for _, preset in ipairs(Config.Animations) do
        animOptions[#animOptions + 1] = { value = preset.id, label = preset.label }
    end

    -- Number fields: `default` shows the current value on up-to-date ox_lib
    -- builds; `placeholder` shows it on older builds that ignore number
    -- defaults. Left empty, the current value is kept (handled server-side).
    local input = lib.inputDialog('ID Check — Admin Settings', {
        {
            type = 'checkbox', label = 'Script enabled',
            checked = settings.enabled,
        },
        {
            type = 'select', label = 'Visibility mode',
            description = 'Who sees the ID tags when a player presses the key',
            default = settings.visibility, required = true,
            options = {
                { value = 'presser',        label = 'Only the presser' },
                { value = 'everyone',       label = 'Everyone nearby' },
                { value = 'presser_tagged', label = 'Presser sees all, tagged see their own' },
            },
        },
        {
            type = 'select', label = 'Name source',
            description = 'Which name is shown next to the server ID',
            default = settings.nameSource, required = true,
            options = {
                { value = 'character', label = 'Character (RP) name' },
                { value = 'account',   label = 'Account (FiveM) name' },
                { value = 'both',      label = 'Character + account name' },
            },
        },
        {
            type = 'select', label = 'Render style',
            description = 'How the ID tags are drawn above heads',
            default = settings.renderMode, required = true,
            options = {
                { value = 'nui',    label = 'NUI bubbles (styled)' },
                { value = 'native', label = 'Native 3D text (lightweight)' },
            },
        },
        {
            type = 'number', label = 'Display duration (seconds)',
            description = 'Leave empty to keep the current value',
            default = settings.duration, placeholder = tostring(settings.duration),
            min = Config.Limits.duration.min, max = Config.Limits.duration.max,
        },
        {
            type = 'number', label = 'Check range (metres)',
            description = 'Leave empty to keep the current value',
            default = settings.range, placeholder = tostring(settings.range),
            min = Config.Limits.range.min, max = Config.Limits.range.max,
        },
        {
            type = 'number', label = 'Cooldown (seconds)',
            description = 'Leave empty to keep the current value',
            default = settings.cooldown, placeholder = tostring(settings.cooldown),
            min = Config.Limits.cooldown.min, max = Config.Limits.cooldown.max,
        },
        {
            type = 'checkbox', label = 'Play animation on the presser',
            checked = settings.animation,
        },
        {
            type = 'select', label = 'Animation style',
            description = 'Animation played by the player checking IDs',
            default = settings.animationId, required = true,
            options = animOptions,
        },
        {
            type = 'checkbox', label = 'Hide admins from non-admin ID checks',
            checked = settings.hideAdmins,
        },
    })

    if not input then return end   -- dialog cancelled

    TriggerServerEvent('rc_idcheck:saveSettings', {
        enabled     = input[1],
        visibility  = input[2],
        nameSource  = input[3],
        renderMode  = input[4],
        duration    = input[5],   -- nil = keep current
        range       = input[6],   -- nil = keep current
        cooldown    = input[7],   -- nil = keep current
        animation   = input[8],
        animationId = input[9],
        hideAdmins  = input[10],
    })
end)

-----------------------------------------------------------------------------
-- Cleanup
-----------------------------------------------------------------------------

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    stopAnimation()
end)

local ESX = exports['es_extended']:getSharedObject()

local KVP_KEY = 'rc_idcheck:settings'

local settings = {}
local lastUsed = {}   -- [src] = game timer of last check

-----------------------------------------------------------------------------
-- Settings — defaults from config, admin overrides persisted via KVP
-----------------------------------------------------------------------------

local function loadSettings()
    -- start from defaults so keys added in future updates pick up their default
    for k, v in pairs(Config.Defaults) do
        settings[k] = v
    end

    local raw = GetResourceKvpString(KVP_KEY)
    if raw then
        local ok, saved = pcall(json.decode, raw)
        if ok and type(saved) == 'table' then
            for k, v in pairs(saved) do
                if Config.Defaults[k] ~= nil then
                    settings[k] = v
                end
            end
        end
    end

    if Config.Debug then
        print(('[rc_idcheck] settings loaded: %s'):format(json.encode(settings)))
    end
end

local function persistSettings()
    SetResourceKvp(KVP_KEY, json.encode(settings))
end

loadSettings()

-----------------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------------

local function notify(src, msg, ntype)
    TriggerClientEvent('ox_lib:notify', src, {
        title       = 'ID Check',
        description = msg,
        type        = ntype or 'error',
        position    = 'top',
    })
end

local function isAdminGroup(group)
    for _, g in ipairs(Config.AdminGroups) do
        if group == g then return true end
    end
    return false
end

local function isAdmin(xPlayer)
    return xPlayer ~= nil and isAdminGroup(xPlayer.getGroup())
end

-- Resolve the display name for a player according to the current name source.
local function resolveName(xPlayer)
    if settings.nameSource == 'account' then
        return GetPlayerName(xPlayer.source)
    elseif settings.nameSource == 'both' then
        return ('%s (%s)'):format(xPlayer.getName(), GetPlayerName(xPlayer.source))
    end
    return xPlayer.getName()   -- 'character'
end

-----------------------------------------------------------------------------
-- ID check
-----------------------------------------------------------------------------

-- Build the list of tags a given recipient is allowed to see.
-- Admin tags are stripped for non-admin recipients when hideAdmins is on.
-- The internal isAdmin flag is never sent to clients.
local function visibleTags(tags, recipientIsAdmin)
    local out = {}
    for _, t in ipairs(tags) do
        if not (settings.hideAdmins and t.isAdmin and not recipientIsAdmin) then
            out[#out + 1] = { id = t.id, name = t.name, presser = t.presser }
        end
    end
    return out
end

RegisterNetEvent('rc_idcheck:request', function()
    local src = source

    if not settings.enabled then return end

    -- cooldown (server-authoritative)
    if settings.cooldown > 0 then
        local now = GetGameTimer()
        if lastUsed[src] and (now - lastUsed[src]) < settings.cooldown * 1000 then
            return
        end
        lastUsed[src] = now
    end

    local xPresser = ESX.GetPlayerFromId(src)
    if not xPresser then return end

    local presserPed = GetPlayerPed(src)
    if presserPed == 0 then return end

    local presserCoords = GetEntityCoords(presserPed)
    local presserIsAdmin = isAdmin(xPresser)

    -- gather everyone in range — the presser included, so their own yellow tag shows
    local tags = {}      -- full unfiltered list (server only, holds isAdmin)
    local nearby = {}    -- [src] = isAdmin, used for routing in 'everyone' mode

    for _, xTarget in pairs(ESX.GetExtendedPlayers()) do
        local targetSrc = xTarget.source
        local targetPed = GetPlayerPed(targetSrc)
        if targetPed ~= 0 then
            local dist = #(GetEntityCoords(targetPed) - presserCoords)
            if dist <= settings.range then
                local targetIsAdmin = isAdmin(xTarget)
                tags[#tags + 1] = {
                    id      = targetSrc,
                    name    = resolveName(xTarget),
                    presser = targetSrc == src,
                    isAdmin = targetIsAdmin,
                }
                nearby[targetSrc] = targetIsAdmin
            end
        end
    end

    if Config.Debug then
        print(('[rc_idcheck] %s checked IDs: %d player(s) in range (mode=%s)')
            :format(src, #tags, settings.visibility))
    end

    -- the presser always receives their (filtered) view + the animation preset to play
    TriggerClientEvent('rc_idcheck:show', src, {
        tags     = visibleTags(tags, presserIsAdmin),
        duration = settings.duration,
        range    = settings.range,
        render   = settings.renderMode,
        anim     = settings.animation and settings.animationId or nil,
    })

    if settings.visibility == 'everyone' then
        -- every nearby player sees all tags (filtered for their own admin status)
        for targetSrc, targetIsAdmin in pairs(nearby) do
            if targetSrc ~= src then
                TriggerClientEvent('rc_idcheck:show', targetSrc, {
                    tags     = visibleTags(tags, targetIsAdmin),
                    duration = settings.duration,
                    range    = settings.range,
                    render   = settings.renderMode,
                })
            end
        end
    elseif settings.visibility == 'presser_tagged' then
        -- each tagged player sees only their own tag, so they know they were checked
        for _, t in ipairs(tags) do
            if t.id ~= src then
                -- if the presser couldn't see this player (hidden admin), don't notify them either
                local presserCanSee = not (settings.hideAdmins and t.isAdmin and not presserIsAdmin)
                if presserCanSee then
                    TriggerClientEvent('rc_idcheck:show', t.id, {
                        tags     = { { id = t.id, name = t.name, presser = false } },
                        duration = settings.duration,
                        range    = settings.range,
                        render   = settings.renderMode,
                    })
                end
            end
        end
    end
end)

-----------------------------------------------------------------------------
-- Admin settings menu
-----------------------------------------------------------------------------

RegisterCommand(Config.AdminCommand, function(source)
    if source == 0 then return end   -- the menu is a client UI; console can't use it
    local xPlayer = ESX.GetPlayerFromId(source)
    if not isAdmin(xPlayer) then
        notify(source, 'You are not authorized to use /' .. Config.AdminCommand)
        return
    end
    TriggerClientEvent('rc_idcheck:openAdmin', source, settings)
end, false)

-- whitelisted values for enum settings
local validEnums = {
    visibility  = { presser = true, everyone = true, presser_tagged = true },
    nameSource  = { character = true, account = true, both = true },
    renderMode  = { nui = true, native = true },
    animationId = {},   -- filled from Config.Animations below
}
for _, preset in ipairs(Config.Animations) do
    validEnums.animationId[preset.id] = true
end

RegisterNetEvent('rc_idcheck:saveSettings', function(new)
    local src = source
    local xPlayer = ESX.GetPlayerFromId(src)
    if not isAdmin(xPlayer) then return end   -- never trust the client
    if type(new) ~= 'table' then return end

    local clean = {}

    -- booleans
    for _, key in ipairs({ 'enabled', 'animation', 'hideAdmins' }) do
        if type(new[key]) == 'boolean' then clean[key] = new[key] end
    end

    -- enums
    for key, allowed in pairs(validEnums) do
        if type(new[key]) == 'string' and allowed[new[key]] then clean[key] = new[key] end
    end

    -- numbers, clamped to config limits
    for key, lim in pairs(Config.Limits) do
        local v = tonumber(new[key])
        if v then
            clean[key] = math.min(math.max(v, lim.min), lim.max)
        end
    end

    for k, v in pairs(clean) do
        settings[k] = v
    end
    persistSettings()

    if Config.Debug then
        print(('[rc_idcheck] settings updated by %s: %s'):format(src, json.encode(settings)))
    end
    notify(src, 'ID check settings saved', 'success')
end)

-----------------------------------------------------------------------------
-- Cleanup
-----------------------------------------------------------------------------

AddEventHandler('playerDropped', function()
    lastUsed[source] = nil
end)

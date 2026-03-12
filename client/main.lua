local RSGCore = exports['rsg-core']:GetCoreObject()

local Robberies = {}
local SpawnedPeds = {}
local SpawnedBlips = {}
local Robbing = false
local CurrentRobbery = nil
local RobberyZones = {}
local CreatorOpen = false

local function notify(msg, ntype, opts)
    lib.notify({
        title = (opts and opts.title) or (Config.UI and Config.UI.title) or 'Robbery Creator',
        description = msg,
        type = ntype or 'inform',
        position = (Config.UI and Config.UI.notifyPosition) or 'top-left',
        duration = (Config.UI and Config.UI.notifyDuration) or 4500,
        style = (Config.UI and Config.UI.notifyStyle) or nil,
        icon = opts and opts.icon or nil,
        iconColor = opts and opts.iconColor or nil
    })
end

local function setCreatorUi(open, payload)
    CreatorOpen = open
    SetNuiFocus(open, open)
    SetNuiFocusKeepInput(false)

    if open then
        SendNUIMessage({
            action = 'open',
            data = payload or {}
        })
    else
        SendNUIMessage({
            action = 'close'
        })
    end
end

local function fmtSeconds(totalSeconds)
    totalSeconds = tonumber(totalSeconds or 0) or 0
    if totalSeconds <= 0 then return '0s' end
    local m = math.floor(totalSeconds / 60)
    local s = math.floor(totalSeconds % 60)
    if m <= 0 then return ('%ss'):format(s) end
    return ('%sm %ss'):format(m, s)
end

local function getTypeData(robberyType)
    return Config.RobberyTypes and Config.RobberyTypes[robberyType] or nil
end

local function buildRobberyMetadata(robbery)
    local td = getTypeData(robbery.robberyType) or {}
    local rewardMin = tonumber(robbery.rewardData and robbery.rewardData.minReward or td.minReward or 0) or 0
    local rewardMax = tonumber(robbery.rewardData and robbery.rewardData.maxReward or td.maxReward or 0) or 0
    local duration = tonumber(robbery.settings and robbery.settings.duration or td.duration or 0) or 0
    local cooldown = tonumber(robbery.settings and robbery.settings.cooldown or td.cooldown or 0) or 0
    local law = tonumber(robbery.settings and robbery.settings.requiredLaw or td.requiredLaw or 0) or 0
    local item = robbery.settings and robbery.settings.requiredItem or td.requiredItem or nil

    local meta = {
        { label = 'Type', value = td.label or robbery.robberyType or 'Unknown' },
        { label = 'Reward', value = ('$%s - $%s'):format(rewardMin, rewardMax) },
        { label = 'Duration', value = fmtSeconds(duration) },
        { label = 'Cooldown', value = fmtSeconds(cooldown) },
        { label = 'Law required', value = tostring(law) }
    }

    if item and item ~= '' then
        meta[#meta + 1] = { label = 'Required item', value = tostring(item) }
    end

    if robbery.blipData then
        meta[#meta + 1] = { label = 'Blip', value = 'Yes' }
    else
        meta[#meta + 1] = { label = 'Blip', value = 'No' }
    end

    if robbery.pedData then
        meta[#meta + 1] = { label = 'NPC', value = 'Yes' }
    else
        meta[#meta + 1] = { label = 'NPC', value = 'No' }
    end

    return meta
end

local function cleanupOne(id)
    if SpawnedPeds[id] and DoesEntityExist(SpawnedPeds[id]) then
        DeletePed(SpawnedPeds[id])
    end

    if SpawnedBlips[id] then
        RemoveBlip(SpawnedBlips[id])
    end

    pcall(function()
        exports['rsg-target']:RemoveZone('robberycreator_' .. id)
    end)

    SpawnedPeds[id] = nil
    SpawnedBlips[id] = nil
    RobberyZones[id] = nil
end

local function cleanupAll()
    for id, _ in pairs(SpawnedPeds) do
        cleanupOne(id)
    end

    for id, _ in pairs(SpawnedBlips) do
        cleanupOne(id)
    end

    for id, _ in pairs(RobberyZones) do
        cleanupOne(id)
    end
end

local function createPed(id, pedData)
    if not pedData or not pedData.model or not pedData.coords then return end

    local model = joaat(pedData.model)
    RequestModel(model)

    while not HasModelLoaded(model) do
        Wait(50)
    end

    local c = pedData.coords
    local ped = CreatePed(model, c.x, c.y, c.z, c.w or 0.0, false, true, true, true)
    Citizen.InvokeNative(0x283978A15512B2FE, ped, true)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)

    SpawnedPeds[id] = ped
end

local function createBlip(id, blipData)
    if not blipData or not blipData.coords then return end

    local c = blipData.coords
    local blip = BlipAddForCoord(1664425300, c.x, c.y, c.z)
    SetBlipSprite(blip, blipData.sprite or Config.DefaultBlipSprite, true)
    Citizen.InvokeNative(0x9CB1A1623062F402, blip, blipData.label or Config.DefaultBlipName)

    SpawnedBlips[id] = blip
end

local function registerTarget(robbery)
    local robberyTypeData = Config.RobberyTypes[robbery.robberyType] or {}

    exports['rsg-target']:AddCircleZone(
        'robberycreator_' .. robbery.id,
        vector3(robbery.coords.x, robbery.coords.y, robbery.coords.z),
        1.2,
        {
            name = 'robberycreator_' .. robbery.id,
            debugPoly = Config.Debug,
            useZ = true
        },
        {
            options = {
                {
                    icon = robberyTypeData.icon or 'fas fa-mask',
                    label = ('Hit %s'):format(robbery.label),
                    type = 'client',
                    event = 'robberycreator:client:attemptRobbery',
                    robberyId = robbery.id
                }
            },
            distance = Config.InteractDistance
        }
    )

    RobberyZones[robbery.id] = true
end

local function rebuildAll(newRobberies)
    cleanupAll()

    Robberies = newRobberies or {}

    for id, robbery in pairs(Robberies) do
        if robbery.pedData then
            createPed(id, robbery.pedData)
        end

        if robbery.blipData then
            createBlip(id, robbery.blipData)
        end

        registerTarget(robbery)
    end
end

local function rotationToDirection(rot)
    local rotZ = math.rad(rot.z)
    local rotX = math.rad(rot.x)
    local num = math.abs(math.cos(rotX))
    return vector3(-math.sin(rotZ) * num, math.cos(rotZ) * num, math.sin(rotX))
end

local function raycastFromCamera(maxDist)
    maxDist = maxDist or 25.0
    local camCoord = GetGameplayCamCoord()
    local rot = GetGameplayCamRot(2)
    local dir = rotationToDirection(rot)
    local dest = camCoord + (dir * maxDist)

    local ray = StartShapeTestRay(camCoord.x, camCoord.y, camCoord.z, dest.x, dest.y, dest.z, -1, PlayerPedId(), 0)
    local _, hit, endCoords = GetShapeTestResult(ray)
    return hit == 1, endCoords
end

local function drawPlacementMarker(coords)
    -- Simple gold-ish marker + guide line from camera.
    local camCoord = GetGameplayCamCoord()

    DrawMarker(
        28,
        coords.x, coords.y, coords.z + 0.15,
        0.0, 0.0, 0.0,
        0.0, 0.0, 0.0,
        0.35, 0.35, 0.35,
        255, 213, 128, 180,
        false, false, 2, false, nil, nil, false
    )

    DrawLine(
        camCoord.x, camCoord.y, camCoord.z,
        coords.x, coords.y, coords.z + 0.15,
        255, 213, 128, 180
    )
end

local function pickWorldLocation(target)
    -- Hide UI / release focus while placing.
    setCreatorUi(false)

    notify('Placement mode: aim at the spot, press [E] to set. [Backspace] to cancel.', 'inform', { icon = 'crosshairs', iconColor = '#ffd580' })

    local picked = nil
    local start = GetGameTimer()

    while true do
        Wait(0)

        -- Cancel (Backspace).
        if IsControlJustPressed(0, 0x156F7119) then -- INPUT_FRONTEND_CANCEL
            notify('Placement cancelled.', 'error', { icon = 'ban', iconColor = '#ff6b6b' })
            break
        end

        local hit, coords = raycastFromCamera(35.0)
        if hit and coords then
            drawPlacementMarker(coords)

            -- Confirm (E).
            if IsControlJustPressed(0, 0xCEFD9220) then -- INPUT_CONTEXT (E)
                picked = { x = coords.x + 0.0, y = coords.y + 0.0, z = coords.z + 0.0 }
                notify('Location set.', 'success', { icon = 'check', iconColor = '#46E6A7' })
                break
            end
        end

        -- Safety timeout (2 minutes)
        if GetGameTimer() - start > 120000 then
            notify('Placement timed out.', 'error', { icon = 'clock', iconColor = '#ff6b6b' })
            break
        end
    end

    -- Re-open UI (keep it simple: request fresh data and open again).
    TriggerServerEvent('robberycreator:server:requestCreatorData')

    if picked then
        SendNUIMessage({
            action = 'pickedLocation',
            data = {
                target = target,
                coords = picked
            }
        })
    end
end

RegisterNetEvent('robberycreator:client:syncRobberies', function(serverRobberies)
    rebuildAll(serverRobberies)
end)

local function getPlayerCoordsAndHeading()
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    return coords, heading
end

local function openEditMenu(robbery)
    local input = lib.inputDialog(('Edit Robbery #%s'):format(robbery.id), {
        {
            type = 'input',
            label = 'Label',
            required = true,
            default = robbery.label or ''
        },
        {
            type = 'select',
            label = 'Robbery Type',
            required = true,
            options = {
                { value = 'register', label = 'Cash Register' },
                { value = 'safe', label = 'Store Safe' },
                { value = 'crate', label = 'Supply Crate' }
            },
            default = robbery.robberyType
        },
        {
            type = 'number',
            label = 'Min Reward',
            required = true,
            default = tonumber(robbery.rewardData and robbery.rewardData.minReward or 25)
        },
        {
            type = 'number',
            label = 'Max Reward',
            required = true,
            default = tonumber(robbery.rewardData and robbery.rewardData.maxReward or 75)
        },
        {
            type = 'number',
            label = 'Duration (seconds)',
            required = true,
            default = tonumber(robbery.settings and robbery.settings.duration or 30)
        },
        {
            type = 'number',
            label = 'Cooldown (seconds)',
            required = true,
            default = tonumber(robbery.settings and robbery.settings.cooldown or 900)
        },
        {
            type = 'number',
            label = 'Required Law',
            required = true,
            default = tonumber(robbery.settings and robbery.settings.requiredLaw or 1)
        },
        {
            type = 'input',
            label = 'Required Item (optional)',
            required = false,
            default = robbery.settings and robbery.settings.requiredItem or ''
        },
        {
            type = 'checkbox',
            label = 'Spawn NPC',
            checked = robbery.pedData ~= nil
        },
        {
            type = 'checkbox',
            label = 'Create Blip',
            checked = robbery.blipData ~= nil
        },
        {
            type = 'checkbox',
            label = 'Move To My Current Position',
            checked = false
        }
    })

    if not input then return end

    local coords = Robberies[robbery.id] and Robberies[robbery.id].coords or nil
    local heading = 0.0

    if input[11] then
        local ped = PlayerPedId()
        local currentCoords = GetEntityCoords(ped)
        coords = {
            x = currentCoords.x,
            y = currentCoords.y,
            z = currentCoords.z
        }
        heading = GetEntityHeading(ped)
    else
        heading = robbery.pedData and robbery.pedData.coords and robbery.pedData.coords.w or 0.0
    end

    if not coords then
        notify('Could not find robbery coords to update.', 'error')
        return
    end

    local pedData = nil
    if input[9] then
        pedData = {
            model = Config.DefaultPedModel,
            coords = {
                x = coords.x,
                y = coords.y,
                z = coords.z,
                w = heading
            }
        }
    end

    local blipData = nil
    if input[10] then
        blipData = {
            label = input[1],
            sprite = Config.DefaultBlipSprite,
            coords = {
                x = coords.x,
                y = coords.y,
                z = coords.z
            }
        }
    end

    TriggerServerEvent('robberycreator:server:updateRobbery', robbery.id, {
        label = input[1],
        robberyType = input[2],
        coords = coords,
        pedData = pedData,
        blipData = blipData,
        rewardData = {
            minReward = tonumber(input[3]) or 1,
            maxReward = tonumber(input[4]) or 1
        },
        settings = {
            duration = tonumber(input[5]) or 30,
            cooldown = tonumber(input[6]) or 900,
            requiredLaw = tonumber(input[7]) or 0,
            requiredItem = input[8] ~= '' and tostring(input[8]) or nil
        }
    })
end

local function openCreateMenu()
    local typeOptions = {}

    for key, data in pairs(Config.RobberyTypes) do
        typeOptions[#typeOptions + 1] = {
            value = key,
            label = data.label
        }
    end

    local input = lib.inputDialog('Create Robbery Spot', {
        {
            type = 'input',
            label = 'Label',
            required = true,
            placeholder = 'Valentine General Store Register'
        },
        {
            type = 'select',
            label = 'Robbery Type',
            required = true,
            options = typeOptions
        },
        {
            type = 'number',
            label = 'Min Reward',
            required = true,
            default = 25
        },
        {
            type = 'number',
            label = 'Max Reward',
            required = true,
            default = 75
        },
        {
            type = 'number',
            label = 'Duration (seconds)',
            required = true,
            default = 30
        },
        {
            type = 'number',
            label = 'Cooldown (seconds)',
            required = true,
            default = 900
        },
        {
            type = 'number',
            label = 'Required Law',
            required = true,
            default = 1
        },
        {
            type = 'input',
            label = 'Required Item (optional)',
            required = false,
            placeholder = 'lockpick'
        },
        {
            type = 'checkbox',
            label = 'Spawn NPC',
            checked = false
        },
        {
            type = 'checkbox',
            label = 'Create Blip',
            checked = true
        }
    })

    if not input then return end

    local coords, heading = getPlayerCoordsAndHeading()

    local pedData = nil
    if input[9] then
        pedData = {
            model = Config.DefaultPedModel,
            coords = {
                x = coords.x,
                y = coords.y,
                z = coords.z,
                w = heading
            }
        }
    end

    local blipData = nil
    if input[10] then
        blipData = {
            label = input[1],
            sprite = Config.DefaultBlipSprite,
            coords = {
                x = coords.x,
                y = coords.y,
                z = coords.z
            }
        }
    end

    TriggerServerEvent('robberycreator:server:createRobbery', {
        label = input[1],
        robberyType = input[2],
        coords = {
            x = coords.x,
            y = coords.y,
            z = coords.z
        },
        pedData = pedData,
        blipData = blipData,
        rewardData = {
            minReward = tonumber(input[3]) or 1,
            maxReward = tonumber(input[4]) or 1
        },
        settings = {
            duration = tonumber(input[5]) or 30,
            cooldown = tonumber(input[6]) or 900,
            requiredLaw = tonumber(input[7]) or 0,
            requiredItem = input[8] and tostring(input[8]) or nil
        }
    })
end

RegisterNetEvent('robberycreator:client:openDeleteMenu', function(robberyList)
    local options = {}

    for _, robbery in pairs(robberyList or {}) do
        local td = getTypeData(robbery.robberyType) or {}
        options[#options + 1] = {
            title = ('#%s - %s'):format(robbery.id, robbery.label),
            description = ('%s'):format(td.label or robbery.robberyType or 'Unknown'),
            icon = td.icon or 'fas fa-trash',
            onSelect = function()
                TriggerServerEvent('robberycreator:server:deleteRobbery', robbery.id)
            end
        }
    end

    if #options == 0 then
        notify('No robberies found to delete.', 'error', { icon = 'ban', iconColor = '#ff6b6b' })
        return
    end

    lib.registerContext({
        id = 'robberycreator_delete_menu',
        title = 'Delete Robbery',
        options = options
    })

    lib.showContext('robberycreator_delete_menu')
end)

RegisterNetEvent('robberycreator:client:openEditList', function(robberyList)
    local options = {}

    for _, robbery in pairs(robberyList or {}) do
        local td = getTypeData(robbery.robberyType) or {}
        options[#options + 1] = {
            title = ('#%s - %s'):format(robbery.id, robbery.label),
            description = ('%s'):format(td.label or robbery.robberyType or 'Unknown'),
            icon = td.icon or 'fas fa-pen-to-square',
            metadata = buildRobberyMetadata(robbery),
            onSelect = function()
                openEditMenu(robbery)
            end
        }
    end

    if #options == 0 then
        notify('No robberies found to edit.', 'error', { icon = 'ban', iconColor = '#ff6b6b' })
        return
    end

    lib.registerContext({
        id = 'robberycreator_edit_menu',
        title = 'Edit Robbery',
        options = options
    })

    lib.showContext('robberycreator_edit_menu')
end)

RegisterNetEvent('robberycreator:client:openCreatorMenu', function()
    notify('Opening creator console...', 'inform', { icon = 'scroll', iconColor = '#ffd580' })
    TriggerServerEvent('robberycreator:server:requestCreatorData')
end)

RegisterNetEvent('robberycreator:client:openCreatorNui', function(payload)
    payload = payload or {}
    payload.resourceName = GetCurrentResourceName()
    setCreatorUi(true, payload)
end)

RegisterNetEvent('robberycreator:client:setCreatorData', function(payload)
    SendNUIMessage({
        action = 'setData',
        data = payload or {}
    })
end)

RegisterNUICallback('close', function(_, cb)
    setCreatorUi(false)
    cb({ ok = true })
end)

RegisterNUICallback('pickLocation', function(data, cb)
    local target = (data and data.target) or 'create'
    CreateThread(function()
        pickWorldLocation(target)
    end)
    cb({ ok = true })
end)

RegisterNUICallback('refresh', function(_, cb)
    TriggerServerEvent('robberycreator:server:refreshCreatorData')
    cb({ ok = true })
end)

RegisterNUICallback('create', function(data, cb)
    if not data or not data.label or not data.robberyType then
        cb({ ok = false, error = 'Missing label or type.' })
        return
    end

    local coords, heading = getPlayerCoordsAndHeading()
    if data.coords and type(data.coords) == 'table' and data.coords.x and data.coords.y and data.coords.z then
        coords = vector3(tonumber(data.coords.x), tonumber(data.coords.y), tonumber(data.coords.z))
    end

    local pedData = nil
    local blipData = nil

    TriggerServerEvent('robberycreator:server:createRobbery', {
        label = tostring(data.label),
        robberyType = tostring(data.robberyType),
        coords = { x = coords.x, y = coords.y, z = coords.z },
        pedData = pedData,
        blipData = blipData,
        rewardData = {
            minReward = tonumber(data.rewardData and data.rewardData.minReward) or 1,
            maxReward = tonumber(data.rewardData and data.rewardData.maxReward) or 1
        },
        settings = {
            duration = tonumber(data.settings and data.settings.duration) or 30,
            cooldown = tonumber(data.settings and data.settings.cooldown) or 900,
            requiredLaw = tonumber(data.settings and data.settings.requiredLaw) or 0,
            requiredItem = (data.settings and data.settings.requiredItem and tostring(data.settings.requiredItem) ~= '') and tostring(data.settings.requiredItem) or nil
        }
    })

    cb({ ok = true })
end)

RegisterNUICallback('update', function(data, cb)
    local id = tonumber(data and data.id)
    if not id then
        cb({ ok = false, error = 'Missing robbery id.' })
        return
    end
    if not data or not data.label or not data.robberyType then
        cb({ ok = false, error = 'Missing label or type.' })
        return
    end

    local robbery = Robberies[id]
    if not robbery or not robbery.coords then
        cb({ ok = false, error = 'Robbery not found on client yet. Refresh.' })
        return
    end

    local coords = robbery.coords
    local heading = (robbery.pedData and robbery.pedData.coords and robbery.pedData.coords.w) or 0.0

    if data.moveToMe then
        local myCoords, myHeading = getPlayerCoordsAndHeading()
        coords = { x = myCoords.x, y = myCoords.y, z = myCoords.z }
        heading = myHeading
    end

    if data.coords and type(data.coords) == 'table' and data.coords.x and data.coords.y and data.coords.z then
        coords = { x = tonumber(data.coords.x), y = tonumber(data.coords.y), z = tonumber(data.coords.z) }
    end

    local pedData = nil
    local blipData = nil

    TriggerServerEvent('robberycreator:server:updateRobbery', id, {
        label = tostring(data.label),
        robberyType = tostring(data.robberyType),
        coords = coords,
        pedData = pedData,
        blipData = blipData,
        rewardData = {
            minReward = tonumber(data.rewardData and data.rewardData.minReward) or 1,
            maxReward = tonumber(data.rewardData and data.rewardData.maxReward) or 1
        },
        settings = {
            duration = tonumber(data.settings and data.settings.duration) or 30,
            cooldown = tonumber(data.settings and data.settings.cooldown) or 900,
            requiredLaw = tonumber(data.settings and data.settings.requiredLaw) or 0,
            requiredItem = (data.settings and data.settings.requiredItem and tostring(data.settings.requiredItem) ~= '') and tostring(data.settings.requiredItem) or nil
        }
    })

    cb({ ok = true })
end)

RegisterNUICallback('delete', function(data, cb)
    local id = tonumber(data and data.id)
    if not id then
        cb({ ok = false, error = 'Missing robbery id.' })
        return
    end
    TriggerServerEvent('robberycreator:server:deleteRobbery', id)
    cb({ ok = true })
end)

RegisterNetEvent('robberycreator:client:attemptRobbery', function(data)
    if Robbing then
        notify('You are already doing a robbery.', 'error', { icon = 'circle-exclamation', iconColor = '#ff6b6b' })
        return
    end

    local robberyId = data.robberyId
    CurrentRobbery = robberyId
    TriggerServerEvent('robberycreator:server:startRobbery', robberyId)
end)

RegisterNetEvent('robberycreator:client:robberyStarted', function(robberyId, duration, label)
    local ped = PlayerPedId()
    local startCoords = GetEntityCoords(ped)

    Robbing = true
    CurrentRobbery = robberyId

    FreezeEntityPosition(ped, true)

    local success = lib.progressBar({
        duration = duration * 1000,
        label = ('Cracking %s'):format(label),
        useWhileDead = false,
        canCancel = true,
        disable = {
            move = true,
            car = true,
            combat = true,
            mouse = false
        }
    })

    FreezeEntityPosition(ped, false)

    if not success then
        notify('You backed out. Score aborted.', 'error', { icon = 'hand', iconColor = '#ff6b6b' })
        TriggerServerEvent('robberycreator:server:cancelRobbery', robberyId)
        Robbing = false
        CurrentRobbery = nil
        return
    end

    local currentCoords = GetEntityCoords(PlayerPedId())
    if #(currentCoords - startCoords) > Config.CancelDistance then
        notify('You drifted too far. The job is blown.', 'error', { icon = 'person-running', iconColor = '#ff6b6b' })
        TriggerServerEvent('robberycreator:server:cancelRobbery', robberyId)
        Robbing = false
        CurrentRobbery = nil
        return
    end

    TriggerServerEvent('robberycreator:server:finishRobbery', robberyId)
    Robbing = false
    CurrentRobbery = nil
end)

RegisterNetEvent('robberycreator:client:dispatchRobbery', function(robberyId, label, coords)
    local msg = ('%s\n\nLast seen: (%.2f, %.2f, %.2f)'):format(label, coords.x or 0.0, coords.y or 0.0, coords.z or 0.0)
    notify(msg, 'warning', { title = label, icon = 'bullhorn', iconColor = '#ffd580' })
end)

CreateThread(function()
    Wait(2000)

    RSGCore.Functions.TriggerCallback('robberycreator:server:getRobberies', function(data)
        rebuildAll(data or {})
    end)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    cleanupAll()
    if CreatorOpen then
        setCreatorUi(false)
    end
end)
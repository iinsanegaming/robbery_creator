local RSGCore = exports['rsg-core']:GetCoreObject()

local Robberies = {}
local ActiveRobberies = {}
local RobberyHeat = {}

local function notify(src, msg, ntype, opts)
    TriggerClientEvent('ox_lib:notify', src, {
        title = (opts and opts.title) or (Config.UI and Config.UI.title) or 'Robbery Creator',
        description = msg,
        type = ntype or 'inform',
        position = (Config.UI and Config.UI.notifyPosition) or 'top-left',
        duration = (Config.UI and Config.UI.notifyDuration) or 4500,
        style = (Config.UI and Config.UI.notifyStyle) or nil
    })
end

local function getIdentifier(src, idType)
    -- Some server builds don't support GetPlayerIdentifierByType. Fall back safely.
    if type(GetPlayerIdentifierByType) == 'function' then
        return GetPlayerIdentifierByType(src, idType)
    end

    local identifiers = GetPlayerIdentifiers(src) or {}
    local prefix = tostring(idType) .. ':'
    for _, identifier in ipairs(identifiers) do
        if type(identifier) == 'string' and identifier:sub(1, #prefix) == prefix then
            return identifier
        end
    end

    return nil
end

local function hasAdminAccess(src)
    local Player = RSGCore.Functions.GetPlayer(src)
    if not Player then return false end

    local citizenid = Player.PlayerData.citizenid
    local identifiers = {
        citizenid,
        getIdentifier(src, 'license'),
        getIdentifier(src, 'discord'),
        getIdentifier(src, 'fivem'),
        getIdentifier(src, 'steam')
    }

    for _, allowed in pairs(Config.AllowAccess) do
        for _, id in pairs(identifiers) do
            if id and allowed == id then
                return true
            end
        end
    end

    return false
end

local function getLawCount()
    local amount = 0
    local players = RSGCore.Functions.GetPlayers()

    for _, playerId in pairs(players) do
        local Player = RSGCore.Functions.GetPlayer(playerId)
        if Player and Player.PlayerData.job and Config.LawJobs[Player.PlayerData.job.name] then
            amount = amount + 1
        end
    end

    return amount
end

local function hasRequiredItem(src, itemName)
    if not itemName or itemName == '' then
        return true
    end

    local Player = RSGCore.Functions.GetPlayer(src)
    if not Player then return false end

    local item = Player.Functions.GetItemByName(itemName)
    return item ~= nil
end

local function buildRobberyRow(row)
    return {
        id = row.id,
        label = row.label,
        robberyType = row.robberyType,
        coords = json.decode(row.coords),
        pedData = row.pedData and json.decode(row.pedData) or nil,
        blipData = row.blipData and json.decode(row.blipData) or nil,
        rewardData = json.decode(row.rewardData),
        settings = json.decode(row.settings)
    }
end

local function syncRobberies(target)
    TriggerClientEvent('robberycreator:client:syncRobberies', target or -1, Robberies)
end

local function loadRobberies()
    local rows = MySQL.query.await('SELECT * FROM fis_robberycreator') or {}
    Robberies = {}

    for _, row in pairs(rows) do
        Robberies[row.id] = buildRobberyRow(row)
    end

    syncRobberies(-1)
end

local function getCooldownRemaining(robberyId)
    local current = ActiveRobberies[robberyId]
    if not current or not current.cooldownEnd then
        return 0
    end

    local now = os.time()
    local left = current.cooldownEnd - now
    if left < 0 then return 0 end
    return left
end

local function getHeat(robberyId)
    return RobberyHeat[robberyId] or 0
end

local function addHeat(robberyId, amount)
    if not Config.DynamicRewards or not Config.DynamicRewards.enabled then return end
    amount = amount or 0
    if amount == 0 then return end

    local current = RobberyHeat[robberyId] or 0
    current = current + amount

    if Config.DynamicRewards.maxHeat and current > Config.DynamicRewards.maxHeat then
        current = Config.DynamicRewards.maxHeat
    end

    RobberyHeat[robberyId] = current
end

local function getDynamicRewardMultiplier(robberyId)
    if not Config.DynamicRewards or not Config.DynamicRewards.enabled then
        return 1.0
    end

    local mult = 1.0

    -- Scale by online law.
    local lawCount = getLawCount()
    if Config.DynamicRewards.lawMultiplier and Config.DynamicRewards.lawMultiplier ~= 0 then
        mult = mult + (lawCount * Config.DynamicRewards.lawMultiplier)
    end

    -- Scale by local robbery heat.
    local heat = getHeat(robberyId)
    if Config.DynamicRewards.heatMultiplier and Config.DynamicRewards.heatMultiplier ~= 0 then
        mult = mult + (heat * Config.DynamicRewards.heatMultiplier)
    end

    if Config.DynamicRewards.maxMultiplier and mult > Config.DynamicRewards.maxMultiplier then
        mult = Config.DynamicRewards.maxMultiplier
    end

    if mult < 0.1 then mult = 0.1 end
    return mult
end

local function getTypesPayload()
    local out = {}
    for k, v in pairs(Config.RobberyTypes or {}) do
        out[k] = {
            label = v.label,
            icon = v.icon
        }
    end
    return out
end

local function getRobberiesArray()
    local out = {}
    for id, robbery in pairs(Robberies or {}) do
        local copy = {}
        for k, v in pairs(robbery) do
            copy[k] = v
        end
        copy.id = tonumber(id) or copy.id
        out[#out + 1] = copy
    end
    table.sort(out, function(a, b)
        return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
    end)
    return out
end

RegisterCommand(Config.AdminCommand, function(source)
    if source == 0 then return end

    if not hasAdminAccess(source) then
        notify(source, 'You do not have permission to use this command.', 'error')
        return
    end

    TriggerClientEvent('robberycreator:client:openCreatorMenu', source)
end)

RegisterNetEvent('robberycreator:server:requestCreatorData', function()
    local src = source
    if not hasAdminAccess(src) then
        notify(src, 'You do not have permission to use this command.', 'error')
        return
    end

    TriggerClientEvent('robberycreator:client:openCreatorNui', src, {
        robberies = getRobberiesArray(),
        types = getTypesPayload()
    })
end)

RegisterNetEvent('robberycreator:server:createRobbery', function(data)
    local src = source
    if not hasAdminAccess(src) then return end
    if not data or not data.label or not data.robberyType or not data.coords then return end

    local insertId = MySQL.insert.await([[
        INSERT INTO fis_robberycreator (label, robberyType, coords, pedData, blipData, rewardData, settings)
        VALUES (?, ?, ?, ?, ?, ?, ?)
    ]], {
        data.label,
        data.robberyType,
        json.encode(data.coords),
        data.pedData and json.encode(data.pedData) or nil,
        data.blipData and json.encode(data.blipData) or nil,
        json.encode(data.rewardData or {}),
        json.encode(data.settings or {})
    })

    loadRobberies()
    notify(src, ('Ledger updated: created #%s\n%s'):format(insertId, data.label), 'success')
end)

RegisterNetEvent('robberycreator:server:deleteRobbery', function(robberyId)
    local src = source
    if not hasAdminAccess(src) then return end

    robberyId = tonumber(robberyId)
    if not robberyId then return end

    MySQL.query.await('DELETE FROM fis_robberycreator WHERE id = ?', { robberyId })
    ActiveRobberies[robberyId] = nil
    loadRobberies()
    notify(src, 'Ledger updated: entry burned.', 'success')
end)

RegisterNetEvent('robberycreator:server:requestEditList', function()
    local src = source
    if not hasAdminAccess(src) then return end

    local sendList = {}
    for id, robbery in pairs(Robberies) do
        sendList[#sendList + 1] = {
            id = id,
            label = robbery.label,
            robberyType = robbery.robberyType,
            rewardData = robbery.rewardData,
            settings = robbery.settings,
            pedData = robbery.pedData,
            blipData = robbery.blipData
        }
    end

    TriggerClientEvent('robberycreator:client:openEditList', src, sendList)
end)

RegisterNetEvent('robberycreator:server:updateRobbery', function(robberyId, data)
    local src = source
    if not hasAdminAccess(src) then return end

    robberyId = tonumber(robberyId)
    if not robberyId or not Robberies[robberyId] then return end
    if not data or not data.label or not data.robberyType or not data.coords then return end

    MySQL.update.await([[
        UPDATE fis_robberycreator
        SET label = ?, robberyType = ?, coords = ?, pedData = ?, blipData = ?, rewardData = ?, settings = ?
        WHERE id = ?
    ]], {
        data.label,
        data.robberyType,
        json.encode(data.coords),
        data.pedData and json.encode(data.pedData) or nil,
        data.blipData and json.encode(data.blipData) or nil,
        json.encode(data.rewardData or {}),
        json.encode(data.settings or {}),
        robberyId
    })

    loadRobberies()
    notify(src, ('Ledger updated: revised #%s'):format(robberyId), 'success')
end)

RSGCore.Functions.CreateCallback('robberycreator:server:getRobberies', function(source, cb)
    cb(Robberies)
end)

RegisterNetEvent('robberycreator:server:requestDeleteList', function()
    local src = source
    if not hasAdminAccess(src) then return end

    local sendList = {}
    for id, robbery in pairs(Robberies) do
        sendList[#sendList + 1] = {
            id = id,
            label = robbery.label,
            robberyType = robbery.robberyType
        }
    end

    TriggerClientEvent('robberycreator:client:openDeleteMenu', src, sendList)
end)

RegisterNetEvent('robberycreator:server:refreshCreatorData', function()
    local src = source
    if not hasAdminAccess(src) then return end
    TriggerClientEvent('robberycreator:client:setCreatorData', src, {
        robberies = getRobberiesArray(),
        types = getTypesPayload()
    })
end)

RegisterNetEvent('robberycreator:server:startRobbery', function(robberyId)
    local src = source
    local Player = RSGCore.Functions.GetPlayer(src)
    if not Player then return end

    robberyId = tonumber(robberyId)
    local robbery = Robberies[robberyId]
    if not robbery then return end

    if ActiveRobberies[robberyId] and ActiveRobberies[robberyId].active then
        notify(src, 'That score is already in progress.', 'error')
        return
    end

    local cooldownLeft = getCooldownRemaining(robberyId)
    if cooldownLeft > 0 then
        notify(src, ('Heat is still on it. Lay low for %s more seconds.'):format(cooldownLeft), 'error')
        return
    end

    local requiredLaw = tonumber(robbery.settings.requiredLaw or 0) or 0
    local onlineLaw = getLawCount()
    if onlineLaw < requiredLaw then
        notify(src, ('Need %s law online. Currently %s.'):format(requiredLaw, onlineLaw), 'error')
        return
    end

    local requiredItem = robbery.settings.requiredItem
    if requiredItem and requiredItem ~= '' and not hasRequiredItem(src, requiredItem) then
        notify(src, ('You need %s to pull this off.'):format(requiredItem), 'error')
        return
    end

    local duration = tonumber(robbery.settings.duration or 30) or 30
    local cooldown = tonumber(robbery.settings.cooldown or 600) or 600

    ActiveRobberies[robberyId] = {
        startedBy = src,
        startTime = os.time(),
        duration = duration,
        cooldownEnd = os.time() + cooldown,
        active = true
    }

    TriggerClientEvent('robberycreator:client:robberyStarted', src, robberyId, duration, robbery.label)

    if Config.DispatchToLawOnly then
        local players = RSGCore.Functions.GetPlayers()
        for _, playerId in pairs(players) do
            local Target = RSGCore.Functions.GetPlayer(playerId)
            if Target and Target.PlayerData.job and Config.LawJobs[Target.PlayerData.job.name] then
                TriggerClientEvent('robberycreator:client:dispatchRobbery', playerId, robberyId, robbery.label, robbery.coords)
            end
        end
    else
        TriggerClientEvent('robberycreator:client:dispatchRobbery', -1, robberyId, robbery.label, robbery.coords)
    end
end)

RegisterNetEvent('robberycreator:server:cancelRobbery', function(robberyId)
    local src = source
    robberyId = tonumber(robberyId)
    local active = ActiveRobberies[robberyId]

    if active and active.startedBy == src then
        active.active = false
    end
end)

RegisterNetEvent('robberycreator:server:finishRobbery', function(robberyId)
    local src = source
    local Player = RSGCore.Functions.GetPlayer(src)
    if not Player then return end

    robberyId = tonumber(robberyId)
    local robbery = Robberies[robberyId]
    local active = ActiveRobberies[robberyId]
    if not robbery or not active or active.startedBy ~= src or not active.active then return end

    local minReward = tonumber(robbery.rewardData.minReward or 1) or 1
    local maxReward = tonumber(robbery.rewardData.maxReward or minReward) or minReward
    if maxReward < minReward then maxReward = minReward end

    local reward = math.random(minReward, maxReward)

    -- Apply dynamic scaling based on law count and local heat.
    local multiplier = getDynamicRewardMultiplier(robberyId)
    reward = math.floor(reward * multiplier)
    if reward < minReward then reward = minReward end

    Player.Functions.AddMoney(Config.CurrencyType, reward)

    -- Optional bonus loot items.
    if Config.ItemLoot and Config.ItemLoot[robbery.robberyType] then
        for _, loot in pairs(Config.ItemLoot[robbery.robberyType]) do
            local item = loot.item
            local chance = tonumber(loot.chance or 0) or 0
            local minAmount = tonumber(loot.min or 1) or 1
            local maxAmount = tonumber(loot.max or minAmount) or minAmount

            if item and chance > 0 then
                local roll = math.random(1, 100)
                if roll <= chance then
                    if maxAmount < minAmount then maxAmount = minAmount end
                    local amount = math.random(minAmount, maxAmount)
                    if amount > 0 then
                        Player.Functions.AddItem(item, amount)
                        TriggerClientEvent('inventory:client:ItemBox', src, RSGCore.Shared.Items[item], 'add')
                    end
                end
            end
        end
    end

    -- Increase local heat so future robberies here become riskier and more rewarding.
    if Config.DynamicRewards and Config.DynamicRewards.heatGainOnSuccess then
        addHeat(robberyId, Config.DynamicRewards.heatGainOnSuccess)
    end

    active.active = false

    notify(src, ('Take: $%s\nSource: %s'):format(reward, robbery.label), 'success', { title = robbery.label })
end)

RegisterNetEvent('RSGCore:Server:OnPlayerLoaded', function()
    local src = source
    syncRobberies(src)
end)

AddEventHandler('onResourceStart', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    Wait(1000)
    loadRobberies()
end)
Config = {}

Config.Debug = false
Config.AdminCommand = 'robberycreator'
Config.CurrencyType = 'cash'
Config.InteractDistance = 2.0
Config.CancelDistance = 3.0
Config.DispatchToLawOnly = true
Config.DispatchMessage = 'Robbery reported in progress!'

-- UI polish for ox_lib menus/notify/progress.
Config.UI = {
    title = 'Robbery Creator',
    -- Some ox_lib versions don't support center-left and fall back to bottom-center.
    -- We anchor top-left and push it down to visually sit mid-left.
    notifyPosition = 'top-left',
    notifyDuration = 4500,

    -- Subtle dark/“outlaw ledger” vibe.
    notifyStyle = {
        backgroundColor = 'rgba(12, 12, 14, 0.92)',
        color = '#EDE9E2',
        borderRadius = 10,
        border = '1px solid rgba(255, 215, 128, 0.18)',

        -- Mid-left placement tweak (works with top-left anchor).
        marginTop = '45vh',
        transform = 'translateY(-50%)'
    }
}

-- use identifiers or citizenids
Config.AllowAccess = {
    -- 'license:xxxxxxxxxxxx',
    'discord:302629624968511489',
    -- 'fivem:xxxxxxxx',
    -- 'CITIZENIDHERE',

}

Config.LawJobs = {
    vallaw = true,
    rholaw = true,
    blklaw = true,
    strlaw = true,
    stdenlaw = true
}

Config.RobberyTypes = {
    register = {
        label = 'Cash Register',
        minReward = 15,
        maxReward = 40,
        duration = 20,
        cooldown = 900,
        requiredLaw = 1,
        requiredItem = 'lockpick',
        icon = 'fas fa-cash-register'
    },
    safe = {
        label = 'Store Safe',
        minReward = 80,
        maxReward = 175,
        duration = 45,
        cooldown = 1800,
        requiredLaw = 2,
        requiredItem = 'advancedlockpick',
        icon = 'fas fa-vault'
    },
    crate = {
        label = 'Supply Crate',
        minReward = 35,
        maxReward = 90,
        duration = 30,
        cooldown = 1200,
        requiredLaw = 1,
        requiredItem = nil,
        icon = 'fas fa-box-open'
    }
}

Config.DefaultPedModel = 'U_M_M_NbxGeneralStoreOwner_01'
Config.DefaultBlipSprite = joaat('blip_ambient_shop')
Config.DefaultBlipName = 'Robbery Spot'

-- Optional dynamic scaling for payouts based on law presence and local heat.
Config.DynamicRewards = {
    enabled = true,

    -- Each lawman online adds this much to the multiplier (e.g. 0.15 = +15%).
    lawMultiplier = 0.15,

    -- Each heat point adds this much to the multiplier.
    heatMultiplier = 0.01,

    -- Flat heat gain when a robbery is successfully completed.
    heatGainOnSuccess = 10,

    -- Optional clamp for heat (prevents multiplier from growing forever).
    maxHeat = 250,

    -- Maximum total multiplier that can be applied.
    maxMultiplier = 3.0
}

-- Optional simple loot table per robbery type.
-- Cash is always paid; this just adds bonus items with configurable chances.
Config.ItemLoot = {
    register = {
        { item = 'goldring', min = 1, max = 2, chance = 25 },
        { item = 'silverring', min = 1, max = 3, chance = 40 }
    },
    safe = {
        { item = 'goldbar', min = 1, max = 1, chance = 15 },
        { item = 'jewelrybox', min = 1, max = 2, chance = 35 }
    },
    crate = {
        { item = 'liquor', min = 1, max = 3, chance = 35 },
        { item = 'ammo_pistol', min = 5, max = 15, chance = 30 }
    }
}
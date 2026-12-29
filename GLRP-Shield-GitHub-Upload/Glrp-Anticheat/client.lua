local cfg = nil
local klaarVanaf = math.huge
local laatste, streak = {}, {}
local wachtOpMenu = false

local function meld(soort, info)
    local nu = GetGameTimer()
    if laatste[soort] and nu - laatste[soort] < 10000 then return end
    laatste[soort] = nu
    TriggerServerEvent("glrp:ac:melding", soort, info)
end

-- pas melden als iets meerdere metingen achter elkaar waar is
local function herhaald(soort, waar, nodig, info)
    streak[soort] = waar and (streak[soort] or 0) + 1 or 0
    if streak[soort] >= nodig then streak[soort] = 0 meld(soort, info) end
end

local function pauze(ms)
    klaarVanaf = math.max(klaarVanaf, GetGameTimer() + ms)
end

RegisterNetEvent("glrp:ac:instellingen", function(data)
    cfg = data
    klaarVanaf = GetGameTimer() + 30000 -- rustig opstarten na het joinen
end)

AddEventHandler("playerSpawned", function() pauze(15000) end)
AddEventHandler("esx:onPlayerSpawn", function() pauze(15000) end)
RegisterNetEvent("esx:playerLoaded", function() pauze(20000) end)

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(500) end
    while true do
        TriggerServerEvent("glrp:ac:hartslag")
        Wait(10000)
    end
end)

local function actief()
    return cfg and GetGameTimer() > klaarVanaf and not IsScreenFadedOut()
        and not IsPlayerSwitchInProgress() and not IsCutsceneActive()
end

-- beweging en status
CreateThread(function()
    local vorige, wasDood = nil, false
    while true do
        Wait(250)
        local ped = PlayerPedId()
        local c = GetEntityCoords(ped)
        local dood = IsEntityDead(ped)
        if wasDood and not dood then pauze(10000) end
        wasDood = dood

        if actief() and not dood then
            local G = cfg.grenzen
            local teVoet = GetVehiclePedIsIn(ped, false) == 0
            local snelheid = GetEntitySpeed(ped)
            local los = IsPedRagdoll(ped) or IsPedFalling(ped) or GetPedParachuteState(ped) ~= -1

            if vorige and #(c - vorige) > G.teleport then meld("teleport", ("%.0f meter"):format(#(c - vorige))) end
            herhaald("godmode", GetPlayerInvincible(PlayerId()), 16)
            herhaald("health", GetEntityHealth(ped) > GetEntityMaxHealth(ped) + 2, 4, tostring(GetEntityHealth(ped)))
            herhaald("armor", GetPedArmour(ped) > 100, 4, tostring(GetPedArmour(ped)))
            herhaald("noclip", teVoet and not los and IsEntityInAir(ped) and not IsPedJumping(ped) and not IsPedClimbing(ped)
                and not IsPedSwimming(ped) and GetEntityHeightAboveGround(ped) > 2.5 and snelheid > 2.0, 8)
            herhaald("snelheid", teVoet and not los and IsPedOnFoot(ped) and not IsEntityInAir(ped) and snelheid > G.snelheid, 4,
                ("%.1f m/s"):format(snelheid))
            herhaald("superjump", teVoet and IsPedJumping(ped) and GetEntityVelocity(ped).z > G.superjump, 1)
            herhaald("onzichtbaar", not IsEntityVisible(ped) or GetEntityAlpha(ped) < 30, 12)
            herhaald("spectate", NetworkIsInSpectatorMode(), 4)
            herhaald("freecam", not NetworkIsInSpectatorMode() and #(GetFinalRenderedCamCoord() - c) > G.freecam, 8)
        end
        vorige = actief() and c or nil
    end
end)

-- wapens en schade
CreateThread(function()
    while true do
        Wait(1000)
        if actief() then
            local ped = PlayerPedId()
            for _, naam in ipairs(cfg.wapens) do
                local hash = joaat(naam)
                if HasPedGotWeapon(ped, hash, false) then
                    RemoveWeaponFromPed(ped, hash)
                    meld("wapen", naam)
                end
            end
            local schade = GetPlayerWeaponDamageModifier(PlayerId())
            herhaald("schademod", schade > 1.01, 3, ("x%.2f"):format(schade))
        end
    end
end)

---------------------------------------------------------------- paneel
RegisterNetEvent("glrp:ac:paneel", function(data)
    wachtOpMenu = true
    SendNUIMessage({ actie = "open", data = data })
    SetTimeout(1500, function()
        if wachtOpMenu then
            wachtOpMenu = false
            print("[anticheat] Paneel niet geladen. Typ in de serverconsole 'refresh' en 'restart " .. GetCurrentResourceName() .. "'.")
        end
    end)
end)

for _, actie in ipairs({ "data", "foto", "toast" }) do
    RegisterNetEvent("glrp:ac:" .. actie, function(data) SendNUIMessage({ actie = actie, data = data }) end)
end

RegisterNUICallback("getoond", function(_, cb)
    wachtOpMenu = false
    SetNuiFocus(true, true)
    cb("ok")
end)
RegisterNUICallback("sluit", function(_, cb)
    SetNuiFocus(false, false)
    cb("ok")
end)
RegisterNUICallback("beheer", function(d, cb)
    TriggerServerEvent("glrp:ac:beheer", d.wat, d.a, d.b, d.c)
    cb("ok")
end)

AddEventHandler("onResourceStop", function(naam)
    if naam == GetCurrentResourceName() then SetNuiFocus(false, false) end
end)

---------------------------------------------------------------- beeld voor de monitor
RegisterNetEvent("glrp:ac:maakfoto", function(kwaliteit)
    SendNUIMessage({ actie = "maakfoto", kwaliteit = kwaliteit })
end)
RegisterNUICallback("foto", function(d, cb)
    TriggerLatentServerEvent("glrp:ac:fotoKlaar", 2000000, d.beeld, d.fout)
    cb("ok")
end)

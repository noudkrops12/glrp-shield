local ESX = exports.es_extended:getSharedObject()

local function lees(sleutel, anders)
    local ruw = GetResourceKvpString(sleutel)
    return ruw and json.decode(ruw) or anders
end
local function bewaar(sleutel, waarde) SetResourceKvp(sleutel, json.encode(waarde)) end

local bans = lees('bans', {})
local opgeslagen = lees('instellingen', {})
local ACTIES = { uit = true, log = true, warn = true, kick = true, ban = true }

local acties, namen = {}, {}
for _, d in ipairs(Config.Detecties) do
    acties[d.id] = (opgeslagen.acties or {})[d.id] or d.actie
    namen[d.id] = d.naam
end
local function samen(basis, over)
    local t = {}
    for k, v in pairs(basis) do
        t[k] = v
        if over and over[k] ~= nil then t[k] = over[k] end
    end
    return t
end
local opties = samen(Config.Opties, opgeslagen.opties)
local webhooks = samen(Config.Webhooks, opgeslagen.webhooks)

local historie, warns = lees('historie', {}), lees('warns', {})
local sinds, bevroren, fotoTijd, start = {}, {}, {}, os.time()
local gestraft, vrijTot, gemeld, hartslag, tellers = {}, {}, {}, {}, {}

---------------------------------------------------------------- hulp
local function isEigenaar(src)
    local xPlayer = ESX.GetPlayerFromId(src)
    return xPlayer ~= nil and xPlayer.getGroup() == Config.EigenaarGroep
end

local function vrijgesteld(src)
    if isEigenaar(src) then return true end
    if (vrijTot[src] or 0) > GetGameTimer() then return true end
    return opties.staffInDienstVrij and GetResourceState('Glrp-Staffrank') == 'started'
        and exports['Glrp-Staffrank']:isStaffClocked(src) == true
end

-- Andere scripts (server) roepen dit aan vlak voor ze een speler teleporteren of genezen
local function geefVrij(src, ms)
    src = tonumber(src)
    if src then vrijTot[src] = GetGameTimer() + (ms or 6000) end
end
AddEventHandler('glrp:ac:grace', geefVrij)
exports('geefVrij', geefVrij)

local function identiteit(src)
    local ids, tokens = {}, {}
    for _, id in ipairs(GetPlayerIdentifiers(src)) do ids[#ids + 1] = id end
    for i = 0, GetNumPlayerTokens(src) - 1 do tokens[#tokens + 1] = GetPlayerToken(src, i) end
    return ids, tokens
end

local function zoekBan(ids, tokens)
    for i = #bans, 1, -1 do
        if bans[i].verloopt and bans[i].verloopt <= os.time() then
            table.remove(bans, i)
            bewaar('bans', bans)
        end
    end
    local set = {}
    for _, id in ipairs(ids) do
        if opties.banIP or not id:find('^ip:') then set[id] = true end
    end
    if opties.banHardware then
        for _, t in ipairs(tokens) do set[t] = true end
    end
    for i, b in ipairs(bans) do
        for _, v in ipairs(b.ids) do
            if set[v] and (opties.banIP or not v:find('^ip:')) then return b, i end
        end
        for _, v in ipairs(b.tokens) do if set[v] then return b, i end end
    end
end

---------------------------------------------------------------- logs
local KLEUR = { ban = 15548997, kick = 16705372, log = 3447003, join = 5763719 }

local function discord(soort, titel, velden, foto)
    local url = webhooks[soort]
    if not url or url == '' then return end
    local fields = {}
    for _, v in ipairs(velden) do fields[#fields + 1] = { name = v[1], value = tostring(v[2]):sub(1, 1000) } end
    TriggerEvent('glrp:ac:webhook', url, json.encode({
        username = 'Anticheat',
        allowed_mentions = { parse = {} },
        embeds = { { title = titel, color = KLEUR[soort], fields = fields, timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ') } },
    }), foto)
end

local SOORTEN = { { 'steam', 'Steam' }, { 'license', 'License' }, { 'license2', 'License2' }, { 'discord', 'Discord' },
    { 'fivem', 'FiveM' }, { 'xbl', 'Xbox' }, { 'live', 'Live' } }
local idCache = {}

-- alleen de soorten hierboven: een IP-adres komt zo nooit in een log
local function idTekst(ids)
    local regels = {}
    for _, s in ipairs(SOORTEN) do
        local waarde
        for _, id in ipairs(ids) do
            if id:sub(1, #s[1] + 1) == s[1] .. ':' then waarde = id:sub(#s[1] + 2) end
        end
        if waarde then
            regels[#regels + 1] = s[2] .. ': ' .. waarde .. (s[1] == 'discord' and (' (<@' .. waarde .. '>)') or '')
        elseif s[1] == 'steam' or s[1] == 'license' or s[1] == 'discord' then
            regels[#regels + 1] = s[2] .. ': niet gevonden'
        end
    end
    return table.concat(regels, '\n')
end

local function velden(src, extra)
    local t = { { 'Speler', ('%s (ID %d)'):format(GetPlayerName(src) or '?', src) } }
    for _, v in ipairs(extra or {}) do t[#t + 1] = v end
    t[#t + 1] = { 'Identifiers', idTekst(GetPlayerIdentifiers(src)) }
    return t
end

---------------------------------------------------------------- historie
local function licentie(src)
    local lic = GetPlayerIdentifierByType(src, 'license') or ('naam:' .. (GetPlayerName(src) or '?'))
    idCache[lic] = idTekst(GetPlayerIdentifiers(src))
    return lic
end

local function eigenaren(event, data)
    for _, id in ipairs(GetPlayers()) do
        if isEigenaar(tonumber(id)) then TriggerClientEvent(event, tonumber(id), data) end
    end
end

local function noteer(soort, naam, reden, door, lic)
    table.insert(historie, 1, { t = os.time(), soort = soort, naam = naam, reden = reden, door = door or 'Anticheat', lic = lic, ids = idCache[lic] })
    historie[1001] = nil
    bewaar('historie', historie)
    if soort ~= 'systeem' and soort ~= 'join' and soort ~= 'vertrek' then eigenaren('glrp:ac:toast', { soort = soort, naam = naam, reden = reden }) end
end

local function datum(t) return os.date('%d-%m-%Y %H:%M', t) end

local function nieuwBanId()
    while true do
        local id = ('AC-%06X'):format(math.random(0, 0xFFFFFF))
        local bezet = false
        for _, b in ipairs(bans) do bezet = bezet or b.id == id end
        if not bezet then return id end
    end
end

---------------------------------------------------------------- straffen
local wachtFoto = {} -- speler -> wie op zijn beeld wacht

local function fotoAf(src, beeld, fout)
    local lijst = wachtFoto[src]
    if not lijst then return end
    wachtFoto[src] = nil
    for _, klaar in ipairs(lijst) do klaar(beeld, fout) end
end

local function maakFoto(src, kwaliteit, klaar)
    if wachtFoto[src] then
        table.insert(wachtFoto[src], klaar)
        return
    end
    local lijst = { klaar }
    wachtFoto[src] = lijst
    TriggerClientEvent('glrp:ac:maakfoto', src, kwaliteit)
    SetTimeout(6000, function()
        if wachtFoto[src] == lijst then fotoAf(src, nil, 'Geen antwoord van de speler') end
    end)
end

RegisterNetEvent('glrp:ac:fotoKlaar', function(beeld, fout)
    local src = source
    if not wachtFoto[src] then return end -- alleen als er om gevraagd is
    if type(beeld) ~= 'string' or #beeld > 1500000 or not beeld:find('^data:image/jpeg;base64,') then
        return fotoAf(src, nil, tostring(fout or 'Ongeldig beeld'):sub(1, 150))
    end
    fotoAf(src, beeld)
end)

local function foto(src, klaar)
    if not opties.screenshot then return klaar() end
    maakFoto(src, 0.8, klaar)
end

local function straf(src, soort, reden, door, uren)
    if gestraft[src] or not GetPlayerName(src) then return end
    gestraft[src] = true
    local extra = { { 'Reden', reden }, { 'Door', door or 'Anticheat' } }
    local bericht = '\n[Anticheat] Je bent gekickt.\nReden: ' .. reden

    if soort == 'ban' then
        local ids, tokens = identiteit(src)
        local id = nieuwBanId()
        uren = tonumber(uren) or 0
        local verloopt = uren > 0 and (os.time() + math.floor(uren * 3600)) or nil
        table.insert(bans, 1, { id = id, naam = GetPlayerName(src), reden = reden, door = door or 'Anticheat', tijd = os.time(), verloopt = verloopt, ids = ids, tokens = tokens })
        bewaar('bans', bans)
        table.insert(extra, 1, { 'Ban ID', id })
        table.insert(extra, { 'Verloopt', verloopt and datum(verloopt) or 'Nooit' })
        bericht = ('\n[Anticheat] Je bent geband.\nReden: %s\nVerloopt: %s\nBan ID: %s'):format(reden, verloopt and datum(verloopt) or 'nooit', id)
    end

    noteer(soort, GetPlayerName(src), reden, door, licentie(src))
    local v = velden(src, extra) -- nu verzamelen: na de drop zijn de gegevens weg
    print(('^1[anticheat]^7 %s: %s (%s)'):format(soort, GetPlayerName(src), reden))
    foto(src, function(data)
        discord(soort, soort == 'ban' and 'Speler geband' or 'Speler gekickt', v, data)
        if GetPlayerName(src) then DropPlayer(src, bericht) end
    end)
end

-- true = gedetecteerd (de aanroeper mag het event blokkeren)
local function detectie(src, soort, info)
    src = tonumber(src)
    local actie = src and acties[soort]
    if not actie or actie == 'uit' or not GetPlayerName(src) or vrijgesteld(src) then return false end
    local sleutel = src .. ':' .. soort
    if gemeld[sleutel] and GetGameTimer() - gemeld[sleutel] < 10000 then return true end
    gemeld[sleutel] = GetGameTimer()
    local reden = namen[soort] .. ((info and info ~= '') and ' - ' .. info or '')

    if actie == 'warn' then
        local lic = licentie(src)
        warns[lic] = (warns[lic] or 0) + 1
        bewaar('warns', warns)
        noteer('warn', GetPlayerName(src), reden, nil, lic)
        discord('log', ('Waarschuwing %d/%d'):format(warns[lic], Config.MaxWarns), velden(src, { { 'Detectie', reden } }))
        TriggerClientEvent('esx:showNotification', src, 'Waarschuwing: ' .. reden)
        if warns[lic] >= Config.MaxWarns then
            warns[lic] = 0
            bewaar('warns', warns)
            straf(src, 'kick', 'Te veel waarschuwingen: ' .. reden)
        end
    elseif actie == 'log' then
        noteer('melding', GetPlayerName(src), reden, nil, licentie(src))
        print(('^3[anticheat]^7 %s: %s'):format(GetPlayerName(src), reden))
        discord('log', 'Verdachte activiteit', velden(src, { { 'Detectie', reden } }))
    else
        straf(src, actie, reden)
    end
    return true
end
exports('detectie', detectie)

---------------------------------------------------------------- verbinden
AddEventHandler('playerConnecting', function(_, _, deferrals)
    local src = source
    deferrals.defer()
    Wait(0)
    local ban = zoekBan(identiteit(src))
    if ban then
        discord('join', 'Gebande speler geweigerd', velden(src, { { 'Ban ID', ban.id }, { 'Reden', ban.reden } }))
        local tot = ban.verloopt and os.date('%d-%m-%Y %H:%M', ban.verloopt) or 'Nooit (permanent)'
        local kaart = json.encode({ type = 'AdaptiveCard', version = '1.3', body = {
            { type = 'TextBlock', text = Config.ServerNaam .. ' Anticheat', size = 'Small', isSubtle = true },
            { type = 'TextBlock', text = 'Je bent geband', size = 'ExtraLarge', weight = 'Bolder', color = 'Attention' },
            { type = 'FactSet', facts = {
                { title = 'Ban ID', value = ban.id }, { title = 'Reden', value = ban.reden },
                { title = 'Datum', value = os.date('%d-%m-%Y %H:%M', ban.tijd) }, { title = 'Verloopt', value = tot } } },
            { type = 'TextBlock', text = 'Onterecht? Maak een ticket en noem je Ban ID. ' .. Config.Discord, wrap = true },
        } })
        for _ = 1, 60 do
            if not GetPlayerEndpoint(src) then break end
            deferrals.presentCard(kaart)
            Wait(1000)
        end
        return deferrals.done(('Je bent geband.\nReden: %s\nVerloopt: %s\nBan ID: %s'):format(ban.reden, tot, ban.id))
    end
    deferrals.done()
end)

AddEventHandler('playerJoining', function()
    local src = source
    sinds[src] = os.time()
    noteer('join', GetPlayerName(src), 'Verbonden', 'Server', licentie(src))
    discord('join', 'Speler verbindt', velden(src))
end)

AddEventHandler('playerDropped', function(waarom)
    local src = source
    noteer('vertrek', GetPlayerName(src) or '?', waarom or '-', 'Server', licentie(src))
    discord('join', 'Speler vertrokken', velden(src, { { 'Reden', waarom or '-' } }))
    gestraft[src], vrijTot[src], hartslag[src], tellers[src] = nil, nil, nil, nil
    sinds[src], bevroren[src] = nil, nil
    fotoAf(src, nil, 'Speler is vertrokken')
    for k in pairs(gemeld) do
        if k:find('^' .. src .. ':') then gemeld[k] = nil end
    end
end)

---------------------------------------------------------------- meldingen van de client
local VAN_CLIENT = { wapen = true, godmode = true, health = true, armor = true, teleport = true, noclip = true,
    snelheid = true, superjump = true, onzichtbaar = true, spectate = true, freecam = true, schademod = true }

RegisterNetEvent('glrp:ac:melding', function(soort, info)
    if VAN_CLIENT[soort] then detectie(source, soort, tostring(info or ''):sub(1, 100)) end
end)

RegisterNetEvent('glrp:ac:hartslag', function()
    local src = source
    if not hartslag[src] then
        TriggerClientEvent('glrp:ac:instellingen', src, { wapens = Config.VerbodenWapens, grenzen = Config.Grenzen })
    end
    hartslag[src] = GetGameTimer()
end)

CreateThread(function()
    while true do
        Wait(15000)
        for src, t in pairs(hartslag) do
            if GetGameTimer() - t > 60000 then
                detectie(src, 'heartbeat')
                hartslag[src] = GetGameTimer()
            end
        end
    end
end)

---------------------------------------------------------------- servercontroles
for _, naam in ipairs(Config.HoneypotEvents) do
    RegisterNetEvent(naam, function()
        local src = source
        CancelEvent()
        detectie(src, 'event', naam)
    end)
end

local function hashes(lijst)
    local t = {}
    for _, n in ipairs(lijst) do t[joaat(n) & 0xFFFFFFFF] = true end
    return t
end
local wapens = hashes(Config.VerbodenWapens)
local voertuigen = hashes(Config.VerbodenVoertuigen)
local objecten = hashes(Config.VerbodenObjecten)

local function tel(src, soort, max, venster)
    tellers[src] = tellers[src] or {}
    local t, nu = tellers[src][soort], GetGameTimer()
    if not t or nu - t.begin > venster then t = { begin = nu, n = 0 } tellers[src][soort] = t end
    t.n = t.n + 1
    return t.n > max
end

AddEventHandler('explosionEvent', function(src, ev)
    if Config.VerbodenExplosies[ev.explosionType] and detectie(src, 'explosie', 'type ' .. ev.explosionType) then
        CancelEvent()
    end
end)

AddEventHandler('weaponDamageEvent', function(src, data)
    if wapens[data.weaponType & 0xFFFFFFFF] and detectie(src, 'wapenschade') then CancelEvent() end
end)

AddEventHandler('clearPedTasksEvent', function(src, data)
    local ped = NetworkGetEntityFromNetworkId(data.pedId)
    if ped ~= 0 and ped ~= GetPlayerPed(src) and IsPedAPlayer(ped) and detectie(src, 'taken') then CancelEvent() end
end)

AddEventHandler('ptFxEvent', function(src)
    if tel(src, 'particles', Config.Grenzen.particles, 5000) and detectie(src, 'particles') then CancelEvent() end
end)

AddEventHandler('entityCreating', function(entity)
    local soort = GetEntityType(entity)
    if soort ~= 2 and soort ~= 3 then return end
    if GetEntityPopulationType(entity) ~= 7 then return end -- alleen door scripts gespawnd, geen verkeer
    local src = NetworkGetEntityOwner(entity)
    if not src or src <= 0 then return end
    local key = soort == 2 and 'voertuig' or 'object'
    local model = GetEntityModel(entity) & 0xFFFFFFFF
    if (soort == 2 and voertuigen or objecten)[model] and detectie(src, key, 'model ' .. model) then
        return CancelEvent()
    end
    if tel(src, key, Config.Grenzen.spawns[key], 10000) and detectie(src, 'spawnspam', key) then CancelEvent() end
end)

---------------------------------------------------------------- /ac (alleen eigenaar)
local function gegevens()
    local detecties = {}
    for _, d in ipairs(Config.Detecties) do detecties[#detecties + 1] = { id = d.id, naam = d.naam, actie = acties[d.id] } end
    local lijst = {}
    for i = 1, math.min(#bans, 200) do
        local b = bans[i]
        lijst[#lijst + 1] = { id = b.id, naam = b.naam, reden = b.reden, door = b.door, datum = datum(b.tijd),
            verloopt = b.verloopt and datum(b.verloopt) or 'Permanent', ids = idTekst(b.ids) }
    end
    local spelers, per = {}, {}
    local uren, nu, dag = {}, os.time(), 0
    for i = 1, 24 do uren[i] = 0 end
    local logboek = {}
    for i, h in ipairs(historie) do
        local oud = nu - h.t
        if oud < 86400 and h.soort ~= 'systeem' and h.soort ~= 'join' and h.soort ~= 'vertrek' then
            dag = dag + 1
            local vak = 24 - math.floor(oud / 3600)
            uren[vak] = uren[vak] + 1
            if h.lic then per[h.lic] = (per[h.lic] or 0) + 1 end
        end
        if i <= 150 then logboek[#logboek + 1] = { tijd = datum(h.t), soort = h.soort, naam = h.naam, reden = h.reden, door = h.door, ids = h.ids } end
    end
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        local ped, lic = GetPlayerPed(id), licentie(id)
        local c = GetEntityCoords(ped)
        local x = ESX.GetPlayerFromId(id)
        local job = x and x.getJob()
        spelers[#spelers + 1] = { id = id, naam = GetPlayerName(id), eigenaar = isEigenaar(id), ping = GetPlayerPing(id),
            health = GetEntityHealth(ped), armor = GetPedArmour(ped), pos = ('%.0f, %.0f, %.0f'):format(c.x, c.y, c.z),
            job = job and (job.label .. ' - ' .. job.grade_label) or '-', minuten = math.floor((nu - (sinds[id] or nu)) / 60),
            ids = idCache[lic], warns = warns[lic] or 0, meldingen = per[lic] or 0, risico = math.min(100, (per[lic] or 0) * 15 + (warns[lic] or 0) * 20),
            bevroren = bevroren[id] == true }
    end
    local resources = 0
    for i = 0, GetNumResources() - 1 do
        if GetResourceState(GetResourceByFindIndex(i)) == 'started' then resources = resources + 1 end
    end
    return { detecties = detecties, bans = lijst, aantalBans = #bans, spelers = spelers, opties = opties, webhooks = webhooks,
        logboek = logboek, uren = uren, dag = dag, resources = resources, uptime = math.floor((nu - start) / 60),
        max = GetConvarInt('sv_maxclients', 48) }
end

local function paneel(src) TriggerClientEvent('glrp:ac:paneel', src, gegevens()) end

local function ontban(id)
    for i, b in ipairs(bans) do
        if b.id == id then
            table.remove(bans, i)
            bewaar('bans', bans)
            discord('log', 'Speler ge-unbanned', { { 'Naam', b.naam }, { 'Ban ID', id }, { 'Identifiers', idTekst(b.ids) } })
            return b
        end
    end
end

local function bewaarInstellingen()
    bewaar('instellingen', { acties = acties, opties = opties, webhooks = webhooks })
end

RegisterNetEvent('glrp:ac:beheer', function(wat, a, b, c)
    local src = source
    if not isEigenaar(src) then return end -- elke keer opnieuw controleren

    if wat == 'ververs' then
        -- alleen gegevens sturen, onderaan
    elseif wat == 'foto' then
        local doel = tonumber(a)
        if not doel or not GetPlayerName(doel) then return end
        if GetGameTimer() - (fotoTijd[src .. ':' .. doel] or -2000) < 200 then return end
        fotoTijd[src .. ':' .. doel] = GetGameTimer()
        return maakFoto(doel, 0.5, function(beeld, fout)
            if isEigenaar(src) then
                TriggerLatentClientEvent('glrp:ac:foto', src, 2000000, { id = doel, beeld = beeld, fout = fout })
            end
        end)
    elseif wat == 'freeze' or wat == 'goto' or wat == 'bring' or wat == 'warn' then
        local doel = tonumber(a)
        if not doel or not GetPlayerName(doel) or (wat ~= 'goto' and isEigenaar(doel)) then return end
        if wat == 'freeze' then
            bevroren[doel] = not bevroren[doel]
            FreezeEntityPosition(GetPlayerPed(doel), bevroren[doel] == true)
        elseif wat == 'warn' then
            local reden = tostring(b or ''):gsub('[%c]', ''):sub(1, 150)
            local lic = licentie(doel)
            warns[lic] = (warns[lic] or 0) + 1
            bewaar('warns', warns)
            noteer('warn', GetPlayerName(doel), reden ~= '' and reden or 'Geen reden', GetPlayerName(src), lic)
            discord('log', 'Waarschuwing door staff', velden(doel, { { 'Reden', reden }, { 'Door', GetPlayerName(src) } }))
            TriggerClientEvent('esx:showNotification', doel, 'Waarschuwing van staff: ' .. reden)
        else
            local wie, naar = doel, src
            if wat == 'goto' then wie, naar = src, doel end
            geefVrij(wie, 10000)
            SetEntityCoords(GetPlayerPed(wie), GetEntityCoords(GetPlayerPed(naar)))
        end
    elseif wat == 'actie' and namen[a] and ACTIES[b] then
        acties[a] = b
        bewaarInstellingen()
    elseif wat == 'optie' and Config.Opties[a] ~= nil and type(b) == 'boolean' then
        opties[a] = b
        bewaarInstellingen()
    elseif wat == 'webhook' and Config.Webhooks[a] and type(b) == 'string' then
        if b ~= '' and not b:match('^https://discord%.com/api/webhooks/[%w_%-/]+$')
            and not b:match('^https://discordapp%.com/api/webhooks/[%w_%-/]+$') then
            return TriggerClientEvent('esx:showNotification', src, 'Dat is geen Discord webhook.')
        end
        webhooks[a] = b
        bewaarInstellingen()
    elseif wat == 'test' and Config.Webhooks[a] then
        discord(a, 'Testbericht', { { 'Door', GetPlayerName(src) } })
    elseif wat == 'unban' then
        ontban(a)
    elseif wat == 'ban' or wat == 'kick' then
        local doel = tonumber(a)
        if not doel or isEigenaar(doel) then return end
        local reden = tostring(b or ''):gsub('[%c]', ''):sub(1, 150)
        straf(doel, wat, reden ~= '' and reden or 'Geen reden', GetPlayerName(src), c)
        SetTimeout(5000, function() if GetPlayerName(src) then paneel(src) end end)
        return
    end
    TriggerClientEvent('glrp:ac:data', src, gegevens())
end)

for _, ev in ipairs({ 'onResourceStart', 'onResourceStop' }) do
    AddEventHandler(ev, function(naam)
        if GetGameTimer() > 60000 then noteer('systeem', naam, ev == 'onResourceStart' and 'Resource gestart' or 'Resource gestopt', 'Server') end
    end)
end

RegisterCommand(Config.Commando, function(src)
    if src == 0 then return print('Gebruik /' .. Config.Commando .. ' in het spel. Console: acunban <Ban ID>') end
    if not isEigenaar(src) then return end
    paneel(src)
end, false)

RegisterCommand('acunban', function(src, args)
    if src ~= 0 and not isEigenaar(src) then return end
    local b = ontban((args[1] or ''):upper())
    local tekst = b and (b.naam .. ' is ge-unbanned') or 'Ban ID niet gevonden'
    if src == 0 then print('[anticheat] ' .. tekst) else TriggerClientEvent('esx:showNotification', src, tekst) end
end, false)

print(('^2[anticheat]^7 actief, %d bans geladen'):format(#bans))

---------------------------------------------------------------- webpanel (HTTPS reverse proxy aanbevolen)
local function webJson(res, status, payload)
    res.writeHead(status, { ['Content-Type'] = 'application/json; charset=utf-8', ['Cache-Control'] = 'no-store', ['Access-Control-Allow-Origin'] = 'null' })
    res.send(json.encode(payload))
end

local function webAutorisatie(req)
    if not Config.WebPanel or not Config.WebPanel.enabled then return false end
    local token = GetConvar(Config.WebPanel.tokenConvar or 'glrp_ac_web_token', '')
    if token == '' or #token < 32 then return false end
    local header = req.headers and (req.headers['authorization'] or req.headers['Authorization']) or ''
    return type(header) == 'string' and header == ('Bearer ' .. token)
end

local function webBestand(pad)
    local inhoud = LoadResourceFile(GetCurrentResourceName(), 'web/' .. pad)
    if not inhoud then return nil end
    return inhoud
end

local function webData()
    return gegevens()
end

local function webActie(body)
    if type(body) ~= 'table' then return false, 'Ongeldige aanvraag' end
    local wat = tostring(body.action or '')
    local id = tonumber(body.playerId)
    local reden = tostring(body.reason or 'Geen reden'):gsub('[%c]', ''):sub(1, 150)
    if wat == 'kick' or wat == 'ban' then
        if not id or not GetPlayerName(id) then return false, 'Speler niet gevonden' end
        if isEigenaar(id) then return false, 'Eigenaar kan niet worden gestraft' end
        straf(id, wat, reden, 'Webpanel', tonumber(body.hours) or 0)
        return true, 'Actie uitgevoerd'
    elseif wat == 'unban' then
        local b = ontban(tostring(body.banId or ''):upper())
        return b ~= nil, b and 'Ban verwijderd' or 'Ban ID niet gevonden'
    elseif wat == 'setDetection' then
        local detectieId, actie = tostring(body.detectionId or ''), tostring(body.value or '')
        if not namen[detectieId] or not ACTIES[actie] then return false, 'Ongeldige detectie of actie' end
        acties[detectieId] = actie
        bewaarInstellingen()
        return true, 'Detectie opgeslagen'
    end
    return false, 'Onbekende actie'
end

if Config.WebPanel and Config.WebPanel.enabled then
    SetHttpHandler(function(req, res)
        local path = (req.path or '/'):gsub('%?.*$', '')
        if req.method == 'OPTIONS' then
            res.writeHead(204, { ['Access-Control-Allow-Headers'] = 'Authorization, Content-Type', ['Access-Control-Allow-Methods'] = 'GET, POST, OPTIONS' })
            return res.send('')
        end
        if path == '/' or path == '/index.html' then
            local page = webBestand('index.html')
            if not page then res.writeHead(404); return res.send('Webpanel niet gevonden') end
            res.writeHead(200, { ['Content-Type'] = 'text/html; charset=utf-8', ['Cache-Control'] = 'no-store' })
            return res.send(page)
        end
        if path == '/style.css' or path == '/app.js' then
            local file = webBestand(path:sub(2))
            if not file then res.writeHead(404); return res.send('Niet gevonden') end
            res.writeHead(200, { ['Content-Type'] = path:match('%.css$') and 'text/css; charset=utf-8' or 'application/javascript; charset=utf-8', ['Cache-Control'] = 'no-store' })
            return res.send(file)
        end
        if path ~= '/api/login' and path ~= '/api/data' and path ~= '/api/action' then
            return webJson(res, 404, { ok = false, error = 'Niet gevonden' })
        end
        if path == '/api/login' and req.method == 'POST' then
            local chunks = ''
            req.setDataHandler(function(data) chunks = chunks .. data end, function()
                if #chunks > 4096 then return webJson(res, 413, { ok = false, error = 'Aanvraag te groot' }) end
                local ok, body = pcall(json.decode, chunks)
                if not ok or type(body) ~= 'table' then return webJson(res, 400, { ok = false, error = 'Ongeldige aanvraag' }) end
                local user = GetConvar('glrp_ac_web_user', '')
                local pass = GetConvar('glrp_ac_web_password', '')
                local token = GetConvar(Config.WebPanel.tokenConvar or 'glrp_ac_web_token', '')
                if user == '' or pass == '' or #token < 32 then
                    return webJson(res, 503, { ok = false, error = 'Webpanel-login is niet ingesteld in server.cfg' })
                end
                if type(body.username) ~= 'string' or type(body.password) ~= 'string'
                    or body.username ~= user or body.password ~= pass then
                    return webJson(res, 401, { ok = false, error = 'Gebruikersnaam of wachtwoord onjuist' })
                end
                return webJson(res, 200, { ok = true, token = token })
            end)
            return
        end
        if not webAutorisatie(req) then return webJson(res, 401, { ok = false, error = 'Niet geautoriseerd' }) end
        if path == '/api/data' and req.method == 'GET' then
            return webJson(res, 200, { ok = true, data = webData() })
        end
        if path == '/api/action' and req.method == 'POST' then
            local chunks = ''
            req.setDataHandler(function(data) chunks = chunks .. data end, function()
                if #chunks > 8192 then return webJson(res, 413, { ok = false, error = 'Aanvraag te groot' }) end
                local ok, body = pcall(json.decode, chunks)
                if not ok then return webJson(res, 400, { ok = false, error = 'Ongeldige JSON' }) end
                local succes, melding = webActie(body)
                webJson(res, succes and 200 or 400, { ok = succes, message = melding, data = succes and webData() or nil })
            end)
            return
        end
        return webJson(res, 405, { ok = false, error = 'Methode niet toegestaan' })
    end)
    print('^2[anticheat]^7 Webpanel API gestart. Gebruik een beveiligde HTTPS reverse proxy.')
end

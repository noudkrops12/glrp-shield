-- Dit zijn de STANDAARD waarden. Acties, webhooks en opties pas je in het spel aan met /ac;
-- wat je daar opslaat gaat voor op dit bestand.
Config = {}

Config.Commando = 'ac'
Config.EigenaarGroep = 'owner' -- alleen deze ESX-groep kan /ac gebruiken en wordt nooit gestraft

Config.ServerNaam = 'GLRP'
Config.Discord = ''  -- uitnodigingslink, staat op het ban-scherm
Config.MaxWarns = 3  -- daarna automatisch een kick

Config.Opties = {
    staffInDienstVrij = true, -- staff in /staffdienst wordt niet gecontroleerd
    screenshot = true,        -- foto bij kick/ban (geen extra resource nodig)
    banHardware = true,       -- ban ook op hardware tokens
    banIP = false,            -- ban ook op IP (kan huisgenoten raken)
}

Config.Webhooks = { ban = '', kick = '', log = '', join = '' }

-- actie: 'uit' | 'log' | 'warn' | 'kick' | 'ban'
-- Alleen de betrouwbare controles staan standaard op ban. De rest eerst testen op 'log'.
Config.Detecties = {
    { id = 'wapen',        naam = 'Verboden wapen in bezit',        actie = 'ban' },
    { id = 'wapenschade',  naam = 'Schade met verboden wapen',      actie = 'ban' },
    { id = 'explosie',     naam = 'Verboden explosie',              actie = 'ban' },
    { id = 'event',        naam = 'Cheat-event (honeypot)',         actie = 'ban' },
    { id = 'taken',        naam = 'Andere speler uit actie trekken', actie = 'kick' },
    { id = 'voertuig',     naam = 'Verboden voertuig gespawnd',     actie = 'log' },
    { id = 'object',       naam = 'Verboden object gespawnd',       actie = 'log' },
    { id = 'spawnspam',    naam = 'Massaal spawnen',                actie = 'log' },
    { id = 'particles',    naam = 'Particle spam',                  actie = 'log' },
    { id = 'godmode',      naam = 'Godmode',                        actie = 'log' },
    { id = 'health',       naam = 'Te veel health',                 actie = 'log' },
    { id = 'armor',        naam = 'Te veel armor',                  actie = 'log' },
    { id = 'teleport',     naam = 'Teleport',                       actie = 'log' },
    { id = 'noclip',       naam = 'Noclip',                         actie = 'log' },
    { id = 'snelheid',     naam = 'Speedhack (te voet)',            actie = 'log' },
    { id = 'superjump',    naam = 'Super jump',                     actie = 'log' },
    { id = 'onzichtbaar',  naam = 'Onzichtbaar',                    actie = 'log' },
    { id = 'spectate',     naam = 'Spectaten',                      actie = 'log' },
    { id = 'freecam',      naam = 'Freecam',                        actie = 'log' },
    { id = 'schademod',    naam = 'Damage modifier',                actie = 'log' },
    { id = 'heartbeat',    naam = 'Anticheat op client uitgezet',   actie = 'log' },
}

Config.VerbodenWapens = {
    'WEAPON_RAILGUN', 'WEAPON_MINIGUN', 'WEAPON_RPG', 'WEAPON_HOMINGLAUNCHER', 'WEAPON_GRENADELAUNCHER',
    'WEAPON_COMPACTLAUNCHER', 'WEAPON_RAYPISTOL', 'WEAPON_RAYCARBINE', 'WEAPON_RAYMINIGUN',
}
Config.VerbodenVoertuigen = { 'rhino', 'lazer', 'hydra', 'oppressor', 'oppressor2', 'khanjali', 'savage', 'akula', 'deluxo' }
Config.VerbodenObjecten = { 'prop_beach_fire', 'prop_gascyl_01a', 'prop_container_ld_pu', 'prop_towercrane_02a' }
-- GTA explosietypes die spelers nooit mogen veroorzaken
Config.VerbodenExplosies = { [1] = true, [4] = true, [5] = true, [25] = true, [32] = true, [33] = true, [36] = true, [37] = true }
-- Events die alleen cheatmenu's aanroepen. Zet hier NOOIT een event van je eigen scripts
Config.HoneypotEvents = { 'esx_admin:giveMoney', 'AdminMenu:giveBank', 'AdminMenu:giveCash', 'vrp:spawnVehicle', 'mellotrainer:adminTempBan' }

Config.Grenzen = {
    teleport = 120.0,  -- meters in 250 ms
    snelheid = 15.0,   -- m/s te voet
    superjump = 8.5,   -- verticale snelheid
    freecam = 80.0,    -- meters tussen camera en speler
    spawns = { voertuig = 8, object = 40 }, -- per 10 seconden
    particles = 25,    -- per 5 seconden
}

-- Webpanel: stel in server.cfg een lange geheime token in:
-- set glrp_ac_web_token "GENEREER_EEN_LANGE_WILLEKEURIGE_TOKEN"
Config.WebPanel = {
    enabled = true,
    tokenConvar = 'glrp_ac_web_token',
    title = 'GLRP Shield',
}

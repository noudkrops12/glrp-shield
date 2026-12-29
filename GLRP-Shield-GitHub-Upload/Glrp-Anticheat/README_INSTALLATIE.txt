GLRP SHIELD - ANTICHEAT + WEBPANEL
==================================

INHOUD
- FiveM/ESX anticheat met client- en servercontroles.
- In-game beheer via /ac (alleen ESX owner-groep).
- Webpanel met live spelers, risico-indicatie, bans, logs en detectie-instellingen.
- Webpanel API met Bearer-token authenticatie.

INSTALLATIE
1. Pak de map Glrp-Anticheat uit in je resources-map.
2. Controleer in server.cfg dat ESX gestart is vóór deze resource:
       ensure es_extended
       ensure Glrp-Anticheat
3. Kopieer de regels uit SERVER_CFG_VOORBEELD.txt naar je server.cfg. Dit stelt een eerste login in:
       gebruikersnaam: admin
       wachtwoord: zie SERVER_CFG_VOORBEELD.txt
   Het bestand bevat ook een unieke API-token. Gebruik GEEN setr en deel deze gegevens met niemand. Verander het wachtwoord na de eerste installatie.
4. Pas config.lua aan: servernaam, owner-groep, detecties, verboden items en Discord-webhooks.
5. Herstart de resource/server.
6. In-game beheer: /ac
7. Webpanel: open de HTTP-root van je FiveM-server op poort 30120. Gebruik dit uitsluitend achter een HTTPS reverse proxy (bijv. Caddy/Nginx) en routeer de root van de FXServer HTTP-handler via die proxy. Log in met de gebruikersnaam en het wachtwoord uit SERVER_CFG_VOORBEELD.txt.

WEBPANEL BEVEILIGING - BELANGRIJK
- Zet het webpanel NIET rechtstreeks publiek op HTTP.
- Gebruik een HTTPS reverse proxy (bijv. Caddy of Nginx) en beperk toegang met firewall/VPN/IP-allowlist.
- Houd de token server-side; zet hem nooit in HTML, JavaScript of een publieke website.
- De API vereist Authorization: Bearer <token>. De login controleert gebruikersnaam en wachtwoord server-side; de token wordt pas na succesvolle login aan de browsersessie gegeven.
- Verander de token direct als deze ooit gedeeld of gelekt is.
- Het webpanel biedt momenteel kick, permanente ban, unban en detectie-instellingen.
- De web-API ondersteunt bewust geen screenshots, teleport, bring of freeze.

OPMERKINGEN
- Detecties met mogelijke false positives staan standaard op log; test ze voordat je ze op kick/ban zet.
- Geef je eigen ESX-groep in config.lua de juiste waarde via Config.EigenaarGroep.
- Deze resource gebruikt ESX en vereist een recente FXServer-artifact met Lua 5.4.

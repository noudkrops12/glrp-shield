GLRP SHIELD - RENDER WEBPANEL BACKEND

Deze map is de aparte Node.js-webservice voor Render. Upload de inhoud van deze map naar een map `render-app` in je GitHub-repository.

RENDER-INSTELLINGEN
- Runtime/Language: Node
- Root Directory: render-app
- Build Command: npm install
- Start Command: npm start
- Instance: Free (prima om te testen; gratis services kunnen in slaapstand gaan)

RENDER ENVIRONMENT VARIABLES
- ADMIN_USERNAME = jouw gekozen beheerdersnaam
- ADMIN_PASSWORD = een uniek wachtwoord van minimaal 16 tekens
- FIVEM_API_URL = https://JOUW-BEVEILIGDE-FIVEM-API-HOST
- FIVEM_API_TOKEN = exact dezelfde geheime token als in server.cfg (minimaal 32 tekens)

LET OP: FIVEM_API_URL moet HTTPS gebruiken. Zet hier niet zomaar een http:// server-IP neer: dan zou de geheime token onversleuteld over internet kunnen gaan. Vraag Vib Games of zij een HTTPS-proxy/subdomein voor de server kunnen aanbieden, of richt een beveiligde tunnel in.

FIVEM SERVER.CFG
set glrp_ac_web_token "EEN_LANGE_UNIEKE_GEHEIME_TOKEN"
ensure Glrp-Anticheat

De token moet exact overeenkomen met FIVEM_API_TOKEN in Render. Zet deze token nooit in GitHub of in de browser.

BELANGRIJK
- De browser logt in op Render met ADMIN_USERNAME en ADMIN_PASSWORD.
- De FiveM API-token blijft alleen op Render en wordt server-side gebruikt.
- Sessies staan tijdelijk in het geheugen; bij een Render restart of sleep moet opnieuw worden ingelogd.
- De FiveM SetHttpHandler API moet vanaf Render bereikbaar zijn via HTTPS. De server.lua API gebruikt /api/data en /api/action.
- Test eerst met een testserver en houd detecties die mogelijk false positives geven op 'log'.

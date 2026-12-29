fx_version "cerulean"
game "gta5"
lua54 "yes"
client_script "client.lua"
server_scripts {
    "config.lua",
    "server.lua",
    "webhook.js"
}

ui_page "html/index.html"
files {
    "html/index.html",
    "html/style.css",
    "html/app.js",
    "html/opname.js",
    "web/index.html",
    "web/style.css",
    "web/app.js"
}

dependency "es_extended"

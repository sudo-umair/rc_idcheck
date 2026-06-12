fx_version 'cerulean'
game 'gta5'

name 'rc_idcheck'
description 'Proximity ID check for ESX & QBCore — press Z to show server IDs & names above nearby players, with an admin-configurable settings menu'
author 'sudo-umair'
version '1.0.0'

lua54 'yes'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua'
}

client_scripts {
    'client/main.lua'
}

server_scripts {
    'bridge/server.lua',
    'server/main.lua'
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js'
}

dependencies {
    'ox_lib'
}

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cdr_busking'
author 'Cedar Scripts'
description 'Street busking: play an instrument, hit the rhythm, draw a crowd, earn tips. QBCore / Qbox / ESX. EN / IT / AR. Support: discord.gg/N7MJxzhPAS'
version '1.0.0-beta'
license 'MIT'

dependencies {
    'ox_lib',
}

ox_libs {
    'locale',
}

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/crowd.lua',
    'client/main.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/main.lua',
}

ui_page 'web/index.html'

files {
    'locales/*.json',
    'web/index.html',
    'web/style.css',
    'web/app.js',
}

fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'cdr_busking'
author 'Cedar Scripts'
description 'Street busking: play an instrument, everybody nearby hears the song, draw a crowd, earn tips. QBCore / Qbox / ESX. EN / IT / AR (RTL) / DE / FR / ES / PT-BR / TR / PL / NL. Support: discord.gg/N7MJxzhPAS'
version '1.2.1'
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
    'shared/song.lua',
    'shared/defaults.lua',
}

client_scripts {
    'client/clock.lua',
    'client/hearing.lua',
    'client/crowd.lua',
    'client/main.lua',
}

server_scripts {
    'bridge/server.lua',
    'server/hearing.lua',
    'server/main.lua',
}

ui_page 'web/index.html'

files {
    'locales/*.json',
    'web/index.html',
    'web/js/*.js',
    'web/look/*.js',
    'web/look/*.css',
    'web/look/art/*.webp',
    'web/look/font/*.woff2',
}

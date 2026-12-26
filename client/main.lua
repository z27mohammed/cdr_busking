lib.locale()

local playing = false      -- a song of this player is running
local starting = false     -- the server has been asked
local choosing             -- { name = instrument } while the player picks a style
local round = 0            -- number of the song, so that nothing of an old one reaches into the next
local reported             -- number of the song whose result is with the server
local prop, case
local targetCombo = 0

local uiKeys = {
    'title', 'combo', 'score', 'perfect', 'good', 'miss', 'tips_est', 'quit_hint',
    'get_ready', 'song_over', 'crowd', 'accuracy',
    'choose_title', 'choose_hint', 'choose_quit', 'style_any', 'in_a_row', 'lost_song', 'time_left', 'no_tips',
}
local RIGHT_TO_LEFT = { ar = true, fa = true, he = true, ur = true }

local function language()
    local ok, key = pcall(function() return lib.getLocaleKey() end)
    key = ok and key or GetConvar('ox:locale', 'en')
    return LoadResourceFile(GetCurrentResourceName(), ('locales/%s.json'):format(key)) and key or 'en'
end

local function uiTexts()
    local t, lang = {}, language()
    for i = 1, #uiKeys do t[uiKeys[i]] = locale(uiKeys[i]) end
    for _, style in ipairs(Config.Styles) do t['style_' .. style] = locale('style_' .. style) end
    return { strings = t, lang = lang, rtl = RIGHT_TO_LEFT[lang] or false, accent = Config.AccentColor }
end

local function notify(msg, kind)
    lib.notify({ title = locale('title'), description = msg, type = kind or 'inform' })
end

local function refused(reason, extra)
    if reason == 'cooldown' then notify(locale('cooldown', extra or 0), 'error') else notify(locale(reason or 'error'), 'error') end
end

--- Asks the server. A question that fails or is never answered counts as "no", so it can't lock the player
local function ask(name, ...)
    local answer = table.pack(pcall(lib.callback.await, 'cdr_busking:' .. name, false, ...))
    if answer[1] then return table.unpack(answer, 2, answer.n) end
end

local function remove(entity)
    if entity and DoesEntityExist(entity) then
        SetEntityAsMissionEntity(entity, true, true)
        DeleteEntity(entity)
    end
end

local function cleanup()
    round = round + 1
    remove(prop)
    remove(case)
    prop, case = nil, nil
    ClearPedTasks(cache.ped)
    Crowd.release()
    SetNuiFocus(false, false)
    Page('close')
    playing = false
    Street.Playing(false)
end

--- Ends the song before its time. The street falls silent as soon as the server hears of it.
local function stop(msg, kind)
    cleanup()
    ask('stop')
    notify(msg, kind)
end

--- Something ends the song from outside. After the last note the result is on its way and is all he needs to be told
local function interrupt()
    if reported == round then cleanup() else stop(locale('interrupted'), 'error') end
end

local function spawnCase(mine)
    local model = joaat(Config.Case.model)
    if not IsModelInCdimage(model) then model = joaat(Config.Case.fallback or 'prop_ld_case_01') end
    if not IsModelInCdimage(model) or not pcall(lib.requestModel, model, 5000) then return end
    if round ~= mine then return end
    local pos = GetOffsetFromEntityInWorldCoords(cache.ped, 0.0, Config.Case.forward, -0.98)
    local new = CreateObject(model, pos.x, pos.y, pos.z, true, false, false)
    case = new
    SetEntityHeading(new, GetEntityHeading(cache.ped))
    PlaceObjectOnGroundProperly(new)
    FreezeEntityPosition(new, true)
    SetModelAsNoLongerNeeded(model)
    local tries = 0
    while DoesEntityExist(new) and not NetworkGetEntityIsNetworked(new) and tries < 20 do
        Wait(50)
        tries = tries + 1
    end
    if round == mine and DoesEntityExist(new) then TriggerServerEvent('cdr_busking:registerCase', NetworkGetNetworkIdFromEntity(new)) end
end

local function cantHere()
    return IsPedInAnyVehicle(cache.ped, true) or IsPedSwimming(cache.ped) or IsPedFalling(cache.ped) or IsPedRagdoll(cache.ped) or IsPedDeadOrDying(cache.ped, true)
end

local function closeChoice()
    if not choosing then return end
    choosing = nil
    SetNuiFocus(false, false)
    Page('close')
end

local function hold(inst, animated, model)
    if model then
        local c = GetEntityCoords(cache.ped)
        prop = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
        AttachEntityToEntity(prop, cache.ped, GetPedBoneIndex(cache.ped, inst.bone or 24818),
            inst.offset.x, inst.offset.y, inst.offset.z, inst.rotation.x, inst.rotation.y, inst.rotation.z,
            true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(model)
    end
    if animated then
        TaskPlayAnim(cache.ped, inst.dict, inst.anim, 3.0, 3.0, -1, 49, 0.0, false, false, false)
        RemoveAnimDict(inst.dict)
    end
end

--- Begins a song at once.
---@param name? string instrument
---@param opts? { style?: string, chart?: { t: number, lane: number }[], chords?: { t: number, name: string }[], beat?: number, startAt?: number }
---  chart: fixed notes (ms from the first note, lane 0-3) instead of a song of our own. chords and beat (ms) give it an accompaniment.
---  startAt: when the song begins, in server time (GetGameTimer() on the server), for players who start together.
local function startBusking(name, opts)
    if playing or starting then return end
    closeChoice()
    name = name or Config.DefaultInstrument
    opts = type(opts) == 'table' and opts or {}
    local inst = GetInstrument(name)
    if not inst then return notify(locale('bad_instrument'), 'error') end
    if cantHere() then return notify(locale('cant_here'), 'error') end

    -- everything is loaded before the song begins: its clock runs from the moment the server says yes
    starting = true
    local animated = pcall(lib.requestAnimDict, inst.dict, 5000)
    local model = joaat(inst.prop)
    if not pcall(lib.requestModel, model, 5000) then model = nil end
    local inTime = Street.WaitForClock(5000)
    local ok, wire, extra
    if cantHere() then -- loading takes a moment, and he may have got into a car meanwhile
        wire = 'cant_here'
    elseif inTime then
        ok, wire, extra = ask('start', name, {
            style = opts.style, chart = opts.chart, chords = opts.chords, beat = opts.beat, startAt = opts.startAt,
        })
        if ok and cantHere() then
            ask('stop')
            ok, wire = false, 'cant_here'
        end
    end
    starting = false
    if not ok then
        if animated then RemoveAnimDict(inst.dict) end
        if model then SetModelAsNoLongerNeeded(model) end
        return refused(wire, extra)
    end

    playing = true
    targetCombo = 0
    round = round + 1
    local mine = round
    local data = uiTexts()
    for k, v in pairs(Street.Song(wire)) do data[k] = v end
    data.duration = Config.Song.duration * 1000
    data.keys = Config.Song.keys
    data.tips = { base = Config.Tips.base, perCrowd = Config.Tips.perCrowd, min = Config.Tips.min, max = Config.Tips.max }
    data.volume = nil

    hold(inst, animated, model)
    Crowd.start(GetEntityCoords(cache.ped))
    SetNuiFocus(true, false)
    Street.Playing(true)
    Page('open', data)
    CreateThread(function() spawnCase(mine) end)

    local deadline = GetGameTimer() + math.max(0, wire.start - Clock.Now(GetGameTimer())) + (Config.Song.duration + 25) * 1000
    CreateThread(function()
        while playing and round == mine do
            -- watchdog: the page never reported a finish/quit (UI error) or its answer got lost -> release the player
            if GetGameTimer() > deadline then
                reported = nil
                interrupt()
                break
            elseif IsPedRagdoll(cache.ped) or IsPedDeadOrDying(cache.ped, true) or IsPedInAnyVehicle(cache.ped, false) then
                interrupt()
                break
            end
            Crowd.update(math.floor(targetCombo / Config.Crowd.comboPerPed))
            if animated and not IsEntityPlayingAnim(cache.ped, inst.dict, inst.anim, 3) and pcall(lib.requestAnimDict, inst.dict, 2000) and playing and round == mine then
                TaskPlayAnim(cache.ped, inst.dict, inst.anim, 3.0, 3.0, -1, 49, 0.0, false, false, false)
            end
            Wait(500)
        end
    end)
end

--- Asks for the style first: the way of the command and of the items
local function choose(name)
    if playing or starting or choosing then return end
    name = name or Config.DefaultInstrument
    if not GetInstrument(name) then return notify(locale('bad_instrument'), 'error') end
    if cantHere() then return notify(locale('cant_here'), 'error') end
    if not Config.ChooseStyle or #Config.Styles < 2 or not Street.PageReady() then return startBusking(name) end

    starting = true
    local ok, reason, extra = ask('may', name)
    starting = false
    if not ok then return refused(reason, extra) end

    local mine = { name = name }
    choosing = mine
    local data = uiTexts()
    data.styles = Config.Styles
    SetNuiFocus(true, false)
    Page('choose', data)
    CreateThread(function()
        local stopAt = GetGameTimer() + 60000
        while choosing == mine do
            if cantHere() or GetGameTimer() > stopAt then closeChoice() break end
            Wait(300)
        end
    end)
end

RegisterNUICallback('choose', function(data, cb)
    cb(1)
    if not choosing then return end
    local name = choosing.name
    closeChoice()
    startBusking(name, { style = data.style })
end)

RegisterNUICallback('cancel', function(_, cb)
    cb(1)
    closeChoice()
end)

RegisterNUICallback('combo', function(data, cb)
    targetCombo = tonumber(data.combo) or 0
    cb({ crowd = Crowd.count() })
end)

RegisterNUICallback('lost', function(data, cb)
    cb(1)
    if playing then TriggerServerEvent('cdr_busking:lost', data.lost == true) end
end)

RegisterNUICallback('finish', function(data, cb)
    cb(1)
    if not playing then return end
    local mine = round
    reported = mine
    data.crowd = Crowd.count()
    SetNuiFocus(false, false)
    local ok, tip, acc = ask('finish', data)
    if round == mine then
        Page('result', { ok = ok, tip = tip, accuracy = acc })
        Wait(3500)
        if round == mine then cleanup() end
    end
    if not ok and reported ~= mine then return end -- the watchdog was faster and has told him
    if ok then
        notify(locale('paid', tip, acc), tip > 0 and 'success' or 'inform')
    else
        notify(locale(tip or 'error'), 'error')
    end
end)

RegisterNUICallback('quit', function(_, cb)
    cb(1)
    if playing then stop(locale('stopped')) end
end)

function Street.Reloaded()
    if playing then interrupt() elseif choosing then closeChoice() end
end

RegisterNetEvent('cdr_busking:use', function(name) choose(name) end)

-- Extension API (client)
exports('StartBusking', startBusking)
exports('IsBusking', function() return playing or starting end)

RegisterNetEvent('cdr_busking:playerTip', function(amount)
    if playing then Page('playerTip', { amount = amount }) end
end)

local function sorted(t)
    local names = {}
    for k in pairs(t) do names[#names + 1] = k end
    table.sort(names)
    return table.concat(names, ', ')
end

local function suggest()
    if Config.Command then
        TriggerEvent('chat:addSuggestion', '/' .. Config.Command, locale('cmd_help'), {
            { name = 'instrument', help = sorted(Config.Instruments) },
            { name = 'style', help = table.concat(Config.Styles, ', ') },
        })
    end
    if Config.VolumeCommand then
        TriggerEvent('chat:addSuggestion', '/' .. Config.VolumeCommand, locale('cmd_volume'), { { name = '0-100', help = locale('cmd_volume') } })
    end
end

if Config.Command then
    -- /busk [instrument] [style], in any order
    RegisterCommand(Config.Command, function(_, args)
        local name, style
        for _, word in ipairs(args) do
            word = word:lower()
            if Song.Styles[word] and Song.Styles[word].tunes and not GetInstrument(word) then style = word else name = name or word end
        end
        if style then startBusking(name, { style = style }) else choose(name) end
    end, false)
end
suggest()

-- Tipping other buskers (ox_target)
local caseModels = { Config.Case.model, Config.Case.fallback or 'prop_ld_case_01' }
local function addTarget()
    exports.ox_target:addModel(caseModels, {
        {
            name = 'cdr_busking_tip',
            icon = 'fa-solid fa-coins',
            label = locale('tip_target'),
            distance = Config.PlayerTips.maxDistance,
            canInteract = function(entity)
                local busker = Entity(entity).state.cdrBusker
                return busker ~= nil and busker ~= cache.serverId
            end,
            onSelect = function(data)
                local input = lib.inputDialog(locale('tip_title'), {
                    { type = 'number', label = locale('tip_amount'), min = Config.PlayerTips.min, max = Config.PlayerTips.max, default = math.max(Config.PlayerTips.min, math.min(Config.PlayerTips.max, 10)), required = true },
                })
                if not input or not input[1] then return end
                local ok, reason = lib.callback.await('cdr_busking:tip', false, NetworkGetNetworkIdFromEntity(data.entity), input[1])
                if ok then
                    notify(locale('tipped', input[1]), 'success')
                else
                    notify(locale(reason or 'tip_failed'), 'error')
                end
            end,
        },
    })
end
local targets = Config.PlayerTips.enabled and GetResourceState('ox_target') == 'started'
if targets then addTarget() end

-- A player can change his language in ox_lib's own menu
AddEventHandler('ox_lib:setLocale', function()
    Wait(0) -- ox_lib loads the texts in a handler of its own
    suggest()
    if targets then
        exports.ox_target:removeModel(caseModels, 'cdr_busking_tip')
        addTarget()
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if playing then cleanup() elseif choosing then closeChoice() end
end)

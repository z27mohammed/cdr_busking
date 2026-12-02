lib.locale()

local playing = false
local prop, case
local targetCombo = 0
local lang = GetConvar('ox:locale', 'en')

local uiKeys = {
    'title', 'combo', 'score', 'perfect', 'good', 'miss', 'tips_est', 'quit_hint',
    'get_ready', 'song_over', 'crowd', 'accuracy',
}

local function uiStrings()
    local t = {}
    for i = 1, #uiKeys do t[uiKeys[i]] = locale(uiKeys[i]) end
    return t
end

local function notify(msg, kind)
    lib.notify({ title = locale('title'), description = msg, type = kind or 'inform' })
end

local function cleanup()
    if prop and DoesEntityExist(prop) then DeleteEntity(prop) end
    if case and DoesEntityExist(case) then
        SetEntityAsMissionEntity(case, true, true)
        DeleteEntity(case)
    end
    prop, case = nil, nil
    ClearPedTasks(cache.ped)
    Crowd.release()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    playing = false
end

local function spawnCase()
    local model = joaat(Config.Case.model)
    if not IsModelInCdimage(model) then model = joaat(Config.Case.fallback or 'prop_ld_case_01') end
    if not IsModelInCdimage(model) then return end
    lib.requestModel(model, 5000)
    local pos = GetOffsetFromEntityInWorldCoords(cache.ped, 0.0, Config.Case.forward, -0.98)
    case = CreateObject(model, pos.x, pos.y, pos.z, true, false, false)
    SetEntityHeading(case, GetEntityHeading(cache.ped))
    PlaceObjectOnGroundProperly(case)
    FreezeEntityPosition(case, true)
    SetModelAsNoLongerNeeded(model)
    local tries = 0
    while not NetworkGetEntityIsNetworked(case) and tries < 20 do
        Wait(50); tries += 1
    end
    TriggerServerEvent('cdr_busking:registerCase', NetworkGetNetworkIdFromEntity(case))
end

local function getInstrument(name)
    local inst = Config.Instruments[name]
    if inst then return inst end
    local extra = GlobalState.cdrBuskingInstruments
    return extra and extra[name]
end

---@param opts? { chart?: { t: number, lane: number }[] }  chart: fixed notes (ms from song start, lane 0-3) instead of a random one
local function startBusking(name, opts)
    if playing then return end
    name = name or Config.DefaultInstrument
    local inst = getInstrument(name)
    if not inst then
        notify(locale('bad_instrument'), 'error')
        return
    end
    if IsPedInAnyVehicle(cache.ped, true) or IsPedSwimming(cache.ped) or IsPedFalling(cache.ped) then
        notify(locale('cant_here'), 'error')
        return
    end

    local ok, seedOrReason, extra = lib.callback.await('cdr_busking:start', false, name)
    if not ok then
        if seedOrReason == 'cooldown' then
            notify(locale('cooldown', extra or 0), 'error')
        else
            notify(locale(seedOrReason or 'error'), 'error')
        end
        return
    end

    playing = true
    targetCombo = 0

    lib.requestAnimDict(inst.dict, 5000)
    local model = joaat(inst.prop)
    lib.requestModel(model, 5000)
    local c = GetEntityCoords(cache.ped)
    prop = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
    AttachEntityToEntity(prop, cache.ped, GetPedBoneIndex(cache.ped, inst.bone),
        inst.offset.x, inst.offset.y, inst.offset.z, inst.rotation.x, inst.rotation.y, inst.rotation.z,
        true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
    TaskPlayAnim(cache.ped, inst.dict, inst.anim, 3.0, 3.0, -1, 49, 0.0, false, false, false)
    RemoveAnimDict(inst.dict)

    spawnCase()
    Crowd.start(GetEntityCoords(cache.ped))

    SetNuiFocus(true, false)
    SendNUIMessage({
        action = 'open',
        seed = seedOrReason,
        chart = type(opts) == 'table' and type(opts.chart) == 'table' and opts.chart or nil,
        song = Config.Song,
        notes = inst.notes,
        wave = inst.wave,
        accent = Config.AccentColor,
        rtl = lang == 'ar',
        lang = lang,
        strings = uiStrings(),
        tipBase = Config.Tips.base,
    })

    local deadline = GetGameTimer() + (Config.Song.duration + 25) * 1000
    CreateThread(function()
        while playing do
            -- watchdog: the NUI never reported a finish/quit (UI error) -> release the player
            if GetGameTimer() > deadline then
                lib.callback.await('cdr_busking:stop', false)
                cleanup()
                notify(locale('interrupted'), 'error')
                break
            end
            Crowd.update(math.floor(targetCombo / Config.Crowd.comboPerPed))
            if not IsEntityPlayingAnim(cache.ped, inst.dict, inst.anim, 3) and not IsPedRagdoll(cache.ped) then
                lib.requestAnimDict(inst.dict, 2000)
                TaskPlayAnim(cache.ped, inst.dict, inst.anim, 3.0, 3.0, -1, 49, 0.0, false, false, false)
            end
            if IsPedRagdoll(cache.ped) or IsPedDeadOrDying(cache.ped, true) then
                lib.callback.await('cdr_busking:stop', false)
                cleanup()
                notify(locale('interrupted'), 'error')
                break
            end
            Wait(500)
        end
    end)
end

RegisterNUICallback('combo', function(data, cb)
    targetCombo = tonumber(data.combo) or 0
    cb({ crowd = Crowd.count() })
end)

RegisterNUICallback('finish', function(data, cb)
    cb(1)
    if not playing then return end
    data.crowd = Crowd.count()
    SetNuiFocus(false, false)
    local ok, tip, acc = lib.callback.await('cdr_busking:finish', false, data)
    SendNUIMessage({ action = 'result', ok = ok, tip = tip, accuracy = acc })
    Wait(3500)
    cleanup()
    if ok then
        notify(locale('paid', tip, acc), tip > 0 and 'success' or 'inform')
    else
        notify(locale(tip or 'error'), 'error')
    end
end)

RegisterNUICallback('quit', function(_, cb)
    cb(1)
    if not playing then return end
    lib.callback.await('cdr_busking:stop', false)
    cleanup()
    notify(locale('stopped'))
end)

RegisterNetEvent('cdr_busking:use', function(name) startBusking(name) end)

-- Extension API (client)
exports('StartBusking', startBusking)
exports('IsBusking', function() return playing end)

RegisterNetEvent('cdr_busking:playerTip', function(amount)
    if playing then SendNUIMessage({ action = 'playerTip', amount = amount }) end
end)

if Config.Command then
    RegisterCommand(Config.Command, function(_, args) startBusking(args[1]) end, false)
    TriggerEvent('chat:addSuggestion', '/' .. Config.Command, locale('cmd_help'), {
        { name = 'instrument', help = table.concat((function()
            local names = {}
            for k in pairs(Config.Instruments) do names[#names + 1] = k end
            return names
        end)(), ', ') },
    })
end

-- Tipping other buskers (ox_target)
if Config.PlayerTips.enabled and GetResourceState('ox_target') == 'started' then
    exports.ox_target:addModel({ Config.Case.model, Config.Case.fallback }, {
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
                    { type = 'number', label = locale('tip_amount'), min = Config.PlayerTips.min, max = Config.PlayerTips.max, default = 10, required = true },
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

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and playing then cleanup() end
end)

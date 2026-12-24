lib.locale()

---@type table<number, { instrument: string, started: number, coords: vector3, caseNet?: number, notes: number }>
local sessions = {}
local lastSong = {}

-- Extension API state (see README "For developers")
local extraInstruments = {}   -- name -> def, added at runtime by other resources
local startChecks = {}        -- { res, fn }
local tipModifiers = {}       -- { res, fn }

local function getInstrument(name)
    return Config.Instruments[name] or extraInstruments[name]
end

local function inNoBuskZone(coords)
    for i = 1, #Config.NoBuskZones do
        local z = Config.NoBuskZones[i]
        if #(coords - z.coords) <= z.radius then return true end
    end
    return false
end

local function notify(src, msg, kind)
    TriggerClientEvent('ox_lib:notify', src, { title = locale('title'), description = msg, type = kind or 'inform' })
end

local function clearSession(src)
    local s = sessions[src]
    if not s then return end
    if s.caseNet then
        local ent = NetworkGetEntityFromNetworkId(s.caseNet)
        if ent ~= 0 and DoesEntityExist(ent) then
            Entity(ent).state:set('cdrBusker', nil, true)
            DeleteEntity(ent)
        end
    end
    sessions[src] = nil
    Player(src).state:set('cdrBusking', nil, true)
end

-- Whole number from a client. NaN and infinity count as 0: NaN passes every < and > check.
local function whole(v)
    v = tonumber(v) or 0
    if v ~= v or v == math.huge or v == -math.huge then return 0 end
    return math.floor(v)
end

-- The case is deleted when the song ends, so nothing else may be registered as one
local function isCase(ent)
    local model = GetEntityModel(ent) & 0xffffffff
    return model == joaat(Config.Case.model) & 0xffffffff
        or model == joaat(Config.Case.fallback or 'prop_ld_case_01') & 0xffffffff
end

-- Upper bound of notes a chart can contain (2 notes per beat max)
local function maxNotes()
    return math.ceil(Config.Song.duration * Config.Song.bpm / 60 * 2)
end

lib.callback.register('cdr_busking:start', function(src, instrument)
    if not getInstrument(instrument) then return false, 'bad_instrument' end
    local now = os.time()
    if sessions[src] then
        -- self-heal: a client that never reported back (NUI crash, lost callback) must not block busking forever
        if now - sessions[src].started < Config.Song.duration + 30 then return false, 'already' end
        clearSession(src)
    end

    local left = (lastSong[src] or 0) + Config.Cooldown - now
    if left > 0 then return false, 'cooldown', left end

    local ped = GetPlayerPed(src)
    if ped == 0 then return false, 'error' end
    local coords = GetEntityCoords(ped)
    if inNoBuskZone(coords) then return false, 'zone' end

    for i = 1, #startChecks do
        local ok, allowed, reason = pcall(startChecks[i].fn, src, instrument, coords)
        if ok and allowed == false then return false, reason or 'error' end
    end

    sessions[src] = { instrument = instrument, started = now, coords = coords }
    Player(src).state:set('cdrBusking', instrument, true)
    TriggerEvent('cdr_busking:songStarted', src, instrument, coords)
    return true, math.random(1, 2147483646)
end)

-- The client reports the case the moment it exists for him; it can reach the server a little later
local function waitForEntity(netId)
    for _ = 1, 20 do
        local ent = NetworkGetEntityFromNetworkId(netId)
        if ent ~= 0 and DoesEntityExist(ent) then return ent end
        Wait(100)
    end
end

-- Client spawned the case; server owns the tipping link
RegisterNetEvent('cdr_busking:registerCase', function(netId)
    local src = source
    local s = sessions[src]
    if not s or s.caseNet or s.caseWait or type(netId) ~= 'number' then return end
    s.caseWait = true
    local ent = waitForEntity(netId)
    s.caseWait = nil
    if not ent or sessions[src] ~= s then return end   -- never came, or the song is over
    if #(GetEntityCoords(ent) - s.coords) > 3.0 then return end
    if not isCase(ent) or Entity(ent).state.cdrBusker then return end   -- a case, and not someone else's
    s.caseNet = netId
    Entity(ent).state:set('cdrBusker', src, true)
end)

lib.callback.register('cdr_busking:finish', function(src, result)
    local s = sessions[src]
    if not s then return false end

    local elapsed = os.time() - s.started
    local ped = GetPlayerPed(src)
    local moved = ped ~= 0 and #(GetEntityCoords(ped) - s.coords) or 999.0
    clearSession(src)
    lastSong[src] = os.time()

    if type(result) ~= 'table' then return false end
    if elapsed < Config.Song.duration - 2 then return false, 'early' end
    if moved > Config.MaxMoveDistance then return false, 'moved' end

    local perfect = whole(result.perfect)
    local good = whole(result.good)
    local miss = whole(result.miss)
    local crowd = whole(result.crowd)
    local total = perfect + good + miss
    if perfect < 0 or good < 0 or miss < 0 or total == 0 or total > maxNotes() then return false, 'invalid' end
    crowd = math.max(0, math.min(crowd, Config.Crowd.max))

    local accuracy = (perfect + good * 0.5) / total
    local tip = Config.Tips.base * accuracy * accuracy * (1 + crowd * Config.Tips.perCrowd)
    local info = { instrument = s.instrument, accuracy = accuracy, crowd = crowd, perfect = perfect, good = good, miss = miss, coords = s.coords }
    for i = 1, #tipModifiers do
        local ok, newTip = pcall(tipModifiers[i].fn, src, tip, info)
        if ok and tonumber(newTip) then tip = tonumber(newTip) end
    end
    tip = math.floor(math.max(Config.Tips.min, math.min(Config.Tips.max, tip)))

    if tip > 0 then
        Bridge.AddMoney(src, Config.Tips.account, tip)
    end
    info.tip = tip
    TriggerEvent('cdr_busking:songFinished', src, info)
    return true, tip, math.floor(accuracy * 100)
end)

lib.callback.register('cdr_busking:stop', function(src)
    if sessions[src] then
        clearSession(src)
        lastSong[src] = os.time()
    end
    return true
end)

lib.callback.register('cdr_busking:tip', function(src, caseNet, amount)
    if not Config.PlayerTips.enabled then return false end
    amount = whole(amount)
    if amount < Config.PlayerTips.min or amount > Config.PlayerTips.max then return false, 'amount' end

    local ent = NetworkGetEntityFromNetworkId(caseNet or 0)
    if ent == 0 or not DoesEntityExist(ent) then return false end
    local busker = Entity(ent).state.cdrBusker
    if not busker or busker == src then return false end
    local s = sessions[busker]
    if not s or s.caseNet ~= caseNet then return false end

    local ped = GetPlayerPed(src)
    if ped == 0 or #(GetEntityCoords(ped) - GetEntityCoords(ent)) > Config.PlayerTips.maxDistance then return false end

    if not Bridge.RemoveMoney(src, 'cash', amount) then return false, 'broke' end
    Bridge.AddMoney(busker, 'cash', amount)
    notify(busker, locale('got_tip', amount), 'success')
    TriggerClientEvent('cdr_busking:playerTip', busker, amount)
    return true
end)

AddEventHandler('playerDropped', function()
    clearSession(source)
    lastSong[source] = nil
end)

local function dropFromResource(list, res)
    for i = #list, 1, -1 do
        if list[i].res == res then table.remove(list, i) end
    end
end

local function publishInstruments()
    GlobalState:set('cdrBuskingInstruments', extraInstruments, true)
end

local registeredItems = {}
local function registerItem(name, inst)
    if not Config.UseItems or not inst.item or registeredItems[inst.item] then return end
    registeredItems[inst.item] = true
    Bridge.RegisterUsableItem(inst.item, function(src)
        TriggerClientEvent('cdr_busking:use', src, name)
    end)
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then
        dropFromResource(startChecks, res)
        dropFromResource(tipModifiers, res)
        local changed = false
        for name, def in pairs(extraInstruments) do
            if def.resource == res then extraInstruments[name] = nil; changed = true end
        end
        if changed then publishInstruments() end
        return
    end
    for src in pairs(sessions) do clearSession(src) end
    GlobalState:set('cdrBuskingInstruments', nil, true)
end)

for name, inst in pairs(Config.Instruments) do registerItem(name, inst) end
publishInstruments()

---------------------------------------------------------------------------
-- Extension API (server). Other resources: exports.cdr_busking:<Name>(...)
---------------------------------------------------------------------------

local function vecTable(v, default)
    if not v then return default end
    return { x = v.x or v[1] or 0.0, y = v.y or v[2] or 0.0, z = v.z or v[3] or 0.0 }
end

--- Add an instrument at runtime. def = same fields as Config.Instruments entries.
exports('RegisterInstrument', function(name, def)
    if type(name) ~= 'string' or type(def) ~= 'table' or Config.Instruments[name] then return false end
    if not def.dict or not def.anim or not def.prop then return false end
    local inst = {
        item = def.item, dict = def.dict, anim = def.anim, prop = def.prop, bone = def.bone or 24818,
        offset = vecTable(def.offset, { x = 0.0, y = 0.0, z = 0.0 }),
        rotation = vecTable(def.rotation, { x = 0.0, y = 0.0, z = 0.0 }),
        notes = def.notes, wave = def.wave, resource = GetInvokingResource(),
    }
    extraInstruments[name] = inst
    registerItem(name, inst)
    publishInstruments()
    return true
end)

--- fn(src, instrument, coords) -> false, 'message' to block a song (licences, zones, jobs...)
exports('AddStartCheck', function(fn)
    startChecks[#startChecks + 1] = { res = GetInvokingResource(), fn = fn }
end)

--- fn(src, tip, info) -> new tip. info = { instrument, accuracy, crowd, perfect, good, miss, coords }.
--- The result is still clamped to Config.Tips.min/max.
exports('AddTipModifier', function(fn)
    tipModifiers[#tipModifiers + 1] = { res = GetInvokingResource(), fn = fn }
end)

exports('IsBusking', function(src) return sessions[src] ~= nil end)

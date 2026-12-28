lib.locale()

---@type table<number, { instrument: string, started: number, start: number, notes: number, coords: vector3, caseNet?: number }>
local sessions = {}
local lastSong = {}
local gone = {}      -- src -> how many players with this id have left. FiveM for GTAV Enhanced gives the id to the next player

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

--- over: the song was played to its end. Returns what was heard and seen of it on the street
local function clearSession(src, over)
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
    return Hearing.End(src, over == true)
end
Hearing.Expired = clearSession

--- A whole number between 0 and a million, or nil. Everything a player's game sends goes through here: 0/0 would pass every comparison.
local function whole(v)
    v = type(v) == 'number' and v == v and v >= 0 and v <= 1000000 and math.floor(v) or nil
    return v
end

-- Upper bound of notes a chart from another script can contain (2 notes per beat). Such charts have a tempo of their own, so a slower Config.Song does not lower it
local function maxNotes()
    return math.ceil(Config.Song.duration * math.max(104, tonumber(Config.Song.bpm) or 104) / 60 * 2)
end

--- What will be played: a chart from another script, checked, or a song of our own from a seed. nil = can't be played
local function chooseSong(opts)
    opts = type(opts) == 'table' and opts or {}
    local style = type(opts.style) == 'string' and Song.Styles[opts.style] and opts.style or nil
    if opts.chart ~= nil then
        local chart = Song.Clean(opts.chart, Config.Song.duration, maxNotes())
        if not chart then return end
        local wire = { chart = chart, style = style }
        if opts.chords ~= nil then
            wire.chords = Song.CleanChords(opts.chords, opts.beat, Config.Song.duration)
            if not wire.chords then return end
            wire.beat = opts.beat
        end
        return wire
    end
    if not style or not Song.Styles[style].tunes then style = Config.Styles[math.random(#Config.Styles)] end
    return { seed = math.random(1, 2147483646), style = style }
end

--- The reasons of this script not to let somebody play here and now
local function refuse(src, instrument)
    if type(instrument) ~= 'string' or not getInstrument(instrument) then return 'bad_instrument' end
    local now = os.time()
    if sessions[src] then
        -- self-heal: a client that never reported back (NUI crash, lost callback) must not block busking forever
        if now - sessions[src].started < Config.Song.duration + 30 then return 'already' end
        clearSession(src)
    end
    local left = (lastSong[src] or 0) + Config.Cooldown - now
    if left > 0 then return 'cooldown', left end
    local ped = GetPlayerPed(src)
    if ped == 0 then return 'error' end
    if inNoBuskZone(GetEntityCoords(ped)) then return 'zone' end
end

-- Asked before the player chooses a style, so that nobody chooses for nothing. Checks of other scripts are only asked at the start, once.
lib.callback.register('cdr_busking:may', function(src, instrument)
    local reason, extra = refuse(src, instrument)
    return not reason, reason, extra
end)

lib.callback.register('cdr_busking:start', function(src, instrument, opts)
    local reason, extra = refuse(src, instrument)
    if reason then return false, reason, extra end
    local wire = chooseSong(opts)
    if not wire then return false, 'invalid' end
    local coords, was = GetEntityCoords(GetPlayerPed(src)), gone[src]

    for i = 1, #startChecks do
        local ok, allowed, why = pcall(startChecks[i].fn, src, instrument, coords)
        if ok and allowed == false then return false, why or 'error' end
    end
    if sessions[src] or gone[src] ~= was then return false, 'already' end -- a check of another script may have waited

    wire.instrument = instrument
    sessions[src] = { instrument = instrument, started = os.time(), coords = coords, notes = #Song.Make(wire, Song.Options).lead }
    sessions[src].start = Hearing.Begin(src, wire, coords, type(opts) == 'table' and opts.startAt or nil)
    Player(src).state:set('cdrBusking', instrument, true)
    TriggerEvent('cdr_busking:songStarted', src, instrument, coords)
    return true, wire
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
    if not s or s.caseNet or s.caseWait or not whole(netId) then return end
    s.caseWait = true
    local ent = waitForEntity(netId)
    s.caseWait = nil
    if not ent or sessions[src] ~= s then return end   -- never came, or the song is over
    if #(GetEntityCoords(ent) - s.coords) > 3.0 then return end
    -- the case is deleted when the song ends, so it has to be one
    local model = GetEntityModel(ent) & 0xffffffff
    if model ~= joaat(Config.Case.model) & 0xffffffff and model ~= joaat(Config.Case.fallback or 'prop_ld_case_01') & 0xffffffff then return end
    if Entity(ent).state.cdrBusker then return end   -- it already belongs to someone
    s.caseNet = netId
    Entity(ent).state:set('cdrBusker', src, true)
end)

-- Three misses in a row: the busker has lost the song. Two hits in a row: he has found it again. Only this is told to those who listen.
RegisterNetEvent('cdr_busking:lost', function(lost)
    if sessions[source] and type(lost) == 'boolean' then Hearing.Lost(source, lost) end
end)

lib.callback.register('cdr_busking:finish', function(src, result)
    local s = sessions[src]
    if not s then return false end

    local played = GetGameTimer() - s.start
    if played < 0 then played = (os.time() - s.started) * 1000 end -- the timer of the server begins again after 24 days
    local ped = GetPlayerPed(src)
    local moved = ped ~= 0 and #(GetEntityCoords(ped) - s.coords) or 999.0
    local early = played < Config.Song.duration * 1000 - 2000
    local seen = clearSession(src, not early)
    lastSong[src] = os.time()

    if type(result) ~= 'table' then return false end
    if early then return false, 'early' end
    if moved > Config.MaxMoveDistance or seen and seen.moved then return false, 'moved' end

    local perfect, good, miss, crowd = whole(result.perfect), whole(result.good), whole(result.miss), whole(result.crowd) or 0
    if not perfect or not good or not miss then return false, 'invalid' end
    local total = perfect + good + miss
    if total ~= s.notes or seen and miss < seen.falls * 3 then return false, 'invalid' end -- every note of the song was hit or missed
    crowd = math.max(0, math.min(crowd, Config.Crowd.max))

    local accuracy = (perfect + good * 0.5) / total
    local tip = Config.Tips.base * accuracy * accuracy * (1 + crowd * Config.Tips.perCrowd)
    local was = gone[src]
    local info = { instrument = s.instrument, accuracy = accuracy, crowd = crowd, perfect = perfect, good = good, miss = miss, coords = s.coords }
    for i = 1, #tipModifiers do
        local ok, newTip = pcall(tipModifiers[i].fn, src, tip, info)
        if ok and tonumber(newTip) then tip = tonumber(newTip) end
    end
    if gone[src] ~= was then return false end -- a modifier has waited and the player has left: not to the next one with his id
    tip = math.floor(math.max(Config.Tips.min, math.min(Config.Tips.max, tip)))

    -- the framework can refuse the money (or there is none): then the player is not told he got it
    if tip > 0 and not Bridge.AddMoney(src, Config.Tips.account, tip) then tip = 0 end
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
    if not Config.PlayerTips.enabled or not whole(caseNet) then return false end
    amount = whole(tonumber(amount)) or 0
    if amount <= 0 or amount < Config.PlayerTips.min or amount > Config.PlayerTips.max then return false, 'amount' end

    local ent = NetworkGetEntityFromNetworkId(caseNet)
    if ent == 0 or not DoesEntityExist(ent) then return false end
    local busker = Entity(ent).state.cdrBusker
    if not busker or busker == src then return false end
    local s = sessions[busker]
    if not s or s.caseNet ~= caseNet then return false end

    local ped = GetPlayerPed(src)
    if ped == 0 or #(GetEntityCoords(ped) - GetEntityCoords(ent)) > Config.PlayerTips.maxDistance then return false end

    if not Bridge.RemoveMoney(src, 'cash', amount) then return false, 'broke' end
    if not Bridge.AddMoney(busker, 'cash', amount) then
        Bridge.AddMoney(src, 'cash', amount)   -- the busker could not take it: back to the giver
        return false
    end
    notify(busker, locale('got_tip', amount), 'success')
    TriggerClientEvent('cdr_busking:playerTip', busker, amount)
    return true
end)

AddEventHandler('playerDropped', function()
    clearSession(source)
    lastSong[source] = nil
    gone[source] = (gone[source] or 0) + 1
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

local VOICES = { guitar = true, electric = true, bass = true, drums = true }
local PRO = { bass = 'bass', bongos = 'drums' } -- Busking Pro up to 1.1.2 knows no voices yet

--- Add an instrument at runtime. def = same fields as Config.Instruments entries.
exports('RegisterInstrument', function(name, def)
    if type(name) ~= 'string' or type(def) ~= 'table' or Config.Instruments[name] then return false end
    if not def.dict or not def.anim or not def.prop then return false end
    local inst = {
        item = def.item, dict = def.dict, anim = def.anim, prop = def.prop, bone = def.bone or 24818,
        offset = vecTable(def.offset, { x = 0.0, y = 0.0, z = 0.0 }),
        rotation = vecTable(def.rotation, { x = 0.0, y = 0.0, z = 0.0 }),
        notes = def.notes, wave = def.wave, voice = VOICES[def.voice] and def.voice or nil, resource = GetInvokingResource(),
    }
    if inst.resource == 'cdr_busking_pro' and not inst.voice then inst.voice = PRO[name] end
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

if Config.UpdateCheck then
    -- one line in the console when there is a newer version; asks github.com, nothing else is sent
    CreateThread(function() pcall(lib.versionCheck, 'z27mohammed/cdr_busking') end)
end

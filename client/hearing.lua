-- What this player hears. A song arrives as one number (the seed) and is worked out here; the page plays it on the sound card's clock.
Street = {}

-- The page ---------------------------------------------------------------------------------------------------------
local pageReady, waiting = false, {}

--- Sends a message to the page. Until the page has loaded, messages wait in line.
function Page(action, data)
    if data == nil then data = true end
    if pageReady then SendNUIMessage({ action = action, data = data }) else waiting[#waiting + 1] = { action, data } end
end

function Street.PageReady() return pageReady end

RegisterNUICallback('ready', function(_, cb)
    cb(1)
    local again = pageReady -- the game can load all pages a second time
    pageReady = true
    for _, m in ipairs(waiting) do SendNUIMessage({ action = m[1], data = m[2] }) end
    waiting = {}
    Street.Fresh()
    if again then CreateThread(Street.Reloaded) end
    TriggerServerEvent('cdr_busking:ready') -- only now can a song be sent to this player
end)

-- The clock: how far this game's timer is from the server's -----------------------------------------------------------
local measured, measuring, turn = nil, false, 0

RegisterNetEvent('cdr_busking:pong', function(sent, server)
    Clock.Sample(sent, server, GetGameTimer())
end)

--- Five questions to the server when somebody begins to play or to hear, the best answer counts. Good for a minute.
function Street.Measure()
    if measuring or measured and GetGameTimer() - measured < 60000 then return end
    measuring = true
    CreateThread(function()
        Clock.Begin()
        for _ = 1, 5 do
            TriggerServerEvent('cdr_busking:ping', GetGameTimer())
            Wait(200)
        end
        Wait(800)
        if Clock.Finish(false) > 0 then turn = turn + 1 end -- the page glides over to it
        if Clock.ready then measured = GetGameTimer() end
        measuring = false
    end)
end

--- Waits for the first answer. false: none came
function Street.WaitForClock(ms)
    Street.Measure()
    local stop = GetGameTimer() + ms
    while not Clock.ready do
        if GetGameTimer() > stop then return false end
        if not measuring then Street.Measure() end
        Wait(25)
    end
    return true
end

RegisterNUICallback('clock', function(_, cb)
    cb({ at = Clock.ready and Clock.Now(GetGameTimer()) or false, turn = turn })
end)

-- Instruments ----------------------------------------------------------------------------------------------------------
function GetInstrument(name)
    if type(name) ~= 'string' then return end
    local extra = GlobalState.cdrBuskingInstruments
    return Config.Instruments[name] or extra and extra[name] or nil
end

--- What the page needs to play a song: { start, voice, score }
function Street.Song(wire)
    local inst = GetInstrument(wire.instrument) or GetInstrument(Config.DefaultInstrument) or {}
    return { start = wire.start, voice = inst.voice or inst.wave or 'triangle', score = Song.Score(Song.Make(wire, Song.Options), inst) }
end

-- Loudness -------------------------------------------------------------------------------------------------------------
local own = math.max(0, math.min(100, tonumber(GetResourceKvpString('volume')) or 100))
local sentVolume

local function volume()
    local v = math.max(0.0, math.min(1.0, Config.Hearing.volume)) * own / 100 * (IsPauseMenuActive() and 0.35 or 1.0)
    if v ~= sentVolume then
        sentVolume = v
        Page('volume', v)
    end
end

-- The buskers around him -------------------------------------------------------------------------------------------------
local heard = {}        -- busker -> { coords, lost, sent = { gain, side, far } or nil, on = the page has it }
local playing = false   -- this player is a busker himself
local placing = false

--- Loud next to the busker, half at 5 m, silent at the edge. side: -1 left, 1 right of where the camera looks. far: 0 to 1
local function ear(from, here, look)
    local dx, dy = from.x - here.x, from.y - here.y
    local d = #(from - here)
    local part = math.min(1.0, d / Config.Hearing.range)
    local gain = 3.0 / (3.0 + math.max(0.0, d - 2.0)) * (1.0 - part ^ 3)
    local flat = math.sqrt(dx * dx + dy * dy)
    local side = flat > 0.1 and (dx * math.cos(look) + dy * math.sin(look)) / flat * math.min(1.0, flat / 4.0) * 0.8 or 0.0
    return gain, side, part
end

local function place()
    if placing then return end
    placing = true
    CreateThread(function()
        while playing or next(heard) do
            local here, look, list = GetEntityCoords(cache.ped), math.rad(GetGameplayCamRot(2).z), {}
            for id, song in pairs(heard) do
                if song.on then
                    local player = GetPlayerFromServerId(id)
                    local ped = player ~= -1 and GetPlayerPed(player) or 0
                    if ped ~= 0 then song.coords = GetEntityCoords(ped) end
                    local gain, side, far = ear(song.coords, here, look)
                    local s = song.sent
                    if not s or math.abs(gain - s[1]) > 0.01 or math.abs(side - s[2]) > 0.04 or math.abs(far - s[3]) > 0.04 or gain == 0.0 and s[1] > 0.0 then
                        song.sent = { gain, side, far }
                        list[#list + 1] = { id, gain, side, far }
                    end
                end
            end
            if #list > 0 then Page('place', list) end
            volume()
            Wait(125)
        end
        placing = false
    end)
end

--- A page that has just loaded knows nothing: the songs come again from the server, the volume from here
function Street.Fresh()
    heard, sentVolume = {}, nil
    volume()
end

--- The player begins or ends a song of his own
function Street.Playing(on)
    playing = on
    if on then
        volume()
        place()
    end
end

RegisterNetEvent('cdr_busking:hear', function(id, wire, coords, lost)
    local song = { coords = coords, lost = lost }
    heard[id] = song
    CreateThread(function()
        local data = Street.Song(wire)
        while not Street.WaitForClock(5000) do
            if heard[id] ~= song then return end
        end
        if heard[id] ~= song then return end -- he has gone on, or the song has ended meanwhile
        data.id, data.lost = id, song.lost
        song.on = true
        volume()
        Page('hear', data)
        place()
    end)
end)

RegisterNetEvent('cdr_busking:unhear', function(id, over)
    local song = heard[id]
    heard[id] = nil
    if song and song.on then Page('unhear', { id = id, over = over }) end
end)

RegisterNetEvent('cdr_busking:lost', function(id, lost)
    local song = heard[id]
    if not song then return end
    song.lost = lost
    if song.on then Page('lost', { id = id, lost = lost }) end
end)

if Config.VolumeCommand then
    RegisterCommand(Config.VolumeCommand, function(_, args)
        local new = tonumber(args[1])
        if new then
            own = math.floor(math.max(0, math.min(100, new)) + 0.5)
            SetResourceKvp('volume', tostring(own))
            volume()
        end
        lib.notify({ title = locale('title'), description = new and locale('volume_set', own) or locale('volume_now', own, '/' .. Config.VolumeCommand), type = 'inform' })
    end, false)
end

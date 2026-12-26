-- Who hears which busker. Looks once a second, and only while somebody plays. A song is sent once, single notes never.
Hearing = {}

local EDGE = 4.0        -- metres: who hears a busker loses him only this far beyond the range, so nobody flickers at the edge
local MOST = 8          -- songs a player hears at the same time, however large a band is
local TOGETHER = 3000   -- ms: who starts the same chart next to somebody within this time plays with him
local HOLD = 300        -- ms between two messages "he has lost the song / found it again"

local songs = {}        -- busker -> { wire, key, coords, start, band, lost, said, told, falls, moved, hearers = { [player] = true } }
local ears = {}         -- player whose page is loaded -> { [busker] = true }
local looking = false

--- The players of one band have the same number here
local function size(band)
    local n = 0
    for _, song in pairs(songs) do if song.band == band then n = n + 1 end end
    return n
end

--- When a song begins, in server time. wish: a moment another script asks for.
--- Players who start the same chart side by side are a band and get one common start, so all parts sound together.
function Hearing.Begin(src, wire, coords, wish)
    local now = GetGameTimer()
    wish = type(wish) == 'number' and wish == wish and wish > now - TOGETHER and wish < now + 15000 and math.floor(wish) or nil
    local start, band, key = math.max(now, wish or now), src, nil
    if wire.chart then
        key = {}
        for i, n in ipairs(wire.chart) do key[i] = n.t * 4 + n.lane end
        key = table.concat(key, ' ')
        for _, song in pairs(songs) do
            if song.key == key and #(coords - song.coords) < 15.0 and math.abs(song.start - (wish or now)) <= TOGETHER and size(song.band) < MOST then
                start, band = song.start, song.band
                break
            end
        end
    end
    wire.start = start
    songs[src] = { wire = wire, key = key, coords = coords, start = start, band = band, lost = false, said = false, told = now - HOLD, falls = 0, hearers = {} }
    Hearing.Look()
    return start
end

local function tell(id, song)
    song.said, song.told = song.lost, GetGameTimer()
    for player in pairs(song.hearers) do TriggerClientEvent('cdr_busking:lost', player, id, song.lost) end
end

--- The busker has lost the song, or found it again. Too many changes at once wait for the next look.
function Hearing.Lost(id, lost)
    local song = songs[id]
    if not song or song.lost == lost then return end
    song.lost = lost
    if lost then song.falls = song.falls + 1 end
    if math.abs(GetGameTimer() - song.told) >= HOLD then tell(id, song) end
end

--- over: he played to the end, so the last chord may ring out. Returns what the look-out has seen: { moved, falls }
function Hearing.End(id, over)
    local song = songs[id]
    if not song then return end
    songs[id] = nil
    for player in pairs(song.hearers) do
        if ears[player] then ears[player][id] = nil end
        TriggerClientEvent('cdr_busking:unhear', player, id, over)
    end
    return song
end

function Hearing.Of(id) return songs[id] end

local function closest(a, b) return a.far < b.far or a.far == b.far and a.id < b.id end

local function look()
    -- a game that never reported the end must not keep a place for ever. First collected, then ended: ending changes the list
    local over = {}
    for id, song in pairs(songs) do
        if GetGameTimer() - song.start > Config.Song.duration * 1000 + 30000 then over[#over + 1] = id end
    end
    for _, id in ipairs(over) do Hearing.Expired(id) end

    local places = {}
    for id, song in pairs(songs) do
        local ped = GetPlayerPed(id)
        if ped ~= 0 then
            local here = GetEntityCoords(ped)
            if #(here - song.coords) > Config.MaxMoveDistance then song.moved = true end
            places[#places + 1] = { id = id, band = song.band, coords = here, bucket = GetPlayerRoutingBucket(id) }
        end
        if song.lost ~= song.said then tell(id, song) end
    end
    if not Config.Hearing.enabled then return end

    for player, heard in pairs(ears) do
        local near, now, bands, count, total = {}, {}, {}, 0, 0
        local ped = GetPlayerPed(player)
        if ped ~= 0 then
            local here, bucket = GetEntityCoords(ped), GetPlayerRoutingBucket(player)
            for _, p in ipairs(places) do
                if p.id ~= player and p.bucket == bucket then
                    local far = #(here - p.coords) - (heard[p.id] and EDGE or 0.0)
                    if far <= Config.Hearing.range then near[#near + 1] = { id = p.id, band = p.band, far = far } end
                end
            end
            table.sort(near, closest)
        end
        if songs[player] then bands[songs[player].band] = true end -- his own band always
        for _, n in ipairs(near) do
            if not bands[n.band] and count < Config.Hearing.max then bands[n.band], count = true, count + 1 end
            if bands[n.band] and total < MOST then now[n.id], total = true, total + 1 end
        end
        for id in pairs(heard) do
            if not now[id] then
                heard[id] = nil
                if songs[id] then songs[id].hearers[player] = nil end
                TriggerClientEvent('cdr_busking:unhear', player, id, false)
            end
        end
        for id in pairs(now) do
            if not heard[id] then
                local song = songs[id]
                heard[id], song.hearers[player] = true, true
                TriggerClientEvent('cdr_busking:hear', player, id, song.wire, song.coords, song.said)
            end
        end
    end
end

function Hearing.Look()
    if looking then return end
    looking = true
    CreateThread(function()
        while next(songs) do
            look()
            Wait(1000)
        end
        looking = false
        if next(songs) then Hearing.Look() end
    end)
end

local function forget(player)
    for id in pairs(ears[player] or {}) do
        if songs[id] then songs[id].hearers[player] = nil end
    end
    ears[player] = nil
end

--- The page of a player is loaded: from now on he can hear something. What was sent to him earlier is lost, so it is sent again.
RegisterNetEvent('cdr_busking:ready', function()
    forget(source)
    ears[source] = {}
end)

-- The clock: a few questions when somebody begins to play or to hear, nothing in between
local asked = {}
RegisterNetEvent('cdr_busking:ping', function(sent)
    local src, now = source, GetGameTimer()
    local a = asked[src]
    if type(sent) ~= 'number' then return end
    if not a or math.abs(now - a.at) > 5000 then a = { at = now, count = 0 } asked[src] = a end
    a.count = a.count + 1
    if a.count <= 20 then TriggerClientEvent('cdr_busking:pong', src, sent, now) end
end)

AddEventHandler('playerDropped', function()
    forget(source)
    asked[source] = nil
end)

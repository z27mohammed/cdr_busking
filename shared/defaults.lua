-- What config.lua does not say is filled in here, so a config file of an older version keeps working.
local DEFAULTS = {
    Command = 'busk', VolumeCommand = 'buskvolume', UseItems = true, UpdateCheck = true, AccentColor = '#e8b04b',
    Styles = { 'ballad', 'folk', 'rumba' }, ChooseStyle = true, DefaultInstrument = 'guitar', Instruments = {},
    Hearing = { enabled = true, range = 30.0, volume = 0.8, max = 3 },
    Case = { model = 'sf_prop_sf_guitar_case_01a', fallback = 'prop_ld_case_01', forward = 0.9 },
    Song = { duration = 45, keys = { 'D', 'F', 'J', 'K' } },
    Tips = { base = 120, perCrowd = 0.08, min = 0, max = 450, account = 'cash' },
    Crowd = { enabled = true, max = 8, radius = 25.0, ring = 3.2, comboPerPed = 6 },
    PlayerTips = { enabled = true, min = 1, max = 500, maxDistance = 3.0 },
    Cooldown = 120, MaxMoveDistance = 5.0, NoBuskZones = {},
}

local function fill(config, defaults, name)
    for key, default in pairs(defaults) do
        local value = config[key]
        if value == false and type(default) == 'table' and default.enabled ~= nil then value = { enabled = false } config[key] = value end -- "Crowd = false" is clear enough
        local wrong = value ~= nil and type(value) ~= type(default) and not (value == false and type(default) == 'string') -- false = no command
        if value == nil or wrong then
            if wrong and IsDuplicityVersion() then
                print(('[cdr_busking] config.lua: %s.%s should be a %s, the default is used'):format(name, key, type(default)))
            end
            config[key] = default
        elseif type(default) == 'table' and default[1] == nil then
            fill(value, default, name .. '.' .. key)
        end
    end
end
fill(Config, DEFAULTS, 'Config')

local function within(value, low, high) return math.max(low, math.min(high, tonumber(value) or low)) end

-- 1.0 had one tempo and one density for everything. Now every style brings its own, and the old values mean "faster" or "fewer notes" than it says there.
local song = Config.Song
song.speed = within(song.speed or (tonumber(song.bpm) or 104) / 104, 0.5, 2.0)
song.notes = within(song.notes or (tonumber(song.density) or 0.55) / 0.55, 0.3, 1.8)
song.duration = within(song.duration, 8, 600)
if #song.keys ~= 4 then song.keys = DEFAULTS.Song.keys end

for name, voice in pairs({ guitar = 'guitar', electric = 'electric' }) do
    local inst = Config.Instruments[name]
    if inst and inst.voice == nil then inst.voice = voice end
end

local offered, seen = {}, {}
for _, name in ipairs(Config.Styles or {}) do
    if seen[name] then -- named twice
    elseif Song.Styles[name] and Song.Styles[name].tunes then offered[#offered + 1], seen[name] = name, true
    elseif IsDuplicityVersion() then print(('[cdr_busking] config.lua: Config.Styles has no style called "%s"'):format(tostring(name))) end
end
Config.Styles = #offered > 0 and offered or DEFAULTS.Styles

--- What Song.Make needs to know, the same on the server and for every player
Song.Options = { duration = song.duration, tempo = song.speed, density = song.notes }

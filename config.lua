Config = {}

-- Language comes from ox_lib: `setr ox:locale "en"` in server.cfg. There are "en", "it", "ar", "de", "fr", "es", "pt-br", "tr", "pl", "nl".

Config.Command = 'busk'           -- /busk [instrument]  (set false to disable the command)
Config.VolumeCommand = 'buskvolume'   -- /buskvolume 0-100: every player sets how loud he hears buskers (false = no command)
Config.UseItems = true            -- register usable items (see README for ox_inventory item snippet)
Config.AccentColor = '#e8b04b'    -- UI accent colour
Config.UpdateCheck = true         -- one line in the server console when a newer version is on GitHub

Config.Instruments = {
    guitar = {
        item = 'busking_guitar',
        dict = 'amb@world_human_musician@guitar@male@idle_a',
        anim = 'idle_b',
        prop = 'prop_acc_guitar_01',
        bone = 24818,
        offset = vec3(-0.1, 0.31, 0.1),
        rotation = vec3(0.0, 20.0, 150.0),
        notes = { 196.0, 246.94, 293.66, 392.0 },  -- lane pitches in Hz (G major-ish), used by the UI synth
        wave = 'triangle',
    },
    electric = {
        item = 'busking_electric',
        dict = 'amb@world_human_musician@guitar@male@idle_a',
        anim = 'idle_b',
        prop = 'prop_el_guitar_01',     -- or 'prop_el_guitar_03' (different colour)
        bone = 24818,
        offset = vec3(-0.1, 0.31, 0.1),
        rotation = vec3(0.0, 20.0, 150.0),
        notes = { 164.81, 220.0, 246.94, 329.63 },
        wave = 'sawtooth',
    },
}
Config.DefaultInstrument = 'guitar'

-- Players near a busker hear the song too
Config.Hearing = {
    enabled = true,
    range = 30.0,         -- metres
    volume = 0.8,         -- 0..1, for everybody; players set their own with the volume command
    max = 3,              -- how many buskers (or bands) one player hears at the same time
}

-- Every song is written new in one of these styles
Config.Styles = { 'ballad', 'folk', 'rumba' }
Config.ChooseStyle = true          -- ask the player for the style before he plays (false = a random one)

-- Open case on the ground in front of the busker (other players tip into it via ox_target)
Config.Case = {
    model = 'sf_prop_sf_guitar_case_01a',   -- needs game build 2545+ (The Contract); falls back below
    fallback = 'prop_ld_case_01',
    forward = 0.9,   -- metres in front of the player
}

Config.Song = {
    duration = 45,        -- seconds
    speed = 1.0,          -- 0.5..2, faster or slower than the style is written
    notes = 1.0,          -- 0.3..1.8, fewer or more notes to hit
    keys = { 'D', 'F', 'J', 'K' },
}

Config.Tips = {
    base = 120,           -- payout for a perfect song with no crowd
    perCrowd = 0.08,      -- +8% per NPC watching at the end
    min = 0,
    max = 450,
    account = 'cash',     -- 'cash' or 'bank'
}

Config.Crowd = {
    enabled = true,
    max = 8,
    radius = 25.0,        -- search radius for ambient peds
    ring = 3.2,           -- distance they stand from the busker
    comboPerPed = 6,      -- 1 extra watcher every N combo
}

Config.PlayerTips = {
    enabled = true,       -- needs ox_target
    min = 1,
    max = 500,
    maxDistance = 3.0,
}

Config.Cooldown = 120          -- seconds between songs, per player
Config.MaxMoveDistance = 5.0   -- busker must stay put during the song

-- No-busking zones (police stations, hospitals...)
Config.NoBuskZones = {
    { coords = vec3(441.0, -982.0, 30.7), radius = 60.0 },   -- Mission Row PD
    { coords = vec3(298.0, -584.0, 43.3), radius = 60.0 },   -- Pillbox Hill Medical
}

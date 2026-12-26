-- Songs. Tempo, bars, chords, melody and accompaniment are worked out from one number (the seed). The server and every
-- player run this same file, so all of them get the same song and no note ever has to be sent.
-- Only whole numbers decide something in here: the result is the same on every machine. No natives.
Song = {}

Song.LEAD = 3000          -- ms before the first note: time to find the keys, with four soft taps that give the tempo
local LAST = 2000         -- the last chord falls this many ms before the end and rings out
local TAIL = 1500         -- charts from other scripts: notes in the last 1.5 s of the song are left out

local floor, max, min, abs = math.floor, math.max, math.min, math.abs

--- Dice that fall the same everywhere (mulberry32). roll(n) = 1 to n
local function dice(seed)
    local a = seed & 0xffffffff
    return function(n)
        a = (a + 0x6d2b79f5) & 0xffffffff
        local t = ((a ~ (a >> 15)) * (a | 1)) & 0xffffffff
        t = (t ~ (t + ((t ~ (t >> 7)) * (t | 61)))) & 0xffffffff
        return (t ~ (t >> 14)) % n + 1
    end
end

-- Chords ----------------------------------------------------------------------------------------------------------

local KINDS = {
    [''] = { 0, 4, 7 }, m = { 0, 3, 7 }, ['7'] = { 0, 4, 7, 10 }, m7 = { 0, 3, 7, 10 }, maj7 = { 0, 4, 7, 11 },
    sus4 = { 0, 5, 7 }, sus2 = { 0, 2, 7 }, dim = { 0, 3, 6 },
}
local LETTERS = { C = 0, D = 2, E = 4, F = 5, G = 7, A = 9, B = 11 }
local NAMES = { [0] = 'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B' }

--- 'F#m7' -> { root = 6, tones = { 0, 3, 7, 10 }, name = 'F#m7' }. shift: semitones up. nil if it is no chord we know
function Song.Chord(name, shift)
    if type(name) ~= 'string' then return end
    local letter, sign, kind = name:match('^([A-G])([#b]?)(%w*)$')
    if not letter or not KINDS[kind] then return end
    local root = (LETTERS[letter] + (sign == '#' and 1 or sign == 'b' and -1 or 0) + (shift or 0)) % 12
    return { root = root, tones = KINDS[kind], name = shift and shift ~= 0 and NAMES[root] .. kind or name }
end

-- Styles ----------------------------------------------------------------------------------------------------------
-- Chords are written in C major or A minor and moved to one of the `keys` (semitones).
--   tunes   { the phrase that comes back, two others, two bars before the last chord }
--   weights how likely a note is on each eighth of a bar, in percent: strong beats carry more
--   back    the accompaniment of one bar, one sign per step, several lines sound together:
--             strings  b root in the bass, f fifth in the bass, 1-4 single strings, D d strum down (loud, soft), u strum up, x damped strum
--             drums    O low, o high, S slap, t light tap
Song.Styles = {
    ballad = {
        bpm = 72, keys = { -5, -3, 0, 2 }, weights = { 100, 14, 78, 26, 96, 14, 70, 28 },
        tunes = {
            { 'Am F C G', { 'F G C E7', 'Dm7 F C E7' }, 'Dm7 E7' },
            { 'C G Am F', { 'F G Am G', 'Dm7 F C G' }, 'F G' },
            { 'C Em F G', { 'Am Em F G', 'F Fm C G' }, 'F Fm' },
            { 'Am Em F G', { 'F C F E7', 'Dm7 G C E7' }, 'F E7' },
        },
        back = { strings = { 'b...f...', '.234.343' }, bass = { 'b..bf...' }, drums = { 'O..to.t.' }, plain = { 'b.......', '2...3...' } },
    },
    folk = {
        bpm = 104, keys = { -5, -3, 0, 2 }, weights = { 100, 26, 72, 44, 94, 30, 76, 46 },
        tunes = {
            { 'C F C G', { 'F C D7 G', 'Am F C G' }, 'F G' },
            { 'C Am F G', { 'F C F G', 'Am Em F G' }, 'F G' },
            { 'C G F G', { 'Am F C G', 'F C Am G' }, 'F G' },
            { 'C C F G', { 'Am Em F G', 'F G C G' }, 'F G' },
        },
        back = { strings = { 'b.d.f.du' }, bass = { 'b...f..f' }, drums = { 'OtoSOtot' }, plain = { 'b...f...', '..2...3.' } },
    },
    rumba = {
        bpm = 126, keys = { -5, -3, 0, 2 }, weights = { 100, 30, 46, 98, 40, 42, 98, 50 },
        tunes = {
            { 'Am G F E', { 'Dm Am F E7', 'Dm G C E7' }, 'F E7' },
            { 'Am Dm F E7', { 'C G F E7', 'Dm Am F E' }, 'Dm E7' },
            { 'Am F G E7', { 'Dm G C E7', 'F G Am E7' }, 'F E7' },
            { 'Am G Am E7', { 'Dm Am Dm E7', 'F G F E7' }, 'Dm E7' },
        },
        back = { strings = { 'DxuDxuDu', 'b..b..f.' }, bass = { 'b..b..f.' }, drums = { 'Ot.Sot.S' }, plain = { 'b..2..3.' } },
    },
    -- only to accompany the charts of other scripts
    tarantella = { back = { strings = { 'b.dd.uf.dd.u' }, bass = { 'b..f..b..f..' }, drums = { 'O.tS.tO.tSot' }, plain = { 'b..2..3..2..' } } },
    maqsum = { back = { strings = { 'bd.db.d.' }, bass = { 'b...f.f.' }, drums = { 'OStSOtSt' }, plain = { 'b...3...' } } },
}
Song.List = { 'ballad', 'folk', 'rumba' } -- those that can write a song of their own

--- The order of the phrases: the first one comes back, and it is also the last one
local ORDER = { 1, 1, 2, 1, 3, 1, 2, 1 }
local function form(count)
    local out = {}
    for i = 1, count do out[i] = i == count and 1 or count == 3 and i == 2 and 2 or ORDER[(i - 1) % #ORDER + 1] end
    return out
end

--- Four bars of melody: which eighths carry a note and in which lane. The third bar repeats the first, the fourth comes to rest.
local function phrase(roll, weights, density)
    local bars, lane, up = {}, roll(4) - 1, roll(2) == 1
    local last, times = nil, 0
    local function bar(calm)
        local out = {}
        for step = 0, 7 do
            local chance = weights[step + 1] * density // 100
            if calm then chance = step > 4 and 0 or step == 4 and 100 or step % 2 == 0 and max(chance, 60) or chance // 2 end
            if roll(100) <= chance or step == 0 and #out == 0 and roll(100) <= 85 then
                local r = roll(100)
                if r > 16 then -- mostly to the next lane, sometimes over one, and it likes to keep its direction
                    if roll(100) <= 34 then up = not up end
                    if lane == 3 then up = false elseif lane == 0 then up = true end
                    lane = min(3, max(0, lane + (up and 1 or -1) * (r > 80 and 2 or 1)))
                end
                times = lane == last and times + 1 or 1
                if times > 2 then lane, times = lane == 3 and 2 or lane + 1, 1 end
                last = lane
                out[#out + 1] = { step, lane }
            end
        end
        if #out < 2 then out = { { 0, lane }, { 4, (lane + 1) % 4 } } end
        return out
    end
    bars[1], bars[2] = bar(), bar()
    bars[3] = {}
    for i, n in ipairs(bars[1]) do bars[3][i] = { n[1], n[2] } end
    local tail = bars[3][#bars[3]]
    local before = bars[3][#bars[3] - 1]
    tail[2] = (tail[2] + roll(3)) % 4 -- the same again, with another last note
    if before and before[2] == tail[2] then tail[2] = (tail[2] + 1) % 4 end
    lane, last, times = tail[2], tail[2], 1
    bars[4] = bar(true)
    -- where the repeat begins the same lane could come three times: the note before it moves
    local a, b, c, d = bars[2][#bars[2] - 1], bars[2][#bars[2]], bars[3][1], bars[3][2]
    if b[2] == c[2] and (a and a[2] == b[2] or d and d[2] == b[2]) then
        b[2] = (b[2] + 1) % 4
        if a and a[2] == b[2] then b[2] = (b[2] + 1) % 4 end
    end
    return bars
end

local function split(text) local t = {} for word in text:gmatch('%S+') do t[#t + 1] = word end return t end

--- A song from a seed. o = { duration (s), tempo (1 = as written), density (1 = as written) }
--- Returns { beat, first, last, lead = { { t, lane, chord } }, bars = { { t, chord, len } }, home }, all times in ms from the start.
local function compose(seed, name, o)
    local style = Song.Styles[name]
    local pick, notes = dice(seed), dice(seed ~ 0x5bd1e995)
    local shift, tune = style.keys[pick(#style.keys)], style.tunes[pick(#style.tunes)]
    local first, last = Song.LEAD, floor(o.duration * 1000) - LAST
    -- An even number of bars; the tempo gives way a little, so that the last chord falls on the end of the song
    local room = max(1000, last - first)
    local count = max(2, floor(room * style.bpm * o.tempo / 480000 + 0.5) * 2)
    local bar = room / count
    local other = pick(2)
    local chords = { split(tune[1]), split(tune[2][other]), split(tune[2][3 - other]) }
    local density = floor(o.density * 100 + 0.5)
    local tunes = {}
    for i = 1, 3 do tunes[i] = phrase(notes, style.weights, density) end

    local song = { style = name, beat = bar / 4, first = first, last = last, lead = {}, bars = {} }
    local function add(index, chordName, melody)
        local t0, chord = first + index * bar, Song.Chord(chordName, shift)
        song.bars[#song.bars + 1] = { t = floor(t0 + 0.5), chord = chord, len = bar }
        for _, n in ipairs(melody) do song.lead[#song.lead + 1] = { t = floor(t0 + n[1] * bar / 8 + 0.5), lane = n[2], chord = chord } end
    end
    local order = form(count // 4)
    for p, which in ipairs(order) do
        for b = 1, 4 do add((p - 1) * 4 + b - 1, chords[which][b], tunes[which][b]) end
    end
    if count % 4 == 2 then -- the last two bars once more, over chords that lead to the end
        local way = split(tune[3])
        for b = 1, 2 do add(count - 3 + b, way[b], tunes[1][b + 2]) end
    end
    song.home = Song.Chord(chords[1][1], shift)
    song.lead[#song.lead + 1] = { t = last, lane = 0, chord = song.home }
    return song
end

-- Charts from other scripts ------------------------------------------------------------------------------------------

local function number(v) return type(v) == 'number' and v == v and v > -1e7 and v < 1e7 end

--- Checks what another script or a player's game sends. chart = { { t = ms from the first note, lane = 0-3 }, ... }.
--- Notes outside the song are left out, as before, and do not count towards most. Returns a clean, sorted copy, or nil if it can't be played.
function Song.Clean(chart, duration, most)
    if type(chart) ~= 'table' then return end
    local out, count, free = {}, 0, {}
    for _, n in pairs(chart) do
        count = count + 1
        if count > max(most, 1000) or type(n) ~= 'table' then return end
        local t, lane = tonumber(n.t), tonumber(n.lane)
        if t and lane and number(t) and number(lane) then
            t, lane = floor(t + 0.5), floor(lane)
            if t >= -2500 and t < duration * 1000 - TAIL - Song.LEAD and lane >= 0 and lane <= 3 then out[#out + 1] = { t = t, lane = lane } end
        end
    end
    if #out == 0 or #out > most then return end
    table.sort(out, function(a, b) return a.t < b.t or a.t == b.t and a.lane < b.lane end)
    for _, n in ipairs(out) do
        if free[n.lane] and n.t - free[n.lane] < 60 then return end -- nobody can play that, and nobody should have to hear it
        free[n.lane] = n.t
    end
    return out
end

--- chords = { { t = ms from the first note, name = 'Am' }, ... }, beat = ms. Returns a clean copy, or nil
function Song.CleanChords(chords, beat, duration)
    if type(chords) ~= 'table' or not number(beat) or beat < 200 or beat > 2000 then return end
    local out = {}
    for _, c in ipairs(chords) do
        if #out >= 200 or type(c) ~= 'table' or not number(c.t) or not Song.Chord(c.name) then return end
        if c.t >= 0 and c.t < duration * 1000 then out[#out + 1] = { t = floor(c.t + 0.5), name = c.name } end
    end
    table.sort(out, function(a, b) return a.t < b.t end)
    if out[1] and out[1].t == 0 then return out end
end

local function arrange(spec, o)
    local song = { style = spec.style, beat = spec.beat, first = Song.LEAD, lead = {}, bars = {}, last = 0 }
    for i, c in ipairs(spec.chords or {}) do
        song.bars[i] = { t = Song.LEAD + c.t, chord = Song.Chord(c.name) }
        if i > 1 then song.bars[i - 1].len = song.bars[i].t - song.bars[i - 1].t end
    end
    local at = 0
    for i, n in ipairs(spec.chart) do
        local t = Song.LEAD + n.t
        while song.bars[at + 1] and song.bars[at + 1].t <= t + 20 do at = at + 1 end
        song.lead[i] = { t = t, lane = n.lane, chord = song.bars[max(1, at)] and song.bars[max(1, at)].chord }
        song.last = t
    end
    local final = song.bars[#song.bars]
    if final and #song.bars > 1 and final.t == song.last then -- a chord on the last note: it rings out
        song.home, song.bars[#song.bars] = final.chord, nil
    elseif final then final.len = max(song.beat * 4, song.last - final.t + 1) end
    return song
end

--- spec = { seed, style } or { chart, chords, beat, style } (both cleaned). o: see compose
function Song.Make(spec, o)
    if spec.chart then return arrange(spec, o) end
    return compose(spec.seed, Song.Styles[spec.style] and Song.Styles[spec.style].tunes and spec.style or 'folk', o)
end

-- Pitches ------------------------------------------------------------------------------------------------------------

local function midi(hz) return 69 + 12 * math.log(hz / 440, 2) end
local function hertz(m) return 440 * 2 ^ ((m - 69) / 12) end
local function inChord(m, chord)
    local step = (m - chord.root) % 12
    for _, tone in ipairs(chord.tones) do if tone == step then return true end end
    return false
end

--- The four lanes in a chord: four of its notes, low to high, as close as possible to the instrument's own four notes
local function lanes(chord, own)
    local best = { [0] = { cost = 0 } } -- for each lane the cheapest way to get there, by note
    local ways = { { cost = 0, top = -1 } }
    for i = 1, 4 do
        local next_ = {}
        for m = floor(own[1]) - 9, floor(own[4]) + 10 do
            if inChord(m, chord) then
                for _, w in ipairs(ways) do
                    if w.top < m then
                        local cost = w.cost + abs(m - own[i])
                        local old = next_[m]
                        if not old or cost < old.cost then next_[m] = { cost = cost, top = m, from = w } end
                    end
                end
            end
        end
        ways = {}
        for m = floor(own[1]) - 9, floor(own[4]) + 10 do if next_[m] then ways[#ways + 1] = next_[m] end end
    end
    local w = ways[1]
    for _, x in ipairs(ways) do if x.cost < w.cost then w = x end end
    local out = {}
    for i = 4, 1, -1 do out[i] = w.top w = w.from end
    return out
end
Song.Lanes = lanes

--- Root and fifth in the bass, and up to four strings above them
local function grip(chord, low, top)
    local root = low + (chord.root - low) % 12
    local fifth = root + 7 <= low + 13 and root + 7 or root - 5 >= low and root - 5 or root + 7
    if chord.tones[3] == 6 then fifth = root end
    local strings = {}
    for m = root + 3, top do if #strings < 4 and inChord(m, chord) then strings[#strings + 1] = m end end
    if #strings == 0 then strings[1] = root + 12 end
    return { root = root, fifth = fifth, strings = strings }
end

local FAMILY = { guitar = 'strings', electric = 'strings', bass = 'bass', drums = 'drums' }
local LOW = { strings = 40, bass = 28, plain = 48 } -- the lowest note of the accompaniment: E2, E1, C3

--- What the page plays. inst = { voice, wave, notes }.
--- lead = { { t, lane, hz, loud, len } }, back = { { t, sound, hz, loud, len, core } }. core = still there when the player has lost the song.
--- Sounds: s string, x damped string, O o S t drums.
function Song.Score(song, inst)
    local family = FAMILY[inst.voice] or 'plain'
    local own = {}
    for i = 1, 4 do own[i] = midi(max(20, min(4000, tonumber(inst.notes and inst.notes[i]) or ({ 196.0, 246.94, 293.66, 392.0 })[i]))) end
    table.sort(own)
    local lead, back, cache, grips = {}, {}, {}, {}
    for i, n in ipairs(song.lead) do
        local hz
        if family == 'drums' or not n.chord then hz = hertz(own[n.lane + 1])
        else cache[n.chord.name] = cache[n.chord.name] or lanes(n.chord, own) hz = hertz(cache[n.chord.name][n.lane + 1]) end
        local after = song.lead[i + 1]
        local strong = (n.t - song.first) % (song.beat or 500) < 12
        lead[i] = { n.t, n.lane, floor(hz * 100 + 0.5) / 100, strong and 100 or 86, after and min(1600, max(260, after.t - n.t + 140)) or 2600 }
    end
    local function add(t, sound, m, loud, len, core)
        if loud > 0 then back[#back + 1] = { floor(t + 0.5), sound, m and floor(hertz(m) * 100 + 0.5) / 100 or 0, loud, floor(len), core and 1 or 0 } end
    end
    local style = Song.Styles[song.style]
    if style and song.bars[1] then
        local lines = style.back[family]
        local low, top = LOW[family] or 40, floor(own[1]) + 7
        if family == 'bass' then top = 45 end
        local spread = 11 -- ms between two strings of a strum
        local skin = { O = own[1], o = own[2], t = own[3], S = own[4] }
        local function play(sign, t, g, len, strong)
            local extra = strong and 8 or 0
            local deep = family == 'bass' and 26 or 0 -- a bass has nothing but its root to accompany with
            if sign == 'b' then add(t, 's', g.root, 62 + extra + deep, len, strong)
            elseif sign == 'f' then add(t, 's', g.fifth, 56 + extra + deep, len)
            elseif sign == 'D' or sign == 'd' then for i, m in ipairs(g.strings) do add(t + (i - 1) * spread, 's', m, (sign == 'D' and 42 or 38) + (i == #g.strings and 4 or 0), len, strong and i < 3) end
            elseif sign == 'u' then for i = #g.strings, max(1, #g.strings - 2), -1 do add(t + (#g.strings - i) * spread, 's', g.strings[i], 30, len) end
            elseif sign == 'x' then add(t, 'x', g.root + 12, 34, 90)
            elseif sign == 'O' or sign == 'o' or sign == 'S' or sign == 't' then add(t, sign, skin[sign], ({ O = 88, o = 66, S = 56, t = 38 })[sign] + extra, 400, strong)
            elseif sign:match('%d') then local m = g.strings[tonumber(sign)] or g.strings[#g.strings] add(t, 's', m, 42, len, strong) end
        end
        -- four taps that give the tempo
        for i = 4, 1, -1 do
            local t = song.first - i * song.beat
            if t >= 350 then if family == 'drums' then add(t, 't', skin.t, 44, 200) else add(t, 'x', 52, 40, 90) end end
        end
        for _, bar in ipairs(song.bars) do
            grips[bar.chord.name] = grips[bar.chord.name] or grip(bar.chord, low, top)
            local g = grips[bar.chord.name]
            for _, line in ipairs(lines) do
                local step = song.beat * (style.beats or 4) / #line
                local from = bar.t
                local i = 0
                while i * step < bar.len - step / 2 do
                    local k = i % #line + 1
                    local sign = line:sub(k, k)
                    if sign ~= '.' then
                        local gap = 1
                        while gap < #line and line:sub((k - 1 + gap) % #line + 1, (k - 1 + gap) % #line + 1) == '.' do gap = gap + 1 end
                        play(sign, from + i * step, g, min(gap * step + 120, 1800), k == 1)
                    end
                    i = i + 1
                end
            end
        end
        if song.home then -- the last chord, slowly over all strings
            local g = grip(song.home, low, top)
            if family == 'drums' then add(song.last, 'O', skin.O, 84, 900, true) add(song.last, 'S', skin.S, 50, 400)
            else
                add(song.last, 's', g.root, 74, 2600, true)
                if family ~= 'bass' then for i, m in ipairs(g.strings) do add(song.last + i * 26, 's', m, 50, 2600, true) end end
            end
        end
        table.sort(back, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end if a[3] ~= b[3] then return a[3] < b[3] end return a[2] < b[2] end)
    end
    return { lead = lead, back = back, beat = song.beat }
end

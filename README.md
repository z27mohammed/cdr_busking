# cdr_busking: free FiveM street busking script for Qbox, QBCore and ESX
> **Version 1.1: everybody near a busker hears the song.** Your old `config.lua` keeps working, see [Update](#update-from-10).

Grab a guitar, find a busy corner and play. Hit the notes in a rhythm minigame, draw a crowd of passers-by and earn tips. Everybody on the street hears you, and other players can tip you too.

<p><img src=".github/media/minigame.jpg" width="49%" alt="Rhythm minigame: coins slide down four strings into an open guitar case"> <img src=".github/media/minigame-arabic.jpg" width="49%" alt="Rhythm minigame, Arabic, right to left"></p>

*UI renders: English and Arabic.*

**Want bands, six hand-made songs and player levels?** That is Busking Pro, the paid add-on for this script: [play a song in your browser](https://z27mohammed.github.io/cedar-demos/busking/).

- **Frameworks:** Qbox, QBCore, ESX (auto-detected)
- **Languages:** English, Italiano, العربية (full RTL layout), Deutsch, Français, Español, Português (Brasil), Türkçe, Polski, Nederlands; works with any keyboard layout. German, French, Spanish, Brazilian Portuguese, Turkish, Polish and Dutch are new. Better wording? Tell us on [Discord](https://discord.gg/N7MJxzhPAS)
- **Dependencies:** [ox_lib](https://github.com/overextended/ox_lib) · optional [ox_target](https://github.com/overextended/ox_target) for player tips
- **License:** MIT, free

## Features
- **The street hears you:** players nearby hear the song in time, from your direction, quieter with distance. Whoever arrives later hears it from the right place. If you lose the song, they hear that too, until you find it again
- **A new song every time,** in three styles: ballad, folk and rumba, with chords, an accompaniment and an ending. No audio files, no known melodies
- 4-lane rhythm minigame (D F J K) with perfect, good and miss; every note you hit belongs to the chord
- Played over an open guitar case: coins slide down four strings, what you catch piles up, your listeners stand behind the case, and the light around it shows how far the song has got
- Ambient NPCs stop, gather and cheer as your combo grows; a bigger crowd means bigger tips
- Open case on the ground; other players tip you through ox_target
- The server works out the payout and checks the length of the song, your movement, the number of notes and the cooldown
- No-busking zones (police station, hospital...), all configurable
- Each player sets how loud buskers are for him: `/buskvolume 0-100`

## Commands
| Command | What it does |
|---|---|
| `/busk` | asks for the style, then plays |
| `/busk guitar rumba` | instrument and style at once, in any order |
| `/buskvolume 50` | volume of the buskers around you, saved for each player |

The instruments also work as usable items.

## Install
**[Download cdr_busking.zip](https://github.com/z27mohammed/cdr_busking/releases/latest/download/cdr_busking.zip)** and unpack it.

1. Drop `cdr_busking` in your resources and `ensure cdr_busking` **after** your framework, ox_lib and ox_target.
2. Language: `setr ox:locale "en"` (or `it`, `ar`, `de`, `fr`, `es`, `pt-br`, `tr`, `pl`, `nl`) in server.cfg.
3. (Optional) items: copy `images/*.png` to `ox_inventory/web/images/` and add to ox_inventory `data/items.lua`:
```lua
['busking_guitar'] = { label = 'Acoustic Guitar', weight = 2500, stack = false, close = true },
['busking_electric'] = { label = 'Electric Guitar', weight = 3000, stack = false, close = true },
```
QBCore / qb-inventory: add to `qb-core/shared/items.lua`:
```lua
busking_guitar = { name = 'busking_guitar', label = 'Acoustic Guitar', weight = 2500, type = 'item', image = 'busking_guitar.png', unique = true, useable = true, shouldClose = true, description = 'Play for tips' },
busking_electric = { name = 'busking_electric', label = 'Electric Guitar', weight = 3000, type = 'item', image = 'busking_electric.png', unique = true, useable = true, shouldClose = true, description = 'Play for tips' },
```
ESX default inventory: insert both names into the `items` table (`INSERT INTO items (name, label, weight) VALUES ('busking_guitar','Acoustic Guitar',3),('busking_electric','Electric Guitar',3);`).

## Update from 1.0
1. Replace the whole folder. Keep your `config.lua` if you changed it: everything new has a default.
2. If you edited files in `locales/`, start from the new ones; they have more texts. Keep language files you added yourself: texts they don't have yet appear in English.
3. `Song.bpm` and `Song.density` still count: 104 and 0.55 mean "as written", more is faster or fuller. The new names are `Song.speed` and `Song.notes`.

Busking Pro 1.1.2 and add-ons written for 1.0 work without a change.

## FiveM for GTAV Enhanced
The server side starts and passes our self-tests on FiveM for GTAV Enhanced (server build 182) with Qbox. The part that runs on the player's PC has not been tried there yet. Qbox needs ox_inventory 2.48.3 or newer there.

## Config
| Setting | What it does |
|---|---|
| `Command`, `VolumeCommand` | names of the two commands, `false` = no command |
| `UseItems` | instruments as usable items |
| `AccentColor` | accent colour of the interface |
| `UpdateCheck` | one line in the server console when a newer version is on GitHub. Only github.com is asked, nothing else is sent |
| `Instruments`, `DefaultInstrument` | animation, prop, offsets, item and the four notes of each instrument |
| `Hearing` | `enabled`, `range` in metres, `volume` 0 to 1, `max` buskers or bands one player hears at a time |
| `Styles`, `ChooseStyle` | which styles there are, and whether the player is asked (`false` = a random one) |
| `Case` | model of the open case, and another one for old game builds |
| `Song` | `duration` in seconds, `speed`, `notes`, `keys` |
| `Tips` | payout for a perfect song, extra per watcher, lowest and highest payout, `cash` or `bank` |
| `Crowd` | how many NPCs, from how far, and how much combo brings one more |
| `PlayerTips` | tips from other players through ox_target: lowest, highest, distance |
| `Cooldown`, `MaxMoveDistance` | seconds between two songs, metres a busker may move |
| `NoBuskZones` | places where nobody may play |

**Another look:** everything you see is in `web/look/`. Colours and sizes are at the top of `look.css`, the drawing is in `look.js`; the rules and the sound in `web/js/` stay as they are.

## For developers (exports & events)
Everything below is optional; use it to build add-ons (licences, reputation, new instruments, song charts) without editing this resource.

**Server exports**
```lua
-- add an instrument (same fields as Config.Instruments; vectors or {x,y,z} tables)
-- voice = 'guitar', 'electric', 'bass' or 'drums'; without it `wave` counts: 'sine', 'triangle', 'square', 'sawtooth'
exports.cdr_busking:RegisterInstrument('violin', { item = 'busking_violin', dict = '...', anim = '...', prop = '...', offset = vec3(0,0,0), rotation = vec3(0,0,0), notes = { 196, 293.66, 440, 659.25 }, voice = 'guitar' })
-- block a song: return false, 'message shown to the player'
exports.cdr_busking:AddStartCheck(function(src, instrument, coords) return true end)
-- change the payout (result is still clamped to Config.Tips.min/max)
exports.cdr_busking:AddTipModifier(function(src, tip, info) return tip * 1.2 end) -- info: instrument, accuracy, crowd, perfect, good, miss, coords
exports.cdr_busking:IsBusking(src)
```
Registrations are dropped automatically when your resource stops. Re-register in `AddEventHandler('onResourceStart', function(r) if r == 'cdr_busking' then ... end end)` if cdr_busking can restart before yours.

**Server events** (local, `AddEventHandler`): `cdr_busking:songStarted` (src, instrument, coords) · `cdr_busking:songFinished` (src, info + `tip`).

**Client exports**
```lua
exports.cdr_busking:StartBusking('guitar')                       -- a new song in a random style
exports.cdr_busking:StartBusking('guitar', { style = 'rumba' })
exports.cdr_busking:StartBusking('guitar', {                     -- your own song
    chart = { { t = 0, lane = 0 }, { t = 500, lane = 2 } },      -- ms from the start of the song, lane 0-3
    -- everything below is optional
    chords = { { t = 0, name = 'Am' }, { t = 2000, name = 'F' } }, -- the first one at 0; needs `beat`
    beat = 500,                                                  -- ms per beat, 200 to 2000
    style = 'folk',                                              -- accompaniment: ballad, folk, rumba, maqsum, tarantella
    startAt = serverTime,                                        -- GetGameTimer() of the server, up to 15 s ahead
})
exports.cdr_busking:IsBusking()
```
- A chart has to fit into `Config.Song.duration`, with 3 s before the first note. More than about 3.5 notes per second on average (156 in the usual 45 s), or two notes in one lane less than 60 ms apart, are refused.
- With `chords` the lanes are notes of the current chord. Known: C to B with `#` or `b`, plain or with `m`, `7`, `m7`, `maj7`, `sus4`, `sus2`, `dim`. If the last chord falls on the last note, the song ends on it.
- Players who start the same chart next to each other within 3 s are a band and play in time.

**Statebags:** `Player(src).state.cdrBusking` = the instrument while somebody plays.

## More from Cedar Scripts
**Busking Pro** is the paid upgrade for this script: bands, rhythm charts and a leaderboard. It needs this free `cdr_busking` as its base.

[![Busking Pro: six songs, up to four players](.github/media/busking-pro.gif)](https://z27mohammed.github.io/cedar-demos/busking/)

- **Free:** [cdr_chess](https://github.com/z27mohammed/cdr_chess), chess at a table, others can watch live. **[Play it in your browser](https://z27mohammed.github.io/cedar-demos/chess/)**
- **Free:** [cdr_boombox](https://github.com/z27mohammed/cdr_boombox), a boombox everybody nearby hears, with its own music. **[Hear it in your browser](https://z27mohammed.github.io/cedar-demos/boombox/)**
- **Free:** [cdr_chat](https://github.com/z27mohammed/cdr_chat), a chat theme with three looks and /me /do /ooc. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/chat/)**
- **Free:** [cdr_pocket](https://github.com/z27mohammed/cdr_pocket), a phone game for LB Phone and sd-phone. **[Play it in your browser](https://z27mohammed.github.io/cedar-demos/pocket/)**
- **Free:** [cdr_skyline](https://github.com/z27mohammed/cdr_skyline), an arcade cabinet game with leaderboards. **[Play it in your browser](https://z27mohammed.github.io/cedar-demos/skyline/)**
- **Free:** [cdr_loading](https://github.com/z27mohammed/cdr_loading), a loading screen you can play
- **Free:** [cdr_fireworks](https://github.com/z27mohammed/cdr_fireworks), firework show designer with a New Year countdown. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/fireworks/)**
- [HUD Pro](https://cedarscripts.gumroad.com/l/cdr-hud-pro), €19.99: HUD that players rearrange by dragging, with a server default and locks. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/hud-pro/)** · [Docs](https://github.com/z27mohammed/cdr_hud_pro-docs) · [Film](https://youtu.be/Qk31o7mzP0w)
- [Cedar UI](https://cedarscripts.gumroad.com/l/cdr-ui), €19.99: notifications, menus, dialogs, progress and 8 skill checks in 6 themes. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/ui/)** · [Docs](https://github.com/z27mohammed/cdr_ui-docs) · [Film](https://youtu.be/0Fn4ptUWkQo)
- [Cedar Arcade](https://cedar-scripts.tebex.store/package/7930388), €24.99 plus VAT: 8 original arcade games on cabinets you place, with tickets and tournaments. **[Play 2 of the games in your browser](https://z27mohammed.github.io/cedar-demos/arcade/)** · [Docs](https://github.com/z27mohammed/cdr_arcade-docs) · [Film](https://youtu.be/5OnKwcf_hT8)
- [Excavation](https://cedar-scripts.tebex.store/package/7851294), €22.99 plus VAT: co-op archaeology job. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/excavation/)** · [Docs](https://github.com/z27mohammed/cdr_excavation-docs) · [Film](https://youtu.be/oGSPEJMH6-c)
- [Paparazzi](https://cedarscripts.gumroad.com/l/cdr-paparazzi), €17.99: celebrity photo job. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/paparazzi/)** · [Docs](https://github.com/z27mohammed/cdr_paparazzi-docs) · [Film](https://youtu.be/LdhDZkJegWc)
- [Busking Pro](https://cedarscripts.gumroad.com/l/cdr-busking-pro), €7.99: bands, rhythm charts and a leaderboard for `cdr_busking`. **[Play it in your browser](https://z27mohammed.github.io/cedar-demos/busking/)** · [Docs](https://github.com/z27mohammed/cdr_busking_pro-docs) · [Film](https://youtu.be/WLuoBshfTTQ)

**All demos on one road:** [scroll to drive past every script](https://z27mohammed.github.io/cedar-demos/) and try it in your browser.

Cheaper together: [Interface Pack](https://cedarscripts.gumroad.com/l/cdr-interface-pack) (HUD Pro, Cedar UI) €29.99 · [Activity Pack](https://cedarscripts.gumroad.com/l/cdr-activity-pack) (Cedar Arcade, Excavation, Paparazzi, Busking Pro) €49.99 · [Cedar Complete](https://cedarscripts.gumroad.com/l/cdr-complete) (all six) €69.99

Full store: https://cedarscripts.gumroad.com

## Support
Discord: https://discord.gg/N7MJxzhPAS (#support, #bug-reports). English, Italiano, العربية.

Changelog: [CHANGELOG.md](CHANGELOG.md)

License: MIT. The font Reem Kufi is under the SIL Open Font License, see `web/look/font/OFL.txt`.

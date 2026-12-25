# cdr_busking: free FiveM street busking script for Qbox, QBCore and ESX
> **Version 1.0.1, please update:** it closes three holes a cheater could use (see the changelog). Tested server-side on Qbox, QBCore and ESX; please report anything odd (clips welcome) in our Discord: https://discord.gg/N7MJxzhPAS. Bug reports get a fix within 24 h.

Grab a guitar, find a busy corner and play. Hit the notes in a rhythm minigame, draw a crowd of passers-by and earn tips. Other players can tip you too.

<p><img src=".github/media/minigame.png" width="49%" alt="Rhythm minigame"> <img src=".github/media/minigame-arabic.png" width="49%" alt="Rhythm minigame, Arabic, right to left"></p>

*UI renders: English and Arabic.*

**Want bands, six hand-made songs and player levels?** That is Busking Pro, the paid add-on for this script: [play a song in your browser](https://z27mohammed.github.io/cedar-demos/busking/).

- **Frameworks:** Qbox, QBCore, ESX (auto-detected)
- **Languages:** English, Italiano, العربية (full RTL layout; works with any keyboard layout)
- **Dependencies:** [ox_lib](https://github.com/overextended/ox_lib) · optional [ox_target](https://github.com/overextended/ox_target) for player tips
- **License:** MIT, free

## Features
- 4-lane rhythm minigame (D F J K) with perfect/good/miss, combos and a built-in synth so your hits actually sound like music
- Ambient NPCs stop, gather and cheer as your combo grows; a bigger crowd means bigger tips
- Open case on the ground; other players tip you through ox_target
- Server-side payout with anti-exploit checks: song length, movement, note-count cap, cooldown
- No-busking zones (police station, hospital...), all configurable
- `/busk [instrument]` command and/or usable items

## Install
**[Download cdr_busking.zip](https://github.com/z27mohammed/cdr_busking/releases/download/v1.0.1/cdr_busking.zip)** and unpack it.

1. Drop `cdr_busking` in your resources and `ensure cdr_busking` **after** your framework, ox_lib and ox_target.
2. Language: `setr ox:locale "en"` (or `it`, `ar`) in server.cfg.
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

## Config
See `config.lua`: instruments (anim, prop, offsets, synth notes), song length/BPM/density/keys, tips, crowd size, cooldown, no-busk zones, accent colour.

## For developers (exports & events)
Everything below is optional; use it to build add-ons (licences, reputation, new instruments, song charts) without editing this resource.

**Server exports**
```lua
-- add an instrument (same fields as Config.Instruments; vectors or {x,y,z} tables)
exports.cdr_busking:RegisterInstrument('violin', { item = 'busking_violin', dict = '...', anim = '...', prop = '...', offset = vec3(0,0,0), rotation = vec3(0,0,0), notes = { 196, 293.66, 440, 659.25 }, wave = 'sine' })
-- block a song: return false, 'message shown to the player'
exports.cdr_busking:AddStartCheck(function(src, instrument, coords) return true end)
-- change the payout (result is still clamped to Config.Tips.min/max)
exports.cdr_busking:AddTipModifier(function(src, tip, info) return tip * 1.2 end) -- info: instrument, accuracy, crowd, perfect, good, miss, coords
exports.cdr_busking:IsBusking(src)
```
Registrations are dropped automatically when your resource stops. Re-register in `AddEventHandler('onResourceStart', function(r) if r == 'cdr_busking' then ... end end)` if cdr_busking can restart before yours.

**Server events** (local, `AddEventHandler`): `cdr_busking:songStarted` (src, instrument, coords) · `cdr_busking:songFinished` (src, info + `tip`).

**Client exports**: `exports.cdr_busking:StartBusking(instrument, { chart = { { t = 0, lane = 0 }, { t = 500, lane = 2 } } })` (fixed chart: ms from the first note, lanes 0-3, must fit `Config.Song.duration`) · `exports.cdr_busking:IsBusking()`.

## More from Cedar Scripts
**Busking Pro** is the paid upgrade for this script: bands, rhythm charts and a leaderboard. It needs this free `cdr_busking` as its base.

- **Free:** [cdr_fireworks](https://github.com/z27mohammed/cdr_fireworks), firework show designer with a New Year countdown. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/fireworks/)**
- **Free:** [cdr_loading](https://github.com/z27mohammed/cdr_loading), a loading screen you can play
- [HUD Pro](https://cedarscripts.gumroad.com/l/cdr-hud-pro), €19.99: HUD that players rearrange by dragging, with a server default and locks. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/hud-pro/)**
- [Cedar UI](https://cedarscripts.gumroad.com/l/cdr-ui), €19.99: notifications, menus, dialogs, progress and 8 skill checks in 6 themes. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/ui/)**
- [Cedar Arcade](https://cedarscripts.gumroad.com/l/cdr-arcade), €24.99: 8 original arcade games on cabinets you place, with tickets and tournaments. **[Play 2 of the games in your browser](https://z27mohammed.github.io/cedar-demos/arcade/)**
- [Excavation](https://cedarscripts.gumroad.com/l/cdr-excavation), €22.99: co-op archaeology job. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/excavation/)**
- [Paparazzi](https://cedarscripts.gumroad.com/l/cdr-paparazzi), €17.99: celebrity photo job. **[Try it in your browser](https://z27mohammed.github.io/cedar-demos/paparazzi/)**
- [Busking Pro](https://cedarscripts.gumroad.com/l/cdr-busking-pro), €7.99: bands, rhythm charts and a leaderboard for `cdr_busking`. **[Play it in your browser](https://z27mohammed.github.io/cedar-demos/busking/)**

Full store: https://cedarscripts.gumroad.com

## Support
Discord: https://discord.gg/N7MJxzhPAS (#support, #bug-reports). English, Italiano, العربية.

## Changelog
- 1.0.1 (2026-12-24): security update. A modified client could send an invalid number to get the highest payout for a song or to get past the limits for player tips, and could have a nearby object such as a car deleted. Also fixed: tips could fail for a whole song when the case reached the server a moment late. Only `server/main.lua` and the version number changed; your config and locales stay as they are.
- 1.0.0-beta (2026-12-02): first public release.

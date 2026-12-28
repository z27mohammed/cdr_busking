# Changelog

## 1.2.1 (2026-12-28)
- FiveM for GTAV Enhanced gives the id of a player who left to the next one who joins. If another script hooks into cdr_busking and takes its time, that next player could get the song or the tip of the one who left. The script now checks this. Without such a script nothing changes.
- Old config files keep working.

## 1.2.0 (2026-12-28)
- Seven new languages: Deutsch, Français, Español, Português (Brasil), Türkçe, Polski, Nederlands. Set them with `setr ox:locale`, for example `"de"` or `"pt-br"`.
- Old config files keep working.

## 1.1.0
- Players near a busker hear the song, in time and from his direction. `Config.Hearing` sets range, volume and number, `/buskvolume` is for each player.
- Songs are new every time and have chords, an accompaniment and an ending. Three styles: ballad, folk, rumba. `/busk [instrument] [style]`, or choose before you play.
- New look of the minigame: an open guitar case with coins on four strings, a choice of style before the song, and a result after it.
- Listeners hear when a busker loses the song (three misses in a row) and when he finds it again (two hits).
- A notice in the server console when there is a new version, `Config.UpdateCheck = false` turns it off.
- The number of notes in a result has to match the song exactly.
- For developers: `voice` for instruments; `style`, `chords`, `beat` and `startAt` for `StartBusking`.
- Old config files and add-ons keep working.
- Getting into a car ends the song, and one message instead of two when you are knocked down after the last note.
- Money: when the framework refuses a payment, a player tip goes back to the giver and a song payout is no longer shown as received.

## 1.0.1
- Security update. A modified client could send an invalid number to get the highest payout for a song or to get past the limits for player tips, and could have a nearby object such as a car deleted.
- Tips could fail for a whole song when the case reached the server a moment late.

## 1.0.0-beta (2026-12-02)
- First public release.

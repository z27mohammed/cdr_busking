// Ties the page together: messages from the game, keys, clock, sound, rules. What it looks like is up to the view.
import { Game } from './game.js';
import { Time } from './time.js';

const ME = 'me';
const list = (x) => (Array.isArray(x) ? x : []); // an empty Lua table may arrive as an object

/** post(name, data) -> promise of the answer, or null when there is none.
 *  view: { choose(data, pick), open(game, data), draw(game, t), hit(i, kind), miss(i), lost(on), tip(amount), end(game), result(data), close() }
 *  sound() -> { ctx, make(time) -> Street } or null: asked when the first song begins, a PC without a sound card plays on in silence
 *  win: the window. now: the clock of the page in ms, the same one key events are stamped with. */
export function page({ post, view, sound, win = window, now = () => performance.now() }) {
  let time = new Time(null, now), ctx = null, street = null, tried = false, volume = null;
  let game = null, data = null, choice = null, frame = 0, beat = null, talk = null, pulse = null, quick = 0, turn = null;
  const others = new Map(), held = new Set();

  // Clock and sound ------------------------------------------------------------------------------------------------------
  async function ask() {
    const sent = now(), a = await post('clock'), got = now();
    if (!a || !Number.isFinite(a.at)) return;
    if (turn !== null && a.turn !== turn) time.forget(); // the game has corrected its clock: the old limits no longer hold
    turn = a.turn; time.answer(sent, a.at, got);
  }
  const busy = () => !!game || others.size > 0;
  function listen() { // a song begins: ask a few times quickly, then every 4 s while one runs
    quick = 5; if (talk) return; let wait = 0;
    ask(); talk = win.setInterval(() => { if (!busy()) { win.clearInterval(talk); talk = null; return; } if (quick > 0) { quick--; wait = 0; ask(); } else if (++wait >= 20) { wait = 0; ask(); } }, 200);
  }
  function wake() {
    if (!tried) { tried = true; try { const s = sound?.(); if (s) { ctx = s.ctx; const t = new Time(ctx, now); Object.assign(t, { low: time.low, high: time.high, seen: time.seen, answers: time.answers }); time = t; street = s.make(t); if (volume !== null) street.volume(volume); } } catch { ctx = street = null; } }
    if (ctx && ctx.state !== 'running') Promise.resolve(ctx.resume()).catch(() => {});
    if (street && !beat) beat = win.setInterval(() => { if (street.tick()) return; win.clearInterval(beat); beat = null; time.bridge = null; Promise.resolve(ctx.suspend()).catch(() => {}); }, 50);
    listen();
  }
  const play = (id, d, mine) => (street ? street.add({ id, start: d.start, voice: d.voice, lost: !!d.lost, mine, score: { lead: list(d.score?.lead), back: list(d.score?.back) } }) : null);

  // The player's own song --------------------------------------------------------------------------------------------------
  function open(d) {
    leave(); choice = null; data = d; wake(); const song = play(ME, d, true);
    game = new Game({ lead: list(d.score?.lead), duration: d.duration, tips: d.tips }, {
      hit: (i, kind) => { song?.hit(i, kind === 'good'); view.hit(i, kind); },
      miss: (i, late) => { if (late < 400) song?.miss(i); view.miss(i); }, // after a hitch of the game not all at once
      lost: (on) => { song?.setLost(on); post('lost', { lost: on }); view.lost(on); },
      over: () => { held.clear(); post('finish', mine.result); view.end(mine); },
    });
    const mine = game, keys = list(d.keys).map((k) => String(k).toUpperCase()); data.keys = keys.length === 4 ? keys : ['D', 'F', 'J', 'K'];
    pulse = win.setInterval(async () => { if (mine.over) return; const a = await post('combo', { combo: mine.combo }); if (a && Number.isFinite(a.crowd)) mine.crowd = a.crowd; }, 500);
    dress(d); view.open(mine, data);
    const draw = () => { const t = time.heard(d.start); mine.update(t); view.draw(mine, t); frame = win.requestAnimationFrame(draw); }; frame = win.requestAnimationFrame(draw);
  }
  function leave() {
    if (!game) return; if (!game.over) street?.remove(ME); // a song played to its end rings out by itself
    win.cancelAnimationFrame(frame); win.clearInterval(pulse); held.clear(); game = data = null;
  }
  function dress(d) { const r = win.document?.documentElement; if (!r) return; r.setAttribute('dir', d.rtl ? 'rtl' : 'ltr'); r.setAttribute('lang', d.lang || 'en'); if (/^#[0-9a-f]{6}$/i.test(d.accent || '')) r.style.setProperty('--accent', d.accent); }

  function pick(i) { if (!choice || !(i >= 0 && i <= choice.length)) return; const style = choice[i]; choice = null; post('choose', { style }); } // the place after the last style: any of them

  const on = {
    open,
    choose(d) { choice = list(d.styles); dress(d); view.choose(d, pick); },
    close() { leave(); choice = null; view.close(); },
    result(d) { if (game) view.result(d); },
    playerTip(d) { if (game) view.tip(d.amount); },
    volume(v) { volume = v; street?.volume(v); },
    hear(d) { others.set(d.id, null); wake(); others.set(d.id, play(d.id, d, false)); },
    unhear(d) { const s = others.get(d.id); others.delete(d.id); if (!s) return; if (!d.over) street.remove(d.id); else win.setTimeout(() => { if (street.songs.get(d.id) === s) street.remove(d.id); }, 4000); },
    lost(d) { others.get(d.id)?.setLost(!!d.lost); },
    place(l) { for (const [id, gain, side, far] of list(l)) others.get(id)?.place(gain, side, far); },
  };
  win.addEventListener('message', (e) => { const m = e.data; if (m && Object.hasOwn(on, m.action)) on[m.action](m.data); });

  // Keys: by their place on the keyboard, so that Arabic and French layouts work ---------------------------------------------
  const names = (e) => [String(e.code || '').replace(/^(Key|Digit)/, ''), String(e.key || '')].map((k) => k.toUpperCase());
  const laneOf = (e) => { if (!data) return -1; for (const k of names(e)) { const i = k ? data.keys.indexOf(k) : -1; if (i >= 0) return i; } return -1; };
  win.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { if (choice) { choice = null; post('cancel'); } else if (game && !game.over) post('quit'); return; }
    if (choice) { const i = Number(names(e)[0].replace('NUMPAD', '')) - 1; if (!e.repeat && i >= 0) pick(i); return; }
    const lane = laneOf(e); if (lane < 0) return; e.preventDefault(); if (e.repeat || held.has(lane)) return; held.add(lane);
    const at = now(), age = at - e.timeStamp; game.press(lane, time.heard(data.start, age > 0 && age < 100 ? e.timeStamp : at)); // when the key went down, not when the page got round to it
  });
  win.addEventListener('keyup', (e) => held.delete(laneOf(e)));
  win.addEventListener('blur', () => held.clear());

  post('ready');
  return { held, get game() { return game; } };
}

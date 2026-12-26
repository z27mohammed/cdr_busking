// The look: an open guitar case. Coins slide down four strings into four wells, caught ones pile up, every listener is a pair of
// shoes, the cord round the case is the clock. The rules, the keys and the sound are elsewhere (js/). To give the script another
// face, write another look() with the same functions and name it in index.html.
import { CASE } from './case.js';

const TRAVEL = 1800, LENGTH = 440;          // ms a coin takes down the string, and how long the string is (units)
const APPEAR = 150;                         // ms until a new coin is fully there
const SINK = 180, DROP = 170, RING = 420;   // ms: a coin disappears, one falls on the pile, a string goes on moving
const STRINGS = [4.4, 3.4, 2.5, 1.7];       // how thick (units): wound on the left, plain on the right
const PILE = { x: -338, y: 8, w: 88, h: 60 };
const SPOTS = [[-268, 1], [214, 2], [-372, 5], [316, 4], [-164, 3], [418, 6], [-452, 8], [516, 7]]; // [place, picture]; more listeners than that are a number
const ART = new URL('./art/', import.meta.url).href;

const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
/** Where a coin is, `left` ms before its moment. Afterwards it lies in the well until it is caught or lost. */
const fall = (left) => -Math.max(0, left) / TRAVEL * LENGTH;
const mix = (a, b, part) => '#' + [1, 3, 5].map((i) => Math.round(parseInt(a.slice(i, i + 2), 16) * (1 - part) + parseInt(b.slice(i, i + 2), 16) * part).toString(16).padStart(2, '0')).join('');
const still = matchMedia('(prefers-reduced-motion: reduce)');

function el(parent, tag, name, text) {
  const e = document.createElement(tag); if (name) e.className = name; if (text !== undefined) e.textContent = text;
  parent.append(e); return e;
}
/** Writes only what has changed */
function put(e, text) { text = String(text); if (e.textContent !== text) e.textContent = text; }

export function look() {
  // What there is ------------------------------------------------------------------------------------------------------
  const root = el(document.body, 'div'); root.id = 'busk'; root.hidden = true;
  const canvas = (x, y, w, h) => { const e = el(root, 'canvas'); place(e, x, y, w, h); return { e, c: e.getContext('2d'), x, y, w, h }; };
  const strings = canvas(-170, -LENGTH, 340, LENGTH);
  const shoes = el(root, 'div', 'busk-shoes'), more = el(root, 'p', 'busk-more');
  const box = el(root, 'img'); box.alt = ''; box.src = ART + 'case.webp'; place(box, CASE.left, CASE.top, CASE.width, CASE.height);
  const cord = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); cord.setAttribute('class', 'busk-cord'); cord.setAttribute('viewBox', `${CASE.left} ${CASE.top} ${CASE.width} ${CASE.height}`); place(cord, CASE.left, CASE.top, CASE.width, CASE.height); root.append(cord);
  const light = [0, 1, 2].map(() => { const p = document.createElementNS(cord.namespaceURI, 'path'); p.setAttribute('d', CASE.cord); p.setAttribute('pathLength', '1000'); cord.append(p); return p; });
  const pile = canvas(PILE.x - 140, PILE.y - 110, 280, 220);
  const wells = el(root, 'div', 'busk-wells'), well = CASE.wells.map((x) => { const d = el(wells, 'div'); d.style.left = units(x); return { glow: el(d, 'i'), sign: el(d, 'b'), under: el(d, 'span') }; });
  const say = el(root, 'p', 'busk-say'); say.setAttribute('role', 'status');
  const lid = el(root, 'div', 'busk-lid'), money = el(lid, 'strong'), words = el(lid, 'div'), what = el(words, 'span'), row = el(words, 'span', 'row');
  const label = el(root, 'div', 'busk-label'), tag = el(label, 'p'), time = el(tag, 'span'), stop = el(tag, 'span'), timeWord = document.createTextNode(''), clock = document.createElement('bdi'); time.append(timeWord, ' ', clock);
  const front = canvas(-170, -LENGTH - 45, 340, LENGTH + 130);
  const styles = el(root, 'div', 'busk-styles'), thrown = el(root, 'p', 'busk-tip');

  const top = (x) => CASE.edge.reduce((y, p) => (Math.abs(p[0] - x) < 14 ? Math.min(y, p[1]) : y), 0);
  const people = SPOTS.map(([x, i], n) => {
    const e = el(shoes, 'img'); e.alt = ''; e.src = `${ART}shoes-${i}.webp`;
    e.style.left = units(x - 56); e.style.top = units(Math.max(top(x - 24), top(x + 24)) - 122 - (n % 3) * 3);
    e.dataset.turn = x < -400 ? -28 : x < -330 ? -9 : ((n % 3) - 1) * 3; return e;
  });
  const metal = CASE.wells.map((_, i) => { const m = new Image(); m.src = `${ART}coin-${i + 1}.webp`; m.decode().then(() => { faces = null; if (!root.hidden) paintPile(); }, () => {}); return m; });

  // What is going on -----------------------------------------------------------------------------------------------------
  let game = null, text = {}, mode = '', keys = [], unit = 0, faces = null, shown = {}, coins = [], going = [], ringing = STRINGS.map(() => -1e9), drawn = false, word = 0, seed = 11;
  const rnd = () => (seed = (seed * 48271) % 2147483647) / 2147483647;

  function units(v) { return `calc(${v} * var(--u))`; }
  function place(e, x, y, w, h) { Object.assign(e.style, { left: units(x), top: units(y), width: units(w), height: units(h) }); }
  function set(name) { mode = name; root.dataset.mode = name; }
  /** One line under the wells. ms: how long it stays, nothing = until the next one */
  function tell(line, big, ms) { put(say, line); say.classList.toggle('word', !!big); word = ms ? performance.now() + ms : 0; }

  /** The canvases follow the size of the window and the scale of the screen */
  function measure() {
    if (root.hidden) return;
    const px = box.getBoundingClientRect().width / CASE.width * (devicePixelRatio || 1); if (!px || px === unit) return;
    unit = px; faces = null; drawn = false;
    for (const v of [strings, pile, front]) { v.e.width = Math.round(v.w * px); v.e.height = Math.round(v.h * px); v.c.setTransform(px, 0, 0, px, -v.x * px, -v.y * px); v.c.imageSmoothingQuality = 'high'; }
    paintPile();
  }
  addEventListener('resize', measure);

  function show(data, name) {
    text = data.strings || {}; coins = []; going = []; ringing = STRINGS.map(() => -1e9); shown = {}; seed = 11; delete root.dataset.lost;
    const css = getComputedStyle(document.documentElement), accent = css.getPropertyValue('--accent').trim(), ivory = css.getPropertyValue('--ivory').trim();
    if (/^#[0-9a-f]{6}$/i.test(accent) && /^#[0-9a-f]{6}$/i.test(ivory)) document.documentElement.style.setProperty('--soft', mix(accent, ivory, 0.55));
    set(name); listeners(0); played(0); styles.replaceChildren(); thrown.getAnimations().forEach((a) => a.cancel());
    for (const w of well) { put(w.sign, ''); put(w.under, ''); } for (const e of [money, what, row]) put(e, '');
    root.hidden = false; label.hidden = false; strings.e.style.visibility = front.e.style.visibility = 'visible';
    unit = 0; measure();
  }

  // Drawing ----------------------------------------------------------------------------------------------------------------
  /** A coin with its key and a light rim, so that it stands out from dark trousers too. Drawn once, then copied. */
  function face(lane) {
    if (!faces) faces = [];
    if (faces[lane]) return faces[lane];
    const e = document.createElement('canvas'), c = e.getContext('2d'), key = keys[lane] || '', css = getComputedStyle(root);
    e.width = e.height = Math.max(1, Math.ceil(80 * unit)); c.setTransform(unit, 0, 0, unit, 40 * unit, 40 * unit); c.imageSmoothingQuality = 'high';
    if (metal[lane].naturalWidth) c.drawImage(metal[lane], -36, -36, 76, 76); else { c.fillStyle = css.getPropertyValue('--stitch'); c.beginPath(); c.arc(0, 0, 31, 0, 7); c.fill(); }
    c.strokeStyle = css.getPropertyValue('--ivory'); c.lineWidth = 2; c.beginPath(); c.arc(0, 0, 31.4, 0, 7); c.stroke();
    c.font = `700 ${key.length > 1 ? 46 / key.length : 31}px "Reem Kufi", sans-serif`; c.textAlign = 'center'; c.textBaseline = 'alphabetic'; const m = c.measureText(key), y = (m.actualBoundingBoxAscent - m.actualBoundingBoxDescent) / 2;
    c.lineJoin = 'round'; c.lineWidth = 5; c.strokeStyle = 'rgba(255,248,226,.8)'; c.strokeText(key, 0, y); c.fillStyle = css.getPropertyValue('--ink'); c.fillText(key, 0, y);
    return (faces[lane] = e);
  }
  function coin(lane, x, y, size = 1, alpha = 1) { const c = front.c, s = 80 * size; c.globalAlpha = alpha; c.drawImage(face(lane), x - s / 2, y - s / 2, s, s); c.globalAlpha = 1; }
  function toss(c, k, size = 1) { if (!metal[k.lane].naturalWidth) return; c.save(); c.translate(k.x, k.y); c.rotate(k.turn); c.drawImage(metal[k.lane], -36 * k.size * size, -36 * k.size * size, 76 * k.size * size, 76 * k.size * size); c.restore(); }
  function paintPile() { pile.c.clearRect(pile.x, pile.y, pile.w, pile.h); for (const k of coins) toss(pile.c, k); }
  /** One more coin in the wide part of the case */
  function keep(lane) {
    const a = rnd() * 6.283, r = Math.pow(rnd(), 0.6) * Math.min(1, 0.45 + coins.length / 50);
    const k = { lane, x: PILE.x + Math.cos(a) * r * PILE.w, y: PILE.y + Math.sin(a) * r * PILE.h, size: 0.74 + rnd() * 0.12, turn: (rnd() - 0.5) * 1.6 };
    coins.push(k); if (coins.length > 200) coins.shift(); toss(pile.c, k); if (!still.matches) pile.e.animate([{ transform: 'translateY(-1.5%)' }, { transform: 'none' }], { duration: DROP, easing: 'ease-in' });
  }

  function paintStrings(now) {
    const c = strings.c, moving = ringing.some((t) => now - t < RING) && !still.matches; if (drawn && !moving) return; drawn = !moving;
    c.clearRect(strings.x, strings.y, strings.w, strings.h); c.lineCap = 'butt';
    CASE.wells.forEach((x, l) => {
      const age = now - ringing[l], swing = moving && age < RING ? 9 * Math.exp(-age / 130) * Math.cos(age / 11) : 0, thick = STRINGS[l], g = c.createLinearGradient(x - thick / 2, 0, x + thick / 2, 0);
      (l < 2 ? ['#7a4d2c', '#f0c28a', '#8a5a34'] : ['#767d80', '#f4f7f7', '#8b9295']).forEach((v, i) => g.addColorStop(i / 2, v));
      for (const [style, wide] of [['rgba(12,10,12,.62)', thick + 3.4], [swing ? (l < 2 ? '#e0ae78' : '#e8ecec') : g, thick]]) { c.strokeStyle = style; c.lineWidth = wide; c.beginPath(); c.moveTo(x, -LENGTH); c.quadraticCurveTo(x + swing, -LENGTH / 2, x, 0); c.stroke(); }
    });
    const fade = c.createLinearGradient(0, -LENGTH, 0, -LENGTH + 150); fade.addColorStop(0, 'rgba(0,0,0,0)'); fade.addColorStop(1, '#000'); c.globalCompositeOperation = 'destination-in'; c.fillStyle = fade; c.fillRect(strings.x, strings.y, strings.w, strings.h); c.globalCompositeOperation = 'source-over';
  }

  function paintCoins(t, now) {
    const c = front.c; c.clearRect(front.x, front.y, front.w, front.h);
    going = going.filter((k) => now - k.at < SINK);
    for (const k of going) { const p = (now - k.at) / SINK; if (k.caught) coin(k.lane, k.x, k.y * (1 - p), 1 - 0.25 * p, 1 - p); else coin(k.lane, k.x, 0, 1 - 0.3 * p, 0.6 * (1 - p)); }
    if (!Number.isFinite(t)) return;
    const n = game.notes; let last = game.from; while (last < n.length && n[last].t - t < TRAVEL) last++;
    for (let i = last - 1; i >= game.from; i--) { if (n[i].state !== 0) continue; const left = n[i].t - t; coin(n[i].lane, CASE.wells[n[i].lane], fall(left), 1, clamp((TRAVEL - left) / APPEAR, 0, 1)); } // the next one lies on top
  }

  // Everything that changes now and then ---------------------------------------------------------------------------------
  function played(part) { const p = Math.round(clamp(part, 0, 1) * 1000); if (shown.part === p) return; shown.part = p; for (const e of light) { e.style.strokeDasharray = `${p} 2000`; e.style.visibility = p ? 'visible' : 'hidden'; } }
  function listeners(n) {
    if (shown.crowd === n) return; shown.crowd = n;
    people.forEach((e, i) => { e.classList.toggle('here', i < n); e.style.transform = `translateY(${i < n ? 0 : -16}%) rotate(${e.dataset.turn}deg)`; });
    put(more, n > people.length ? `+${n - people.length}` : '');
  }
  function left(ms) { const s = Math.max(0, Math.ceil(ms / 1000)); if (shown.left === s) return; shown.left = s; put(clock, `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`); }

  // What the page asks for ---------------------------------------------------------------------------------------------------
  return {
    choose(data) { // the styles, then "any of them"
      show(data, 'choose'); const names = [...data.styles.map((s) => text['style_' + s] || s), text.style_any || '?'];
      names.slice(0, well.length).forEach((name, i) => { put(well[i].sign, i + 1); const e = el(styles, 'span', '', name); e.style.left = units(CASE.wells[i]); e.style.top = units(i % 2 ? -124 : -172); });
      put(what, text.choose_title || ''); tell(text.choose_hint || ''); time.hidden = true; put(stop, text.choose_quit || ''); label.hidden = !text.choose_quit; paintStrings(performance.now()); front.c.clearRect(front.x, front.y, front.w, front.h);
    },
    open(g, data) {
      game = g; keys = data.keys; faces = null; show(data, 'play'); well.forEach((w, i) => put(w.sign, keys[i]));
      put(what, text.tips_est || ''); put(money, '$0'); time.hidden = false; timeWord.data = text.time_left || ''; put(stop, text.quit_hint || ''); left(g.duration); tell(text.get_ready || '');
      document.fonts.load('700 30px "Reem Kufi"', keys.join('')).then(() => { faces = null; }, () => {});
    },
    draw(g, t) {
      const now = performance.now(); if (word && now > word) tell(g.lost ? text.lost_song || '' : '');
      if (mode !== 'play') return;
      paintStrings(now); paintCoins(t, now);
      if (say.textContent && !word && !g.lost && g.notes.length && t > g.notes[0].t - 1000) tell('');
      const at = Number.isFinite(t) ? clamp(t, 0, g.duration) : 0; played(at / g.duration); left(g.duration - at);
      put(money, '$' + g.earned); put(row, g.combo >= 3 ? `${g.combo} ${text.in_a_row || ''}` : ''); listeners(g.crowd);
    },
    hit(i, kind) {
      const n = game.notes[i], now = performance.now(), w = well[n.lane]; ringing[n.lane] = now; going.push({ lane: n.lane, x: CASE.wells[n.lane], y: fall(n.t - game.t), at: now, caught: true });
      w.glow.animate([{ opacity: kind === 'perfect' ? 1 : 0.55 }, { opacity: 0 }], { duration: 320, easing: 'ease-out' }); keep(n.lane); if (!game.lost) tell(text[kind] || '', true, 650);
    },
    miss(i) { const n = game.notes[i]; going.push({ lane: n.lane, x: CASE.wells[n.lane], y: 0, at: performance.now() }); if (!game.lost) tell(text.miss || '', true, 650); },
    lost(on) { root.toggleAttribute('data-lost', on); tell(on ? text.lost_song || '' : ''); },
    tip(amount) {
      put(thrown, '+$' + amount); for (let i = 0; i < 3; i++) keep(Math.floor(rnd() * 4));
      thrown.animate([{ opacity: 0, transform: still.matches ? 'none' : 'translateY(-60%)' }, { opacity: 1, transform: 'none', offset: 0.08 }, { opacity: 1, transform: 'none', offset: 0.8 }, { opacity: 0, transform: 'none' }], { duration: 2400 });
    },
    end(g) {
      set('over'); delete root.dataset.lost; played(1); put(money, '$' + g.earned); put(row, ''); tell(text.song_over || '', true); label.hidden = true;
      strings.e.style.visibility = front.e.style.visibility = 'hidden';
    },
    result(data) {
      const paid = data.ok && Number(data.tip) > 0; set('result'); tell('');
      [[game.perfect, text.perfect], [game.good, text.good], [game.miss, text.miss], [game.best, text.in_a_row]].forEach(([n, name], i) => { put(well[i].sign, n); put(well[i].under, name || ''); });
      put(money, '$' + (paid ? data.tip : 0)); put(what, paid ? text.accuracy || '' : text.no_tips || ''); put(row, paid ? `${data.accuracy}%` : '');
    },
    close() { root.hidden = true; game = null; going = []; },
  };
}

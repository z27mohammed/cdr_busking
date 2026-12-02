(() => {
  'use strict';

  const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'cdr_busking';
  const post = (name, data = {}) =>
    fetch(`https://${resource}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data),
    }).then((r) => r.json()).catch(() => null);

  const $ = (id) => document.getElementById(id);
  const app = $('app');
  const lanesEl = $('lanes');
  const laneEls = [...document.querySelectorAll('.lane')];

  const LEAD_IN = 3000;   // ms before the first note
  const TRAVEL = 1600;    // ms a note takes from top to the hit line
  const PERFECT = 70;     // ms
  const GOOD = 140;       // ms

  let state = null;
  let audio = null;

  // ---------- helpers ----------
  function mulberry32(a) {
    return function () {
      a |= 0; a = (a + 0x6d2b79f5) | 0;
      let t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  function hexToRgba(hex, a) {
    const m = /^#?([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(hex || '');
    if (!m) return null;
    return `rgba(${parseInt(m[1], 16)}, ${parseInt(m[2], 16)}, ${parseInt(m[3], 16)}, ${a})`;
  }

  function buildChart(seed, song) {
    const rand = mulberry32(seed);
    const half = 60000 / song.bpm / 2;
    const end = song.duration * 1000 - 1500;
    const notes = [];
    let last = -1, repeat = 0;
    for (let t = LEAD_IN; t < end; t += half) {
      if (rand() > song.density) continue;
      let lane = Math.floor(rand() * 4);
      if (lane === last && ++repeat > 1) { lane = (lane + 1 + Math.floor(rand() * 3)) % 4; repeat = 0; }
      if (lane !== last) repeat = 0;
      last = lane;
      notes.push({ t, lane, judged: false, el: null });
    }
    return notes;
  }

  function i18n(strings) {
    document.querySelectorAll('[data-i18n]').forEach((el) => {
      const k = el.getAttribute('data-i18n');
      if (strings[k]) el.textContent = strings[k];
    });
  }

  // ---------- audio: tiny plucked synth so hits sound like music ----------
  function pluck(freq, wave, gain = 0.18) {
    try {
      audio = audio || new (window.AudioContext || window.webkitAudioContext)();
      const now = audio.currentTime;
      const osc = audio.createOscillator();
      const g = audio.createGain();
      const f = audio.createBiquadFilter();
      osc.type = wave || 'triangle';
      osc.frequency.value = freq;
      f.type = 'lowpass';
      f.frequency.setValueAtTime(freq * 8, now);
      f.frequency.exponentialRampToValueAtTime(freq * 1.5, now + 0.4);
      g.gain.setValueAtTime(gain, now);
      g.gain.exponentialRampToValueAtTime(0.0001, now + 0.6);
      osc.connect(f); f.connect(g); g.connect(audio.destination);
      osc.start(now); osc.stop(now + 0.65);
    } catch (e) { /* audio is optional */ }
  }

  // ---------- UI ----------
  function judge(kind) {
    const el = $('judge');
    el.className = 'judge';
    void el.offsetWidth;
    el.textContent = state.strings[kind] || kind;
    el.className = `judge show ${kind}`;
  }

  function popup(text) {
    const p = document.createElement('div');
    p.className = 'popup';
    p.textContent = text;
    $('popups').appendChild(p);
    setTimeout(() => p.remove(), 1700);
  }

  function estTips() {
    const total = state.perfect + state.good + state.miss;
    if (!total) return 0;
    const acc = (state.perfect + state.good * 0.5) / total;
    return Math.floor(state.tipBase * acc * acc * (1 + state.crowd * 0.08));
  }

  function updateStats() {
    $('score').textContent = state.score.toLocaleString(state.lang);
    $('combo').textContent = state.combo.toLocaleString(state.lang);
    $('crowd').textContent = state.crowd.toLocaleString(state.lang);
    $('tips').textContent = '$' + estTips().toLocaleString(state.lang);
  }

  function laneHeight() { return lanesEl.clientHeight; }
  function hitY() { return laneHeight() - 28; }

  // ---------- game loop ----------
  function hit(lane) {
    if (!state || state.over) return;
    const now = performance.now() - state.start;
    laneEls[lane].classList.add('active');
    let best = null, bestDiff = Infinity;
    for (const n of state.notes) {
      if (n.judged || n.lane !== lane) continue;
      const d = Math.abs(n.t - now);
      if (d < bestDiff) { best = n; bestDiff = d; }
      if (n.t - now > GOOD) break;
    }
    if (!best || bestDiff > GOOD) return; // ghost tap: no penalty
    best.judged = true;
    if (best.el) best.el.classList.add('hit');
    const mult = Math.min(3, 1 + Math.floor(state.combo / 10) * 0.5);
    if (bestDiff <= PERFECT) {
      state.perfect++; state.score += Math.round(300 * mult); judge('perfect');
    } else {
      state.good++; state.score += Math.round(100 * mult); judge('good');
    }
    state.combo++;
    state.maxCombo = Math.max(state.maxCombo, state.combo);
    pluck(state.freqs[lane], state.wave);
    updateStats();
  }

  function release(lane) { laneEls[lane].classList.remove('active'); }

  function frame() {
    if (!state || state.over) return;
    const now = performance.now() - state.start;
    const y0 = -20, y1 = hitY();

    for (const n of state.notes) {
      if (n.judged && !n.el) continue;
      const dt = n.t - now;
      if (dt > TRAVEL) break;
      if (!n.el && !n.judged) {
        n.el = document.createElement('div');
        n.el.className = 'note';
        laneEls[n.lane].appendChild(n.el);
      }
      if (n.el) {
        const y = y1 - (dt / TRAVEL) * (y1 - y0);
        n.el.style.transform = `translateY(${y}px)`;
        if (n.judged && dt < -200) { n.el.remove(); n.el = null; }
      }
      if (!n.judged && dt < -GOOD) {
        n.judged = true;
        state.miss++;
        state.combo = 0;
        judge('miss');
        if (n.el) { n.el.remove(); n.el = null; }
        updateStats();
      }
    }

    $('progress').style.height = `${Math.min(100, (now / state.duration) * 100)}%`;
    $('banner').innerHTML = now < LEAD_IN - 300 ? `${state.strings.get_ready || ''}` : '';

    if (now >= state.duration) return finish();
    requestAnimationFrame(frame);
  }

  function finish() {
    state.over = true;
    clearInterval(state.ticker);
    $('banner').innerHTML = state.strings.song_over || '';
    post('finish', { perfect: state.perfect, good: state.good, miss: state.miss });
  }

  // Hand-made chart from another resource: [{ t: ms, lane: 0-3 }], clipped to the song length
  function fixedChart(chart, song) {
    const end = song.duration * 1000 - 1500;
    return chart
      .map((n) => ({ t: LEAD_IN + Number(n.t), lane: Math.floor(Number(n.lane)), judged: false, el: null }))
      .filter((n) => Number.isFinite(n.t) && n.t < end && n.lane >= 0 && n.lane < 4)
      .sort((a, b) => a.t - b.t);
  }

  function open(d) {
    document.documentElement.setAttribute('dir', d.rtl ? 'rtl' : 'ltr');
    document.documentElement.setAttribute('lang', d.lang || 'en');
    const root = document.documentElement.style;
    if (d.accent) {
      root.setProperty('--accent', d.accent);
      const a30 = hexToRgba(d.accent, 0.3), a60 = hexToRgba(d.accent, 0.6);
      if (a30) root.setProperty('--accent-30', a30);
      if (a60) root.setProperty('--accent-60', a60);
    }
    i18n(d.strings || {});
    const keys = (d.song.keys || ['D', 'F', 'J', 'K']).map((k) => String(k).toUpperCase());
    laneEls.forEach((l, i) => { l.querySelector('.key').textContent = keys[i]; l.querySelectorAll('.note').forEach((n) => n.remove()); });
    $('popups').innerHTML = '';
    $('judge').className = 'judge';

    state = {
      notes: Array.isArray(d.chart) && d.chart.length ? fixedChart(d.chart, d.song) : buildChart(d.seed, d.song),
      duration: d.song.duration * 1000,
      keys,
      freqs: d.notes || [196, 246.94, 293.66, 392],
      wave: d.wave,
      strings: d.strings || {},
      lang: d.lang || 'en',
      tipBase: d.tipBase || 120,
      score: 0, combo: 0, maxCombo: 0, perfect: 0, good: 0, miss: 0, crowd: 0,
      start: performance.now(),
      over: false,
    };
    state.ticker = setInterval(async () => {
      if (!state || state.over) return;
      const r = await post('combo', { combo: state.combo });
      if (r && typeof r.crowd === 'number' && state) { state.crowd = r.crowd; updateStats(); }
    }, 500);

    updateStats();
    app.classList.remove('hidden');
    requestAnimationFrame(frame);
  }

  function close() {
    if (state) { state.over = true; clearInterval(state.ticker); }
    state = null;
    app.classList.add('hidden');
  }

  function showResult(d) {
    if (!d.ok) return;
    $('banner').innerHTML = `$${Number(d.tip || 0).toLocaleString()}<small>${state ? state.strings.accuracy : ''} ${d.accuracy}%</small>`;
  }

  // ---------- events ----------
  window.addEventListener('message', (e) => {
    const d = e.data || {};
    if (d.action === 'open') open(d);
    else if (d.action === 'close') close();
    else if (d.action === 'result') showResult(d);
    else if (d.action === 'playerTip' && state) popup(`+$${d.amount}`);
  });

  const laneOf = (e) => {
    if (!state) return -1;
    // physical key (e.code) so it works on Arabic / AZERTY / any layout
    const code = e.code || '';
    const k = code.startsWith('Key') ? code.slice(3) : code.startsWith('Digit') ? code.slice(5) : (e.key || '').toUpperCase();
    return state.keys.indexOf(k);
  };

  window.addEventListener('keydown', (e) => {
    if (!state) return;
    if (e.key === 'Escape') { if (!state.over) { close(); post('quit'); } return; }
    if (e.repeat) return;
    const lane = laneOf(e);
    if (lane >= 0) { e.preventDefault(); hit(lane); }
  });

  window.addEventListener('keyup', (e) => {
    const lane = laneOf(e);
    if (lane >= 0) release(lane);
  });
})();

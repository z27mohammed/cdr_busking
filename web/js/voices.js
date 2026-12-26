// Every sound of the script, worked out once for each pitch. No sound files.
// make(rate, voice, sound, hz) -> Float32Array. voice: guitar, electric, bass, drums or an old wave name (triangle, sine, square, sawtooth).
// sound: s a string, x a damped string, O o S t the four strokes of a hand drum.

const TAU = 2 * Math.PI, LEVEL = 0.1; // LEVEL: how loud each sound is made (rms of its first quarter of a second)

/** Noise that is the same on every PC, -1 to 1 */
function hiss(seed) {
  let a = seed | 0;
  return () => { a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 2147483648 - 1; };
}

/** A filter with two poles, over a whole sound */
function filter(x, rate, type, hz, q, mix = 1) {
  const w = TAU * Math.min(hz, rate * 0.45) / rate, c = Math.cos(w), al = Math.sin(w) / (2 * q), a0 = 1 + al;
  const [b0, b1, b2] = type === 'low' ? [(1 - c) / 2, 1 - c, (1 - c) / 2] : type === 'high' ? [(1 + c) / 2, -1 - c, (1 + c) / 2] : [al, 0, -al], out = mix === 1 ? x : new Float32Array(x.length);
  let x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (let i = 0; i < x.length; i++) { const v = x[i], y = (b0 * v + b1 * x1 + b2 * x2 + 2 * c * y1 - (1 - al) * y2) / a0; x2 = x1; x1 = v; y2 = y1; y1 = y; out[i] = mix === 1 ? y : v + mix * y; }
  return out;
}

/**
 * A plucked string (Karplus and Strong): one swing of the string runs round a loop and loses a little each time.
 * It begins with overtones that fall off evenly, so every pitch has the same colour; only their phases are random.
 * dull 0 to 0.5: how fast the high overtones die. ring: seconds until it has faded by 60 dB. pick 0 to 0.5: where it is plucked.
 * fall: how much weaker each overtone is (1 = half as strong an octave higher). cut: Hz above which the finger is too soft. nail: the scratch of the pick.
 */
function string(rate, hz, seconds, { dull, ring, pick, fall, cut, nail = 0, seed }) {
  const w = TAU * hz / rate, n = Math.ceil(rate * seconds), out = new Float32Array(n);
  const slow = Math.atan2(dull * Math.sin(w), 1 - dull + dull * Math.cos(w)) / w; // the delay of the low-pass in the loop, in samples
  const whole = rate / hz - slow, len = Math.max(2, Math.floor(whole - 0.3)), part = whole - len, all = Math.sin((1 - part) * w / 2) / Math.sin((1 + part) * w / 2); // an all-pass makes up the fraction: exactly in tune
  const keep = 10 ** (-3 / (hz * ring)), loop = new Float32Array(len), rnd = hiss(seed);
  for (let k = 1; k < len / 2 && k * hz < 12000; k++) {
    const loud = Math.abs(Math.sin(Math.PI * k * pick)) / k ** fall / Math.sqrt(1 + (k * hz / cut) ** 4), step = TAU * k / len, turn = 2 * Math.cos(step), at = rnd() * Math.PI;
    if (loud < 0.0004) continue;
    let s1 = Math.sin(at), s2 = Math.sin(at - step); for (let i = 0; i < len; i++) { loop[i] += s1 * loud; const s0 = turn * s1 - s2; s2 = s1; s1 = s0; }
  }
  let at = 0, last = 0, ax = 0, ay = 0;
  for (let i = 0; i < n; i++) {
    const v = loop[at]; out[i] = v;
    const y = ((1 - dull) * v + dull * last) * keep; last = v;
    ay = all * y + ax - all * ay; ax = y; loop[at] = ay; if (++at === len) at = 0;
  }
  if (nail) for (let i = 0, low = 0, m = Math.min(n, Math.floor(rate * 0.012)); i < m; i++) { const v = rnd(); low += (v - low) * 0.35; out[i] += (v - low) * nail * Math.exp(-i / rate * 420); }
  return out;
}

const add = (a, b, g) => { for (let i = 0; i < a.length && i < b.length; i++) a[i] += b[i] * g; return a; };
const scale = (a, g) => { for (let i = 0; i < a.length; i++) a[i] *= g; return a; };
const top = (a) => { let m = 0; for (let i = 0; i < a.length; i++) m = Math.max(m, Math.abs(a[i])); return m || 1; };

/** Two strings a hair apart, as the two directions a real string swings in, on the wooden body of the guitar */
function acoustic(rate, hz) {
  const high = Math.min(1, hz / 500), x = string(rate, hz, 2.2, { dull: 0.36 - 0.12 * high, ring: 4.4 - 1.9 * high, pick: 0.17, fall: 0.95, cut: 3600, nail: 0.5, seed: 11 });
  add(x, string(rate, hz * 1.0006, 2.2, { dull: 0.46, ring: 2.8, pick: 0.29, fall: 1.3, cut: 2000, seed: 23 }), 0.55);
  const body = x.slice(); let y = filter(body, rate, 'band', 104, 3.2, 0.75); y = filter(y, rate, 'band', 212, 4.5, 0.65); y = filter(y, rate, 'band', 430, 3.5, 0.3);
  return filter(filter(y, rate, 'high', 70, 0.7), rate, 'low', 6800, 0.6);
}

/** A string on a pickup, a small amplifier that is turned up a little, its loudspeaker */
function electric(rate, hz) {
  const x = string(rate, hz, 2.2, { dull: 0.24, ring: 4.6, pick: 0.13, fall: 0.8, cut: 4200, nail: 0.3, seed: 31 });
  add(x, string(rate, hz * 1.0009, 2.2, { dull: 0.3, ring: 3.2, pick: 0.38, fall: 1.1, cut: 2600, seed: 37 }), 0.4);
  const d = 2.6 / top(x); for (let i = 0; i < x.length; i++) { const v = x[i] * d + 0.12; x[i] = Math.tanh(v) - 0.1194; } // slightly uneven, so even overtones come in too
  return filter(filter(filter(filter(x, rate, 'high', 95, 0.7), rate, 'band', 2300, 1.4, 0.7), rate, 'low', 4100, 0.75), rate, 'low', 5200, 0.7);
}

function bass(rate, hz) {
  const x = string(rate, hz, 2.0, { dull: 0.42, ring: 3.0, pick: 0.24, fall: 1.0, cut: 900, seed: 43 }), d = 1.5 / top(x);
  for (let i = 0; i < x.length; i++) x[i] = Math.tanh(x[i] * d); // its overtones carry it on small loudspeakers
  return filter(filter(filter(x, rate, 'high', 38, 0.7), rate, 'band', 2 * hz, 1.2, 0.5), rate, 'low', 1900, 0.7);
}

/** A hand on a string that is held down: a dull knock with a little pitch */
function damped(rate, hz, voice) {
  const f = Math.max(82, Math.min(330, hz)), x = string(rate, f, 0.22, { dull: 0.5, ring: 0.16, pick: 0.4, fall: 1, cut: voice === 'electric' ? 1400 : 900, seed: 53 }); scale(x, 0.6 / top(x));
  const rnd = hiss(59); for (let i = 0; i < x.length; i++) { const t = i / rate; x[i] += (rnd() * 0.16 * Math.exp(-t * 190) + Math.sin(TAU * 118 * t) * 0.32 * Math.exp(-t * 46)); }
  return filter(filter(x, rate, 'low', 1500, 0.7), rate, 'high', 75, 0.7);
}

/** A skin has its overtones between the notes: these are the ones of a round one */
const SKIN = [[1, 1, 1], [1.593, 0.5, 0.72], [2.136, 0.34, 0.55], [2.296, 0.22, 0.5], [2.653, 0.18, 0.42], [2.918, 0.12, 0.36]];
function drum(rate, hz, stroke) {
  const [seconds, ring, slap, bright, bend] = { O: [0.7, 0.2, 0.2, 1500, 0.1], o: [0.5, 0.13, 0.28, 2300, 0.08], S: [0.3, 0.045, 0.95, 3300, 0.05], t: [0.2, 0.03, 0.5, 2000, 0.03] }[stroke] || [0.5, 0.13, 0.3, 2000, 0.08];
  const n = Math.ceil(rate * seconds), x = new Float32Array(n), knock = new Float32Array(n), rnd = hiss(61);
  for (const [ratio, loud, life] of SKIN) { let p = 0; for (let i = 0; i < n; i++) { const t = i / rate; p += TAU * hz * ratio * (1 + bend * Math.exp(-t / 0.02)) / rate; x[i] += Math.sin(p) * loud * Math.exp(-t / (ring * life)); } }
  for (let i = 0; i < n; i++) knock[i] = rnd() * Math.exp(-i / rate / (stroke === 'S' ? 0.014 : 0.006)); filter(knock, rate, 'band', bright, 0.9);
  return filter(add(x, knock, slap * 3), rate, 'high', 60, 0.7);
}

/** The tones of version 1.0, for instruments of other scripts that only name a wave: overtones behind a filter that closes */
function tone(rate, hz, wave) {
  const n = Math.ceil(rate * 0.66), x = new Float32Array(n), most = Math.min(24, Math.floor(rate * 0.42 / hz)), step = 64;
  for (let k = 1; k <= most; k++) {
    const loud = wave === 'sine' ? (k === 1 ? 1 : 0) : wave === 'square' ? (k % 2 ? 1 / k : 0) : wave === 'sawtooth' ? 1 / k : (k % 2 ? (k % 4 === 1 ? 1 : -1) / (k * k) : 0);
    if (!loud) continue;
    const w = TAU * hz * k / rate, turn = 2 * Math.cos(w), g = (i) => { const t = i / rate; return loud * Math.exp(-t * 9) / Math.sqrt(1 + (k / (8 * 0.1875 ** Math.min(1, t / 0.4))) ** 4); };
    let s1 = 0, s2 = -Math.sin(w), from = g(0); // sin(0), sin(-w)
    for (let i = 0; i < n; i += step) { const to = g(i + step), d = (to - from) / step; for (let j = i, v = from; j < i + step && j < n; j++, v += d) { x[j] += s1 * v; const s0 = turn * s1 - s2; s2 = s1; s1 = s0; } from = to; }
  }
  return x;
}

/** One sound, ready to play: starts and ends in silence, always equally loud. */
export function make(rate, voice, sound, hz) {
  const f = Math.max(30, Math.min(4200, hz || 200));
  const x = sound === 'x' ? damped(rate, f, voice) : 'OoSt'.includes(sound) ? drum(rate, f, sound) : voice === 'guitar' ? acoustic(rate, f) : voice === 'electric' ? electric(rate, f) : voice === 'bass' ? bass(rate, f) : tone(rate, f, voice);
  const span = Math.min(x.length, Math.floor(rate * 0.25)), short = 'xoSt'.includes(sound) ? 0.6 : 1; let sum = 0; for (let i = 0; i < span; i++) sum += x[i] * x[i];
  scale(x, LEVEL * short / Math.sqrt(sum / span || 1));
  const a = Math.floor(rate * 0.0015), b = Math.floor(rate * 0.05), n = x.length; // soft edges: no click
  for (let i = 0; i < a; i++) x[i] *= 0.5 - 0.5 * Math.cos(Math.PI * i / a);
  for (let i = 0; i < b; i++) x[n - 1 - i] *= 0.5 - 0.5 * Math.cos(Math.PI * i / b);
  return x;
}
/** The stroke of a hand drum for each lane */
export const STROKES = ['O', 'O', 'o', 'S'];

// Everything that sounds. Each song runs through its own small desk (melody, beats, the rest of the accompaniment, distance, direction)
// into one limiter. Notes are put on the sound card's clock ahead of time, so a slow frame can't delay them.
import { make, STROKES } from './voices.js';

const LOOK = 1.0;      // s that notes are scheduled ahead
const LATE = 0.05;     // s a note may come late (a hitch of the game); later than that it is left out
const MIX = { lead: 1, back: 0.56, lost: 0.8, level: 1.12 }; // measured in tests/sound.test.mjs
const VOICE = { bass: 1.15, drums: 1.45 };                    // these are heard as softer than strings of the same strength
const KEEP = 30;       // s after the last song until the worked-out sounds are thrown away

/** Stops every planned change of a level and stays where it is now */
const hold = (p, at) => { if (p.cancelAndHoldAtTime) p.cancelAndHoldAtTime(at); else { const v = p.value; p.cancelScheduledValues(at); p.setValueAtTime(v, at); } };
const curve = () => { const n = 2049, c = new Float32Array(n); for (let i = 0; i < n; i++) { const x = (i / (n - 1)) * 2 - 1, a = Math.abs(x); c[i] = Math.sign(x) * (a < 0.7 ? a : 0.7 + 0.25 * Math.tanh((a - 0.7) / 0.25)); } return c; };

export class Street {
  /** ctx: AudioContext, time: Time of time.js */
  constructor(ctx, time) {
    this.ctx = ctx; this.time = time; this.songs = new Map(); this.cache = new Map(); this.idle = 0; this.look = LOOK;
    this.master = ctx.createGain(); this.limit = ctx.createDynamicsCompressor(); this.trim = ctx.createGain(); this.soft = ctx.createWaveShaper();
    const l = this.limit; l.threshold.value = -6; l.knee.value = 0; l.ratio.value = 16; l.attack.value = 0.002; l.release.value = 0.16;
    this.trim.gain.value = 10 ** (-0.6 * 6 * (15 / 16) / 20); // a compressor node always makes up for what it takes away; taken back here, so quiet music passes unchanged
    this.soft.curve = curve(); // whatever still gets through is bent, never cut: the output can't pass -0.4 dB
    this.master.connect(l); l.connect(this.trim); this.trim.connect(this.soft); this.soft.connect(ctx.destination);
  }

  /** 0 to 1 */
  volume(v, at = this.ctx.currentTime) { this.master.gain.setTargetAtTime(Math.max(0, Math.min(1, v)), at, 0.05); }

  sound(voice, kind, hz) {
    const key = `${'xOoSt'.includes(kind) && kind !== 'x' ? 'drums' : voice}|${kind}|${Math.round(hz * 100)}`; let b = this.cache.get(key);
    if (!b) { const x = make(this.ctx.sampleRate, voice, kind, hz); b = this.ctx.createBuffer(1, x.length, this.ctx.sampleRate); b.getChannelData(0).set(x); this.cache.set(key, b); }
    return b;
  }

  /** song: { id, start (server ms), voice, score: { lead, back }, lost, mine }. mine: the melody comes from this player's own hits. */
  add(song, at = this.ctx.currentTime) { this.remove(song.id, 0.05); const s = new Song(this, song, at); this.songs.set(song.id, s); this.idle = 0; return s; }
  remove(id, fade = 0.09, at) { const s = this.songs.get(id); if (s) { this.songs.delete(id); s.end(fade, at); } }
  clear(fade = 0.09) { for (const id of [...this.songs.keys()]) this.remove(id, fade); }

  /** About 20 times a second while there is a song. Returns false when there is nothing left to do. */
  tick() {
    const songs = [...this.songs.values()], again = this.time.step(!songs.some((s) => s.begun));
    if (!this.time.running || !this.time.known) return true;
    for (const s of songs) { if (again) s.enter(0.12); s.pump(); if (s.over()) { this.songs.delete(s.id); s.end(0.05); } }
    if (this.songs.size) { this.idle = 0; return true; }
    if (++this.idle < KEEP * 20) return true;
    this.cache.clear(); return false;
  }
}

class Song {
  constructor(street, { id, start, voice, score, lost = false, mine = false }, at) {
    const c = street.ctx; Object.assign(this, { street, id, start, voice, score, mine, lost, live: new Set(), begun: false, next: { lead: 0, back: 0 }, todo: null });
    this.out = c.createGain(); this.dull = c.createBiquadFilter(); this.dull.type = 'lowpass'; this.dull.frequency.value = 18000; this.dull.Q.value = 0.5; this.pan = c.createStereoPanner(); this.near = c.createGain();
    this.near.gain.value = mine ? 1 : 0; this.bus = {}; for (const b of ['lead', 'core', 'rest']) { this.bus[b] = c.createGain(); this.bus[b].gain.value = this.level(b); this.bus[b].connect(this.out); }
    this.out.connect(this.dull); this.dull.connect(this.pan); this.pan.connect(this.near); this.near.connect(street.master);
    this.last = Math.max(0, ...score.lead.map((n) => n[0]), ...score.back.map((n) => n[0])) / 1000; this.enter(0.2, at);
  }

  /** How loud each part is. Lost: the melody is gone and only the first beats of the accompaniment are left, quietly. */
  level(bus) { return MIX.level * (VOICE[this.voice] || 1) * (bus === 'lead' ? (this.lost && !this.mine ? 0 : MIX.lead) : bus === 'core' ? MIX.back * (this.lost ? MIX.lost * (this.voice === 'drums' ? 0.6 : 1) : 1) : this.lost ? 0 : MIX.back); }
  setLost(on, at = this.street.ctx.currentTime) { this.lost = on; for (const b of Object.keys(this.bus)) this.bus[b].gain.setTargetAtTime(this.level(b), at, on ? 0.025 : 0.05); }
  /** What the ear gets: gain 0 to 1, side -1 to 1, far 0 to 1 (high tones get lost on the way) */
  place(gain, side = 0, far = 0, at = this.street.ctx.currentTime) { this.near.gain.setTargetAtTime(gain, at, 0.07); this.pan.pan.setTargetAtTime(side, at, 0.07); this.dull.frequency.setTargetAtTime(18000 * 0.16 ** far, at, 0.1); }

  /** Comes in softly at the place where the song is now. What was scheduled before is taken back. */
  enter(fade, at = this.street.ctx.currentTime) {
    this.hush(at, fade / 2); const g = this.out.gain, from = this.begun ? at + fade / 2 : at;
    if (this.begun) { hold(g, at); g.linearRampToValueAtTime(0, from); } else g.setValueAtTime(0, at);
    g.linearRampToValueAtTime(1, from + fade); this.next = null;
  }
  hush(at, fade) { for (const v of this.live) { try { v.src.stop(at + fade + 0.01); } catch { /* it has ended */ } } this.live.clear(); }

  /** Works out sounds that will be needed soon, one or two at a time, and puts the next second of notes on the card's clock */
  pump() {
    const { ctx, time } = this.street, zero = time.zero(this.start), now = ctx.currentTime;
    if (!this.next) { const p = (now + 0.02 - zero) * 1000, skip = (list) => { let i = 0; while (i < list.length && list[i][0] < p) i++; return i; }; this.next = { lead: skip(this.score.lead), back: skip(this.score.back) }; }
    if (!this.todo) this.todo = this.wanted((now - zero) * 1000);
    for (let i = 0; i < 2 && this.todo.length; i++) { const [k, hz] = this.todo.shift(); this.street.sound(this.voice, k, hz); }
    const until = now + this.street.look;
    if (!this.mine) for (const l = this.score.lead; this.next.lead < l.length && zero + l[this.next.lead][0] / 1000 < until; this.next.lead++) { const [t, lane, hz, loud, len] = l[this.next.lead]; this.note('lead', zero + t / 1000, this.kind(lane), hz, loud / 100, len / 1000); }
    for (const l = this.score.back; this.next.back < l.length && zero + l[this.next.back][0] / 1000 < until; this.next.back++) { const [t, kind, hz, loud, len, core] = l[this.next.back]; this.note(core ? 'core' : 'rest', zero + t / 1000, kind, hz, loud / 100, len / 1000); }
  }
  kind(lane) { return this.voice === 'drums' ? STROKES[lane] : 's'; }
  /** The different sounds of this song in the order they are needed */
  wanted(from) { const seen = new Set(), out = []; for (const [t, k, hz] of [...this.score.back.map((n) => [n[0], n[1], n[2]]), ...this.score.lead.map((n) => [n[0], this.kind(n[1]), n[2]])].sort((a, b) => a[0] - b[0])) { const key = k + hz; if (t < from - 100 || seen.has(key)) continue; seen.add(key); out.push([k, hz]); } return out; }

  note(bus, when, kind, hz, loud, len) {
    const c = this.street.ctx, now = c.currentTime; if (when < now - LATE) return; when = Math.max(when, now);
    const b = this.street.sound(this.voice, kind, hz), src = c.createBufferSource(), g = c.createGain(), v = { src }; src.buffer = b; g.gain.setValueAtTime(loud, when);
    if (len < b.duration - 0.06) { g.gain.setValueAtTime(loud, when + len); g.gain.linearRampToValueAtTime(0, when + len + 0.06); } // the finger is lifted
    src.connect(g); g.connect(this.bus[bus]); src.start(when); src.stop(when + Math.min(b.duration, len + 0.07)); this.live.add(v); this.begun = true;
    src.onended = () => { this.live.delete(v); g.disconnect(); };
  }

  // The player's own hands: at once, whatever the clock says
  hit(i, good = false) { const n = this.score.lead[i]; if (n) this.note('lead', this.street.ctx.currentTime, this.kind(n[1]), n[2], n[3] / 100 * (good ? 0.8 : 1), n[4] / 1000); }
  miss(i) { const n = this.score.lead[i]; if (n) this.note('lead', this.street.ctx.currentTime, this.voice === 'drums' ? 't' : 'x', this.voice === 'drums' ? n[2] : n[2] / 2, 0.7, 0.3); }

  over() { return this.street.time.running && this.street.ctx.currentTime > this.street.time.zero(this.start) + this.last + 3; }
  end(fade, at = this.street.ctx.currentTime) {
    const g = this.out.gain; hold(g, at); g.linearRampToValueAtTime(0, at + fade); this.hush(at, fade);
    setTimeout(() => { for (const n of [this.out, this.dull, this.pan, this.near, ...Object.values(this.bus)]) n.disconnect(); }, fade * 1000 + 300);
  }
}

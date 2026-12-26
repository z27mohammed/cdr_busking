// The rules of a song: which note a key hits, what is missed, when the song is lost and found. No page, no sound, no clock of its own.

export const PERFECT = 70, GOOD = 140;   // ms a key may be off
const FALL = 3, RISE = 2;                // misses in a row until the song is lost, hits in a row until it is found again
const OPEN = 0;

export class Game {
  /** lead: [[t ms, lane, ...]] in order. duration: ms. tips: { base, perCrowd, min, max }.
   *  on: { hit(i, kind), miss(i, late ms), lost(true or false), over() }, all of them optional */
  constructor({ lead, duration, tips = {} }, on = {}) {
    Object.assign(this, { duration, on, tips: { base: 120, perCrowd: 0.08, min: 0, max: 450, ...tips } });
    this.notes = lead.map(([t, lane]) => ({ t, lane, state: OPEN })); this.from = 0; this.t = -Infinity;
    this.perfect = this.good = this.miss = this.score = this.combo = this.best = this.crowd = this.bad = this.back = 0; this.lost = this.over = false;
  }

  get judged() { return this.perfect + this.good + this.miss; }
  /** 0 to 1, counted like the server does */
  get accuracy() { return this.judged ? (this.perfect + this.good * 0.5) / this.judged : 0; }
  /** What the crowd has thrown so far: grows with the song and ends at the sum the server pays */
  get earned() { const { base, perCrowd, min, max } = this.tips, all = this.notes.length; return all ? Math.floor(Math.min(max, Math.max(min, base * this.accuracy ** 2 * (1 + this.crowd * perCrowd))) * this.judged / all) : 0; }
  get result() { return { perfect: this.perfect, good: this.good, miss: this.miss }; }

  /** A key went down, t = where in the song the ear was. A key without a note costs nothing. Returns 'perfect', 'good' or null. */
  press(lane, t) {
    if (this.over || !Number.isFinite(t)) return null;
    let at = -1, near = GOOD;
    for (let i = this.from; i < this.notes.length && this.notes[i].t <= t + GOOD; i++) { const n = this.notes[i], off = Math.abs(n.t - t); if (n.state === OPEN && n.lane === lane && (off < near || at < 0 && off === near)) { at = i; near = off; } }
    if (at < 0) return null;
    const kind = near <= PERFECT ? 'perfect' : 'good'; this.notes[at].state = kind; this[kind]++;
    this.score += Math.round((kind === 'perfect' ? 300 : 100) * Math.min(3, 1 + Math.floor(this.combo / 10) * 0.5)); this.combo++; this.best = Math.max(this.best, this.combo);
    this.bad = 0; this.back++; if (this.lost && this.back >= RISE) this.turn(false);
    this.on.hit?.(at, kind); return kind;
  }

  /** Every frame. What has gone by is missed; at the end every note is counted, because the server compares the number. */
  update(t) {
    if (this.over || !Number.isFinite(t)) return;
    this.t = t; const end = t >= this.duration;
    for (let i = this.from; i < this.notes.length && (end || this.notes[i].t < t - GOOD); i++) if (this.notes[i].state === OPEN) this.pass(i, t);
    while (this.from < this.notes.length && this.notes[this.from].state !== OPEN) this.from++;
    if (end) { this.over = true; this.on.over?.(); }
  }
  pass(i, t) { this.notes[i].state = 'miss'; this.miss++; this.combo = this.back = 0; this.bad++; if (!this.lost && this.bad >= FALL) this.turn(true); this.on.miss?.(i, t - this.notes[i].t); }
  turn(lost) { this.lost = lost; this.bad = this.back = 0; this.on.lost?.(lost); }
}

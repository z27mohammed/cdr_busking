// Three clocks: the server's (every song starts at a moment of it), the page's (performance.now) and the sound card's (the notes
// are heard on that one). All songs share one bridge between them, so the parts of a band can't drift apart.

const DRIFT = 0.0001;   // two PCs may drift apart by this much: 0.1 ms a second
const GLIDE = 0.0015;   // s the bridge moves at each step, 20 times a second: far too little to hear
const SLIP = 0.12;      // s of error that is not made up bit by bit: the songs fade out and come back in at the right place
const PATIENCE = 4;     // steps such an error has to last

const AHEAD = 0.006;    // s the limiter holds everything back (it looks that far ahead)

const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));

export class Time {
  /** ctx: AudioContext or null (then the page's own clock has to do). now: () => ms */
  constructor(ctx, now = () => performance.now()) { this.ctx = ctx; this.now = now; this.forget(); this.reads = []; this.bridge = null; this.wrong = 0; this.turn = 0; this.lag = null; }

  // The server's clock ---------------------------------------------------------------
  forget() { this.low = -Infinity; this.high = Infinity; this.seen = 0; this.answers = 0; }
  /** The game answered with the server's time. It did so after we asked and before we heard, so the truth lies between two limits, and every answer narrows them. */
  answer(sent, server, got) {
    if (!(got >= sent && got - sent < 5000) || !Number.isFinite(server)) return;
    const age = (got - this.seen) * DRIFT, low = Math.max(this.low - age, server - got), high = Math.min(this.high + age, server - sent);
    if (this.answers && low > high + 1) this.forget(); // both can't be true: a clock was changed, so begin again
    this.low = this.answers ? low : server - got; this.high = this.answers ? high : server - sent; this.seen = got; this.answers++;
  }
  get known() { return this.answers > 0; }
  /** Server time in ms at a moment of the page's clock */
  server(at = this.now()) { return at + (this.low + this.high) / 2; }

  // The sound card's clock -------------------------------------------------------------
  get running() { return !!this.ctx && this.ctx.state === 'running' && this.reads.length > 0; }
  /** currentTime moves in steps: it can be behind, never ahead. So the furthest of the last readings is the right one. */
  read() {
    if (!this.ctx || this.ctx.state !== 'running') { this.reads = []; return; }
    const at = this.now(), ahead = this.ctx.currentTime - at / 1000;
    this.reads.push({ at, ahead });
    while (this.reads.length > 1 && at - this.reads[0].at > 1200) this.reads.shift();
    const late = this.reads.slice(-5), best = Math.max(...late.map((r) => r.ahead)); // the card stood still for a while: what was before no longer counts
    if (late.length === 5 && best < Math.max(...this.reads.map((r) => r.ahead)) - 0.03) this.reads = late;
    const lag = clamp(this.ctx.outputLatency || this.ctx.baseLatency || 0, 0, 0.3) + AHEAD; this.lag = this.lag === null ? lag : this.lag + (lag - this.lag) * 0.05;
  }
  card(at = this.now()) { let a = -Infinity; for (const r of this.reads) if (r.ahead > a) a = r.ahead; return at / 1000 + a; }

  /** About 20 times a second. loose: nothing sounds yet, so the bridge may move freely. Returns true when the songs have to come in again. */
  step(loose = false) {
    this.read(); if (!this.running || !this.known) return false;
    const at = this.now(), want = this.card(at) - this.server(at) / 1000;
    if (this.bridge === null || loose) { this.bridge = want; this.wrong = 0; return false; }
    const off = want - this.bridge;
    if (Math.abs(off) <= SLIP) { this.wrong = 0; this.bridge += clamp(off, -GLIDE, GLIDE); return false; }
    if (++this.wrong < PATIENCE) return false;
    this.bridge = want; this.wrong = 0; this.turn++; return true;
  }
  /** The card's time (s) at which a song that starts at server time `start` has its second 0 */
  zero(start) { return this.bridge + start / 1000; }
  /** Where in the song (ms) the ear is at a moment of the page's clock. Lanes and judgement go by this. */
  heard(start, at = this.now()) {
    if (this.running && this.bridge !== null && !this.wrong) return (this.card(at) - (this.lag || 0) - this.zero(start)) * 1000;
    return this.server(at) - start - (this.lag || 0) * 1000;
  }
}

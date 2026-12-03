// Injected before the app loads: a virtual clock for rAF, timers, Date,
// performance.now and every CSS/Web animation, so frames can be captured
// one by one at a steady frame rate however slow the screenshots are.
(() => {
  let vt = 0;
  const BASE = Date.UTC(2026, 11, 3, 12, 0, 0);
  const RealDate = Date;
  class VDate extends RealDate {
    constructor(...a) { a.length ? super(...a) : super(BASE + vt); }
    static now() { return BASE + vt; }
  }
  window.Date = VDate;
  performance.now = () => vt;

  // seeded random so every render is the same
  let seed = 7;
  Math.random = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };

  let rafs = [], rafId = 1;
  window.requestAnimationFrame = cb => { const id = rafId++; rafs.push([id, cb]); return id; };
  window.cancelAnimationFrame = id => { rafs = rafs.filter(r => r[0] !== id); };

  const timers = new Map(); let tid = 1;
  const add = (cb, ms, args, every) => { const id = tid++; timers.set(id, { at: vt + Math.max(0, +ms || 0), cb, args, every: every ? Math.max(1, +ms || 0) : 0 }); return id; };
  window.setTimeout = (cb, ms, ...args) => add(cb, ms, args, false);
  window.setInterval = (cb, ms, ...args) => add(cb, ms, args, true);
  window.clearTimeout = window.clearInterval = id => timers.delete(id);

  function runTimers() {
    for (;;) {
      let next = null;
      for (const [id, t] of timers) if (t.at <= vt && (!next || t.at < next[1].at)) next = [id, t];
      if (!next) return;
      const [id, t] = next;
      if (t.every) t.at += t.every; else timers.delete(id);
      try { typeof t.cb === 'function' ? t.cb(...t.args) : eval(t.cb); } catch (e) { console.error(e); }
    }
  }
  function stepAnimations(ms) {
    for (const a of document.getAnimations()) {
      if (a.playState === 'finished') continue;
      if (a.playState !== 'paused') a.pause();
      const t = (a.currentTime || 0) + ms;
      const end = a.effect?.getComputedTiming().endTime;
      if (Number.isFinite(end) && t >= end) { a.currentTime = end; a.finish(); }
      else a.currentTime = t;
    }
  }
  window.__advance = ms => {
    const step = 1000 / 60;
    for (let done = 0; done < ms - 0.01; done += step) {
      const d = Math.min(step, ms - done);
      vt += d;
      runTimers();
      stepAnimations(d);
      const list = rafs; rafs = [];
      for (const [, cb] of list) { try { cb(vt); } catch (e) { console.error(e); } }
    }
  };
  window.__now = () => vt;
  try {
    localStorage.setItem('tc-seen', '1');
    localStorage.setItem('tc-unit', 'C');
  } catch {}
})();

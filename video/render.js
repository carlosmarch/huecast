// Renders the Huecast reel frame by frame from the live app (demo mode).
//   node render.js [outDir] [--preview]
// Needs the repo served at http://localhost:8765 (python3 -m http.server 8765)
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const ORIGIN = 'http://localhost:8765/';
const FPS = 30, BPM = 100, BEAT = 60000 / BPM;      // 600 ms a beat
const W = 768, H = 432, SCALE = 2.5;                  // 1920 x 1080
const out = process.argv[2] || 'frames';
const preview = process.argv.includes('--preview');

const demo = q => `${ORIGIN}?demo&saved=1&${q}`;
const scenes = [
  // every cut jumps to a contrasting sky: dark, blazing, dark, bright...
  { beats: 4, url: demo('code=0&temp=-4&hour=23.4&wind=4&name=Reykjav%C3%ADk&wallpaper=info'), preroll: 600,
    cap: { text: 'The weather,' } },
  { beats: 4, url: demo('code=0&temp=41&hour=12.6&wind=12&name=Dubai&wallpaper=info'), preroll: 600,
    cap: { text: 'drawn as a picture.' } },
  { beats: 4, url: demo('code=95&temp=27&hour=20.2&wind=22&name=Manila&wallpaper=info'), preroll: 150,
    cap: { small: 'Light', text: 'The hour sets the light.' }, cues: [[0, 'thunder']] },
  { beats: 4, url: demo('code=75&temp=-7&hour=10.5&wind=10&name=Oslo&wallpaper=info'), preroll: 900,
    cap: { small: 'Particles', text: 'Snow falls on screen.' }, cues: [[0, 'snow']] },
  { beats: 4, url: demo('code=63&temp=15&hour=16.5&wind=28&name=Lisbon&wallpaper=info'), preroll: 900,
    cap: { small: 'Colour', text: 'The temperature paints the sky.' }, cues: [[0, 'rain']] },
  { beats: 5, url: demo('code=1&temp=23&hour=13&wind=8&name=Valencia'), preroll: 700, scrub: true,
    cap: { small: 'Timeline', text: 'Drag through the next 24 hours.' } },
  { beats: 5, url: demo('code=2&temp=18&hour=21&wind=8&name=Barcelona'), preroll: 700, search: true,
    cap: { small: 'Search', text: 'Any city on Earth.', scrim: true } },
  { beats: 4, url: demo('code=0&temp=11&hour=17.2&wind=5&name=Tokyo'), preroll: 500, wallpaper: true,
    cap: { small: 'Wallpaper', text: 'Keep it on your desktop.' } },
  { beats: 4, url: demo('code=0&temp=7&hour=7.6&wind=6&name=Kyoto'), preroll: 500, units: true,
    cap: { small: 'Units', text: '°C or °F. One tap.' } },
  { beats: 6, url: demo('code=0&temp=30&hour=19&wind=0&name=Huecast&wallpaper'), preroll: 0, card: true,
    cues: [[0, 'chime']] },
];

(async () => {
  fs.rmSync(out, { recursive: true, force: true });
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch();
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: preview ? 1 : SCALE, locale: 'en-GB', timezoneId: 'UTC' });
  await ctx.addInitScript({ path: path.join(__dirname, 'vtime.js') });
  // city search answers from a fixed file, so the render is repeatable
  const geo = fs.readFileSync(path.join(__dirname, 'geocode-tokyo.json'), 'utf8');
  await ctx.route(/geocoding-api\.open-meteo\.com/, r => r.fulfill({ contentType: 'application/json', body: geo, headers: { 'access-control-allow-origin': '*' } }));
  await ctx.route(/googletagmanager|google-analytics/, r => r.abort());
  const css = fs.readFileSync(path.join(__dirname, 'overlay.css'), 'utf8');
  const iconSvg = fs.readFileSync(path.join(__dirname, '..', 'icons', 'icon.svg'), 'utf8');

  const page = await ctx.newPage();
  page.on('pageerror', e => console.error('pageerror', e.message));
  const cues = [];
  let frameNo = 0, clock = 0;
  const step = 1000 / FPS;

  for (const [si, s] of scenes.entries()) {
    await page.goto(s.url, { waitUntil: 'networkidle' });
    await page.evaluate(() => document.fonts.ready);
    await page.addStyleTag({ content: css });
    await page.evaluate(({ s, iconSvg }) => {
      const r = document.createElement('div');
      r.id = 'reel';
      document.body.append(r);
      if (s.card) {
        r.innerHTML = `<div class="card" style="background:linear-gradient(120deg,#FFB400,#EB586F)">
          <div class="icon">${iconSvg}</div><h1>Huecast</h1>
          <p>The weather, drawn as a picture.</p><div class="url">huecast.app · Web & Mac</div></div>`;
      }
      r.insertAdjacentHTML('beforeend', '<div class="finger"></div>');
    }, { s, iconSvg });
    if (s.preroll) await page.evaluate(ms => window.__advance(ms), s.preroll);

    const dur = s.beats * BEAT, n = Math.round(dur / step);
    const actions = [];
    const at = (t, fn) => actions.push({ t, fn });
    const finger = (x, y, cls) => page.evaluate(({ x, y, cls }) => {
      const f = document.querySelector('#reel .finger');
      if (x != null) { f.style.left = x + 'px'; f.style.top = y + 'px'; }
      f.className = 'finger ' + cls;
    }, { x, y, cls });
    const cue = (t, name) => cues.push({ t: clock + t, name });
    cue(0, si === 0 ? 'boom' : 'hit');
    for (const [t, name] of s.cues || []) cue(t, name);

    if (s.cap) at(120, () => page.evaluate(c => {
      const words = c.text.split(' ').map((w, i) => `<span class="w" style="animation-delay:${i * 70}ms">${w}</span>`).join(' ');
      document.querySelector('#reel').insertAdjacentHTML('afterbegin',
        `<div class="cap ${c.low ? 'low' : ''} ${c.dark ? 'dark' : ''} ${c.scrim ? 'scrim' : ''}">${c.small ? `<small>${c.small}</small>` : ''}${words}</div>`);
    }, s.cap));

    if (s.scrub) {
      const box = await page.locator('#timeline-track').boundingBox();
      const y = box.y + box.height / 2;
      const x0 = box.x + 10, x1 = box.x + box.width - 10;
      at(300, async () => { await finger(x0, y, 'on'); });
      at(600, async () => { await page.mouse.move(x0, y); await page.mouse.down(); await finger(x0, y, 'on down'); cue(600, 'tap'); });
      const t0 = 700, t1 = 2500;
      let lastIdx = -1;
      for (let t = t0; t <= t1; t += step) {
        at(t, async () => {
          const k = (t - t0) / (t1 - t0);
          const e = k < .5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2;
          const x = x0 + (x1 - x0) * e;
          await page.mouse.move(x, y);
          await finger(x, y, 'on down');
          const idx = Math.floor(e * 24);
          if (idx !== lastIdx) { lastIdx = idx; cue(t, 'tick'); }
        });
      }
      at(2600, async () => { await page.mouse.up(); await finger(null, null, 'on'); });
      at(2900, async () => { await finger(null, null, ''); });
    }

    if (s.search) {
      const b = await page.locator('#btn-search').boundingBox();
      const bx = b.x + b.width / 2, by = b.y + b.height / 2;
      at(150, () => finger(bx, by, 'on'));
      at(400, async () => { await finger(bx, by, 'on down'); cue(400, 'tap'); });
      at(520, async () => { await page.$eval('#btn-search', e => e.click()); await finger(bx, by, ''); });
      [...'Tokyo'].forEach((ch, i) => at(900 + i * 130, async () => { await page.keyboard.type(ch); cue(900 + i * 130, 'key'); }));
      at(2300, async () => {
        const row = page.locator('#search-results [data-go]').first();
        const rb = await row.boundingBox();
        if (rb) { s._row = [rb.x + rb.width * .35, rb.y + rb.height / 2]; await finger(...s._row, 'on'); }
      });
      at(2650, async () => { if (s._row) { await finger(...s._row, 'on down'); cue(2650, 'tap'); } });
    }

    if (s.wallpaper) {
      const px = W * 0.72, py = H * 0.35;
      at(300, () => finger(px, py, 'on'));
      at(500, async () => { await page.mouse.move(px, py); await page.mouse.down(); await finger(px, py, 'on down'); cue(500, 'press'); });
      at(1250, async () => { await page.mouse.up(); await finger(px, py, 'on'); cue(1150, 'whoosh'); });
      at(1600, () => finger(px, py, ''));
    }

    if (s.units) {
      const b = await page.locator('#temp').boundingBox();
      const tx = b.x + b.width / 2, ty = b.y + b.height / 2;
      at(500, () => finger(tx, ty, 'on'));
      at(900, async () => { await finger(tx, ty, 'on down'); cue(900, 'tap'); });
      at(1000, async () => { await page.$eval('#temp', e => e.click()); await finger(tx, ty, 'on'); cue(1000, 'roll'); });
      at(1900, async () => { await finger(tx, ty, 'on down'); cue(1900, 'tap'); });
      at(2000, async () => { await page.$eval('#temp', e => e.click()); await finger(tx, ty, 'on'); cue(2000, 'roll'); });
      at(2400, () => finger(tx, ty, ''));
    }

    at(0, () => page.evaluate(() => {
      document.querySelector('#reel').insertAdjacentHTML('beforeend', '<div class="flash"></div>');
      document.body.classList.add('punch');
    }));

    actions.sort((a, b) => a.t - b.t);
    for (let i = 0; i < n; i++) {
      const t = i * step;
      while (actions.length && actions[0].t <= t + 0.01) await actions.shift().fn();
      if (!preview || i === Math.round(n * 0.75)) {
        await page.screenshot({ path: path.join(out, preview ? `scene${si}.jpg` : `${String(frameNo).padStart(5, '0')}.jpg`), type: 'jpeg', quality: 95 });
      }
      frameNo++;
      await page.evaluate(ms => window.__advance(ms), step);
    }
    clock += dur;
    console.log(`scene ${si} done, ${frameNo} frames`);
  }
  fs.writeFileSync(path.join(out, 'cues.json'), JSON.stringify({ duration: clock, bpm: BPM, cues }, null, 1));
  await browser.close();
})();

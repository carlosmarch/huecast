// Renders the Huecast reel frame by frame from the live app (demo mode),
// filmed through video/stage.html: type cards, close-ups, a match-cut montage and the end card.
//   node render.js [outDir] [--preview]
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const STAGE = 'http://localhost:8765/video/stage.html';
const FPS = 30, BPM = 120, BEAT = 60000 / BPM;       // 500 ms = 15 frames a beat
const W = 768, H = 432, SCALE = 2.5;                  // 1920 x 1080
const out = process.argv[2] || 'frames';
const preview = process.argv.includes('--preview');
const F = 1000 / FPS;

const app = q => `demo&saved=1&${q}`;
const stage = (mode, p = {}) => `${STAGE}?${new URLSearchParams({ mode, ...p })}`;

// skies: vivid colour pairs (temperature × hour) and the strongest weather
const SKY = {
  heat: 'code=0&temp=38&hour=13&wind=12&name=Dubai',
  rain: 'code=65&rain=60&temp=1&hour=12&wind=50&name=Lisbon',
  snow: 'code=75&snow=8&temp=-20&hour=15&wind=25&name=Oslo',
  storm: 'code=99&rain=40&temp=35&hour=19.8&wind=40&name=Manila',
  fog: 'code=45&vis=100&temp=-10&hour=7.3&wind=2&name=London',
  dusk: 'code=0&temp=12&hour=19.3&wind=4&name=Cape%20Town',
  night: 'code=0&temp=-20&hour=4.5&wind=2&name=Reykjav%C3%ADk',
  dawn: 'code=0&temp=7&hour=7.6&wind=6&name=Kyoto',
};
// the solid sun and the full colour of the sky for the cold open and the montage:
// no grey veil, and the sky
// heavy weather lays over it, graded back up (the app drains colour in bad weather)
const WEATHERY = ['rain', 'snow', 'storm', 'fog'];
const VIVID = sky => '.sun.is-veiled{background:#fff!important;filter:none!important}.sky__darken{opacity:0!important}' +
  `.sky{filter:saturate(${WEATHERY.includes(sky) ? 2.1 : 1.15}) contrast(1.06)}`;

/* A saved scene for the timeline shot: snow in every hour of the next day
   (demo mode makes up random weather after the first hours). The app opens
   a saved scene's whole forecast when its link matches a pin */
function snowyScene(q) {
  const p = new URLSearchParams(`saved=1&${q}`);
  p.sort();
  const now = Date.UTC(2026, 11, 3, 12) / 1000;
  const offset = Math.round((22.5 - 12) * 3600);
  const hours = [{ time: now, temp: -3, code: 75, isDay: false, wind: 10, data: { snow: 4 }, isNow: true }];
  const codes = [75, 75, 73, 75, 86, 73, 71, 73, 75, 85, 73, 71, 71, 73, 75, 86, 75, 73, 73, 75, 86, 75, 73, 75];
  for (let i = 0; i < 24; i++) {
    const t = now - (now % 3600) + 3600 * (i + 1);
    const lh = new Date((t + offset) * 1000).getUTCHours();
    hours.push({ time: t, temp: -6 + Math.sin(((lh - 9) / 24) * Math.PI * 2) * 5, code: codes[i], isDay: lh >= 7 && lh < 20,
      wind: 12, data: { snow: [1, 2.5, 4, 6][i % 4] } });
  }
  return { name: 'Tromsø', label: 'Tromsø', demo: p.toString(), forecast: { offset, hours }, selected: 0 };
}

const scenes = [];
// 1. Cold open: a word, then its sky, on every beat; solid suns first
for (const [word, sky] of [['Heat.', 'heat'], ['Rain.', 'rain'], ['Snow.', 'snow'], ['Storm.', 'storm'], ['Fog.', 'fog'], ['Dusk.', 'dusk']]) {
  scenes.push({ frames: 7, url: stage('type', { text: word }), cue: 'type' });
  scenes.push({ frames: 8, url: stage('full', { src: app(SKY[sky] + '&wallpaper'), z: 1.25, ty: '82px', push: 1.04, dur: 270 }), preroll: 1200, cue: sky === 'dusk' ? 'dawn' : sky, vivid: sky });
}
// 2. The line
scenes.push({ beats: 1, url: stage('type', { text: 'The weather,' }), cue: 'type' });
scenes.push({ beats: 1, url: stage('type', { text: '<em>drawn.</em>', theme: 'light' }), cue: 'type' });
// 3. Match cuts: the sun stays, the sky changes on every beat
for (const sky of ['night', 'heat', 'storm', 'snow', 'dawn', 'rain', 'fog', 'dusk']) {
  scenes.push({ beats: 1, url: stage('full', { src: app(SKY[sky] + '&wallpaper=info'), z: 1.0, push: 1.03, dur: 500 }), preroll: 1200, cue: 'm-' + sky, vivid: sky });
}
// 4. Timeline
scenes.push({ beats: 1, url: stage('type', { text: 'Drag through <em>time.</em>' }), cue: 'type' });
const TROMSO = 'code=75&snow=4&temp=-3&hour=22.5&wind=10&name=Troms%C3%B8';
scenes.push({ beats: 5, url: stage('framed', { src: app(TROMSO), s: .8, push: 1.03, dur: 2500 }), preroll: 900, scrub: true,
  css: '.sky{filter:saturate(1.6)}', pin: snowyScene(TROMSO) });
// 5. Search
scenes.push({ beats: 1, url: stage('type', { text: 'Any city.', theme: 'light' }), cue: 'type' });
scenes.push({ beats: 4, url: stage('framed', { src: app('code=2&temp=2&hour=23.5&wind=8&name=Barcelona'), s: .8, push: 1.03, dur: 2000 }), preroll: 700, search: true });
// 6. Wallpaper
scenes.push({ beats: 1, url: stage('type', { text: 'Your wallpaper.' }), cue: 'type' });
// a long press turns on wallpaper mode, then the window grows until the sky is the whole frame
scenes.push({ beats: 6, url: stage('framed', { src: app('code=0&temp=32&hour=19.6&wind=2&name=Seville'), desk: 1, s: .8, push: 1, dur: 3000 }), preroll: 500, wallpaper: true });
// 7. End card
scenes.push({ beats: 6, url: stage('card'), cue: 'logo' });

(async () => {
  fs.rmSync(out, { recursive: true, force: true });
  fs.mkdirSync(out, { recursive: true });
  const browser = await chromium.launch();
  const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: preview ? 1 : SCALE, locale: 'en-GB', timezoneId: 'UTC' });
  await ctx.addInitScript({ path: path.join(__dirname, 'vtime.js') });
  // city search answers from a fixed file, so the render is repeatable
  const geo = fs.readFileSync(path.join(__dirname, 'geocode-tokyo.json'), 'utf8');
  await ctx.route(/geocoding-api\.open-meteo\.com/, r => r.fulfill({ contentType: 'application/json', body: geo, headers: { 'access-control-allow-origin': '*' } }));
  await ctx.route(/googletagmanager|google-analytics|\/\/api\.open-meteo\.com/, r => r.abort());

  // the repo is served straight from disk, no web server needed
  const root = path.join(__dirname, '..');
  const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.png': 'image/png', '.json': 'application/json', '.webmanifest': 'application/manifest+json', '.ico': 'image/x-icon' };
  await ctx.route('http://localhost:8765/**', r => {
    let p = decodeURIComponent(new URL(r.request().url()).pathname);
    if (p.endsWith('/')) p += 'index.html';
    const file = path.join(root, p);
    if (!file.startsWith(root) || !fs.existsSync(file)) return r.fulfill({ status: 404, body: '' });
    r.fulfill({ body: fs.readFileSync(file), contentType: types[path.extname(file)] || 'application/octet-stream' });
  });
  await ctx.route(/\/sw\.js$/, r => r.fulfill({ status: 404, body: '' }));

  const page = await ctx.newPage();
  page.on('pageerror', e => console.error('pageerror', e.message));
  const cues = [];
  let frameNo = 0, clock = 0;
  const advance = ms => Promise.all(page.frames().map(f => f.evaluate(ms => window.__advance?.(ms), ms).catch(() => {})));

  for (const [si, s] of scenes.entries()) {
    if (s.pin) await page.evaluate(pin => localStorage.setItem('tc-pins', JSON.stringify([pin])), s.pin);
    await page.goto(s.url, { waitUntil: 'networkidle' });
    await page.evaluate(() => document.fonts.ready);
    const appFrame = page.frames().find(f => f !== page.mainFrame());
    if (appFrame) {
      await appFrame.evaluate(() => document.fonts.ready);
      await appFrame.addStyleTag({ content: '.search__empty{visibility:hidden}' + (s.vivid ? VIVID(s.vivid) : '') + (s.css || '') });
    }
    if (s.preroll) {
      // the stage camera must not move during the preroll: advance the app only
      await appFrame.evaluate(ms => window.__advance(ms), s.preroll);
    }

    const n = s.frames || Math.round(s.beats * BEAT / F);
    const dur = n * F;
    const actions = [];
    const at = (t, fn) => actions.push({ t, fn });
    const finger = (x, y, cls) => page.evaluate(({ x, y, cls }) => {
      const f = document.querySelector('.finger');
      if (x != null) { f.style.left = x + 'px'; f.style.top = y + 'px'; }
      f.className = 'finger ' + cls;
    }, { x, y, cls });
    const cue = (t, name) => cues.push({ t: clock + t, name });
    const box = sel => appFrame.locator(sel).first().boundingBox();
    if (s.cue) cue(0, s.cue);

    if (s.scrub) {
      let lastIdx = -1;
      const t0 = 450, t1 = 2150;
      at(150, async () => { const b = await box('#timeline-track'); await finger(b.x + b.width * 0.04, b.y + b.height / 2, 'on'); });
      at(400, async () => {
        const b = await box('#timeline-track');
        const x = b.x + b.width * 0.04, y = b.y + b.height / 2;
        await page.mouse.move(x, y); await page.mouse.down(); await finger(x, y, 'on down'); cue(400, 'tap');
      });
      for (let t = t0; t <= t1; t += F) {
        at(t, async () => {
          const k = (t - t0) / (t1 - t0);
          const e = k < .5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2;
          const b = await box('#timeline-track');
          const x = b.x + b.width * (0.04 + 0.9 * e), y = b.y + b.height / 2;
          await page.mouse.move(x, y);
          await finger(x, y, 'on down');
          const idx = Math.floor(e * 22);
          if (idx !== lastIdx) { lastIdx = idx; cue(t, 'tick'); }
        });
      }
      at(2250, async () => { await page.mouse.up(); await finger(null, null, 'on'); });
    }

    if (s.search) {
      at(0, () => appFrame.$eval('#btn-search', e => e.click()));
      [...'Tokyo'].forEach((ch, i) => at(300 + i * 110, async () => { await appFrame.locator('#search-input').press(ch === ch.toUpperCase() ? `Shift+${ch}` : ch); cue(300 + i * 110, 'key'); }));
      at(1350, async () => { const b = await box('#search-results [data-go]'); if (b) { s._row = [b.x + b.width * .3, b.y + b.height / 2]; await finger(...s._row, 'on'); } });
      at(1650, async () => { if (s._row) { await finger(...s._row, 'on down'); cue(1650, 'tap'); } });
      at(1800, async () => { if (s._row) await finger(...s._row, 'on'); });
    }

    if (s.wallpaper) {
      const px = W * 0.7, py = H * 0.42;
      at(150, () => finger(px, py, 'on'));
      at(300, async () => { await page.mouse.move(px, py); await page.mouse.down(); await finger(px, py, 'on down'); cue(300, 'press'); });
      at(1000, async () => { await page.mouse.up(); await finger(px, py, 'on'); cue(900, 'whoosh'); });
      at(1300, () => finger(px, py, ''));
      at(1450, async () => { await page.evaluate(() => document.body.classList.add('expand')); cue(1450, 'whoosh'); });
    }

    actions.sort((a, b) => a.t - b.t);
    for (let i = 0; i < n; i++) {
      const t = i * F;
      while (actions.length && actions[0].t <= t + 0.01) await actions.shift().fn();
      if (!preview || i === Math.floor(n * 0.7)) {
        await page.screenshot({ path: path.join(out, preview ? `scene${String(si).padStart(2, '0')}.jpg` : `${String(frameNo).padStart(5, '0')}.jpg`), type: 'jpeg', quality: 95 });
      }
      frameNo++;
      await advance(F);
    }
    clock += dur;
    if (!preview) process.stdout.write(`${si} `);
  }
  fs.writeFileSync(path.join(out, 'cues.json'), JSON.stringify({ duration: clock, bpm: BPM, cues }, null, 1));
  console.log(`\n${frameNo} frames, ${(clock / 1000).toFixed(2)} s`);
  await browser.close();
})();

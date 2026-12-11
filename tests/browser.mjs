// Prova completa nel browser: il tavolo (Godot web) + telefoni, collegati con la rete "locale" (BroadcastChannel).
// I telefoni rispondono da soli toccando la prima scelta valida: serve a provare tutto il giro TV <-> telefoni.
// node tests/browser.mjs [cartella build] [cartella foto] [telefoni] [secondi]
import { createRequire } from 'module';
const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PW || 'playwright');
import http from 'http';
import fs from 'fs';
import path from 'path';

const dir = path.resolve(process.argv[2] || 'build/web');
const out = path.resolve(process.argv[3] || '/tmp/prova_web');
const NT = Number(process.argv[4] || 3);
const DURATA = Number(process.argv[5] || 120) * 1000;
fs.mkdirSync(out, { recursive: true });
const tipi = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream',
  '.css': 'text/css', '.ttf': 'font/ttf', '.webp': 'image/webp', '.png': 'image/png', '.json': 'application/json' };
const srv = http.createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0]);
  if (p.endsWith('/')) p += 'index.html';
  const f = path.join(dir, p);
  if (!fs.existsSync(f)) { res.writeHead(404); res.end(); return; }
  res.writeHead(200, { 'Content-Type': tipi[path.extname(f)] || 'application/octet-stream' });
  fs.createReadStream(f).pipe(res);
}).listen(8766);

const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] });
const ctx = await browser.newContext();
const errori = [];
const tv = await ctx.newPage();
await tv.setViewportSize({ width: 1920, height: 1080 });
tv.setDefaultTimeout(180000);
tv.on('console', (m) => { if (m.type() === 'error') errori.push('TV: ' + m.text()); });
tv.on('pageerror', (e) => errori.push('TV pageerror: ' + e.message));
await tv.goto(`http://localhost:8766/index.html?rete=locale&subito&noschermo&sala=1&solo_ia=1&giocatori=5&parti=${NT}&attesa=0.2${process.env.EXTRA || ''}`);
let codice = '';
for (let i = 0; i < 240 && !codice; i++) {
  await tv.waitForTimeout(1000);
  codice = await tv.evaluate(() => window.FR?.codice?.() || '');
}
console.log('codice stanza', codice);
await tv.waitForTimeout(2000);
await tv.screenshot({ path: `${out}/tv_sala.png` });
const nomi = ['Stefano', 'Lina', 'Gigi', 'Chiara'];
const tel = [];
for (let i = 0; i < NT; i++) {
  const p = await ctx.newPage();
  await p.setViewportSize({ width: 390, height: 844 });
  p.on('pageerror', (e) => errori.push(`tel${i} pageerror: ` + e.message));
  p.on('console', (m) => { if (m.type() === 'error') errori.push(`tel${i}: ` + m.text()); });
  await p.addInitScript((n) => localStorage.setItem('junta_nome', n), nomi[i]);
  if (i === 0 && process.env.SELFIE) await p.addInitScript((f) => localStorage.setItem('junta_selfie', f), fs.readFileSync(process.env.SELFIE, 'utf8'));
  await p.goto(`http://localhost:8766/telefono.html?s=${codice}&rete=locale`);
  for (let k = 0; k < 30; k++) {
    await p.waitForTimeout(1000);
    if (await p.$('#nome') || await p.$('#via')) break;
  }
  if (await p.$('#nome')) {
    await p.fill('#nome', nomi[i]);
    await p.click('#vai');
  }
  await p.waitForTimeout(1500);
  tel.push(p);
}
await tv.waitForTimeout(3000);
await tv.screenshot({ path: `${out}/tv_inizio.png` });
await tel[0].screenshot({ path: `${out}/tel_inizio.png`, fullPage: true });
// i telefoni rispondono da soli
const t0 = Date.now();
let foto = 0;
let risposte = 0;
let fotoMappa = 0;
while (Date.now() - t0 < DURATA) {
  for (let i = 0; i < tel.length; i++) {
    const p = tel[i];
    if (fotoMappa < 3 && await p.$('#mappina')) {
      await p.waitForTimeout(400);
      await p.screenshot({ path: `${out}/mappa_${fotoMappa}.png`, fullPage: true });
      fotoMappa++;
    }
    const fatto = await p.evaluate(() => {
      const voto = [...document.querySelectorAll('[data-fonte]')];
      if (voto.length) {
        if (!document.querySelector('[data-fonte].sel') || false) { voto.forEach((e) => e.click()); return 'fonti'; }
        const b = document.querySelector('[data-voto]:not([disabled])');
        if (b) { b.click(); return 'voto'; }
      }
      const cv = document.getElementById('mappina');
      if (cv && cv._punti && cv._punti.length) {
        const r = cv.getBoundingClientRect();
        const [x, y] = cv._punti[Math.floor(Math.random() * cv._punti.length)];
        for (const t of ['pointerdown', 'pointerup']) cv.dispatchEvent(new PointerEvent(t, { pointerId: 7, clientX: r.left + x, clientY: r.top + y, bubbles: true }));
        return 'mappa';
      }
      for (const s of ['#proponi:not([disabled])', '#deposita:not([disabled])', '#nodep', '[data-dest]', '[data-opz]', '[data-voto]:not([disabled])']) {
        const e = document.querySelector(s);
        if (e) { e.click(); return s; }
      }
      return '';
    });
    if (fatto) risposte++;
    if (fatto === 'voto' || fatto === '[data-opz]') await p.waitForTimeout(150);
  }
  await tv.waitForTimeout(700);
  if ((Date.now() - t0) > foto * 30000) {
    await tv.screenshot({ path: `${out}/tv_${foto}.png` });
    await tel[0].screenshot({ path: `${out}/tel0_${foto}.png`, fullPage: true });
    await tel[1 % tel.length].screenshot({ path: `${out}/tel1_${foto}.png` });
    foto++;
  }
}
console.log('risposte dai telefoni:', risposte);
console.log('errori:', errori.length ? errori.slice(0, 20).join('\n') : 'nessuno');
await browser.close();
srv.close();

// Prova della partita online da casa: una TV che ospita e un secondo schermo che entra con il link «da casa».
import http from 'http'; import fs from 'fs'; import path from 'path'; import { createRequire } from 'module';
const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PW || 'playwright');
const dir = path.resolve(process.argv[2] || 'build/web');
const out = process.argv[3] || '/tmp/casa';
const DURATA = Number(process.argv[4] || 120) * 1000;
fs.mkdirSync(out, { recursive: true });
const tipi = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.webp': 'image/webp', '.png': 'image/png', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.json': 'application/json' };
http.createServer((q, r) => { let p = decodeURIComponent(q.url.split('?')[0]); if (p.endsWith('/')) p += 'index.html'; const f = path.join(dir, p); if (!fs.existsSync(f)) { r.writeHead(404); r.end(); return; } r.writeHead(200, { 'Content-Type': tipi[path.extname(f)] || 'application/octet-stream', 'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' }); fs.createReadStream(f).pipe(r); }).listen(8768);
const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const ctx = await browser.newContext();
const errori = [];
const tv = await ctx.newPage();
await tv.setViewportSize({ width: 1600, height: 900 });
tv.on('pageerror', (e) => errori.push('TV: ' + e.message));
tv.on('console', (m) => { if (m.type() === 'error' || /SCRIPT ERROR/.test(m.text())) errori.push('TV: ' + m.text()); });
await tv.goto(`http://localhost:8768/index.html?rete=locale&subito&noschermo&sala=1&solo_ia=1&giocatori=5&parti=1&attesa=0.2&lento=0.5${process.env.EXTRA || ""}`);
let codice = '';
for (let i = 0; i < 240 && !codice; i++) { await tv.waitForTimeout(1000); codice = await tv.evaluate(() => window.FR?.codice?.() || ''); }
console.log('codice', codice);
const casa = await ctx.newPage();
await casa.setViewportSize({ width: 1600, height: 900 });
casa.on('pageerror', (e) => errori.push('casa: ' + e.message));
casa.on('console', (m) => { if (m.type() === 'error' || /SCRIPT ERROR/.test(m.text())) errori.push('casa: ' + m.text()); });
await casa.goto(`http://localhost:8768/index.html?s=${codice}&rete=locale&subito&noschermo&nome=Ospite&entra_subito&autotu=1.5`);
const t0 = Date.now(); let n = 0;
while (Date.now() - t0 < DURATA) {
  await casa.waitForTimeout(DURATA / 6);
  await casa.screenshot({ path: `${out}/casa_${n}.png` });
  await tv.screenshot({ path: `${out}/tv_${n}.png` });
  n++;
}
console.log('errori:', errori.length ? errori.slice(0, 15).join('\n') : 'nessuno');
await browser.close(); process.exit(0);

// Piccoli suoni sintetici (niente file audio): avvisi, banconote, aerei, bombe e cannonate del Golpe.
let ctx = null;
export function sbloccaAudio() {
  try {
    if (!ctx) ctx = new (window.AudioContext || window.webkitAudioContext)();
    if (ctx.state === 'suspended') ctx.resume();
  } catch (e) { /* ok */ }
}
function nota(freq, da, durata, tipo = 'sine', vol = 0.18) {
  if (!ctx) return;
  const o = ctx.createOscillator();
  const g = ctx.createGain();
  o.type = tipo;
  o.frequency.value = freq;
  const t = ctx.currentTime + da;
  g.gain.setValueAtTime(0, t);
  g.gain.linearRampToValueAtTime(vol, t + 0.02);
  g.gain.exponentialRampToValueAtTime(0.001, t + durata);
  o.connect(g); g.connect(ctx.destination);
  o.start(t); o.stop(t + durata + 0.05);
}
function rumore(da, durata, vol = 0.3, filtro = 800) {
  if (!ctx) return;
  const n = Math.floor(ctx.sampleRate * durata);
  const buf = ctx.createBuffer(1, n, ctx.sampleRate);
  const d = buf.getChannelData(0);
  for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, 2);
  const src = ctx.createBufferSource();
  src.buffer = buf;
  const f = ctx.createBiquadFilter();
  f.type = 'lowpass';
  f.frequency.value = filtro;
  const g = ctx.createGain();
  g.gain.value = vol;
  src.connect(f); f.connect(g); g.connect(ctx.destination);
  src.start(ctx.currentTime + da);
}
// fruscio morbido di carta che scivola (niente colpo secco all'inizio)
function fruscio(da, durata, vol = 0.07) {
  if (!ctx) return;
  const n = Math.floor(ctx.sampleRate * durata);
  const buf = ctx.createBuffer(1, n, ctx.sampleRate);
  const d = buf.getChannelData(0);
  for (let i = 0; i < n; i++) d[i] = Math.random() * 2 - 1;
  const src = ctx.createBufferSource();
  src.buffer = buf;
  const f = ctx.createBiquadFilter();
  f.type = 'bandpass';
  const t = ctx.currentTime + da;
  f.frequency.setValueAtTime(2600, t);
  f.frequency.linearRampToValueAtTime(1500, t + durata);
  f.Q.value = 0.8;
  const g = ctx.createGain();
  g.gain.setValueAtTime(0, t);
  g.gain.linearRampToValueAtTime(vol, t + durata * 0.45);
  g.gain.linearRampToValueAtTime(0, t + durata);
  src.connect(f); f.connect(g); g.connect(ctx.destination);
  src.start(t); src.stop(t + durata + 0.05);
}
function motore(da, durata) {
  if (!ctx) return;
  const o = ctx.createOscillator();
  const g = ctx.createGain();
  o.type = 'sawtooth';
  const t = ctx.currentTime + da;
  o.frequency.setValueAtTime(70, t);
  o.frequency.linearRampToValueAtTime(95, t + durata / 2);
  o.frequency.linearRampToValueAtTime(60, t + durata);
  g.gain.setValueAtTime(0, t);
  g.gain.linearRampToValueAtTime(0.06, t + durata / 2);
  g.gain.linearRampToValueAtTime(0, t + durata);
  o.connect(g); g.connect(ctx.destination);
  o.start(t); o.stop(t + durata + 0.05);
}
const SUONI = {
  aereo: () => { motore(0, 3.0); for (let i = 0; i < 6; i++) rumore(1.6 + i * 0.1, 0.9, 0.35, 500); },
  cannone: () => { for (let i = 0; i < 3; i++) { rumore(i * 0.3, 0.4, 0.4, 300); rumore(1.0 + i * 0.3, 0.8, 0.35, 600); } },
  spari: () => { for (let i = 0; i < 7; i++) rumore(i * 0.11 + Math.random() * 0.05, 0.12, 0.25, 2500); },
  soldi: () => { for (let i = 0; i < 4; i++) nota(1400 + Math.random() * 600, i * 0.07, 0.08, 'triangle', 0.05); },
  volo: () => fruscio(0, 0.7),
  tamburo: () => { for (let i = 0; i < 8; i++) rumore(i * 0.06, 0.08, 0.25, 400); nota(196, 0.5, 0.4, 'square', 0.06); },
  ribelle: () => { nota(220, 0, 0.25, 'sawtooth', 0.08); nota(330, 0.2, 0.4, 'sawtooth', 0.08); },
  tocca: () => nota(660, 0, 0.12, 'triangle'),
  turno: () => { nota(523, 0, 0.18, 'triangle'); nota(784, 0.16, 0.3, 'triangle'); },
  voto: () => { nota(392, 0, 0.2, 'square', 0.07); nota(392, 0.22, 0.2, 'square', 0.07); },
  si: () => { nota(523, 0, 0.2); nota(659, 0.15, 0.2); nota(784, 0.3, 0.45); },
  no: () => { nota(330, 0, 0.3, 'sawtooth', 0.09); nota(247, 0.25, 0.6, 'sawtooth', 0.09); },
  carta: () => nota(880, 0, 0.08, 'triangle', 0.1),
  fine: () => { [523, 659, 784, 1047].forEach((f, i) => nota(f, i * 0.18, 0.5)); },
};
export function suona(n) { try { sbloccaAudio(); SUONI[n]?.(); } catch (e) { /* ok */ } }

// Piccoli suoni sintetici (niente file audio): avvisi per il turno, il voto, l'esito della missione.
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
const SUONI = {
  tocca: () => nota(660, 0, 0.12, 'triangle'),
  turno: () => { nota(523, 0, 0.18, 'triangle'); nota(784, 0.16, 0.3, 'triangle'); },
  voto: () => { nota(392, 0, 0.2, 'square', 0.07); nota(392, 0.22, 0.2, 'square', 0.07); },
  si: () => { nota(523, 0, 0.2); nota(659, 0.15, 0.2); nota(784, 0.3, 0.45); },
  no: () => { nota(330, 0, 0.3, 'sawtooth', 0.09); nota(247, 0.25, 0.6, 'sawtooth', 0.09); },
  carta: () => nota(880, 0, 0.08, 'triangle', 0.1),
  fine: () => { [523, 659, 784, 1047].forEach((f, i) => nota(f, i * 0.18, 0.5)); },
};
export function suona(n) { try { sbloccaAudio(); SUONI[n]?.(); } catch (e) { /* ok */ } }

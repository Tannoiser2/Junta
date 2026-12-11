// Junta - il telefono del giocatore: entra nella stanza, tiene in segreto mano, soldi e conto svizzero,
// e risponde alle domande del gioco toccando le carte. Niente mappa: quella è sulla TV.
// Le regole girano sulla TV: qui arrivano lo stato pubblico e, velati, i miei segreti e le mie domande.
import { creaRete, RADICE, vela, svela } from './rete.js';
import { sbloccaAudio, suona } from './suoni.js';

const q = new URLSearchParams(location.search);
const app = document.getElementById('app');
const MAX = 7;
let rete = null;
let codice = (q.get('s') || '').toUpperCase().replace(/[^A-Z]/g, '');
let uid = '';
let nome = localStorage.getItem('junta_nome') || '';
let slot = -1;
let S = null;          // stato mandato dalla TV
let mio = null;        // i miei segreti (mano, soldi, conto, domande)
let io = -1;           // il mio posto nella partita
let selFonti = [];
let selEvento = '';
let selSoldi = [];
let bil = {};
let destN = {};
let domVista = -1;
let inviate = {};
let consigliSi = localStorage.getItem('junta_consigli') !== 'no';
let ingrandita = '';
let regala = { a: -1, q: 1 };

const NOMI_UFF = { presidente: 'Presidente', ministro: 'Ministro degli Interni', ammiraglio: 'Ammiraglio', aviazione: 'Aviazione',
  generale1: 'Generale 1ª Brigata', generale2: 'Generale 2ª Brigata', generale3: 'Generale 3ª Brigata' };
const FASI = ['Elezione del primo Presidente', '1. Pescare carte', '2. Incarichi', '3. Aiuti dall\'estero', '4. Il Bilancio', '5. La località',
  '6. Assassinii', '7. Attività bancaria', '8. Colpo di Stato', '9. Fine del round', 'Fine della partita'];
const CONSIGLI = {
  carta_libera: 'Le Influenze messe in gioco ora danno voti in ogni votazione. Le Donazioni danno subito una banconota.',
  candidato: 'Chi non si candida difficilmente governa: il Presidente decide come spartire gli aiuti.',
  elezione: 'Tocca le carte da usare (si illuminano), poi il candidato. Le carte Voto si consumano, le Influenze restano.',
  bilancio: 'Approva se ti danno una parte ragionevole; bocciarlo crea un pretesto per il Golpe.',
  ufficio: 'Ai fedeli i posti che contano: il Ministro ha la Squadra della Morte e può imporre il bilancio.',
  luogo: 'Con molti soldi in tasca la Banca è l\'unico modo per salvarli... ed è proprio lì che ti cercano.',
  attentato: 'Colpisci chi ha appena ricevuto molto: prendi tutti i soldi che ha in tasca.',
  dove: 'Chi ha tante banconote in tasca spesso va in banca. Chi prepara un golpe va al Quartier Generale.',
  banca: 'Deposita quasi tutto: tieni solo quello che serve per pagare gli assassini.',
  golpe: 'Serve forza: le unità dei tuoi incarichi, le carte che portano gente in piazza e alleati veri.',
  golpe_azione: 'Una sola pila si muove per fase. Paracadutisti, Marines e carte non contano come movimento.',
  dest: 'Punta ai cinque Centri di Potere: Banca, Parlamento, Palazzo, Radio, Stazione Ferroviaria.',
  fazione: 'Vince chi ha 3 centri di potere su 5: il bastardo sta con chi vince.',
  plotone: 'Il fucilato ti dà tutti i soldi che ha in tasca.',
};

function esc(s) { return String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])); }
function img(n) { return `img/${n}.webp`; }
function chiave() { return uid + ':' + codice; }
function somma(a) { return (a || []).reduce((x, y) => x + Number(y), 0); }
function testata() {
  const g = S && S.P && io >= 0 ? S.P.g[io] : null;
  const st = g ? `<img src="${img('famiglie/' + g.f)}" alt="">` : '';
  return `<div class="testata">${st}<h1>JUNTA</h1><div class="chi">${esc(nome)}${codice ? '<br><span class="tenue">stanza ' + esc(codice) + '</span>' : ''}</div></div>`;
}
function atto(k, dati) {
  if (slot < 0) return Promise.resolve();
  return rete.push(`${RADICE}/${codice}/acts`, { s: slot, k, v: vela(JSON.stringify(dati), chiave()) });
}

// ------------------------------------------------------------------ ingresso
function schermataCodice(msg = '') {
  app.innerHTML = `${testata()}<div class="carta centro"><h2>Codice della stanza</h2>
    <p>Scrivi le quattro lettere che vedi sulla TV.</p><input id="cod" maxlength="4" autocapitalize="characters" autocomplete="off">
    <button class="forte" id="vai">ENTRA</button><p class="tenue">${esc(msg)}</p></div>`;
  document.getElementById('vai').onclick = () => {
    const c = document.getElementById('cod').value.toUpperCase().replace(/[^A-Z]/g, '');
    if (c.length === 4) location.href = 'telefono.html?s=' + c + (q.get('rete') ? '&rete=' + q.get('rete') : '');
  };
}
function schermataNome(msg = '') {
  app.innerHTML = `${testata()}<div class="carta centro"><h2>Il nome della tua famiglia</h2>
    <p>Come ti chiamano in Parlamento?</p><input id="nome" maxlength="12" value="${esc(nome)}" autocomplete="off">
    <button class="forte" id="vai">ENTRA IN PARLAMENTO</button><p class="tenue">${esc(msg)}</p></div>`;
  document.getElementById('vai').onclick = () => {
    const n = document.getElementById('nome').value.trim().slice(0, 12);
    if (!n) return;
    nome = n;
    localStorage.setItem('junta_nome', nome);
    sbloccaAudio();
    siediti();
  };
}
async function siediti() {
  const attuali = (await rete.get(`${RADICE}/${codice}/seats`)) || {};
  for (let i = 0; i < MAX; i++) {
    if (attuali[i]?.uid === uid) { slot = i; await rete.set(`${RADICE}/${codice}/seats/${i}`, { uid, name: nome }); disegna(); return; }
  }
  for (let i = 0; i < MAX; i++) {
    if (attuali[i]) continue;
    try {
      await rete.set(`${RADICE}/${codice}/seats/${i}`, { uid, name: nome });
      slot = i;
      rete.set(`${RADICE}/${codice}/members/${uid}`, true).catch(() => {});
      disegna();
      return;
    } catch (e) { /* posto appena preso: provo il successivo */ }
  }
  schermataNome('Il Parlamento è al completo (7 famiglie).');
}

// ------------------------------------------------------------------ sala d'attesa
function sala() {
  let h = `${testata()}<div class="carta"><h2>In Parlamento</h2>`;
  for (const g of S.g || []) {
    const tipo = { schermo: 'gioca dalla TV', tel: 'dal telefono', ia: 'giocatore finto' }[g.t] || '';
    h += `<div class="riga" style="margin:4px 0"><img src="${img('famiglie/' + g.f)}" style="max-width:40px">
      <span style="flex:4">${esc(g.n)}${g.t === 'tel' && g.s === slot ? ' (tu)' : ''}</span><span class="tenue" style="flex:3">${tipo}</span></div>`;
  }
  h += '</div><div class="box centro">Le famiglie si siedono. Quando ci siete tutti, la partita si avvia dalla TV (o da qui).</div>';
  h += '<button class="forte" id="via">INIZIA LA PARTITA</button>';
  h += selfieUI();
  app.innerHTML = h;
  document.getElementById('via').onclick = () => { suona('tocca'); atto('via', {}); };
  collegaSelfie();
}

// ------------------------------------------------------------------ selfie: il tuo ritratto sulla TV finché non hai un ruolo
let selfieInviato = false;
function selfieUI() {
  const f = localStorage.getItem('junta_selfie') || '';
  return `<div class="box centro selfie">${f ? `<img src="${f}" alt="">` : ''}
    <label class="bottone">${f ? 'Rifai il selfie' : 'Fai un selfie per la TV'}<input id="selfie" type="file" accept="image/*" capture="user" hidden></label>
    <div class="tenue">Sulla TV comparirà la tua faccia finché non avrai un incarico.</div></div>`;
}
function collegaSelfie() {
  const inp = document.getElementById('selfie');
  if (!inp) return;
  inp.onchange = () => {
    const file = inp.files && inp.files[0];
    if (!file) return;
    const im = new Image();
    im.onload = () => {
      const lato = 200;
      const cv = document.createElement('canvas');
      cv.width = lato; cv.height = lato;
      const g = cv.getContext('2d');
      const m = Math.min(im.width, im.height);
      g.drawImage(im, (im.width - m) / 2, (im.height - m) / 2, m, m, 0, 0, lato, lato);
      cartoon(g, lato);
      const dati = cv.toDataURL('image/jpeg', 0.78);
      localStorage.setItem('junta_selfie', dati);
      atto('foto', { f: dati });
      selfieInviato = true;
      suona('si');
      disegna();
    };
    im.src = URL.createObjectURL(file);
  };
}
// il selfie in stile cartoon, come i personaggi del gioco: colori lisciati e a tinte piatte, saturi e caldi, contorni scuri
function cartoon(g, n) {
  const img = g.getImageData(0, 0, n, n);
  const d = img.data;
  const lum = new Float32Array(n * n);
  for (let i = 0; i < n * n; i++) lum[i] = 0.3 * d[i * 4] + 0.59 * d[i * 4 + 1] + 0.11 * d[i * 4 + 2];
  // lisciatura: tre passate di sfocatura che rispetta i bordi (media dei vicini con colore simile)
  let src = new Uint8ClampedArray(d);
  for (let pass = 0; pass < 3; pass++) {
    const out = new Uint8ClampedArray(src);
    for (let y = 1; y < n - 1; y++) for (let x = 1; x < n - 1; x++) {
      const i = (y * n + x) * 4;
      let r = 0, gg = 0, b = 0, w = 0;
      for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) {
        const j = ((y + dy) * n + x + dx) * 4;
        const diff = Math.abs(src[j] - src[i]) + Math.abs(src[j + 1] - src[i + 1]) + Math.abs(src[j + 2] - src[i + 2]);
        const k = diff < 60 ? 1 : 0.15;
        r += src[j] * k; gg += src[j + 1] * k; b += src[j + 2] * k; w += k;
      }
      out[i] = r / w; out[i + 1] = gg / w; out[i + 2] = b / w;
    }
    src = out;
  }
  // tinte piatte (poche sfumature), più sature e un po' più calde
  const q = (v) => Math.round(v / 36) * 36;
  for (let i = 0; i < n * n; i++) {
    let r = src[i * 4], gg = src[i * 4 + 1], b = src[i * 4 + 2];
    const m = (r + gg + b) / 3;
    r = m + (r - m) * 1.35 + 10; gg = m + (gg - m) * 1.35 + 3; b = m + (b - m) * 1.35 - 8;
    d[i * 4] = q(r); d[i * 4 + 1] = q(gg); d[i * 4 + 2] = q(b);
  }
  // contorni scuri dove cambia la luminosità
  for (let y = 1; y < n - 1; y++) for (let x = 1; x < n - 1; x++) {
    const L = (dx, dy) => lum[(y + dy) * n + x + dx];
    const gx = L(1, -1) + 2 * L(1, 0) + L(1, 1) - L(-1, -1) - 2 * L(-1, 0) - L(-1, 1);
    const gy = L(-1, 1) + 2 * L(0, 1) + L(1, 1) - L(-1, -1) - 2 * L(0, -1) - L(1, -1);
    const e = Math.hypot(gx, gy);
    if (e > 90) {
      const i = (y * n + x) * 4;
      const k = Math.min(1, (e - 90) / 120);
      d[i] = d[i] * (1 - k) + 45 * k; d[i + 1] = d[i + 1] * (1 - k) + 30 * k; d[i + 2] = d[i + 2] * (1 - k) + 22 * k;
    }
  }
  g.putImageData(img, 0, 0);
}

function mandaSelfie() {
  // la TV non tiene le foto: gliela rimando quando mi collego
  if (selfieInviato || slot < 0) return;
  const f = localStorage.getItem('junta_selfie');
  if (f) { atto('foto', { f }); selfieInviato = true; }
}

// ------------------------------------------------------------------ partita
function situazione() {
  const P = S.P;
  const g = P.g[io];
  let st = [];
  if (P.pres === io) st.push('<b>PRESIDENTE</b>');
  for (const u of g.u) st.push(NOMI_UFF[u] || u);
  if (!g.v) st.push('<span class="rosso">MORTO (fino a fine round)</span>');
  if (g.e) st.push('<span class="rosso">IN ESILIO</span>');
  if (g.r) st.push('<span class="rosso">RIBELLE</span>');
  let h = `<div class="box"><div class="stato">${FASI[P.fase] || ''} - round ${P.r}${P.fg >= 0 ? ' - <b>GOLPE</b> fase ' + (P.fg === 0 ? 'di ribellione' : P.fg) : ''}</div>
    <div class="stato">${st.join(' &middot; ') || 'Nessun incarico'}</div>
    <div class="voti">I tuoi voti: <b>${g.vt || 0}</b></div>`;
  const s = mio.soldi || [];
  h += `<div class="stato">In tasca: <b>${somma(s)} milioni</b> (${s.length} banconote) &middot; Svizzera: <b>${somma(mio.conto)} milioni</b></div>`;
  if (P.pret) h += '<div class="stato rosso">C\'è un pretesto per il Golpe</div>';
  h += `<div class="stato">Banca: ${{ aperta: 'aperta', pranzo: 'chiusa per pranzo', ferie: 'chiusa per ferie', festa: 'giorno di festa' }[P.banca] || P.banca}</div></div>`;
  return h;
}
// quando si gioca una carta (lo stesso testo della TV)
function quandoCarta(c) {
  const Q = window.QUANDO || {}; const C = window.CARTE || {};
  return Q[c] || Q[(C[c] || {}).k] || '';
}
function mano() {
  const P = S.P;
  const g = P.g[io];
  let h = '<div class="box"><div class="tit">La tua mano</div><div class="carte">';
  for (const c of mio.mano || []) h += `<div class="c" data-big="carte/${c}"><img src="${img('carte/' + c)}" alt=""><div class="quando">${esc(quandoCarta(c))}</div></div>`;
  if (!(mio.mano || []).length) h += '<div class="tenue">Nessuna carta</div>';
  h += '</div>';
  if (g.infl.length) {
    h += '<div class="tit" style="margin-top:8px">Influenze in gioco</div><div class="mini">';
    for (const c of g.infl) h += `<img data-big="carte/${c}" src="${img('carte/' + c)}" alt="">`;
    h += '</div>';
  }
  const uff = [...g.u];
  if (P.pres === io) uff.unshift('presidente');
  if (uff.length) {
    h += '<div class="tit" style="margin-top:8px">Incarichi</div><div class="mini">';
    for (const u of uff) h += `<img data-big="ruoli/${u}" src="${img('ruoli/' + u)}" alt="">`;
    h += '</div>';
  }
  return h + '</div>';
}
function altri() {
  const P = S.P;
  let h = '<div class="box"><div class="tit">Le altre famiglie</div>';
  P.g.forEach((g, i) => {
    if (i === io) return;
    const st = [];
    if (P.pres === i) st.push('Presidente');
    for (const u of g.u) st.push(NOMI_UFF[u]);
    if (!g.v) st.push('morto');
    if (g.e) st.push('esilio');
    if (g.r) st.push('ribelle');
    h += `<div class="riga" style="margin:3px 0"><img src="${img('famiglie/' + g.f)}" style="max-width:32px"><span style="flex:3">${esc(g.n)} <b class="vt">${g.vt || 0} voti</b></span>
      <span class="tenue" style="flex:5">${st.join(', ')} - tasca ${g.sb} banc., Svizzera ${g.cb}</span></div>`;
  });
  h += '</div>';
  // regalo di soldi
  if ((mio.soldi || []).length) {
    h += '<div class="box"><div class="tit">Regala soldi (accordi e mazzette)</div><div class="bottoni">';
    P.g.forEach((g, i) => { if (i !== io) h += `<button data-dona="${i}" class="${regala.a === i ? 'verde' : ''}">${esc(g.n)}</button>`; });
    h += `</div><div class="passo"><span>Milioni: </span><button data-dq="-1">-</button><span class="n">${regala.q}</span><button data-dq="1">+</button></div>
      <button id="dona" ${regala.a >= 0 ? '' : 'disabled'}>Regala ${regala.q} milioni</button></div>`;
  }
  return h;
}
function diario() {
  let h = '<div class="box diario"><div class="tit">Diario</div>';
  for (const r of (S.log || []).slice(-6)) h += `<div>${esc(r)}</div>`;
  return h + '</div>';
}
function consiglio(d) {
  if (!consigliSi) return '';
  const t = CONSIGLI[d.tipo] || '';
  return t ? `<div class="consiglio">${esc(t)}</div>` : '';
}

// ------------------------------------------------------------------ domande
function domanda(d) {
  if (d.id !== domVista) {
    domVista = d.id;
    selFonti = []; selEvento = ''; bil = {}; destN = { ...(d.unita || {}) };
    selSoldi = (d.soldi || []).map((x, i) => i);
    suona('turno');
    if (navigator.vibrate) navigator.vibrate(120);
  }
  let h = `<div class="box oro domanda"><h2>${esc(d.t)}</h2>${consiglio(d)}`;
  if (d.img && !d.fonti) h += `<div class="centro"><img src="${img(d.img)}" style="max-width:120px;border-radius:8px" alt=""></div>`;
  if (d.fonti) h += votoUI(d);
  else if (d.tipo === 'bilancio') h += bilancioUI(d);
  else if (d.tipo === 'banca') h += bancaUI(d);
  else if (d.tipo === 'dest') h += destUI(d);
  else if (puntiMappa(d).length) h += mappaUI(d);
  else h += opzioniUI(d);
  return h + '</div>';
}
function opzioniUI(d) {
  const carte = d.opz.filter((o) => o.img);
  const altre = d.opz.filter((o) => !o.img);
  let h = '';
  if (carte.length) {
    h += '<div class="carte">';
    carte.forEach((o, i) => {
      // sotto la carta il testo solo se aggiunge qualcosa (costo, ambasciata...)
      const scritto = o.img.startsWith('carte/') || (o.img.startsWith('luoghi/') && o.img !== 'luoghi/esilio');
      const utile = !scritto || /[(:]/.test(o.t) || o.t.startsWith('Squadra');
      h += `<div class="c" data-opz="${i}"><img src="${img(o.img)}" alt="">${utile ? `<div class="et">${esc(o.t)}</div>` : ''}</div>`;
    });
    h += '</div>';
  }
  if (altre.length) {
    h += `<div class="${altre.length > 2 ? 'bottoni' : ''}">`;
    d.opz.forEach((o, i) => { if (!o.img) h += `<button data-opz="${i}">${esc(o.t)}</button>`; });
    h += '</div>';
  }
  return h;
}
function votoUI(d) {
  let h = '<div class="carte">';
  let tot = 0;
  d.fonti.forEach((f) => {
    const s = selFonti.includes(f.v);
    if (s) tot += f.voti;
    h += `<div class="c ${s ? 'sel' : ''}" data-fonte="${esc(f.v)}"><img src="${img(f.img)}" alt=""><span class="v">${f.voti}</span></div>`;
  });
  (d.eventi || []).forEach((e) => {
    h += `<div class="c ${selEvento === e.v ? 'sel' : ''}" data-evento="${esc(e.v)}"><img src="${img(e.img)}" alt=""></div>`;
  });
  h += `</div><div class="stato centro">Voti scelti: <b>${tot}</b></div><div class="${d.opz.length > 2 ? 'bottoni' : ''}">`;
  d.opz.forEach((o, i) => {
    h += `<button data-voto="${i}" class="${selFonti.length ? 'forte' : ''}" ${selFonti.length ? '' : 'disabled'}>${esc(o.t)} (${(d.tot || {})[o.v] || 0})</button>`;
  });
  return h + '</div><button data-voto="-1">Mi astengo</button>';
}
function distribuibile(soldi, importi) {
  const conta = [0, 0, 0, 0];
  for (const b of soldi) conta[Number(b)]++;
  const ord = [...importi].sort((a, b) => b - a);
  function prova(k) {
    if (k >= ord.length) return true;
    const x = ord[k];
    for (let c3 = Math.min(conta[3], Math.floor(x / 3)); c3 >= 0; c3--) {
      const r3 = x - 3 * c3;
      for (let c2 = Math.min(conta[2], Math.floor(r3 / 2)); c2 >= 0; c2--) {
        const c1 = r3 - 2 * c2;
        if (c1 <= conta[1]) {
          conta[3] -= c3; conta[2] -= c2; conta[1] -= c1;
          if (prova(k + 1)) { conta[3] += c3; conta[2] += c2; conta[1] += c1; return true; }
          conta[3] += c3; conta[2] += c2; conta[1] += c1;
        }
      }
    }
    return false;
  }
  return importi.length === 0 || prova(0);
}
function bilancioUI(d) {
  const tasca = d.tasca || mio.soldi || [];
  const c = [0, 0, 0, 0];
  for (const b of tasca) c[Number(b)]++;
  let h = `<div class="stato">In tasca: ${c[1]} da 1, ${c[2]} da 2, ${c[3]} da 3 = <b>${somma(tasca)} milioni</b></div>`;
  let tot = 0;
  for (const a of d.altri) {
    const v = bil[a] || 0;
    tot += v;
    h += `<div class="passo"><span>${esc(S.P.g[a].n)}</span><button data-bil="${a}" data-d="-1">-</button><span class="n">${v}</span><button data-bil="${a}" data-d="1">+</button></div>`;
  }
  const importi = Object.values(bil).filter((x) => x > 0);
  const ok = distribuibile(tasca, importi);
  h += `<div class="stato">Promessi: <b>${tot}</b> - per te: <b>${somma(tasca) - tot}</b> ${ok ? '' : '<span class="rosso">(impossibile senza resto)</span>'}</div>`;
  return h + `<button class="forte" id="proponi" ${ok ? '' : 'disabled'}>PROPONI IL BILANCIO</button>`;
}
function bancaUI(d) {
  const s = d.soldi || [];
  const dep = selSoldi.map((i) => s[i]);
  let h = `<div class="stato">Tocca le banconote da depositare: <b>${somma(dep)} milioni</b>. Nel conto: <b>${somma(d.conto)}</b></div><div class="soldi">`;
  s.forEach((v, i) => { h += `<img data-soldo="${i}" class="${selSoldi.includes(i) ? 'sel' : ''}" src="${img('soldi/' + v)}" alt="">`; });
  h += `</div><button class="verde" id="deposita" ${dep.length ? '' : 'disabled'}>DEPOSITA IN SVIZZERA</button><button id="nodep">Non deposito</button>`;
  if (somma(d.conto) > 0) h += '<div class="bottoni"><button data-prel="1">Preleva 1</button><button data-prel="3">Preleva 3</button></div>';
  return h;
}
function destUI(d) {
  let h = '';
  for (const t of Object.keys(d.unita || {})) {
    // niente contatori: partono tutte le unità
    h += `<span class="unita"><img src="${img('pedine/' + t)}" style="width:40px;vertical-align:middle"> x${d.unita[t]}</span> `;
  }
  if (puntiMappa(d).length) return h + mappaUI(d);
  h += '<div class="bottoni">';
  d.opz.forEach((o, i) => { h += `<button data-dest="${i}">${esc(o.t)}</button>`; });
  return h + '</div>';
}

// ------------------------------------------------------------------ la porzione di mappa: si tocca l'area di arrivo
const MAPPA_LARGA = 3861;   // le coordinate delle aree sono in pixel della mappa originale
let mappaImg = null;
function areaDi(o) {
  const A = window.AREE || {};
  if (o.area && A[o.area]) return String(o.area);
  if (A[String(o.v)]) return String(o.v);
  return '';
}
function puntiMappa(d) {
  if (!d.mappa || !d.opz) return [];
  const p = d.opz.map((o, i) => ({ i, a: areaDi(o) })).filter((x) => x.a);
  // se più scelte stanno nella stessa area (es. bersagli diversi) servono i pulsanti
  if (new Set(p.map((x) => x.a)).size !== p.length) return [];
  return p;
}
function mappaUI(d) {
  let h = '<div class="zoombar"><button id="zoomPiu">Ingrandisci</button><button id="zoomMeno">Riduci</button><button id="zoomTutta">Tutta la mappa</button></div>';
  h += '<canvas id="mappina" class="mappina"></canvas><div class="nota">Tocca l\'area evidenziata in giallo. Trascina per spostare la mappa, pizzica con due dita per ingrandire.</div>';
  // le scelte che non sono aree (per esempio «nessuno») restano pulsanti
  const altre = d.opz.map((o, i) => ({ o, i })).filter((x) => !areaDi(x.o));
  if (altre.length) {
    h += '<div class="bottoni">';
    altre.forEach((x) => { h += `<button data-${d.tipo === 'dest' ? 'dest' : 'opz'}="${x.i}">${esc(x.o.t)}</button>`; });
    h += '</div>';
  }
  return h;
}
function disegnaMappina(d) {
  const cv = document.getElementById('mappina');
  if (!cv) return;
  const A = window.AREE || {};
  const punti = puntiMappa(d);
  const centro = A[d.da] ? d.da : (A[d.area] ? d.area : '');
  const ML = 3861; const MA = 2599;
  const w = cv.clientWidth || 340;
  // alta quanto lo schermo lo permette, così le zone non si accavallano
  const h = Math.round(Math.max(w * 0.8, Math.min(w * 1.25, (window.innerHeight || 700) * 0.62)));
  const rap = w / h;
  const dpr = window.devicePixelRatio || 1;
  cv.width = Math.round(w * dpr); cv.height = Math.round(h * dpr);
  cv.style.height = h + 'px';
  // la vista: centro (vx, vy) e mezza larghezza vl (in pixel della mappa)
  const xs = punti.map((p) => A[p.a].x);
  const ys = punti.map((p) => A[p.a].y);
  let vx; let vy; let vl;
  if (centro) {
    // subito lo zoom sulla zona dell'unità da muovere (con le destinazioni vicine)
    vx = A[centro].x; vy = A[centro].y; vl = 430;
    for (let k = 0; k < xs.length; k++) {
      vl = Math.max(vl, Math.min(900, Math.abs(xs[k] - vx) + 200), Math.min(900, (Math.abs(ys[k] - vy) + 170) * rap));
    }
  } else {
    vx = (Math.min(...xs) + Math.max(...xs)) / 2; vy = (Math.min(...ys) + Math.max(...ys)) / 2;
    vl = 520;
    for (let k = 0; k < xs.length; k++) vl = Math.max(vl, Math.abs(xs[k] - vx) + 240, (Math.abs(ys[k] - vy) + 200) * rap);
  }
  const VL_MIN = 180; const VL_MAX = ML / 2;
  const limita = () => {
    vl = Math.max(VL_MIN, Math.min(VL_MAX, vl));
    const va = vl / rap;
    vx = Math.max(vl, Math.min(ML - vl, vx));
    vy = va * 2 >= MA ? MA / 2 : Math.max(va, Math.min(MA - va, vy));
  };
  limita();
  const x0f = () => vx - vl; const y0f = () => vy - vl / rap;
  const scf = () => w / (2 * vl);
  const verso = (x, y) => [(x - x0f()) * scf(), (y - y0f()) * scf()];
  const g = cv.getContext('2d');
  const disegnaTutto = () => {
    const x0 = x0f(); const y0 = y0f(); const va = vl / rap;
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.fillStyle = '#2a1a10'; g.fillRect(0, 0, w, h);
    if (mappaImg && mappaImg.complete) {
      const k = mappaImg.naturalWidth / MAPPA_LARGA; g.drawImage(mappaImg, x0 * k, y0 * k, 2 * vl * k, 2 * va * k, 0, 0, w, h);
    }
    g.font = '600 13px Oswald, sans-serif'; g.textAlign = 'center';
    for (const p of punti) {
      const poly = A[p.a].poly || [];
      if (poly.length > 2) {
        g.beginPath();
        poly.forEach((q, i) => { const [qx, qy] = verso(q[0], q[1]); if (i) g.lineTo(qx, qy); else g.moveTo(qx, qy); });
        g.closePath();
        g.fillStyle = 'rgba(249,211,58,.32)'; g.fill();
        g.lineWidth = 3; g.strokeStyle = '#f9d33a'; g.stroke();
      }
    }
    if (centro) {
      const poly = A[centro].poly || [];
      if (poly.length > 2) {
        g.beginPath();
        poly.forEach((q, i) => { const [qx, qy] = verso(q[0], q[1]); if (i) g.lineTo(qx, qy); else g.moveTo(qx, qy); });
        g.closePath(); g.lineWidth = 4; g.strokeStyle = '#c0261a'; g.stroke();
      }
    }
    if (centro && d.tipo === 'dest') {
      const [x0p, y0p] = verso(A[centro].x, A[centro].y);
      for (const p of punti) {
        const [x1, y1] = verso(A[p.a].x, A[p.a].y);
        const dx = x1 - x0p, dy = y1 - y0p, l = Math.hypot(dx, dy);
        if (l < 30) continue;
        const ux = dx / l, uy = dy / l;
        const ax = x0p + ux * 22, ay = y0p + uy * 22, bx = x1 - ux * 18, by = y1 - uy * 18;
        g.strokeStyle = '#c0261a'; g.lineWidth = 5; g.beginPath(); g.moveTo(ax, ay); g.lineTo(bx - ux * 10, by - uy * 10); g.stroke();
        g.fillStyle = '#c0261a'; g.beginPath(); g.moveTo(bx, by); g.lineTo(bx - ux * 16 - uy * 9, by - uy * 16 + ux * 9); g.lineTo(bx - ux * 16 + uy * 9, by - uy * 16 - ux * 9); g.fill();
      }
    }
    if (centro) {
      const [px, py] = verso(A[centro].x, A[centro].y);
      g.lineWidth = 4; g.strokeStyle = '#c0261a'; g.beginPath(); g.arc(px, py, 24, 0, 7); g.stroke();
      g.fillStyle = '#c0261a'; g.fillRect(px - 30, py + 26, 60, 18); g.fillStyle = '#fff'; g.fillText('DA QUI', px, py + 40);
    }
    for (const p of punti) {
      const [px, py] = verso(A[p.a].x, A[p.a].y);
      if (px < -40 || px > w + 40 || py < -40 || py > h + 40) continue;
      const nome = A[p.a].n.length > 20 ? A[p.a].n.slice(0, 19) + '.' : A[p.a].n;
      const tw = g.measureText(nome).width + 10;
      const lx = Math.max(tw / 2 + 2, Math.min(w - tw / 2 - 2, px));
      const ly = py < 50 ? py + 42 : py - 28;
      g.fillStyle = 'rgba(30,20,12,.85)'; g.fillRect(lx - tw / 2, ly - 14, tw, 18);
      g.fillStyle = '#f9d33a'; g.fillText(nome, lx, ly);
    }
  };
  if (!mappaImg) { mappaImg = new Image(); mappaImg.src = img('mappa'); }
  if (mappaImg.complete) disegnaTutto(); else mappaImg.onload = () => disegnaTutto();
  disegnaTutto();
  const zoom = (f, sx, sy) => {
    // ingrandisce tenendo fermo il punto (sx, sy) dello schermo
    const mx = x0f() + sx / scf(); const my = y0f() + sy / scf();
    vl *= f; limita();
    vx += mx - (x0f() + sx / scf()); vy += my - (y0f() + sy / scf());
    limita(); disegnaTutto();
  };
  const scegli = (mx, my) => {
    const mxm = x0f() + mx / scf(), mym = y0f() + my / scf();
    let meglio = null; let dist = 44;
    for (const p of punti) {
      const poly = A[p.a].poly || [];
      let dentro = false;
      for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
        const [xi, yi] = poly[i], [xj, yj] = poly[j];
        if ((yi > mym) !== (yj > mym) && mxm < (xj - xi) * (mym - yi) / (yj - yi) + xi) dentro = !dentro;
      }
      if (dentro && (!meglio || A[p.a].poly.length < A[meglio.a].poly.length)) meglio = p;
    }
    if (meglio) dist = -1;
    for (const p of punti) {
      const [px, py] = verso(A[p.a].x, A[p.a].y);
      const dd = Math.hypot(px - mx, py - my);
      if (dist >= 0 && dd < dist) { dist = dd; meglio = p; }
    }
    if (!meglio) return;
    const o = d.opz[meglio.i];
    if (d.tipo === 'dest') rispondi(d, { a: String(o.v), n: destN });
    else rispondi(d, o.v);
  };
  // tocco: un dito trascina, due dita pizzicano; un tocco fermo sceglie l'area
  const dita = new Map();
  let mosso = false; let dist0 = 0; let vl0 = 0;
  const pos = (e) => { const r = cv.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
  cv.onpointerdown = (e) => {
    try { cv.setPointerCapture(e.pointerId); } catch (_) { /* puntatore sintetico */ }
    dita.set(e.pointerId, pos(e));
    if (dita.size === 1) mosso = false;
    if (dita.size === 2) { const [a, b] = [...dita.values()]; dist0 = Math.hypot(a[0] - b[0], a[1] - b[1]); vl0 = vl; mosso = true; }
  };
  cv.onpointermove = (e) => {
    if (!dita.has(e.pointerId)) return;
    const prima = dita.get(e.pointerId); const ora = pos(e);
    if (dita.size === 1) {
      const dx = ora[0] - prima[0], dy = ora[1] - prima[1];
      if (!mosso && Math.hypot(dx, dy) < 8) return;
      mosso = true;
      vx -= dx / scf(); vy -= dy / scf(); limita(); disegnaTutto();
      dita.set(e.pointerId, ora);
    } else if (dita.size === 2) {
      dita.set(e.pointerId, ora);
      const [a, b] = [...dita.values()];
      const dd = Math.hypot(a[0] - b[0], a[1] - b[1]);
      if (dist0 > 10 && dd > 10) zoom((vl0 * dist0 / dd) / vl, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2);
    }
  };
  const su = (e) => {
    if (!dita.has(e.pointerId)) return;
    const p = pos(e);
    dita.delete(e.pointerId);
    if (dita.size === 0 && !mosso) scegli(p[0], p[1]);
  };
  cv.onpointerup = su; cv.onpointercancel = (e) => { dita.delete(e.pointerId); mosso = true; };
  cv.onwheel = (e) => { e.preventDefault(); const p = pos(e); zoom(e.deltaY > 0 ? 1.2 : 1 / 1.2, p[0], p[1]); };
  const bz = document.getElementById('zoomPiu'); const bm = document.getElementById('zoomMeno'); const bt = document.getElementById('zoomTutta');
  if (bz) bz.onclick = () => zoom(1 / 1.4, w / 2, h / 2);
  if (bm) bm.onclick = () => zoom(1.4, w / 2, h / 2);
  if (bt) bt.onclick = () => { vl = VL_MAX; vx = ML / 2; vy = MA / 2; limita(); disegnaTutto(); };
  cv._punti = punti.map((p) => verso(A[p.a].x, A[p.a].y)).filter(([x, y]) => x > 4 && y > 4 && x < w - 4 && y < h - 4);
}
function rispondi(d, v) {
  if (inviate[d.id]) return;
  inviate[d.id] = true;
  suona('carta');
  atto('r', { q: d.id, v });
  disegna();
}

// ------------------------------------------------------------------ disegno
function disegna() {
  if (!S) { app.innerHTML = `${testata()}<div class="box centro attesa">In attesa della TV...</div>`; return; }
  if (slot < 0) { schermataNome(); return; }
  if (S.fase === 'sala') { mandaSelfie(); sala(); return; }
  if (S.fase !== 'gioco' || !S.P) { app.innerHTML = `${testata()}<div class="box centro">La TV è nel menu.</div>`; return; }
  if (!mappaImg) { mappaImg = new Image(); mappaImg.src = img('mappa'); }   // pronta per quando si muovono le truppe
  io = -1;
  for (const k of Object.keys(S.slot || {})) if (Number(S.slot[k]) === slot) io = Number(k);
  if (io < 0) { app.innerHTML = `${testata()}<div class="box centro">Questa partita è già iniziata senza di te: guarda la TV!</div>`; return; }
  try { mio = JSON.parse(svela(S.seg[String(io)] || '', chiave()) || '{}'); } catch (e) { mio = {}; }
  let h = testata();
  if (S.fine && S.fine.length) {
    h += '<div class="carta"><h2>Fine della partita</h2>';
    S.fine.forEach((c, i) => { h += `<div class="riga"><b style="flex:0 0 30px">${i + 1}.</b><span style="flex:3">${esc(c.nome)}</span><span>${c.conto} mil.</span></div>`; });
    app.innerHTML = h + '</div>';
    return;
  }
  const doms = (mio.dom || []).filter((d) => !inviate[d.id]);
  if (doms.length) h += domanda(doms[0]);
  else h += '<div class="box centro attesa">Tocca agli altri... guarda la TV.</div>';
  h += situazione() + mano() + altri() + diario();
  h += `<button id="cons">${consigliSi ? 'Nascondi i consigli' : 'Mostra i consigli'}</button>`;
  h += selfieUI();
  if (ingrandita) h += `<div class="grande" id="grande"><img src="${img(ingrandita)}" alt=""></div>`;
  app.innerHTML = h;
  collega(doms[0]);
  collegaSelfie();
  mandaSelfie();
}
function collega(d) {
  const $ = (s) => app.querySelectorAll(s);
  $('[data-big]').forEach((e) => { e.onclick = () => { ingrandita = e.dataset.big; disegna(); }; });
  const gr = document.getElementById('grande');
  if (gr) gr.onclick = () => { ingrandita = ''; disegna(); };
  const cons = document.getElementById('cons');
  if (cons) cons.onclick = () => { consigliSi = !consigliSi; localStorage.setItem('junta_consigli', consigliSi ? 'si' : 'no'); disegna(); };
  $('[data-dona]').forEach((e) => { e.onclick = () => { regala.a = Number(e.dataset.dona); disegna(); }; });
  $('[data-dq]').forEach((e) => { e.onclick = () => { regala.q = Math.max(1, Math.min(somma(mio.soldi), regala.q + Number(e.dataset.dq))); disegna(); }; });
  const dona = document.getElementById('dona');
  if (dona) dona.onclick = () => { if (regala.a >= 0) { atto('dona', { a: regala.a, q: regala.q }); suona('si'); regala.a = -1; disegna(); } };
  if (!d) return;
  disegnaMappina(d);
  $('[data-opz]').forEach((e) => { e.onclick = () => rispondi(d, d.opz[Number(e.dataset.opz)].v); });
  $('[data-fonte]').forEach((e) => { e.onclick = () => { const v = e.dataset.fonte; selFonti = selFonti.includes(v) ? selFonti.filter((x) => x !== v) : [...selFonti, v]; suona('tocca'); disegna(); }; });
  $('[data-evento]').forEach((e) => { e.onclick = () => { selEvento = selEvento === e.dataset.evento ? '' : e.dataset.evento; disegna(); }; });
  $('[data-voto]').forEach((e) => {
    e.onclick = () => {
      const i = Number(e.dataset.voto);
      rispondi(d, i < 0 ? { o: '', f: [], e: selEvento } : { o: String(d.opz[i].v), f: selFonti, e: selEvento });
    };
  });
  $('[data-bil]').forEach((e) => { e.onclick = () => { const a = e.dataset.bil; bil[a] = Math.max(0, (bil[a] || 0) + Number(e.dataset.d)); disegna(); }; });
  const pr = document.getElementById('proponi');
  if (pr) pr.onclick = () => { const r = {}; for (const a of Object.keys(bil)) if (bil[a] > 0) r[a] = bil[a]; rispondi(d, r); };
  $('[data-soldo]').forEach((e) => { e.onclick = () => { const i = Number(e.dataset.soldo); selSoldi = selSoldi.includes(i) ? selSoldi.filter((x) => x !== i) : [...selSoldi, i]; disegna(); }; });
  const dep = document.getElementById('deposita');
  if (dep) dep.onclick = () => rispondi(d, { dep: selSoldi.map((i) => (d.soldi || [])[i]), prel: 0 });
  const nd = document.getElementById('nodep');
  if (nd) nd.onclick = () => rispondi(d, { dep: [], prel: 0 });
  $('[data-prel]').forEach((e) => { e.onclick = () => rispondi(d, { dep: [], prel: Number(e.dataset.prel) }); });
  $('[data-dn]').forEach((e) => { e.onclick = () => { const t = e.dataset.dn; destN[t] = Math.max(0, Math.min(d.unita[t], destN[t] + Number(e.dataset.d))); disegna(); }; });
  $('[data-dest]').forEach((e) => { e.onclick = () => rispondi(d, { a: String(d.opz[Number(e.dataset.dest)].v), n: destN }); });
}

// ------------------------------------------------------------------ avvio
async function avvio() {
  if (!codice) { schermataCodice(); return; }
  rete = creaRete();
  try { uid = await rete.init(); } catch (e) { app.innerHTML = '<div class="box">Errore di rete: ' + esc(e?.message || e) + '</div>'; return; }
  const host = await rete.get(`${RADICE}/${codice}/host`);
  if (!host) { schermataCodice('Stanza non trovata: controlla il codice.'); return; }
  const posti = (await rete.get(`${RADICE}/${codice}/seats`)) || {};
  for (const k of Object.keys(posti)) if (posti[k]?.uid === uid) slot = Number(k);
  rete.on(`${RADICE}/${codice}/game`, (v) => {
    if (!v) return;
    try { S = JSON.parse(v.d || '{}'); } catch (e) { return; }
    // le domande già risposte spariscono da sole quando la TV le chiude
    disegna();
  });
  if (slot < 0 && !nome) schermataNome();
  else if (slot < 0) siediti();
  else disegna();
}
avvio();
window._mappaProva = { mappaUI, disegnaMappina };

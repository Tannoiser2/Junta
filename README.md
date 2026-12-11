# Junta

Versione digitale in Godot 4.7 del classico **Junta** (Vincent Tsao, 1978): potere, intrighi, denaro e rivoluzioni nella Repubblica delle Banane.

- **La TV è il tavolo**: i personaggi (scontornati dalle carte) in colonna a sinistra, primo il Presidente; la mappa italiana in 2D o 3D a destra; un riquadro in alto che racconta ogni fatto; le carte incarico in fila che volano ai giocatori; attentati e locazioni messi in scena.
- **Ogni giocatore usa il telefono** (QR code sulla TV): mano, soldi in tasca, conto svizzero, domande del gioco. Si tocca la carta per giocarla. Si può giocare anche online, da case diverse.
- **Partita online da casa**: chi ospita apre la sala e preme «Copia il link» (o detta il codice); chi è a casa apre il link (o «Entra in una partita online» nel menu) su computer, tablet o telefono e vede il tavolo intero (mappa, scene, carte che volano) e decide da lì. Il tavolo lo tiene aperto chi ospita; i segreti degli altri (mano, soldi, località) non vengono mandati.
- **Giocatori finti** per i posti vuoti: comprano voti, minacciano, sparano in banca e tradiscono.
- **Partita guidata** con il consigliere che spiega ogni fase e ogni scelta, e **regolamento** completo a pagine.
- Salvataggio a ogni round (Firebase, progetto condiviso della ludoteca, radice `junta`), replay continuo di tutti i Golpe a fine partita.

Il regolamento e le scelte di adattamento sono in [REGOLE.md](REGOLE.md).

## Struttura

- `scripts/motore.gd` - le regole (coroutine: chiede le decisioni e aspetta le risposte)
- `scripts/ia.gd` - i giocatori finti
- `scripts/dati.gd` - aree, collegamenti, carte, pedine
- `scripts/main.gd` - il tavolo (menu, sala con QR, partita, regole, fine e replay)
- `scripts/mappa2d.gd`, `scripts/mappa3d.gd` - il tabellone (mouse e tocco: un dito sposta, due dita zoom e rotazione)
- `web/` - la pagina della TV e quella dei telefoni (HTML/JS leggero, Firebase)
- `tools/prepara_grafica.py` - ricava la grafica dal materiale in Desktop/Ludoteca/Junta
- `tests/sim.gd` - partite automatiche: `godot --headless -s tests/sim.gd -- 8`
- `tests/browser.mjs` - prova nel browser con TV e telefoni

## Pubblicazione

Solo a richiesta: Actions → Pubblica → Run workflow, oppure un commit con `[pubblica]` nel messaggio.
La scheda in `ludoteca/` porta il gioco nella ludoteca (e da lì sulla versione privata Cloudflare).

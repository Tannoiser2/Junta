class_name Motore
extends Node
## Le regole di Junta (regolamento italiano). Il motore gira come una coroutine: quando serve una decisione
## emette «domanda» per un giocatore e aspetta la risposta (da IA, schermo o telefono) con rispondi().

signal domanda(g: int, d: Dictionary)
signal risposta_arrivata
signal registro(testo: String, tipo: String)
signal annuncio(testo: String, sotto: String)
signal parla(g: int, testo: String)
signal cambiato
signal dadi(valori: Array, chi: int, cosa: String)
signal mossa(u: Array, da: String, a: String)
signal colpo(area: String, colpiti: Array)
signal finita(classifica: Array)
signal incarico(g: int, ufficio: String)
signal soldi_mossi(da: int, a: int, banconote: Array)   # -1 = mazzo degli aiuti / fondo; -2 = conto svizzero
signal dichiarazione(g: int, parte: String)

const LIMITE_MANO := 6

var rng := RandomNumberGenerator.new()
var G: Array = []            # giocatori
var presidente := -1
var uffici := {}             # ufficio -> giocatore (-1 vacante); il cugino del presidente: valore = presidente
var cugino := ""             # ufficio preso dal cugino del presidente
var mazzo: Array = []
var scarti: Array = []
var aiuti: Array = []        # banconote coperte (si pesca dalla fine)
var aiuti_usati := 0         # banconote scoperte in fondo (non si ripescano)
var round_n := 0
var fase := 0                # 0 elezione iniziale, 1..9 fasi del turno, 10 fine
var fase_golpe := -1         # -1 nessun golpe, 0 ribellione, 1..6, 7 dopo
var pretesto := false
var banca := "aperta"        # aperta, pranzo, ferie, festa
var squadra_banca := true    # la Squadra della morte può colpire in banca
var banca_sicura_fino := -1  # round fino al quale vale «Banca sicura»
var unita: Array = []        # pedine sulla mappa durante un golpe
var leader := -1             # Leader dei Ribelli
var parti := {}              # fine golpe: giocatore -> "p" (presidente) o "r" (ribelli)
var bloccate: Array = []     # brigate ferme in questo round (Agricoltori, Erede)
var armati := false          # Armamenti: i disarmati sono armati
var appello := -1            # chi reclama i voti delle influenze < 5 (Appello per le riforme)
var chiesa_extra := {}       # giocatore -> 5 voti (Distruzione della Chiesa)
var paracadutati := false
var sbarcati := false
var attacchi_aerei := 3
var fine := false
var finti := false           # true nelle simulazioni (niente pause)
var lento := 1.0             # moltiplica tutte le pause (lo schermo lo alza per rendere leggibile la partita)
var frena: Callable          # se restituisce true, le pause si allungano finché lo schermo non ha finito di mostrare
signal attentato(g: int, vittima: int, carta: String, luogo: String, luogo_vero: String, esito: String, testo: String)
signal fine_attentati
signal scena_bilancio(evento: String, dati: Dictionary)   # apri, voto, esito, forza, chiudi
signal fucilazione(p: int, g: int)
var opz := {}
var storia: Array = []       # mosse e combattimenti per il replay finale dei golpe
var ultimo_budget := {}
var promesse := {}           # budget proposto (g -> importo)
var noti := {}               # g -> stima dei soldi in tasca degli altri (pubblica: banconote ricevute visibili)

var _n := 0
var aperte := {}
var risposte := {}
var _id_partita := 0

# ------------------------------------------------------------------ giocatori
func nuovo_giocatore(nome: String, fam: String, tipo: String) -> Dictionary:
	return {"nome": nome, "fam": fam, "tipo": tipo, "mano": [], "infl": [], "soldi": [], "conto": [],
		"vivo": true, "esilio": "", "luogo": "", "ribelle": false, "fiducia": {}, "bastardo": 0.5}

func n() -> int:
	return G.size()

func nome(g: int) -> String:
	return G[g]["nome"] if g >= 0 and g < G.size() else "nessuno"

func attivo(g: int) -> bool:
	return g >= 0 and g < G.size() and G[g]["vivo"] and G[g]["esilio"] == ""

func dopo(g: int, k := 1) -> int:
	return (g + k) % n()

func ordine_da(g: int) -> Array:
	var r := []
	for i in n():
		r.append((g + i) % n())
	return r

func soldi(g: int) -> int:
	return Dati.somma(G[g]["soldi"])

func conto(g: int) -> int:
	return Dati.somma(G[g]["conto"])

func uffici_di(g: int) -> Array:
	var r := []
	for u in Dati.UFFICI:
		if uffici.get(u, -1) == g:
			r.append(u)
	return r

func voti_uffici(g: int) -> int:
	var v := uffici_di(g).size()
	if g == presidente:
		v += 1
	return v

## tutti i voti di un giocatore: incarichi (e Presidenza) più le carte influenza
func voti_totali(g: int) -> int:
	var v := voti_uffici(g)
	for cid in G[g]["infl"]:
		v += valore_infl(g, cid)
	return v

func ha_infl(g: int, cid: String) -> bool:
	return G[g]["infl"].has(cid)

func valore_infl(g: int, cid: String) -> int:
	var c: Dictionary = Dati.CARTE[cid]
	var v: int = c.get("voti", 0)
	if c.has("bonus") and ha_infl(g, c["bonus"][0]):
		v = c["bonus"][1]
	return v

# ------------------------------------------------------------------ domande e risposte
func chiedi(g: int, d: Dictionary) -> Variant:
	_n += 1
	var id := _n
	d["id"] = id
	d["g"] = g
	aperte[id] = d
	domanda.emit(g, d)
	while not risposte.has(id):
		await risposta_arrivata
	var v = risposte[id]
	risposte.erase(id)
	aperte.erase(id)
	return v

func chiedi_tutti(lista: Array) -> Dictionary:
	# lista di [g, d]: tutti insieme (scelte segrete simultanee)
	var ids := []
	for x in lista:
		_n += 1
		x[1]["id"] = _n
		x[1]["g"] = x[0]
		aperte[_n] = x[1]
		ids.append(_n)
	for x in lista:
		if aperte.has(x[1]["id"]):
			domanda.emit(x[0], x[1])
	var fatto := false
	while not fatto:
		fatto = true
		for id in ids:
			if not risposte.has(id):
				fatto = false
		if not fatto:
			await risposta_arrivata
	var r := {}
	for i in ids.size():
		r[lista[i][0]] = risposte[ids[i]]
		risposte.erase(ids[i])
		aperte.erase(ids[i])
	return r

func rispondi(id: int, v: Variant) -> void:
	if not aperte.has(id) or risposte.has(id):
		return
	risposte[id] = v
	risposta_arrivata.emit()

func domande_di(g: int) -> Array:
	var r := []
	for id in aperte:
		if aperte[id]["g"] == g and not risposte.has(id):
			r.append(aperte[id])
	return r

func nota(t: String, tipo := "") -> void:
	registro.emit(t, tipo)

func opzione(v, t: String, extra := {}) -> Dictionary:
	var o := {"v": v, "t": t}
	o.merge(extra)
	return o

# ------------------------------------------------------------------ preparazione
func prepara(giocatori: Array, opzioni := {}) -> void:
	opz = opzioni
	_id_partita += 1
	rng.randomize()
	if opzioni.has("seme"):
		rng.seed = int(opzioni["seme"])
	G = []
	for x in giocatori:
		var gg := nuovo_giocatore(x["nome"], x["fam"], x.get("tipo", "ia"))
		gg["bastardo"] = x.get("bastardo", rng.randf_range(0.35, 0.9))
		G.append(gg)
	mazzo = Dati.CARTE.keys()
	mescola(mazzo)
	scarti = []
	aiuti = Dati.banconote()
	mescola(aiuti)
	aiuti_usati = 0
	for g in n():
		for i in 5:
			G[g]["mano"].append(mazzo.pop_back())
		for h in n():
			if h != g:
				G[g]["fiducia"][h] = 0.0
	presidente = -1
	uffici = {}
	for u in Dati.UFFICI:
		uffici[u] = -1
	round_n = 0
	fase = 0
	fine = false
	storia = []
	unita = []

func mescola(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t

func pesca(g: int) -> String:
	if mazzo.is_empty():
		mazzo = scarti
		scarti = []
		mescola(mazzo)
		nota("Il mazzo delle carte politiche viene rimescolato.")
	if mazzo.is_empty():
		return ""
	var c: String = mazzo.pop_back()
	G[g]["mano"].append(c)
	return c

func scarta(g: int, cid: String) -> void:
	G[g]["mano"].erase(cid)
	G[g]["infl"].erase(cid)
	scarti.append(cid)

func banconota() -> int:
	if aiuti.is_empty():
		return 0
	return aiuti.pop_back()

# paga «costo» con le banconote in tasca (il resto non si riceve); le banconote vanno in fondo agli aiuti
func paga(g: int, costo: int, a := -1) -> bool:
	if costo <= 0:
		return true
	var scelte := scegli_banconote(G[g]["soldi"], costo)
	if scelte.is_empty():
		return false
	for b in scelte:
		G[g]["soldi"].erase(b)
		if a >= 0:
			G[a]["soldi"].append(b)
		else:
			aiuti_usati += 1
	soldi_mossi.emit(g, a, scelte)
	return true

# il gruppo di banconote che arriva almeno a «costo» con il minimo spreco
static func scegli_banconote(soldi_: Array, costo: int) -> Array:
	if Dati.somma(soldi_) < costo:
		return []
	var s := soldi_.duplicate()
	s.sort()
	var migliore := []
	var mv := 999999
	var nn := s.size()
	if nn <= 14:
		for mask in range(1, 1 << nn):
			var t := 0
			var c := 0
			for i in nn:
				if mask & (1 << i):
					t += s[i]
					c += 1
			if t >= costo and (t * 100 + c) < mv:
				mv = t * 100 + c
				migliore = []
				for i in nn:
					if mask & (1 << i):
						migliore.append(s[i])
		return migliore
	# molte banconote: prendo dalle grandi e poi tolgo il superfluo
	s.reverse()
	var r := []
	var t := 0
	for b in s:
		if t >= costo:
			break
		r.append(b)
		t += b
	return r

static func pagabile(soldi_: Array, importi: Array) -> bool:
	return importi.is_empty() or not distribuzione(soldi_, importi).is_empty()

# si può distribuire esattamente: ogni importo con un gruppo di banconote, senza resto?
static func distribuzione(soldi_: Array, importi: Array) -> Array:
	var tot := 0
	for x in importi:
		tot += int(x)
	if tot > Dati.somma(soldi_):
		return []
	var conta := [0, 0, 0, 0]
	for b in soldi_:
		conta[int(b)] += 1
	var ord_ := []
	for i in importi.size():
		ord_.append(i)
	ord_.sort_custom(func(a, b): return importi[a] > importi[b])
	var ris := []
	ris.resize(importi.size())
	if _assegna(ord_, 0, importi, conta, ris):
		return ris
	return []

static func _assegna(ord_: Array, k: int, importi: Array, conta: Array, ris: Array) -> bool:
	if k >= ord_.size():
		return true
	var x := int(importi[ord_[k]])
	for c3 in range(mini(conta[3], x / 3), -1, -1):
		var r3 := x - 3 * c3
		for c2 in range(mini(conta[2], r3 / 2), -1, -1):
			var c1 := r3 - 2 * c2
			if c1 <= conta[1]:
				conta[3] -= c3
				conta[2] -= c2
				conta[1] -= c1
				var b := []
				for i in c3:
					b.append(3)
				for i in c2:
					b.append(2)
				for i in c1:
					b.append(1)
				ris[ord_[k]] = b
				if _assegna(ord_, k + 1, importi, conta, ris):
					return true
				conta[3] += c3
				conta[2] += c2
				conta[1] += c1
	return false

func lancia(chi := -1, cosa := "") -> int:
	var v := rng.randi_range(1, 6)
	dadi.emit([v], chi, cosa)
	return v

func pausa(s: float) -> void:
	if finti or s <= 0:
		return
	await get_tree().create_timer(s * lento).timeout
	# lo schermo può chiedere di aspettare che finisca di raccontare (animazioni, riquadro in alto)
	var t := 0.0
	while frena.is_valid() and frena.call() and t < 8.0:
		await get_tree().create_timer(0.15).timeout
		t += 0.15

# ================================================================== PARTITA
func gioca() -> void:
	var id := _id_partita
	if presidente < 0:
		fase = 0
		cambiato.emit()
		annuncio.emit("Elezione del primo Presidente", "Il Parlamento sceglie chi governerà la Repubblica delle Banane")
		await elezione("iniziale", 0)
	while not fine and id == _id_partita:
		await turno()
	if id == _id_partita:
		chiudi_partita()

func chiudi_partita() -> void:
	fine = true
	fase = 10
	var cl := []
	for g in n():
		cl.append({"g": g, "nome": nome(g), "conto": conto(g), "fam": G[g]["fam"]})
	cl.sort_custom(func(a, b): return a["conto"] > b["conto"])
	nota("Fine della partita: gli aiuti allo sviluppo sono finiti.", "fine")
	for x in cl:
		nota("%s: %d milioni in Svizzera" % [x["nome"], x["conto"]], "fine")
	cambiato.emit()
	finita.emit(cl)

signal inizio_round

func turno() -> void:
	inizio_round.emit()
	round_n += 1
	nota("===== ROUND %d =====" % round_n, "round")
	# fase 1
	fase = 1
	pretesto = false
	banca = "aperta"
	if round_n > banca_sicura_fino:
		squadra_banca = true
	bloccate = []
	armati = false
	appello = -1
	chiesa_extra = {}
	rivelati = false
	for g in n():
		G[g]["luogo"] = ""
		G[g]["ribelle"] = false
	cambiato.emit()
	await rientri_esilio()
	annuncio.emit("Round %d" % round_n, "Fase 1: si pescano le carte politiche")
	for g in n():
		if G[g]["esilio"] == "" and G[g]["vivo"]:
			pesca(g)
			pesca(g)
	nota("Ogni famiglia pesca due carte politiche.")
	cambiato.emit()
	await finestra_carte("Fase 1: puoi mettere in gioco carte Influenza o giocare carte Evento.", 1)
	await limite_mano_tutti()
	# fase 2
	fase = 2
	cambiato.emit()
	await carta_competenza()
	if presidente < 0:
		await elezione("dimissioni", 0)
	await assegna_uffici()
	# fase 3
	fase = 3
	cambiato.emit()
	if aiuti.size() < 8:
		fine = true
		return
	var pescate := []
	for i in 8:
		pescate.append(banconota())
	G[presidente]["soldi"].append_array(pescate)
	soldi_mossi.emit(-1, presidente, pescate)
	nota("%s riceve gli aiuti allo sviluppo dall'estero (otto banconote coperte)." % nome(presidente))
	annuncio.emit("Fase 3: aiuti dall'estero", "%s pesca otto banconote" % nome(presidente))
	cambiato.emit()
	await pausa(1.6)
	# fase 4
	fase = 4
	cambiato.emit()
	await bilancio(pescate)
	# fase 5
	fase = 5
	cambiato.emit()
	await finestra_carte("Prima di scegliere dove passare il turno puoi giocare carte Evento o Donazioni.", 5)
	await scegli_luoghi()
	# fase 6
	fase = 6
	cambiato.emit()
	await assassinii()
	# fase 7
	fase = 7
	cambiato.emit()
	if banca == "aperta":
		await operazioni_banca()
	elif banca == "pranzo":
		nota("La banca è chiusa per pranzo: si potrà andare alla fine del turno.")
	else:
		nota("La banca è chiusa per tutto il turno.")
	# fase 8
	fase = 8
	cambiato.emit()
	var golpe_fatto: bool = await forse_golpe()
	# fase 9
	fase = 9
	cambiato.emit()
	if golpe_fatto:
		await conseguenze_golpe()
	if banca == "pranzo":
		banca = "aperta"
		nota("La banca riapre dopo pranzo.")
		await operazioni_banca()
	# fine round: tornano in vita
	for g in n():
		if not G[g]["vivo"]:
			G[g]["vivo"] = true
			nota("La famiglia di %s sceglie un nuovo capo." % nome(g))
	if cugino != "":
		cugino = ""
	cambiato.emit()
	if presidente < 0:
		await elezione("morte", dopo(round_n))

# ------------------------------------------------------------------ esilio
func rientri_esilio() -> void:
	for g in n():
		if G[g]["esilio"] == "":
			continue
		var v = await chiedi(g, {"tipo": "rientro", "t": "Sei in esilio nella %s. Rientri nella Repubblica?" % Dati.AREE[G[g]["esilio"]]["n"],
			"opz": [opzione("si", "Rientro"), opzione("no", "Resto in esilio")]})
		if str(v) != "si":
			continue
		G[g]["esilio"] = ""
		nota("%s rientra dall'esilio." % nome(g), "esilio")
		var m: int = uffici.get("ministro", -1)
		if attivo(m) and m != g and presidente >= 0:
			var v2 = await chiedi(m, {"tipo": "rientro_m", "t": "%s rientra dall'esilio. Lo fai eliminare dalla Polizia? (gratis e sicuro)" % nome(g),
				"opz": [opzione("si", "Eliminalo", {"img": "ruoli/ministro"}), opzione("no", "Lascialo stare")], "chi": g})
			if str(v2) == "si":
				if not await difese(g, m):
					nota("La Polizia di %s accoglie %s all'aeroporto... per sempre." % [nome(m), nome(g)], "morte")
					annuncio.emit("Bentornato!", "%s viene eliminato al rientro" % nome(g))
					await uccidi(g, m)
		cambiato.emit()

# ------------------------------------------------------------------ fase 1
func limite_mano_tutti() -> void:
	for g in n():
		while G[g]["mano"].size() + G[g]["infl"].size() > LIMITE_MANO and G[g]["mano"].size() > 0:
			var opz_ := []
			for c in G[g]["mano"]:
				opz_.append(opzione(c, Dati.CARTE[c]["n"], {"img": "carte/" + c}))
			var v = await chiedi(g, {"tipo": "scarta", "t": "Hai più di sei carte: scegline una da scartare.", "opz": opz_})
			var c := str(v)
			if not G[g]["mano"].has(c):
				c = G[g]["mano"][0]
			scarta(g, c)
			nota("%s scarta una carta (limite di sei)." % nome(g))
	cambiato.emit()

# carte giocabili «in qualsiasi momento durante il tuo turno» e influenze (fase 1)
func carte_libere(g: int, momento: int) -> Array:
	var r := []
	if not attivo(g):
		return r
	for c in G[g]["mano"]:
		var k: String = Dati.CARTE[c]["k"]
		if k == "inf" and momento == 1 and not Dati.CARTE[c].has("truccato"):
			r.append(c)
		elif k == "don":
			r.append(c)
		elif c in ["ev_festa", "ev_coalizione", "ev_riforme", "ev_chiesa", "ev_spia", "ev_volantinaggio", "ev_armamenti", "ev_agricoltori", "ev_erede"]:
			if requisiti_ok(g, c):
				r.append(c)
	return r

func requisiti_ok(g: int, c: String) -> bool:
	var d: Dictionary = Dati.CARTE[c]
	if d.has("req_uno"):
		var ok := false
		for x in d["req_uno"]:
			if ha_infl(g, x):
				ok = true
		if not ok:
			return false
	if d.has("req_due"):
		var k := 0
		for x in d["req_due"]:
			if ha_infl(g, x):
				k += 1
		if k < 2:
			return false
	if d.has("req"):
		for x in d["req"]:
			if not ha_infl(g, x):
				return false
	if c == "ev_coalizione":
		for h in n():
			if h != g and G[h]["infl"].size() >= 2:
				return true
		return false
	return true

func finestra_carte(testo: String, momento: int) -> void:
	for g in ordine_da(maxi(presidente, 0)):
		var giro := 0
		while giro < 6:
			giro += 1
			var lib := carte_libere(g, momento)
			if lib.is_empty():
				break
			var o := []
			for c in lib:
				o.append(opzione(c, Dati.CARTE[c]["n"], {"img": "carte/" + c}))
			o.append(opzione("", "Nessuna"))
			var v = await chiedi(g, {"tipo": "carta_libera", "t": testo, "opz": o})
			var c := str(v)
			if c == "" or not lib.has(c):
				break
			await gioca_carta_libera(g, c)

func gioca_carta_libera(g: int, c: String) -> void:
	var k: String = Dati.CARTE[c]["k"]
	if k == "inf":
		G[g]["mano"].erase(c)
		G[g]["infl"].append(c)
		nota("%s mette in gioco l'influenza «%s» (%d voti)." % [nome(g), Dati.CARTE[c]["n"], valore_infl(g, c)], "carta")
		parla.emit(g, Dati.CARTE[c]["n"] + " sono con me!")
		cambiato.emit()
		return
	scarta(g, c)
	match c:
		"don_1", "don_2", "don_3", "don_4":
			var b := banconota()
			if b > 0:
				G[g]["soldi"].append(b)
				soldi_mossi.emit(-1, g, [b])
			nota("%s riceve una donazione segreta del partito." % nome(g), "carta")
		"ev_festa":
			banca = "festa"
			nota("%s: la Banca Centrale dichiara un giorno di festa. Chiusa per tutto il round!" % nome(g), "carta")
			annuncio.emit("Giorno di festa", "La banca resta chiusa per tutto il round")
		"ev_coalizione":
			var o := []
			for h in n():
				if h != g and G[h]["infl"].size() >= 2:
					o.append(opzione(h, nome(h)))
			var v = await chiedi(g, {"tipo": "giocatore", "t": "Rompere la coalizione: chi deve scartare un'influenza?", "opz": o})
			var h := int(v) if str(v).is_valid_int() else int(o[0]["v"])
			if h >= 0 and h < n() and G[h]["infl"].size() >= 2:
				var o2 := []
				for x in G[h]["infl"]:
					o2.append(opzione(x, Dati.CARTE[x]["n"], {"img": "carte/" + x}))
				var v2 = await chiedi(h, {"tipo": "scarta", "t": "Rompere la coalizione: scegli l'influenza da scartare.", "opz": o2})
				var x := str(v2)
				if not G[h]["infl"].has(x):
					x = G[h]["infl"][0]
				scarta(h, x)
				nota("%s rompe la coalizione di %s, che perde «%s»." % [nome(g), nome(h), Dati.CARTE[x]["n"]], "carta")
				offesa(h, g, 2.0)
		"ev_riforme":
			appello = g
			nota("%s lancia un appello per le riforme: reclama i voti delle influenze minori fino a fine round." % nome(g), "carta")
		"ev_chiesa":
			chiesa_extra[g] = 5
			nota("%s distrugge la Chiesa: 5 voti in più fino a fine round." % nome(g), "carta")
		"ev_spia":
			var o := []
			for h in n():
				if h != g:
					o.append(opzione(h, nome(h)))
			var v = await chiedi(g, {"tipo": "giocatore", "t": "Spia in Svizzera: di chi vuoi vedere il conto?", "opz": o})
			var h := int(v) if str(v).is_valid_int() else int(o[0]["v"])
			if h >= 0 and h < n():
				nota("%s manda una spia in Svizzera a guardare il conto di %s." % [nome(g), nome(h)], "carta")
				await chiedi(g, {"tipo": "info", "t": "Il conto svizzero di %s: %d milioni." % [nome(h), conto(h)], "opz": [opzione("ok", "Ho visto")]})
		"ev_volantinaggio":
			nota("%s: gli studenti fanno volantinaggio. Ovviamente nessun effetto." % nome(g), "carta")
		"ev_armamenti":
			armati = true
			nota("%s distribuisce armi: per tutto il round dimostranti, scioperanti, rivoltosi e studenti sono armati." % nome(g), "carta")
		"ev_agricoltori", "ev_erede":
			var o := []
			for b in ["brigata1", "brigata2", "brigata3"]:
				o.append(opzione(b, Dati.PEDINE[b]["n"]))
			var v = await chiedi(g, {"tipo": "brigata", "t": "Quale brigata resta ferma in caso di Golpe in questo round?", "opz": o})
			var b := str(v) if str(v) in ["brigata1", "brigata2", "brigata3"] else "brigata1"
			bloccate.append(b)
			nota("%s: la %s non potrà muovere né combattere in questo round." % [nome(g), Dati.PEDINE[b]["n"]], "carta")
	cambiato.emit()

# ------------------------------------------------------------------ elezioni e votazioni
func fonti_voto(g: int, con_uffici: bool, usate: Dictionary) -> Array:
	var r := []
	if not attivo(g):
		return r
	if con_uffici:
		if g == presidente and not usate.has("u:presidente"):
			r.append({"v": "u:presidente", "t": "Presidente", "voti": 1, "img": "ruoli/presidente"})
		for u in uffici_di(g):
			if not usate.has("u:" + u):
				r.append({"v": "u:" + u, "t": Dati.NOMI_UFFICI_BREVI[u], "voti": 1, "img": "ruoli/" + u})
	for c in G[g]["infl"]:
		if Dati.CARTE[c].has("truccato"):
			continue
		if not usate.has("i:" + c):
			r.append({"v": "i:" + c, "t": Dati.CARTE[c]["n"], "voti": valore_infl(g, c), "img": "carte/" + c})
	for c in G[g]["mano"]:
		var k: String = Dati.CARTE[c]["k"]
		if (k == "inf" and not Dati.CARTE[c].has("truccato")) or k == "voto":
			var v := valore_infl(g, c) if k == "inf" else int(Dati.CARTE[c]["voti"])
			r.append({"v": "h:" + c, "t": Dati.CARTE[c]["n"], "voti": v, "img": "carte/" + c})
	if chiesa_extra.has(g) and not usate.has("x:chiesa"):
		r.append({"v": "x:chiesa", "t": "Distruzione della Chiesa", "voti": 5, "img": "carte/ev_chiesa"})
	if appello == g and not usate.has("x:appello"):
		var tot := 0
		for h in n():
			if h != g:
				for c in G[h]["infl"]:
					if valore_infl(h, c) < 5:
						tot += valore_infl(h, c)
		if tot > 0:
			r.append({"v": "x:appello", "t": "Appello per le riforme", "voti": tot, "img": "carte/ev_riforme"})
	return r

## Votazione in due turni. opzioni: [{v, t}], restituisce {"tot": {v: voti}, "vince": v, "dettagli": [...]}
func votazione(titolo: String, opzioni_: Array, primo: int, con_uffici := true, parita_presidente := true, tipo := "voto") -> Dictionary:
	var ricomincia := true
	var ris := {}
	var giri := 0
	while ricomincia and giri < 3:
		giri += 1
		ricomincia = false
		var tot := {}
		for o in opzioni_:
			tot[str(o["v"])] = 0
		var usate := {}
		var dettagli := []
		var solo_primo := false
		for turno_v in 2:
			if turno_v == 1 and solo_primo:
				break
			for g in ordine_da(primo):
				if not attivo(g):
					continue
				var fonti := fonti_voto(g, con_uffici, usate.get(g, {}))
				var ev := []
				if turno_v == 0:
					for c in ["ev_corrente", "ev_recesso"]:
						if G[g]["mano"].has(c):
							ev.append({"v": c, "t": Dati.CARTE[c]["n"], "img": "carte/" + c})
				if fonti.is_empty() and ev.is_empty():
					continue
				var d := {"tipo": tipo, "t": "%s - %s turno di voto" % [titolo, "primo" if turno_v == 0 else "secondo"],
					"opz": opzioni_, "fonti": fonti, "eventi": ev, "tot": tot.duplicate()}
				var v = await chiedi(g, d)
				var risp := _leggi_voto(v)
				if risp["e"] != "" and G[g]["mano"].has(risp["e"]) and turno_v == 0:
					scarta(g, risp["e"])
					solo_primo = true
					nota("%s gioca «%s»: conterà solo il primo turno di voto." % [nome(g), Dati.CARTE[risp["e"]]["n"]], "carta")
				var o := str(risp["o"])
				if not tot.has(o) or risp["f"].is_empty():
					continue
				var somma_v := 0
				for f in risp["f"]:
					var trovata := {}
					for x in fonti:
						if x["v"] == f:
							trovata = x
					if trovata.is_empty():
						continue
					if not usate.has(g):
						usate[g] = {}
					usate[g][f] = true
					somma_v += int(trovata["voti"])
					var fs := str(f)
					if fs.begins_with("h:"):
						var c := fs.substr(2)
						if Dati.CARTE[c]["k"] == "inf":
							G[g]["mano"].erase(c)
							G[g]["infl"].append(c)
							usate[g]["i:" + c] = true
						else:
							scarta(g, c)
				if somma_v > 0 and tipo in ["bilancio", "elezione", "sfiducia"]:
					scena_bilancio.emit("voto", {"g": g, "o": o, "voti": somma_v})
					await pausa(1.3)
				if somma_v > 0:
					tot[o] += somma_v
					dettagli.append({"g": g, "o": o, "voti": somma_v})
					var et := o
					for x in opzioni_:
						if str(x["v"]) == o:
							et = x["t"]
					nota("%s: %d voti a %s." % [nome(g), somma_v, et], "voto")
					voto_dato(g, o, tipo)
				cambiato.emit()
		ris = {"tot": tot, "dettagli": dettagli}
		# riconteggio
		for g in ordine_da(primo):
			if attivo(g) and G[g]["mano"].has("ev_riconteggio"):
				var v = await chiedi(g, {"tipo": "riconteggio", "t": "Risultato: %s. Giochi «Riconteggio» e fai ripetere la votazione?" % _riassunto(tot, opzioni_),
					"opz": [opzione("si", "Riconteggio!", {"img": "carte/ev_riconteggio"}), opzione("no", "No")], "tot": tot})
				if str(v) == "si":
					scarta(g, "ev_riconteggio")
					nota("%s chiede il riconteggio: la votazione si ripete." % nome(g), "carta")
					ricomincia = true
					break
	var tot2: Dictionary = ris["tot"]
	var mx := -1
	var vinc := []
	for k in tot2:
		if tot2[k] > mx:
			mx = tot2[k]
			vinc = [k]
		elif tot2[k] == mx:
			vinc.append(k)
	ris["vince"] = vinc[0] if vinc.size() == 1 else ""
	ris["pari"] = vinc
	return ris

func _riassunto(tot: Dictionary, opzioni_: Array) -> String:
	var p := []
	for o in opzioni_:
		p.append("%s %d" % [o["t"], tot.get(str(o["v"]), 0)])
	return ", ".join(p)

func _leggi_voto(v) -> Dictionary:
	var r := {"o": "", "f": [], "e": ""}
	if v is String and (v.begins_with("{")):
		var j = JSON.parse_string(v)
		if j is Dictionary:
			v = j
	if v is Dictionary:
		r["o"] = str(v.get("o", ""))
		var f = v.get("f", [])
		if f is Array:
			for x in f:
				r["f"].append(str(x))
		r["e"] = str(v.get("e", ""))
	return r

func elezione(tipo: String, primo: int) -> void:
	var tentativi := 0
	while true:
		tentativi += 1
		# candidature
		var candidati := []
		var giro := []
		if tipo == "junta":
			giro = ordine_da(primo).filter(func(g): return parti.get(g, "") == "r" and attivo(g))
		else:
			giro = ordine_da(primo).filter(func(g): return attivo(g))
		for g in giro:
			var o := []
			for h in n():
				if attivo(h) and not candidati.has(h):
					o.append(opzione(h, nome(h) + (" (te stesso)" if h == g else ""), {"fam": G[h]["fam"]}))
			o.append(opzione(-1, "Nessuna candidatura"))
			var v = await chiedi(g, {"tipo": "candidato", "t": "Elezione del Presidente: vuoi candidare qualcuno?", "opz": o, "candidati": candidati.duplicate()})
			var h := int(v) if str(v).is_valid_int() else -1
			if h >= 0 and h < n() and attivo(h) and not candidati.has(h):
				candidati.append(h)
				nota(("%s si candida alla presidenza." % nome(g)) if h == g else ("%s candida %s alla presidenza." % [nome(g), nome(h)]), "voto")
				cambiato.emit()
		if candidati.is_empty():
			candidati.append(giro[0] if not giro.is_empty() else primo)
		var o2 := []
		for h in candidati:
			o2.append(opzione(str(h), nome(h), {"fam": G[h]["fam"]}))
		var r := {}
		# la scena: chi vota in fila con i suoi voti, una riga per ogni candidato
		var gente := []
		for g in (giro if tipo == "junta" else ordine_da(primo).filter(func(g): return attivo(g))):
			gente.append({"g": g, "voti": 1 if tipo == "junta" else voti_totali(g), "promessi": 0})
		var righe := []
		for h in candidati:
			righe.append({"v": str(h), "t": nome(h)})
		scena_bilancio.emit("apri", {"p": -1, "gente": gente, "opz": righe,
			"titolo": "LA JUNTA SCEGLIE IL PRESIDENTE" if tipo == "junta" else "ELEZIONE DEL PRESIDENTE"})
		await pausa(3.0)
		if tipo == "junta":
			r = await voto_junta(o2, giro)
		else:
			r = await votazione("Elezione del Presidente", o2, primo, tipo != "iniziale", false, "elezione")
		if r["vince"] != "":
			scena_bilancio.emit("esito", {"ok": true, "testo": "PRESIDENTE: " + nome(int(r["vince"])).to_upper()})
			await pausa(3.6)
			scena_bilancio.emit("chiudi", {})
			nomina_presidente(int(r["vince"]))
			return
		scena_bilancio.emit("esito", {"ok": false, "testo": "PAREGGIO: SI RIVOTA"})
		await pausa(3.0)
		scena_bilancio.emit("chiudi", {})
		if tentativi >= 4:
			var h := int(r["pari"][rng.randi_range(0, r["pari"].size() - 1)])
			nota("Dopo troppi pareggi il Parlamento sceglie a sorte.", "voto")
			nomina_presidente(h)
			return
		nota("Pareggio! Si vota di nuovo.", "voto")
		if tipo == "iniziale":
			for g in n():
				for c in G[g]["mano"].duplicate():
					scarta(g, c)
				for i in 5:
					pesca(g)
			var b := banconota()
			if b > 0:
				G[0]["soldi"].append(b)
			nota("Tutti scartano le carte politiche e ne pescano cinque nuove; %s prende la prima banconota degli aiuti." % nome(0))
			if aiuti.size() < 8:
				fine = true
				return
		cambiato.emit()

func voto_junta(o2: Array, giro: Array) -> Dictionary:
	var tot := {}
	for o in o2:
		tot[o["v"]] = 0
	for g in giro:
		var v = await chiedi(g, {"tipo": "voto_junta", "t": "La Junta sceglie il nuovo Presidente: un voto a testa.", "opz": o2})
		if tot.has(str(v)):
			tot[str(v)] += 1
			scena_bilancio.emit("voto", {"g": g, "o": str(v), "voti": 1})
			nota("%s vota per %s." % [nome(g), nome(int(str(v)))], "voto")
			await pausa(1.3)
	var mx := -1
	var vinc := []
	for k in tot:
		if tot[k] > mx:
			mx = tot[k]
			vinc = [k]
		elif tot[k] == mx:
			vinc.append(k)
	if vinc.size() > 1 and leader >= 0 and attivo(leader):
		var o := []
		for k in vinc:
			o.append(opzione(k, nome(int(k))))
		var v = await chiedi(leader, {"tipo": "candidato_finale", "t": "Pareggio nella Junta: decidi tu il nuovo Presidente.", "opz": o})
		if vinc.has(str(v)):
			vinc = [str(v)]
	return {"tot": tot, "vince": vinc[0] if vinc.size() == 1 else vinc[0], "pari": vinc}

func nomina_presidente(h: int) -> void:
	var vecchio := presidente
	presidente = h
	# gli uffici del nuovo presidente passano al cugino (uno solo, gli altri restano vacanti)
	cugino = ""
	for u in Dati.UFFICI:
		if uffici.get(u, -1) == h:
			if cugino == "":
				cugino = u
			else:
				uffici[u] = -1
	if vecchio >= 0 and vecchio != h and G[vecchio]["vivo"]:
		# il presidente dimissionario dà i soldi al nuovo e prende i suoi uffici
		pass
	nota("%s è il nuovo Presidente della Repubblica!" % nome(h), "presidente")
	annuncio.emit("¡Viva el Presidente!", nome(h) + " guida la Repubblica")
	parla.emit(h, "Il popolo ha scelto. Il popolo ha sempre ragione.")
	cambiato.emit()

# ------------------------------------------------------------------ fase 2
func carta_competenza() -> void:
	if presidente < 0:
		return
	for g in ordine_da(dopo(presidente)):
		if attivo(g) and G[g]["mano"].has("ev_competenza") and g != presidente:
			var v = await chiedi(g, {"tipo": "competenza", "t": "Giochi «Competenza presidenziale»? Se 2/3 dei voti sono contro il Presidente, decade.",
				"opz": [opzione("si", "Sfiducia!", {"img": "carte/ev_competenza"}), opzione("no", "No")]})
			if str(v) == "si":
				scarta(g, "ev_competenza")
				nota("%s chiede un voto di sfiducia contro %s!" % [nome(g), nome(presidente)], "carta")
				var gente := []
				for h in ordine_da(dopo(presidente)):
					if attivo(h):
						gente.append({"g": h, "voti": voti_totali(h), "promessi": 0})
				scena_bilancio.emit("apri", {"p": -1, "gente": gente, "titolo": "SFIDUCIA A " + nome(presidente).to_upper(),
					"opz": [{"v": "contro", "t": "Contro"}, {"v": "per", "t": "Per il Presidente"}]})
				await pausa(3.0)
				var r := await votazione("Sfiducia al Presidente", [opzione("contro", "Contro il Presidente"), opzione("per", "Per il Presidente")], dopo(presidente), true, false, "sfiducia")
				var c: int = r["tot"].get("contro", 0)
				var p: int = r["tot"].get("per", 0)
				var passa := c > 0 and c * 3 >= (c + p) * 2
				scena_bilancio.emit("esito", {"ok": not passa, "testo": "IL PRESIDENTE DECADE!" if passa else "SFIDUCIA RESPINTA", "sotto": "%d a %d" % [c, p]})
				await pausa(3.6)
				scena_bilancio.emit("chiudi", {})
				if c > 0 and c * 3 >= (c + p) * 2:
					nota("Sfiducia approvata: %s decade!" % nome(presidente), "presidente")
					annuncio.emit("Il Presidente decade!", "%d voti contro, %d a favore" % [c, p])
					offesa(presidente, g, 3.0)
					var vecchio := presidente
					presidente = -1
					await elezione("dimissioni", dopo(vecchio))
				else:
					nota("La sfiducia fallisce (%d contro, %d a favore)." % [c, p], "voto")
				return

func assegna_uffici() -> void:
	var p := presidente
	annuncio.emit("Fase 2: incarichi di governo", nome(p) + " assegna gli uffici")
	for u in Dati.UFFICI:
		uffici[u] = -1
	cugino = ""
	var idonei := []
	for g in n():
		if g != p and attivo(g):
			idonei.append(g)
	var conta := {}
	for g in idonei:
		conta[g] = 0
	var da_fare := Dati.UFFICI.duplicate()
	var restanti := da_fare.size()
	for u in da_fare:
		var o := []
		var senza := 0
		for g in idonei:
			if conta[g] == 0:
				senza += 1
		for g in idonei:
			if conta[g] >= 2:
				continue
			if u.begins_with("generale") and _ha_generale(g):
				continue
			# ogni famiglia deve avere almeno un ufficio
			if conta[g] >= 1 and senza >= restanti:
				continue
			o.append(opzione(g, nome(g), {"fam": G[g]["fam"]}))
		restanti -= 1
		if o.is_empty():
			if cugino == "":
				cugino = u
				uffici[u] = p
				nota("Il cugino del Presidente prende l'incarico di %s." % Dati.NOMI_UFFICI[u])
			continue
		var v = await chiedi(p, {"tipo": "ufficio", "t": "A chi affidi l'incarico di %s?" % Dati.NOMI_UFFICI[u], "opz": o, "uff": u, "img": "ruoli/" + u})
		var g := int(v) if str(v).is_valid_int() else -1
		var ok := false
		for x in o:
			if int(x["v"]) == g:
				ok = true
		if not ok:
			g = int(o[0]["v"])
		uffici[u] = g
		conta[g] += 1
		nota("%s nomina %s %s." % [nome(p), nome(g), Dati.NOMI_UFFICI[u]], "ufficio")
		incarico.emit(g, u)
		cambiato.emit()
		await pausa(1.9)
	# esiliati: il cugino prende uno degli uffici vacanti
	await pausa(0.3)

func _ha_generale(g: int) -> bool:
	for u in ["generale1", "generale2", "generale3"]:
		if uffici.get(u, -1) == g:
			return true
	return false

# ------------------------------------------------------------------ fase 4: bilancio
func bilancio(pescate: Array) -> void:
	var p := presidente
	annuncio.emit("Fase 4: il Bilancio", nome(p) + " propone come spartire gli aiuti")
	var proposta: Dictionary = await chiedi_bilancio(p, G[p]["soldi"], "Proponi il Bilancio: quanto dai a ogni famiglia?")
	promesse = proposta
	_annuncia_bilancio(p, proposta)
	await reazioni_bilancio(p, proposta)
	await _apri_scena_bilancio(p, proposta)
	var r := await votazione("Bilancio di %s" % nome(p), [opzione("si", "Approvato"), opzione("no", "Respinto")], p, true, true, "bilancio")
	var approvato: bool = r["tot"]["si"] > r["tot"]["no"] or (r["tot"]["si"] == r["tot"]["no"])
	scena_bilancio.emit("esito", {"ok": approvato, "testo": "BILANCIO APPROVATO" if approvato else "BILANCIO RESPINTO", "sotto": "%d a %d" % [int(r["tot"]["si"]), int(r["tot"]["no"])]})
	await pausa(3.6)
	if approvato:
		scena_bilancio.emit("chiudi", {})
		nota("Il Bilancio è approvato (%d sì, %d no)." % [r["tot"]["si"], r["tot"]["no"]], "voto")
		annuncio.emit("Bilancio approvato", "%d sì, %d no" % [r["tot"]["si"], r["tot"]["no"]])
		await _distribuisci(p, proposta)
		return
	nota("Il Bilancio è respinto (%d sì, %d no)! C'è un pretesto per il Golpe." % [r["tot"]["si"], r["tot"]["no"]], "voto")
	annuncio.emit("Bilancio respinto!", "Ora c'è un pretesto per il Golpe")
	pretesto = true
	# Budget alternativo
	var alt := -1
	var proposta2 := {}
	for g in ordine_da(dopo(p)):
		if attivo(g) and g != p and G[g]["mano"].has("ev_budget"):
			var v = await chiedi(g, {"tipo": "budget_alt", "t": "Giochi «Budget alternativo»? Il Presidente deve darti 7 banconote e proponi tu un nuovo bilancio.",
				"opz": [opzione("si", "Sì, gioco", {"img": "carte/ev_budget"}), opzione("no", "No")]})
			if str(v) == "si":
				alt = g
				break
	if alt >= 0:
		scarta(alt, "ev_budget")
		var date := []
		var pool: Array = pescate.duplicate()
		pool.sort()
		for i in 7:
			if pool.is_empty():
				break
			var b = pool.pop_front()
			if G[p]["soldi"].has(b):
				G[p]["soldi"].erase(b)
				date.append(b)
		G[alt]["soldi"].append_array(date)
		nota("%s gioca «Budget alternativo»: riceve 7 banconote dal Presidente e propone un nuovo bilancio." % nome(alt), "carta")
		proposta2 = await chiedi_bilancio(alt, date, "Budget alternativo: come spartisci queste banconote?")
		_annuncia_bilancio(alt, proposta2)
		await _apri_scena_bilancio(alt, proposta2)
		var r2 := await votazione("Budget alternativo", [opzione("si", "Approvato"), opzione("no", "Respinto")], p, true, true, "bilancio")
		var ok2: bool = r2["tot"]["si"] >= r2["tot"]["no"]
		scena_bilancio.emit("esito", {"ok": ok2, "testo": "BUDGET APPROVATO" if ok2 else "BUDGET RESPINTO", "sotto": "%d a %d" % [int(r2["tot"]["si"]), int(r2["tot"]["no"])]})
		await pausa(3.6)
		if r2["tot"]["si"] >= r2["tot"]["no"]:
			scena_bilancio.emit("chiudi", {})
			nota("Il Budget alternativo è approvato.", "voto")
			await _distribuisci(alt, proposta2)
			return
	# il Ministro può imporre il bilancio con la polizia
	var m: int = uffici.get("ministro", -1)
	if attivo(m):
		var o := [opzione("p", "Imponi il Bilancio del Presidente"), opzione("no", "Non intervenire")]
		if alt >= 0:
			o.insert(1, opzione("a", "Imponi il Budget alternativo"))
		var v = await chiedi(m, {"tipo": "forza_bilancio", "t": "Bilancio respinto. Mandi la Polizia ad occupare il Parlamento per imporlo?", "opz": o,
			"proposta": proposta, "img": "ruoli/ministro"})
		if str(v) == "p" or (str(v) == "a" and alt >= 0):
			scena_bilancio.emit("forza", {"m": m})
			await pausa(5.0)
			scena_bilancio.emit("chiudi", {})
			banca = "pranzo"
			nota("%s fa occupare il Parlamento dalla Polizia: il bilancio passa con la forza. La banca chiude per pranzo." % nome(m), "golpe")
			annuncio.emit("La Polizia occupa il Parlamento!", "Il bilancio passa con la forza")
			parla.emit(m, "Il Parlamento ha bisogno di... protezione.")
			if str(v) == "p":
				await _distribuisci(p, proposta)
			else:
				await _distribuisci(alt, proposta2)
			polizia_in_parlamento = true
			return
	scena_bilancio.emit("chiudi", {})
	if alt >= 0:
		nota("Nessuno impone un bilancio: %s si tiene le banconote del Budget alternativo." % nome(alt))
	banca = "ferie"
	nota("Nessun bilancio: %s si tiene tutto e la banca chiude per ferie." % nome(p))

var polizia_in_parlamento := false

## la scena del Bilancio: i personaggi in fila con i loro voti, le banconote promesse che volano su di loro
func _apri_scena_bilancio(p: int, proposta: Dictionary) -> void:
	var gente := []
	for g in ordine_da(p):
		if attivo(g):
			gente.append({"g": g, "voti": voti_totali(g), "promessi": int(proposta.get(g, proposta.get(str(g), 0)))})
	scena_bilancio.emit("apri", {"p": p, "gente": gente, "titolo": "IL BILANCIO DI " + nome(p).to_upper(),
		"opz": [{"v": "si", "t": "Approvato"}, {"v": "no", "t": "Respinto"}]})
	await pausa(4.0)

func _annuncia_bilancio(p: int, proposta: Dictionary) -> void:
	var parti_ := []
	var tot := 0
	for g in proposta:
		parti_.append("%s %d" % [nome(int(g)), int(proposta[g])])
		tot += int(proposta[g])
	nota("Bilancio di %s: %s (totale %d milioni)." % [nome(p), ", ".join(parti_) if not parti_.is_empty() else "nulla a nessuno", tot], "bilancio")
	ultimo_budget = {"chi": p, "p": proposta.duplicate()}
	cambiato.emit()

func chiedi_bilancio(p: int, banconote_: Array, testo: String) -> Dictionary:
	var altri := []
	for g in n():
		if g != p and G[g]["esilio"] == "":
			altri.append(g)
	var d := {"tipo": "bilancio", "t": testo, "altri": altri, "soldi": banconote_.duplicate(), "tasca": G[p]["soldi"].duplicate()}
	for prova in 3:
		var v = await chiedi(p, d)
		var prop := _leggi_bilancio(v, altri)
		var importi := []
		for g in prop:
			importi.append(prop[g])
		if pagabile(G[p]["soldi"], importi):
			return prop
		d["t"] = "Non puoi dare quegli importi senza fare resto: riprova."
	return {}

func _leggi_bilancio(v, altri: Array) -> Dictionary:
	if v is String and v.begins_with("{"):
		v = JSON.parse_string(v)
	var r := {}
	if v is Dictionary:
		for k in v:
			var g := int(str(k))
			if altri.has(g) and int(v[k]) > 0:
				r[g] = int(v[k])
	return r

func _distribuisci(p: int, proposta: Dictionary) -> void:
	var gs := []
	var importi := []
	for g in proposta:
		gs.append(g)
		importi.append(int(proposta[g]))
	var d := distribuzione(G[p]["soldi"], importi)
	if d.size() != gs.size():
		nota("%s non ha più le banconote per pagare quel bilancio: non distribuisce nulla." % nome(p))
		return
	for i in gs.size():
		for b in d[i]:
			G[p]["soldi"].erase(b)
			G[gs[i]]["soldi"].append(b)
		soldi_mossi.emit(p, int(gs[i]), d[i])
	for g in gs:
		ricevuto(int(g), p, int(proposta[g]))
	cambiato.emit()
	await pausa(1.0 + 0.9 * gs.size())

func reazioni_bilancio(p: int, proposta: Dictionary) -> void:
	# lascia parlare i giocatori (le IA minacciano o ringraziano): la logica sta in ia.gd
	parla_bilancio.emit(p, proposta)
	await pausa(0.8)

signal parla_bilancio(p: int, proposta: Dictionary)

# ------------------------------------------------------------------ fase 5
func scegli_luoghi() -> void:
	annuncio.emit("Fase 5: dove passi il turno?", "Ognuno sceglie in segreto la sua locazione")
	var lista := []
	for g in n():
		if not attivo(g):
			continue
		var o := []
		for l in Dati.LUOGHI:
			o.append(opzione(l, Dati.NOMI_LUOGHI[l], {"img": "luoghi/" + l}))
		for a in Dati.aree_tipo("ambasciata"):
			var et: String = ("Dimissioni ed esilio: " if g == presidente else "Esilio: ") + Dati.AREE[a]["n"]
			o.append(opzione("esilio:" + a, et, {"img": "luoghi/esilio"}))
		lista.append([g, {"tipo": "luogo", "t": "Dove passi il resto del turno? (Nessuno lo saprà fino agli attentati)", "opz": o, "banca": banca}])
	var r := await chiedi_tutti(lista)
	var dimesso := -1
	for g in r:
		var l := str(r[g])
		if l.begins_with("esilio:") and g == presidente:
			dimesso = g
			nota("%s SI DIMETTE da Presidente e fugge in esilio nella %s!" % [nome(g), Dati.AREE[l.substr(7)]["n"]], "presidente")
			annuncio.emit("Il Presidente si dimette!", "%s fugge nella %s" % [nome(g), Dati.AREE[l.substr(7)]["n"]])
			presidente = -1
			cugino = ""
		if l.begins_with("esilio:"):
			G[g]["esilio"] = l.substr(7)
			G[g]["luogo"] = "esilio"
			nota("%s fugge in esilio nella %s!" % [nome(g), Dati.AREE[G[g]["esilio"]]["n"]], "esilio")
			annuncio.emit("Esilio!", "%s si rifugia nella %s" % [nome(g), Dati.AREE[G[g]["esilio"]]["n"]])
			_cugino_vacanti()
		elif l in Dati.LUOGHI:
			G[g]["luogo"] = l
		else:
			G[g]["luogo"] = "casa"
	nota("Tutte le famiglie hanno scelto dove passare il turno.")
	cambiato.emit()
	if dimesso >= 0:
		await elezione("dimissioni", dopo(dimesso))

func _cugino_vacanti() -> void:
	pass

# ------------------------------------------------------------------ fase 6: assassinii
func assassinii() -> void:
	annuncio.emit("Fase 6: tentativi di assassinio", "Si dichiarano gli attentati, poi si scoprono le locazioni")
	var dich := []
	var m: int = uffici.get("ministro", -1)
	var primo := m if attivo(m) else presidente
	var squadra_usata := false
	for g in ordine_da(primo):
		if not attivo(g):
			continue
		var giro := 0
		while giro < 8:
			giro += 1
			var o := []
			if g == m and not squadra_usata:
				o.append(opzione("squadra", "Squadra della Morte (gratis)", {"img": "ruoli/ministro"}))
			for c in G[g]["mano"]:
				if Dati.CARTE[c]["k"] != "ass":
					continue
				if c == "ass_straniero" and (g == presidente or g == m):
					continue
				if c == "ass_ministro" and g != m:
					continue
				if c == "ass_monarchico" and not ha_infl(g, "inf_monarchici"):
					continue
				var costo := costo_assassino(g, c)
				if soldi(g) < costo:
					continue
				o.append(opzione(c, Dati.CARTE[c]["n"] + (" (%d mil.)" % costo if costo > 0 else ""), {"img": "carte/" + c}))
			if o.is_empty():
				break
			o.append(opzione("", "Nessun (altro) attentato"))
			var v = await chiedi(g, {"tipo": "attentato", "t": "Dichiari un tentativo di assassinio?", "opz": o, "dich": _dich_pubbliche(dich)})
			var c := str(v)
			if c == "" or not _in_opz(o, c):
				break
			# vittima
			var ov := []
			for h in n():
				if h != g and attivo(h):
					ov.append(opzione(h, nome(h), {"fam": G[h]["fam"]}))
			if ov.is_empty():
				break
			var vv = await chiedi(g, {"tipo": "vittima", "t": "Chi è la vittima?", "opz": ov, "carta": c})
			var vit := int(vv) if str(vv).is_valid_int() else int(ov[0]["v"])
			if not _in_opz(ov, str(vit)):
				vit = int(ov[0]["v"])
			# luogo
			var ol := []
			for l in Dati.LUOGHI:
				if c == "ass_paparazzo" and l != "amante":
					continue
				if c == "ass_scassinatore" and l != "casa":
					continue
				if c == "squadra" and l == "banca" and not squadra_banca:
					continue
				ol.append(opzione(l, Dati.NOMI_LUOGHI[l], {"img": "luoghi/" + l}))
			var vl = await chiedi(g, {"tipo": "dove", "t": "Dove colpisci %s?" % nome(vit), "opz": ol, "vittima": vit})
			var l := str(vl)
			if not _in_opz(ol, l):
				l = str(ol[0]["v"])
			if c == "squadra":
				squadra_usata = true
			else:
				var costo := costo_assassino(g, c)
				if costo > 0:
					paga(g, costo)
				if costo > 0 and ha_infl(g, "inf_banchieri") and not G[g].get("sconto_usato", false):
					G[g]["sconto_usato"] = true
				scarta(g, c)
			dich.append({"g": g, "c": c, "v": vit, "l": l})
			nota("%s dichiara: %s contro %s." % [nome(g), "Squadra della Morte" if c == "squadra" else Dati.CARTE[c]["n"], nome(vit)], "attentato")
			parla.emit(g, ["Niente di personale.", "Sono solo affari.", "Qualcuno deve pur farlo.", "Che peccato..."][rng.randi_range(0, 3)])
			offesa(vit, g, 1.5)
			cambiato.emit()
	for g in n():
		G[g].erase("sconto_usato")
	if dich.is_empty():
		nota("Nessun tentativo di assassinio in questo round.")
		return
	# si scoprono le locazioni
	annuncio.emit("Si scoprono le locazioni!", "")
	var loc := []
	for g in n():
		if G[g]["luogo"] != "":
			loc.append("%s: %s" % [nome(g), Dati.NOMI_LUOGHI.get(G[g]["luogo"], G[g]["luogo"])])
	nota("Locazioni - " + "; ".join(loc), "luoghi")
	rivelati = true
	cambiato.emit()
	rivela_luoghi.emit()
	await pausa(4.5)
	var morto_presidente := false
	for x in dich:
		var g: int = x["g"]
		var vit: int = x["v"]
		var c: String = x["c"]
		if not G[vit]["vivo"] or G[vit]["esilio"] != "":
			nota("L'attentato di %s contro %s va a vuoto: la vittima non c'è più." % [nome(g), nome(vit)])
			continue
		var preso: bool = G[vit]["luogo"] == x["l"]
		if c == "squadra" and x["l"] == "banca":
			squadra_banca = false
			banca_sicura_fino = round_n + 1
		var riesce := false
		var esito := ""
		match c:
			"ass_scassinatore":
				if G[vit]["luogo"] != "casa":
					var prima := soldi(vit)
					await _scena(x, "svaligiata", "la casa di %s è vuota: il ladro porta via %d milioni" % [nome(vit), mini(2, prima)])
					if prima > 0:
						paga(vit, mini(2, prima), g)
					nota("Lo scassinatore di %s svaligia la casa vuota di %s: %d milioni." % [nome(g), nome(vit), mini(2, prima)], "attentato")
				else:
					await _scena(x, "fuga", "%s è in casa: il ladro scappa a mani vuote" % nome(vit))
					nota("Lo scassinatore di %s trova %s in casa e scappa." % [nome(g), nome(vit)], "attentato")
				continue
			"ass_paparazzo":
				if preso:
					var s := soldi(vit)
					await _scena(x, "ricatto", "foto con l'amante: %s paga a %s tutti i suoi %d milioni" % [nome(vit), nome(g), s])
					soldi_mossi.emit(vit, g, G[vit]["soldi"].duplicate())
					for b in G[vit]["soldi"]:
						G[g]["soldi"].append(b)
					G[vit]["soldi"] = []
					nota("Il paparazzo di %s sorprende %s dall'amante: ricatto da %d milioni!" % [nome(g), nome(vit), s], "attentato")
					cambiato.emit()
				else:
					await _scena(x, "mancato", "%s non è dall'amante: niente foto" % nome(vit))
					nota("Il paparazzo di %s non trova %s dall'amante." % [nome(g), nome(vit)], "attentato")
				continue
			"ass_dilettante":
				if preso:
					riesce = lancia(g, "Assassino dilettante") >= 4
					if not riesce:
						esito = "sbagliato"
			"ass_psicotico":
				var d := lancia(g, "Assassino psicotico")
				if d <= 3:
					riesce = preso
				elif d <= 5:
					await _scena(x, "suicida", "l'assassino psicotico si toglie la vita: non succede nulla")
					nota("L'assassino psicotico di %s si suicida. Non succede nulla." % nome(g), "attentato")
					continue
				else:
					var d2 := lancia(g, "Assassino psicotico")
					if d2 >= 4 and G[g]["vivo"]:
						await _scena(x, "rivolta", "l'assassino psicotico si rivolta e uccide %s, il mandante!" % nome(g))
						nota("L'assassino psicotico si rivolta contro %s!" % nome(g), "attentato")
						await uccidi(g, -1)
						if g == presidente:
							morto_presidente = true
					else:
						await _scena(x, "se ne va", "l'assassino psicotico se ne va: non succede nulla")
						nota("L'assassino psicotico di %s se ne va. Non succede nulla." % nome(g), "attentato")
					continue
			_:
				riesce = preso
		if not riesce:
			await _scena(x, esito if esito != "" else "mancato", ("il dilettante sbaglia il colpo: %s si salva" % nome(vit)) if esito == "sbagliato" else ("%s non era lì" % nome(vit) if not preso else "%s è fortunato" % nome(vit)))
			nota("L'attentato di %s contro %s fallisce (era %s)." % [nome(g), nome(vit), "altrove" if not preso else "fortunato"], "attentato")
			continue
		# difese della vittima
		var salvo := await difese(vit, g)
		if salvo:
			await _scena(x, "salvo", "%s sventa l'attentato all'ultimo momento" % nome(vit))
			continue
		var assassino := g if G[g]["vivo"] else -1
		await _scena(x, "ucciso", "%s viene assassinato (%s)" % [nome(vit), Dati.NOMI_LUOGHI[x["l"]]])
		nota("%s è stato assassinato da %s (%s)!" % [nome(vit), nome(g), Dati.NOMI_LUOGHI[x["l"]]], "morte")
		await uccidi(vit, assassino)
		if vit == presidente:
			morto_presidente = true
		await pausa(0.8)
	await pausa(1.0)
	fine_attentati.emit()
	if morto_presidente:
		var vecchio := presidente
		presidente = -1
		await elezione("morte", dopo(vecchio))
	await cugino_uffici()

signal rivela_luoghi

## lo schermo mette in scena il tentativo (luogo, vittima se c'è, sicario, esito) e il motore aspetta
func _scena(x: Dictionary, esito: String, testo := "") -> void:
	attentato.emit(int(x["g"]), int(x["v"]), str(x["c"]), str(x["l"]), str(G[int(x["v"])]["luogo"]), esito, testo)
	await pausa(4.6)

func _in_opz(o: Array, v: String) -> bool:
	for x in o:
		if str(x["v"]) == v:
			return true
	return false

func _dich_pubbliche(dich: Array) -> Array:
	var r := []
	for x in dich:
		r.append({"g": x["g"], "v": x["v"], "c": x["c"]})
	return r

func costo_assassino(g: int, c: String) -> int:
	var k: int = Dati.CARTE[c].get("costo", 0)
	if k > 0 and ha_infl(g, "inf_banchieri") and not G[g].get("sconto_usato", false):
		k -= 1
	return k

func difese(vit: int, assassino: int) -> bool:
	var o := []
	if G[vit]["mano"].has("ass_monarchico") and ha_infl(vit, "inf_monarchici"):
		o.append(opzione("ass_monarchico", "Assassino Monarchico: annulla l'attentato", {"img": "carte/ass_monarchico"}))
	if G[vit]["mano"].has("cor_assassino") and soldi(vit) >= 2:
		o.append(opzione("cor_assassino", "Corrompi l'assassino (2 milioni, 3-6 ti salvi)", {"img": "carte/cor_assassino"}))
	if o.is_empty():
		return false
	o.append(opzione("", "Niente"))
	var v = await chiedi(vit, {"tipo": "difesa", "t": "%s ti ha preso! Ultima possibilità:" % nome(assassino), "opz": o})
	var c := str(v)
	if c == "ass_monarchico" and G[vit]["mano"].has(c):
		scarta(vit, c)
		nota("%s manda un Assassino Monarchico contro il sicario: attentato sventato!" % nome(vit), "attentato")
		return true
	if c == "cor_assassino" and G[vit]["mano"].has(c):
		scarta(vit, c)
		paga(vit, 2)
		var d := lancia(vit, "Corrompi l'assassino")
		if d >= 3:
			nota("%s corrompe l'assassino e si salva!" % nome(vit), "attentato")
			return true
		nota("%s prova a corrompere l'assassino, ma non basta." % nome(vit), "attentato")
	return false

func uccidi(vit: int, assassino: int) -> void:
	G[vit]["vivo"] = false
	for c in G[vit]["mano"].duplicate():
		scarta(vit, c)
	for c in G[vit]["infl"].duplicate():
		scarta(vit, c)
	if assassino >= 0 and G[assassino]["vivo"]:
		G[assassino]["soldi"].append_array(G[vit]["soldi"])
		soldi_mossi.emit(vit, assassino, G[vit]["soldi"].duplicate())
	else:
		aiuti_usati += G[vit]["soldi"].size()
		soldi_mossi.emit(vit, -1, G[vit]["soldi"].duplicate())
	G[vit]["soldi"] = []
	pretesto = true
	morte.emit(vit)
	cambiato.emit()

signal morte(g: int)

func cugino_uffici() -> void:
	if presidente < 0 or not attivo(presidente):
		return
	var vacanti := []
	for u in Dati.UFFICI:
		var h: int = uffici.get(u, -1)
		if h != presidente and (h < 0 or not attivo(h)):
			vacanti.append(u)
	if vacanti.is_empty() or cugino != "":
		return
	var o := []
	for u in vacanti:
		o.append(opzione(u, Dati.NOMI_UFFICI[u], {"img": "ruoli/" + u}))
	o.append(opzione("", "Nessuno"))
	var v = await chiedi(presidente, {"tipo": "cugino", "t": "Tuo cugino può prendere uno degli incarichi rimasti vacanti:", "opz": o})
	var u := str(v)
	if vacanti.has(u):
		cugino = u
		uffici[u] = presidente
		nota("Il cugino di %s prende l'incarico di %s." % [nome(presidente), Dati.NOMI_UFFICI[u]], "ufficio")
		cambiato.emit()

# ------------------------------------------------------------------ fase 7: banca
func operazioni_banca() -> void:
	var chi := []
	for g in ordine_da(maxi(presidente, 0)):
		if attivo(g) and G[g]["luogo"] == "banca":
			chi.append(g)
	if chi.is_empty():
		nota("Nessuno è andato in banca.")
		return
	annuncio.emit("Attività bancarie", "Chi è in banca deposita o preleva dal conto svizzero")
	for g in chi:
		var v = await chiedi(g, {"tipo": "banca", "t": "Sei in banca. Quanto depositi in Svizzera? (o quanto prelevi)", "soldi": G[g]["soldi"].duplicate(), "conto": G[g]["conto"].duplicate()})
		var r := {}
		if v is String and v.begins_with("{"):
			v = JSON.parse_string(v)
		if v is Dictionary:
			r = v
		var dep := []
		var dep_v = r.get("dep", "tutto")
		if str(dep_v) == "tutto":
			dep = G[g]["soldi"].duplicate()
		elif dep_v is Array:
			var tasca: Array = G[g]["soldi"].duplicate()
			for b in dep_v:
				if tasca.has(int(b)):
					tasca.erase(int(b))
					dep.append(int(b))
		for b in dep:
			G[g]["soldi"].erase(b)
			G[g]["conto"].append(b)
		if not dep.is_empty():
			soldi_mossi.emit(g, -2, dep)
		var prel := int(r.get("prel", 0))
		var preso := []
		if prel > 0 and dep.is_empty():
			preso = scegli_banconote(G[g]["conto"], prel)
			for b in preso:
				G[g]["conto"].erase(b)
				G[g]["soldi"].append(b)
			if not preso.is_empty():
				soldi_mossi.emit(-2, g, preso)
		if not dep.is_empty():
			nota("%s deposita %d banconote in Svizzera." % [nome(g), dep.size()], "banca")
		elif not preso.is_empty():
			nota("%s preleva dal conto svizzero." % nome(g), "banca")
		else:
			nota("%s esce dalla banca senza fare operazioni." % nome(g), "banca")
		cambiato.emit()
		await pausa(1.0)

# ================================================================== GOLPE
func forse_golpe() -> bool:
	polizia_in_parlamento_ok()
	var candidati := []
	for g in ordine_da(presidente + 1 if presidente >= 0 else 0):
		if not attivo(g) or g == presidente:
			continue
		var puo: bool = pretesto or G[g]["luogo"] == "qg"
		var carte_ := []
		for c in ["gol_festival", "gol_onu"]:
			if G[g]["mano"].has(c):
				carte_.append(c)
		if puo or not carte_.is_empty():
			candidati.append([g, puo, carte_])
	if candidati.is_empty():
		return false
	annuncio.emit("Fase 8: Colpo di Stato?", "Pretesto: " + ("SÌ" if pretesto else "no"))
	for x in candidati:
		var g: int = x[0]
		var o := []
		if x[1]:
			o.append(opzione("si", "Proclamo il Golpe!", {"img": "ruoli/primo_ribelle"}))
		for c in x[2]:
			o.append(opzione(c, "Golpe con «%s»" % Dati.CARTE[c]["n"], {"img": "carte/" + c}))
		o.append(opzione("no", "Resto fedele (per ora)"))
		var v = await chiedi(g, {"tipo": "golpe", "t": "Vuoi dare inizio a un Colpo di Stato?", "opz": o, "pretesto": pretesto})
		var s := str(v)
		if s == "si" or (s in x[2] and G[g]["mano"].has(s)):
			if s != "si":
				scarta(g, s)
				nota("%s gioca «%s»: è il momento perfetto per un Golpe!" % [nome(g), Dati.CARTE[s]["n"]], "carta")
			await golpe(g)
			return true
	nota("Nessuno osa un Colpo di Stato in questo round.")
	return false

func polizia_in_parlamento_ok() -> void:
	pass

func prepara_unita() -> void:
	unita = []
	var id := 0
	for i in 6:
		for b in [["brigata1", "CA1"], ["brigata2", "CA2"], ["brigata3", "CA3"]]:
			unita.append({"id": id, "t": b[0], "a": b[1], "p": -1, "m": false})
			id += 1
	for d in ["D1", "D2", "D3", "D4"]:
		unita.append({"id": id, "t": "polizia", "a": "PAR" if polizia_in_parlamento else d, "p": -1, "m": false})
		id += 1
	for i in 4:
		unita.append({"id": id, "t": "guardia", "a": "PAL", "p": -1, "m": false})
		id += 1
	unita.append({"id": id, "t": "paracadutisti", "a": "", "p": -1, "m": false})
	id += 1
	unita.append({"id": id, "t": "marines", "a": "", "p": -1, "m": false})
	paracadutati = false
	sbarcati = false
	attacchi_aerei = 3

func _nuovo_id() -> int:
	var m := 0
	for u in unita:
		m = maxi(m, u["id"] + 1)
	return m

## chi comanda un'unità adesso (-1 = nessuno: unità ferma, ignorata)
func capo(u: Dictionary) -> int:
	var g := -1
	if int(u["p"]) >= 0:
		g = int(u["p"])
	else:
		var uf: String = Dati.PEDINE[u["t"]].get("u", "")
		g = presidente if uf == "presidente" else int(uffici.get(uf, -1))
	if g < 0 or not attivo(g):
		return -1
	return g

func unita_in(a: String) -> Array:
	return unita.filter(func(u): return u["a"] == a)

func giocatori_in(a: String) -> Array:
	var r := []
	for u in unita_in(a):
		var c := capo(u)
		if c >= 0 and not r.has(c):
			r.append(c)
	return r

func forza_dadi(lista: Array, area: String) -> int:
	var armate := 0
	var mezze := 0
	for u in lista:
		var f: float = Dati.PEDINE[u["t"]]["f"]
		if f == 0.5 and armati:
			f = 1.0
		if u["t"] == "guardia":
			armate += 2 if area == "PAL" else 1
		elif f >= 1.0:
			armate += 1
		else:
			mezze += 1
	return armate + mezze / 2

func bloccata(u: Dictionary) -> bool:
	return bloccate.has(u["t"])

func diventa_ribelle(g: int, perche: String) -> void:
	if g == presidente or g < 0 or G[g]["ribelle"]:
		return
	G[g]["ribelle"] = true
	nota("%s si dichiara RIBELLE (%s)." % [nome(g), perche], "golpe")
	parla.emit(g, ["¡Viva la Revolución!", "Il popolo è con me!", "Basta con questo tiranno!"][rng.randi_range(0, 2)])
	offesa(presidente, g, 3.0)
	cambiato.emit()

func golpe(g: int) -> void:
	leader = g
	parti = {}
	prepara_unita()
	storia.append({"e": "inizio", "r": round_n, "leader": g, "unita": unita.duplicate(true)})
	fase_golpe = 0
	cambiato.emit()
	nota("%s PROCLAMA IL COLPO DI STATO! Riceve la carta Leader dei Ribelli." % nome(g), "golpe")
	annuncio.emit("¡GOLPE!", nome(g) + " guida la rivolta")
	parla.emit(g, "Compagni! Il momento è arrivato!")
	diventa_ribelle(g, "Leader dei Ribelli")
	await pausa(1.0)
	# fase di ribellione: muovono solo i ribelli (chi muove o spara diventa ribelle)
	await fase_movimento(true, ordine_da(g))
	await combattimento(true)
	for f in range(1, 7):
		fase_golpe = f
		for u in unita:
			u["m"] = false
			u.erase("rit")
		cambiato.emit()
		annuncio.emit("Golpe: fase %d di 6" % f, "Movimento e combattimento")
		await rientri_golpe()
		var primo_ := dopo(g, f)
		await fase_movimento(false, ordine_da(primo_))
		await combattimento(false)
	fase_golpe = 7
	cambiato.emit()
	# scelta della fazione
	annuncio.emit("Scelta della fazione", "Presidente o Ribelli? Si decide ora")
	await pausa(1.0)
	for h in ordine_da(g):
		if not attivo(h):
			continue
		if h == presidente:
			parti[h] = "p"
			dichiarazione.emit(h, "p")
			await pausa(1.2)
			continue
		var v = await chiedi(h, {"tipo": "fazione", "t": "Il Golpe è finito. Da che parte stai?", "opz": [opzione("r", "Con i Ribelli", {"img": "ruoli/primo_ribelle"}), opzione("p", "Con il Presidente", {"img": "ruoli/presidente"})], "centri": controllo_centri_previsto()})
		parti[h] = "r" if str(v) == "r" else "p"
		nota("%s si schiera %s." % [nome(h), "con i Ribelli" if parti[h] == "r" else "con il Presidente"], "golpe")
		dichiarazione.emit(h, parti[h])
		cambiato.emit()
		await pausa(1.4)
	# voto truccato
	for h in n():
		if attivo(h) and G[h]["mano"].has("inf_voto_truccato") and giocatori_in("PAR") == [h]:
			G[h]["mano"].erase("inf_voto_truccato")
			G[h]["infl"].append("inf_voto_truccato")
			nota("%s, unico in Parlamento, mette in gioco «Voto truccato»: 8 voti." % nome(h), "carta")

func controllo(a: String) -> String:
	var gs := giocatori_in(a)
	if gs.is_empty():
		return "p"
	for h in gs:
		if parti.get(h, "p") != "r":
			return "p"
	return "r"

func controllo_centri_previsto() -> Dictionary:
	var r := {}
	for a in Dati.CENTRI_POTERE:
		r[a] = giocatori_in(a)
	return r

# ------------------------------------------------------------------ movimento
func fase_movimento(ribellione: bool, ordine: Array) -> void:
	for g in ordine:
		if not attivo(g):
			continue
		if ribellione and g == presidente:
			continue
		await turno_golpe(g, ribellione)

func azioni_golpe(g: int, ribellione: bool, mosso: bool) -> Array:
	var o := []
	if not mosso:
		var aree := {}
		for u in unita:
			if u["a"] != "" and capo(u) == g and not u["m"] and not bloccata(u) and not u.get("fisso", false):
				aree[u["a"]] = true
		for a in aree:
			o.append(opzione("muovi:" + a, "Muovi da " + Dati.AREE[a]["n"]))
	if uffici.get("aviazione", -1) == g or (cugino == "aviazione" and g == presidente):
		if not paracadutati and attivo(g):
			o.append(opzione("para", "Lancia i Paracadutisti", {"img": "pedine/paracadutisti"}))
	if uffici.get("ammiraglio", -1) == g or (cugino == "ammiraglio" and g == presidente):
		if not sbarcati and attivo(g):
			o.append(opzione("marines", "Sbarca i Marines", {"img": "pedine/marines"}))
	if not ribellione:
		var mie_aree := {}
		for u in unita:
			if u["a"] != "" and capo(u) == g:
				mie_aree[u["a"]] = true
		for a in mie_aree:
			o.append(opzione("cedi:" + a, "Cedi le unità di " + Dati.AREE[a]["n"]))
		if g != presidente:
			o.append(opzione("esilio", "Fuggi in esilio in un'ambasciata", {"img": "luoghi/esilio"}))
	for c in G[g]["mano"]:
		var d: Dictionary = Dati.CARTE[c]
		if d["k"] == "gol" and not d.get("inizio", false) and requisiti_ok(g, c):
			o.append(opzione("carta:" + c, d["n"], {"img": "carte/" + c}))
		if d["k"] == "cor" and d.has("unita") and soldi(g) >= 1:
			var ce := false
			for u in unita:
				if d["unita"].has(u["t"]) and u["a"] != "" and capo(u) != g:
					ce = true
			if ce:
				o.append(opzione("carta:" + c, d["n"], {"img": "carte/" + c}))
	return o

func turno_golpe(g: int, ribellione: bool) -> void:
	var mosso := false
	var giro := 0
	while giro < 10:
		giro += 1
		var o := azioni_golpe(g, ribellione, mosso)
		if o.is_empty():
			return
		o.append(opzione("fine", "Fine del turno" if not ribellione or G[g]["ribelle"] else "Resto fedele al Presidente"))
		var v = await chiedi(g, {"tipo": "golpe_azione", "t": ("Fase di ribellione: chi agisce diventa ribelle." if ribellione else "Golpe, fase %d: il tuo movimento." % fase_golpe), "opz": o})
		var s := str(v)
		if s == "fine" or not _in_opz(o, s):
			return
		if ribellione:
			diventa_ribelle(g, "agisce nella fase di ribellione")
		if s.begins_with("muovi:"):
			var ok := await muovi(g, s.substr(6))
			if ok:
				mosso = true
		elif s == "para":
			var ov := []
			for a in Dati.AREE:
				ov.append(opzione(a, Dati.AREE[a]["n"]))
			var a := str(await chiedi(g, {"tipo": "area", "t": "Dove lanci i Paracadutisti?", "opz": ov, "mappa": true}))
			if Dati.AREE.has(a):
				for u in unita:
					if u["t"] == "paracadutisti":
						u["a"] = a
						u["m"] = true
						mossa.emit([u["id"]], "paracadutisti", a)
				paracadutati = true
				nota("%s lancia i Paracadutisti su %s." % [nome(g), Dati.AREE[a]["n"]], "golpe")
				storia.append({"e": "mossa", "f": fase_golpe, "id": [_id_tipo("paracadutisti")], "da": "", "a": a})
		elif s == "marines":
			var ov := []
			for a in Dati.SBARCO_MARINES:
				ov.append(opzione(a, Dati.AREE[a]["n"]))
			var a := str(await chiedi(g, {"tipo": "area", "t": "Dove sbarcano i Marines?", "opz": ov, "mappa": true}))
			if Dati.SBARCO_MARINES.has(a):
				for u in unita:
					if u["t"] == "marines":
						u["a"] = a
						u["m"] = true
						mossa.emit([u["id"]], "marines", a)
				sbarcati = true
				nota("%s fa sbarcare i Marines a %s." % [nome(g), Dati.AREE[a]["n"]], "golpe")
				storia.append({"e": "mossa", "f": fase_golpe, "id": [_id_tipo("marines")], "da": "", "a": a})
		elif s.begins_with("carta:"):
			await carta_golpe(g, s.substr(6), ribellione)
		elif s.begins_with("cedi:"):
			await cedi_unita(g, s.substr(5))
		elif s == "esilio":
			var a := await scegli_area(g, "In quale ambasciata ti rifugi?", Dati.aree_tipo("ambasciata"))
			G[g]["esilio"] = a
			G[g]["luogo"] = "esilio"
			nota("%s abbandona le sue truppe e fugge nella %s!" % [nome(g), Dati.AREE[a]["n"]], "esilio")
			annuncio.emit("Fuga in esilio!", "%s si rifugia nella %s: le sue unità restano senza comandante" % [nome(g), Dati.AREE[a]["n"]])
			cambiato.emit()
			return
		cambiato.emit()
		await pausa(0.3)

## cede tutte le sue unità di un'area a un altro giocatore (non conta come movimento)
func cedi_unita(g: int, a: String) -> void:
	var mie := unita.filter(func(u): return u["a"] == a and capo(u) == g)
	if mie.is_empty():
		return
	var o := []
	for h in n():
		if h != g and attivo(h):
			o.append(opzione(h, nome(h), {"fam": G[h]["fam"]}))
	o.append(opzione(-1, "Annulla"))
	var v = await chiedi(g, {"tipo": "cedi", "t": "A chi cedi le %d unità di %s?" % [mie.size(), Dati.AREE[a]["n"]], "opz": o})
	var h := int(v) if str(v).is_valid_int() else -1
	if h < 0 or h >= n() or h == g or not attivo(h):
		return
	for u in mie:
		u["p"] = h
	nota("%s cede %d unità di %s a %s." % [nome(g), mie.size(), Dati.AREE[a]["n"], nome(h)], "golpe")
	parla.emit(g, "Sono tue. Usale bene.")
	storia.append({"e": "cedute", "f": fase_golpe, "a": a, "p": h})
	cambiato.emit()

## chi è in esilio può rientrare durante il Golpe con un salvacondotto: il Ministro non può farlo eliminare
func rientri_golpe() -> void:
	for g in n():
		if G[g]["esilio"] == "" or not G[g]["vivo"]:
			continue
		var v = await chiedi(g, {"tipo": "rientro_golpe", "t": "C'è un Golpe! Rientri dall'esilio con un salvacondotto? (nessuno può ucciderti al rientro)",
			"opz": [opzione("si", "Rientro e combatto"), opzione("no", "Resto al sicuro")]})
		if str(v) == "si":
			G[g]["esilio"] = ""
			G[g]["luogo"] = "qg"
			nota("%s rientra dall'esilio con un salvacondotto e riprende il comando delle sue unità." % nome(g), "esilio")
			annuncio.emit("Salvacondotto!", nome(g) + " rientra nel pieno del Golpe")
			cambiato.emit()

func _id_tipo(t: String) -> int:
	for u in unita:
		if u["t"] == t:
			return u["id"]
	return -1

func muovi(g: int, da: String) -> bool:
	var mie := unita.filter(func(u): return u["a"] == da and capo(u) == g and not u["m"] and not bloccata(u) and not u.get("fisso", false))
	if mie.is_empty():
		return false
	var dest := Dati.adiacenti(da).duplicate()
	var solo_elicottero: bool = mie.size() == 1 and mie[0]["t"] == "elicottero"
	if solo_elicottero:
		for a in Dati.adiacenti(da):
			for b in Dati.adiacenti(a):
				if b != da and not dest.has(b):
					dest.append(b)
	var ov := []
	for a in dest:
		ov.append(opzione(a, Dati.AREE[a]["n"]))
	var conta := {}
	for u in mie:
		conta[u["t"]] = conta.get(u["t"], 0) + 1
	var v = await chiedi(g, {"tipo": "dest", "t": "Dove vanno le unità da %s?" % Dati.AREE[da]["n"], "opz": ov, "da": da, "unita": conta, "mappa": true})
	var a := ""
	var quante := {}
	if v is String and v.begins_with("{"):
		v = JSON.parse_string(v)
	if v is Dictionary:
		a = str(v.get("a", ""))
		var q = v.get("n", {})
		if q is Dictionary:
			quante = q
	else:
		a = str(v)
	if not dest.has(a):
		return false
	var spostate := []
	var usate := {}
	for u in mie:
		var lim: int = int(quante.get(u["t"], conta[u["t"]]))
		if usate.get(u["t"], 0) >= lim:
			continue
		usate[u["t"]] = usate.get(u["t"], 0) + 1
		u["a"] = a
		u["m"] = true
		spostate.append(u["id"])
	if spostate.is_empty():
		return false
	nota("%s muove %d unità da %s a %s." % [nome(g), spostate.size(), Dati.AREE[da]["n"], Dati.AREE[a]["n"]], "mossa")
	mossa.emit(spostate, da, a)
	storia.append({"e": "mossa", "f": fase_golpe, "id": spostate, "da": da, "a": a})
	cambiato.emit()
	return true

func carta_golpe(g: int, c: String, ribellione: bool) -> void:
	var d: Dictionary = Dati.CARTE[c]
	if d["k"] == "cor":
		await corruzione(g, c)
		return
	var nuove := []   # [tipo, quante, area]
	match c:
		"gol_milizia":
			var a := await scegli_area(g, "Dove arriva la Milizia Cristiana?", Dati.aree_tipo("classe"))
			nuove.append(["milizia", 2, a])
		"gol_dimostranti":
			var k := await scegli_influenza(g, {"inf_conservatori": 5, "inf_radicali": 4, "inf_chiesa": 3})
			var a := await scegli_area(g, "In quale ambasciata manifestano i Dimostranti?", Dati.aree_tipo("ambasciata"))
			nuove.append(["dimostranti", k, a])
		"gol_portuali":
			var k := await scegli_influenza(g, {"inf_sindacato": 5, "inf_socialisti": 4, "inf_radicali": 3})
			nuove.append(["scioperanti", k, "CAN"])
		"gol_generale":
			nuove.append(["scioperanti", 4, "CAN"])
			var a := await scegli_area(g, "In quale baraccopoli scoppia la rivolta?", Dati.aree_tipo("baraccopoli"))
			nuove.append(["rivoltosi", 4, a])
			nuove.append(["studenti", 3, "CIT"])
		"gol_elicottero":
			var a := await scegli_area(g, "In quale caserma si alza l'Elicottero?", Dati.aree_tipo("caserma"))
			nuove.append(["elicottero", 1, a])
		"gol_lega":
			var a := await scegli_area(g, "In quale sobborgo si arma la Lega di Difesa?", Dati.aree_tipo("sobborgo"))
			nuove.append(["lega", 2, a])
		"gol_banca":
			nuove.append(["guardie_banca", 2, "BAN"])
		"gol_baraccopoli":
			var k := await scegli_influenza(g, {"inf_studenti": 5, "inf_contadini": 4, "inf_socialisti": 4, "inf_radicali": 3})
			var a := await scegli_area(g, "In quale baraccopoli scoppia la rivolta?", Dati.aree_tipo("baraccopoli"))
			nuove.append(["rivoltosi", k, a])
		"gol_studenti":
			var k := await scegli_influenza(g, {"inf_studenti": 4, "inf_radicali": 3, "inf_professori": 3})
			nuove.append(["studenti", k, "CIT"])
	scarta(g, c)
	var id := _nuovo_id()
	var aree_nuove := []
	for x in nuove:
		for i in int(x[1]):
			unita.append({"id": id, "t": x[0], "a": x[2], "p": g, "m": false, "fisso": x[0] == "guardie_banca"})
			id += 1
		if x[0] in ["rivoltosi", "studenti", "scioperanti", "dimostranti"] and not aree_nuove.has(x[2]):
			aree_nuove.append(x[2])
		nota("%s gioca «%s»: %d %s a %s." % [nome(g), d["n"], int(x[1]), Dati.PEDINE[x[0]]["n"], Dati.AREE[x[2]]["n"]], "golpe")
		storia.append({"e": "nuove", "f": fase_golpe, "t": x[0], "q": int(x[1]), "a": x[2], "p": g})
	annuncio.emit(d["n"], nome(g) + " porta la gente in piazza")
	cambiato.emit()
	# reazione della Polizia (solo nella fase di ribellione)
	if ribellione and not aree_nuove.is_empty():
		var m: int = uffici.get("ministro", -1)
		if attivo(m):
			for a in aree_nuove:
				var pol := unita.filter(func(u): return u["t"] == "polizia" and u["a"] != a and capo(u) == m)
				if pol.is_empty():
					break
				var ov := []
				for k in range(pol.size() + 1):
					ov.append(opzione(k, "%d" % k))
				var v = await chiedi(m, {"tipo": "polizia", "t": "Reazione della Polizia: quante unità mandi a %s?" % Dati.AREE[a]["n"], "opz": ov})
				var k := clampi(int(v) if str(v).is_valid_int() else 0, 0, pol.size())
				var ids := []
				for i in k:
					ids.append(pol[i]["id"])
					mossa.emit([pol[i]["id"]], pol[i]["a"], a)
					pol[i]["a"] = a
				if k > 0:
					nota("La Polizia di %s accorre a %s (%d unità)." % [nome(m), Dati.AREE[a]["n"], k], "golpe")
					storia.append({"e": "mossa", "f": fase_golpe, "id": ids, "da": "", "a": a})
			cambiato.emit()

func scegli_area(g: int, testo: String, aree: Array) -> String:
	var o := []
	for a in aree:
		o.append(opzione(a, Dati.AREE[a]["n"]))
	var v = await chiedi(g, {"tipo": "area", "t": testo, "opz": o, "mappa": true})
	return str(v) if aree.has(str(v)) else aree[0]

func scegli_influenza(g: int, tab: Dictionary) -> int:
	var o := []
	for c in tab:
		if ha_infl(g, c):
			o.append(opzione(c, "%s: %d unità" % [Dati.CARTE[c]["n"], tab[c]], {"img": "carte/" + c}))
	if o.is_empty():
		return tab.values().min()
	if o.size() == 1:
		return tab[o[0]["v"]]
	var v = await chiedi(g, {"tipo": "influenza", "t": "Quale influenza usi?", "opz": o})
	return tab.get(str(v), tab[o[0]["v"]])

func corruzione(g: int, c: String) -> void:
	var tipi: Array = Dati.CARTE[c]["unita"]
	var aree := []
	for u in unita:
		if tipi.has(u["t"]) and u["a"] != "" and capo(u) != g and not aree.has(u["a"]):
			aree.append(u["a"])
	if aree.is_empty():
		return
	scarta(g, c)
	var a := await scegli_area(g, "In quale area provi a corrompere le unità?", aree)
	var bersagli := unita.filter(func(u): return u["a"] == a and tipi.has(u["t"]) and capo(u) != g)
	var ov := []
	for k in range(1, mini(bersagli.size(), soldi(g)) + 1):
		ov.append(opzione(k, "%d unità (%d milioni)" % [k, k]))
	if ov.is_empty():
		return
	var v = await chiedi(g, {"tipo": "quante", "t": "Quante unità provi a corrompere? (1 milione ciascuna, riesce con 3-6)", "opz": ov})
	var k := clampi(int(v) if str(v).is_valid_int() else 1, 1, bersagli.size())
	var prese := 0
	for i in k:
		if not paga(g, 1):
			break
		if lancia(g, "Corruzione") >= 3:
			bersagli[i]["p"] = g
			prese += 1
	nota("%s corrompe %d unità su %d a %s." % [nome(g), prese, k, Dati.AREE[a]["n"]], "golpe")
	storia.append({"e": "corrotte", "f": fase_golpe, "a": a, "q": prese, "p": g})
	cambiato.emit()

# ------------------------------------------------------------------ combattimento
func combattimento(ribellione: bool) -> void:
	# bombardamenti: Cannoniera (ogni fase) e Attacchi aerei (tre in tutto)
	for g in ordine_da(presidente if presidente >= 0 else 0):
		if not attivo(g):
			continue
		if ribellione and not G[g]["ribelle"] and g != leader:
			# chi bombarda nella fase di ribellione diventa ribelle: lo chiediamo lo stesso
			pass
		if ribellione and g == presidente:
			continue
		var armi := []
		if uffici.get("ammiraglio", -1) == g:
			armi.append(["cannoniera", 3])
		if uffici.get("aviazione", -1) == g and attacchi_aerei > 0:
			armi.append(["aereo", 6])
		for arma in armi:
			var ov := []
			for a in Dati.AREE:
				if Dati.AREE[a]["t"] == "ambasciata":
					continue
				for h in giocatori_in(a):
					if h != g:
						ov.append(opzione("%s|%d" % [a, h], "%s: unità di %s" % [Dati.AREE[a]["n"], nome(h)], {"area": a}))
			if ov.is_empty():
				continue
			ov.append(opzione("", "Non sparare"))
			var v = await chiedi(g, {"tipo": "bombarda", "t": ("Bombardi con la Cannoniera (3 dadi)?" if arma[0] == "cannoniera" else "Ordini un Attacco aereo (6 dadi, ne restano %d)?" % attacchi_aerei), "opz": ov, "mappa": true})
			var s := str(v)
			if s == "" or not _in_opz(ov, s):
				continue
			var a := s.split("|")[0]
			var h := int(s.split("|")[1])
			if arma[0] == "aereo":
				attacchi_aerei -= 1
			if ribellione or a == "PAL":
				diventa_ribelle(g, "bombarda" + (" il Palazzo" if a == "PAL" else ""))
			var valori := []
			var colpi := 0
			for i in int(arma[1]):
				var d := rng.randi_range(1, 6)
				valori.append(d)
				if d == 6:
					colpi += 1
			dadi.emit(valori, g, "Cannoniera" if arma[0] == "cannoniera" else "Attacco aereo")
			nota("%s: %s su %s contro %s - %d colpi." % [nome(g), "la Cannoniera spara" if arma[0] == "cannoniera" else "attacco aereo", Dati.AREE[a]["n"], nome(h), colpi], "fuoco")
			storia.append({"e": "bombarda", "f": fase_golpe, "a": a, "arma": arma[0]})
			bombarda.emit(a, arma[0])
			await pausa(4.4 if arma[0] == "aereo" else 2.6)
			await perdite(h, a, colpi)
			cambiato.emit()
	# battaglie area per area
	var aree := []
	for a in Dati.AREE:
		if Dati.AREE[a]["t"] == "ambasciata":
			continue
		if giocatori_in(a).size() >= 2:
			aree.append(a)
	for a in aree:
		await battaglia(a, ribellione)

signal bombarda(area: String, arma: String)

func battaglia(a: String, ribellione: bool) -> void:
	var gs := giocatori_in(a)
	if gs.size() < 2:
		return
	# chi spara a chi (una scelta vale per le tre ondate)
	var bersagli := {}
	for h in ordine_da(leader if leader >= 0 else 0):
		if not gs.has(h):
			continue
		if ribellione and not G[h]["ribelle"]:
			continue
		var mie := unita_in(a).filter(func(u): return capo(u) == h and not bloccata(u))
		if forza_dadi(mie, a) <= 0:
			continue
		var ov := []
		for k in gs:
			if k != h:
				ov.append(opzione(k, "Spara a %s" % nome(k), {"fam": G[k]["fam"]}))
		ov.append(opzione(-1, "Non sparare"))
		var v = await chiedi(h, {"tipo": "spara", "t": "%s: su chi spari? (tre ondate di fuoco)" % Dati.AREE[a]["n"], "opz": ov, "area": a, "mappa": true})
		var k := int(v) if str(v).is_valid_int() else -1
		if gs.has(k) and k != h:
			bersagli[h] = k
	if bersagli.is_empty():
		return
	# chi è attaccato può rispondere (tranne i fedeli nella fase di ribellione)
	for h in gs:
		if bersagli.has(h):
			continue
		if ribellione and not G[h]["ribelle"]:
			continue
		var attaccanti := []
		for k in bersagli:
			if bersagli[k] == h:
				attaccanti.append(k)
		if attaccanti.is_empty():
			continue
		var ov := []
		for k in attaccanti:
			ov.append(opzione(k, "Rispondi al fuoco di %s" % nome(k), {"fam": G[k]["fam"]}))
		ov.append(opzione(-1, "Non rispondere"))
		var v = await chiedi(h, {"tipo": "spara", "t": "%s: ti stanno sparando addosso!" % Dati.AREE[a]["n"], "opz": ov, "area": a, "mappa": true})
		var k := int(v) if str(v).is_valid_int() else -1
		if attaccanti.has(k):
			bersagli[h] = k
	for h in bersagli:
		var k: int = bersagli[h]
		if unita_in(a).any(func(u): return u["t"] == "guardia" and capo(u) == k):
			diventa_ribelle(h, "spara sulla Guardia Presidenziale")
	nota("Battaglia a %s!" % Dati.AREE[a]["n"], "fuoco")
	battaglia_inizio.emit(a)
	storia.append({"e": "battaglia", "f": fase_golpe, "a": a})
	var perse := {}
	for h in gs:
		perse[h] = 0
	for onda in 3:
		var colpi := {}
		for h in bersagli:
			var k: int = bersagli[h]
			var mie := unita_in(a).filter(func(u): return capo(u) == h and not bloccata(u))
			var nd := forza_dadi(mie, a)
			if nd <= 0 or unita_in(a).filter(func(u): return capo(u) == k).is_empty():
				continue
			var valori := []
			var c := 0
			for i in nd:
				var d := rng.randi_range(1, 6)
				valori.append(d)
				if d == 6:
					c += 1
			dadi.emit(valori, h, "Ondata %d" % (onda + 1))
			colpi[k] = colpi.get(k, 0) + c
		await pausa(2.2)
		for k in colpi:
			if colpi[k] > 0:
				var p := await perdite(k, a, colpi[k])
				perse[k] = perse.get(k, 0) + p
		cambiato.emit()
	# ritirate: chi ha perso di più si ritira
	var gs2 := giocatori_in(a)
	if gs2.size() < 2:
		return
	var minimo := 999
	for h in gs2:
		minimo = mini(minimo, perse.get(h, 0))
	for h in gs2:
		if perse.get(h, 0) > minimo:
			await ritirata(h, a)
	cambiato.emit()

signal battaglia_inizio(area: String)

func perdite(h: int, a: String, colpi: int) -> int:
	var mie := unita_in(a).filter(func(u): return capo(u) == h)
	if mie.is_empty() or colpi <= 0:
		return 0
	# il proprietario sceglie: prima le unità disarmate, poi le altre
	mie.sort_custom(func(x, y): return Dati.PEDINE[x["t"]]["f"] < Dati.PEDINE[y["t"]]["f"])
	var tolte := []
	for i in mini(colpi, mie.size()):
		tolte.append(mie[i]["id"])
		unita.erase(mie[i])
	nota("%s perde %d unità a %s." % [nome(h), tolte.size(), Dati.AREE[a]["n"]], "fuoco")
	colpo.emit(a, tolte)
	storia.append({"e": "perdite", "f": fase_golpe, "a": a, "id": tolte})
	return tolte.size()

func ritirata(h: int, a: String) -> void:
	var mie := unita_in(a).filter(func(u): return capo(u) == h)
	if mie.is_empty():
		return
	var libere := []
	var occupate := []
	for b in Dati.adiacenti(a):
		var altri := giocatori_in(b).filter(func(k): return k != h)
		if altri.is_empty():
			libere.append(b)
		else:
			occupate.append(b)
	var dest := ""
	var tentativi := 0
	while dest == "" and tentativi < 4:
		tentativi += 1
		var o := []
		for b in libere:
			o.append(opzione(b, Dati.AREE[b]["n"]))
		for b in occupate:
			o.append(opzione(b, Dati.AREE[b]["n"] + " (serve il permesso)", {"area": b}))
		if o.is_empty():
			break
		var v = await chiedi(h, {"tipo": "area", "t": "Devi ritirarti da %s: dove vai?" % Dati.AREE[a]["n"], "opz": o, "mappa": true})
		var b := str(v) if _in_opz(o, str(v)) else str(o[0]["v"])
		if libere.has(b):
			dest = b
			break
		# chi occupa quell'area deve dare il permesso
		var ok := true
		for k in giocatori_in(b):
			if k == h:
				continue
			var r = await chiedi(k, {"tipo": "permesso", "t": "%s vuole ritirarsi a %s, dove ci sono le tue unità. Lo accogli?" % [nome(h), Dati.AREE[b]["n"]],
				"opz": [opzione("si", "Sì, entri pure"), opzione("no", "No, arrangiati")], "chi": h})
			if str(r) != "si":
				ok = false
				nota("%s nega a %s la ritirata a %s." % [nome(k), nome(h), Dati.AREE[b]["n"]], "mossa")
				break
		occupate.erase(b)
		if ok:
			dest = b
	if dest == "":
		for u in mie:
			unita.erase(u)
		nota("%s non ha dove ritirarsi da %s: le sue unità sono eliminate." % [nome(h), Dati.AREE[a]["n"]], "fuoco")
		colpo.emit(a, mie.map(func(u): return u["id"]))
		return
	var ids := []
	for u in mie:
		u["a"] = dest
		ids.append(u["id"])
	nota("%s si ritira da %s a %s." % [nome(h), Dati.AREE[a]["n"], Dati.AREE[dest]["n"]], "mossa")
	mossa.emit(ids, a, dest)
	storia.append({"e": "mossa", "f": fase_golpe, "id": ids, "da": a, "a": dest})

# ------------------------------------------------------------------ fase 9
func conseguenze_golpe() -> void:
	var r := 0
	var centri := []
	for a in Dati.CENTRI_POTERE:
		var c := controllo(a)
		if c == "r":
			r += 1
		centri.append("%s: %s" % [Dati.AREE[a]["n"], "Ribelli" if c == "r" else "Presidente"])
	nota("Centri di potere - " + "; ".join(centri), "golpe")
	fase_golpe = -1
	var vecchio := presidente
	if r >= 3:
		nota("I RIBELLI VINCONO IL GOLPE (%d centri di potere su 5)!" % r, "golpe")
		annuncio.emit("I Ribelli trionfano!", "%d centri di potere su 5" % r)
		storia.append({"e": "esito", "r": true})
		var junta := []
		for g in n():
			if parti.get(g, "") == "r" and attivo(g):
				junta.append(g)
		if junta.is_empty():
			junta = [leader] if attivo(leader) else []
		if junta.is_empty():
			return
		presidente = -1
		await elezione("junta", leader if attivo(leader) else junta[0])
		var p := presidente
		if attivo(p):
			await plotone(p, -1)
		if vecchio >= 0 and vecchio != presidente:
			offesa(vecchio, presidente, 4.0)
	else:
		nota("IL GOLPE FALLISCE: il Presidente resta al suo posto (%d centri su 5 ai ribelli)." % r, "golpe")
		annuncio.emit("Il Golpe è fallito!", "%s resta al potere" % nome(presidente))
		storia.append({"e": "esito", "r": false})
		if attivo(presidente):
			await plotone(presidente, 1)
	unita = []
	leader = -1
	polizia_in_parlamento = false
	parti = {}
	cambiato.emit()

func plotone(p: int, solo_ribelli: int) -> void:
	var o := []
	for g in n():
		if g == p or not attivo(g):
			continue
		if solo_ribelli == 1 and not G[g]["ribelle"] and parti.get(g, "") != "r":
			continue
		o.append(opzione(g, nome(g), {"fam": G[g]["fam"]}))
	if o.is_empty():
		return
	o.append(opzione(-1, "Grazia per tutti"))
	var v = await chiedi(p, {"tipo": "plotone", "t": "Chi mandi davanti al Plotone di Esecuzione? (ti dà i soldi che ha in tasca)", "opz": o})
	var g := int(v) if str(v).is_valid_int() else -1
	if g >= 0 and _in_opz(o, str(g)):
		nota("%s viene fucilato dal Plotone di Esecuzione per ordine di %s!" % [nome(g), nome(p)], "morte")
		annuncio.emit("Plotone di Esecuzione!", "%s viene fucilato" % nome(g))
		parla.emit(p, "Mirate... Fuoco!")
		storia.append({"e": "plotone", "g": g})
		fucilazione.emit(p, g)
		await pausa(5.6)
		await uccidi(g, p)

# ================================================================== fiducia (per l'IA, ma la tiene il motore)
func offesa(vittima: int, colpevole: int, quanto: float) -> void:
	if vittima < 0 or colpevole < 0 or vittima == colpevole:
		return
	G[vittima]["fiducia"][colpevole] = G[vittima]["fiducia"].get(colpevole, 0.0) - quanto

func ricevuto(g: int, da: int, quanto: int) -> void:
	if g == da:
		return
	G[g]["fiducia"][da] = G[g]["fiducia"].get(da, 0.0) + quanto * 0.4

func voto_dato(g: int, o: String, tipo: String) -> void:
	if tipo == "bilancio" and presidente >= 0 and g != presidente:
		if o == "si":
			G[presidente]["fiducia"][g] = G[presidente]["fiducia"].get(g, 0.0) + 1.0
		else:
			G[presidente]["fiducia"][g] = G[presidente]["fiducia"].get(g, 0.0) - 1.5
	elif tipo == "elezione" and o.is_valid_int():
		var h := int(o)
		if h != g and h >= 0 and h < n():
			G[h]["fiducia"][g] = G[h]["fiducia"].get(g, 0.0) + 1.0

## regalo di soldi fra giocatori (consentito in ogni momento, tranne a chi è bersaglio)
func regala(da: int, a: int, quanto: int) -> bool:
	if da == a or not attivo(da) or a < 0 or a >= n():
		return false
	if not paga(da, quanto, a):
		return false
	ricevuto(a, da, quanto)
	nota("%s regala %d milioni a %s." % [nome(da), quanto, nome(a)], "soldi")
	parla.emit(da, "Un piccolo pensiero, tra amici...")
	cambiato.emit()
	return true

# ================================================================== stato per la TV e i telefoni
func pubblico() -> Dictionary:
	var gg := []
	for g in n():
		var x: Dictionary = G[g]
		gg.append({"n": x["nome"], "f": x["fam"], "tipo": x["tipo"], "mano": x["mano"].size(), "infl": x["infl"], "sb": x["soldi"].size(),
			"cb": x["conto"].size(), "vt": voti_totali(g), "v": x["vivo"], "e": x["esilio"], "r": x["ribelle"], "u": uffici_di(g),
			"l": x["luogo"] if (fase == 6 and rivelati) or (fase >= 7 and fase <= 9) else ""})
	return {"r": round_n, "fase": fase, "fg": fase_golpe, "pres": presidente, "cug": cugino, "pret": pretesto, "banca": banca,
		"sq": squadra_banca, "mazzo": mazzo.size(), "aiuti": aiuti.size(), "g": gg, "leader": leader, "parti": parti,
		"bil": ultimo_budget, "aerei": attacchi_aerei, "para": paracadutati, "sbarc": sbarcati, "un": _unita_pubbliche()}

func _unita_pubbliche() -> Array:
	var r := []
	for u in unita:
		r.append({"id": u["id"], "t": u["t"], "a": u["a"], "c": capo(u)})
	return r

var rivelati := false

func segreto(g: int) -> Dictionary:
	if g < 0 or g >= n():
		return {}
	var x: Dictionary = G[g]
	return {"mano": x["mano"], "soldi": x["soldi"], "conto": x["conto"], "luogo": x["luogo"]}

# ------------------------------------------------------------------ partita online: la foto del tavolo per chi gioca da casa
const _NON_IN_FOTO := ["rng", "frena", "finti", "lento", "aperte", "risposte", "_n", "_id_partita"]

## tutto lo stato del tavolo, senza i segreti dei giocatori (mano, soldi, conto, luogo nascosto, mazzi):
## ogni ospite ci rimette sopra i propri segreti, che gli arrivano a parte
func foto() -> Dictionary:
	var d := {}
	for p in get_property_list():
		if not (p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var k: String = p["name"]
		if k in _NON_IN_FOTO or (k == "storia" and not fine):
			continue   # la storia dei golpe (pesante) serve solo per il replay finale
		var v = get(k)
		if v is Object or v is Callable or v is Signal:
			continue
		d[k] = v.duplicate(true) if (v is Array or v is Dictionary) else v
	var luoghi_visti := (fase == 6 and rivelati) or (fase >= 7 and fase <= 9)
	for x in d["G"]:
		var m := []
		m.resize(x["mano"].size())
		m.fill("")
		x["mano"] = m
		for kk in ["soldi", "conto"]:
			var a := []
			a.resize(x[kk].size())
			a.fill(0)
			x[kk] = a
		if not luoghi_visti:
			x["luogo"] = ""
		x["fiducia"] = {}
	for kk in ["mazzo", "aiuti", "scarti"]:
		var a := []
		a.resize(d[kk].size())
		a.fill("" if kk != "aiuti" else 0)
		d[kk] = a
	return d

## l'ospite rimette il tavolo come lo vede chi ospita (più i propri segreti)
func applica_foto(d: Dictionary, io_g := -1, seg := {}) -> void:
	for k in d:
		if k in _NON_IN_FOTO:
			continue
		set(k, d[k])
	if io_g >= 0 and io_g < G.size() and not seg.is_empty():
		for kk in ["mano", "soldi", "conto", "luogo"]:
			if seg.has(kk):
				G[io_g][kk] = seg[kk]

# ------------------------------------------------------------------ salvataggio (a inizio round)
func salva() -> Dictionary:
	return {"v": 1, "G": G.duplicate(true), "pres": presidente, "uffici": uffici.duplicate(), "mazzo": mazzo.duplicate(), "scarti": scarti.duplicate(),
		"aiuti": aiuti.duplicate(), "usati": aiuti_usati, "round": round_n, "sicura": banca_sicura_fino, "opz": opz, "storia": storia.duplicate(true)}

func ripristina(d: Dictionary) -> void:
	_id_partita += 1
	G = d["G"]
	for x in G:
		var f := {}
		for k in x["fiducia"]:
			f[int(k)] = float(x["fiducia"][k])
		x["fiducia"] = f
		for kk in ["soldi", "conto"]:
			var a := []
			for b in x[kk]:
				a.append(int(b))
			x[kk] = a
	presidente = int(d["pres"])
	uffici = {}
	for k in d["uffici"]:
		uffici[k] = int(d["uffici"][k])
	mazzo = d["mazzo"]
	scarti = d["scarti"]
	aiuti = []
	for b in d["aiuti"]:
		aiuti.append(int(b))
	aiuti_usati = int(d["usati"])
	round_n = int(d["round"])
	banca_sicura_fino = int(d.get("sicura", -1))
	opz = d.get("opz", {})
	storia = d.get("storia", [])
	fine = false
	unita = []
	fase_golpe = -1
	cambiato.emit()

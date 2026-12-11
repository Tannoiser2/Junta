class_name IA
extends Node
## I giocatori finti di Junta. Sono bastardi per costituzione: comprano i voti col minimo indispensabile,
## minacciano, sparano a chi ha soldi in tasca, cambiano bandiera all'ultimo momento del Golpe.
## Usano solo informazioni pubbliche (quante banconote ha in tasca un rivale, i bilanci, le influenze in gioco)
## più quello che sanno di sé. Strategie raccolte da recensioni e discussioni sul gioco (vedi REGOLE.md).

var m: Motore
var attesa := 0.6          # secondi prima di rispondere (in partita); 0 nelle simulazioni
var chi_gioca: Callable    # func(g) -> bool: true se il posto g lo gioca l'IA
var in_pausa: Callable = func(): return false   # il tutor sta spiegando: aspetta

func collega(motore: Motore) -> void:
	m = motore
	m.domanda.connect(_su_domanda)
	m.parla_bilancio.connect(_commenta_bilancio)

func _su_domanda(g: int, d: Dictionary) -> void:
	if not chi_gioca.call(g):
		return
	if attesa <= 0.0:
		m.rispondi(d["id"], decidi(g, d))
	else:
		_risposta_ritardata(g, d)

func _risposta_ritardata(g: int, d: Dictionary) -> void:
	var t := attesa * randf_range(0.6, 1.6)
	await get_tree().create_timer(t).timeout
	while in_pausa.call():
		await get_tree().create_timer(0.3).timeout
	if m.aperte.has(d["id"]):
		m.rispondi(d["id"], decidi(g, d))

func r() -> float:
	return m.rng.randf()

func bastardo(g: int) -> float:
	return float(m.G[g].get("bastardo", 0.6))

func fid(g: int, h: int) -> float:
	return float(m.G[g]["fiducia"].get(h, 0.0))

## stima dei soldi in tasca di un rivale (si vede solo quante banconote ha davanti)
func tasca(g: int, h: int) -> float:
	if g == h:
		return m.soldi(h)
	return m.G[h]["soldi"].size() * 1.75

func voti_stimati(h: int) -> float:
	var v := float(m.voti_uffici(h))
	for c in m.G[h]["infl"]:
		v += m.valore_infl(h, c)
	v += m.G[h]["mano"].size() * 1.3
	return v

func primo(o: Array):
	return o[0]["v"] if not o.is_empty() else ""

func cerca(o: Array, v) -> bool:
	for x in o:
		if str(x["v"]) == str(v):
			return true
	return false

# ================================================================== decisioni
func decidi(g: int, d: Dictionary) -> Variant:
	var o: Array = d.get("opz", [])
	match d["tipo"]:
		"scarta":
			return _scarta(g, o)
		"carta_libera":
			return _carta_libera(g, o)
		"giocatore":
			return _giocatore_ostile(g, o)
		"info":
			return "ok"
		"brigata":
			return _brigata_nemica(g)
		"voto", "bilancio_voto", "elezione", "bilancio", "sfiducia":
			if d.has("fonti"):
				return _vota(g, d)
			return _proponi_bilancio(g, d)
		"riconteggio":
			return _riconteggio(g, d)
		"candidato":
			return _candidato(g, d)
		"voto_junta", "candidato_finale":
			return _voto_junta(g, o)
		"competenza":
			return "si" if fid(g, m.presidente) < -3.0 and r() < bastardo(g) else "no"
		"ufficio":
			return _ufficio(g, d)
		"budget_alt":
			return "si"
		"forza_bilancio":
			return _forza(g, d)
		"luogo":
			return _luogo(g, d)
		"attentato":
			return _attentato(g, d)
		"vittima":
			return _vittima(g, d)
		"dove":
			return _dove(g, d)
		"difesa":
			return primo(o)
		"cugino":
			return primo(o)
		"banca":
			return _banca(g)
		"golpe":
			return _golpe(g, d)
		"golpe_azione":
			return _azione_golpe(g, d)
		"area":
			return _area(g, d)
		"dest":
			return _destinazione(g, d)
		"influenza":
			return primo(o)
		"quante":
			return o[o.size() - 1]["v"] if not o.is_empty() else 1
		"polizia":
			return _polizia(g, o)
		"bombarda":
			return _bombarda(g, o)
		"spara":
			return _spara(g, d)
		"fazione":
			return _fazione(g)
		"plotone":
			return _plotone(g, o)
		"rientro":
			return "si" if r() < 0.35 else "no"
		"rientro_golpe":
			return "si" if r() < 0.3 else "no"
		"permesso":
			return "no" if nemico(g, int(d.get("chi", -1))) else "si"
		"cedi":
			return -1
		"rientro_m":
			return "si" if fid(g, int(d.get("chi", -1))) < 1.0 or r() < bastardo(g) else "no"
	return primo(o)

# ------------------------------------------------------------------ carte
func _scarta(g: int, o: Array):
	# tengo influenze e assassini buoni; via eventi inutili e voti piccoli
	var peggiore = primo(o)
	var pv := 999.0
	for x in o:
		var c := str(x["v"])
		var k: String = Dati.CARTE[c]["k"]
		var val := 1.0
		match k:
			"inf":
				val = 4.0 + m.valore_infl(g, c) * 0.3
			"ass":
				val = 3.5
			"don":
				val = 5.0
			"voto":
				val = 1.5 + Dati.CARTE[c]["voti"] * 0.3
			"gol":
				val = 2.0 if m.requisiti_ok(g, c) else 0.8
			"cor":
				val = 2.2
			"ev":
				val = 1.0 if c in ["ev_volantinaggio"] else 1.8
		if val < pv:
			pv = val
			peggiore = c
	return peggiore

func _carta_libera(g: int, o: Array):
	for x in o:
		var c := str(x["v"])
		if c == "":
			continue
		var k: String = Dati.CARTE[c]["k"]
		if k == "don":
			return c
		if k == "inf":
			return c
		if c == "ev_coalizione" and r() < 0.6:
			return c
		if c == "ev_spia" and r() < 0.3:
			return c
		if c in ["ev_agricoltori", "ev_erede"] and m.presidente != g and fid(g, m.presidente) < 0 and r() < 0.4:
			return c
		if c == "ev_festa" and _io_ricco(g) == false and r() < 0.25:
			return c
		if c in ["ev_riforme", "ev_chiesa"] and m.fase == 1 and r() < 0.5:
			return c
	return ""

func _io_ricco(g: int) -> bool:
	return m.soldi(g) >= 5

func _giocatore_ostile(g: int, o: Array):
	var best = primo(o)
	var bv := 999.0
	for x in o:
		var h := int(x["v"])
		if h < 0:
			continue
		var v := fid(g, h) - voti_stimati(h) * 0.2
		if v < bv:
			bv = v
			best = h
	return best

func _brigata_nemica(g: int):
	# blocco la brigata del generale che mi è più ostile
	var best := "brigata1"
	var bv := 999.0
	for i in 3:
		var u := "generale%d" % (i + 1)
		var h: int = m.uffici.get(u, -1)
		var v := 0.0 if h < 0 else (100.0 if h == g else fid(g, h))
		if v < bv:
			bv = v
			best = "brigata%d" % (i + 1)
	return best

# ------------------------------------------------------------------ voti
func _vota(g: int, d: Dictionary) -> Dictionary:
	var fonti: Array = d["fonti"]
	var o: Array = d["opz"]
	var scelta := ""
	var tipo: String = d["tipo"]
	if tipo == "bilancio":
		scelta = "si" if _approvo_bilancio(g) else "no"
	elif tipo == "sfiducia":
		scelta = "contro" if (fid(g, m.presidente) < -1.0 or (r() < bastardo(g) * 0.5)) and g != m.presidente else "per"
	else:
		scelta = _miglior_candidato(g, o)
	if scelta == "" or not cerca(o, scelta):
		return {"o": "", "f": []}
	# quali fonti uso: uffici e influenze in gioco sempre (sono gratis); le carte voto solo per le elezioni
	var f := []
	var importante: bool = tipo == "elezione" or tipo == "sfiducia"
	var tot: Dictionary = d.get("tot", {})
	var margine := 0
	for k in tot:
		margine = maxi(margine, int(tot[k]))
	for x in fonti:
		var v := str(x["v"])
		if v.begins_with("u:") or v.begins_with("i:") or v.begins_with("x:"):
			f.append(v)
		elif v.begins_with("h:"):
			var c := v.substr(2)
			if Dati.CARTE[c]["k"] == "inf":
				f.append(v)
			elif importante or r() < 0.25:
				f.append(v)
	var ev := ""
	for x in d.get("eventi", []):
		# interruzione di corrente quando il mio candidato è avanti
		if tot.get(scelta, 0) > 0 and tot.get(scelta, 0) >= margine and r() < 0.6:
			ev = x["v"]
	return {"o": scelta, "f": f, "e": ev}

func _approvo_bilancio(g: int) -> bool:
	if g == m.presidente:
		return true
	var p: Dictionary = m.ultimo_budget.get("p", {})
	var mio := int(p.get(g, 0))
	var tot := 0
	for k in p:
		tot += int(p[k])
	var equa := 16.0 / maxf(1.0, float(m.n()))
	var vuole_golpe := _forza_militare(g) >= 6 and fid(g, m.presidente) < 0.0
	if mio >= equa * 0.8:
		return not (vuole_golpe and r() < bastardo(g) * 0.4)
	if mio > 0 and mio >= equa * 0.5 and fid(g, m.presidente) > 1.0:
		return true
	if mio == 0:
		m.offesa(g, m.presidente, 1.5)
	return r() < 0.15

func _riconteggio(g: int, d: Dictionary):
	var tot: Dictionary = d.get("tot", {})
	var vince := ""
	var mx := -1
	for k in tot:
		if int(tot[k]) > mx:
			mx = int(tot[k])
			vince = str(k)
	var voglio := ""
	if tot.has("si"):
		voglio = "si" if _approvo_bilancio(g) else "no"
	elif tot.has("contro"):
		voglio = "contro" if fid(g, m.presidente) < -1.0 else "per"
	else:
		voglio = str(g) if tot.has(str(g)) else ""
	return "si" if voglio != "" and voglio != vince and r() < 0.8 else "no"

func _candidato(g: int, d: Dictionary):
	var o: Array = d["opz"]
	var cand: Array = d.get("candidati", [])
	if not cand.has(g) and cerca(o, g):
		# mi candido quasi sempre: chi non si candida non governa
		if voti_stimati(g) >= 3.0 or r() < 0.7:
			return g
	return -1

func _miglior_candidato(g: int, o: Array) -> String:
	if cerca(o, str(g)):
		return str(g)
	var best := ""
	var bv := -999.0
	for x in o:
		var h := int(str(x["v"]))
		var v := fid(g, h) + r() * 0.5
		if v > bv:
			bv = v
			best = str(x["v"])
	return best

func _voto_junta(g: int, o: Array):
	if cerca(o, str(g)):
		return str(g)
	return _miglior_candidato(g, o)

# ------------------------------------------------------------------ da Presidente
func _ufficio(g: int, d: Dictionary):
	var o: Array = d["opz"]
	var u: String = d.get("uff", "")
	# Ministro, Aviazione e Ammiraglio agli amici; le brigate a chi sta in mezzo; ai nemici le briciole
	var best = primo(o)
	var bv := -999.0
	for x in o:
		var h := int(x["v"])
		var v := fid(g, h) + r() * 0.8
		if u == "ministro":
			v += fid(g, h) * 0.5
		if v > bv:
			bv = v
			best = h
	return best

func _proponi_bilancio(g: int, d: Dictionary) -> Dictionary:
	var altri: Array = d["altri"]
	var tasca_: Array = m.G[g]["soldi"].duplicate()
	var budget := Dati.somma(d.get("soldi", tasca_))
	# quota per gli altri: il bastardo si tiene di più, ma il bilancio deve passare
	var quota := budget * (0.62 - bastardo(g) * 0.25)
	var pesi := {}
	var tot_p := 0.0
	for h in altri:
		if not m.attivo(h):
			continue
		var w := 0.6 + voti_stimati(h) * 0.25 + fid(g, h) * 0.12
		if h == m.uffici.get("ministro", -1):
			w += 1.2   # il Ministro può imporre il bilancio: va tenuto buono
		if m.uffici_di(h).size() >= 2:
			w += 0.4
		# il nemico giurato a volte resta a secco
		if fid(g, h) < -4.0 and r() < bastardo(g):
			w = 0.0
		w = maxf(0.0, w)
		pesi[h] = w
		tot_p += w
	var prop := {}
	if tot_p > 0:
		for h in pesi:
			var q := int(round(quota * pesi[h] / tot_p))
			if q > 0:
				prop[h] = q
	# deve essere pagabile senza resto
	var tentativi := 0
	while tentativi < 40:
		tentativi += 1
		var importi := []
		for h in prop:
			importi.append(prop[h])
		if Motore.pagabile(tasca_, importi):
			break
		var hmax = -1
		for h in prop:
			if hmax == -1 or prop[h] > prop[hmax]:
				hmax = h
		if hmax == -1:
			break
		prop[hmax] -= 1
		if prop[hmax] <= 0:
			prop.erase(hmax)
	var out := {}
	for h in prop:
		out[str(h)] = prop[h]
	return out

func _commenta_bilancio(p: int, proposta: Dictionary) -> void:
	var detti := 0
	for g in m.n():
		if g == p or not chi_gioca.call(g) or not m.attivo(g) or detti >= 2:
			continue
		var q := int(proposta.get(g, 0))
		var equa := 16.0 / maxf(1.0, float(m.n()))
		var t := ""
		if q == 0 and r() < 0.8:
			t = ["Niente? Il popolo ricorderà, Presidente.", "Bel bilancio. Peccato che i miei soldati abbiano fame.",
				"Zero pesos? La Brigata potrebbe annoiarsi...", "Interessante. Molto interessante.",
				"Spero che il Palazzo abbia muri spessi."][m.rng.randi_range(0, 4)]
		elif q >= equa * 1.2 and r() < 0.5:
			t = ["Generoso come sempre, Presidente!", "Il mio voto è suo, eccellenza.", "Viva el Presidente! (per ora)"][m.rng.randi_range(0, 2)]
		elif q > 0 and r() < 0.35:
			t = ["Solo %d? Ne riparleremo." % q, "Le briciole, come sempre.", "Accetto... con riserva."][m.rng.randi_range(0, 2)]
		if t != "":
			m.parla.emit(g, t)
			detti += 1

func _forza(g: int, d: Dictionary):
	# il Ministro impone il bilancio se ci guadagna o se è amico del presidente
	var p: Dictionary = d.get("proposta", {})
	var mio := int(p.get(g, 0))
	if mio > 0 or fid(g, m.presidente) > 1.0:
		return "p"
	return "no"

# ------------------------------------------------------------------ locazione e attentati
func probabilita_luoghi(chi_guarda: int, h: int) -> Dictionary:
	var p := {"banca": 1.0, "qg": 1.0, "casa": 1.0, "amante": 1.0, "nightclub": 1.0}
	var sb: int = m.G[h]["soldi"].size()
	if m.banca in ["aperta", "pranzo"]:
		p["banca"] = 1.0 + sb * 0.8
	else:
		p["banca"] = 0.3
	if m.pretesto or _forza_militare(h) >= 6:
		p["qg"] = 1.6
	var tot := 0.0
	for k in p:
		tot += p[k]
	for k in p:
		p[k] /= tot
	return p

func _luogo(g: int, d: Dictionary):
	var o: Array = d["opz"]
	var pesi := {"banca": 1.0, "qg": 1.0, "casa": 1.0, "amante": 0.9, "nightclub": 1.0}
	var s := m.soldi(g)
	var aperta: bool = m.banca in ["aperta", "pranzo"]
	if aperta and s >= 3:
		pesi["banca"] = 2.5 + s * 0.35
		var mi: int = m.uffici.get("ministro", -1)
		if mi >= 0 and mi != g and fid(g, mi) < 0 and m.squadra_banca:
			pesi["banca"] *= 0.55
	elif not aperta:
		pesi["banca"] = 0.15
	if _vuole_golpe(g):
		pesi["qg"] = 3.0
	# quando ho tanti soldi in tasca e tanti nemici l'esilio è un'opzione
	var nemici := 0
	for h in m.n():
		if h != g and fid(g, h) < -2.0:
			nemici += 1
	if g != m.presidente and s >= 8 and nemici >= 2 and not aperta and r() < 0.25 and cerca(o, "esilio:USA"):
		var amb: Array = Dati.aree_tipo("ambasciata")
		return "esilio:" + amb[m.rng.randi_range(0, amb.size() - 1)]
	return _estrai(pesi)

func _estrai(pesi: Dictionary) -> String:
	var tot := 0.0
	for k in pesi:
		tot += pesi[k]
	var x := r() * tot
	for k in pesi:
		x -= pesi[k]
		if x <= 0:
			return k
	return pesi.keys()[0]

var _piano := {}   # g -> {vittima, luogo} per la carta scelta

func _attentato(g: int, d: Dictionary):
	var o: Array = d["opz"]
	var gia: Array = d.get("dich", [])
	var giafatti := 0
	for x in gia:
		if int(x["g"]) == g:
			giafatti += 1
	if giafatti >= 2:
		return ""
	var migliore = ""
	var mv := 0.4
	for x in o:
		var c := str(x["v"])
		if c == "":
			continue
		for h in m.n():
			if h == g or not m.attivo(h):
				continue
			var p := probabilita_luoghi(g, h)
			var val := tasca(g, h)
			var odio := maxf(0.0, -fid(g, h)) * 0.6
			if h == m.presidente and m.presidente != g:
				val += 2.0 + bastardo(g) * 3.0
			var costo: int = 0 if c == "squadra" else m.costo_assassino(g, c)
			var luogo := "banca"
			var pmax := 0.0
			for l in p:
				if c == "squadra" and l == "banca" and not m.squadra_banca:
					continue
				if p[l] > pmax:
					pmax = p[l]
					luogo = l
			var ev := 0.0
			match c:
				"ass_paparazzo":
					ev = p["amante"] * val
					luogo = "amante"
				"ass_scassinatore":
					ev = (1.0 - p["casa"]) * minf(2.0, val)
					luogo = "casa"
				"ass_dilettante":
					ev = pmax * 0.5 * (val + odio)
				"ass_psicotico":
					ev = pmax * 0.5 * (val + odio) - 0.3
				_:
					ev = pmax * (val + odio)
			ev -= costo
			# non ammazzo gli amici fidati (a meno di essere molto bastardo)
			if fid(g, h) > 3.0 and r() > bastardo(g) * 0.5:
				ev *= 0.2
			if ev > mv:
				mv = ev
				migliore = c
				_piano[g] = {"v": h, "l": luogo}
	return migliore

func _vittima(g: int, d: Dictionary):
	var o: Array = d["opz"]
	if _piano.has(g) and cerca(o, _piano[g]["v"]):
		return _piano[g]["v"]
	return _giocatore_ostile(g, o)

func _dove(g: int, d: Dictionary):
	var o: Array = d["opz"]
	if _piano.has(g):
		var l: String = _piano[g]["l"]
		_piano.erase(g)
		if cerca(o, l):
			return l
	var h := int(d.get("vittima", 0))
	var p := probabilita_luoghi(g, h)
	var best = primo(o)
	var bv := -1.0
	for x in o:
		var v: float = p.get(str(x["v"]), 0.0) + r() * 0.05
		if v > bv:
			bv = v
			best = x["v"]
	return best

func _banca(g: int) -> Dictionary:
	# tengo in tasca solo quello che serve per pagare gli assassini
	var serve := 0
	for c in m.G[g]["mano"]:
		if Dati.CARTE[c]["k"] in ["ass", "cor"]:
			serve = maxi(serve, int(Dati.CARTE[c].get("costo", 1)))
	var tasca_: Array = m.G[g]["soldi"].duplicate()
	tasca_.sort()
	var tieni := Motore.scegli_banconote(tasca_, serve) if serve > 0 else []
	var dep := []
	for b in tasca_:
		if tieni.has(b):
			tieni.erase(b)
		else:
			dep.append(b)
	return {"dep": dep, "prel": 0}

# ------------------------------------------------------------------ golpe
func _forza_militare(g: int) -> int:
	var f := 0
	for u in m.uffici_di(g):
		match u:
			"generale1", "generale2", "generale3":
				f += 6
			"ministro":
				f += 4
			"aviazione":
				f += 4
			"ammiraglio":
				f += 3
	for c in m.G[g]["mano"]:
		if Dati.CARTE[c]["k"] == "gol" and m.requisiti_ok(g, c):
			f += 2
	return f

func _vuole_golpe(g: int) -> bool:
	if g == m.presidente:
		return false
	var scontento: bool = fid(g, m.presidente) < -1.0 or int(m.ultimo_budget.get("p", {}).get(g, 0)) <= 1
	return scontento and _forza_militare(g) >= 6 and r() < 0.35 + bastardo(g) * 0.5

func _golpe(g: int, d: Dictionary):
	var o: Array = d["opz"]
	var mia := _forza_militare(g)
	# stima di chi sarebbe con me: chi odia il presidente
	var alleati := 0
	for h in m.n():
		if h != g and h != m.presidente and m.attivo(h) and fid(h, m.presidente) < -1.0:
			alleati += _forza_militare(h) / 2
	var difesa := 8 + _forza_militare(m.presidente)
	var p: Dictionary = m.ultimo_budget.get("p", {})
	var mio := int(p.get(g, p.get(str(g), 0)))
	var scontento: bool = fid(g, m.presidente) < -2.0 or mio * m.n() < 7
	if not scontento and m.G[g]["luogo"] != "qg":
		return "no"
	var voglia: float = (mia + alleati) / float(difesa) + (0.25 if m.G[g]["luogo"] == "qg" else 0.0) - fid(g, m.presidente) * 0.05
	if voglia > 1.35 - bastardo(g) * 0.3 and r() < 0.55 + bastardo(g) * 0.3:
		for x in o:
			if str(x["v"]) != "no":
				return x["v"]
	return "no"

## da che parte sto in questo momento (per muovere e sparare)
func schieramento(g: int) -> String:
	if g == m.presidente:
		return "p"
	if m.G[g]["ribelle"]:
		return "r"
	# chi non si è ribellato sceglie alla fine: chi è contento difende il presidente, gli altri stanno con chi vince
	if fid(g, m.presidente) >= -1.0:
		return "p"
	return "r" if _previsione_ribelli() >= 3 else "p"

func _previsione_ribelli() -> int:
	var k := 0
	for a in Dati.CENTRI_POTERE:
		var gs := m.giocatori_in(a)
		if gs.is_empty():
			continue
		var tutti := true
		for h in gs:
			if not m.G[h]["ribelle"]:
				tutti = false
		if tutti:
			k += 1
	return k

func nemico(g: int, h: int) -> bool:
	if g == h:
		return false
	return schieramento(g) != schieramento(h) or fid(g, h) < -4.0

func distanza(da: String, a: String) -> int:
	if da == a:
		return 0
	var visti := {da: 0}
	var coda := [da]
	while not coda.is_empty():
		var x: String = coda.pop_front()
		for y in Dati.adiacenti(x):
			if not visti.has(y):
				visti[y] = visti[x] + 1
				if y == a:
					return visti[y]
				coda.append(y)
	return 99

func _obiettivi(g: int) -> Array:
	# centri di potere da prendere (ribelli) o da tenere (fedeli)
	return Dati.CENTRI_POTERE

func _azione_golpe(g: int, d: Dictionary):
	var o: Array = d["opz"]
	var ribellione: bool = m.fase_golpe == 0
	if ribellione and not m.G[g]["ribelle"]:
		# entro nella rivolta se sono scontento e i ribelli sembrano forti
		# chi è scontento del Presidente (o semplicemente bastardo) si unisce: un Golpe con un solo ribelle è già perso
		var scontento: bool = fid(g, m.presidente) < -0.5 or r() < bastardo(g) * 0.4
		var vuole: bool = scontento and r() < 0.25 + bastardo(g) * 0.4 and _forza_militare(g) >= 2
		if not vuole:
			return "fine"
	var lato := schieramento(g)
	# 1) carte che portano gente in piazza (solo se sono ribelle o fedele che deve difendere)
	for x in o:
		var v := str(x["v"])
		if v.begins_with("carta:gol_") and (lato == "r" or not ribellione) and r() < 0.8:
			return v
		if v.begins_with("carta:cor_") and r() < 0.5:
			return v
	# 2) paracadutisti e marines
	for x in o:
		var v := str(x["v"])
		if v in ["para", "marines"] and (lato == "r" or m.fase_golpe >= 1):
			return v
	# 3) movimento verso i centri di potere
	var best := ""
	var bv := -99.0
	for x in o:
		var v := str(x["v"])
		if not v.begins_with("muovi:"):
			continue
		var da := v.substr(6)
		var val := _valore_mossa(g, da, lato)
		if val > bv:
			bv = val
			best = v
	if best != "" and bv > 0.2:
		return best
	return "fine"

func _valore_mossa(g: int, da: String, lato: String) -> float:
	# conviene spostare questa pila? se è già su un centro che tengo, meglio restare
	if Dati.CENTRI_POTERE.has(da):
		var nem := m.giocatori_in(da).filter(func(h): return nemico(g, h))
		if nem.is_empty():
			return -1.0
	var dmin := 99
	for a in _obiettivi(g):
		dmin = mini(dmin, distanza(da, a))
	return 3.0 - dmin * 0.5 + r() * 0.3

func _destinazione(g: int, d: Dictionary):
	var o: Array = d["opz"]
	var da: String = d.get("da", "")
	var lato := schieramento(g)
	var best = primo(o)
	var bv := -999.0
	for x in o:
		var a := str(x["v"])
		var v := 0.0
		if Dati.CENTRI_POTERE.has(a):
			v += 5.0
			var nem := m.giocatori_in(a).filter(func(h): return nemico(g, h))
			var amici := m.giocatori_in(a).filter(func(h): return not nemico(g, h) and h != g)
			if nem.is_empty() and amici.is_empty():
				v += 3.0
			elif not amici.is_empty():
				v -= 2.0   # meglio allargarsi a un altro centro
			v -= nem.size() * 1.2
			# il Palazzo con la Guardia è un osso duro: i ribelli prima prendono gli altri centri
			if a == "PAL" and lato == "r" and m.unita_in("PAL").any(func(u): return u["t"] == "guardia"):
				v -= 4.0
		else:
			var dmin := 99
			for c in Dati.CENTRI_POTERE:
				dmin = mini(dmin, distanza(a, c))
			v += 3.0 - dmin
		if Dati.AREE[a]["t"] == "ambasciata":
			v -= 4.0
		v += r() * 0.5
		if v > bv:
			bv = v
			best = a
	return {"a": best}

func _area(g: int, d: Dictionary):
	var o: Array = d["opz"]
	var t: String = d.get("t", "")
	if t.begins_with("Dove lanci") or t.begins_with("Dove sbarcano"):
		# sul centro di potere meno difeso (se sono ribelle) o su quello minacciato (se fedele)
		var best = primo(o)
		var bv := -999.0
		for x in o:
			var a := str(x["v"])
			var v := 0.0
			if Dati.CENTRI_POTERE.has(a):
				v += 4.0
			v -= m.unita_in(a).size() * 0.5
			for h in m.giocatori_in(a):
				if nemico(g, h):
					v -= 1.0
			for c in Dati.CENTRI_POTERE:
				if distanza(a, c) == 1:
					v += 0.3
			v += r() * 0.4
			if v > bv:
				bv = v
				best = a
		return best
	if t.begins_with("Devi ritirarti"):
		var best = primo(o)
		var bv := 99
		for x in o:
			if str(x["t"]).contains("permesso"):
				continue
			var dmin := 99
			for c in Dati.CENTRI_POTERE:
				dmin = mini(dmin, distanza(str(x["v"]), c))
			if dmin < bv:
				bv = dmin
				best = x["v"]
		return best
	return o[m.rng.randi_range(0, o.size() - 1)]["v"] if not o.is_empty() else ""

func _polizia(g: int, o: Array):
	if schieramento(g) == "p" and r() < 0.75:
		return o[mini(o.size() - 1, 2)]["v"]
	return 0

func _bombarda(g: int, o: Array):
	if m.fase_golpe == 0 and not m.G[g]["ribelle"]:
		return ""
	var best := ""
	var bv := 0.5
	for x in o:
		var v := str(x["v"])
		if v == "":
			continue
		var p := v.split("|")
		var a := p[0]
		var h := int(p[1])
		if not nemico(g, h):
			continue
		var val := m.unita_in(a).filter(func(u): return m.capo(u) == h).size() * 0.5
		if Dati.CENTRI_POTERE.has(a):
			val += 1.5
		if a == "PAL" and schieramento(g) != "r":
			continue
		if val > bv:
			bv = val
			best = v
	return best

func _spara(g: int, d: Dictionary):
	var o: Array = d["opz"]
	var best = -1
	var bv := 0.0
	var a: String = d.get("area", "")
	for x in o:
		var h := int(x["v"])
		if h < 0:
			continue
		var risponde := str(x["t"]).begins_with("Rispondi")
		if not nemico(g, h) and not risponde:
			continue
		var v := 0.0
		if nemico(g, h):
			v += 2.0
		v -= fid(g, h) * 0.2
		if risponde:
			v += 1.5
		v += m.unita_in(a).filter(func(u): return m.capo(u) == h).size() * 0.1
		if v > bv:
			bv = v
			best = h
	return best

func _fazione(g: int):
	# il bastardo sta con chi vince. Per gli altri: chi si è già dichiarato conta per quello che ha detto,
	# chi deve ancora parlare lo stimo (ribelle se si è già sporcato le mani o se odia il Presidente)
	var stima := {}
	for h in m.n():
		if not m.attivo(h):
			continue
		if m.parti.has(h):
			stima[h] = m.parti[h]
		elif h == m.presidente:
			stima[h] = "p"
		elif m.G[h]["ribelle"] or fid(h, m.presidente) < -1.5:
			stima[h] = "r"
		else:
			stima[h] = "p"
	stima[g] = "r"
	var con_me := _centri_ribelli(stima)
	stima[g] = "p"
	var senza_me := _centri_ribelli(stima)
	var rib: bool = m.G[g]["ribelle"]
	if g == m.leader:
		# il Leader non tradisce la sua rivolta (quasi mai)
		return "r" if con_me >= 2 or r() < 0.85 else "p"
	if con_me >= 3:
		# i ribelli vincono se sto con loro: chi è contento del Presidente esita, gli altri saltano sul carro
		if rib or fid(g, m.presidente) < 1.0 or r() < bastardo(g):
			return "r"
		return "p"
	if senza_me >= 3:
		return "r" if r() < 0.7 else "p"
	# la rivolta è persa: chi ha sparato è comunque compromesso e spesso resta fedele alla causa
	if rib:
		return "r" if r() < 0.6 else "p"
	return "p"

func _centri_ribelli(stima: Dictionary) -> int:
	var k := 0
	for a in Dati.CENTRI_POTERE:
		var gs := m.giocatori_in(a)
		if gs.is_empty():
			continue
		var tutti := true
		for h in gs:
			if stima.get(h, "p") != "r":
				tutti = false
		if tutti:
			k += 1
	return k

func _plotone(g: int, o: Array):
	var best = -1
	var bv := 0.5
	for x in o:
		var h := int(x["v"])
		if h < 0:
			continue
		var v := tasca(g, h) * 0.5 - fid(g, h)
		if v > bv:
			bv = v
			best = h
	return best

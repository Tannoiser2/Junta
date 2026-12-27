extends Control
## Il tavolo di Junta (TV o monitor): menu, sala d'attesa con QR code, partita.
## Qui girano le regole (Motore) e i giocatori finti (IA); i telefoni ricevono lo stato via Firebase (Rete).
## Un giocatore può anche giocare direttamente da questo schermo.

const MAX := 7
const CREMA := Color(0.96, 0.92, 0.82)
const CARTA := Color(0.93, 0.88, 0.76)
const INCH := Color(0.16, 0.12, 0.09)
const LEGNO := Color(0.23, 0.15, 0.1)
const LEGNO2 := Color(0.33, 0.21, 0.13)
const ROSSO := Color(0.66, 0.14, 0.1)
const BANANA := Color(0.98, 0.83, 0.2)
const VERDE := Color(0.16, 0.42, 0.2)

var rete: Rete
var motore: Motore = null
var ia: IA = null
var schermo := "menu"     # menu, sala, tavolo, regole, fine
var posti := {}           # slot telefono -> {uid, nome}
var totale := 5           # giocatori al tavolo (4-7)
var io_schermo := true    # un giocatore gioca da questo schermo
var nome_schermo := "El Jefe"
var tutorial := false
var tre_d := false
var par := {}
var salvato := {}
var versione := 0
var sporco := true
var t_pub := 0.0
var t_disegno := 0.0
var diario: Array = []
var ultimi_dadi := []
var dadi_chi := -1
var dadi_cosa := ""
var annunci: Array = []
var fumetti := {}         # g -> [testo, tempo]
var domande_schermo: Array = []
var scelte_voto := {}
var bilancio_prop := {}
var banca_sel := []
var dest_n := {}
var pagina := 0
var torna_a := "menu"
var tutor_testo := ""
var tutor_visti := {}
var classifica: Array = []
var replay := {}
var gioc_posti: Array = []   # g -> {tipo: ia|schermo|tel, slot, uid}
var cronaca: Array = []      # quello che succede, un riquadro alla volta in alto: {tit, txt, tipo, t, dur}
var in_volo := {}            # "g:ufficio" -> secondi: la carta sta ancora volando, nel pannello non c'è ancora
var rett_uff := {}           # ufficio -> riquadro della carta nella fila in basso (fase 2)
var mano_su := -1            # carta della mano sollevata dal mouse
var diario_aperto := false
var ultimo_ritratto := {}     # g -> ultimo incarico (per il ritratto di chi resta senza)
var ultima_area := ""         # dove si combatte (lì rotolano i dadi in 3D)
var t_bilancio := -10.0       # per far partire le banconote del Bilancio una dopo l'altra
var conta_bilancio := 0

var radice: Control
var effetti: Effetti
var rett_g := {}            # g -> riquadro del pannello (per far volare carte e soldi)
var rett_mappa := Rect2()
var rett_scena := Rect2()      # dove stanno le scene (la parte destra senza il pannello delle scelte)
var sopra: Control              # scelte, pulsanti e carte: sopra le scene
var aperti := {}                # g -> true: box srotolati durante il Golpe
var vedi_mappa := false
var scena_era := false
var fg_prima := -1
var m2d: Mappa2D
var m3d: Mappa3D
var font_t: Font
var font_b: Font
var font_m: Font
var font_h: Font
var tex := {}

# ---- partita online da casa
var ospite := false          # questo schermo gioca nella stanza di un altro (da casa)
var ospite_codice := ""
var ospite_slot := -1
var ospite_nome := ""
var ospite_stato := ""
var ospite_sala: Array = []
var ospite_g := -1
var visto_ev := -1
var eventi_host: Array = []  # chi ospita: gli ultimi eventi del tavolo, rigiocati da chi è a casa
var seq_ev := 0
const SEGNALI_EV := ["registro", "annuncio", "parla", "dadi", "colpo", "incarico", "soldi_mossi", "dichiarazione", "attentato",
	"fine_attentati", "scena_bilancio", "fucilazione", "bombarda", "battaglia_inizio", "rivela_luoghi", "finita"]

func _ready() -> void:
	font_t = load("res://assets/font/AlfaSlabOne-Regular.ttf")
	font_b = load("res://assets/font/SpecialElite-Regular.ttf")
	font_m = load("res://assets/font/Oswald.ttf")
	font_h = load("res://assets/font/PatrickHand-Regular.ttf")
	var th := Theme.new()
	th.default_font = font_b
	th.default_font_size = 22
	theme = th
	rete = Rete.new()
	add_child(rete)
	rete.evento.connect(_evento)
	m2d = Mappa2D.new()
	m2d.area_cliccata.connect(_area_cliccata)
	m3d = Mappa3D.new()
	m3d.area_cliccata.connect(_area_cliccata)
	radice = Control.new()
	add_child(radice)
	radice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effetti = Effetti.new()
	add_child(effetti)
	effetti.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sopra = Control.new()
	add_child(sopra)
	sopra.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sopra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	par = rete.parametri()
	_carica_chiave()
	if not rete.web:
		for a in OS.get_cmdline_user_args():
			var kv := a.split("=")
			par[kv[0]] = kv[1] if kv.size() > 1 else ""
	if par.has("cam"):
		# per le prove: cam=distanza,inclinazione,x,z
		var c := str(par["cam"]).split(",")
		m3d.set_meta("cam", c)
	if par.has("tre_d"):
		tre_d = true
	rete.inizia()
	_carica_locale()
	if rete.carica("junta_citta") == "0":
		m3d.mostra_citta = false
	resized.connect(func(): sporco = true)
	if par.has("s") and not par.has("sala"):
		# link «da casa»: si entra nella stanza di chi ospita
		ospite_codice = str(par["s"]).to_upper()
		ospite_nome = str(par.get("nome", rete.carica("junta_nome")))
		schermo = "entra"
		ridisegna()
		if par.has("entra_subito") and ospite_nome != "":
			ospite = true
			ospite_stato = "entro"
			rete.entra(ospite_codice, ospite_nome)
	elif par.has("sala"):
		totale = int(par.get("giocatori", 5))
		io_schermo = not par.has("solo_ia")
		apri_sala.call_deferred()
	elif par.has("tutorial"):
		tutorial = true
		totale = 5
		io_schermo = true
		inizia_partita()
	elif par.has("regole"):
		pagina = int(par["regole"])
		schermo = "regole"
		ridisegna()
	elif par.has("auto"):
		totale = int(par.get("giocatori", 5))
		io_schermo = not par.has("solo_ia")
		inizia_partita()
	else:
		ridisegna()

func img(n: String) -> Texture2D:
	if not tex.has(n):
		var p := "res://assets/img/%s.webp" % n
		tex[n] = load(p) if ResourceLoader.exists(p) else null
	return tex[n]

var t_foto := 0.0
var foto_fatte := 0

func _process(d: float) -> void:
	t_disegno += d
	# per le prove: foto dello schermo dopo qualche secondo (foto=percorso dopo=secondi)
	if par.has("foto"):
		t_foto += d
		var dopo := float(par.get("dopo", 3))
		if t_foto >= dopo:
			t_foto = 0.0
			var im := get_viewport().get_texture().get_image()
			var p := str(par["foto"]).replace(".png", "_%d.png" % foto_fatte)
			im.save_png(p)
			foto_fatte += 1
			if foto_fatte >= int(par.get("foto_n", 1)):
				get_tree().quit()
	for g in fumetti.keys():
		fumetti[g][1] -= d
		if fumetti[g][1] <= 0:
			fumetti.erase(g)
			sporco = true
	if effetti != null and effetti.scena_attiva() != scena_era:
		scena_era = effetti.scena_attiva()
		sporco = true
	if not cronaca.is_empty():
		var c: Dictionary = cronaca[0]
		if c["t"] == 0.0:
			sporco = true
		c["t"] += d
		# se si accumulano troppe cose, il racconto accelera
		var dur: float = c["dur"] * (0.55 if cronaca.size() > 5 else 1.0)
		if c["t"] >= dur:
			cronaca.pop_front()
			sporco = true
	for k in in_volo.keys():
		in_volo[k] -= d
		if in_volo[k] <= 0:
			in_volo.erase(k)
			sporco = true
	if not replay.is_empty():
		_passo_replay(d)
	if sporco and t_disegno > 0.08:
		t_disegno = 0.0
		sporco = false
		ridisegna()
	t_pub += d
	if motore != null and t_pub > 0.3 and versione_pubblicata != versione:
		t_pub = 0.0
		_pubblica()

# ================================================================== disegno
func pulisci() -> void:
	for c in sopra.get_children():
		c.queue_free()
	for c in radice.get_children():
		if c == m2d or c == m3d:
			radice.remove_child(c)
		else:
			c.queue_free()

func ridisegna() -> void:
	pulisci()
	var W := size.x
	var H := size.y
	var sf := ColorRect.new()
	sf.color = LEGNO
	radice.add_child(sf)
	sf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	match schermo:
		"menu":
			_menu(W, H)
		"sala":
			_sala(W, H)
		"entra":
			_entra(W, H)
		"tavolo":
			_tavolo(W, H)
		"regole":
			_regole(W, H)
		"fine":
			_fine(W, H)

# ------------------------------------------------------------------ mattoncini
func _et(dove: Control, testo: String, px: int, colore: Color, x: float, y: float, w: float, f: Font = null, centro := false, a_capo := false, h := 0.0) -> Label:
	var l := Label.new()
	l.text = testo
	l.add_theme_font_override("font", f if f else font_b)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", colore)
	if centro:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if a_capo:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.clip_text = true
	else:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
	l.position = Vector2(x, y)
	l.custom_minimum_size = Vector2(w, 0)
	l.size = Vector2(w, h if h > 0 else px * 1.4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dove.add_child(l)
	return l

func _stile(colore: Color, bordo: Color, sp := 2, raggio := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = colore
	s.border_color = bordo
	s.set_border_width_all(sp)
	s.set_corner_radius_all(raggio)
	s.content_margin_left = 8
	s.content_margin_right = 8
	return s

func _riq(dove: Control, x: float, y: float, w: float, h: float, colore: Color, bordo: Color, sp := 2, raggio := 8) -> Panel:
	var p := Panel.new()
	p.position = Vector2(x, y)
	p.size = Vector2(w, h)
	p.add_theme_stylebox_override("panel", _stile(colore, bordo, sp, raggio))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dove.add_child(p)
	return p

func _btn(dove: Control, testo: String, px: int, x: float, y: float, w: float, h: float, azione: Callable, attivo := true, colore := LEGNO2, f: Font = null) -> Button:
	var b := Button.new()
	b.text = testo
	b.position = Vector2(x, y)
	b.size = Vector2(w, h)
	b.custom_minimum_size = Vector2(w, h)
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_override("font", f if f else font_b)
	b.add_theme_font_size_override("font_size", px)
	b.add_theme_color_override("font_color", CREMA)
	b.add_theme_color_override("font_hover_color", BANANA)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.55, 0.5))
	b.add_theme_stylebox_override("normal", _stile(colore, BANANA.darkened(0.35), 2))
	b.add_theme_stylebox_override("hover", _stile(colore.lightened(0.12), BANANA, 3))
	b.add_theme_stylebox_override("pressed", _stile(colore.darkened(0.15), BANANA, 3))
	b.add_theme_stylebox_override("disabled", _stile(colore.darkened(0.35), Color(0.4, 0.35, 0.3), 2))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.disabled = not attivo
	b.pressed.connect(azione)
	dove.add_child(b)
	return b

func _fig(dove: Control, nome: String, x: float, y: float, w: float, h: float, mod := Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = img(nome)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = Vector2(x, y)
	t.size = Vector2(w, h)
	t.modulate = mod
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dove.add_child(t)
	return t

func _carta(dove: Control, nome: String, x: float, y: float, w: float, h: float, azione: Callable, scelta := false) -> TextureButton:
	if scelta:
		_riq(dove, x - 5, y - 5, w + 10, h + 10, BANANA, BANANA, 0, 14)
	var b := TextureButton.new()
	b.texture_normal = img(nome)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	b.position = Vector2(x, y)
	b.size = Vector2(w, h)
	b.pressed.connect(azione)
	b.mouse_entered.connect(func(): b.modulate = Color(1.12, 1.08, 0.95))
	b.mouse_exited.connect(func(): b.modulate = Color.WHITE)
	dove.add_child(b)
	return b

func _titolo(dove: Control, testo: String, px: int, x: float, y: float, w: float) -> Label:
	var l := _et(dove, testo, px, BANANA, x, y, w, font_t, true)
	l.add_theme_color_override("font_outline_color", INCH)
	l.add_theme_constant_override("outline_size", maxi(4, px / 7))
	return l

# ================================================================== MENU
func _menu(W: float, H: float) -> void:
	var m := img("mappa_piccola")
	var sf := TextureRect.new()
	sf.texture = m
	sf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sf.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	sf.modulate = Color(0.45, 0.4, 0.36)
	radice.add_child(sf)
	sf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bw := minf(620.0, W * 0.8)
	var x := (W - bw) / 2.0
	_titolo(radice, "JUNTA", int(minf(150.0, W / 7.0)), 0, H * 0.06, W)
	_et(radice, "Potere, intrighi, denaro e rivoluzioni nella Repubblica delle Banane", int(minf(30.0, W / 40.0)), CREMA, 0, H * 0.06 + minf(150.0, W / 7.0) * 1.15, W, font_b, true)
	var y := H * 0.36
	var hb := minf(74.0, H * 0.075)
	_btn(radice, "Nuova partita", 32, x, y, bw, hb, apri_sala, true, ROSSO, font_t)
	y += hb + 14
	var ha_salvataggio := not salvato.is_empty()
	_btn(radice, "Riprendi la partita salvata" + (" (round %d)" % int(salvato.get("stato", {}).get("round", 0)) if ha_salvataggio else ""), 26, x, y, bw, hb, riprendi, ha_salvataggio)
	y += hb + 14
	_btn(radice, "Entra in una partita online (da casa)", 26, x, y, bw, hb, func():
		ospite_codice = ""
		ospite_nome = rete.carica("junta_nome")
		schermo = "entra"
		ridisegna(), true, LEGNO2)
	y += hb + 14
	_btn(radice, "Partita guidata (tutorial)", 26, x, y, bw, hb, func():
		tutorial = true
		totale = 5
		io_schermo = true
		inizia_partita(), true, VERDE)
	y += hb + 14
	_btn(radice, "Regolamento", 26, x, y, bw, hb, func():
		torna_a = "menu"
		pagina = 0
		schermo = "regole"
		ridisegna())
	y += hb + 14
	_btn(radice, "Vista del tavolo: " + ("3D" if tre_d else "2D"), 24, x, y, bw * 0.49, hb * 0.8, func():
		tre_d = not tre_d
		ridisegna())
	_btn(radice, "Città in 3D: " + ("sì" if m3d.mostra_citta else "no"), 24, x + bw * 0.51, y, bw * 0.49, hb * 0.8, func():
		m3d.imposta_citta(not m3d.mostra_citta)
		rete.salva("junta_citta", "1" if m3d.mostra_citta else "0")
		ridisegna())
	y += hb * 0.8 + 14
	_btn(radice, "Selfie a tema: " + ("chiave Google impostata" if chiave_google != "" else "metti la chiave Google"), 20, x, y, bw, hb * 0.7, func():
		var le := LineEdit.new()
		le.placeholder_text = "Chiave API di Google AI Studio (resta solo su questo schermo)"
		le.secret = true
		le.text = chiave_google
		le.position = Vector2(x, y + hb * 0.7 + 8)
		le.size = Vector2(bw, 48)
		le.add_theme_font_size_override("font_size", 20)
		radice.add_child(le)
		le.grab_focus()
		le.text_submitted.connect(func(t):
			_salva_chiave(t)
			ridisegna()), true, LEGNO2)
	_et(radice, "Da 4 a 7 famiglie: i posti vuoti li prendono i giocatori finti, che non hanno scrupoli.", 20, Color(0.85, 0.8, 0.7), 0, H - 60, W, font_b, true)

func riprendi() -> void:
	if salvato.is_empty():
		return
	var d: Dictionary = salvato
	_nuovo_motore()
	motore.ripristina(d["stato"])
	gioc_posti = d.get("posti", [])
	tutorial = false
	for g in motore.n():
		if g >= gioc_posti.size():
			gioc_posti.append({"tipo": "ia"})
		elif gioc_posti[g]["tipo"] == "tel" and not _slot_vivo(int(gioc_posti[g]["slot"])):
			# il telefono non c'è (ancora): finché non rientra gioca l'IA
			pass
	schermo = "tavolo"
	if rete.web:
		rete.avvia(str(d.get("codice", "")))
	ridisegna()
	_avvia_motore()

func _slot_vivo(s: int) -> bool:
	return posti.has(s)

# ================================================================== SALA
func apri_sala() -> void:
	schermo = "sala"
	tutorial = false
	if rete.web and rete.codice == "":
		rete.avvia("")
	ridisegna()
	_pubblica_sala()

func giocatori_sala() -> Array:
	var l := []
	var fam_i := 0
	if io_schermo:
		l.append({"nome": nome_schermo, "tipo": "schermo", "slot": -2})
	var ks: Array = posti.keys()
	ks.sort()
	for s in ks:
		if l.size() >= MAX:
			break
		l.append({"nome": posti[s]["nome"], "tipo": "tel", "slot": s, "uid": posti[s]["uid"], "casa": posti[s].get("casa", false)})
	while l.size() < maxi(totale, 4):
		l.append({"nome": "", "tipo": "ia", "slot": -1})
	for g in l:
		g["fam"] = Dati.FAMIGLIE[fam_i]
		# il personaggio finto ha il nome del ritratto della sua famiglia
		if g["tipo"] == "ia":
			g["nome"] = Dati.NOMI_IA[fam_i % Dati.NOMI_IA.size()]
		fam_i += 1
	return l

func _sala(W: float, H: float) -> void:
	_titolo(radice, "La sala del Parlamento", 54, 0, 24, W)
	var qw := minf(H * 0.5, W * 0.3)
	var qx := 60.0
	var qy := 120.0
	_riq(radice, qx - 12, qy - 12, qw + 24, qw + 150, CREMA, BANANA, 3, 12)
	if rete.web and rete.url != "":
		var q := TextureRect.new()
		q.texture = _qr_texture(rete.url)
		q.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		q.position = Vector2(qx, qy)
		q.size = Vector2(qw, qw)
		q.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		radice.add_child(q)
		_et(radice, "Codice: " + rete.codice, 40, INCH, qx, qy + qw + 10, qw, font_t, true)
		_et(radice, "Inquadra con il telefono per entrare", 20, INCH, qx, qy + qw + 70, qw, font_b, true)
		if rete.url_casa != "":
			# chi gioca da casa apre il gioco intero, con il tavolo, sul suo computer, tablet o telefono
			_et(radice, "Da casa: manda il link", 20, INCH, qx, qy + qw + 104, qw * 0.55, font_b)
			_btn(radice, "Copia il link", 18, qx + qw * 0.56, qy + qw + 98, qw * 0.44, 40, func():
				rete.copia(rete.url_casa)
				_racconta("Link copiato", rete.url_casa, "annuncio"), true, VERDE)
	else:
		_et(radice, "I telefoni si collegano quando il gioco è aperto nel browser (GitHub Pages).\nQui puoi giocare da questo schermo contro i giocatori finti.", 22, INCH, qx, qy + 20, qw, font_b, true, true, qw)
	var lx := qx + qw + 70
	var lw := W - lx - 60
	_et(radice, "Al tavolo:", 30, BANANA, lx, 120, lw, font_t)
	var l := giocatori_sala()
	var y := 170.0
	var rh := minf(78.0, (H - 420) / 7.0)
	for g in l:
		_riq(radice, lx, y, lw, rh - 8, CARTA, LEGNO2, 2, 10)
		_fig(radice, "famiglie/" + g["fam"], lx + 8, y + 2, rh - 12, rh - 12)
		_et(radice, g["nome"], 28, INCH, lx + rh + 8, y + (rh - 8) / 2.0 - 20, lw * 0.5, font_t)
		var tipo := {"schermo": "gioca da questo schermo", "tel": "dal telefono", "ia": "giocatore finto"}
		_et(radice, "da casa (online)" if g.get("casa", false) else tipo[g["tipo"]], 20, LEGNO2, lx + lw * 0.5, y + (rh - 8) / 2.0 - 14, lw * 0.5 - 10, font_b)
		y += rh
	var by := H - 230.0
	_btn(radice, "Meno famiglie", 22, lx, by, 230, 60, func():
		totale = maxi(4, totale - 1)
		_aggiorna_sala(), totale > 4 and totale > _umani())
	_et(radice, "%d famiglie" % maxi(totale, l.size()), 28, CREMA, lx + 240, by + 12, 200, font_t, true)
	_btn(radice, "Più famiglie", 22, lx + 450, by, 230, 60, func():
		totale = mini(MAX, totale + 1)
		_aggiorna_sala(), totale < MAX)
	_btn(radice, "Giochi anche da questo schermo: " + ("SÌ" if io_schermo else "NO"), 22, lx, by + 74, 680, 60, func():
		io_schermo = not io_schermo
		_aggiorna_sala())
	_btn(radice, "Menu", 24, 60, H - 100, 200, 70, func():
		schermo = "menu"
		ridisegna())
	_btn(radice, "INIZIA LA PARTITA", 34, W - 520, H - 110, 460, 84, inizia_partita, true, ROSSO, font_t)

func _umani() -> int:
	return posti.size() + (1 if io_schermo else 0)

func _aggiorna_sala() -> void:
	totale = maxi(totale, _umani())
	ridisegna()
	_pubblica_sala()

func _pubblica_sala() -> void:
	if ospite:
		return
	versione += 1
	var l := []
	for g in giocatori_sala():
		l.append({"n": g["nome"], "s": g["slot"], "f": g["fam"], "t": g["tipo"]})
	rete.stato({"v": versione, "fase": "sala", "g": l})

func _qr_texture(testo: String) -> Texture2D:
	var s := rete.qr(testo)
	var nn := int(sqrt(float(s.length())))
	if nn <= 0:
		return null
	var im := Image.create(nn + 4, nn + 4, false, Image.FORMAT_RGB8)
	im.fill(Color.WHITE)
	for y in nn:
		for x in nn:
			if s[y * nn + x] == "1":
				im.set_pixel(x + 2, y + 2, Color.BLACK)
	return ImageTexture.create_from_image(im)

# ================================================================== PARTITA
func _nuovo_motore() -> void:
	if motore != null:
		motore.queue_free()
	if ia != null:
		ia.queue_free()
	motore = Motore.new()
	add_child(motore)
	ia = IA.new()
	add_child(ia)
	ia.attesa = float(par.get("attesa", 0.9 if tutorial else 0.6))
	ia.chi_gioca = func(g): return g < gioc_posti.size() and gioc_posti[g]["tipo"] == "ia"
	ia.in_pausa = func(): return tutor_testo != "" or cronaca.size() > 1 or effetti.occupato()
	motore.lento = float(par.get("lento", 1.35))
	motore.frena = func(): return cronaca.size() > 1 or effetti.occupato()
	ia.collega(motore)
	motore.domanda.connect(_domanda)
	motore.registro.connect(_registro)
	motore.annuncio.connect(func(t, s):
		_racconta(t, s, "annuncio"))
	motore.parla.connect(func(g, t):
		fumetti[g] = [t, 5.0]
		sporco = true)
	motore.cambiato.connect(func():
		sporco = true
		versione += 1
		_controlla_tutor()
		if motore.fase != 6:
			effetti.chiudi_luoghi()
		_sfilata())
	motore.dadi.connect(func(v, chi, cosa):
		ultimi_dadi = v
		dadi_chi = chi
		dadi_cosa = cosa
		rete.suono("tocca")
		if tre_d and m3d != null:
			m3d.lancia_dadi(v, ultima_area if motore.fase_golpe >= 0 else "")
		sporco = true)
	motore.colpo.connect(func(a, ids):
		m2d.lampo(a)
		m3d.lampo(a))
	motore.bombarda.connect(func(a, arma):
		ultima_area = a
		m2d.bombarda_effetto(a, arma)
		m3d.bombarda_effetto(a, arma)
		rete.suono("aereo" if arma == "aereo" else "cannone"))
	motore.battaglia_inizio.connect(func(a):
		ultima_area = a
		rete.suono("spari"))
	motore.incarico.connect(func(g, u):
		# la carta parte dalla fila degli incarichi in basso e arriva nel pannello del giocatore
		var da: Vector2 = rett_uff[u].get_center() if rett_uff.has(u) else _punto(motore.presidente)
		effetti.vola_carta("ruoli/" + u, da, _punto(g))
		in_volo["%d:%s" % [g, u]] = 1.9
		rete.suono("volo"))
	motore.attentato.connect(func(g, v, c, l, lv, esito, testo):
		effetti.zona = rett_scena
		effetti.attentato({"luogo": l, "vittima": ritratto(v), "vnome": motore.nome(v), "presente": l == lv,
			"mandante": ritratto(g), "snome": motore.nome(g), "esito": esito, "testo": testo,
			"sicario": "personaggi/squadra" if c == "squadra" else "personaggi/" + c,
			"snome_sicario": "Squadra della Morte" if c == "squadra" else str(Dati.CARTE[c]["n"])})
		rete.suono("spari" if esito in ["ucciso", "rivolta"] else "tocca"))
	motore.rivela_luoghi.connect(func():
		var righe := []
		for l in Dati.LUOGHI:
			var gente := []
			var nomi := []
			for h in motore.n():
				if motore.attivo(h) and motore.G[h]["luogo"] == l:
					gente.append(ritratto(h))
					nomi.append(motore.nome(h))
			righe.append([l, gente, nomi])
		effetti.zona = rett_scena
		effetti.mostra_luoghi(righe))
	motore.fine_attentati.connect(func(): effetti.chiudi_luoghi())
	motore.scena_bilancio.connect(_scena_bilancio)
	motore.fucilazione.connect(func(p, g):
		effetti.zona = rett_scena
		var fig := ritratto(g)
		if g == motore.leader:
			fig = "personaggi/primo_ribelle"
		effetti.fucilazione({"vittima": fig, "vnome": motore.nome(g), "pnome": motore.nome(p), "ribelle": g == motore.leader})
		rete.suono("tamburo")
		get_tree().create_timer(2.9 * 1.0).timeout.connect(func(): rete.suono("spari")))
	motore.soldi_mossi.connect(_soldi_mossi)
	motore.dichiarazione.connect(func(g, pt):
		effetti.dichiara(g, pt)
		rete.suono("ribelle" if pt == "r" else "si"))
	motore.finita.connect(_finita)
	motore.inizio_round.connect(_salva)
	if not ospite:
		_registra_eventi()
	diario = []
	cronaca = []
	in_volo = {}
	ultimo_ritratto = {}
	domande_schermo = []
	tutor_visti = {}

## dove sta sullo schermo un giocatore (centro del suo pannello); -1 = gli aiuti che arrivano dall'estero
func _punto(g: int) -> Vector2:
	if rett_g.has(g):
		return rett_g[g].get_center()
	return Vector2(rett_mappa.get_center().x, rett_mappa.position.y + 20)

func _punto_svizzera(g: int) -> Vector2:
	if rett_g.has(g):
		var r: Rect2 = rett_g[g]
		return r.position + Vector2(r.size.x * 0.75, 86)
	return _punto(-1)

func _scena_bilancio(ev: String, d: Dictionary) -> void:
	effetti.zona = rett_scena
	match ev:
		"apri":
			var gente := []
			for x in d["gente"]:
				var g := int(x["g"])
				gente.append({"g": g, "fig": ritratto(g), "nome": motore.nome(g), "voti": int(x["voti"]), "promessi": int(x["promessi"])})
			effetti.bilancio_apri({"p": int(d["p"]), "gente": gente, "titolo": str(d.get("titolo", "")), "opz": d.get("opz", [])})
			rete.suono("soldi")
		"voto":
			effetti.bilancio_voto(int(d["g"]), str(d["o"]), int(d["voti"]))
			rete.suono("tocca")
		"esito":
			effetti.bilancio_esito(d)
			rete.suono("si" if d["ok"] else "no")
		"forza":
			var m := int(d["m"])
			effetti.bilancio_forza({"fig": "personaggi/ministro", "nome": motore.nome(m)})
			rete.suono("tamburo")
		"chiudi":
			effetti.bilancio_chiudi()

## dove si posano le banconote che restano su un personaggio (a destra nel suo pannello)
func _punto_soldi(g: int) -> Vector2:
	if rett_g.has(g):
		var r: Rect2 = rett_g[g]
		return r.position + Vector2(r.size.x - 190, r.size.y * 0.62)
	return _punto(g)

func _soldi_mossi(da: int, a: int, banconote: Array) -> void:
	if banconote.is_empty():
		return
	var p0: Vector2
	var p1: Vector2
	var rit := 0.0
	var resta := false
	var et := ""
	if da == -2:
		p0 = _punto_svizzera(a)
		p1 = _punto(a)
	elif a == -2:
		p0 = _punto(da)
		p1 = _punto_svizzera(da)
	elif a >= 0 and da >= 0:
		# tra personaggi: le banconote restano sopra chi le riceve, così si vede quante sono
		p0 = _punto(da)
		p1 = _punto_soldi(a)
		resta = true
		if motore.fase == 4 and da == motore.presidente:
			# il Bilancio è pubblico: si vede anche quanto riceve ognuno, uno dopo l'altro
			var ora := Time.get_ticks_msec() / 1000.0
			if ora - t_bilancio > 3.0:
				conta_bilancio = 0
			t_bilancio = ora
			rit = conta_bilancio * 0.9
			conta_bilancio += 1
			et = "+%d mil." % Dati.somma(banconote)
	else:
		p0 = _punto(da)
		p1 = _punto(a) if a >= 0 else Vector2(rett_mappa.get_center().x, rett_mappa.position.y + 20)
	effetti.vola_soldi(banconote.size(), p0, p1, rit, et, resta)
	rete.suono("soldi")

## alla fine del Golpe i personaggi si mettono in fila e si dichiarano, uno dopo l'altro
func _sfilata() -> void:
	var fg := motore.fase_golpe
	if fg == 7 and fg_prima != 7:
		var gente := []
		for h in motore.ordine_da(maxi(motore.leader, 0)):
			if not motore.attivo(h):
				continue
			var cc := 0
			for ce in Dati.CENTRI_POTERE:
				var gs := motore.giocatori_in(ce)
				if gs.size() == 1 and int(gs[0]) == h:
					cc += 1
			var x := {"g": h, "nome": motore.nome(h), "parte": "", "t": 0.0, "centri": cc}
			if h == motore.presidente:
				x["img"] = "ruoli/presidente"
				x["img2"] = "ruoli/presidente"
			else:
				var uf := motore.uffici_di(h)
				uf.sort_custom(func(p, q): return p.begins_with("generale") and not q.begins_with("generale"))
				if uf.is_empty():
					x["img"] = "famiglie/" + motore.G[h]["fam"]
					x["img2"] = "ruoli/primo_ribelle"
				else:
					x["img"] = "ruoli/" + uf[0]
					x["img2"] = "ruoli/primo_ribelle" if h == motore.leader else "ruoli/" + uf[0] + "_ribelle"
			gente.append(x)
		effetti.zona = rett_scena
		effetti.apri_sfilata(gente)
		rete.suono("tamburo")
	elif fg != 7 and fg_prima == 7:
		effetti.chiudi_sfilata(3.0)
	fg_prima = fg

func inizia_partita() -> void:
	var l := giocatori_sala()
	gioc_posti = []
	var gs := []
	for g in l:
		gs.append({"nome": g["nome"], "fam": g["fam"], "tipo": g["tipo"]})
		gioc_posti.append({"tipo": g["tipo"], "slot": g.get("slot", -1), "uid": g.get("uid", ""), "nome": g["nome"]})
	_nuovo_motore()
	motore.prepara(gs, {"seme": int(par["seme"])} if par.has("seme") else {})
	if par.has("pres_tu") and io() >= 0:
		motore.presidente = io()
	schermo = "tavolo"
	ridisegna()
	_avvia_motore()

func _avvia_motore() -> void:
	await get_tree().process_frame
	_selfie_bandiere()
	if par.has("prova_golpe"):
		_prova_golpe()
		return
	if par.has("prova_effetti"):
		_prova_effetti()
		return
	motore.gioca()

## prova: aerei, cannoniera, carte e soldi che volano (per le foto)
func _prova_effetti() -> void:
	motore.presidente = 1
	motore.prepara_unita()
	motore.fase_golpe = 2
	motore.cambiato.emit()
	await get_tree().create_timer(1.0).timeout
	motore.bombarda.emit("PAR", "aereo")
	await get_tree().create_timer(3.4).timeout
	motore.bombarda.emit("RAD", "cannoniera")
	await get_tree().create_timer(2.4).timeout
	motore.incarico.emit(3, "ministro")
	motore.soldi_mossi.emit(1, 4, [1, 2, 3, 1, 2])
	if par.has("prova_scene"):
		await get_tree().create_timer(2.5).timeout
		motore.fase = 4
		motore.G[1]["soldi"] = [1, 2, 3, 3, 2, 1, 1]
		motore.soldi_mossi.emit(1, 2, [3, 2])
		motore.soldi_mossi.emit(1, 3, [1])
		motore.soldi_mossi.emit(1, 0, [2, 1, 1])
		ultima_area = "PAR"
		motore.dadi.emit([6, 2, 4, 1, 6, 3], 2, "Ondata 1")
		await get_tree().create_timer(5.0).timeout
		motore.fase = 6
		motore.uffici["generale2"] = 2
		motore.G[0]["luogo"] = "amante"
		motore.G[2]["luogo"] = "amante"
		motore.G[3]["luogo"] = "casa"
		motore.G[4]["luogo"] = "qg"
		motore.G[1]["luogo"] = "nightclub"
		motore.rivela_luoghi.emit()
		await get_tree().create_timer(3.5).timeout
		motore.attentato.emit(4, 2, "ass_straniero", "amante", "amante", "ucciso", "Doña Carmela viene assassinata (Amante)")
		await get_tree().create_timer(5.0).timeout
		motore.attentato.emit(0, 3, "ass_scassinatore", "casa", "qg", "svaligiata", "la casa è vuota: il ladro porta via 2 milioni")
		await get_tree().create_timer(5.0).timeout
		motore.fine_attentati.emit()
		await get_tree().create_timer(1.5).timeout
		motore.leader = 4
		motore.fucilazione.emit(1, 4)
		await get_tree().create_timer(7.0).timeout
		motore.uffici["ministro"] = 3
		var gente := []
		for g in motore.n():
			gente.append({"g": g, "voti": motore.voti_totali(g), "promessi": [0, 0, 3, 2, 1][g % 5]})
		motore.scena_bilancio.emit("apri", {"p": 1, "gente": gente})
		await get_tree().create_timer(4.5).timeout
		for g in motore.n():
			motore.scena_bilancio.emit("voto", {"g": g, "o": "si" if g % 2 == 0 else "no", "voti": 3 + g})
			await get_tree().create_timer(1.0).timeout
		motore.scena_bilancio.emit("esito", {"si": 9, "no": 10, "ok": false})
		await get_tree().create_timer(3.0).timeout
		motore.scena_bilancio.emit("forza", {"m": 3})
		await get_tree().create_timer(4.0).timeout
		motore.scena_bilancio.emit("chiudi", {})

## prova: si salta subito a un Golpe (per controllare effetti e animazioni)
func _prova_golpe() -> void:
	motore.presidente = 1
	var k := 2
	for u in Dati.UFFICI:
		if k % motore.n() == 1:
			k += 1
		motore.uffici[u] = k % motore.n()
		k += 1
	motore.round_n = 1
	for g in motore.n():
		motore.G[g]["soldi"] = [2, 3, 1]
		motore.G[g]["fiducia"][1] = -5.0
	motore.fase = 8
	motore.pretesto = true
	await motore.golpe(int(par.get("prova_golpe", 2)) if str(par.get("prova_golpe", "")).is_valid_int() else 2)
	motore.fase = 9
	await motore.conseguenze_golpe()

func io() -> int:
	for g in gioc_posti.size():
		if gioc_posti[g]["tipo"] == "schermo":
			return g
	return -1

func _domanda(g: int, d: Dictionary) -> void:
	if g < gioc_posti.size() and gioc_posti[g]["tipo"] == "schermo":
		domande_schermo.append(d)
		_reset_scelte(d)
		rete.suono("turno")
		_controlla_tutor()
		if par.has("autotu") and not str(par.get("manuale", "")).split(",").has(d["tipo"]):
			_auto_rispondi(g, d)
	versione += 1
	sporco = true

func _auto_rispondi(g: int, d: Dictionary) -> void:
	await get_tree().create_timer(float(par.get("autotu", 1.0))).timeout
	if motore.aperte.has(d["id"]) and domanda_attiva() == d:
		rispondi(ia.decidi(g, d))

func _reset_scelte(d: Dictionary) -> void:
	scelte_voto = {"f": [], "e": ""}
	bilancio_prop = {}
	banca_sel = []
	dest_n = {}
	if d["tipo"] == "dest":
		dest_n = d.get("unita", {}).duplicate()
	if d["tipo"] == "banca":
		banca_sel = d.get("soldi", []).duplicate()

func domanda_attiva() -> Dictionary:
	domande_schermo = domande_schermo.filter(func(d): return motore.aperte.has(d["id"]))
	return domande_schermo[0] if not domande_schermo.is_empty() else {}

func rispondi(v) -> void:
	var d := domanda_attiva()
	if d.is_empty():
		return
	domande_schermo.erase(d)
	m2d.evidenzia([])
	m3d.evidenzia([])
	rete.suono("carta")
	if ospite:
		# la risposta va a chi ospita, come da un telefono
		motore.aperte.erase(d["id"])
		rete.atto(ospite_slot, "r", Dati.vela(JSON.stringify({"q": d["id"], "v": v}), rete.uid + ":" + rete.codice))
	else:
		motore.rispondi(d["id"], v)
	var prossima := domanda_attiva()
	if not prossima.is_empty():
		_reset_scelte(prossima)
	sporco = true

func _registro(t: String, tipo: String) -> void:
	diario.append([t, tipo])
	if diario.size() > 200:
		diario.pop_front()
	_racconta("", t, tipo)

## mette in coda un fatto da raccontare nel riquadro in alto (il tempo dipende da quanto è lungo)
func _racconta(tit: String, txt: String, tipo: String) -> void:
	if txt == "" and tit == "":
		return
	var dur := clampf(1.6 + (tit.length() + txt.length()) * 0.035, 2.2, 5.0)
	cronaca.append({"tit": tit, "txt": txt, "tipo": tipo, "t": 0.0, "dur": dur})
	if cronaca.size() > 14:
		cronaca.pop_front()
	sporco = true

## tutte le figure dei suoi incarichi (per il pannello: se ne ha due, si vedono tutte e due)
func ritratti(g: int) -> Array:
	var r := []
	if motore == null or g < 0:
		return r
	if g == motore.presidente:
		r.append("personaggi/presidente")
	var rib: bool = motore.G[g]["ribelle"]
	var uf := motore.uffici_di(g)
	for u in ["ministro", "ammiraglio", "aviazione", "generale1", "generale2", "generale3"]:
		if uf.has(u) and not in_volo.has("%d:%s" % [g, u]):
			r.append("personaggi/" + u + ("_ribelle" if rib else ""))
	if r.is_empty():
		r.append(ritratto(g))
	return r

## il personaggio che rappresenta un giocatore: quello del suo incarico più importante (scontornato dalle carte)
func ritratto(g: int) -> String:
	if motore == null or g < 0:
		return ""
	if g == motore.presidente:
		return "personaggi/presidente"
	var rib: bool = motore.G[g]["ribelle"]
	var uf := motore.uffici_di(g)
	for u in ["ministro", "ammiraglio", "aviazione", "generale1", "generale2", "generale3"]:
		if uf.has(u):
			return "personaggi/" + u + ("_ribelle" if rib else "")
	if g == motore.leader and motore.fase_golpe >= 0:
		return "personaggi/primo_ribelle"
	# senza incarico: il selfie, se c'è, altrimenti il ritratto del capofamiglia
	if selfie(g) != "":
		return selfie(g)
	return "famiglie/" + motore.G[g]["fam"]

## il selfie del giocatore, se gioca dal telefono e l'ha fatto
func selfie(g: int) -> String:
	if g >= 0 and g < gioc_posti.size() and tex.has("selfie:%d" % int(gioc_posti[g].get("slot", -1))):
		return "selfie:%d" % int(gioc_posti[g]["slot"])
	return ""

func _area_cliccata(a: String) -> void:
	var d := domanda_attiva()
	if d.is_empty() or not d.get("mappa", false):
		return
	for o in d["opz"]:
		var v := str(o["v"])
		if v == a or str(o.get("area", "")) == a:
			if d["tipo"] == "dest":
				rispondi({"a": a, "n": dest_n})
			else:
				rispondi(o["v"])
			return

# ------------------------------------------------------------------ il tavolo
func _tavolo(W: float, H: float) -> void:
	if motore == null:
		return
	var P := motore.pubblico()
	var top := 66.0
	var d := domanda_attiva()
	# la mappa serve solo nel Colpo di Stato (o quando una domanda chiede di toccarla, o col pulsante Mappa)
	var golpe := int(P.get("fg", -1)) >= 0
	var con_mappa := golpe or vedi_mappa or bool(d.get("mappa", false))
	var col := clampf(W * 0.2, 250.0, 360.0) if golpe else clampf(W * 0.29, 330.0, 560.0)
	var basso := 104.0
	rett_mappa = Rect2(col, top, W - col, H - top - basso)
	if con_mappa:
		var mappa: Control = m3d if tre_d else m2d
		radice.add_child(mappa)
		mappa.position = rett_mappa.position
		mappa.size = rett_mappa.size
		mappa.aggiorna(P)
		var aree_ev := []
		if not d.is_empty() and d.get("mappa", false):
			for o in d["opz"]:
				var a := str(o.get("area", o["v"]))
				if Dati.AREE.has(a) and not aree_ev.has(a):
					aree_ev.append(a)
		mappa.evidenzia(aree_ev, str(d.get("da", "")) if not d.is_empty() and d["tipo"] == "dest" else "")
	else:
		_palcoscenico(P)
	_barra(P, W, top)
	# i personaggi uno sopra l'altro a sinistra, per primo il Presidente
	var ordine := []
	var pres := int(P["pres"])
	if pres >= 0:
		ordine = motore.ordine_da(pres)
	else:
		ordine = range(motore.n())
	var n := ordine.size()
	rett_g = {}
	if golpe:
		# nel Golpe i box sono chiusi (nome e ruoli); toccandone uno si srotola con tutto il resto
		var y := top + 4
		var disp := H - top - 8
		var aperto_h := 250.0
		var chiuso_h := clampf((disp - aperti.size() * aperto_h) / maxf(1, n - aperti.size()), 52.0, 76.0)
		for i in n:
			var g := int(ordine[i])
			var h := aperto_h if aperti.has(g) else chiuso_h
			if aperti.has(g):
				_giocatore(P, g, 4, y, col - 8, h - 4)
			else:
				_giocatore_chiuso(P, g, 4, y, col - 8, h - 4)
			var b := Button.new()
			b.flat = true
			b.focus_mode = Control.FOCUS_NONE
			b.position = Vector2(4, y)
			b.size = Vector2(col - 8, h - 4)
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var gg := g
			b.pressed.connect(func():
				if aperti.has(gg):
					aperti.erase(gg)
				else:
					aperti[gg] = true
				sporco = true)
			radice.add_child(b)
			y += h
	else:
		var hp := (H - top - 6) / float(maxi(n, 4))
		for i in n:
			_giocatore(P, int(ordine[i]), 4, top + 4 + i * hp, col - 8, hp - 5)
	# fase 2: gli incarichi ancora da assegnare in fila in fondo
	_fila_uffici(P)
	# le scene (Bilancio, attentati, locazioni...) stanno sopra; scelte e carte stanno ancora più sopra, mai sotto le scene
	var tav := _serve_tavoletta(d)
	var th := minf(rett_mappa.size.y * 0.42, 340.0) if tav else 0.0
	rett_scena = Rect2(rett_mappa.position, Vector2(rett_mappa.size.x, rett_mappa.size.y - (th + 12 if tav else 0.0)))
	effetti.zona = rett_scena
	_cronaca_box()
	var sotto := radice
	radice = sopra
	if not tav and io() >= 0 and motore.fase < 10 and not effetti.scena_attiva():
		_mano(col, H - basso, W - col)
	_basso(P, d, col, H - basso, W - col, basso)
	if tav:
		_tavoletta(d, col + 12, H - basso - th - 6, W - col - 24, th)
	if diario_aperto:
		_diario_box()
	if tutor_testo != "":
		_tutor(col, top, W - col, H - top - basso)
	radice = sotto

## fuori dal Golpe al posto della mappa: il fondale della fase (illustrato nello stile delle carte) e la fase in alto
func _palcoscenico(P: Dictionary) -> void:
	var z := rett_mappa
	_riq(radice, z.position.x, z.position.y, z.size.x, z.size.y, Color(0.09, 0.06, 0.04), Color(0.09, 0.06, 0.04), 0, 0)
	var fz := int(P["fase"])
	var nome := ("fondali/fase%d" % fz) if fz >= 1 and fz <= 9 else "fondali/elezione"
	var f := _fig(radice, nome, z.position.x, z.position.y, z.size.x, z.size.y, Color(0.92, 0.9, 0.88))
	f.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	f.clip_contents = true
	var fasi := ["", "Carte politiche", "Incarichi", "Aiuti dall'estero", "Bilancio", "Località", "Assassinii", "Attività bancaria", "Colpo di Stato?", "Fine del round"]
	var titolo: String = (("Fase %d - " % fz) + fasi[fz]) if fz >= 1 and fz <= 9 else "Elezione del Presidente"
	# il titolo della fase su un cartiglio in basso, per non coprire il fondale
	var tw := font_t.get_string_size(titolo, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x + 50
	_riq(radice, z.position.x + (z.size.x - tw) / 2.0, z.end.y - 66, tw, 52, Color(0.14, 0.09, 0.06, 0.88), BANANA, 2, 10)
	_et(radice, titolo, 34, BANANA, z.position.x, z.end.y - 62, z.size.x, font_t, true)

## le domande che hanno bisogno di spazio (carte da scegliere, voti, bilancio, banca) aprono un pannello sopra la mappa
func _serve_tavoletta(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	if d["tipo"] in ["voto", "elezione", "bilancio", "sfiducia", "banca"]:
		return true
	if d["tipo"] == "dest":
		return false
	for o in d.get("opz", []):
		if o.has("img"):
			return true
	return false

func _barra(P: Dictionary, W: float, h: float) -> void:
	_riq(radice, 0, 0, W, h, Color(0.12, 0.08, 0.05), BANANA.darkened(0.4), 0, 0)
	_et(radice, "JUNTA", 34, BANANA, 14, 10, 170, font_t)
	var fasi := ["Carte", "Incarichi", "Aiuti", "Bilancio", "Località", "Assassinii", "Banca", "Golpe", "Fine"]
	var x := 190.0
	var w := (W - 190 - 650) / 9.0
	_et(radice, "Round %d" % int(P["r"]), 22, CREMA, x, 2, 140, font_m)
	for i in 9:
		var att := int(P["fase"]) == i + 1
		_riq(radice, x + i * w + 2, 28, w - 4, 32, BANANA if att else Color(0.25, 0.18, 0.12), BANANA.darkened(0.3), 1, 6)
		_et(radice, ("%d. %s" % [i + 1, fasi[i]]) if w > 96 else str(i + 1), 17 if w > 120 else 15, INCH if att else CREMA, x + i * w + 4, 32, w - 8, font_m, true)
	if int(P["fase"]) == 0:
		_et(radice, "Elezione del primo Presidente", 22, BANANA, x + 160, 2, 500, font_m)
	var fg := int(P.get("fg", -1))
	if fg >= 0:
		_et(radice, "GOLPE: " + ("fase di ribellione" if fg == 0 else ("fase %d di 6" % fg if fg <= 6 else "scelta della fazione")), 22, Color(1, 0.4, 0.3), x + 160, 2, 520, font_m)
	_btn(radice, "Diario", 20, W - 530, 12, 110, 44, func():
		diario_aperto = not diario_aperto
		sporco = true, true, ROSSO if diario_aperto else LEGNO2)
	_btn(radice, "Mappa", 20, W - 640, 12, 100, 44, func():
		vedi_mappa = not vedi_mappa
		sporco = true, true, ROSSO if vedi_mappa else LEGNO2)
	_btn(radice, "3D" if not tre_d else "2D", 20, W - 410, 12, 80, 44, func():
		tre_d = not tre_d
		sporco = true)
	_btn(radice, "Regole", 20, W - 320, 12, 110, 44, func():
		torna_a = "tavolo"
		pagina = 0
		schermo = "regole"
		ridisegna())
	_btn(radice, "Schermo", 20, W - 200, 12, 110, 44, func(): rete.schermo_intero())
	_btn(radice, "Menu", 20, W - 82, 12, 74, 44, func():
		schermo = "menu"
		ridisegna())

## un personaggio: in alto il nome, la famiglia e (tra parentesi) gli incarichi; sotto il ritratto appoggiato al fondo,
## le carte influenza, e a destra i voti e le informazioni
func _giocatore(P: Dictionary, g: int, x: float, y: float, w: float, h: float) -> void:
	var x_: Dictionary = P["g"][g]
	rett_g[g] = Rect2(x, y, w, h)
	var morto: bool = not x_["v"]
	var c: Color = Dati.COLORI_FAMIGLIE[x_["f"]]
	var fondo := CARTA if not morto else Color(0.55, 0.52, 0.48)
	var pres := int(P["pres"]) == g
	_riq(radice, x, y, w, h, fondo, BANANA if pres else c, 4 if pres else 3, 10)
	_riq(radice, x, y, 9, h, c, c, 0, 4)
	var grigio := Color(0.45, 0.45, 0.45) if morto else Color.WHITE
	# riga del nome: nome, famiglia e incarichi sulla stessa linea di base
	var pxn := 22 if h > 120 else 19
	var nome: String = x_["n"]
	var nw := font_t.get_string_size(nome, HORIZONTAL_ALIGNMENT_LEFT, -1, pxn).x + 6
	var asc_n := font_t.get_ascent(pxn)
	var pxf := pxn - 4
	var asc_f := font_m.get_ascent(pxf)
	var fam := ""
	var uff: Array = x_["u"].duplicate()
	if pres:
		uff.push_front("presidente")
	if pres and P.get("cug", "") != "" and not uff.has(P["cug"]):
		uff.append(P["cug"])
	var ruoli := []
	for u in uff:
		if not in_volo.has("%d:%s" % [g, u]):
			ruoli.append(Dati.NOMI_UFFICI_BREVI.get(u, u))
	var tr := (" (" + ", ".join(ruoli) + ")") if not ruoli.is_empty() else ""
	var resto := fam + tr
	var y0 := y + 4
	_et(radice, nome, pxn, INCH, x + 16, y0, nw, font_t)
	var spazio := w - 32 - nw
	var rw := font_m.get_string_size(resto, HORIZONTAL_ALIGNMENT_LEFT, -1, pxf).x
	# la famiglia allineata alla base del nome (font diversi: si allineano le linee di base)
	var yf := y0 + asc_n - asc_f
	var top := y0 + pxn * 1.4
	if rw <= spazio:
		_et(radice, resto, pxf, LEGNO2, x + 18 + nw, yf, spazio, font_m)
	else:
		_et(radice, fam, pxf, LEGNO2, x + 18 + nw, yf, spazio, font_m)
		if tr != "":
			_et(radice, tr.strip_edges(), pxf - 1, ROSSO, x + 16, top - 2, w - 30, font_m)
			top += pxf * 1.3
	var hh := y + h - top - 4
	# ritratto: la figura del ruolo, oppure (senza ruolo) il selfie o lo stemma della famiglia
	var rit := ritratto(g)
	var pw := minf(hh * 1.3, maxf(w * 0.33, minf(w * 0.48, hh * 1.1)))
	if rit.begins_with("famiglie/") or rit.begins_with("selfie:"):
		var e := minf(pw, hh) * 0.9
		_fig(radice, rit, x + 12 + (pw - e) / 2.0, top + (hh - e) / 2.0, e, e, grigio)
	else:
		var tutti := ritratti(g)
		if tutti.size() >= 2:
			# due incarichi: la seconda figura un po' dietro e spostata
			pw = minf(hh * 1.6, w * 0.38)
			_ritratto_basso(tutti[1], x + 11 + pw * 0.26, top - 4, pw * 0.76, y + h - 3 - top + 4, grigio.darkened(0.15))
			_ritratto_basso(tutti[0], x + 2, top, pw * 0.76, y + h - 3 - top, grigio)
		else:
			_ritratto_basso(rit, x + 11, top, pw, y + h - 3 - top, grigio)
		pass
	# nell'angolo in basso a sinistra: il selfie (se c'è) o lo stemma della casata
	var sf := selfie(g)
	var e2 := minf(58.0, hh * 0.45)
	if rit.begins_with("personaggi/"):
		# sotto la figura del ruolo, nell'angolo: la faccia di chi gioca (selfie o ritratto), in un cerchio
		var es := minf(72.0, hh * 0.55)
		_fig(radice, sf if sf != "" else "famiglie/" + x_["f"], x + 6, y + h - es - 4, es, es, grigio)
	# a destra: i voti, poi stato e soldi
	var sw := 112.0
	var sx := x + w - sw - 6
	var vt := int(x_.get("vt", 0))
	_riq(radice, sx, top, sw, 38, BANANA if vt > 0 else Color(0.8, 0.76, 0.66), INCH, 2, 8)
	_et(radice, str(vt), 26, ROSSO if vt > 0 else LEGNO2, sx + 2, top - 1, 46, font_t, true)
	_et(radice, "VOTI" if vt != 1 else "VOTO", 16, INCH, sx + 48, top + 8, 60, font_m)
	var righe := []
	if morto:
		righe.append(["MORTO", ROSSO])
	if x_["e"] != "":
		righe.append(["IN ESILIO", ROSSO])
	if x_["r"]:
		righe.append(["RIBELLE", ROSSO])
	righe.append(["tasca: %d banc." % int(x_["sb"]), INCH])
	righe.append(["Svizzera: %d banc." % int(x_["cb"]), VERDE])
	righe.append(["%d carte in mano" % int(x_["mano"]), LEGNO2])
	var ry := top + 42
	for r in righe:
		if ry + 17 > y + h:
			break
		_et(radice, r[0], 15, r[1], sx, ry, sw, font_m)
		ry += 18
	# le carte influenza (le carte ruolo non servono: il ruolo è scritto accanto al nome)
	var cx := x + pw + 18
	var aw := sx - cx - 8
	var ch := minf(hh, 190.0)
	var cw := ch * 0.65
	var carte := []
	for cid in x_["infl"]:
		carte.append("carte/" + cid)
	if not carte.is_empty():
		if cw > aw:
			cw = aw
			ch = cw / 0.65
		var passo := minf(cw + 4, (aw - cw) / maxf(1, carte.size() - 1))
		for i in carte.size():
			_fig(radice, carte[i], cx + i * passo, top + (hh - ch) / 2.0, cw, ch)
	# fumetto: sulla mappa, accanto al personaggio
	if fumetti.has(g):
		var fw := minf(rett_mappa.size.x * 0.4, 340.0)
		var fy := clampf(y + 6, rett_mappa.position.y + 4, rett_mappa.end.y - 70)
		_riq(radice, x + w + 10, fy, fw, 62, Color(1, 1, 0.96), INCH, 2, 14)
		_et(radice, "«" + str(fumetti[g][0]) + "»", 17, INCH, x + w + 16, fy + 4, fw - 12, font_h, false, true, 56)
	# chi deve ancora rispondere
	if not motore.domande_di(g).is_empty():
		_riq(radice, x + w - 20, y + h - 20, 14, 14, BANANA, INCH, 1, 7)

## il box chiuso durante il Golpe: colore, stemma, nome e ruoli (toccandolo si srotola)
func _giocatore_chiuso(P: Dictionary, g: int, x: float, y: float, w: float, h: float) -> void:
	var x_: Dictionary = P["g"][g]
	rett_g[g] = Rect2(x, y, w, h)
	var c: Color = Dati.COLORI_FAMIGLIE[x_["f"]]
	var pres := int(P["pres"]) == g
	var morto: bool = not x_["v"]
	_riq(radice, x, y, w, h, CARTA if not morto else Color(0.55, 0.52, 0.48), BANANA if pres else c, 3 if pres else 2, 8)
	_riq(radice, x, y, 8, h, c, c, 0, 4)
	var e := h - 10
	_fig(radice, ritratto(g) if not ritratto(g).begins_with("personaggi/") else (selfie(g) if selfie(g) != "" else "famiglie/" + x_["f"]), x + 12, y + 5, e, e)
	var tx := x + e + 18
	_et(radice, x_["n"], 18, INCH, tx, y + 3, w - (tx - x) - 30, font_t)
	var ruoli := []
	if pres:
		ruoli.append("Presidente")
	for u in x_["u"]:
		ruoli.append(Dati.NOMI_UFFICI_BREVI.get(u, u))
	var st := ", ".join(ruoli) if not ruoli.is_empty() else "nessun incarico"
	if x_["r"]:
		st = "RIBELLE - " + st
	if morto:
		st = "MORTO"
	_et(radice, st, 15, ROSSO if x_["r"] or morto else LEGNO2, tx, y + h - 24, w - (tx - x) - 26, font_m)
	_et(radice, "+", 20, LEGNO2, x + w - 22, y + 2, 18, font_t)
	if not motore.domande_di(g).is_empty():
		_riq(radice, x + w - 20, y + h - 20, 14, 14, BANANA, INCH, 1, 7)

## una figura scontornata alta quanto il riquadro e appoggiata al suo fondo
func _ritratto_basso(nome: String, x: float, y: float, w: float, h: float, mod: Color) -> void:
	var t := img(nome)
	if t == null:
		return
	var s := minf(w / t.get_width(), h / t.get_height())
	var fw := t.get_width() * s
	var fh := t.get_height() * s
	_fig(radice, nome, x + (w - fw) / 2.0, y + h - fh, fw, fh, mod)

## fase 2: le carte degli incarichi in fila in fondo alla mappa; quando il Presidente ne assegna una, vola via
func _fila_uffici(P: Dictionary) -> void:
	rett_uff = {}
	if int(P["fase"]) != 2:
		return
	var presi := []
	for x_ in P["g"]:
		presi.append_array(x_["u"])
	if P.get("cug", "") != "":
		presi.append(P["cug"])
	var liberi := []
	for u in Dati.UFFICI:
		if not presi.has(u):
			liberi.append(u)
	if liberi.is_empty():
		return
	var ch := minf(rett_mappa.size.y * 0.3, 210.0)
	var cw := ch * 0.65
	var tot := Dati.UFFICI.size() * (cw + 10) - 10
	var x0 := rett_mappa.position.x + (rett_mappa.size.x - tot) / 2.0
	var y0 := rett_mappa.end.y - ch - 10
	var d := domanda_attiva()
	for i in Dati.UFFICI.size():
		var u: String = Dati.UFFICI[i]
		var r := Rect2(x0 + i * (cw + 10), y0, cw, ch)
		rett_uff[u] = r
		if not liberi.has(u):
			continue
		var f := _fig(radice, "ruoli/" + u, r.position.x, r.position.y, cw, ch)
		# quella che il Presidente sta assegnando si alza un po'
		if (not d.is_empty() and str(d.get("uff", "")) == u) or _uff_in_scelta() == u:
			f.position.y -= 24
			_riq(radice, r.position.x - 3, r.position.y - 27, cw + 6, ch + 6, Color(0, 0, 0, 0), BANANA, 3, 6).mouse_filter = Control.MOUSE_FILTER_IGNORE

func _uff_in_scelta() -> String:
	if motore == null or motore.presidente < 0:
		return ""
	for x in motore.domande_di(motore.presidente):
		if x.get("tipo", "") == "ufficio":
			return str(x.get("uff", ""))
	return ""

## la mano di chi gioca da questo schermo, a ventaglio in basso a destra
func _mano(x: float, y: float, w: float) -> void:
	var g := io()
	var s := motore.segreto(g)
	var mano: Array = s["mano"]
	if mano.is_empty():
		return
	var nn := mano.size()
	var ch := minf(rett_mappa.size.y * 0.42, 260.0)
	var cw := ch * 0.65
	var passo := minf(cw * 0.62, (w * 0.45) / maxf(1, nn))
	var cx := x + w - 40 - cw / 2.0 - (nn - 1) * passo / 2.0
	var ang_tot := deg_to_rad(minf(8.0 * (nn - 1), 40.0))
	for i in nn:
		var k := 0.0 if nn == 1 else float(i) / (nn - 1) - 0.5
		var su := i == mano_su
		var px := cx + (i - (nn - 1) / 2.0) * passo
		var py := y - ch * 0.62 + absf(k) * absf(k) * 60.0 - (ch * 0.38 if su else 0.0)
		var f := _fig(radice, "carte/" + str(mano[i]), px - cw / 2.0, py, cw, ch)
		f.pivot_offset = Vector2(cw / 2.0, ch)
		f.rotation = 0.0 if su else k * ang_tot
		f.mouse_filter = Control.MOUSE_FILTER_STOP
		var idx := i
		f.mouse_entered.connect(func():
			if mano_su != idx:
				mano_su = idx
				sporco = true)
		f.mouse_exited.connect(func():
			if mano_su == idx:
				mano_su = -1
				sporco = true)
		if su:
			f.z_index = 2
			# cosa fa e quando si gioca
			var q := Dati.quando(str(mano[i]))
			if q != "":
				var tw := 420.0
				var tx := clampf(px - tw / 2.0, x + 6, x + w - tw - 6)
				var ty := py - 118
				var r := _riq(radice, tx, ty, tw, 108, Color(0.14, 0.09, 0.06, 0.96), BANANA, 2, 10)
				r.z_index = 3
				var l1 := _et(radice, str(Dati.CARTE[mano[i]]["n"]), 20, BANANA, tx + 10, ty + 4, tw - 20, font_t)
				l1.z_index = 3
				var l2 := _et(radice, "Quando: " + q, 16, CREMA, tx + 10, ty + 32, tw - 20, font_m, false, true, 72)
				l2.z_index = 3

## la striscia in basso: la domanda (o chi stiamo aspettando), i pulsanti, i soldi
func _basso(P: Dictionary, d: Dictionary, x: float, y: float, w: float, h: float) -> void:
	_riq(radice, x, y, w, h, Color(0.14, 0.09, 0.06), BANANA.darkened(0.45), 2, 0)
	var me := io()
	var soldi_w := 0.0
	if me >= 0 and motore.fase < 10:
		var s := motore.segreto(me)
		soldi_w = 200.0
		_et(radice, "Tasca: %d mil.\nSvizzera: %d mil." % [Dati.somma(s["soldi"]), Dati.somma(s["conto"])], 18, BANANA, x + w - soldi_w, y + 18, soldi_w - 10, font_m, false, true, 60)
	var aw := w - soldi_w - 20
	if d.is_empty():
		var att := []
		for g in motore.n():
			if not motore.domande_di(g).is_empty():
				att.append(motore.nome(g))
		var tw := aw * 0.55
		_et(radice, "In attesa di: " + (", ".join(att) if not att.is_empty() else "..."), 20, CREMA, x + 12, y + 10, tw, font_m, false, true, h - 20)
		if not ultimi_dadi.is_empty():
			var dx := x + 20 + tw
			_et(radice, "Dadi %s%s" % [dadi_cosa, (" di " + motore.nome(dadi_chi)) if dadi_chi >= 0 else ""], 16, BANANA, dx, y + 6, aw - tw - 10, font_m)
			for v in ultimi_dadi:
				if dx > x + aw - 46:
					break
				_dado(dx, y + 36, 46, int(v))
				dx += 52
		return
	# la domanda: testo a sinistra, pulsanti a destra
	var tw2 := aw * 0.36
	_et(radice, str(d.get("t", "")), 19, BANANA, x + 12, y + 8, tw2, font_m, false, true, h - 14)
	var bx := x + 22 + tw2
	var bw_tot := aw - tw2 - 14
	if _serve_tavoletta(d):
		_et(radice, "Scegli nel pannello qui sopra.", 18, CREMA, bx, y + 36, bw_tot, font_m)
		return
	if d["tipo"] == "dest":
		_ui_dest(d, bx, y + 6, bw_tot, h - 12)
		return
	var o: Array = d.get("opz", [])
	var mappa := bool(d.get("mappa", false))
	if mappa and o.size() > 6:
		_et(radice, "Tocca un'area evidenziata sulla mappa.", 19, CREMA, bx, y + 14, bw_tot, font_m)
		# resta solo l'eventuale «no»
		var no := o.filter(func(z): return not Dati.AREE.has(str(z.get("area", z["v"]))))
		var xx := bx
		for z in no:
			var v = z["v"]
			_btn(radice, str(z["t"]), 17, xx, y + 50, 240, 44, func(): rispondi(v))
			xx += 250
		return
	var nb := o.size()
	var righe := 1 if nb * 150 <= bw_tot else 2
	var per_riga := ceili(nb / float(righe))
	var bh := (h - 12 - (righe - 1) * 6) / righe
	var bw := (bw_tot - (per_riga - 1) * 8) / per_riga
	for i in nb:
		var z: Dictionary = o[i]
		var v = z["v"]
		_btn(radice, str(z["t"]), 18 if bw > 170 else 15, bx + (i % per_riga) * (bw + 8), y + 6 + (i / per_riga) * (bh + 6), bw, bh, func(): rispondi(v))

## il pannello sopra la mappa per le scelte con le carte, i voti, il bilancio e la banca
func _tavoletta(d: Dictionary, x: float, y: float, w: float, h: float) -> void:
	_riq(radice, x, y, w, h, Color(0.16, 0.1, 0.06, 0.95), BANANA.darkened(0.3), 3, 12)
	var x0 := x + 14
	var y0 := y + 12
	var w0 := w - 28
	var h0 := h - 24
	match d["tipo"]:
		"voto", "elezione", "bilancio", "sfiducia":
			if d.has("fonti"):
				_ui_voto(d, x0, y0, w0, h0)
			else:
				_ui_bilancio(d, x0, y0, w0, h0)
		"banca":
			_ui_banca(d, x0, y0, w0, h0)
		_:
			_ui_opzioni(d, x0, y0, w0, h0)

func _dado(x: float, y: float, s: float, v: int) -> void:
	_riq(radice, x, y, s, s, Color(0.97, 0.95, 0.9) if v != 6 else Color(0.85, 0.15, 0.1), INCH, 2, 8)
	_et(radice, str(v), int(s * 0.62), INCH if v != 6 else CREMA, x, y + s * 0.08, s, font_t, true)

## il riquadro in alto sulla mappa che racconta quello che sta succedendo, una cosa alla volta
func _cronaca_box() -> void:
	if cronaca.is_empty() or effetti.sfilata_attiva:
		return
	var c: Dictionary = cronaca[0]
	var z := rett_mappa
	var bw := minf(z.size.x - 40, 900.0)
	var bx := z.position.x + (z.size.x - bw) / 2.0
	var by := z.position.y + 12
	var tit: String = c["tit"]
	var col := INCH
	var bordo := LEGNO2
	match str(c["tipo"]):
		"morte", "attentato":
			bordo = ROSSO
		"golpe", "fuoco":
			bordo = Color(0.85, 0.4, 0.1)
		"presidente", "annuncio":
			bordo = BANANA.darkened(0.2)
		"voto", "bilancio":
			bordo = Color(0.25, 0.4, 0.65)
		"ufficio":
			bordo = VERDE
	var px := 22 if tit == "" else 20
	var righe := ceili(font_b.get_string_size(str(c["txt"]), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / (bw - 40))
	var bh := (54.0 if tit != "" else 14.0) + maxi(1, righe) * px * 1.35 + 10
	_riq(radice, bx, by, bw, bh, Color(0.97, 0.95, 0.88, 0.97), bordo, 4, 8)
	var yy := by + 8
	if tit != "":
		_et(radice, tit, 32, ROSSO, bx + 14, yy, bw - 28, font_t, true)
		yy += 46
	_et(radice, str(c["txt"]), px, col, bx + 16, yy, bw - 32, font_b, true, true, bh - (yy - by) - 6)
	if cronaca.size() > 1:
		_et(radice, "+%d" % (cronaca.size() - 1), 15, LEGNO2, bx + bw - 44, by + bh - 24, 36, font_m)

func _diario_box() -> void:
	var z := rett_mappa
	var bw := minf(z.size.x - 40, 760.0)
	var bx := z.position.x + z.size.x - bw - 16
	var bh := z.size.y - 150
	var by := z.position.y + 136
	_riq(radice, bx, by, bw, bh, Color(0.12, 0.08, 0.05, 0.94), BANANA.darkened(0.4), 2, 10)
	_et(radice, "Diario", 22, BANANA, bx + 14, by + 6, 200, font_t)
	var righe := int((bh - 50) / 24.0)
	var dy := by + 40
	for r in diario.slice(maxi(0, diario.size() - righe)):
		_et(radice, r[0], 16, CREMA, bx + 14, dy, bw - 28, font_m)
		dy += 24

func _ui_opzioni(d: Dictionary, x: float, y: float, w: float, h: float) -> void:
	var o: Array = d.get("opz", [])
	if d.has("img") and img(str(d["img"])) != null:
		# la carta di cui si parla (es. l'incarico da assegnare), a sinistra
		var ch0 := h - 24
		_fig(radice, str(d["img"]), x, y, ch0 * 0.65, ch0)
		x += ch0 * 0.65 + 12
		w -= ch0 * 0.65 + 12
	var carte := o.filter(func(z): return z.has("img"))
	var altre := o.filter(func(z): return not z.has("img"))
	var hb := 50.0
	var hc: float = h - 24 - (hb + 6 if not altre.is_empty() else 0)
	if not carte.is_empty():
		var cw := minf(hc * 0.65, (w - 10) / carte.size() - 8)
		var ch := cw / 0.65
		var xx := x
		for z in carte:
			var v = z["v"]
			_carta(radice, str(z["img"]), xx, y, cw, ch, func(): rispondi(v))
			if _etichetta_utile(z):
				_et(radice, str(z["t"]), 14, CREMA, xx - 4, y + ch, cw + 8, font_m, true)
			xx += cw + 8
		y += ch + 22
	if not altre.is_empty():
		var nb := altre.size()
		var per_riga := mini(nb, maxi(1, int(w / 200.0)))
		var righe := ceili(nb / float(per_riga))
		var bh := minf(hb, (h - (y - (y)) - 24) / righe) if carte.is_empty() else hb
		if carte.is_empty():
			bh = minf(hb, (h - 24) / righe - 6)
		var bw := (w - (per_riga - 1) * 8) / per_riga
		for i in nb:
			var z: Dictionary = altre[i]
			var v = z["v"]
			_btn(radice, str(z["t"]), 18 if bw > 180 else 15, x + (i % per_riga) * (bw + 8), y + (i / per_riga) * (bh + 6), bw, bh, func(): rispondi(v))

## sotto una carta il testo serve solo se dice qualcosa che sulla carta non c'è (costo, ambasciata, ...)
func _etichetta_utile(z: Dictionary) -> bool:
	var t := str(z["t"])
	var im := str(z["img"])
	var gia_scritto := im.begins_with("carte/") or (im.begins_with("luoghi/") and im != "luoghi/esilio")
	return not gia_scritto or t.contains("(") or t.contains(":") or t.begins_with("Squadra")

func _ui_voto(d: Dictionary, x: float, y: float, w: float, h: float) -> void:
	var fonti: Array = d["fonti"]
	var ev: Array = d.get("eventi", [])
	var tutte := fonti + ev
	var o: Array = d["opz"]
	# pulsanti delle opzioni: almeno 190 pixel l'uno, su più righe se servono
	var per_riga := maxi(1, mini(o.size(), int((w - 170) / 168.0)))
	var righe := ceili(o.size() / float(per_riga))
	var hb := 42.0
	var hc := h - righe * (hb + 6) - 34
	var cw := minf(hc * 0.65, (w - 10) / maxf(1, tutte.size()) - 8)
	var ch := cw / 0.65
	var xx := x
	var tot := 0
	for f in fonti:
		var v: String = f["v"]
		var sc: bool = scelte_voto["f"].has(v)
		if sc:
			tot += int(f["voti"])
		_carta(radice, str(f["img"]), xx, y, cw, ch, func():
			if scelte_voto["f"].has(v):
				scelte_voto["f"].erase(v)
			else:
				scelte_voto["f"].append(v)
			sporco = true, sc)
		_et(radice, "%d voti" % int(f["voti"]), 15, BANANA if sc else CREMA, xx, y + ch + 2, cw, font_m, true)
		xx += cw + 8
	for e in ev:
		var v: String = e["v"]
		var sc: bool = scelte_voto["e"] == v
		_carta(radice, str(e["img"]), xx, y, cw, ch, func():
			scelte_voto["e"] = "" if scelte_voto["e"] == v else v
			sporco = true, sc)
		xx += cw + 8
	_et(radice, "Scelti: %d voti" % tot, 18, BANANA, x + w - 170, y + 4, 170, font_m)
	var by := y + ch + 26
	var bw := (w - 170 - (per_riga - 1) * 8) / per_riga
	var totali: Dictionary = d.get("tot", {})
	var attivo: bool = not scelte_voto["f"].is_empty()
	for i in o.size():
		var z: Dictionary = o[i]
		var v := str(z["v"])
		_btn(radice, "%s (%d)" % [z["t"], int(totali.get(v, 0))], 17, x + (i % per_riga) * (bw + 8), by + (i / per_riga) * (hb + 6), bw, hb, func():
			rispondi({"o": v, "f": scelte_voto["f"], "e": scelte_voto["e"]}), attivo, ROSSO if attivo else LEGNO2)
	_btn(radice, "Mi astengo", 17, x + w - 160, by, 160, hb, func(): rispondi({"o": "", "f": [], "e": scelte_voto["e"]}))

func _ui_bilancio(d: Dictionary, x: float, y: float, w: float, h: float) -> void:
	var g := io()
	var altri: Array = d["altri"]
	var tasca: Array = motore.G[g]["soldi"]
	var conta := [0, 0, 0, 0]
	for b in tasca:
		conta[int(b)] += 1
	_et(radice, "In tasca: %d da 1, %d da 2, %d da 3 = %d milioni" % [conta[1], conta[2], conta[3], Dati.somma(tasca)], 18, CREMA, x, y, w, font_m)
	var rh := minf(46.0, (h - 90) / maxf(1, altri.size()))
	var yy := y + 28
	var tot := 0
	for a in altri:
		var q := int(bilancio_prop.get(a, 0))
		tot += q
		_et(radice, motore.nome(a), 19, CREMA, x, yy + 8, w * 0.42, font_m)
		_btn(radice, "-", 22, x + w * 0.44, yy, 52, rh - 4, func():
			bilancio_prop[a] = maxi(0, int(bilancio_prop.get(a, 0)) - 1)
			sporco = true, q > 0)
		_et(radice, "%d" % q, 24, BANANA, x + w * 0.44 + 56, yy + 4, 60, font_t, true)
		_btn(radice, "+", 22, x + w * 0.44 + 120, yy, 52, rh - 4, func():
			bilancio_prop[a] = int(bilancio_prop.get(a, 0)) + 1
			sporco = true)
		yy += rh
	var importi := []
	for a in bilancio_prop:
		if int(bilancio_prop[a]) > 0:
			importi.append(int(bilancio_prop[a]))
	var ok := Motore.pagabile(tasca, importi)
	_et(radice, "Totale promesso: %d - per te: %d" % [tot, Dati.somma(tasca) - tot] + ("" if ok else "  (impossibile senza resto)"), 17, CREMA if ok else Color(1, 0.5, 0.4), x, h + y - 58, w * 0.6, font_m)
	_btn(radice, "Proponi il Bilancio", 20, x + w - 300, h + y - 64, 300, 56, func():
		var r := {}
		for a in bilancio_prop:
			if int(bilancio_prop[a]) > 0:
				r[str(a)] = int(bilancio_prop[a])
		rispondi(r), ok, ROSSO)

func _ui_banca(d: Dictionary, x: float, y: float, w: float, h: float) -> void:
	var s: Array = d.get("soldi", [])
	var c: Array = d.get("conto", [])
	_et(radice, "Tocca le banconote da depositare (selezionate: %d milioni). Nel conto: %d milioni." % [Dati.somma(banca_sel), Dati.somma(c)], 17, CREMA, x, y, w, font_m)
	var bw := minf(150.0, (w - 10) / maxf(1, s.size()) - 6)
	var bh := bw * 0.5
	var xx := x
	var yy := y + 28
	var usati := banca_sel.duplicate()
	for i in s.size():
		var v := int(s[i])
		var sc := usati.has(v)
		if sc:
			usati.erase(v)
		var idx := i
		_carta(radice, "soldi/%d" % v, xx, yy, bw, bh, func():
			# seleziona o deseleziona una banconota di quel valore
			var quante_sel := banca_sel.count(v)
			var quante_tasca := 0
			for k in range(idx + 1):
				if int(s[k]) == v:
					quante_tasca += 1
			if quante_sel >= quante_tasca:
				banca_sel.erase(v)
			else:
				banca_sel.append(v)
			sporco = true, sc)
		xx += bw + 6
		if xx + bw > x + w:
			xx = x
			yy += bh + 6
	var by := y + h - 64
	_btn(radice, "Deposita le selezionate", 18, x, by, 300, 56, func(): rispondi({"dep": banca_sel, "prel": 0}), not banca_sel.is_empty(), VERDE)
	_btn(radice, "Non deposito", 18, x + 310, by, 200, 56, func(): rispondi({"dep": [], "prel": 0}))
	if Dati.somma(c) > 0:
		_btn(radice, "Preleva 1", 18, x + 520, by, 150, 56, func(): rispondi({"dep": [], "prel": 1}))
		_btn(radice, "Preleva 3", 18, x + 680, by, 150, 56, func(): rispondi({"dep": [], "prel": 3}))

func _ui_dest(d: Dictionary, x: float, y: float, w: float, h: float) -> void:
	# niente contatori: partono tutte le unità; si tocca l'area di arrivo sulla mappa (frecce rosse)
	var conta: Dictionary = d.get("unita", {})
	var xx := x
	for t in conta:
		_fig(radice, "pedine/" + t, xx, y + 10, 56, 56)
		if int(conta[t]) > 1:
			_et(radice, "x%d" % int(conta[t]), 18, BANANA, xx + 40, y + 50, 40, font_m)
		xx += 66
		if xx > x + w * 0.4:
			break
	_et(radice, "Tocca sulla mappa l'area di arrivo: è illuminata, con la freccia rossa che parte dalle tue unità.", 18, CREMA, xx + 10, y + 6, x + w - xx - 230, font_m, false, true, h - 12)
	var no: Array = d["opz"].filter(func(z): return not Dati.AREE.has(str(z["v"])))
	var bx := x + w - 210
	for z in no:
		var a := str(z["v"])
		_btn(radice, z["t"], 16, bx, y + h - 46, 200, 42, func(): rispondi({"a": a, "n": d.get("unita", {})}))
		bx -= 210

func _tutor(x: float, y: float, w: float, h: float) -> void:
	var bw := minf(w - 60, 760.0)
	var bh := 230.0
	var bx := x + (w - bw) / 2.0
	var by := y + h - bh - 14
	_riq(radice, bx, by, bw, bh, Color(0.98, 0.96, 0.86), VERDE, 4, 12)
	_et(radice, "Il consigliere", 24, VERDE, bx + 16, by + 8, bw - 32, font_t)
	_et(radice, tutor_testo, 20, INCH, bx + 16, by + 44, bw - 32, font_b, false, true, bh - 110)
	_btn(radice, "Ho capito", 20, bx + bw - 200, by + bh - 62, 184, 50, func():
		tutor_testo = ""
		sporco = true
		_controlla_tutor(), true, VERDE)
	_btn(radice, "Basta consigli", 18, bx + 16, by + bh - 62, 200, 50, func():
		tutor_testo = ""
		tutorial = false
		sporco = true)

func _controlla_tutor() -> void:
	if not tutorial or motore == null or tutor_testo != "":
		return
	# nei primi due round il consigliere spiega ogni fase
	var k := "r%d_f%d" % [mini(motore.round_n, 3), motore.fase]
	if motore.round_n <= 2 and not tutor_visti.has(k) and Regole.TUTOR_FASI.has(motore.fase):
		tutor_visti[k] = true
		tutor_testo = Regole.TUTOR_FASI[motore.fase]
		sporco = true
		return
	var fg := motore.fase_golpe
	if fg >= 0 and Regole.TUTOR_GOLPE.has(fg) and not tutor_visti.has("golpe%d" % fg):
		tutor_visti["golpe%d" % fg] = true
		tutor_testo = Regole.TUTOR_GOLPE[fg]
		sporco = true
		return
	if fg == 3 and not tutor_visti.has("golpe2"):
		tutor_visti["golpe2"] = true
		tutor_testo = Regole.TUTOR_GOLPE[2]
		sporco = true
		return
	var d := domanda_attiva()
	if not d.is_empty():
		var t: String = d["tipo"]
		if not tutor_visti.has("d" + t) and Regole.TUTOR_DOMANDE.has(t):
			tutor_visti["d" + t] = true
			tutor_testo = Regole.TUTOR_DOMANDE[t]
			sporco = true

# ================================================================== REGOLE
func _regole(W: float, H: float) -> void:
	var p: Array = Regole.PAGINE[pagina]
	var bw := minf(W - 80, 1300.0)
	var bx := (W - bw) / 2.0
	_riq(radice, bx, 30, bw, H - 150, CARTA, LEGNO2, 4, 14)
	_titolo(radice, p[0], 44, bx, 50, bw)
	var px := clampi(int(H / 34.0), 20, 32)
	_et(radice, p[1], px, INCH, bx + 50, 130, bw - 100, font_b, false, true, H - 300)
	_et(radice, "Pagina %d di %d" % [pagina + 1, Regole.PAGINE.size()], 20, CREMA, 0, H - 112, W, font_m, true)
	_btn(radice, "Indietro", 24, bx, H - 90, 220, 70, func():
		pagina = maxi(0, pagina - 1)
		ridisegna(), pagina > 0)
	_btn(radice, "Chiudi", 24, (W - 220) / 2.0, H - 90, 220, 70, func():
		schermo = torna_a
		ridisegna(), true, ROSSO)
	_btn(radice, "Avanti", 24, bx + bw - 220, H - 90, 220, 70, func():
		pagina = mini(Regole.PAGINE.size() - 1, pagina + 1)
		ridisegna(), pagina < Regole.PAGINE.size() - 1)

# ================================================================== FINE
func _finita(cl: Array) -> void:
	classifica = cl
	_cancella_salvataggio()
	schermo = "fine"
	rete.suono("fine")
	sporco = true

func _fine(W: float, H: float) -> void:
	if not replay.is_empty():
		var mappa: Control = m3d if tre_d else m2d
		radice.add_child(mappa)
		mappa.position = Vector2(0, 70)
		mappa.size = Vector2(W, H - 70)
		mappa.aggiorna(replay["P"])
		mappa.evidenzia([])
		_et(radice, "Replay dei Golpe - " + str(replay.get("titolo", "")), 30, BANANA, 20, 14, W - 300, font_t)
		_btn(radice, "Chiudi il replay", 20, W - 260, 10, 240, 50, func():
			replay = {}
			sporco = true)
		return
	_titolo(radice, "Fine della partita", 60, 0, 30, W)
	_et(radice, "Gli aiuti allo sviluppo sono finiti. Conta solo il conto in Svizzera.", 24, CREMA, 0, 120, W, font_b, true)
	var y := 190.0
	var bw := minf(W - 200, 900.0)
	var bx := (W - bw) / 2.0
	for i in classifica.size():
		var c: Dictionary = classifica[i]
		var rh := 76.0
		_riq(radice, bx, y, bw, rh - 8, BANANA if i == 0 else CARTA, LEGNO2, 3, 10)
		_et(radice, "%d." % (i + 1), 34, INCH, bx + 14, y + 12, 60, font_t)
		_fig(radice, "famiglie/" + c["fam"], bx + 70, y + 4, 60, 60)
		_et(radice, c["nome"], 30, INCH, bx + 140, y + 14, bw * 0.5, font_t)
		_et(radice, "%d milioni in Svizzera" % int(c["conto"]), 26, VERDE, bx + bw * 0.55, y + 18, bw * 0.43, font_m)
		y += rh
	var golpe := motore.storia.filter(func(e): return e["e"] == "inizio").size() if motore else 0
	_btn(radice, "Replay dei Golpe (%d)" % golpe, 24, bx, H - 110, 380, 70, avvia_replay, golpe > 0, VERDE)
	_btn(radice, "Torna al menu", 24, bx + bw - 300, H - 110, 300, 70, func():
		schermo = "menu"
		ridisegna(), true, ROSSO)

## replay continuo di tutti i golpe: le pedine scivolano senza pause, spari e bombe non fermano il movimento
func avvia_replay() -> void:
	if motore == null:
		return
	var ev := motore.storia.duplicate(true)
	if ev.is_empty():
		return
	var gs := []
	for g in motore.n():
		gs.append({"f": motore.G[g]["fam"], "n": motore.nome(g), "u": []})
	replay = {"ev": ev, "i": 0, "t": 0.0, "P": {"un": [], "g": gs, "fg": 0, "pres": -1}, "titolo": ""}
	sporco = true

func _passo_replay(d: float) -> void:
	replay["t"] += d
	if replay["t"] < 0.45:
		return
	replay["t"] = 0.0
	var ev: Array = replay["ev"]
	var P: Dictionary = replay["P"]
	while replay["i"] < ev.size():
		var e: Dictionary = ev[replay["i"]]
		replay["i"] += 1
		match e["e"]:
			"inizio":
				var un := []
				for u in e["unita"]:
					un.append({"id": u["id"], "t": u["t"], "a": u["a"], "c": -1})
				P["un"] = un
				replay["titolo"] = "round %d, guidato da %s" % [int(e["r"]), motore.nome(int(e["leader"]))]
				sporco = true
				return
			"mossa":
				for u in P["un"]:
					if e["id"].has(u["id"]):
						u["a"] = e["a"]
				P["fg"] = e["f"]
				sporco = true
				return
			"nuove":
				var idb: int = 1000 + replay["i"] * 10
				for k in int(e["q"]):
					P["un"].append({"id": idb + k, "t": e["t"], "a": e["a"], "c": int(e["p"])})
				sporco = true
				return
			"perdite":
				P["un"] = P["un"].filter(func(u): return not e["id"].has(u["id"]))
				m2d.lampo(e["a"])
				m3d.lampo(e["a"])
				sporco = true
			"bombarda":
				m2d.bombarda_effetto(e["a"], e.get("arma", "aereo"))
				m3d.bombarda_effetto(e["a"], e.get("arma", "aereo"))
				replay["t"] = -1.2   # il tempo di vedere passare l'aereo, senza fermare il resto
				return
			"esito":
				replay["titolo"] = "vincono i Ribelli!" if e["r"] else "il Presidente resiste!"
				sporco = true
				return
	replay = {}
	sporco = true

# ================================================================== salvataggi
const FILE_SALVA := "user://junta_salvataggio.json"

func _salva() -> void:
	if motore == null or tutorial or ospite:
		return
	var d := {"stato": motore.salva(), "posti": gioc_posti, "codice": rete.codice}
	var s := JSON.stringify(d)
	rete.salva_remoto(s)
	rete.salva("junta_salvataggio", s)
	if not rete.web:
		var f := FileAccess.open(FILE_SALVA, FileAccess.WRITE)
		if f:
			f.store_string(s)

func _cancella_salvataggio() -> void:
	if ospite:
		return
	salvato = {}
	rete.salva_remoto("")
	rete.salva("junta_salvataggio", "")
	if not rete.web and FileAccess.file_exists(FILE_SALVA):
		DirAccess.remove_absolute(FILE_SALVA)

func _carica_locale() -> void:
	var s := ""
	if rete.web:
		s = rete.carica("junta_salvataggio")
	elif FileAccess.file_exists(FILE_SALVA):
		s = FileAccess.get_file_as_string(FILE_SALVA)
	if s != "":
		var d = JSON.parse_string(s)
		if d is Dictionary and d.has("stato"):
			salvato = d

# ================================================================== rete: telefoni
var versione_pubblicata := -1

func _pubblica() -> void:
	versione_pubblicata = versione
	if not rete.web or motore == null or ospite:
		return
	var P := motore.pubblico()
	var seg := {}
	var slot := {}
	for g in gioc_posti.size():
		var gp: Dictionary = gioc_posti[g]
		if gp["tipo"] != "tel":
			continue
		var s := int(gp["slot"])
		if not posti.has(s):
			continue
		var x := motore.segreto(g)
		x["dom"] = motore.domande_di(g)
		seg[str(g)] = Dati.vela(JSON.stringify(x), str(posti[s]["uid"]) + ":" + rete.codice)
		slot[str(g)] = s
	var ult := []
	for r in diario.slice(maxi(0, diario.size() - 8)):
		ult.append(r[0])
	var st := {"v": versione, "fase": "gioco", "P": P, "seg": seg, "slot": slot, "log": ult, "fine": classifica if schermo == "fine" else []}
	if _ci_sono_ospiti():
		# per chi gioca da casa: il tavolo intero (senza i segreti), chi sta pensando e gli ultimi eventi da rigiocare
		var pend := {}
		for g in motore.n():
			var l := []
			for x in motore.domande_di(g):
				l.append({"tipo": x.get("tipo", ""), "uff": x.get("uff", "")})
			if not l.is_empty():
				pend[str(g)] = l
		var gp := []
		for x in gioc_posti:
			gp.append({"tipo": x["tipo"], "slot": x.get("slot", -1), "nome": x.get("nome", "")})
		st["F"] = JSON.from_native(motore.foto())
		st["E"] = eventi_host
		st["pend"] = pend
		st["gp"] = gp
	rete.stato(st)

func _evento(e: Dictionary) -> void:
	match e.get("e", ""):
		"pronto":
			var s := str(e.get("salvato", ""))
			if s != "":
				var d = JSON.parse_string(s)
				if d is Dictionary and d.has("stato"):
					salvato = d
			if schermo == "menu":
				sporco = true
		"stanza":
			if schermo == "sala":
				_pubblica_sala()
			sporco = true
		"posto":
			var s := int(e.get("s", -1))
			if s < 0 or str(e.get("uid", "")) == "":
				return
			posti[s] = {"uid": str(e["uid"]), "nome": str(e.get("nome", "?")).substr(0, 14), "casa": bool(e.get("casa", false))}
			if schermo == "sala":
				totale = maxi(totale, _umani())
				_pubblica_sala()
				rete.suono("tocca")
				sporco = true
				if par.has("parti") and posti.size() >= int(par["parti"]):
					par.erase("parti")
					inizia_partita.call_deferred()
			elif motore != null:
				# un telefono rientra nella partita ripresa
				for g in gioc_posti.size():
					if gioc_posti[g]["tipo"] == "tel" and str(gioc_posti[g].get("uid", "")) == str(e["uid"]):
						gioc_posti[g]["slot"] = s
				versione += 1
		"via":
			posti.erase(int(e.get("s", -1)))
			if schermo == "sala":
				_pubblica_sala()
				sporco = true
		"atto":
			_atto(int(e.get("s", -1)), str(e.get("k", "")), str(e.get("v", "")))
		"seduto":
			ospite_slot = int(e.get("slot", -1))
			ospite_stato = "seduto"
			rete.salva("junta_nome", ospite_nome)
			sporco = true
		"errore_stanza":
			ospite_stato = "errore:" + str(e.get("msg", ""))
			sporco = true
		"cacciato":
			if ospite:
				ospite_stato = "errore:Chi ospita ti ha tolto dal tavolo."
				ospite_slot = -1
				schermo = "entra"
				sporco = true
		"gioco":
			if ospite:
				_gioco_ospite(str(e.get("d", "")))

## i numeri che arrivano dal telefono sono float (JSON): quelli interi tornano int
func _normalizza(v):
	if v is float and v == floor(v):
		return int(v)
	if v is Array:
		var r := []
		for x in v:
			r.append(_normalizza(x))
		return r
	if v is Dictionary:
		var r := {}
		for k in v:
			r[k] = _normalizza(v[k])
		return r
	return v

func _g_di_slot(slot: int) -> int:
	for g in gioc_posti.size():
		if gioc_posti[g]["tipo"] == "tel" and int(gioc_posti[g]["slot"]) == slot:
			return g
	return -1

## il selfie fatto col telefono: diventa il ritratto di chi non ha (ancora) un ruolo
func _selfie(slot: int, v: String) -> void:
	var d = JSON.parse_string(Dati.svela(v, str(posti[slot]["uid"]) + ":" + rete.codice))
	if not (d is Dictionary):
		return
	var f := str(d.get("f", ""))
	var i := f.find("base64,")
	if i < 0:
		return
	var im := Image.new()
	if im.load_jpg_from_buffer(Marshalls.base64_to_raw(f.substr(i + 7))) != OK:
		return
	_metti_selfie(slot, im)
	# con la chiave di Google il selfie si rifà nello stile dei personaggi del gioco
	if chiave_google != "":
		_selfie_a_tema(slot, f.substr(i + 7))

## ritaglia il selfie in un cerchio (bordo morbido) e lo usa come ritratto
func _metti_selfie(slot: int, im: Image) -> void:
	im.convert(Image.FORMAT_RGBA8)
	var lato := mini(im.get_width(), im.get_height())
	im = im.get_region(Rect2i((im.get_width() - lato) / 2, (im.get_height() - lato) / 2, lato, lato))
	if lato != 256:
		im.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	selfie_quadro[slot] = im.duplicate()
	var c := Vector2(127.5, 127.5)
	for y in 256:
		for x in 256:
			var d := Vector2(x, y).distance_to(c)
			if d > 126.0:
				im.set_pixel(x, y, Color(0, 0, 0, 0))
			elif d > 118.0:
				im.set_pixel(x, y, Color(0.98, 0.83, 0.2))
	var t := ImageTexture.create_from_image(im)
	tex["selfie:%d" % slot] = t
	effetti.tex["selfie:%d" % slot] = t
	selfie_img[slot] = im
	_selfie_bandiere()
	sporco = true

var selfie_img := {}   # slot -> Image (nel cerchio)
var selfie_quadro := {}   # slot -> Image quadrata (per le bandiere)

## i selfie sulle bandierine 3D delle famiglie
func _selfie_bandiere() -> void:
	if motore == null or m3d == null:
		return
	for g in mini(gioc_posti.size(), motore.n()):
		var sl := int(gioc_posti[g].get("slot", -1))
		if selfie_img.has(sl):
			m3d.imposta_selfie(str(motore.G[g]["fam"]), selfie_quadro.get(sl, selfie_img[sl]))

# ------------------------------------------------------------------ selfie a tema con l'API di Google (Gemini, immagini)
var chiave_google := ""
const FILE_CHIAVE := "user://junta_chiave.cfg"
const PROMPT_SELFIE := "Turn this selfie into a caricature portrait in the style of a satirical 1970s banana republic board game: 3D painted clay figurine look with a big head, exaggerated but recognizable features (keep the same face, hair, glasses and expression), the person dressed as a corrupt politician of a banana republic, warm saturated colors, soft studio light, plain warm beige background. Head and shoulders, centered, square."

func _carica_chiave() -> void:
	var cf := ConfigFile.new()
	if cf.load(FILE_CHIAVE) == OK:
		chiave_google = str(cf.get_value("google", "chiave", ""))

func _salva_chiave(k: String) -> void:
	chiave_google = k.strip_edges()
	var cf := ConfigFile.new()
	cf.set_value("google", "chiave", chiave_google)
	cf.save(FILE_CHIAVE)

func _selfie_a_tema(slot: int, b64: String) -> void:
	var h := HTTPRequest.new()
	add_child(h)
	var corpo := {"contents": [{"parts": [{"text": PROMPT_SELFIE}, {"inline_data": {"mime_type": "image/jpeg", "data": b64}}]}],
		"generationConfig": {"responseModalities": ["IMAGE"]}}
	h.request_completed.connect(func(esito, codice, _intest, dati):
		h.queue_free()
		if esito != HTTPRequest.RESULT_SUCCESS or codice != 200:
			_racconta("", "Il selfie a tema non è riuscito (risposta %d): resta la foto." % codice, "")
			return
		var r = JSON.parse_string(dati.get_string_from_utf8())
		if not (r is Dictionary):
			return
		for cand in r.get("candidates", []):
			for parte in cand.get("content", {}).get("parts", []):
				var dd = parte.get("inlineData", parte.get("inline_data", null))
				if dd is Dictionary and dd.has("data"):
					var raw := Marshalls.base64_to_raw(str(dd["data"]))
					var im := Image.new()
					var ok := im.load_png_from_buffer(raw)
					if ok != OK:
						ok = im.load_jpg_from_buffer(raw)
					if ok == OK:
						_metti_selfie(slot, im)
					return)
	var url := "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-image:generateContent?key=" + chiave_google.uri_encode()
	h.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(corpo))

func _atto(slot: int, k: String, v: String) -> void:
	if not posti.has(slot):
		return
	if k == "via" and schermo == "sala":
		inizia_partita()
		return
	if k == "foto":
		_selfie(slot, v)
		return
	if motore == null:
		return
	var g := _g_di_slot(slot)
	if g < 0:
		return
	var d = JSON.parse_string(Dati.svela(v, str(posti[slot]["uid"]) + ":" + rete.codice))
	if not (d is Dictionary):
		return
	if k == "r":
		var id := int(d.get("q", -1))
		if motore.aperte.has(id) and int(motore.aperte[id]["g"]) == g:
			motore.rispondi(id, _normalizza(d.get("v")))
			rete.suono("carta")
	elif k == "dona":
		motore.regala(g, int(d.get("a", -1)), int(d.get("q", 0)))
	versione += 1


# ================================================================== partita online da casa
func _ci_sono_ospiti() -> bool:
	for k in posti:
		if posti[k].get("casa", false):
			return true
	return false

## chi ospita: ogni evento del tavolo finisce in una piccola coda che chi gioca da casa rigioca uguale
func _registra_eventi() -> void:
	eventi_host = []
	for sg in motore.get_signal_list():
		var nome: String = sg["name"]
		if not SEGNALI_EV.has(nome):
			continue
		var n: int = sg["args"].size()
		var f: Callable
		match n:
			0: f = func(): _rec(nome, [])
			1: f = func(a): _rec(nome, [a])
			2: f = func(a, b): _rec(nome, [a, b])
			3: f = func(a, b, c): _rec(nome, [a, b, c])
			4: f = func(a, b, c, d): _rec(nome, [a, b, c, d])
			5: f = func(a, b, c, d, e): _rec(nome, [a, b, c, d, e])
			6: f = func(a, b, c, d, e, f6): _rec(nome, [a, b, c, d, e, f6])
			7: f = func(a, b, c, d, e, f6, g7): _rec(nome, [a, b, c, d, e, f6, g7])
			_: continue
		motore.connect(nome, f)

func _rec(nome: String, args: Array) -> void:
	seq_ev += 1
	eventi_host.append({"n": seq_ev, "s": nome, "a": JSON.from_native(args)})
	if eventi_host.size() > 24:
		eventi_host.pop_front()
	versione += 1

## lo schermo per entrare nella partita di un altro
func _entra(W: float, H: float) -> void:
	var m := img("mappa_piccola")
	var sf := TextureRect.new()
	sf.texture = m
	sf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sf.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	sf.modulate = Color(0.4, 0.36, 0.32)
	radice.add_child(sf)
	sf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bw := minf(640.0, W * 0.9)
	var x := (W - bw) / 2.0
	var y := H * 0.08
	_titolo(radice, "Partita online", int(minf(64.0, W / 12.0)), 0, y, W)
	y += minf(64.0, W / 12.0) * 1.4
	_et(radice, "Giochi da casa: vedi il tavolo qui e decidi qui. La partita la tiene aperta chi ospita.", 20, CREMA, x, y, bw, font_b, true, true, 60)
	y += 76
	if ospite_stato == "seduto" or ospite_stato == "attesa":
		_riq(radice, x, y, bw, 70 + 54 * maxi(1, ospite_sala.size()), CREMA, BANANA, 3, 12)
		_et(radice, "Sei al tavolo, stanza " + rete.codice + ". Aspetta che chi ospita inizi la partita.", 22, INCH, x + 16, y + 14, bw - 32, font_b, false, true, 50)
		var yy := y + 64
		for g in ospite_sala:
			_fig(radice, "famiglie/" + str(g.get("f", "sigaro")), x + 16, yy, 46, 46)
			var chi := str(g.get("n", ""))
			if int(g.get("s", -9)) == ospite_slot:
				chi += "  (tu)"
			_et(radice, chi, 22, INCH, x + 72, yy + 8, bw - 90, font_m)
			yy += 54
		return
	if not rete.web:
		_et(radice, "La partita online funziona nel browser (GitHub Pages).", 22, INCH, x, y, bw, font_b, true)
	var le_c := LineEdit.new()
	le_c.placeholder_text = "Codice della stanza (4 lettere)"
	le_c.text = ospite_codice
	le_c.max_length = 4
	le_c.position = Vector2(x, y)
	le_c.size = Vector2(bw, 60)
	le_c.add_theme_font_size_override("font_size", 28)
	le_c.alignment = HORIZONTAL_ALIGNMENT_CENTER
	radice.add_child(le_c)
	y += 74
	var le_n := LineEdit.new()
	le_n.placeholder_text = "Il tuo nome"
	le_n.text = ospite_nome
	le_n.max_length = 14
	le_n.position = Vector2(x, y)
	le_n.size = Vector2(bw, 60)
	le_n.add_theme_font_size_override("font_size", 28)
	le_n.alignment = HORIZONTAL_ALIGNMENT_CENTER
	radice.add_child(le_n)
	y += 80
	if ospite_stato.begins_with("errore:"):
		_et(radice, ospite_stato.substr(7), 22, Color(1, 0.6, 0.5), x, y, bw, font_b, true)
		y += 40
	elif ospite_stato == "entro":
		_et(radice, "Mi collego...", 22, CREMA, x, y, bw, font_b, true)
		y += 40
	var vai := func():
		ospite_codice = le_c.text.strip_edges().to_upper()
		ospite_nome = le_n.text.strip_edges()
		if ospite_codice.length() != 4 or ospite_nome == "":
			ospite_stato = "errore:Scrivi il codice della stanza e il tuo nome."
			ridisegna()
			return
		ospite = true
		ospite_stato = "entro"
		visto_ev = -1
		rete.entra(ospite_codice, ospite_nome)
		ridisegna()
	_btn(radice, "ENTRA AL TAVOLO", 30, x, y, bw, 76, vai, rete.web and ospite_stato != "entro", ROSSO, font_t)
	y += 92
	_btn(radice, "Menu", 22, x, y, 200, 56, func():
		ospite = false
		ospite_stato = ""
		schermo = "menu"
		ridisegna())

## arriva lo stato della stanza: chi è a casa rimette il tavolo come lo vede chi ospita
func _gioco_ospite(testo: String) -> void:
	var d = JSON.parse_string(testo)
	if not (d is Dictionary):
		return
	if str(d.get("fase", "")) == "sala":
		ospite_sala = d.get("g", [])
		if schermo != "tavolo" and ospite_stato == "seduto":
			sporco = true
		return
	if not d.has("F"):
		return
	# il mio posto al tavolo
	var io_g := -1
	var slots: Dictionary = d.get("slot", {})
	for k in slots:
		if int(slots[k]) == ospite_slot:
			io_g = int(k)
	var seg := {}
	if io_g >= 0 and d.get("seg", {}).has(str(io_g)):
		var x = JSON.parse_string(Dati.svela(str(d["seg"][str(io_g)]), rete.uid + ":" + rete.codice))
		if x is Dictionary:
			seg = _normalizza(x)
	var primo := motore == null
	if primo:
		_nuovo_motore()
		schermo = "tavolo"
	ospite_g = io_g
	var foto = JSON.to_native(d["F"])
	if not (foto is Dictionary):
		return
	motore.applica_foto(foto, io_g, seg)
	# i posti: io gioco da questo schermo, gli altri sono «lontani»
	gioc_posti = []
	for x in d.get("gp", []):
		var t := str(x.get("tipo", "ia"))
		if t == "schermo":
			t = "lontano"
		gioc_posti.append({"tipo": t, "slot": int(x.get("slot", -1)), "nome": str(x.get("nome", ""))})
	if io_g >= 0 and io_g < gioc_posti.size():
		gioc_posti[io_g]["tipo"] = "schermo"
	# le domande aperte: le mie vere, degli altri solo «sta pensando»
	motore.aperte = {}
	var mie := []
	for q in seg.get("dom", []):
		if q is Dictionary:
			motore.aperte[int(q["id"])] = q
			mie.append(q)
	var finto := -1
	var pend: Dictionary = d.get("pend", {})
	for k in pend:
		if int(k) == io_g:
			continue
		for q in pend[k]:
			motore.aperte[finto] = {"id": finto, "g": int(k), "tipo": str(q.get("tipo", "")), "uff": str(q.get("uff", ""))}
			finto -= 1
	var prima := domanda_attiva() if not domande_schermo.is_empty() else {}
	var nuove := []
	for q in mie:
		var gia := false
		for v in domande_schermo:
			if int(v["id"]) == int(q["id"]):
				gia = true
		if not gia:
			nuove.append(q)
	domande_schermo = domande_schermo.filter(func(v): return motore.aperte.has(v["id"]))
	domande_schermo.append_array(nuove)
	var ora := domanda_attiva()
	if not ora.is_empty() and (prima.is_empty() or int(prima["id"]) != int(ora["id"])):
		_reset_scelte(ora)
		rete.suono("turno")
		if par.has("autotu"):
			_auto_rispondi(io_g, ora)
	# gli eventi del tavolo (scene, dadi, carte che volano...) rigiocati qui
	var ev: Array = d.get("E", [])
	if visto_ev < 0:
		for e in ev:
			visto_ev = maxi(visto_ev, int(e["n"]))
		visto_ev = maxi(visto_ev, 0)
	else:
		for e in ev:
			if int(e["n"]) <= visto_ev:
				continue
			visto_ev = int(e["n"])
			var a = JSON.to_native(e["a"])
			if a is Array:
				motore.callv("emit_signal", [str(e["s"])] + a)
	motore.cambiato.emit()
	sporco = true

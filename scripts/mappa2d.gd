class_name Mappa2D
extends Control
## Il tabellone in 2D: la mappa italiana con le pedine originali sopra.
## Mouse: trascina = sposta, rotella = zoom. Tocco (iPad): un dito sposta, due dita pizzicano.
## Le pedine scivolano da un'area all'altra (posizione mostrata che insegue quella vera).

signal area_cliccata(a: String)

var tex: Texture2D
var ped := {}
var fam := {}
var zoom := 0.4
var off := Vector2.ZERO
var P := {}
var vis := {}        # id unità -> posizione mostrata (pixel mappa)
var evid: Array = [] # aree selezionabili
var lampi: Array = [] # [area, tempo, colore]
var tocchi := {}
var premuto := Vector2.ZERO
var trascinato := false
var t := 0.0
var font: Font
var adattata := false

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	tex = load("res://assets/img/mappa.webp")
	for k in Dati.PEDINE:
		ped[k] = load("res://assets/img/pedine/%s.webp" % k)
	ped["cannoniera"] = load("res://assets/img/pedine/cannoniera.webp")
	ped["attacco_aereo"] = load("res://assets/img/pedine/attacco_aereo.webp")
	for f in Dati.FAMIGLIE:
		fam[f] = load("res://assets/img/famiglie/%s.webp" % f)
	font = load("res://assets/font/SpecialElite-Regular.ttf")
	resized.connect(adatta)

func adatta() -> void:
	if size.x < 10:
		return
	zoom = min(size.x / Dati.MAPPA_W, size.y / Dati.MAPPA_H)
	off = (size - Vector2(Dati.MAPPA_W, Dati.MAPPA_H) * zoom) / 2.0
	adattata = true
	queue_redraw()

func aggiorna(p: Dictionary) -> void:
	P = p
	if not adattata:
		adatta()
	queue_redraw()

func evidenzia(aree: Array) -> void:
	evid = aree
	queue_redraw()

func lampo(a: String, colore := Color(1, 0.4, 0.1)) -> void:
	lampi.append([a, 0.0, colore])

func _process(d: float) -> void:
	t += d
	var muove := false
	for id in vis.keys():
		var dest: Vector2 = _bersagli.get(id, vis[id])
		var v: Vector2 = vis[id]
		if v.distance_to(dest) > 1.0:
			vis[id] = v.lerp(dest, min(1.0, d * 3.5))
			muove = true
	for l in lampi:
		l[1] += d
	lampi = lampi.filter(func(l): return l[1] < 1.2)
	if muove or not lampi.is_empty() or not evid.is_empty():
		queue_redraw()

var _bersagli := {}

## dove stanno le pedine di ogni area: raggruppate per chi le comanda e per tipo
func disposizione() -> Array:
	var gruppi := {}   # area -> {chiave: [ids]}
	for u in P.get("un", []):
		var a: String = u["a"]
		if a == "":
			continue
		if not gruppi.has(a):
			gruppi[a] = {}
		var k := "%d|%s" % [int(u["c"]), u["t"]]
		if not gruppi[a].has(k):
			gruppi[a][k] = []
		gruppi[a][k].append(int(u["id"]))
	var r := []   # [pos, tipo, capo, ids]
	for a in gruppi:
		var base := Vector2(Dati.AREE[a]["p"][0], Dati.AREE[a]["p"][1])
		var ks: Array = gruppi[a].keys()
		ks.sort()
		var nn := ks.size()
		var per_riga := mini(nn, 4)
		for i in nn:
			var riga := i / 4
			var col := i % 4
			var nr := mini(per_riga, nn - riga * 4)
			var p := base + Vector2((col - (nr - 1) / 2.0) * 150.0, -30.0 + riga * 150.0)
			var k: String = ks[i]
			var pz := k.split("|")
			r.append([p, pz[1], int(pz[0]), gruppi[a][k]])
	return r

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.16, 0.1, 0.07))
	draw_set_transform(off, 0.0, Vector2(zoom, zoom))
	draw_texture_rect(tex, Rect2(0, 0, Dati.MAPPA_W, Dati.MAPPA_H), false)
	if P.is_empty():
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	_segnalini()
	# aree selezionabili
	for a in evid:
		if not Dati.AREE.has(a):
			continue
		var c := Vector2(Dati.AREE[a]["p"][0], Dati.AREE[a]["p"][1]) + Vector2(0, 40)
		var k := 0.5 + 0.5 * sin(t * 5.0)
		draw_arc(c, 120.0 + k * 14.0, 0, TAU, 48, Color(1.0, 0.85, 0.2, 0.9), 10.0)
		draw_circle(c, 120.0, Color(1.0, 0.85, 0.2, 0.12 + 0.1 * k))
	# lampi (spari, bombe)
	for l in lampi:
		if not Dati.AREE.has(l[0]):
			continue
		var c := Vector2(Dati.AREE[l[0]]["p"][0], Dati.AREE[l[0]]["p"][1]) + Vector2(0, 40)
		var k: float = l[1] / 1.2
		var col: Color = l[2]
		col.a = 0.75 * (1.0 - k)
		draw_circle(c, 60.0 + k * 170.0, col)
	# pedine
	_bersagli.clear()
	var disp := disposizione()
	var pres: int = P.get("pres", -1)
	for x in disp:
		for id in x[3]:
			_bersagli[id] = x[0]
			if not vis.has(id):
				vis[id] = x[0]
	for id in vis.keys():
		if not _bersagli.has(id):
			vis.erase(id)
	for x in disp:
		var id0: int = x[3][0]
		var p: Vector2 = vis.get(id0, x[0])
		_pedina(p, x[1], int(x[2]), x[3].size(), pres)
	# fuori mappa
	var un: Array = P.get("un", [])
	var golpe: bool = int(P.get("fg", -1)) >= 0
	if golpe:
		var pp := Dati.POSTI_FUORI
		if not P.get("para", false):
			_pedina(Vector2(pp["paracadutisti"][0], pp["paracadutisti"][1]), "paracadutisti", _capo_uff("aviazione"), 1, pres)
		if not P.get("sbarc", false):
			_pedina(Vector2(pp["marines"][0], pp["marines"][1]), "marines", _capo_uff("ammiraglio"), 1, pres)
		_pedina(Vector2(pp["cannoniera"][0], pp["cannoniera"][1]), "cannoniera", _capo_uff("ammiraglio"), 1, pres)
		for i in 3:
			var q: Array = pp["aereo%d" % (i + 1)]
			var col := Color(1, 1, 1, 1.0 if i < int(P.get("aerei", 3)) else 0.25)
			draw_texture_rect(ped["attacco_aereo"], Rect2(Vector2(q[0], q[1]) - Vector2(56, 56), Vector2(112, 112)), false, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _capo_uff(u: String) -> int:
	for i in P.get("g", []).size():
		if P["g"][i]["u"].has(u):
			return i
	if P.get("cug", "") == u:
		return P.get("pres", -1)
	return -1

func _pedina(p: Vector2, tipo: String, capo: int, quante: int, pres: int) -> void:
	var r := 66.0
	var col := Color(0.4, 0.4, 0.4)
	if capo >= 0 and capo < P["g"].size():
		col = Dati.COLORI_FAMIGLIE[P["g"][capo]["f"]]
	draw_circle(p + Vector2(4, 6), r + 6, Color(0, 0, 0, 0.35))
	draw_circle(p, r + 6, col)
	if ped.has(tipo):
		draw_texture_rect(ped[tipo], Rect2(p - Vector2(r, r), Vector2(r * 2, r * 2)), false)
	if quante > 1:
		var b := p + Vector2(r * 0.8, -r * 0.8)
		draw_circle(b, 32, Color(0.1, 0.08, 0.06))
		draw_circle(b, 28, Color(0.98, 0.93, 0.8))
		draw_string(font, b + Vector2(-24, 14), "%d" % quante, HORIZONTAL_ALIGNMENT_CENTER, 48, 40, Color(0.1, 0.08, 0.06))
	if capo >= 0 and capo < P["g"].size():
		var f: String = P["g"][capo]["f"]
		draw_texture_rect(fam[f], Rect2(p + Vector2(-r - 18, r - 40), Vector2(56, 56)), false)

func _segnalini() -> void:
	var f: int = P.get("fase", 0)
	if f >= 1 and f <= 9:
		var q: Array = Dati.TRACCIATO_POLITICO[f - 1]
		_gettone(Vector2(q[0], q[1]) + Vector2(0, 42), Color(0.85, 0.15, 0.1), "")
	var fg: int = P.get("fg", -1)
	if fg >= 0:
		var q: Array = Dati.TRACCIATO_GOLPE[mini(fg, 7)]
		_gettone(Vector2(q[0], q[1]) + Vector2(0, 42), Color(0.1, 0.45, 0.15), "")
	# situazione politica, banca, squadra della morte
	_cartellino(Vector2(1185, 400), "PRETESTO" if P.get("pret", false) else "NESSUN PRETESTO", Color(0.75, 0.1, 0.08) if P.get("pret", false) else Color(0.25, 0.25, 0.25))
	var b: String = P.get("banca", "aperta")
	var tb := {"aperta": "BANCA APERTA", "pranzo": "CHIUSA PER PRANZO", "ferie": "CHIUSA PER FERIE", "festa": "GIORNO DI FESTA"}
	_cartellino(Vector2(661, 400), tb.get(b, b.to_upper()), Color(0.1, 0.45, 0.15) if b == "aperta" else Color(0.75, 0.1, 0.08))
	_cartellino(Vector2(923, 420), "PUÒ SPARARE" if P.get("sq", true) else "BANCA SICURA", Color(0.6, 0.1, 0.08) if P.get("sq", true) else Color(0.1, 0.45, 0.15))

func _gettone(p: Vector2, c: Color, testo: String) -> void:
	draw_circle(p + Vector2(3, 5), 26, Color(0, 0, 0, 0.4))
	draw_circle(p, 26, c)
	draw_arc(p, 26, 0, TAU, 32, Color(1, 1, 1, 0.8), 3.0)

func _cartellino(p: Vector2, testo: String, c: Color) -> void:
	var w := font.get_string_size(testo, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 20
	var r := Rect2(p - Vector2(w / 2.0, 16), Vector2(w, 32))
	draw_rect(r, Color(0.97, 0.95, 0.88))
	draw_rect(r, c, false, 3.0)
	draw_string(font, r.position + Vector2(10, 24), testo, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, c)

# ------------------------------------------------------------------ input
func _a_mappa(p: Vector2) -> Vector2:
	return (p - off) / zoom

func _zoom_in(p: Vector2, k: float) -> void:
	var prima := _a_mappa(p)
	var minimo: float = min(size.x / Dati.MAPPA_W, size.y / Dati.MAPPA_H) * 0.8
	zoom = clamp(zoom * k, minimo, 2.0)
	off = p - prima * zoom
	queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			tocchi[e.index] = e.position
			if tocchi.size() == 1:
				premuto = e.position
				trascinato = false
		else:
			if tocchi.size() == 1 and not trascinato:
				_clic(e.position)
			tocchi.erase(e.index)
		accept_event()
	elif e is InputEventScreenDrag:
		if tocchi.size() >= 2 and tocchi.has(e.index):
			var altro := Vector2.ZERO
			for k in tocchi:
				if k != e.index:
					altro = tocchi[k]
					break
			var prima: Vector2 = tocchi[e.index] - altro
			var dopo: Vector2 = e.position - altro
			if prima.length() > 4.0 and dopo.length() > 4.0:
				_zoom_in((e.position + altro) / 2.0, dopo.length() / prima.length())
			trascinato = true
		else:
			if e.position.distance_to(premuto) > 12.0:
				trascinato = true
			off += e.relative
			queue_redraw()
		tocchi[e.index] = e.position
		accept_event()
	elif e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_zoom_in(e.position, 1.12)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_zoom_in(e.position, 1.0 / 1.12)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				premuto = e.position
				trascinato = false
			elif not trascinato:
				_clic(e.position)
	elif e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		if e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if e.position.distance_to(premuto) > 6.0:
				trascinato = true
			off += e.relative
			queue_redraw()
	elif e is InputEventMagnifyGesture:
		_zoom_in(e.position, e.factor)
	elif e is InputEventPanGesture:
		off -= e.delta * 12.0
		queue_redraw()

func _clic(p: Vector2) -> void:
	var a := Dati.area_vicina(_a_mappa(p), 260.0)
	if a != "":
		area_cliccata.emit(a)

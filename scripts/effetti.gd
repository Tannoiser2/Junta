class_name Effetti
extends Control
## Lo strato «cinematografico» sopra il tavolo: carte degli incarichi che volano dal Presidente ai giocatori,
## banconote (coperte: nessuno vede quanto valgono) che passano di mano, e la sfilata finale del Golpe
## con i personaggi in fila che si dichiarano Ribelli o fedeli al Presidente.

var voli: Array = []        # {tex, da, a, t, dur, rit, dim, giri, arco, banconota}
var sfilata: Array = []     # {g, nome, img, img2, parte, t}
var sfilata_attiva := false
var sfilata_t := 0.0
var sfilata_chiudi := -1.0
var zona := Rect2()         # dove sta la mappa (per la sfilata)
var font_t: Font
var font_m: Font
var tex := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font_t = load("res://assets/font/AlfaSlabOne-Regular.ttf")
	font_m = load("res://assets/font/Oswald.ttf")

func img(n: String) -> Texture2D:
	if not tex.has(n):
		var p := "res://assets/img/%s.webp" % n
		tex[n] = load(p) if ResourceLoader.exists(p) else null
	return tex[n]

## una carta che vola (con un mezzo giro e un arco)
func vola_carta(nome: String, da: Vector2, a: Vector2, rit := 0.0) -> void:
	voli.append({"tex": img(nome), "da": da, "a": a, "t": 0.0, "dur": 1.1, "rit": rit, "dim": Vector2(130, 200), "giri": 1.0, "arco": 160.0})

## banconote coperte che passano di mano, una dopo l'altra
func vola_soldi(quante: int, da: Vector2, a: Vector2) -> void:
	for i in mini(quante, 14):
		var spost := Vector2(randf_range(-20, 20), randf_range(-14, 14))
		voli.append({"tex": null, "da": da + spost, "a": a + spost * 0.5, "t": 0.0, "dur": 0.85, "rit": i * 0.09, "dim": Vector2(96, 48),
			"giri": randf_range(-0.15, 0.15), "arco": 90.0 + randf_range(-30, 30), "banconota": true})

func apri_sfilata(gente: Array) -> void:
	sfilata = gente
	sfilata_attiva = true
	sfilata_t = 0.0
	sfilata_chiudi = -1.0

func dichiara(g: int, parte: String) -> void:
	for x in sfilata:
		if x["g"] == g:
			x["parte"] = parte
			x["t"] = 0.0

func chiudi_sfilata(dopo := 4.0) -> void:
	if sfilata_attiva and sfilata_chiudi < 0:
		sfilata_chiudi = dopo

func _process(d: float) -> void:
	for v in voli:
		v["t"] += d
	voli = voli.filter(func(v): return v["t"] < v["rit"] + v["dur"] + 0.25)
	if sfilata_attiva:
		sfilata_t += d
		for x in sfilata:
			x["t"] += d
		if sfilata_chiudi >= 0:
			sfilata_chiudi -= d
			if sfilata_chiudi < 0:
				sfilata_attiva = false
	if not voli.is_empty() or sfilata_attiva:
		queue_redraw()
	elif get_meta("sporco", true):
		set_meta("sporco", false)
		queue_redraw()

func _draw() -> void:
	set_meta("sporco", true)
	if sfilata_attiva:
		_disegna_sfilata()
	for v in voli:
		var k: float = (v["t"] - v["rit"]) / v["dur"]
		if k < 0.0:
			continue
		k = clampf(k, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		var p: Vector2 = v["da"].lerp(v["a"], e) - Vector2(0, sin(PI * e) * v["arco"])
		var dim: Vector2 = v["dim"] * (1.0 + 0.25 * sin(PI * e))
		var rot: float = v["giri"] * TAU * e
		# ombra
		draw_set_transform(p + Vector2(10, 16 + sin(PI * e) * 30), rot, Vector2.ONE)
		draw_rect(Rect2(-dim / 2.0, dim), Color(0, 0, 0, 0.25))
		draw_set_transform(p, rot, Vector2.ONE)
		if v.get("banconota", false):
			_banconota(dim)
		elif v["tex"] != null:
			draw_texture_rect(v["tex"], Rect2(-dim / 2.0, dim), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _banconota(dim: Vector2) -> void:
	# il retro di una banconota: verde, cornice e scritta (il valore resta segreto)
	var r := Rect2(-dim / 2.0, dim)
	draw_rect(r, Color(0.36, 0.52, 0.32))
	draw_rect(r.grow(-4), Color(0.85, 0.82, 0.62), false, 2.0)
	draw_rect(r.grow(-9), Color(0.25, 0.38, 0.22), false, 1.0)
	draw_circle(Vector2.ZERO, dim.y * 0.28, Color(0.85, 0.82, 0.62, 0.8))
	draw_string(font_m, Vector2(-dim.x / 2.0 + 8, dim.y / 2.0 - 7), "PESOS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.92, 0.75))

func _disegna_sfilata() -> void:
	var z := zona
	var a := clampf(sfilata_t * 2.0, 0.0, 1.0)
	if sfilata_chiudi >= 0:
		a = clampf(sfilata_chiudi * 1.5, 0.0, 1.0)
	draw_rect(z, Color(0.06, 0.04, 0.03, 0.82 * a))
	draw_string(font_t, Vector2(z.position.x, z.position.y + 64), "DA CHE PARTE STAI?", HORIZONTAL_ALIGNMENT_CENTER, z.size.x, 46, Color(0.98, 0.83, 0.2, a))
	var nn := sfilata.size()
	if nn == 0:
		return
	var w := minf(190.0, (z.size.x - 40) / nn - 14)
	var h := w / 0.65
	var tot := nn * (w + 14) - 14
	var x0 := z.position.x + (z.size.x - tot) / 2.0
	var y0 := z.position.y + z.size.y / 2.0 - h / 2.0 - 10
	for i in nn:
		var s: Dictionary = sfilata[i]
		# i personaggi entrano in scena uno dopo l'altro
		var ent := clampf((sfilata_t - i * 0.15) * 3.0, 0.0, 1.0)
		var x := x0 + i * (w + 14)
		var y := y0 + (1.0 - ent) * 80.0
		var parte: String = s.get("parte", "")
		var t: float = s["t"]
		# la carta si gira quando il personaggio si dichiara
		var sx := 1.0
		var nome_img: String = s["img"]
		if parte != "" and t < 0.5:
			sx = absf(cos(t / 0.5 * PI))
			if t > 0.25 and parte == "r":
				nome_img = s["img2"]
		elif parte == "r":
			nome_img = s["img2"]
		var col := Color(1, 1, 1, ent * a)
		if parte == "":
			col = Color(0.55, 0.52, 0.48, ent * a)
		var tx := img(nome_img)
		draw_set_transform(Vector2(x + w / 2.0, y + h / 2.0), 0.0, Vector2(sx, 1.0))
		if tx:
			draw_texture_rect(tx, Rect2(-w / 2.0, -h / 2.0, w, h), false, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_string(font_m, Vector2(x - 10, y + h + 30), str(s["nome"]), HORIZONTAL_ALIGNMENT_CENTER, w + 20, 22, Color(0.96, 0.92, 0.82, ent * a))
		if parte != "":
			# la bandiera cala sopra la carta
			var cal := clampf((t - 0.3) * 3.0, 0.0, 1.0)
			_bandiera_grande(Vector2(x + w / 2.0, y - 18 - (1.0 - cal) * 30.0), w * 0.8, parte, cal * a, t)
			var et := "RIBELLE" if parte == "r" else "FEDELE"
			var c := Color(0.86, 0.15, 0.1, cal * a) if parte == "r" else Color(0.98, 0.83, 0.2, cal * a)
			draw_string(font_t, Vector2(x - 10, y + h + 62), et, HORIZONTAL_ALIGNMENT_CENTER, w + 20, 26, c)

func _bandiera_grande(p: Vector2, w: float, parte: String, alfa: float, t: float) -> void:
	var h := w * 0.55
	draw_line(p + Vector2(-w / 2.0, -h), p + Vector2(-w / 2.0, h * 0.6), Color(0.3, 0.22, 0.15, alfa), 4.0)
	Bandiere.disegna(self, p + Vector2(-w / 2.0, -h), w, h, parte, alfa, t)

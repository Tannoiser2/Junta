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
var scena := {}             # tentativo di assassinio in corso: {luogo, vittima, vnome, sicario, snome, esito, t}
var luoghi_scena := {}      # locazioni scoperte: {t, chiudi, righe: [[luogo, [ritratti...], [nomi...]]]}; restano sopra per tutta la fase 6
var bil := {}               # la scena del Bilancio: {t, pnome, gente: [{g, fig, nome, voti, promessi, si, no, ts, tn}], esito, forza, chiudi}
var plotone := {}           # fucilazione in corso: {vittima, vnome, pnome, ribelle, t}
var mucchi: Array = []      # banconote arrivate e rimaste sul personaggio: {p, n, et, t, dur}
var font_h: Font
var font_t: Font
var font_m: Font
var tex := {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font_t = load("res://assets/font/AlfaSlabOne-Regular.ttf")
	font_m = load("res://assets/font/Oswald.ttf")
	font_h = load("res://assets/font/Bangers-Regular.ttf")

func img(n: String) -> Texture2D:
	if not tex.has(n):
		var p := "res://assets/img/%s.webp" % n
		tex[n] = load(p) if ResourceLoader.exists(p) else null
	return tex[n]

## una carta che vola (con un mezzo giro e un arco)
func vola_carta(nome: String, da: Vector2, a: Vector2, rit := 0.0) -> void:
	voli.append({"tex": img(nome), "da": da, "a": a, "t": 0.0, "dur": 1.8, "rit": rit, "dim": Vector2(150, 232), "giri": 1.0, "arco": 160.0})

## banconote coperte che passano di mano, una dopo l'altra
func vola_soldi(quante: int, da: Vector2, a: Vector2, rit0 := 0.0, etichetta := "", resta := false) -> void:
	var n := mini(quante, 14)
	for i in n:
		var spost := Vector2(randf_range(-20, 20), randf_range(-14, 14))
		voli.append({"tex": null, "da": da + spost, "a": a + spost * 0.5, "t": 0.0, "dur": 1.3, "rit": rit0 + i * 0.14, "dim": Vector2(96, 48),
			"giri": randf_range(-0.15, 0.15), "arco": 90.0 + randf_range(-30, 30), "banconota": true})
	if resta:
		# le banconote restano sul personaggio, con quanto ha ricevuto
		mucchi.append({"p": a, "n": quante, "et": etichetta, "t": -(rit0 + (n - 1) * 0.14 + 1.3), "dur": 9.0})

## il tentativo di assassinio messo in scena: la carta del luogo, la vittima (se c'è) a sinistra, il sicario che entra
func attentato(d: Dictionary) -> void:
	scena = d
	scena["t"] = 0.0

## si scoprono le locazioni: le carte in fila, ciascuna con i personaggi che ci sono
func mostra_luoghi(righe: Array) -> void:
	luoghi_scena = {"t": 0.0, "righe": righe, "chiudi": -1.0}

func chiudi_luoghi() -> void:
	if not luoghi_scena.is_empty() and luoghi_scena["chiudi"] < 0:
		luoghi_scena["chiudi"] = 0.6

func bilancio_apri(d: Dictionary) -> void:
	bil = d
	bil["t"] = 0.0
	bil["chiudi"] = -1.0
	bil["esito"] = {}
	bil["forza"] = {}

func bilancio_voto(g: int, o: String, voti: int) -> void:
	if bil.is_empty():
		return
	for x in bil["gente"]:
		if x["g"] == g:
			if not x.has("vt"):
				x["vt"] = {}
				x["tt"] = {}
			x["vt"][o] = int(x["vt"].get(o, 0)) + voti
			x["tt"][o] = bil["t"]

func bilancio_esito(d: Dictionary) -> void:
	if not bil.is_empty():
		bil["esito"] = d
		bil["esito"]["t"] = bil["t"]

func bilancio_forza(d: Dictionary) -> void:
	if not bil.is_empty():
		bil["forza"] = d
		bil["forza"]["t"] = bil["t"]

func bilancio_chiudi() -> void:
	if not bil.is_empty() and bil["chiudi"] < 0:
		bil["chiudi"] = 0.8

func fucilazione(d: Dictionary) -> void:
	plotone = d
	plotone["t"] = 0.0

## c'è una scena a tutto schermo (allora la mano a ventaglio si nasconde per non coprirla)
func scena_attiva() -> bool:
	return not bil.is_empty() or not scena.is_empty() or not luoghi_scena.is_empty() or not plotone.is_empty() or sfilata_attiva

func occupato() -> bool:
	if not plotone.is_empty():
		return true
	if not bil.is_empty() and bil["t"] < 4.0:
		return true
	# le locazioni bloccano solo all'inizio (il tempo di guardarle), poi restano sopra mentre si risolvono i tentativi
	return not voli.is_empty() or not scena.is_empty() or (not luoghi_scena.is_empty() and luoghi_scena["t"] < 3.0)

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
	if not scena.is_empty():
		scena["t"] += d
		if scena["t"] > 4.6:
			scena = {}
	if not luoghi_scena.is_empty():
		luoghi_scena["t"] += d
		if luoghi_scena["chiudi"] >= 0:
			luoghi_scena["chiudi"] -= d
			if luoghi_scena["chiudi"] < 0:
				luoghi_scena = {}
		elif luoghi_scena["t"] > 90.0:
			luoghi_scena = {}
	if not bil.is_empty():
		bil["t"] += d
		if bil["chiudi"] >= 0:
			bil["chiudi"] -= d
			if bil["chiudi"] < 0:
				bil = {}
		elif bil["t"] > 240.0:
			bil = {}
	if not plotone.is_empty():
		plotone["t"] += d
		if plotone["t"] > 5.6:
			plotone = {}
	for m in mucchi:
		m["t"] += d
	mucchi = mucchi.filter(func(m): return m["t"] < m["dur"])
	if not voli.is_empty() or sfilata_attiva or not scena.is_empty() or not luoghi_scena.is_empty() or not mucchi.is_empty() or not plotone.is_empty() or not bil.is_empty():
		queue_redraw()
	elif get_meta("sporco", true):
		set_meta("sporco", false)
		queue_redraw()

func _draw() -> void:
	set_meta("sporco", true)
	if sfilata_attiva:
		_disegna_sfilata()
	if not luoghi_scena.is_empty() or not scena.is_empty():
		_disegna_fase6()
	if not bil.is_empty():
		_disegna_bilancio()
	if not plotone.is_empty():
		_disegna_plotone()
	for m in mucchi:
		_mucchio(m)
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

func _banconota(dim: Vector2, a := 1.0) -> void:
	# il retro di una banconota: verde, cornice e scritta (il valore resta segreto)
	var r := Rect2(-dim / 2.0, dim)
	draw_rect(r, Color(0.36, 0.52, 0.32, a))
	draw_rect(r.grow(-4), Color(0.85, 0.82, 0.62, a), false, 2.0)
	draw_rect(r.grow(-9), Color(0.25, 0.38, 0.22, a), false, 1.0)
	draw_circle(Vector2.ZERO, dim.y * 0.28, Color(0.85, 0.82, 0.62, 0.8 * a))
	draw_string(font_m, Vector2(-dim.x / 2.0 + 8, dim.y / 2.0 - 7), "PESOS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.92, 0.75, a))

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
		# i centri di potere che tiene da solo: è quello che conta per decidere da che parte stare
		var cc := int(s.get("centri", 0))
		var tc := "%d %s" % [cc, "centro di potere" if cc == 1 else "centri di potere"]
		var tcw := font_m.get_string_size(tc, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 16
		var rc := Rect2(x + w / 2.0 - tcw / 2.0, y + h + 74, tcw, 26)
		draw_rect(rc, Color(0.98, 0.83, 0.2, ent * a) if cc > 0 else Color(0.4, 0.37, 0.33, ent * a))
		draw_string(font_m, Vector2(rc.position.x + 8, rc.position.y + 20), tc, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.16, 0.12, 0.09, ent * a))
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

func _alfa(t: float, dur: float) -> float:
	return clampf(minf(t * 3.0, (dur - t) * 3.0), 0.0, 1.0)

## una figura scontornata dentro un riquadro, in basso e centrata, senza deformarla
func _figura(tx: Texture2D, r: Rect2, col := Color.WHITE, specchio := false) -> void:
	if tx == null:
		return
	var s := minf(r.size.x / tx.get_width(), r.size.y / tx.get_height())
	var dim := Vector2(tx.get_width(), tx.get_height()) * s
	var p := Vector2(r.position.x + (r.size.x - dim.x) / 2.0, r.end.y - dim.y)
	if specchio:
		draw_set_transform(Vector2(p.x + dim.x, p.y), 0.0, Vector2(-1, 1))
		draw_texture_rect(tx, Rect2(Vector2.ZERO, dim), false, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture_rect(tx, Rect2(p, dim), false, col)


func _mucchio(m: Dictionary) -> void:
	if m["t"] < 0:
		return
	var a := clampf((m["dur"] - m["t"]) * 1.5, 0.0, 1.0)
	var p: Vector2 = m["p"]
	var n := mini(int(m["n"]), 10)
	for i in n:
		draw_set_transform(p + Vector2(i * 7 - n * 3.5, -i * 4), -0.12 + i * 0.03, Vector2.ONE)
		_banconota(Vector2(100, 50), a)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if str(m["et"]) != "":
		var tw := font_t.get_string_size(m["et"], HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var r := Rect2(p.x - tw / 2.0 - 10, p.y - n * 4 - 72, tw + 20, 42)
		draw_rect(r, Color(0.14, 0.3, 0.14, 0.92 * a))
		draw_rect(r, Color(0.98, 0.83, 0.2, a), false, 2.0)
		draw_string(font_t, Vector2(r.position.x + 10, r.position.y + 33), m["et"], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.98, 0.83, 0.2, a))

## la fase 6 in un colpo d'occhio: sopra le locazioni con chi c'è davvero, sotto un tentativo alla volta
func _disegna_fase6() -> void:
	var z := zona
	var a := 1.0
	if not luoghi_scena.is_empty():
		a = clampf(luoghi_scena["t"] * 3.0, 0.0, 1.0)
		if luoghi_scena["chiudi"] >= 0:
			a = clampf(luoghi_scena["chiudi"] / 0.6, 0.0, 1.0)
	draw_rect(z, Color(0.05, 0.03, 0.02, 0.86 * a))
	var alto := z.size.y * 0.42
	if not luoghi_scena.is_empty():
		_disegna_luoghi(Rect2(z.position, Vector2(z.size.x, alto)), a)
		draw_line(Vector2(z.position.x + 40, z.position.y + alto + 6), Vector2(z.end.x - 40, z.position.y + alto + 6), Color(0.98, 0.83, 0.2, 0.5 * a), 2.0)
	if not scena.is_empty():
		var r := Rect2(z.position.x, z.position.y + alto + 12, z.size.x, z.size.y - alto - 12)
		if luoghi_scena.is_empty():
			r = z
		_disegna_attentato(r)

const ESITI := {
	"ucciso": ["UCCISO!", Color(0.85, 0.1, 0.08)],
	"mancato": ["MANCATO!", Color(0.35, 0.35, 0.35)],
	"sbagliato": ["COLPO SBAGLIATO", Color(0.35, 0.35, 0.35)],
	"salvo": ["SALVO!", Color(0.15, 0.5, 0.2)],
	"suicida": ["SI SUICIDA", Color(0.35, 0.3, 0.3)],
	"rivolta": ["SI RIVOLTA!", Color(0.85, 0.1, 0.08)],
	"se ne va": ["SE NE VA", Color(0.35, 0.3, 0.3)],
	"svaligiata": ["RAPINA!", Color(0.75, 0.42, 0.05)],
	"fuga": ["SCAPPA!", Color(0.35, 0.3, 0.3)],
	"ricatto": ["RICATTO!", Color(0.75, 0.42, 0.05)],
}

## un tentativo: il mandante CONTRO il bersaglio, poi la locazione col sicario, sotto quello che succede
func _disegna_attentato(r: Rect2) -> void:
	var t: float = scena["t"]
	var a := _alfa(t, 4.6)
	var bianco := Color(0.96, 0.92, 0.82, a)
	var fh := r.size.y - 110                       # altezza delle figure
	var cw := minf(fh * 0.65, r.size.x * 0.17)     # la carta del luogo
	var ch := cw / 0.65
	fh = minf(fh, ch)
	var fw := fh * 1.0
	var gap := 26.0
	var tot := fw + 90 + fw + gap + 60 + cw + fw * 0.6
	var x := r.position.x + (r.size.x - tot) / 2.0
	var y := r.position.y + 8
	# 1) il mandante
	var e1 := clampf(t * 2.5, 0.0, 1.0)
	_personaggio(str(scena["mandante"]), Vector2(x + fw / 2.0 - (1.0 - e1) * 80, y + fh), fh, Color(1, 1, 1, a * e1))
	draw_string(font_m, Vector2(x - 20, y + fh + 26), str(scena["snome"]), HORIZONTAL_ALIGNMENT_CENTER, fw + 40, 22, Color(0.96, 0.92, 0.82, a * e1))
	x += fw
	# VS
	draw_string(font_h, Vector2(x, y + fh * 0.55), "VS", HORIZONTAL_ALIGNMENT_CENTER, 90, 64, Color(0.95, 0.25, 0.15, a * clampf(t * 2.5 - 0.4, 0.0, 1.0)))
	x += 90
	# 2) il bersaglio (diventa rosso se muore)
	var e2 := clampf(t * 2.5 - 0.3, 0.0, 1.0)
	var cv := Color(1, 1, 1, a * e2)
	if scena["esito"] in ["ucciso", "rivolta"] and t > 2.2:
		var k := clampf((t - 2.2) * 2.0, 0.0, 1.0)
		cv = Color(1, 1.0 - 0.55 * k, 1.0 - 0.55 * k, a * e2 * (1.0 - 0.4 * k))
	_personaggio(str(scena["vittima"]), Vector2(x + fw / 2.0 + (1.0 - e2) * 80, y + fh), fh, cv)
	draw_string(font_m, Vector2(x - 20, y + fh + 26), str(scena["vnome"]), HORIZONTAL_ALIGNMENT_CENTER, fw + 40, 22, Color(0.96, 0.92, 0.82, a * e2))
	x += fw + gap
	# freccia verso il luogo
	var e3 := clampf((t - 0.8) * 2.5, 0.0, 1.0)
	var ym := y + fh * 0.5
	draw_line(Vector2(x, ym), Vector2(x + 44 * e3, ym), Color(0.98, 0.83, 0.2, a * e3), 6.0)
	if e3 > 0.9:
		draw_colored_polygon(PackedVector2Array([Vector2(x + 56, ym), Vector2(x + 40, ym - 14), Vector2(x + 40, ym + 14)]), Color(0.98, 0.83, 0.2, a))
	x += 60
	# 3) la locazione scelta, con il sicario (ladro, paparazzo...) che entra da destra
	var cy := y + (fh - ch)
	var lt := img("luoghi/" + str(scena["luogo"]))
	if lt:
		draw_texture_rect(lt, Rect2(x, cy, cw, ch), false, Color(1, 1, 1, a * e3))
	if not bool(scena["presente"]):
		draw_string(font_m, Vector2(x, cy + 26), "il bersaglio non c'è", HORIZONTAL_ALIGNMENT_CENTER, cw, 18, Color(0.98, 0.83, 0.2, a * e3))
	var e4 := clampf((t - 1.2) / 0.8, 0.0, 1.0)
	e4 = e4 * e4 * (3.0 - 2.0 * e4)
	var sx := x + cw * 0.45 + (1.0 - e4) * 160.0
	_personaggio(str(scena["sicario"]), Vector2(sx + cw * 0.45, cy + ch), fh * 0.85, Color(1, 1, 1, a * e4), true)
	draw_string(font_m, Vector2(x - 10, y + fh + 26), str(scena["snome_sicario"]), HORIZONTAL_ALIGNMENT_CENTER, cw + fw * 0.6 + 20, 20, Color(0.96, 0.92, 0.82, a * e4))
	# 4) sotto: il timbro con l'esito e cosa succede
	if t > 2.0:
		var k := clampf((t - 2.0) * 4.0, 0.0, 1.0)
		var es: Array = ESITI.get(str(scena["esito"]), ["?", Color.BLACK])
		var c: Color = es[1]
		c.a = a * k
		var by := r.end.y - 52
		var tw := font_h.get_string_size(es[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x
		var txt := str(scena.get("testo", ""))
		var tw2 := font_m.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var bw := minf(r.size.x - 40, tw + tw2 + 70)
		var bx := r.position.x + (r.size.x - bw) / 2.0
		var sc := 1.6 - 0.6 * k
		draw_rect(Rect2(bx, by - 8, bw, 56), Color(0.97, 0.94, 0.86, 0.95 * a * k))
		draw_rect(Rect2(bx, by - 8, bw, 56), c, false, 4.0)
		draw_set_transform(Vector2(bx + 16 + tw / 2.0, by + 20), -0.06, Vector2(sc, sc))
		draw_string(font_h, Vector2(-tw / 2.0, 16), es[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 46, c)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_string(font_m, Vector2(bx + tw + 40, by + 30), txt, HORIZONTAL_ALIGNMENT_LEFT, bw - tw - 52, 24, Color(0.16, 0.12, 0.09, a * k))

func _disegna_luoghi(z: Rect2, a: float) -> void:
	var t: float = luoghi_scena["t"]
	draw_string(font_t, Vector2(z.position.x, z.position.y + 42), "LE LOCAZIONI", HORIZONTAL_ALIGNMENT_CENTER, z.size.x, 32, Color(0.98, 0.83, 0.2, a))
	var righe: Array = luoghi_scena["righe"]
	var nn := righe.size()
	if nn == 0:
		return
	# ogni carta ha accanto, a sinistra, lo spazio per i personaggi che ci sono sopra
	var cw := minf(200.0, minf((z.size.x - 40) / (nn * 1.45 + 0.05), (z.size.y - 90) * 0.65))
	var ch := cw / 0.65
	var passo := cw * 1.45
	var tot := (nn - 1) * passo + cw * 1.45
	var x0 := z.position.x + (z.size.x - tot) / 2.0 + cw * 0.45
	var y0 := z.position.y + 56
	for i in nn:
		var r: Array = righe[i]
		var gira := clampf((t - 0.3 - i * 0.25) * 3.0, 0.0, 1.0)
		var x := x0 + i * passo
		var lt := img("luoghi/" + str(r[0]))
		draw_set_transform(Vector2(x + cw / 2.0, y0), 0.0, Vector2(maxf(0.05, gira), 1.0))
		if lt:
			draw_texture_rect(lt, Rect2(-cw / 2.0, 0, cw, ch), false, Color(1, 1, 1, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var gente: Array = r[1]
		var nomi: Array = r[2]
		var k := clampf((t - 0.8 - i * 0.25) * 2.5, 0.0, 1.0)
		for j in gente.size():
			# tutti alla stessa scala: le figure dei ruoli hanno la stessa tela
			var fx := x - cw * 0.05 + j * cw * 0.3
			_personaggio(str(gente[j]), Vector2(fx, y0 + ch + j * 6), ch * 0.85, Color(1, 1, 1, a * k))
		var ny := y0 + ch + 20
		var lista := ", ".join(nomi) if not nomi.is_empty() else "nessuno"
		draw_string(font_m, Vector2(x - cw * 0.35, ny), lista, HORIZONTAL_ALIGNMENT_CENTER, cw * 1.4, 17, Color(0.96, 0.92, 0.82, a * k))

# ------------------------------------------------------------------ il plotone di esecuzione
func _soldato(p: Vector2, s: float, c: Color, rinculo: float) -> void:
	# sagoma di profilo che punta il fucile verso sinistra
	draw_circle(p + Vector2(0, -150) * s, 17 * s, c)                                  # testa
	draw_colored_polygon(PackedVector2Array([p + Vector2(-26, -168) * s, p + Vector2(22, -168) * s, p + Vector2(30, -158) * s, p + Vector2(-34, -158) * s]), c)   # berretto
	draw_colored_polygon(PackedVector2Array([p + Vector2(-20, -132) * s, p + Vector2(22, -132) * s, p + Vector2(26, -50) * s, p + Vector2(-18, -50) * s]), c)     # busto
	draw_colored_polygon(PackedVector2Array([p + Vector2(-18, -52) * s, p + Vector2(4, -52) * s, p + Vector2(-6, 0) * s, p + Vector2(-26, 0) * s]), c)         # gamba avanti
	draw_colored_polygon(PackedVector2Array([p + Vector2(4, -52) * s, p + Vector2(26, -52) * s, p + Vector2(34, 0) * s, p + Vector2(14, 0) * s]), c)          # gamba dietro
	var r := Vector2(rinculo * 8, 0) * s
	draw_line(p + Vector2(-110, -118) * s + r, p + Vector2(18, -112) * s + r, c, 7 * s)                                                                          # fucile
	draw_line(p + Vector2(-20, -118) * s + r, p + Vector2(10, -95) * s + r, c, 12 * s)                                                                           # braccio

func _disegna_plotone() -> void:
	var t: float = plotone["t"]
	var z := zona
	var a := clampf(minf(t * 2.5, (5.6 - t) * 2.0), 0.0, 1.0)
	draw_rect(z, Color(0.03, 0.02, 0.02, 0.92 * a))
	# il cortile: terra battuta illuminata
	draw_rect(Rect2(z.position.x, z.position.y + z.size.y * 0.16 + minf(z.size.y * 0.62, 520.0), z.size.x, z.size.y * 0.3), Color(0.22, 0.16, 0.1, 0.8 * a))
	# il muro, illuminato da un faro
	var mw := minf(z.size.x * 0.42, 560.0)
	var mh := minf(z.size.y * 0.62, 520.0)
	var mx := z.position.x + z.size.x * 0.12
	var my := z.position.y + z.size.y * 0.16
	var rr := 34.0
	var riga := 0
	var y := my
	while y < my + mh:
		var off := 0.0 if riga % 2 == 0 else rr
		var x := mx - off
		while x < mx + mw:
			var bx := maxf(x, mx)
			var bw := minf(x + rr * 2 - 3, mx + mw) - bx
			var lum := 0.5 + 0.12 * sin(x * 0.37 + y * 0.11)
			draw_rect(Rect2(bx, y, bw, rr * 0.75 - 3), Color(0.55 * lum + 0.2, 0.3 * lum + 0.12, 0.2 * lum + 0.08, a))
			x += rr * 2
		y += rr * 0.75
		riga += 1
	# luce del faro e buio intorno
	var c := Vector2(mx + mw / 2.0, my + mh * 0.55)
	for i in 8:
		draw_circle(c, mw * (0.9 - i * 0.09), Color(1.0, 0.85, 0.55, 0.035 * a))
	draw_rect(Rect2(mx, my + mh, mw, 10), Color(0.15, 0.1, 0.07, a))
	# il condannato davanti al muro: cade al «Fuoco!»
	var fuoco := 3.0
	var tx := img(str(plotone["vittima"]))
	if tx:
		var fh := mh * 0.78
		var s := fh / tx.get_height()
		var dim := Vector2(tx.get_width(), tx.get_height()) * s
		var cade := clampf((t - fuoco - 0.25) / 0.7, 0.0, 1.0)
		cade = cade * cade
		var col := Color(1, 1, 1, a).lerp(Color(0.5, 0.3, 0.3, a * 0.8), cade)
		var piede := Vector2(c.x, my + mh)
		draw_set_transform(piede, -cade * 1.35, Vector2.ONE)
		draw_texture_rect(tx, Rect2(-dim.x / 2.0, -dim.y, dim.x, dim.y), false, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_string(font_m, Vector2(mx, my + mh + 44), str(plotone["vnome"]), HORIZONTAL_ALIGNMENT_CENTER, mw, 26, Color(0.96, 0.92, 0.82, a))
	# i soldati entrano in fila da destra
	var entra := clampf(t / 1.0, 0.0, 1.0)
	entra = 1.0 - pow(1.0 - entra, 3.0)
	var sc := mh / 330.0
	for i in 4:
		var px := mx + mw + z.size.x * 0.12 + i * 85 * sc + (1.0 - entra) * z.size.x * 0.4
		var py := my + mh + 10
		var rinc := 1.0 if t > fuoco and t < fuoco + 0.15 else 0.0
		# un filo di luce dal faro sul bordo delle sagome, così si staccano dal buio
		_soldato(Vector2(px - 3, py), sc, Color(0.75, 0.55, 0.3, 0.55 * a), rinc)
		_soldato(Vector2(px, py), sc, Color(0.2, 0.22, 0.14, a), rinc)
		# vampa alla bocca del fucile
		if t > fuoco and t < fuoco + 0.22:
			var bocca := Vector2(px, py) + Vector2(-112, -118) * sc
			draw_circle(bocca, 26 * sc, Color(1.0, 0.85, 0.3, 0.95 * a))
			draw_circle(bocca, 12 * sc, Color(1, 1, 0.9, a))
	# lampo su tutta la scena
	if t > fuoco and t < fuoco + 0.12:
		draw_rect(z, Color(1, 0.95, 0.8, 0.35 * a))
	# fumo dopo lo sparo
	if t > fuoco:
		var k := clampf((t - fuoco) / 2.0, 0.0, 1.0)
		for i in 4:
			var px := mx + mw + z.size.x * 0.12 + i * 85 * sc
			draw_circle(Vector2(px - 118 * sc - k * 30, my + mh - 118 * sc - k * 40), (8 + 22 * k) * sc, Color(0.75, 0.72, 0.66, 0.2 * k * (1.0 - k) * 3.0 * a))
	# gli ordini, uno dopo l'altro
	var ordine := ""
	if t > 0.6:
		ordine = "Pronti..."
	if t > 1.6:
		ordine = "Mirate..."
	if t > fuoco:
		ordine = "FUOCO!"
	var tit := "PLOTONE DI ESECUZIONE"
	draw_string(font_t, Vector2(z.position.x, z.position.y + 58), tit, HORIZONTAL_ALIGNMENT_CENTER, z.size.x, 42, Color(0.9, 0.18, 0.12, a))
	draw_string(font_m, Vector2(z.position.x, z.position.y + 96), "per ordine di " + str(plotone["pnome"]), HORIZONTAL_ALIGNMENT_CENTER, z.size.x, 24, Color(0.96, 0.92, 0.82, a))
	if ordine != "":
		var px2 := 54 if ordine == "FUOCO!" else 40
		draw_string(font_h, Vector2(mx + mw + z.size.x * 0.1, my + 40), ordine, HORIZONTAL_ALIGNMENT_LEFT, -1, px2, Color(0.98, 0.83, 0.2, a))
	if t > fuoco + 1.1:
		var k2 := clampf((t - fuoco - 1.1) * 4.0, 0.0, 1.0)
		var et := "FUCILATO" + (" IL LEADER DEI RIBELLI" if bool(plotone.get("ribelle", false)) else "")
		var tw := font_h.get_string_size(et, HORIZONTAL_ALIGNMENT_LEFT, -1, 52).x
		var bx := z.position.x + (z.size.x - tw) / 2.0
		var by := z.end.y - 70
		draw_rect(Rect2(bx - 18, by - 50, tw + 36, 66), Color(0.97, 0.94, 0.86, 0.95 * a * k2))
		draw_rect(Rect2(bx - 18, by - 50, tw + 36, 66), Color(0.85, 0.1, 0.08, a * k2), false, 4.0)
		draw_string(font_h, Vector2(bx, by), et, HORIZONTAL_ALIGNMENT_LEFT, -1, 52, Color(0.85, 0.1, 0.08, a * k2))

# ------------------------------------------------------------------ la scena del Bilancio
## un personaggio alla stessa scala degli altri: le figure dei ruoli hanno tutte la stessa tela,
## quindi basta dare a tutte la stessa altezza; gli stemmi (chi non ha ruolo) sono più piccoli
func _personaggio(nome: String, piede: Vector2, alto: float, col: Color, specchio := false) -> void:
	var tx := img(nome)
	if tx == null:
		return
	var h := alto
	if nome.begins_with("famiglie/") or nome.begins_with("selfie"):
		h = alto * 0.55
	var s := h / tx.get_height()
	var dim := Vector2(tx.get_width(), tx.get_height()) * s
	var r := Rect2(piede.x - dim.x / 2.0, piede.y - dim.y, dim.x, dim.y)
	if specchio:
		draw_set_transform(Vector2(r.end.x, r.position.y), 0.0, Vector2(-1, 1))
		draw_texture_rect(tx, Rect2(Vector2.ZERO, dim), false, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture_rect(tx, r, false, col)

func _box_voti(c: Vector2, voti: int, testo: String, fondo: Color, a: float) -> void:
	var r := Rect2(c.x - 58, c.y - 22, 116, 44)
	draw_rect(r, Color(fondo, a))
	draw_rect(r, Color(0.16, 0.12, 0.09, a), false, 2.0)
	draw_string(font_t, Vector2(r.position.x + 6, r.position.y + 34), str(voti), HORIZONTAL_ALIGNMENT_CENTER, 44, 28, Color(0.66, 0.14, 0.1, a))
	draw_string(font_m, Vector2(r.position.x + 52, r.position.y + 30), testo, HORIZONTAL_ALIGNMENT_LEFT, 64, 16, Color(0.16, 0.12, 0.09, a))

const COLORI_RIGHE := [Color(0.16, 0.42, 0.2), Color(0.6, 0.14, 0.1), Color(0.18, 0.3, 0.55), Color(0.5, 0.35, 0.1), Color(0.4, 0.2, 0.45), Color(0.15, 0.4, 0.42), Color(0.45, 0.42, 0.15)]

## le votazioni messe in scena (Bilancio, elezione del Presidente, sfiducia, voto della Junta):
## i personaggi in fila con i loro voti, poi i voti che scendono nella riga dell'opzione scelta
func _disegna_bilancio() -> void:
	var t: float = bil["t"]
	var z := zona
	var a := clampf(t * 3.0, 0.0, 1.0)
	if bil["chiudi"] >= 0:
		a = clampf(bil["chiudi"] / 0.8, 0.0, 1.0)
	draw_rect(z, Color(0.05, 0.03, 0.02, 0.9 * a))
	draw_string(font_t, Vector2(z.position.x, z.position.y + 46), str(bil["titolo"]), HORIZONTAL_ALIGNMENT_CENTER, z.size.x, 32, Color(0.98, 0.83, 0.2, a))
	var gente: Array = bil["gente"]
	var opz: Array = bil["opz"]
	var nn := gente.size()
	if nn == 0:
		return
	var etich := 230.0
	var x0 := z.position.x + etich
	var cw := (z.size.x - etich - 30) / nn
	var riga_h := clampf((z.size.y - 200) * 0.14, 40.0, 58.0)
	var righe_h := opz.size() * (riga_h + 6)
	var fh := clampf(z.size.y - 60 - 62 - 30 - righe_h - 70, 90.0, cw * 1.3)
	var piede_y := z.position.y + 58 + fh
	var y_box := piede_y + 56
	var y_righe := y_box + 36 + riga_h / 2.0
	var cp := Vector2.ZERO
	for i in nn:
		if gente[i]["g"] == bil["p"]:
			cp = Vector2(x0 + (i + 0.5) * cw, piede_y - fh * 0.5)
	# le righe delle opzioni
	var ys := {}
	var tot := {}
	for j in opz.size():
		var o: Dictionary = opz[j]
		var yy := y_righe + j * (riga_h + 6)
		ys[str(o["v"])] = yy
		tot[str(o["v"])] = 0
		var c: Color = COLORI_RIGHE[j % COLORI_RIGHE.size()]
		draw_rect(Rect2(z.position.x + 16, yy - riga_h / 2.0, z.size.x - 32, riga_h), Color(c, 0.6 * a))
		draw_string(font_t, Vector2(z.position.x + 26, yy + 8), str(o["t"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, etich - 24, 16, Color(0.96, 0.92, 0.82, a))
	for i in nn:
		var x: Dictionary = gente[i]
		var cx := x0 + (i + 0.5) * cw
		var ent := clampf((t - i * 0.12) * 3.0, 0.0, 1.0)
		_personaggio(str(x["fig"]), Vector2(cx, piede_y), fh, Color(1, 1, 1, a * ent))
		draw_string(font_m, Vector2(cx - cw / 2.0, piede_y + 22), str(x["nome"]), HORIZONTAL_ALIGNMENT_CENTER, cw, 19, Color(0.96, 0.92, 0.82, a * ent))
		# le banconote promesse (Bilancio) volano dal Presidente e restano sul personaggio
		var pm := int(x.get("promessi", 0))
		if pm > 0:
			var k := clampf((t - 0.9 - i * 0.35) / 1.0, 0.0, 1.0)
			if k > 0.0:
				var dest := Vector2(cx + cw * 0.18, piede_y - fh * 0.3)
				var e := k * k * (3.0 - 2.0 * k)
				var pp := cp.lerp(dest, e) - Vector2(0, sin(PI * e) * 80.0)
				for j in mini(pm, 6):
					draw_set_transform(pp + Vector2(j * 7 - 16, -j * 6), -0.15 + j * 0.05, Vector2.ONE)
					_banconota(Vector2(110, 55), a)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				if k >= 1.0:
					var et := "+%d mil." % pm
					var tw := font_t.get_string_size(et, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
					var r := Rect2(dest.x - tw / 2.0 - 10, dest.y - 92, tw + 20, 44)
					draw_rect(r, Color(0.14, 0.3, 0.14, 0.94 * a))
					draw_rect(r, Color(0.98, 0.83, 0.2, a), false, 2.0)
					draw_string(font_t, Vector2(r.position.x + 10, r.position.y + 34), et, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color(0.98, 0.83, 0.2, a))
		# i voti: sotto il personaggio, poi scendono nella riga scelta
		var sp := Vector2(cx, y_box)
		var vt: Dictionary = x.get("vt", {})
		for o in vt:
			if not ys.has(o):
				continue
			var k2 := clampf((t - float(x["tt"][o])) / 0.7, 0.0, 1.0)
			k2 = k2 * k2 * (3.0 - 2.0 * k2)
			_box_voti(sp.lerp(Vector2(cx, ys[o]), k2), int(vt[o]), "voti" if int(vt[o]) != 1 else "voto", Color(0.97, 0.94, 0.86), a)
			tot[o] += int(vt[o])
		if vt.is_empty():
			_box_voti(sp, int(x["voti"]), "voti" if int(x["voti"]) != 1 else "voto", Color(0.98, 0.83, 0.2), a * ent)
	for o in tot:
		draw_string(font_t, Vector2(z.end.x - 110, ys[o] + 12), str(tot[o]), HORIZONTAL_ALIGNMENT_RIGHT, 80, 32, Color(0.98, 0.83, 0.2, a))
	# l'esito
	var es: Dictionary = bil["esito"]
	if not es.is_empty():
		var k3 := clampf((t - float(es["t"])) * 3.0, 0.0, 1.0)
		var ok := bool(es.get("ok", true))
		var testo := str(es.get("testo", "BILANCIO APPROVATO" if ok else "BILANCIO RESPINTO"))
		var c := Color(0.15, 0.5, 0.2, a * k3) if ok else Color(0.85, 0.1, 0.08, a * k3)
		var yy := minf(y_righe + opz.size() * (riga_h + 6) + 46, z.end.y - 14)
		var tw := font_h.get_string_size(testo, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x
		var sub := str(es.get("sotto", ""))
		var bx := z.position.x + (z.size.x - tw) / 2.0
		draw_rect(Rect2(bx - 20, yy - 48, tw + 40, 62), Color(0.97, 0.94, 0.86, 0.95 * a * k3))
		draw_rect(Rect2(bx - 20, yy - 48, tw + 40, 62), c, false, 4.0)
		draw_string(font_h, Vector2(bx, yy), testo, HORIZONTAL_ALIGNMENT_LEFT, -1, 50, c)
		if sub != "":
			draw_string(font_m, Vector2(bx + tw + 36, yy - 12), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.96, 0.92, 0.82, a * k3))
	# il Ministro manda la Polizia a imporre il bilancio
	var fz: Dictionary = bil["forza"]
	if not fz.is_empty():
		var tf: float = t - float(fz["t"])
		draw_rect(z, Color(0.05, 0.03, 0.02, 0.55 * a * clampf(tf * 2.0, 0.0, 1.0)))
		var e4 := clampf(tf / 1.4, 0.0, 1.0)
		e4 = 1.0 - pow(1.0 - e4, 3.0)
		var hh := z.size.y * 0.55
		var base_y := z.position.y + z.size.y * 0.78
		_personaggio(str(fz["fig"]), Vector2(z.position.x + z.size.x * 0.25 - (1.0 - e4) * z.size.x * 0.4, base_y), hh, Color(1, 1, 1, a))
		for j in 4:
			var e5 := clampf((tf - 0.5 - j * 0.2) / 1.2, 0.0, 1.0)
			e5 = 1.0 - pow(1.0 - e5, 3.0)
			var px := z.position.x + z.size.x * (0.5 + j * 0.11) + (1.0 - e5) * z.size.x * 0.5
			_personaggio("personaggi/squadra", Vector2(px, base_y + j % 2 * 14), hh * 0.7, Color(1, 1, 1, a * e5), true)
		if tf > 2.2:
			var k6 := clampf((tf - 2.2) * 4.0, 0.0, 1.0)
			var tt := "IMPOSTO CON LA FORZA!"
			var tw2 := font_h.get_string_size(tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x
			draw_set_transform(Vector2(z.position.x + z.size.x / 2.0, z.position.y + z.size.y * 0.3), -0.12, Vector2.ONE * (1.8 - 0.8 * k6))
			draw_rect(Rect2(-tw2 / 2.0 - 20, -56, tw2 + 40, 74), Color(0.97, 0.94, 0.86, 0.95 * a * k6))
			draw_rect(Rect2(-tw2 / 2.0 - 20, -56, tw2 + 40, 74), Color(0.12, 0.2, 0.55, a * k6), false, 5.0)
			draw_string(font_h, Vector2(-tw2 / 2.0, 6), tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 60, Color(0.12, 0.2, 0.55, a * k6))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_string(font_m, Vector2(z.position.x, z.position.y + z.size.y * 0.3 + 60), str(fz["nome"]) + " manda la Polizia a occupare il Parlamento", HORIZONTAL_ALIGNMENT_CENTER, z.size.x, 24, Color(0.96, 0.92, 0.82, a * k6))

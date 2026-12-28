class_name Citta3D
extends Node3D
## La città della Repubblica delle Banane in miniatura sopra il tabellone 3D:
## casette coloniali color pastello con i tetti di coppi, palazzine, baracche di lamiera,
## palme sulla costa e nella giungla, gru al porto, e i monumenti (cattedrale, palazzo, parlamento, banca...).
## Gli edifici stanno ai margini delle aree: il centro (con il nome dell'area) e i posti delle pedine restano liberi.

const S := 14.0 / Dati.MAPPA_W   # da pixel della mappa a unità del tavolo (1 unità = 10 cm)

const SHADER := """
shader_type spatial;
render_mode cull_back, specular_disabled;
varying vec3 col;
void vertex() {
	// alfa 0 = facciata: prende il colore dell'istanza (pastello), schiarito/scurito dal rosso
	col = COLOR.a > 0.5 ? COLOR.rgb : INSTANCE_CUSTOM.rgb * COLOR.r;
}
void fragment() {
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
"""

# facciate coloniali, tenui per non bruciare con la luce
const PASTELLI := [Color(0.92, 0.74, 0.32), Color(0.88, 0.50, 0.36), Color(0.42, 0.62, 0.80), Color(0.52, 0.74, 0.42),
	Color(0.86, 0.50, 0.62), Color(0.92, 0.84, 0.66), Color(0.44, 0.72, 0.68), Color(0.93, 0.64, 0.48), Color(0.82, 0.70, 0.44),
	Color(0.72, 0.56, 0.80)]
const SBIADITI := [Color(0.72, 0.58, 0.40), Color(0.50, 0.62, 0.68), Color(0.78, 0.52, 0.40), Color(0.58, 0.68, 0.46), Color(0.74, 0.50, 0.52), Color(0.80, 0.72, 0.52)]
const COPPI := Color(0.66, 0.32, 0.20)
const BIANCO := Color(0.90, 0.88, 0.83)
const FINESTRA := Color(0.24, 0.28, 0.32)
const LAMIERA := Color(0.52, 0.52, 0.54)
const RUGGINE := Color(0.55, 0.33, 0.20)
const TRONCO := Color(0.42, 0.31, 0.20)
const FOGLIE := Color(0.24, 0.47, 0.20)
const FOGLIE2 := Color(0.32, 0.52, 0.22)

var mat: ShaderMaterial
var rng := RandomNumberGenerator.new()
var istanze := {}     # prototipo -> [[Transform3D, Color]]
var prototipi := {}   # nome -> ArrayMesh
var vietati := []     # [Vector2 px, raggio px]: centri delle aree e posti delle pedine
var vietati_monumenti := []
var ang_forzato := INF
var acqua := {}       # celle d'acqua (fuori dalle aree), per le palme sulla costa
var im_mappa: Image
var kx := 1.0
const CELLA := 24.0

func costruisci() -> void:
	rng.seed = 1977
	var sh := Shader.new()
	sh.code = SHADER
	mat = ShaderMaterial.new()
	mat.shader = sh
	_crea_prototipi()
	var tex: Texture2D = load("res://assets/img/mappa.webp")
	im_mappa = tex.get_image()
	im_mappa.decompress()
	kx = im_mappa.get_width() / Dati.MAPPA_W
	# città nuova (Pianta): posti delle pedine e cartellini restano liberi
	for a in Dati.AREE:
		var rc := Pianta.cartellino(a)
		vietati.append([rc.get_center(), maxf(rc.size.x, rc.size.y) * 0.5 + 10.0, true])
		for q in Pianta.posti_area(a, 4):
			vietati.append([q, 62.0])
	for k in Dati.POSTI_FUORI:
		vietati.append([Vector2(Dati.POSTI_FUORI[k][0], Dati.POSTI_FUORI[k][1]), 110.0])
	_monumenti()
	for e in Pianta.dati().get("_edifici", []):
		var q := Vector2(e[1], e[2])
		var lib := true
		for v in vietati_monumenti:
			if q.distance_to(v[0]) < v[1] + 30.0:
				lib = false
		if lib:
			ang_forzato = -float(e[3])
			_edificio(Dati.AREE[e[0]]["t"], e[0], q)
	_mappa_acqua()
	_costa_e_giungla()
	_posa()

# ------------------------------------------------------------------ dove si può costruire
func _area_px(a: String) -> float:
	var pv := Dati.poligono(a)
	if pv.size() < 3:
		return 0.0
	var s := 0.0
	for i in pv.size():
		var u := pv[i]
		var v := pv[(i + 1) % pv.size()]
		s += u.x * v.y - v.x * u.y
	return absf(s) / 2.0

func _libero(q: Vector2, r: float, fattore := 1.0) -> bool:
	for v in vietati:
		if q.distance_to(v[0]) < v[1] * (1.0 if v.size() > 2 else fattore) + r:
			return false
	return true

## acqua dipinta sulla mappa (mare e bacini del porto): lì niente case né palme
func _bagnato(q: Vector2) -> bool:
	var c := im_mappa.get_pixel(clampi(int(q.x * kx), 0, im_mappa.get_width() - 1), clampi(int(q.y * kx), 0, im_mappa.get_height() - 1))
	return c.b > 0.5 and c.b > c.r + 0.15 and c.g > c.r

func _dentro(q: Vector2, pv: PackedVector2Array, margine: float) -> bool:
	if not Geometry2D.is_point_in_polygon(q, pv):
		return false
	for i in pv.size():
		var u := pv[i]
		var v := pv[(i + 1) % pv.size()]
		if Geometry2D.get_closest_point_to_segment(q, u, v).distance_to(q) < margine:
			return false
	return true

func _in_qualche_area(q: Vector2) -> bool:
	return Pianta.in_citta(q)

## parti della plancia da lasciare libere: tracciati, carte, posacenere, foglietti
func _plancia_libera(q: Vector2) -> bool:
	if q.x < 130 or q.x > 3760 or q.y < 440 or q.y > 2540:
		return false
	var zone := [Rect2(180, 980, 620, 1460), Rect2(420, 2100, 600, 500), Rect2(300, 2150, 230, 340), Rect2(3020, 280, 760, 420),
		Rect2(3330, 650, 240, 200), Rect2(3060, 2380, 320, 160), Rect2(2300, 0, 1200, 440)]
	for z in zone:
		if z.has_point(q):
			return false
	return true

# ------------------------------------------------------------------ riempimento delle aree
func _riempi(a: String) -> void:
	var pv := Dati.poligono(a)
	if pv.size() < 3:
		return
	var t: String = Dati.AREE[a]["t"]
	var passo := 60.0
	match t:
		"baraccopoli": passo = 40.0
		"classe": passo = 54.0
		"sobborgo": passo = 70.0
		"quartiere": passo = 58.0
		"pc": passo = 56.0
		"caserma": passo = 64.0
		"porto": passo = 70.0
		"ambasciata", "polizia": passo = 52.0
	var bb := Rect2(pv[0], Vector2.ZERO)
	for q in pv:
		bb = bb.expand(q)
	var y := bb.position.y + passo * 0.5
	var riga := 0
	while y < bb.end.y:
		var x := bb.position.x + passo * (0.5 + (0.5 if riga % 2 == 1 and t == "baraccopoli" else 0.0))
		while x < bb.end.x:
			var q := Vector2(x, y) + Vector2(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.22, 0.22)) * passo
			# le baracche sono basse: possono stare più vicine alle pedine
			if _dentro(q, pv, 24.0) and _libero(q, passo * 0.42, {"baraccopoli": 0.4, "porto": 0.6}.get(t, 1.0)) and not _bagnato(q):
				_edificio(t, a, q)
			x += passo
		y += passo
		riga += 1

func _edificio(t: String, a: String, q: Vector2) -> void:
	var ang := deg_to_rad(rng.randi_range(0, 3) * 90.0 + rng.randf_range(-6, 6))
	if ang_forzato != INF:
		ang = ang_forzato + rng.randi_range(0, 1) * PI + deg_to_rad(rng.randf_range(-4, 4))
	var sc := rng.randf_range(0.85, 1.15)
	match t:
		"baraccopoli":
			if rng.randf() < 0.06:
				_metti("palma", q, rng.randf() * TAU, rng.randf_range(0.7, 0.95))
			else:
				_metti("baracca" if rng.randf() < 0.55 else "baracca_ruggine", q, ang, sc, SBIADITI[rng.randi() % SBIADITI.size()])
		"classe":
			var r := rng.randf()
			if r < 0.12:
				_metti("palma", q, rng.randf() * TAU, rng.randf_range(0.8, 1.0))
			elif r < 0.55:
				_metti("palazzina", q, ang, sc, _pastello())
			else:
				_metti("casa", q, ang, sc, _pastello())
		"sobborgo":
			var r := rng.randf()
			if r < 0.3:
				_metti("palma" if rng.randf() < 0.6 else "albero", q, rng.randf() * TAU, rng.randf_range(0.8, 1.1))
			else:
				_metti("villa" if rng.randf() < 0.4 else "casa", q, ang, sc, _pastello())
		"quartiere":
			if a == "MER":
				_metti("bancarella", q, ang, sc, _pastello())
			elif a == "CIT":
				_metti("palazzina_alta" if rng.randf() < 0.4 else "palazzina", q, ang, sc, [Color(0.88, 0.84, 0.74), Color(0.86, 0.70, 0.55), Color(0.80, 0.78, 0.70)][rng.randi() % 3])
			elif a == "BEN":
				if rng.randf() < 0.35:
					_metti("palma", q, rng.randf() * TAU, rng.randf_range(0.85, 1.1))
				else:
					_metti("villa", q, ang, sc * 1.1, _pastello())
			else:
				_metti("palazzina" if rng.randf() < 0.6 else "casa", q, ang, sc, _pastello())
		"pc":
			if rng.randf() < 0.3:
				_metti("palma", q, rng.randf() * TAU, rng.randf_range(0.85, 1.05))
			else:
				_metti("palazzina", q, ang, sc, _pastello())
		"caserma":
			_metti("baracca_militare", q, ang, sc, Color(0.56, 0.56, 0.42))
		"porto":
			var r := rng.randf()
			if r < 0.35:
				_metti("magazzino", q, ang, sc, Color(0.60, 0.66, 0.70))
			elif r < 0.8:
				_metti("container", q, ang, sc, [Color(0.75, 0.30, 0.22), Color(0.25, 0.45, 0.65), Color(0.80, 0.62, 0.25), Color(0.35, 0.55, 0.40)][rng.randi() % 4])
			else:
				_metti("gru", q, ang, 1.0)
		"ambasciata", "polizia":
			if rng.randf() < 0.5:
				_metti("palma", q, rng.randf() * TAU, rng.randf_range(0.7, 0.9))

func _pastello() -> Color:
	return PASTELLI[rng.randi() % PASTELLI.size()]

## i monumenti: nel posto più largo dell'area lontano dalle pedine, scalati per starci
func _monumenti() -> void:
	var m := {"CAT": "cattedrale", "PAL": "palazzo", "PAR": "parlamento", "BAN": "banca", "RAD": "radio", "FER": "stazione",
		"CA1": "forte", "CA2": "forte", "CA3": "forte", "CIT": "universita"}
	for a in m:
		var pv := Pianta.poligono(a)
		if pv.size() < 3:
			continue
		var bb := Rect2(pv[0], Vector2.ZERO)
		for q in pv:
			bb = bb.expand(q)
		var meglio := Vector2.ZERO
		var spazio := 0.0
		var y := bb.position.y
		while y < bb.end.y:
			var x := bb.position.x
			while x < bb.end.x:
				var q := Vector2(x, y)
				if Geometry2D.is_point_in_polygon(q, pv):
					var rc := Pianta.cartellino(a)
					var d := q.distance_to(rc.get_center()) - maxf(rc.size.x, rc.size.y) * 0.5
					for v in Pianta.posti_area(a, 3):
						d = minf(d, q.distance_to(v) - 60.0)
					for i in pv.size():
						d = minf(d, Geometry2D.get_closest_point_to_segment(q, pv[i], pv[(i + 1) % pv.size()]).distance_to(q) - 18.0)
					if d > spazio:
						spazio = d
						meglio = q
				x += 16.0
			y += 16.0
		var raggio: float = {"cattedrale": 0.30, "palazzo": 0.34, "parlamento": 0.30, "banca": 0.22, "radio": 0.14, "stazione": 0.32,
			"forte": 0.34, "universita": 0.26}[m[a]] / S
		var sc := clampf(spazio / raggio, 0.0, 1.0)
		if sc < 0.32:
			continue
		var ang := 0.0
		_metti(m[a], meglio, ang, sc)
		vietati.append([meglio, raggio * sc])
		vietati_monumenti.append([meglio, raggio * sc])

# ------------------------------------------------------------------ costa, palme e giungla
func _mappa_acqua() -> void:
	var im := im_mappa
	var y := 0.0
	while y < Dati.MAPPA_H:
		var x := 2700.0
		while x < Dati.MAPPA_W:
			var c := im.get_pixel(int(x * kx), int(y * kx))
			if c.b > 0.5 and c.b > c.r + 0.15 and c.g > c.r and not _in_qualche_area(Vector2(x, y)):
				acqua[Vector2i(int(x / CELLA), int(y / CELLA))] = true
			x += CELLA
		y += CELLA
	# la giungla a sinistra: celle verdi fuori dalle aree
	var verdi := []
	y = 440.0
	while y < 2540.0:
		var x := 130.0
		while x < 1400.0:
			var q := Vector2(x, y) + Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 12))
			var c := im.get_pixel(int(q.x * kx), int(q.y * kx))
			if c.g > c.r * 1.05 and c.g > c.b * 1.1 and _plancia_libera(q) and not _in_qualche_area(q) and _libero(q, 20.0):
				verdi.append(q)
			x += 46.0
		y += 46.0
	for q in verdi:
		if rng.randf() < 0.55:
			_metti("palma" if rng.randf() < 0.55 else "albero", q, rng.randf() * TAU, rng.randf_range(0.8, 1.25))

func _vicino_acqua(q: Vector2, r: float) -> bool:
	var c := Vector2i(int(q.x / CELLA), int(q.y / CELLA))
	var n := int(ceil(r / CELLA))
	for dy in range(-n, n + 1):
		for dx in range(-n, n + 1):
			if acqua.has(c + Vector2i(dx, dy)):
				return true
	return false

func _costa_e_giungla() -> void:
	# il porto: magazzini, container e gru sulle banchine fuori dalle aree
	var yp := 300.0
	while yp < 1350.0:
		var xp := 2550.0
		while xp < 3450.0:
			var q := Vector2(xp, yp) + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14))
			if not _bagnato(q) and _plancia_libera(q) and not _in_qualche_area(q) and _libero(q, 30.0):
				var ang := deg_to_rad(rng.randi_range(0, 1) * 90.0)
				if _vicino_acqua(q, 40.0) and rng.randf() < 0.3:
					_metti("gru", q, deg_to_rad(rng.randf_range(0, 360)), 1.0)
				elif rng.randf() < 0.4:
					_metti("magazzino", q, ang, rng.randf_range(0.8, 1.1), Color(0.60, 0.66, 0.70))
				else:
					_metti("container", q, ang, 1.0, [Color(0.75, 0.30, 0.22), Color(0.25, 0.45, 0.65), Color(0.80, 0.62, 0.25), Color(0.35, 0.55, 0.40)][rng.randi() % 4])
				vietati.append([q, 30.0])
			xp += 62.0
		yp += 62.0
	# palme lungo la riva: celle di terra vicine all'acqua
	var y := 300.0
	while y < 2560.0:
		var x := 2700.0
		while x < 3760.0:
			var q := Vector2(x, y) + Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10))
			var c := Vector2i(int(q.x / CELLA), int(q.y / CELLA))
			if not acqua.has(c) and not _bagnato(q) and _vicino_acqua(q, 50.0) and _plancia_libera(q) and _libero(q, 26.0) :
				if rng.randf() < 0.55:
					_metti("palma", q, rng.randf() * TAU, rng.randf_range(0.85, 1.2))
					vietati.append([q, 14.0])
			x += 38.0
		y += 38.0

# ------------------------------------------------------------------ posa con MultiMesh (uno per prototipo)
func _metti(nome: String, q: Vector2, ang: float, sc: float, col := Color.WHITE) -> void:
	if not istanze.has(nome):
		istanze[nome] = []
	var p := Vector3((q.x / Dati.MAPPA_W - 0.5) * 14.0, 0.0, (q.y / Dati.MAPPA_H - 0.5) * 14.0 * Dati.MAPPA_H / Dati.MAPPA_W)
	var b := Basis(Vector3.UP, ang).scaled(Vector3(sc, sc, sc))
	istanze[nome].append([Transform3D(b, p), col])

func _posa() -> void:
	for nome in istanze:
		var l: Array = istanze[nome]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = prototipi[nome]
		mm.instance_count = l.size()
		for i in l.size():
			mm.set_instance_transform(i, l[i][0])
			mm.set_instance_custom_data(i, l[i][1])
			mm.set_instance_color(i, Color.WHITE)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)

# ------------------------------------------------------------------ modellini (low poly, facce piatte)
class Pezzi:
	var st := SurfaceTool.new()
	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (c - a).cross(b - a).normalized()
		for v in [a, b, c]:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(v)
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
		tri(a, b, c, col)
		tri(a, c, d, col)
	## scatola appoggiata a y0, centrata in (cx, cz), ruotata di r attorno a Y
	func box(c: Vector3, s: Vector3, col: Color, r := 0.0) -> void:
		var h := s / 2.0
		var bs := Basis(Vector3.UP, r)
		var p := []
		for v in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(-1, 2, -1), Vector3(1, 2, -1), Vector3(1, 2, 1), Vector3(-1, 2, 1)]:
			p.append(c + bs * Vector3(v.x * h.x, v.y * h.y, v.z * h.z))
		quad(p[4], p[5], p[6], p[7], col)            # sopra
		quad(p[7], p[6], p[2], p[3], col)            # davanti (+z)
		quad(p[5], p[4], p[0], p[1], col)            # dietro (-z)
		quad(p[6], p[5], p[1], p[2], col)            # destra (+x)
		quad(p[4], p[7], p[3], p[0], col)            # sinistra (-x)
	## tetto a capanna: base w×d a quota y, colmo lungo x alto h
	func capanna(c: Vector3, w: float, d: float, h: float, col: Color, r := 0.0, gronda := 0.01) -> void:
		var bs := Basis(Vector3.UP, r)
		var x := w / 2.0 + gronda
		var z := d / 2.0 + gronda
		var A := c + bs * Vector3(-x, 0, -z)
		var B := c + bs * Vector3(x, 0, -z)
		var C := c + bs * Vector3(x, 0, z)
		var D := c + bs * Vector3(-x, 0, z)
		var R1 := c + bs * Vector3(-x, h, 0)
		var R2 := c + bs * Vector3(x, h, 0)
		quad(R1, R2, C, D, col)
		quad(R2, R1, A, B, col)
		tri(R1, D, A, col)
		tri(R2, B, C, col)
	## tetto a padiglione (piramide)
	func padiglione(c: Vector3, w: float, d: float, h: float, col: Color, r := 0.0, gronda := 0.012) -> void:
		var bs := Basis(Vector3.UP, r)
		var x := w / 2.0 + gronda
		var z := d / 2.0 + gronda
		var A := c + bs * Vector3(-x, 0, -z)
		var B := c + bs * Vector3(x, 0, -z)
		var C := c + bs * Vector3(x, 0, z)
		var D := c + bs * Vector3(-x, 0, z)
		var T := c + Vector3(0, h, 0)
		tri(T, C, D, col)
		tri(T, B, C, col)
		tri(T, A, B, col)
		tri(T, D, A, col)
	func cilindro(c: Vector3, r: float, h: float, col: Color, seg := 8, r2 := -1.0, tappo := true) -> void:
		if r2 < 0:
			r2 = r
		for i in seg:
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p0 := c + Vector3(cos(a0) * r, 0, sin(a0) * r)
			var p1 := c + Vector3(cos(a1) * r, 0, sin(a1) * r)
			var q0 := c + Vector3(cos(a0) * r2, h, sin(a0) * r2)
			var q1 := c + Vector3(cos(a1) * r2, h, sin(a1) * r2)
			quad(p0, p1, q1, q0, col)
			if tappo and r2 > 0.0:
				tri(c + Vector3(0, h, 0), q0, q1, col)
	func cupola(c: Vector3, r: float, col: Color, seg := 10, anelli := 4) -> void:
		for j in anelli:
			var b0 := PI / 2.0 * j / anelli
			var b1 := PI / 2.0 * (j + 1) / anelli
			for i in seg:
				var a0 := TAU * i / seg
				var a1 := TAU * (i + 1) / seg
				var p00 := c + Vector3(cos(a0) * cos(b0) * r, sin(b0) * r, sin(a0) * cos(b0) * r)
				var p10 := c + Vector3(cos(a1) * cos(b0) * r, sin(b0) * r, sin(a1) * cos(b0) * r)
				var p01 := c + Vector3(cos(a0) * cos(b1) * r, sin(b1) * r, sin(a0) * cos(b1) * r)
				var p11 := c + Vector3(cos(a1) * cos(b1) * r, sin(b1) * r, sin(a1) * cos(b1) * r)
				if j == anelli - 1:
					tri(p00, p10, p01, col)
				else:
					quad(p00, p10, p11, p01, col)
	## foglia di palma: striscia che si piega verso il basso (visibile dai due lati)
	func foglia(base: Vector3, ang: float, lung: float, larg: float, col: Color) -> void:
		var dir := Vector3(cos(ang), 0, sin(ang))
		var lat := Vector3(-dir.z, 0, dir.x) * larg / 2.0
		var p0 := base
		var p1 := base + dir * lung * 0.5 + Vector3(0, lung * 0.12, 0)
		var p2 := base + dir * lung + Vector3(0, -lung * 0.35, 0)
		for seg in [[p0, p1, 0.4, 1.0], [p1, p2, 1.0, 0.15]]:
			var a: Vector3 = seg[0]
			var b: Vector3 = seg[1]
			var la: Vector3 = lat * seg[2]
			var lb: Vector3 = lat * seg[3]
			quad(a - la, a + la, b + lb, b - lb, col)
			quad(b - lb, b + lb, a + la, a - la, col)
	func finestre(c: Vector3, w: float, d: float, piani: int, altezza_piano: float, r := 0.0) -> void:
		# file di finestre scure sui lati lunghi, un filo in fuori dal muro
		var n := maxi(1, int(w / 0.04))
		for p in piani:
			var y := c.y + altezza_piano * (p + 0.35)
			for i in n:
				var x := -w / 2.0 + w * (i + 0.5) / n
				for lato in [-1.0, 1.0]:
					var bs := Basis(Vector3.UP, r)
					var cc := c + bs * Vector3(x, y - c.y, lato * (d / 2.0 + 0.001))
					box(cc, Vector3(0.012, altezza_piano * 0.42, 0.002), FINESTRA, r)
	func fine() -> ArrayMesh:
		return st.commit()

func _crea_prototipi() -> void:
	var F := Color(1, 1, 1, 0)        # facciata (colore dell'istanza)
	var FS := Color(0.82, 0.82, 0.82, 0)   # facciata in ombra (zoccolo)
	# casa coloniale a un piano col tetto di coppi
	var p := Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.14, 0.075, 0.11), F)
	p.box(Vector3(0, 0, 0), Vector3(0.142, 0.012, 0.112), FS)
	p.capanna(Vector3(0, 0.075, 0), 0.14, 0.11, 0.045, COPPI)
	p.finestre(Vector3(0, 0, 0), 0.14, 0.11, 1, 0.075)
	prototipi["casa"] = p.fine()
	# villa: due piani, tetto a padiglione, portico bianco
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.19, 0.13, 0.14), F)
	p.padiglione(Vector3(0, 0.13, 0), 0.19, 0.14, 0.06, COPPI)
	for i in 4:
		p.cilindro(Vector3(-0.075 + i * 0.05, 0, 0.09), 0.006, 0.065, BIANCO, 5)
	p.box(Vector3(0, 0.065, 0.088), Vector3(0.19, 0.01, 0.04), BIANCO)
	p.finestre(Vector3.ZERO, 0.19, 0.14, 2, 0.065)
	prototipi["villa"] = p.fine()
	# palazzina coloniale a tre piani, tetto piano con parapetto bianco
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.13, 0.17, 0.12), F)
	p.box(Vector3(0, 0.17, 0), Vector3(0.136, 0.014, 0.126), BIANCO)
	p.box(Vector3(0, 0.0, 0), Vector3(0.132, 0.03, 0.122), FS)
	p.finestre(Vector3.ZERO, 0.13, 0.12, 3, 0.055)
	prototipi["palazzina"] = p.fine()
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.12, 0.28, 0.12), F)
	p.box(Vector3(0, 0.28, 0), Vector3(0.124, 0.012, 0.124), BIANCO)
	p.finestre(Vector3.ZERO, 0.12, 0.12, 5, 0.055)
	prototipi["palazzina_alta"] = p.fine()
	# baracca di lamiera
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.075, 0.048, 0.065), F)
	p.box(Vector3(0, 0.048, 0), Vector3(0.088, 0.006, 0.078), LAMIERA, 0.0)
	p.box(Vector3(0.012, 0.0, 0.0331), Vector3(0.018, 0.032, 0.002), FINESTRA)
	prototipi["baracca"] = p.fine()
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.07, 0.045, 0.07), F)
	p.capanna(Vector3(0, 0.045, 0), 0.07, 0.07, 0.016, RUGGINE, 0.0, 0.008)
	p.box(Vector3(-0.015, 0.0, 0.0351), Vector3(0.016, 0.03, 0.002), FINESTRA)
	prototipi["baracca_ruggine"] = p.fine()
	# camerata militare
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.2, 0.06, 0.08), F)
	p.capanna(Vector3(0, 0.06, 0), 0.2, 0.08, 0.03, Color(0.42, 0.44, 0.36))
	p.finestre(Vector3.ZERO, 0.2, 0.08, 1, 0.06)
	prototipi["baracca_militare"] = p.fine()
	# bancarella del mercato con il tendone colorato
	p = Pezzi.new()
	for v in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		p.cilindro(Vector3(v.x * 0.03, 0, v.y * 0.025), 0.003, 0.05, TRONCO, 4, -1.0, false)
	p.box(Vector3(0, 0.0, 0), Vector3(0.056, 0.022, 0.046), Color(0.55, 0.40, 0.28))
	p.capanna(Vector3(0, 0.05, 0), 0.064, 0.056, 0.022, F, 0.0, 0.006)
	prototipi["bancarella"] = p.fine()
	# porto: magazzino, container, gru
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.3, 0.1, 0.14), F)
	p.capanna(Vector3(0, 0.1, 0), 0.3, 0.14, 0.03, LAMIERA)
	p.box(Vector3(0, 0, 0.0705), Vector3(0.08, 0.07, 0.002), Color(0.3, 0.3, 0.3))
	prototipi["magazzino"] = p.fine()
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.12, 0.05, 0.05), F)
	p.box(Vector3(0, 0.05, 0), Vector3(0.12, 0.05, 0.05), Color(0.6, 0.62, 0.64), 0.0)
	prototipi["container"] = p.fine()
	p = Pezzi.new()
	var giallo := Color(0.85, 0.66, 0.18)
	for v in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		p.box(Vector3(v.x * 0.03, 0, v.y * 0.03), Vector3(0.008, 0.06, 0.008), giallo)
	p.box(Vector3(0, 0.06, 0), Vector3(0.07, 0.01, 0.07), giallo)
	p.box(Vector3(0, 0.07, 0), Vector3(0.02, 0.42, 0.02), giallo)
	p.box(Vector3(0.1, 0.48, 0), Vector3(0.34, 0.016, 0.016), giallo)
	p.box(Vector3(-0.07, 0.465, 0), Vector3(0.05, 0.03, 0.03), Color(0.35, 0.35, 0.35))
	p.box(Vector3(0.25, 0.37, 0), Vector3(0.003, 0.11, 0.003), Color(0.2, 0.2, 0.2))
	prototipi["gru"] = p.fine()
	# palma: tronco un po' curvo e ciuffo di foglie
	p = Pezzi.new()
	var piega := Vector3(0.018, 0, 0.006)
	var pz := [Vector3.ZERO, Vector3(0.004, 0.11, 0.001), piega * 0.6 + Vector3(0, 0.22, 0), piega + Vector3(0, 0.32, 0)]
	for i in 3:
		var a: Vector3 = pz[i]
		var b: Vector3 = pz[i + 1]
		var r0 := 0.010 - i * 0.002
		var seg := 6
		for k in seg:
			var a0 := TAU * k / seg
			var a1 := TAU * (k + 1) / seg
			var o0 := Vector3(cos(a0), 0, sin(a0))
			var o1 := Vector3(cos(a1), 0, sin(a1))
			p.quad(a + o0 * r0, a + o1 * r0, b + o1 * (r0 - 0.002), b + o0 * (r0 - 0.002), TRONCO)
	var cima: Vector3 = pz[3]
	for k in 8:
		p.foglia(cima, TAU * k / 8.0 + 0.2, 0.13, 0.028, FOGLIE if k % 2 == 0 else FOGLIE2)
	p.cupola(cima + Vector3(0, -0.01, 0), 0.012, Color(0.40, 0.30, 0.15), 5, 2)
	prototipi["palma"] = p.fine()
	# albero tondo
	p = Pezzi.new()
	p.cilindro(Vector3.ZERO, 0.008, 0.06, TRONCO, 5)
	p.cupola(Vector3(0, 0.05, 0), 0.055, FOGLIE, 7, 3)
	prototipi["albero"] = p.fine()
	_crea_monumenti()

func _crea_monumenti() -> void:
	var crema := Color(0.92, 0.86, 0.72, 1)
	var bianco := Color(0.92, 0.90, 0.85, 1)
	var ocra := Color(0.88, 0.72, 0.45, 1)
	var verderame := Color(0.42, 0.62, 0.55, 1)
	# cattedrale coloniale: navata, facciata con due campanili, cupola
	var p := Pezzi.new()
	p.box(Vector3(0, 0, 0.04), Vector3(0.22, 0.17, 0.42), crema)
	p.capanna(Vector3(0, 0.17, 0.04), 0.42, 0.22, 0.08, COPPI, PI / 2.0)
	for lato in [-1.0, 1.0]:
		p.box(Vector3(lato * 0.13, 0, -0.18), Vector3(0.09, 0.36, 0.09), crema)
		p.box(Vector3(lato * 0.13, 0.36, -0.18), Vector3(0.1, 0.012, 0.1), bianco)
		p.box(Vector3(lato * 0.13, 0.372, -0.18), Vector3(0.07, 0.07, 0.07), crema)
		p.box(Vector3(lato * 0.13, 0.39, -0.2155), Vector3(0.03, 0.04, 0.002), FINESTRA)
		p.padiglione(Vector3(lato * 0.13, 0.442, -0.18), 0.07, 0.07, 0.08, COPPI, 0.0, 0.004)
	p.box(Vector3(0, 0, -0.18), Vector3(0.17, 0.26, 0.06), crema)
	p.capanna(Vector3(0, 0.26, -0.18), 0.17, 0.06, 0.06, crema, 0.0, 0.0)
	p.box(Vector3(0, 0, -0.2105), Vector3(0.05, 0.1, 0.002), FINESTRA)
	p.cilindro(Vector3(0, 0.17, 0.12), 0.07, 0.06, crema, 10)
	p.cupola(Vector3(0, 0.23, 0.12), 0.07, COPPI, 10, 4)
	p.cilindro(Vector3(0, 0.3, 0.12), 0.012, 0.04, bianco, 6)
	prototipi["cattedrale"] = p.fine()
	# palazzo presidenziale: lungo, bianco, colonnato e cupola centrale
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.62, 0.16, 0.26), bianco)
	p.box(Vector3(0, 0.16, 0), Vector3(0.63, 0.016, 0.27), crema)
	for lato in [-1.0, 1.0]:
		p.box(Vector3(lato * 0.27, 0, 0), Vector3(0.12, 0.2, 0.3), bianco)
		p.padiglione(Vector3(lato * 0.27, 0.2, 0), 0.12, 0.3, 0.05, COPPI)
	for i in 8:
		p.cilindro(Vector3(-0.14 + i * 0.04, 0, 0.15), 0.008, 0.14, crema, 6)
	p.box(Vector3(0, 0.14, 0.15), Vector3(0.32, 0.02, 0.05), crema)
	p.capanna(Vector3(0, 0.16, 0.15), 0.32, 0.05, 0.04, crema, 0.0, 0.0)
	p.cilindro(Vector3(0, 0.176, 0), 0.07, 0.05, bianco, 12)
	p.cupola(Vector3(0, 0.226, 0), 0.07, verderame, 12, 4)
	p.finestre(Vector3(0, 0, 0), 0.6, 0.26, 2, 0.075)
	prototipi["palazzo"] = p.fine()
	# parlamento: tamburo con grande cupola e ali basse
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.5, 0.12, 0.2), crema)
	p.box(Vector3(0, 0.12, 0), Vector3(0.51, 0.012, 0.21), bianco)
	p.cilindro(Vector3(0, 0, 0), 0.11, 0.2, bianco, 14)
	p.cupola(Vector3(0, 0.2, 0), 0.11, verderame, 14, 5)
	p.cilindro(Vector3(0, 0.31, 0), 0.015, 0.04, bianco, 6)
	for i in 6:
		p.cilindro(Vector3(-0.1 + i * 0.04, 0, 0.12), 0.008, 0.11, bianco, 6)
	p.finestre(Vector3.ZERO, 0.5, 0.2, 2, 0.06)
	prototipi["parlamento"] = p.fine()
	# banca centrale: tempio neoclassico
	p = Pezzi.new()
	p.box(Vector3.ZERO, Vector3(0.3, 0.025, 0.22), bianco)
	p.box(Vector3(0, 0.025, -0.02), Vector3(0.26, 0.14, 0.16), crema)
	for i in 6:
		p.cilindro(Vector3(-0.11 + i * 0.044, 0.025, 0.085), 0.01, 0.14, bianco, 6)
	p.box(Vector3(0, 0.165, 0.0), Vector3(0.28, 0.02, 0.21), bianco)
	p.capanna(Vector3(0, 0.185, 0.0), 0.28, 0.21, 0.05, bianco, PI / 2.0, 0.0)
	prototipi["banca"] = p.fine()
	# stazione radio: palazzina e traliccio con l'antenna
	p = Pezzi.new()
	p.box(Vector3(0.06, 0, 0.05), Vector3(0.12, 0.08, 0.09), ocra)
	p.box(Vector3(0.06, 0.08, 0.05), Vector3(0.124, 0.01, 0.094), bianco)
	var rosso := Color(0.75, 0.22, 0.18)
	for i in 5:
		p.cilindro(Vector3(-0.04, i * 0.11, -0.03), 0.03 - i * 0.005, 0.11, rosso if i % 2 == 0 else bianco, 4, 0.025 - i * 0.005, false)
	p.cilindro(Vector3(-0.04, 0.55, -0.03), 0.004, 0.08, rosso, 4)
	prototipi["radio"] = p.fine()
	# stazione ferroviaria: corpo coloniale con torre dell'orologio e tettoia a volta
	p = Pezzi.new()
	p.box(Vector3(0, 0, -0.08), Vector3(0.46, 0.12, 0.12), ocra)
	p.box(Vector3(0, 0.12, -0.08), Vector3(0.47, 0.012, 0.13), bianco)
	p.box(Vector3(0, 0, -0.08), Vector3(0.09, 0.27, 0.09), ocra)
	p.padiglione(Vector3(0, 0.27, -0.08), 0.09, 0.09, 0.06, COPPI)
	p.cilindro(Vector3(0, 0.215, -0.126), 0.025, 0.002, bianco, 10)
	for i in 8:
		var a0 := PI * i / 8.0
		var a1 := PI * (i + 1) / 8.0
		var r := 0.12
		var y0 := Vector3(0, sin(a0) * r * 0.8, cos(a0) * r)
		var y1 := Vector3(0, sin(a1) * r * 0.8, cos(a1) * r)
		p.quad(Vector3(-0.21, 0, 0.1) + y1, Vector3(0.21, 0, 0.1) + y1, Vector3(0.21, 0, 0.1) + y0, Vector3(-0.21, 0, 0.1) + y0, Color(0.45, 0.5, 0.52))
		p.quad(Vector3(0.21, 0, 0.1) + y0, Vector3(0.21, 0, 0.1) + y1, Vector3(-0.21, 0, 0.1) + y1, Vector3(-0.21, 0, 0.1) + y0, Color(0.35, 0.38, 0.4))
	p.finestre(Vector3(0, 0, -0.08), 0.46, 0.12, 1, 0.1)
	prototipi["stazione"] = p.fine()
	# forte della caserma: mura con torrette agli angoli e cortile
	p = Pezzi.new()
	var sabbia := Color(0.72, 0.66, 0.50, 1)
	var l := 0.42
	for v in [[Vector3(0, 0, -l / 2.0), Vector3(l, 0.08, 0.025)], [Vector3(0, 0, l / 2.0), Vector3(l, 0.08, 0.025)],
		[Vector3(-l / 2.0, 0, 0), Vector3(0.025, 0.08, l)], [Vector3(l / 2.0, 0, 0), Vector3(0.025, 0.08, l)]]:
		p.box(v[0], v[1], sabbia)
	for v in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		p.box(Vector3(v.x * l / 2.0, 0, v.y * l / 2.0), Vector3(0.06, 0.12, 0.06), sabbia)
		p.box(Vector3(v.x * l / 2.0, 0.12, v.y * l / 2.0), Vector3(0.066, 0.012, 0.066), Color(0.6, 0.55, 0.42))
	p.box(Vector3(0, 0, -0.09), Vector3(0.22, 0.07, 0.07), Color(0.56, 0.56, 0.42))
	p.capanna(Vector3(0, 0.07, -0.09), 0.22, 0.07, 0.03, Color(0.42, 0.44, 0.36))
	p.cilindro(Vector3(0.1, 0, 0.1), 0.004, 0.3, Color(0.8, 0.8, 0.8), 4)
	prototipi["forte"] = p.fine()
	# università: chiostro attorno a un cortile con una palma
	p = Pezzi.new()
	var bc := Color(0.88, 0.84, 0.74, 1)
	for v in [[Vector3(0, 0, -0.16), Vector3(0.38, 0.11, 0.07)], [Vector3(0, 0, 0.16), Vector3(0.38, 0.11, 0.07)],
		[Vector3(-0.16, 0, 0), Vector3(0.07, 0.11, 0.25)], [Vector3(0.16, 0, 0), Vector3(0.07, 0.11, 0.25)]]:
		p.box(v[0], v[1], bc)
	p.capanna(Vector3(0, 0.11, -0.16), 0.38, 0.07, 0.035, COPPI)
	p.capanna(Vector3(0, 0.11, 0.16), 0.38, 0.07, 0.035, COPPI)
	p.capanna(Vector3(-0.16, 0.11, 0), 0.25, 0.07, 0.035, COPPI, PI / 2.0)
	p.capanna(Vector3(0.16, 0.11, 0), 0.25, 0.07, 0.035, COPPI, PI / 2.0)
	p.box(Vector3(0, 0, -0.16), Vector3(0.08, 0.2, 0.08), bc)
	p.padiglione(Vector3(0, 0.2, -0.16), 0.08, 0.08, 0.06, COPPI)
	p.cilindro(Vector3(0, 0, 0), 0.03, 0.01, Color(0.4, 0.6, 0.75), 8)
	prototipi["universita"] = p.fine()

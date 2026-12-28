class_name Pianta
## La pianta della città nuova, usata solo dalla vista 3D (la 2D resta il tabellone originale).
## Stesse aree e stessi collegamenti del regolamento, forme compatte e larghe per le pedine.
## Coordinate nello stesso riferimento della mappa originale (3861×2599 px).

static var _d := {}
static var _poli := {}

static func dati() -> Dictionary:
	if _d.is_empty():
		var f := FileAccess.open("res://assets/pianta3d.json", FileAccess.READ)
		if f:
			_d = JSON.parse_string(f.get_as_text())
	return _d

static func centro(a: String) -> Vector2:
	var d := dati()
	if d.has(a):
		return Vector2(d[a]["c"][0], d[a]["c"][1])
	return Vector2(Dati.AREE[a]["p"][0], Dati.AREE[a]["p"][1])

static func poligono(a: String) -> PackedVector2Array:
	if _poli.has(a):
		return _poli[a]
	var r := PackedVector2Array()
	var d := dati()
	if d.has(a):
		for q in d[a]["poly"]:
			r.append(Vector2(q[0], q[1]))
	_poli[a] = r
	return r

## dove va il nome dell'area (rettangolo del cartellino dipinto sul tabellone)
static func cartellino(a: String) -> Rect2:
	var d := dati()
	if d.has(a) and d[a].has("cart"):
		var c: Array = d[a]["cart"]
		return Rect2(c[0], c[1], c[2], c[3])
	return Rect2(centro(a), Vector2.ZERO)

## n posti per le pile di pedine: prima il centro, poi gli altri spazi larghi
static func posti_area(a: String, n: int) -> Array:
	var d := dati()
	var r := []
	if d.has(a):
		for q in d[a]["posti"]:
			if r.size() >= n:
				break
			r.append(Vector2(q[0], q[1]))
	var c := centro(a)
	var i := 0
	while r.size() < n:
		# più pile dei posti larghi: in giro attorno al centro, strette
		var ang := TAU * i / 6.0
		r.append(c + Vector2(cos(ang), sin(ang)) * (95.0 + 40.0 * (i / 6)))
		i += 1
	return r

static func area_in(p: Vector2) -> String:
	var piccole := []
	var grandi := []
	for a in Dati.AREE:
		var pv := poligono(a)
		if pv.size() > 2 and Geometry2D.is_point_in_polygon(p, pv):
			if Dati.AREE[a]["t"] in ["ambasciata", "polizia"]:
				piccole.append(a)
			else:
				grandi.append(a)
	if not piccole.is_empty():
		return piccole[0]
	if not grandi.is_empty():
		return grandi[0]
	return ""

static func in_citta(p: Vector2) -> bool:
	return area_in(p) != ""

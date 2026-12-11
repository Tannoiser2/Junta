class_name Mappa3D
extends Control
## Il tabellone in 3D: la mappa stesa sul tavolo e le pedine come gettoni spessi impilati (una pila per gruppo).
## Le pedine stanno ferme sul tavolo con il loro orientamento (niente rotazioni verso la camera).
## Mouse: trascina = sposta, tasto destro = ruota/inclina, rotella = zoom.
## Tocco (iPad): un dito sposta, due dita pizzicano per lo zoom e ruotano.

signal area_cliccata(a: String)

const LARGO := 14.0
var ALTO := LARGO * Dati.MAPPA_H / Dati.MAPPA_W
const R := 0.25         # raggio di un gettone
const SPESSORE := 0.045

var vp: SubViewport
var cam: Camera3D
var radice: Node3D
var centro := Vector3(0, 0, 0.3)
var dist := 11.0
var yaw := 0.0
var pitch := 1.05
var tocchi := {}
var premuto := Vector2.ZERO
var trascinato := false
var P := {}
var pile := {}          # chiave gruppo -> {nodo, dest}
var mat_ped := {}
var mat_fam := {}
var evid: Array = []
var anelli: Array = []
var segnalini := {}
var t := 0.0
var lampi: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cont)
	cont.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.gui_disable_input = true
	cont.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.065, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.86, 0.8)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	# luce morbida, senza bianchi bruciati
	var sole := DirectionalLight3D.new()
	sole.rotation_degrees = Vector3(-55, 30, 0)
	sole.light_energy = 0.48
	sole.light_color = Color(1.0, 0.95, 0.88)
	sole.shadow_enabled = true
	sole.shadow_opacity = 0.5
	vp.add_child(sole)
	var legno := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(70, 70)
	legno.mesh = pl
	var ml := StandardMaterial3D.new()
	ml.albedo_color = Color(0.2, 0.12, 0.07)
	ml.roughness = 1.0
	ml.metallic_specular = 0.0
	legno.material_override = ml
	legno.position.y = -0.02
	vp.add_child(legno)
	var piano := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(LARGO, ALTO)
	piano.mesh = pm
	var mm := StandardMaterial3D.new()
	mm.albedo_texture = load("res://assets/img/mappa.webp")
	mm.roughness = 1.0
	mm.metallic_specular = 0.0
	mm.albedo_color = Color(0.93, 0.93, 0.93)
	piano.material_override = mm
	vp.add_child(piano)
	radice = Node3D.new()
	vp.add_child(radice)
	for k in Dati.PEDINE:
		mat_ped[k] = _mat_tex("res://assets/img/pedine/%s.webp" % k)
	mat_ped["cannoniera"] = _mat_tex("res://assets/img/pedine/cannoniera.webp")
	mat_ped["attacco_aereo"] = _mat_tex("res://assets/img/pedine/attacco_aereo.webp")
	for f in Dati.FAMIGLIE:
		var m := StandardMaterial3D.new()
		m.albedo_color = Dati.COLORI_FAMIGLIE[f]
		m.roughness = 0.8
		mat_fam[f] = m
	var grigio := StandardMaterial3D.new()
	grigio.albedo_color = Color(0.45, 0.43, 0.4)
	grigio.roughness = 0.9
	mat_fam[""] = grigio
	cam = Camera3D.new()
	cam.fov = 40
	vp.add_child(cam)
	_camera()

func _mat_tex(p: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(p)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 0.85
	m.metallic_specular = 0.1
	return m

func px3(p: Vector2) -> Vector3:
	return Vector3((p.x / Dati.MAPPA_W - 0.5) * LARGO, 0.0, (p.y / Dati.MAPPA_H - 0.5) * ALTO)

func p3px(v: Vector3) -> Vector2:
	return Vector2((v.x / LARGO + 0.5) * Dati.MAPPA_W, (v.z / ALTO + 0.5) * Dati.MAPPA_H)

func _pila(tipo: String, fam_: String, quante: int) -> Node3D:
	var n := Node3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = R
	cil.bottom_radius = R
	cil.height = SPESSORE
	cil.radial_segments = 24
	var q := QuadMesh.new()
	q.size = Vector2(R * 2.0, R * 2.0)
	for i in mini(quante, 8):
		var d := MeshInstance3D.new()
		d.mesh = cil
		d.material_override = mat_fam.get(fam_, mat_fam[""])
		d.position.y = SPESSORE * (i + 0.5)
		n.add_child(d)
	var top := MeshInstance3D.new()
	top.mesh = q
	top.material_override = mat_ped.get(tipo)
	top.rotation_degrees.x = -90
	top.position.y = SPESSORE * mini(quante, 8) + 0.002
	n.add_child(top)
	if quante > 1:
		var l := Label3D.new()
		l.text = "%d" % quante
		l.font = load("res://assets/font/Oswald.ttf")
		l.font_size = 64
		l.pixel_size = 0.005
		l.modulate = Color(0.1, 0.08, 0.06)
		l.outline_modulate = Color(0.98, 0.93, 0.8)
		l.outline_size = 16
		l.rotation_degrees.x = -90
		l.position = Vector3(R * 0.85, top.position.y + 0.01, -R * 0.85)
		n.add_child(l)
	return n

func aggiorna(p: Dictionary) -> void:
	P = p
	if radice == null:
		return
	var nuove := {}
	var pres: int = P.get("pres", -1)
	# gruppi come in 2D
	var gruppi := {}
	for u in P.get("un", []):
		if u["a"] == "":
			continue
		var k := "%s|%d|%s" % [u["a"], int(u["c"]), u["t"]]
		if not gruppi.has(k):
			gruppi[k] = []
		gruppi[k].append(int(u["id"]))
	var per_area := {}
	for k in gruppi:
		var a: String = k.split("|")[0]
		if not per_area.has(a):
			per_area[a] = []
		per_area[a].append(k)
	for a in per_area:
		var ks: Array = per_area[a]
		ks.sort()
		var base := Vector2(Dati.AREE[a]["p"][0], Dati.AREE[a]["p"][1])
		var nn := ks.size()
		for i in nn:
			var riga := i / 4
			var col := i % 4
			var nr := mini(4, nn - riga * 4)
			var pp := base + Vector2((col - (nr - 1) / 2.0) * 150.0, -30.0 + riga * 150.0)
			var k: String = ks[i]
			var pz := k.split("|")
			var capo := int(pz[1])
			var f := ""
			if capo >= 0 and capo < P["g"].size():
				f = P["g"][capo]["f"]
			# la chiave della pila segue le unità (così si vede il movimento)
			var chiave := "%d|%s|%d" % [capo, pz[2], gruppi[k][0]]
			var quante: int = gruppi[k].size()
			var x = pile.get(chiave)
			if x == null or x["q"] != quante or x["f"] != f:
				var vecchia: Vector3 = x["n"].position if x != null else px3(pp)
				if x != null:
					x["n"].queue_free()
				var nodo := _pila(pz[2], f, quante)
				nodo.position = vecchia
				radice.add_child(nodo)
				x = {"n": nodo, "q": quante, "f": f}
			x["d"] = px3(pp)
			nuove[chiave] = x
	for k in pile:
		if not nuove.has(k):
			pile[k]["n"].queue_free()
	pile = nuove
	_fuori_mappa()
	_segnalini()

func _fuori_mappa() -> void:
	for k in segnalini.keys():
		if str(k).begins_with("fuori"):
			segnalini[k].queue_free()
			segnalini.erase(k)
	if int(P.get("fg", -1)) < 0:
		return
	var pp := Dati.POSTI_FUORI
	var lista := [["cannoniera", pp["cannoniera"]]]
	if not P.get("para", false):
		lista.append(["paracadutisti", pp["paracadutisti"]])
	if not P.get("sbarc", false):
		lista.append(["marines", pp["marines"]])
	for i in int(P.get("aerei", 3)):
		lista.append(["attacco_aereo", pp["aereo%d" % (i + 1)]])
	var i := 0
	for x in lista:
		var n := _pila(x[0], "", 1)
		n.position = px3(Vector2(x[1][0], x[1][1]))
		radice.add_child(n)
		segnalini["fuori%d" % i] = n
		i += 1

func _segnalini() -> void:
	var f: int = P.get("fase", 0)
	_gettone("fase", Dati.TRACCIATO_POLITICO[f - 1] if f >= 1 and f <= 9 else [], Color(0.8, 0.15, 0.1))
	var fg: int = P.get("fg", -1)
	_gettone("golpe", Dati.TRACCIATO_GOLPE[mini(fg, 7)] if fg >= 0 else [], Color(0.1, 0.45, 0.15))

func _gettone(nome: String, q: Array, c: Color) -> void:
	if not segnalini.has(nome):
		var n := MeshInstance3D.new()
		var cil := CylinderMesh.new()
		cil.top_radius = 0.07
		cil.bottom_radius = 0.07
		cil.height = 0.05
		n.mesh = cil
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.5
		n.material_override = m
		radice.add_child(n)
		segnalini[nome] = n
	var nn: MeshInstance3D = segnalini[nome]
	nn.visible = not q.is_empty()
	if not q.is_empty():
		nn.position = px3(Vector2(q[0], q[1] + 42)) + Vector3(0, 0.025, 0)

func evidenzia(aree: Array) -> void:
	evid = aree
	if radice == null:
		return
	for a in anelli:
		a.queue_free()
	anelli = []
	for a in aree:
		if not Dati.AREE.has(a):
			continue
		var n := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.42
		tm.outer_radius = 0.5
		n.mesh = tm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.82, 0.2)
		m.emission_enabled = true
		m.emission = Color(0.6, 0.45, 0.05)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		n.material_override = m
		n.scale = Vector3(1, 0.2, 1)
		n.position = px3(Vector2(Dati.AREE[a]["p"][0], Dati.AREE[a]["p"][1] + 40)) + Vector3(0, 0.02, 0)
		radice.add_child(n)
		anelli.append(n)

func lampo(a: String, colore := Color(1, 0.4, 0.1)) -> void:
	if radice == null or not Dati.AREE.has(a):
		return
	var n := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.3
	s.height = 0.6
	n.mesh = s
	var m := StandardMaterial3D.new()
	m.albedo_color = colore
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	n.material_override = m
	n.position = px3(Vector2(Dati.AREE[a]["p"][0], Dati.AREE[a]["p"][1] + 40)) + Vector3(0, 0.2, 0)
	radice.add_child(n)
	lampi.append([n, 0.0])

func _process(d: float) -> void:
	t += d
	for k in pile:
		var x: Dictionary = pile[k]
		var nn: Node3D = x["n"]
		var dest: Vector3 = x.get("d", nn.position)
		if nn.position.distance_to(dest) > 0.002:
			nn.position = nn.position.lerp(dest, min(1.0, d * 3.5))
			# un piccolo salto mentre si sposta
			nn.position.y = 0.0
	for a in anelli:
		var s := 1.0 + 0.08 * sin(t * 5.0)
		a.scale = Vector3(s, 0.2, s)
	for l in lampi:
		l[1] += d
		var k: float = l[1] / 1.1
		l[0].scale = Vector3.ONE * (1.0 + k * 4.0)
		l[0].material_override.albedo_color.a = 0.7 * (1.0 - k)
	for l in lampi.filter(func(l): return l[1] >= 1.1):
		l[0].queue_free()
	lampi = lampi.filter(func(l): return l[1] < 1.1)

func _camera() -> void:
	dist = clamp(dist, 2.5, 22.0)
	pitch = clamp(pitch, 0.35, 1.5)
	centro.x = clamp(centro.x, -LARGO / 2.0, LARGO / 2.0)
	centro.z = clamp(centro.z, -ALTO / 2.0, ALTO / 2.0)
	cam.position = centro + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.look_at(centro, Vector3.UP)

func _sposta(rel: Vector2) -> void:
	var k := dist * 0.0016
	var destra := Vector3(cos(yaw), 0, -sin(yaw))
	var avanti := Vector3(sin(yaw), 0, cos(yaw))
	centro -= destra * rel.x * k
	centro -= avanti * rel.y * k
	_camera()

func _clic(p: Vector2) -> void:
	var scala := Vector2(vp.size) / size if size.x > 0 else Vector2.ONE
	var q := p * scala
	var o := cam.project_ray_origin(q)
	var dd := cam.project_ray_normal(q)
	if absf(dd.y) < 0.0001:
		return
	var tt := -o.y / dd.y
	var hit := o + dd * tt
	var a := Dati.area_vicina(p3px(hit), 260.0)
	if a != "":
		area_cliccata.emit(a)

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
				dist *= prima.length() / dopo.length()
				yaw -= prima.angle_to(dopo)
			trascinato = true
			tocchi[e.index] = e.position
			_camera()
		else:
			if e.position.distance_to(premuto) > 12.0:
				trascinato = true
			tocchi[e.index] = e.position
			_sposta(e.relative)
		accept_event()
	elif e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			dist *= 0.92
			_camera()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			dist *= 1.08
			_camera()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				premuto = e.position
				trascinato = false
			elif not trascinato:
				_clic(e.position)
	elif e is InputEventMouseMotion and e.device != InputEvent.DEVICE_ID_EMULATION:
		if e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw -= e.relative.x * 0.006
			pitch += e.relative.y * 0.005
			_camera()
		elif e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if e.position.distance_to(premuto) > 6.0:
				trascinato = true
			_sposta(e.relative)
	elif e is InputEventMagnifyGesture:
		dist /= e.factor
		_camera()
	elif e is InputEventPanGesture:
		_sposta(-e.delta * 12.0)

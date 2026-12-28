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
var tocco := ToccoMappa.new()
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
var bandiere := {}      # "area|parte" -> nodo
var tex_bandiera := {}
var scene: Array = []   # aerei e cannonate in corso
var dadi: Array = []    # dadi che rotolano sul tavolo: {n, da, a, q0, q1, asse, t, dur}
var tex_facce := {}
var sagome := {}        # meeple: nome -> {r, p}
var mesh_meeple := {}
var mat_meeple := {}
var tex_fam := {}
var modelli := {}
var mat_shader: Shader
var citta: Citta3D
var mostra_citta := true

const SHADER_BANDIERA := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, filter_linear;
uniform float fase = 0.0;
void vertex() {
	float x = UV.x;
	VERTEX.z += sin(TIME * 5.0 + x * 6.0 + fase) * 0.08 * x;
	VERTEX.y += sin(TIME * 3.0 + x * 4.0 + fase) * 0.015 * x;
}
void fragment() {
	vec4 c = texture(tex, UV);
	ALBEDO = c.rgb * (0.85 + 0.15 * sin(TIME * 5.0 + UV.x * 6.0));
	ROUGHNESS = 0.9;
}
"""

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
	mm.albedo_texture = load("res://assets/img/tavola3d.webp")
	mm.roughness = 1.0
	mm.metallic_specular = 0.0
	mm.albedo_color = Color(0.93, 0.93, 0.93)
	piano.material_override = mm
	vp.add_child(piano)
	# la città in miniatura: case coloniali, baracche, palme, monumenti
	citta = Citta3D.new()
	vp.add_child(citta)
	citta.costruisci()
	citta.visible = mostra_citta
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

## la bandiera disegnata pixel per pixel (verde-giallo-verde con la banana, o rosso-nero con la stella)
func _texture_bandiera(parte: String) -> Texture2D:
	if tex_bandiera.has(parte):
		return tex_bandiera[parte]
	var w := 160
	var h := 96
	var im := Image.create(w, h, false, Image.FORMAT_RGB8)
	var stella := PackedVector2Array()
	for i in 10:
		var ang := -PI / 2.0 + i * PI / 5.0
		var rr := 26.0 if i % 2 == 0 else 11.0
		stella.append(Vector2(w / 2.0, h / 2.0) + Vector2(cos(ang), sin(ang)) * rr)
	for y in h:
		for x in w:
			var c: Color
			if parte == "r":
				c = Bandiere.ROSSO if float(y) / h < 1.0 - float(x) / w else Bandiere.NERO
				if Geometry2D.is_point_in_polygon(Vector2(x, y), stella):
					c = Color.WHITE
			else:
				c = Bandiere.GIALLO if y >= h / 3 and y < 2 * h / 3 else Bandiere.VERDE
				var p := Vector2(x - w / 2.0, y - h / 2.0)
				if p.y > -4 and p.length() < 22 and (p + Vector2(0, 12)).length() > 20:
					c = Color(0.45, 0.3, 0.1)
			im.set_pixel(x, y, c)
	var tx := ImageTexture.create_from_image(im)
	tex_bandiera[parte] = tx
	return tx

func _bandiera(parte: String, grande: bool) -> Node3D:
	var n := Node3D.new()
	var asta := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.02
	cil.bottom_radius = 0.025
	cil.height = 0.8 if grande else 0.62
	asta.mesh = cil
	var ma := StandardMaterial3D.new()
	ma.albedo_color = Color(0.35, 0.25, 0.15)
	asta.material_override = ma
	asta.position.y = cil.height / 2.0
	n.add_child(asta)
	var tela := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.48 if grande else 0.36, 0.29 if grande else 0.22)
	pm.subdivide_width = 12
	pm.orientation = PlaneMesh.FACE_Z
	tela.mesh = pm
	if mat_shader == null:
		mat_shader = Shader.new()
		mat_shader.code = SHADER_BANDIERA
	var sm := ShaderMaterial.new()
	sm.shader = mat_shader
	sm.set_shader_parameter("tex", _texture_bandiera(parte))
	sm.set_shader_parameter("fase", randf() * 6.0)
	tela.material_override = sm
	tela.position = Vector3(pm.size.x / 2.0 + 0.012, cil.height - pm.size.y / 2.0 - 0.01, 0)
	n.add_child(tela)
	return n

func parte_di(c: int) -> String:
	if c < 0 or c >= P.get("g", []).size():
		return ""
	var pt: Dictionary = P.get("parti", {})
	if pt.has(c):
		return pt[c]
	if c == int(P.get("pres", -1)):
		return "p"
	return "r" if P["g"][c]["r"] else "p"

func _aggiorna_bandiere() -> void:
	var vuole := {}
	if int(P.get("fg", -1)) >= 0:
		for u in P.get("un", []):
			if u["a"] == "":
				continue
			var pt := parte_di(int(u["c"]))
			if pt != "":
				vuole["%s|%s" % [u["a"], pt]] = true
		for a in Dati.CENTRI_POTERE:
			var c := false
			for k in vuole:
				if k.begins_with(a + "|"):
					c = true
			if not c:
				vuole[a + "|p"] = true
	for k in bandiere.keys():
		if not vuole.has(k):
			bandiere[k].queue_free()
			bandiere.erase(k)
	for k in vuole:
		if bandiere.has(k):
			continue
		var pz: PackedStringArray = k.split("|")
		var a := pz[0]
		var pc := Dati.CENTRI_POTERE.has(a)
		var n := _bandiera(pz[1], pc)
		var off := Vector2(-110, -170) + (Vector2(200, 0) if pz[1] == "r" else Vector2.ZERO)
		n.position = px3(Pianta.centro(a) + off)
		radice.add_child(n)
		bandiere[k] = n

## bombardamenti: un aereo attraversa il tavolo e sgancia le bombe; la cannoniera spara tre colpi ad arco
func bombarda_effetto(a: String, arma: String) -> void:
	if radice == null or not Dati.AREE.has(a):
		return
	var b := px3(Pianta.centro(a) + Vector2(0, 40))
	var e := {"tipo": arma, "b": b, "t": 0.0, "nodi": [], "scoppi": {}}
	if arma == "aereo":
		var aereo := _modello("aereo", 1.3)
		aereo.rotation.y = PI   # il muso del modello guarda verso -X, l'aereo vola verso +X
		radice.add_child(aereo)
		e["nodi"].append(aereo)
		for i in 6:
			var bomba := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.06
			sm.height = 0.15
			bomba.mesh = sm
			bomba.material_override = _mat_colore(Color(0.12, 0.12, 0.12))
			bomba.visible = false
			radice.add_child(bomba)
			e["nodi"].append(bomba)
	else:
		for i in 3:
			var palla := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.07
			sm.height = 0.14
			palla.mesh = sm
			palla.material_override = _mat_colore(Color(0.15, 0.13, 0.12))
			palla.visible = false
			radice.add_child(palla)
			e["nodi"].append(palla)
	scene.append(e)

func _mat_colore(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	return m

func _modello_aereo() -> Node3D:
	var n := Node3D.new()
	var verde := _mat_colore(Color(0.36, 0.42, 0.32))
	var parti := [[Vector3(0.9, 0.12, 0.12), Vector3.ZERO], [Vector3(0.22, 0.03, 1.1), Vector3(0.05, 0.0, 0)],
		[Vector3(0.12, 0.02, 0.4), Vector3(-0.4, 0.0, 0)], [Vector3(0.12, 0.2, 0.02), Vector3(-0.4, 0.1, 0)]]
	for p in parti:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[0]
		m.mesh = bm
		m.material_override = verde
		m.position = p[1]
		n.add_child(m)
	for z in [-0.42, 0.42]:
		var coc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.04
		cm.bottom_radius = 0.04
		cm.height = 0.01
		coc.mesh = cm
		coc.material_override = _mat_colore(Color(0.8, 0.15, 0.1))
		coc.position = Vector3(0.05, 0.02, z)
		n.add_child(coc)
	return n

func _scene(d: float) -> void:
	for e in scene:
		e["t"] += d * 0.68   # più lente: si deve vedere bene l'aereo che passa
		var tt: float = e["t"]
		var b: Vector3 = e["b"]
		if e["tipo"] == "aereo":
			var aereo: Node3D = e["nodi"][0]
			var x := lerpf(b.x - 9.0, b.x + 9.0, tt / 3.0)
			aereo.position = Vector3(x, 1.8, b.z)
			for i in 6:
				var t0 := 1.2 + i * 0.1
				var bomba: MeshInstance3D = e["nodi"][i + 1]
				var k := (tt - t0) / 0.45
				var punto := b + Vector3((i - 2.5) * 0.18, 0, sin(i * 2.3) * 0.15)
				bomba.visible = k > 0.0 and k < 1.0
				if bomba.visible:
					var da := Vector3(lerpf(b.x - 9.0, b.x + 9.0, t0 / 3.0), 1.7, b.z)
					bomba.position = da.lerp(punto, k)
				if k >= 1.0 and not e["scoppi"].has(i):
					e["scoppi"][i] = true
					_scoppio(punto)
		else:
			var g := px3(Vector2(Dati.POSTI_FUORI["cannoniera"][0] + 102.0, Dati.POSTI_FUORI["cannoniera"][1] - 68.0)) + Vector3(0, 0.25, 0)
			for i in 3:
				var t0 := i * 0.3
				var k := (tt - t0) / 1.0
				var palla: MeshInstance3D = e["nodi"][i]
				var punto := b + Vector3((i - 1) * 0.25, 0, (i % 2) * 0.12)
				palla.visible = k > 0.0 and k < 1.0
				if palla.visible:
					palla.position = g.lerp(punto, k) + Vector3(0, sin(PI * k) * 2.0, 0)
				if tt > t0 and not e["scoppi"].has("b%d" % i):
					e["scoppi"]["b%d" % i] = true
					_scoppio(g + Vector3(-0.2, 0.05, 0), 0.5)
				if k >= 1.0 and not e["scoppi"].has(i):
					e["scoppi"][i] = true
					_scoppio(punto)
	for e in scene.filter(func(e): return e["t"] >= 3.4):
		for nd in e["nodi"]:
			nd.queue_free()
	scene = scene.filter(func(e): return e["t"] < 3.4)

func _scoppio(p: Vector3, scala := 1.0) -> void:
	var n := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.28 * scala
	s.height = 0.56 * scala
	n.mesh = s
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.55, 0.12)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	n.material_override = m
	n.position = p + Vector3(0, 0.08, 0)
	radice.add_child(n)
	lampi.append([n, 0.0])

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

# ------------------------------------------------------------------ meeple: figure scontornate, spesse 5 mm
const ALTEZZA_MEEPLE := 0.3
const SPESSORE_MEEPLE := 0.05      # in scala: un meeple di 3 cm spesso 5 mm
const FIGURE := {"brigata1": 6, "brigata2": 6, "brigata3": 6, "polizia": 6, "paracadutisti": 6, "marines": 6,
	"guardia": 4, "guardie_banca": 4, "milizia": 4, "lega": 4, "studenti": 3, "rivoltosi": 3, "dimostranti": 3, "scioperanti": 3}

func _carica_sagome() -> void:
	if not sagome.is_empty():
		return
	var f := FileAccess.open("res://assets/img/meeple/sagome.json", FileAccess.READ)
	if f:
		sagome = JSON.parse_string(f.get_as_text())

func _varianti(tipo: String) -> Array:
	_carica_sagome()
	var r := []
	for k in ["a", "b", "c"]:
		if sagome.has(tipo + "_" + k):
			r.append(tipo + "_" + k)
	return r

## la figura estrusa: faccia davanti e dietro col disegno, il bordo spesso colorato come il disegno
func _mesh_meeple(nome: String) -> ArrayMesh:
	if mesh_meeple.has(nome):
		return mesh_meeple[nome]
	var sg: Dictionary = sagome[nome]
	var rap: float = sg["r"]
	var h := ALTEZZA_MEEPLE
	var w := h * rap
	var poli := PackedVector2Array()
	for q in sg["p"]:
		poli.append(Vector2(q[0], q[1]))
	var tri := Geometry2D.triangulate_polygon(poli)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t2 := SPESSORE_MEEPLE / 2.0
	var pos := func(q: Vector2, z: float) -> Vector3: return Vector3((q.x - 0.5) * w, (1.0 - q.y) * h, z)
	# davanti (+Z) e dietro (-Z, specchiato)
	for i in range(0, tri.size(), 3):
		for j in [0, 2, 1]:
			var q: Vector2 = poli[tri[i + j]]
			st.set_normal(Vector3.BACK)
			st.set_uv(q)
			st.add_vertex(pos.call(q, t2))
		for j in [0, 1, 2]:
			var q: Vector2 = poli[tri[i + j]]
			st.set_normal(Vector3.FORWARD)
			st.set_uv(Vector2(q.x, q.y))
			st.add_vertex(pos.call(q, -t2))
	# il bordo: un quadrilatero per lato, col colore del disegno lì vicino (un po' più scuro nel materiale)
	var n := poli.size()
	var verso := 1.0 if Geometry2D.is_polygon_clockwise(poli) else -1.0
	for i in n:
		var q0: Vector2 = poli[i]
		var q1: Vector2 = poli[(i + 1) % n]
		var dir := (q1 - q0)
		var nor := Vector3(dir.y * h, dir.x * w, 0).normalized() * verso
		var a0: Vector3 = pos.call(q0, t2)
		var a1: Vector3 = pos.call(q1, t2)
		var b0: Vector3 = pos.call(q0, -t2)
		var b1: Vector3 = pos.call(q1, -t2)
		for v in [[a0, q0], [b0, q0], [a1, q1], [a1, q1], [b0, q0], [b1, q1]]:
			st.set_normal(nor)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	var m := st.commit()
	# se il lato è venuto rovesciato, il materiale disegna comunque le due facce
	mesh_meeple[nome] = m
	return m

func _mat_meeple(nome: String) -> StandardMaterial3D:
	if not mat_meeple.has(nome):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/img/meeple/%s.webp" % nome)
		m.roughness = 0.75
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat_meeple[nome] = m
	return mat_meeple[nome]

## la bandierina di famiglia: il colore della famiglia con il suo simbolo
## la bandiera quadrata della famiglia: il selfie (o il ritratto del capofamiglia) a tutta tela, con un bordino del colore della famiglia
func _texture_famiglia(fam_: String) -> Texture2D:
	if tex_fam.has(fam_):
		return tex_fam[fam_]
	var lato := 128
	var c: Color = Dati.COLORI_FAMIGLIE.get(fam_, Color(0.5, 0.5, 0.5))
	var im := Image.create(lato, lato, false, Image.FORMAT_RGBA8)
	im.fill(c)
	var foto: Image = null
	if selfie_fam.has(fam_):
		foto = selfie_fam[fam_].duplicate()
	else:
		var t: Texture2D = load("res://assets/img/famiglie_quadri/%s.webp" % fam_)
		if t:
			foto = t.get_image()
	if foto:
		foto.decompress()
		foto.convert(Image.FORMAT_RGBA8)
		var l2 := mini(foto.get_width(), foto.get_height())
		foto = foto.get_region(Rect2i((foto.get_width() - l2) / 2, (foto.get_height() - l2) / 2, l2, l2))
		var b := 6
		foto.resize(lato - 2 * b, lato - 2 * b, Image.INTERPOLATE_BILINEAR)
		im.blit_rect(foto, Rect2i(0, 0, lato - 2 * b, lato - 2 * b), Vector2i(b, b))
	tex_fam[fam_] = ImageTexture.create_from_image(im)
	return tex_fam[fam_]

var mat_band := {}       # fam -> [ShaderMaterial] delle bandierine (per cambiare il disegno con il selfie)
var selfie_fam := {}    # fam -> Image del selfie del giocatore

## il selfie del giocatore va sulle bandierine della sua famiglia
func imposta_selfie(fam_: String, im: Image) -> void:
	selfie_fam[fam_] = im
	tex_fam.erase(fam_)
	var t := _texture_famiglia(fam_)
	for m in mat_band.get(fam_, []):
		if is_instance_valid(m):
			m.set_shader_parameter("tex", t)

func _bandierina(fam_: String) -> Node3D:
	var n := Node3D.new()
	var asta := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.008
	cil.bottom_radius = 0.01
	cil.height = 0.55
	asta.mesh = cil
	asta.material_override = _mat_colore(Color(0.35, 0.25, 0.15))
	asta.position.y = cil.height / 2.0
	n.add_child(asta)
	var tela := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.22, 0.22)
	pm.subdivide_width = 10
	pm.subdivide_depth = 4
	pm.orientation = PlaneMesh.FACE_Z
	tela.mesh = pm
	if mat_shader == null:
		mat_shader = Shader.new()
		mat_shader.code = SHADER_BANDIERA
	var sm := ShaderMaterial.new()
	sm.shader = mat_shader
	sm.set_shader_parameter("tex", _texture_famiglia(fam_))
	if not mat_band.has(fam_):
		mat_band[fam_] = []
	mat_band[fam_].append(sm)
	sm.set_shader_parameter("fase", randf() * 6.0)
	tela.material_override = sm
	tela.position = Vector3(pm.size.x / 2.0 + 0.008, cil.height - pm.size.y / 2.0 - 0.005, 0)
	n.add_child(tela)
	return n

## un modello 3D vero (aereo, cannoniera, elicottero), lungo «lungo» unità
func _modello(nome: String, lungo: float) -> Node3D:
	if not modelli.has(nome):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/modelli/%s.webp" % nome)
		m.roughness = 0.6
		modelli[nome] = [load("res://assets/modelli/%s.res" % nome), m]
	var mi := MeshInstance3D.new()
	mi.mesh = modelli[nome][0]
	mi.material_override = modelli[nome][1]
	var ab: AABB = mi.mesh.get_aabb()
	var s := lungo / maxf(0.001, ab.size.x)
	mi.scale = Vector3.ONE * s
	mi.position = Vector3(-ab.get_center().x * s, -ab.position.y * s, -ab.get_center().z * s)
	var n := Node3D.new()
	n.add_child(mi)
	return n

## un'unità sul tavolo: le figure su una base del colore della famiglia, con la bandierina; quante > 1 = un numero
func _pila(tipo: String, fam_: String, quante: int) -> Node3D:
	var n := Node3D.new()
	var col: Color = Dati.COLORI_FAMIGLIE.get(fam_, Color(0.45, 0.4, 0.33))
	var base := MeshInstance3D.new()
	var cil := CylinderMesh.new()
	cil.top_radius = 0.23
	cil.bottom_radius = 0.24
	cil.height = 0.03
	cil.radial_segments = 28
	base.mesh = cil
	base.material_override = _mat_colore(col.darkened(0.15))
	base.position.y = 0.015
	n.add_child(base)
	var var_ := _varianti(tipo)
	if tipo == "elicottero":
		var e := _modello("elicottero", 0.55)
		e.position.y = 0.03
		e.rotation.y = -0.4
		n.add_child(e)
	elif tipo == "cannoniera":
		# grande e girata come la cannoniera disegnata sulla mappa, così la copre (prua verso nord-nord-ovest)
		var e := _modello("cannoniera", 1.4)
		e.rotation.y = -1.23
		e.position = Vector3(102.0, 0.0, -68.0) * (LARGO / Dati.MAPPA_W)
		n.add_child(e)
		base.visible = false
	elif tipo == "attacco_aereo":
		var e := _modello("aereo", 0.5)
		e.position.y = 0.03
		n.add_child(e)
	elif _scena_pedina(tipo) != null:
		# pedine 3D animate (Meshy): una figura per unità, fino a tre
		cil.top_radius = 0.17
		cil.bottom_radius = 0.18
		var nf := mini(quante, 2) if quante < 3 else 3
		var posti: Array = [[Vector3(0, 0, 0)], [Vector3(-0.075, 0, 0.01), Vector3(0.075, 0, -0.01)],
			[Vector3(-0.085, 0, 0.05), Vector3(0.085, 0, 0.05), Vector3(0, 0, -0.07)]][nf - 1]
		for i in nf:
			var fig: Node3D = _scena_pedina(tipo).instantiate()
			fig.scale = Vector3.ONE * SCALA_FIGURA
			fig.position = posti[i] + Vector3(0, 0.03, 0)
			fig.rotation.y = sin(i * 2.3 + quante) * 0.3
			fig.set_meta("figura", true)
			fig.set_meta("verso", fig.rotation.y)
			n.add_child(fig)
			var ap := _ap(fig)
			if ap:
				_a_riposo(ap)
				ap.seek(randf() * 2.0, true)
				ap.speed_scale = randf_range(0.85, 1.1)
		if tipo.begins_with("brigata"):
			var nb := Label3D.new()
			nb.text = tipo.substr(7) + "ª"
			nb.font = load("res://assets/font/Oswald.ttf")
			nb.font_size = 48
			nb.pixel_size = 0.0026
			nb.modulate = Color(0.98, 0.93, 0.8)
			nb.outline_modulate = Color(0.1, 0.08, 0.06)
			nb.outline_size = 12
			nb.rotation_degrees.x = -90
			nb.position = Vector3(-0.17, 0.035, 0.16)
			n.add_child(nb)
	elif var_.is_empty():
		var top := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(R * 2.0, R * 2.0)
		top.mesh = q
		top.material_override = mat_ped.get(tipo)
		top.rotation_degrees.x = -90
		top.position.y = 0.032
		n.add_child(top)
	else:
		var nf: int = FIGURE.get(tipo, 4)
		var file := 2 if nf > 3 else 1
		var per := ceili(nf / float(file))
		for i in nf:
			var r := i / per
			var c := i % per
			var nome: String = var_[(i + r) % var_.size()]
			var mi := MeshInstance3D.new()
			mi.mesh = _mesh_meeple(nome)
			mi.material_override = _mat_meeple(nome)
			var dx := (c - (per - 1) / 2.0) * 0.13 + (0.045 if r == 1 else 0.0)
			var dz := 0.06 - r * 0.13 if file == 2 else 0.0
			mi.position = Vector3(dx, 0.03, dz)
			mi.rotation.y = sin(i * 2.7) * 0.25
			mi.set_meta("meeple", true)
			n.add_child(mi)
	if fam_ != "":
		var b := _bandierina(fam_)
		b.position = Vector3(-0.2, 0.03, -0.12)
		n.add_child(b)
	if quante > 1:
		var l := Label3D.new()
		l.text = "x%d" % quante
		l.font = load("res://assets/font/Oswald.ttf")
		l.font_size = 64
		l.pixel_size = 0.0028
		l.modulate = Color(0.1, 0.08, 0.06)
		l.outline_modulate = Color(0.98, 0.93, 0.8)
		l.outline_size = 16
		l.rotation_degrees.x = -90
		l.position = Vector3(0.17, 0.035, 0.17)
		n.add_child(l)
	return n

# ------------------------------------------------------------------ pedine animate
const SCALA_FIGURA := 0.2
const MODELLO_DI := {"brigata1": "brigata", "brigata2": "brigata", "brigata3": "brigata", "scioperanti": "dimostranti",
}
var scene_pedine := {}
var aree_prima := {}   # id unità -> area all'aggiornamento precedente ("" = fuori mappa)

func _scena_pedina(tipo: String) -> PackedScene:
	var m: String = MODELLO_DI.get(tipo, tipo)
	if not scene_pedine.has(m):
		var f := "res://assets/pedine3d/%s.scn" % m
		scene_pedine[m] = load(f) if ResourceLoader.exists(f) else null
	return scene_pedine[m]

func _ap(n: Node) -> AnimationPlayer:
	var l := n.find_children("*", "AnimationPlayer", true, false)
	return l[0] if not l.is_empty() else null

## a riposo: per lo più fermi sull'attenti; ogni tanto qualcuno si guarda intorno, poi torna fermo
func _a_riposo(ap: AnimationPlayer, fondi := 0.0) -> void:
	if ap.has_animation("fermo"):
		ap.play("fermo", fondi)
	else:
		ap.play("idle", fondi)

var _t_riposo := 0.0
func _ogni_tanto_si_guardano(d: float) -> void:
	_t_riposo += d
	if _t_riposo < 1.0:
		return
	_t_riposo = 0.0
	var ora := Time.get_ticks_msec() / 1000.0
	for k in pile:
		var x: Dictionary = pile[k]
		if x.get("cammina", false) or x.get("scende", false):
			continue
		for f in _figure(x["n"]):
			var ap := _ap(f)
			if ap == null or not ap.has_animation("fermo"):
				continue
			if ap.current_animation == "idle" and ora > float(f.get_meta("fine_idle", 0.0)):
				ap.play("fermo", 0.6)
			elif ap.current_animation == "fermo" and randf() < 0.025:
				ap.play("idle", 0.6)
				f.set_meta("fine_idle", ora + ap.get_animation("idle").length)

func _figure(pila: Node3D) -> Array:
	return pila.get_children().filter(func(c): return c.has_meta("figura"))

func _apri_paracadute(pila: Node3D) -> void:
	# in volo niente basetta né bandierina: compaiono all'atterraggio
	for c in pila.get_children():
		if not c.has_meta("figura"):
			c.visible = false
			c.set_meta("nascosto_in_volo", true)
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.42, 0.45, 0.30)
	mt.cull_mode = BaseMaterial3D.CULL_DISABLED
	mt.roughness = 0.95
	var corda := _mat_colore(Color(0.8, 0.78, 0.7))
	for f in _figure(pila):
		var ap := _ap(f)
		if ap and ap.has_animation("scende"):
			ap.play("scende", 0.1)
		var par := Node3D.new()
		par.name = "paracadute"
		par.position = f.position + Vector3(0, 0.62, 0)
		var cup := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.16
		sm.is_hemisphere = true
		sm.radial_segments = 16
		sm.rings = 4
		cup.mesh = sm
		cup.material_override = mt
		par.add_child(cup)
		# le corde dal bordo del paracadute alle spalle
		for k in 6:
			var ang := TAU * k / 6.0
			var top := Vector3(cos(ang) * 0.19, 0.0, sin(ang) * 0.19)
			var giu := Vector3(0, -0.36, 0)
			var c := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0025
			cm.bottom_radius = 0.0025
			cm.height = top.distance_to(giu)
			cm.radial_segments = 4
			c.mesh = cm
			c.material_override = corda
			c.position = (top + giu) / 2.0
			c.look_at_from_position(c.position, giu, Vector3.FORWARD)
			c.rotate_object_local(Vector3.RIGHT, PI / 2.0)
			par.add_child(c)
		pila.add_child(par)

func _chiudi_paracadute(pila: Node3D) -> void:
	for c in pila.get_children():
		if c.has_meta("nascosto_in_volo"):
			c.visible = true
	for c in pila.get_children():
		if c.name.begins_with("paracadute"):
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(c, "scale", Vector3(1.2, 0.05, 1.2), 0.5)
			tw.tween_property(c, "position:y", 0.04, 0.5)
			tw.tween_property(c, "position:x", c.position.x + 0.15, 0.5)
			tw.set_parallel(false)
			tw.tween_interval(0.8)
			tw.tween_property(c, "scale", Vector3(0.01, 0.01, 0.01), 0.4)
			tw.tween_callback(c.queue_free)
	for f in _figure(pila):
		var ap := _ap(f)
		if ap:
			_a_riposo(ap, 0.3)

## tutte le pile di un'area fanno un'azione (spara), poi tornano ferme
func _azione_area(a: String, anim: String) -> void:
	for k in pile:
		if pile[k].get("a", "") != a:
			continue
		for f in _figure(pile[k]["n"]):
			var ap := _ap(f)
			if ap and ap.has_animation(anim):
				ap.play(anim, 0.15)
				ap.queue("fermo" if ap.has_animation("fermo") else "idle")

## le figure perse si staccano dalla basetta, cadono sul tavolo accanto e poi spariscono
func _cadono(pila: Node3D, quota: float) -> void:
	if radice == null or not is_instance_valid(pila):
		return
	var figure := []
	for c in pila.get_children():
		if c is MeshInstance3D and c.has_meta("meeple"):
			figure.append(c)
	var animate := _figure(pila)
	if not animate.is_empty():
		var nq := clampi(roundi(animate.size() * quota), 1, animate.size())
		for i in nq:
			var f: Node3D = animate[animate.size() - 1 - i]
			var gt := f.global_transform
			pila.remove_child(f)
			radice.add_child(f)
			f.global_transform = gt
			var ap := _ap(f)
			var durata := 2.0
			if ap and ap.has_animation("cade"):
				ap.play("cade", 0.1)
				durata = ap.get_animation("cade").length
			var tw := create_tween()
			tw.tween_interval(durata + 1.6)
			tw.tween_property(f, "scale", Vector3.ONE * 0.001, 0.6)
			tw.tween_callback(f.queue_free)
		return
	if figure.is_empty():
		return
	var quante := clampi(roundi(figure.size() * quota), 1, figure.size())
	# prima quelle davanti e a destra, così la basetta si svuota da un lato
	figure.sort_custom(func(x, y): return x.position.x > y.position.x)
	for i in quante:
		var mi: MeshInstance3D = figure[i]
		var gt := mi.global_transform
		pila.remove_child(mi)
		radice.add_child(mi)
		mi.global_transform = gt
		var fuori := Vector3(mi.position.x - pila.position.x, 0, mi.position.z - pila.position.z)
		if fuori.length() < 0.02:
			fuori = Vector3(1, 0, 0.3)
		fuori = fuori.normalized()
		var dove := mi.position + fuori * (0.2 + 0.05 * i)
		dove.y = 0.006
		var tw := create_tween()
		tw.tween_interval(0.08 * i)
		tw.tween_property(mi, "position", mi.position + Vector3(0, 0.06, 0), 0.12)
		tw.set_parallel(true)
		tw.tween_property(mi, "position", dove, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		# si rovescia verso l'esterno (sdraiata sul tavolo)
		var asse := Vector3(fuori.z, 0, -fuori.x).normalized()
		var fin := Basis(asse, PI / 2.0) * mi.basis
		tw.tween_method(func(t: float): if is_instance_valid(mi): mi.basis = mi.basis.slerp(fin, t), 0.0, 1.0, 0.35)
		tw.set_parallel(false)
		tw.tween_interval(2.2)
		tw.tween_property(mi, "scale", Vector3(0.01, 0.01, 0.01), 0.5)
		tw.tween_callback(mi.queue_free)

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
		var nn := ks.size()
		var posti: Array = Pianta.posti_area(a, nn)
		for i in nn:
			var pp: Vector2 = posti[i]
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
			var x_prima = x
			if x == null or x["q"] != quante or x["f"] != f:
				var vecchia: Vector3 = x["n"].position if x != null else px3(pp)
				if x != null:
					if quante < x["q"] and x["f"] == f:
						# perdite: le figure cadono giù dalla basetta
						_cadono(x["n"], float(x["q"] - quante) / float(x["q"]))
					x["n"].queue_free()
				var nodo := _pila(pz[2], f, quante)
				nodo.position = vecchia
				radice.add_child(nodo)
				x = {"n": nodo, "q": quante, "f": f}
				if x_prima == null and pz[2] == "paracadutisti" and gruppi[k].any(func(i): return aree_prima.get(int(i), "x") == ""):
					# lanciati dall'aereo: scendono col paracadute
					nodo.position = px3(pp) + Vector3(randf_range(-0.4, 0.4), 2.6, randf_range(-0.3, 0.3))
					x["scende"] = true
					_apri_paracadute(nodo)
			x["d"] = px3(pp)
			x["a"] = a
			x["ids"] = gruppi[k].duplicate()
			nuove[chiave] = x
	var ids_vivi := {}
	for u in P.get("un", []):
		if u["a"] != "":
			ids_vivi[int(u["id"])] = true
	for k in pile:
		if not nuove.has(k):
			# se l'unità di testa non c'è più è stata eliminata: le figure cadono dalla basetta
			var ids: Array = pile[k].get("ids", [int(str(k).split("|")[2])])
			var morte := ids.filter(func(i): return not ids_vivi.has(int(i))).size()
			if morte > 0:
				_cadono(pile[k]["n"], float(morte) / float(ids.size()))
			pile[k]["n"].queue_free()
	pile = nuove
	aree_prima = {}
	for u in P.get("un", []):
		aree_prima[int(u["id"])] = str(u["a"])
	_fuori_mappa()
	_segnalini()
	_aggiorna_bandiere()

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

## le aree che si possono scegliere: l'area intera illuminata sul tavolo, e frecce dall'unità che si muove
func evidenzia(aree: Array, da := "") -> void:
	if aree == evid and da == get_meta("evid_da", ""):
		return
	evid = aree
	set_meta("evid_da", da)
	if radice == null:
		return
	for a in anelli:
		a.queue_free()
	anelli = []
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.82, 0.2, 0.38)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for a in aree:
		var pv := Pianta.poligono(a)
		if pv.size() < 3:
			continue
		var tri := Geometry2D.triangulate_polygon(pv)
		if tri.is_empty():
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in tri:
			st.add_vertex(px3(pv[i]) + Vector3(0, 0.012, 0))
		var n := MeshInstance3D.new()
		n.mesh = st.commit()
		n.material_override = m
		radice.add_child(n)
		anelli.append(n)
	if da != "" and Dati.AREE.has(da):
		var mf := StandardMaterial3D.new()
		mf.albedo_color = Color(0.9, 0.15, 0.1)
		mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var p0 := px3(Pianta.centro(da))
		for a in aree:
			if a == da or not Dati.AREE.has(a):
				continue
			var p1 := px3(Pianta.centro(a))
			var dd := p1 - p0
			dd.y = 0
			var l := dd.length()
			if l < 0.3:
				continue
			var u := dd / l
			var nn := Vector3(-u.z, 0, u.x)
			var a2 := p0 + u * 0.28
			var b2 := p1 - u * 0.32
			var testa := b2 - u * 0.22
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var y := Vector3(0, 0.06, 0)
			for v in [a2 - nn * 0.05, testa - nn * 0.05, testa + nn * 0.05, a2 - nn * 0.05, testa + nn * 0.05, a2 + nn * 0.05,
					testa - nn * 0.13, b2, testa + nn * 0.13]:
				st.add_vertex(v + y)
			var n := MeshInstance3D.new()
			n.mesh = st.commit()
			n.material_override = mf
			mf.cull_mode = BaseMaterial3D.CULL_DISABLED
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
	n.position = px3(Pianta.centro(a) + Vector2(0, 40)) + Vector3(0, 0.2, 0)
	radice.add_child(n)
	lampi.append([n, 0.0])

func _process(d: float) -> void:
	t += d
	_scene(d)
	_rotola(d)
	_ogni_tanto_si_guardano(d)
	for k in pile:
		var x: Dictionary = pile[k]
		var nn: Node3D = x["n"]
		var dest: Vector3 = x.get("d", nn.position)
		if x.get("scende", false):
			# discesa lenta col paracadute, dondolando, verso il posto della pila
			nn.position.y = maxf(0.0, nn.position.y - d * 0.55)
			var piano := Vector3(dest.x, 0, dest.z)
			var qui := Vector3(nn.position.x, 0, nn.position.z)
			qui = qui.lerp(piano, minf(1.0, d * 0.9))
			nn.position.x = qui.x + sin(t * 2.0 + nn.position.y) * 0.004
			nn.position.z = qui.z
			nn.rotation.z = sin(t * 1.6) * 0.06 * minf(1.0, nn.position.y)
			if nn.position.y <= 0.0:
				x["scende"] = false
				nn.rotation.z = 0.0
				nn.position = dest
				_chiudi_paracadute(nn)
			continue
		var resta := nn.position.distance_to(dest)
		if resta > 0.002:
			# passo costante, così si vede camminare (non uno scatto)
			var passo := minf(resta, d * 0.9)
			var verso := (dest - nn.position).normalized()
			nn.position += verso * passo
			nn.position.y = 0.0
			if not x.get("cammina", false):
				x["cammina"] = true
				for f in _figure(nn):
					var ap := _ap(f)
					if ap:
						ap.play("cammina", 0.2)
			for f in _figure(nn):
				f.rotation.y = lerp_angle(f.rotation.y, atan2(verso.x, verso.z), minf(1.0, d * 8.0))
		elif x.get("cammina", false):
			x["cammina"] = false
			for f in _figure(nn):
				var ap := _ap(f)
				if ap:
					_a_riposo(ap, 0.3)
				var tw := create_tween()
				tw.tween_property(f, "rotation:y", float(f.get_meta("verso", 0.0)), 0.5)
	for a in anelli:
		if a.material_override and a.material_override.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			a.material_override.albedo_color.a = 0.28 + 0.16 * sin(t * 5.0)
	for l in lampi:
		l[1] += d
		var k: float = l[1] / 1.1
		l[0].scale = Vector3.ONE * (1.0 + k * 4.0)
		l[0].material_override.albedo_color.a = 0.7 * (1.0 - k)
	for l in lampi.filter(func(l): return l[1] >= 1.1):
		l[0].queue_free()
	lampi = lampi.filter(func(l): return l[1] < 1.1)

func _camera() -> void:
	if has_meta("cam"):
		var c: Array = get_meta("cam")
		remove_meta("cam")
		dist = float(c[0])
		pitch = float(c[1])
		centro = Vector3(float(c[2]), 0, float(c[3]))
	dist = clamp(dist, 1.2, 22.0)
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
	var a := Pianta.area_in(p3px(hit))
	if a != "":
		area_cliccata.emit(a)

func _gui_input(e: InputEvent) -> void:
	var g := tocco.evento(e)
	if not g.is_empty():
		# staccando un dito dopo un gesto a due dita la vista non salta (ci pensa ToccoMappa)
		if g["clic"]:
			_clic(g["centro"])
		dist /= g["zoom"]
		yaw += g["ruota"]              # la mappa gira come le dita
		pitch += g["inclina"] * 0.004  # due dita che salgono: vista più radente
		_sposta(g["sposta"])
		accept_event()
		return
	if e is InputEventMouseButton and e.device != InputEvent.DEVICE_ID_EMULATION:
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

# ------------------------------------------------------------------ dadi che rotolano sul tavolo
const LATO_DADO := 0.3
const FACCE := {1: Vector3.UP, 6: Vector3.DOWN, 2: Vector3.RIGHT, 5: Vector3.LEFT, 3: Vector3.BACK, 4: Vector3.FORWARD}

func _faccia(v: int) -> Texture2D:
	if tex_facce.has(v):
		return tex_facce[v]
	var n := 96
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	im.fill(Color(0.96, 0.93, 0.86))
	var pos := {1: [[0.5, 0.5]], 2: [[0.27, 0.27], [0.73, 0.73]], 3: [[0.25, 0.25], [0.5, 0.5], [0.75, 0.75]],
		4: [[0.27, 0.27], [0.73, 0.27], [0.27, 0.73], [0.73, 0.73]], 5: [[0.25, 0.25], [0.75, 0.25], [0.5, 0.5], [0.25, 0.75], [0.75, 0.75]],
		6: [[0.27, 0.22], [0.73, 0.22], [0.27, 0.5], [0.73, 0.5], [0.27, 0.78], [0.73, 0.78]]}
	var col := Color(0.75, 0.1, 0.08) if v == 6 else Color(0.12, 0.09, 0.07)
	var r := n * 0.085
	for pp in pos[v]:
		var c := Vector2(pp[0] * n, pp[1] * n)
		for yy in range(int(c.y - r - 1), int(c.y + r + 2)):
			for xx in range(int(c.x - r - 1), int(c.x + r + 2)):
				var dd := Vector2(xx + 0.5, yy + 0.5).distance_to(c)
				if dd < r + 0.7:
					var a := clampf(r + 0.7 - dd, 0.0, 1.0)
					im.set_pixel(xx, yy, im.get_pixel(xx, yy).lerp(col, a))
	# bordino scuro per staccare le facce
	for i in n:
		for b in 2:
			for q in [Vector2i(i, b), Vector2i(i, n - 1 - b), Vector2i(b, i), Vector2i(n - 1 - b, i)]:
				im.set_pixelv(q, Color(0.8, 0.76, 0.68))
	tex_facce[v] = ImageTexture.create_from_image(im)
	return tex_facce[v]

func _dado() -> Node3D:
	var n := Node3D.new()
	var corpo := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3.ONE * LATO_DADO * 0.99
	corpo.mesh = b
	corpo.material_override = _mat_colore(Color(0.9, 0.87, 0.8))
	n.add_child(corpo)
	for v in FACCE:
		var f := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE * LATO_DADO
		f.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_texture = _faccia(v)
		m.roughness = 0.6
		f.material_override = m
		var nor: Vector3 = FACCE[v]
		f.position = nor * (LATO_DADO / 2.0 + 0.002)
		# il quadrato guarda verso +Z: lo giro verso la sua faccia
		match v:
			1: f.rotation = Vector3(-PI / 2.0, 0, 0)
			6: f.rotation = Vector3(PI / 2.0, 0, 0)
			2: f.rotation = Vector3(0, PI / 2.0, 0)
			5: f.rotation = Vector3(0, -PI / 2.0, 0)
			4: f.rotation = Vector3(0, PI, 0)
		n.add_child(f)
	return n

## l'orientamento finale con il valore v rivolto verso l'alto
func _su(v: int) -> Quaternion:
	match v:
		6: return Quaternion(Vector3.RIGHT, PI)
		2: return Quaternion(Vector3.BACK, PI / 2.0)
		5: return Quaternion(Vector3.BACK, -PI / 2.0)
		3: return Quaternion(Vector3.RIGHT, -PI / 2.0)
		4: return Quaternion(Vector3.RIGHT, PI / 2.0)
	return Quaternion.IDENTITY

## i dadi di un combattimento rotolano sul tavolo vicino all'area dove si combatte e restano lì un po' per leggere l'esito
func lancia_dadi(valori: Array, area: String) -> void:
	for x in dadi:
		x["n"].queue_free()
	dadi = []
	if radice == null:
		return
	var c := Vector3(0, 0, ALTO * 0.3)
	if Dati.AREE.has(area):
		c = px3(Pianta.centro(area)) + Vector3(0, 0, 0.55)
		# chi combatte in quest'area spara
		_azione_area(area, "spara")
	var nn := mini(valori.size(), 12)
	var per_riga := mini(nn, 6)
	var dir := Vector3(randf_range(-1, 1), 0, randf_range(0.4, 1)).normalized()
	for i in nn:
		var col := i % per_riga
		var riga := i / per_riga
		var a := c + Vector3((col - (per_riga - 1) / 2.0) * LATO_DADO * 1.5, LATO_DADO / 2.0 + 0.01, riga * LATO_DADO * 1.5) + Vector3(randf_range(-0.04, 0.04), 0, randf_range(-0.04, 0.04))
		var n := _dado()
		radice.add_child(n)
		var q1 := Quaternion(Vector3.UP, randf_range(-0.5, 0.5)) * _su(int(valori[i]))
		var asse := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized()
		var x := {"n": n, "da": a + dir * 2.2 + Vector3(0, 1.1, 0), "a": a, "q1": q1, "asse": asse, "t": -i * 0.06, "dur": 1.6, "giri": randf_range(4.0, 6.0) * PI}
		dadi.append(x)
		_posa_dado(x)

func _posa_dado(x: Dictionary) -> void:
	var k := clampf(x["t"] / x["dur"], 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 3.0)
	var p: Vector3 = x["da"].lerp(x["a"], e)
	# rimbalzi sempre più bassi
	p.y = x["a"].y + 1.1 * pow(1.0 - k, 2.0) * absf(cos(k * 3.0 * PI))
	x["n"].position = p
	var resto: float = x["giri"] * pow(1.0 - k, 2.0)
	x["n"].quaternion = Quaternion(x["asse"], resto) * x["q1"]

func _rotola(d: float) -> void:
	if dadi.is_empty():
		return
	for x in dadi:
		x["t"] += d
		_posa_dado(x)
	# restano sul tavolo qualche secondo, poi spariscono
	if dadi[0]["t"] > 9.0:
		for x in dadi:
			x["n"].queue_free()
		dadi = []

## accende o spegne la città in miniatura (case, palme, monumenti)
func imposta_citta(si: bool) -> void:
	mostra_citta = si
	if citta:
		citta.visible = si

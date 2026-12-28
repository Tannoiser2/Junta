extends SceneTree
## Monta la pedina animata: il modello rigato (texture ridotta) + le animazioni scaricate da Meshy,
## in una sola scena leggera assets/pedine3d/<tipo>.scn con un AnimationPlayer
## (idle, cammina, spara, cade). Uso: godot --headless --script ... -- tipo cartella
func _carica(p: String) -> Node:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(p, st) != OK:
		push_error("non carico " + p)
		return null
	return doc.generate_scene(st)

func _player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _player(c)
		if r:
			return r
	return null

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var tipo: String = a[0]
	var dir: String = a[1]
	var radice := _carica(dir + "/" + tipo + "_rig_small.glb")
	var ap := _player(radice)
	if ap == null:
		ap = AnimationPlayer.new()
		radice.add_child(ap)
		ap.owner = radice
	var lib := AnimationLibrary.new()
	for nm in ["idle", "fermo", "cammina", "spara", "cade", "scende"]:
		var f: String = dir + "/" + tipo + "_" + nm + ".glb"
		if not FileAccess.file_exists(f):
			print("manca ", f)
			continue
		var s := _carica(f)
		var p := _player(s)
		if p == null:
			continue
		var l := p.get_animation_list()
		if l.is_empty():
			continue
		var an: Animation = p.get_animation(l[0]).duplicate(true)
		an.loop_mode = Animation.LOOP_LINEAR if nm in ["idle", "fermo", "cammina", "scende"] else Animation.LOOP_NONE
		lib.add_animation(nm, an)
		s.free()
	for l in ap.get_animation_library_list():
		ap.remove_animation_library(l)
	ap.add_animation_library("", lib)
	# texture leggere (webp con perdita) al posto delle immagini grezze
	_comprimi(radice)
	# tutti i nodi appartengono alla radice, così si salvano
	_proprietario(radice, radice)
	var ps := PackedScene.new()
	ps.pack(radice)
	var out := "res://assets/pedine3d/%s.scn" % tipo
	print(ResourceSaver.save(ps, out), " ", out, " anim=", lib.get_animation_list())
	quit()

func _proprietario(n: Node, r: Node) -> void:
	for c in n.get_children():
		c.owner = r
		_proprietario(c, r)

func _comprimi(n: Node) -> void:
	if n is MeshInstance3D:
		var m: Mesh = n.mesh
		for i in m.get_surface_count():
			var mat = m.surface_get_material(i)
			if mat is BaseMaterial3D and mat.albedo_texture:
				var im: Image = mat.albedo_texture.get_image()
				im.decompress()
				var pt := PortableCompressedTexture2D.new()
				pt.keep_compressed_buffer = true
				pt.create_from_image(im, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.82)
				mat.albedo_texture = pt
				mat.roughness = 0.9
				mat.metallic = 0.0
	for c in n.get_children():
		_comprimi(c)

extends SceneTree
## Partite automatiche fra giocatori finti: godot --headless -s tests/sim.gd -- [partite] [giocatori]

var fatte := 0
var stats := {"golpe": 0, "golpe_vinti": 0, "morti": 0, "round": 0, "presidenti": 0, "plotone": 0, "esili": 0}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var quante := int(args[0]) if args.size() > 0 else 5
	var ng := int(args[1]) if args.size() > 1 else 0
	for i in quante:
		var n := ng if ng > 0 else 4 + (i % 4)
		await partita(i, n)
	print("STATISTICHE: ", stats)
	quit()

func partita(i: int, n: int) -> void:
	var m := Motore.new()
	m.finti = true
	root.add_child(m)
	var ia := IA.new()
	root.add_child(ia)
	ia.attesa = 0.0
	ia.chi_gioca = func(_g): return true
	ia.collega(m)
	m.registro.connect(func(t, tipo):
		if tipo == "golpe" and t.contains("PROCLAMA"):
			stats["golpe"] += 1
		if tipo == "golpe" and t.contains("RIBELLI VINCONO"):
			stats["golpe_vinti"] += 1
		if tipo == "morte":
			stats["morti"] += 1
		if tipo == "presidente":
			stats["presidenti"] += 1
		if t.contains("Plotone"):
			stats["plotone"] += 1
		if tipo == "esilio" and t.contains("fugge"):
			stats["esili"] += 1
		if OS.get_cmdline_user_args().has("v"):
			print(t))
	var gs := []
	for k in n:
		gs.append({"nome": Dati.NOMI_IA[k], "fam": Dati.FAMIGLIE[k], "tipo": "ia"})
	m.prepara(gs, {"seme": 1000 + i})
	var st := {"fine": false}
	m.finita.connect(func(cl):
		st["fine"] = true
		var t := []
		for x in cl:
			t.append("%s %d" % [x["nome"], x["conto"]])
		print("Partita %d (%d giocatori, %d round): %s" % [i, n, m.round_n, ", ".join(t)]))
	m.gioca()
	var giri := 0
	while not st["fine"] and giri < 2000:
		giri += 1
		await process_frame
	stats["round"] += m.round_n
	# controlli: soldi conservati
	var tot := m.aiuti.size()
	for g in m.n():
		tot += m.G[g]["soldi"].size() + m.G[g]["conto"].size()
	tot += m.aiuti_usati
	if tot != 96:
		print("ERRORE: banconote %d invece di 96" % tot)
	if not st["fine"]:
		print("ERRORE: partita %d bloccata alla fase %d (golpe %d)" % [i, m.fase, m.fase_golpe])
	m.queue_free()
	ia.queue_free()
	await process_frame

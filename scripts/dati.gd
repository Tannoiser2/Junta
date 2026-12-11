class_name Dati
extends RefCounted
## Dati fissi di Junta: aree della mappa e collegamenti, carte politiche, incarichi, pedine.
## Le coordinate sono in pixel sulla mappa italiana (assets/img/mappa.webp, 3861 x 2599).

const MAPPA_W := 3861.0
const MAPPA_H := 2599.0

const FAMIGLIE := ["sigaro", "automobile", "orologio", "bicchiere", "diamante", "occhiali", "piume"]
const NOMI_FAMIGLIE := {
	"sigaro": "Famiglia del Sigaro", "automobile": "Famiglia dell'Automobile", "orologio": "Famiglia dell'Orologio",
	"bicchiere": "Famiglia del Bicchiere", "diamante": "Famiglia del Diamante", "occhiali": "Famiglia degli Occhiali",
	"piume": "Famiglia delle Piume",
}
const COLORI_FAMIGLIE := {
	"sigaro": Color("8a4b2a"), "automobile": Color("2f3e4e"), "orologio": Color("c0392b"), "bicchiere": Color("d4a017"),
	"diamante": Color("3aa0c8"), "occhiali": Color("6b3fa0"), "piume": Color("2e8b57"),
}
const NOMI_IA := ["Don Alfonso", "Doña Carmela", "Colonnello Ramírez", "Señora Benítez", "Don Ignacio", "Doña Pilar", "Don Esteban"]

const LUOGHI := ["banca", "qg", "casa", "amante", "nightclub"]
const NOMI_LUOGHI := {"banca": "Banca", "qg": "Quartier Generale", "casa": "Casa", "amante": "Amante", "nightclub": "Night Club", "esilio": "Esilio"}

# ------------------------------------------------------------------ incarichi
const UFFICI := ["ministro", "ammiraglio", "aviazione", "generale1", "generale2", "generale3"]
const NOMI_UFFICI := {
	"presidente": "Presidente", "ministro": "Ministro degli Interni", "ammiraglio": "Ammiraglio",
	"aviazione": "Comandante dell'Aviazione", "generale1": "Generale della Prima Brigata",
	"generale2": "Generale della Seconda Brigata", "generale3": "Generale della Terza Brigata",
}
const NOMI_UFFICI_BREVI := {
	"presidente": "Presidente", "ministro": "Ministro", "ammiraglio": "Ammiraglio", "aviazione": "Aviazione",
	"generale1": "1ª Brigata", "generale2": "2ª Brigata", "generale3": "3ª Brigata",
}

# ------------------------------------------------------------------ aree
# tipo: pc (centro di potere), quartiere, classe, baraccopoli, sobborgo, caserma, porto, ambasciata, polizia
const AREE := {
	"PAL": {"n": "Palazzo Presidenziale", "t": "pc", "p": [2210, 1470], "s": [[2210, 1542], [2120, 1420], [2300, 1430], [2150, 1600], [2300, 1600]]},
	"PAR": {"n": "Parlamento", "t": "pc", "p": [2177, 1730], "s": [[2177, 1792], [2120, 1730], [2240, 1840]]},
	"BAN": {"n": "Banca Centrale", "t": "pc", "p": [1860, 1150], "s": [[1884, 1068], [1850, 1180], [1860, 1300]]},
	"RAD": {"n": "Stazione Radio", "t": "pc", "p": [2430, 800], "s": [[2400, 890], [2450, 780], [2520, 800]]},
	"FER": {"n": "Stazione Ferroviaria", "t": "pc", "p": [2786, 1290], "s": [[2786, 1359], [2740, 1270], [2820, 1420]]},
	"CAT": {"n": "Cattedrale", "t": "quartiere", "p": [2244, 1060], "s": [[2244, 1122], [2140, 990], [2300, 960], [2150, 1220], [2320, 1240]]},
	"BEN": {"n": "Quartiere Benestante", "t": "quartiere", "p": [2516, 1170], "s": [[2516, 1238], [2450, 1040], [2600, 1080], [2460, 1380], [2560, 1400], [2640, 960]]},
	"CIT": {"n": "Città Universitaria", "t": "quartiere", "p": [1742, 1530], "s": [[1742, 1585], [1640, 1450], [1860, 1460], [1900, 1650], [1640, 1650]]},
	"MER": {"n": "Mercato", "t": "quartiere", "p": [2535, 1590], "s": [[2535, 1641], [2480, 1520], [2560, 1760], [2440, 1760]]},
	"MCE": {"n": "Classe media Est", "t": "classe", "p": [1989, 680], "s": [[1989, 737], [1850, 820], [2150, 650], [2560, 660], [2650, 860], [2900, 940], [2620, 1000], [2300, 650]]},
	"MNO": {"n": "Classe media Nord-Ovest", "t": "classe", "p": [1538, 1150], "s": [[1538, 1211], [1500, 1040], [1640, 920], [1420, 1360], [1720, 860], [1360, 1250]]},
	"MSO": {"n": "Classe media Sud-Ovest", "t": "classe", "p": [1760, 1905], "s": [[1760, 1965], [1520, 1800], [1960, 1960], [2400, 1960], [2560, 1980], [1330, 1640], [1380, 1820]]},
	"BIN": {"n": "Binari Ferroviari", "t": "classe", "p": [2808, 1690], "s": [[2808, 1747], [2870, 1560], [2760, 1950], [2900, 1450], [2870, 1880]]},
	"BOR": {"n": "Baraccopoli Orientale", "t": "baraccopoli", "p": [2100, 520], "s": [[2100, 566], [1900, 580], [2300, 540], [2420, 520]]},
	"BNO": {"n": "Baraccopoli Nord-Ovest", "t": "baraccopoli", "p": [1447, 820], "s": [[1447, 876], [1330, 1050], [1520, 760], [1300, 1150]]},
	"BOC": {"n": "Baraccopoli Occidentale", "t": "baraccopoli", "p": [1556, 2140], "s": [[1556, 2195], [1350, 2150], [1760, 2200], [1450, 2250]]},
	"BSU": {"n": "Baraccopoli Sud", "t": "baraccopoli", "p": [2989, 1520], "s": [[2989, 1577], [2990, 1400], [2980, 1730], [3010, 1350]]},
	"NHI": {"n": "Sobborgo di North Hill", "t": "sobborgo", "p": [1497, 510], "s": [[1497, 571], [1660, 480], [1300, 640], [2400, 400], [1900, 440], [2200, 420], [1250, 860]]},
	"WES": {"n": "Sobborgo di Westwood", "t": "sobborgo", "p": [1066, 1210], "s": [[1066, 1277], [1000, 1000], [1120, 1650], [1180, 1960], [1150, 850], [1030, 1450], [1250, 2150]]},
	"SSU": {"n": "Sobborgo Sud del Fiume", "t": "sobborgo", "p": [2210, 2280], "s": [[2210, 2340], [1900, 2330], [2600, 2240], [3150, 1700], [3200, 1950], [3080, 2350], [1300, 2380], [3150, 1450], [2750, 2150]]},
	"CA1": {"n": "Caserma della 1ª Brigata", "t": "caserma", "p": [3012, 2100], "s": [[3012, 2180], [2960, 2080], [3060, 2240]]},
	"CA2": {"n": "Caserma della 2ª Brigata", "t": "caserma", "p": [854, 1660], "s": [[854, 1728], [780, 1640], [880, 1830]]},
	"CA3": {"n": "Caserma della 3ª Brigata", "t": "caserma", "p": [1185, 540], "s": [[1185, 603], [1080, 600], [1200, 680]]},
	"CAN": {"n": "Cantieri Navali (Porto)", "t": "porto", "p": [2759, 580], "s": [[2759, 643], [2620, 440], [2900, 520], [3120, 820], [3080, 1080], [2700, 300], [3200, 1250]]},
	"USA": {"n": "Ambasciata USA", "t": "ambasciata", "p": [1705, 1080], "s": [[1705, 1139], [1700, 1040]]},
	"RUS": {"n": "Ambasciata Russa", "t": "ambasciata", "p": [2264, 720], "s": [[2264, 781], [2250, 700]]},
	"MEX": {"n": "Ambasciata Messicana", "t": "ambasciata", "p": [2852, 1150], "s": [[2852, 1213], [2850, 1140]]},
	"GER": {"n": "Ambasciata Tedesca", "t": "ambasciata", "p": [2177, 1960], "s": [[2178, 2020], [2180, 1960]]},
	"D1": {"n": "1° Distretto di Polizia", "t": "polizia", "p": [2043, 1070], "s": [[2043, 1131], [1990, 1010]]},
	"D2": {"n": "2° Distretto di Polizia", "t": "polizia", "p": [2791, 950], "s": [[2791, 1005], [2720, 960]]},
	"D3": {"n": "3° Distretto di Polizia", "t": "polizia", "p": [2673, 1810], "s": [[2673, 1866], [2600, 1820]]},
	"D4": {"n": "4° Distretto di Polizia", "t": "polizia", "p": [1579, 1345], "s": [[1579, 1402], [1470, 1370]]},
}

# collegamenti (simmetrici: basta scriverli una volta)
const COLLEGAMENTI := [
	["PAL", "CAT"], ["PAL", "CIT"], ["PAL", "MER"], ["PAL", "BEN"], ["PAL", "PAR"],
	["PAR", "MER"], ["PAR", "CIT"], ["PAR", "MSO"], ["PAR", "GER"],
	["BAN", "MNO"], ["BAN", "D1"], ["BAN", "CIT"], ["BAN", "USA"], ["BAN", "CAT"],
	["D1", "CAT"], ["D1", "MNO"], ["D1", "MCE"],
	["CAT", "MCE"], ["CAT", "RAD"], ["CAT", "BEN"], ["CAT", "CIT"],
	["RAD", "MCE"], ["RAD", "BEN"], ["RAD", "RUS"],
	["RUS", "MCE"],
	["BEN", "MCE"], ["BEN", "D2"], ["BEN", "FER"], ["BEN", "MER"],
	["D2", "MCE"],
	["MEX", "MCE"], ["MEX", "FER"], ["MEX", "BIN"],
	["FER", "MER"], ["FER", "BIN"], ["FER", "MCE"],
	["MER", "BIN"], ["MER", "D3"], ["MER", "MSO"],
	["D3", "BIN"], ["D3", "MSO"],
	["GER", "MSO"],
	["CIT", "D4"], ["CIT", "MNO"], ["CIT", "MSO"],
	["D4", "MNO"], ["D4", "MSO"],
	["MNO", "BNO"], ["MNO", "WES"], ["MNO", "NHI"], ["MNO", "MCE"], ["MNO", "MSO"], ["MNO", "USA"],
	["MCE", "NHI"], ["MCE", "BOR"], ["MCE", "CAN"], ["MCE", "BIN"],
	["BIN", "MSO"], ["BIN", "BSU"], ["BIN", "SSU"], ["BIN", "CAN"],
	["MSO", "SSU"], ["MSO", "BOC"], ["MSO", "WES"],
	["BNO", "WES"], ["BNO", "NHI"],
	["BOR", "NHI"], ["BOR", "CAN"],
	["BOC", "WES"], ["BOC", "SSU"],
	["BSU", "SSU"],
	["NHI", "CA3"], ["NHI", "WES"], ["NHI", "CAN"],
	["WES", "CA3"], ["WES", "CA2"], ["WES", "SSU"],
	["SSU", "CA1"], ["SSU", "CAN"],
]

const CENTRI_POTERE := ["BAN", "PAR", "PAL", "RAD", "FER"]
# dove sbarcano i Marines (aree vicine al porto e la caserma della 1ª brigata)
const SBARCO_MARINES := ["CAN", "SSU", "CA1"]
# punti della mappa per le pedine fuori città
const POSTI_FUORI := {
	"cannoniera": [3370, 1420], "marines": [3503, 2210], "paracadutisti": [762, 570],
	"aereo1": [314, 640], "aereo2": [682, 760], "aereo3": [394, 880],
}
# caselle dei tracciati (centri), per i segnalini
const TRACCIATO_POLITICO := [[265, 241], [397, 241], [529, 241], [661, 241], [793, 241], [923, 241], [1053, 241], [1185, 241], [1313, 241]]
const TRACCIATO_GOLPE := [[2369, 243], [2499, 243], [2631, 243], [2763, 243], [2895, 243], [3027, 243], [3159, 243], [3289, 243]]

static var _adiac := {}

static func adiacenti(a: String) -> Array:
	if _adiac.is_empty():
		for k in AREE:
			_adiac[k] = []
		for c in COLLEGAMENTI:
			if not _adiac[c[0]].has(c[1]):
				_adiac[c[0]].append(c[1])
			if not _adiac[c[1]].has(c[0]):
				_adiac[c[1]].append(c[0])
	return _adiac.get(a, [])

static func area_vicina(p: Vector2, massimo := 260.0) -> String:
	var best := ""
	var bd := massimo
	for k in AREE:
		for s in AREE[k]["s"]:
			var d := p.distance_to(Vector2(s[0], s[1]))
			if d < bd:
				bd = d
				best = k
	return best

# ------------------------------------------------------------------ contorni delle aree (ricavati dalla mappa con tools/aree_poligoni.py)
static var _poli := {}
static var _posti := {}

static func poligono(a: String) -> PackedVector2Array:
	if _poli.is_empty():
		var f := FileAccess.open("res://assets/aree_poligoni.json", FileAccess.READ)
		if f:
			var d = JSON.parse_string(f.get_as_text())
			for k in d:
				var pv := PackedVector2Array()
				for q in d[k]:
					pv.append(Vector2(q[0], q[1]))
				_poli[k] = pv
	return _poli.get(a, PackedVector2Array())

## l'area che contiene il punto (in pixel della mappa); se nessuna, la più vicina
static func area_in(p: Vector2) -> String:
	for k in AREE:
		var pv := poligono(k)
		# prima le aree piccole (ambasciate, distretti) che stanno dentro le grandi
		if AREE[k]["t"] in ["ambasciata", "polizia"] and pv.size() > 2 and Geometry2D.is_point_in_polygon(p, pv):
			return k
	for k in AREE:
		var pv := poligono(k)
		if pv.size() > 2 and Geometry2D.is_point_in_polygon(p, pv):
			return k
	return area_vicina(p)

## dove mettere n gruppi di pedine dentro l'area: punti ben dentro il contorno, vicino al centro
static func posti_area(a: String, n: int) -> Array:
	var chiave := "%s|%d" % [a, n]
	if _posti.has(chiave):
		return _posti[chiave]
	var base := Vector2(AREE[a]["p"][0], AREE[a]["p"][1])
	var pv := poligono(a)
	var r := []
	if pv.size() > 2:
		for passo in [150.0, 125.0, 100.0, 80.0]:
			var cand := []
			var margine: float = passo * 0.42
			var bb := Rect2(pv[0], Vector2.ZERO)
			for q in pv:
				bb = bb.expand(q)
			var y: float = bb.position.y + margine
			while y < bb.end.y:
				var x: float = bb.position.x + margine
				while x < bb.end.x:
					var q := Vector2(x, y)
					if Geometry2D.is_point_in_polygon(q, pv) and _dentro_di(q, pv, margine):
						cand.append(q)
					x += passo
				y += passo
			# griglia allineata al centro dell'area: sposto i candidati vicino a «p»
			cand.sort_custom(func(u, v): return u.distance_to(base) < v.distance_to(base))
			if cand.size() >= n:
				r = cand.slice(0, n)
				break
	if r.size() < n:
		r = []
		for i in n:
			var riga := i / 4
			var col := i % 4
			var nr := mini(4, n - riga * 4)
			r.append(base + Vector2((col - (nr - 1) / 2.0) * 150.0, -30.0 + riga * 150.0))
	# in ordine di lettura (righe dall'alto, poi da sinistra)
	r.sort_custom(func(u, v): return u.y < v.y - 40 or (absf(u.y - v.y) <= 40 and u.x < v.x))
	_posti[chiave] = r
	return r

static func _dentro_di(q: Vector2, pv: PackedVector2Array, m: float) -> bool:
	for i in pv.size():
		var c := Geometry2D.get_closest_point_to_segment(q, pv[i], pv[(i + 1) % pv.size()])
		if c.distance_to(q) < m:
			return false
	return true

# ------------------------------------------------------------------ quando si gioca una carta (assets/carte_quando.json, usato anche dal telefono)
static var _quando := {}

static func quando(c: String) -> String:
	if _quando.is_empty():
		var f := FileAccess.open("res://assets/carte_quando.json", FileAccess.READ)
		if f:
			_quando = JSON.parse_string(f.get_as_text())
	if _quando.has(c):
		return _quando[c]
	return _quando.get(str(CARTE.get(c, {}).get("k", "")), "")

static func aree_tipo(t: String) -> Array:
	var r := []
	for k in AREE:
		if AREE[k]["t"] == t:
			r.append(k)
	return r

# ------------------------------------------------------------------ pedine
# forza: 1 = armata (un dado), 0.5 = disarmata (un dado ogni due), 1.5 = Guardia (due dadi nel Palazzo)
const PEDINE := {
	"brigata1": {"n": "Prima Brigata", "f": 1.0, "u": "generale1"},
	"brigata2": {"n": "Seconda Brigata", "f": 1.0, "u": "generale2"},
	"brigata3": {"n": "Terza Brigata", "f": 1.0, "u": "generale3"},
	"polizia": {"n": "Polizia", "f": 1.0, "u": "ministro"},
	"guardia": {"n": "Guardia Presidenziale", "f": 1.5, "u": "presidente"},
	"paracadutisti": {"n": "Paracadutisti", "f": 1.0, "u": "aviazione"},
	"marines": {"n": "Marines", "f": 1.0, "u": "ammiraglio"},
	"studenti": {"n": "Studenti", "f": 0.5},
	"rivoltosi": {"n": "Rivoltosi", "f": 0.5},
	"dimostranti": {"n": "Dimostranti", "f": 0.5},
	"scioperanti": {"n": "Scioperanti", "f": 0.5},
	"guardie_banca": {"n": "Guardie della Banca", "f": 1.0},
	"milizia": {"n": "Milizia Cristiana", "f": 1.0},
	"lega": {"n": "Lega di Difesa", "f": 1.0},
	"elicottero": {"n": "Elicottero", "f": 1.0},
}

# ------------------------------------------------------------------ carte politiche
# k: categoria (ass, cor, gol, ev, inf, don, voto); voti: voti delle carte influenza/voto
const CARTE := {
	"ass_straniero": {"n": "Assassino Straniero", "k": "ass", "costo": 1},
	"ass_ministro": {"n": "Assassino del Ministro", "k": "ass", "costo": 1},
	"ass_monarchico": {"n": "Assassino Monarchico", "k": "ass", "costo": 0, "req": ["inf_monarchici"]},
	"ass_paparazzo": {"n": "Assassino Paparazzo", "k": "ass", "costo": 0},
	"ass_professionista": {"n": "Assassino Professionista", "k": "ass", "costo": 2},
	"ass_psicotico": {"n": "Assassino Psicotico", "k": "ass", "costo": 0},
	"ass_scassinatore": {"n": "Assassino Scassinatore", "k": "ass", "costo": 0},
	"ass_dilettante": {"n": "Assassino Dilettante", "k": "ass", "costo": 1},
	"cor_assassino": {"n": "Corrompere l'assassino", "k": "cor", "costo": 2},
	"cor_conflitto": {"n": "Conflitto di Opinioni", "k": "cor", "unita": ["rivoltosi", "scioperanti", "dimostranti", "studenti"]},
	"cor_brigata1": {"n": "Corrompere la Prima Brigata", "k": "cor", "unita": ["brigata1"]},
	"cor_brigata2": {"n": "Corrompere la Seconda Brigata", "k": "cor", "unita": ["brigata2"]},
	"cor_brigata3": {"n": "Corrompere la Terza Brigata", "k": "cor", "unita": ["brigata3"]},
	"cor_polizia": {"n": "Corrompere la Polizia", "k": "cor", "unita": ["polizia"]},
	"gol_milizia": {"n": "Milizia Cristiana", "k": "gol", "req_uno": ["inf_chiesa", "inf_cristiani"]},
	"gol_dimostranti": {"n": "Dimostranti", "k": "gol", "req_uno": ["inf_conservatori", "inf_radicali", "inf_chiesa"]},
	"gol_portuali": {"n": "Sciopero dei Portuali", "k": "gol", "req_uno": ["inf_sindacato", "inf_socialisti", "inf_radicali"]},
	"gol_generale": {"n": "Sciopero Generale", "k": "gol", "req_due": ["inf_sindacato", "inf_socialisti", "inf_radicali"]},
	"gol_elicottero": {"n": "Elicottero Militare", "k": "gol"},
	"gol_lega": {"n": "Lega della Difesa Territoriale", "k": "gol", "req_uno": ["inf_conservatori"]},
	"gol_banca": {"n": "Proteggere la Banca Centrale", "k": "gol", "req_uno": ["inf_banchieri"]},
	"gol_baraccopoli": {"n": "Rivolta delle Baraccopoli", "k": "gol", "req_uno": ["inf_studenti", "inf_contadini", "inf_socialisti", "inf_radicali"]},
	"gol_festival": {"n": "Festival per le strade", "k": "gol", "inizio": true},
	"gol_studenti": {"n": "Protesta degli Studenti", "k": "gol", "req_uno": ["inf_studenti", "inf_radicali", "inf_professori"]},
	"gol_onu": {"n": "Condanna delle Nazioni Unite", "k": "gol", "inizio": true},
	"ev_budget": {"n": "Budget alternativo", "k": "ev"},
	"ev_festa": {"n": "Giorno di festa", "k": "ev", "req_uno": ["inf_banchieri"]},
	"ev_coalizione": {"n": "Rompere la Coalizione", "k": "ev"},
	"ev_riforme": {"n": "Appello per le riforme", "k": "ev", "req_uno": ["inf_cristiani"]},
	"ev_chiesa": {"n": "Distruzione della Chiesa", "k": "ev", "req_uno": ["inf_chiesa"]},
	"ev_agricoltori": {"n": "Agricoltori in rivolta", "k": "ev", "req_uno": ["inf_contadini"]},
	"ev_armamenti": {"n": "Armamenti", "k": "ev", "req_uno": ["inf_contadini"]},
	"ev_corrente": {"n": "Interruzione di corrente", "k": "ev"},
	"ev_competenza": {"n": "Competenza presidenziale", "k": "ev"},
	"ev_erede": {"n": "Erede provinciale al trono", "k": "ev", "req_uno": ["inf_monarchici"]},
	"ev_riconteggio": {"n": "Riconteggio", "k": "ev"},
	"ev_spia": {"n": "Spia in Svizzera", "k": "ev", "req_uno": ["inf_professori"]},
	"ev_volantinaggio": {"n": "Studenti fanno volantinaggio", "k": "ev"},
	"ev_recesso": {"n": "Recesso estivo", "k": "ev"},
	"inf_banchieri": {"n": "Banchieri", "k": "inf", "voti": 7},
	"inf_cristiani": {"n": "Cristiani Democratici", "k": "inf", "voti": 5, "bonus": ["inf_chiesa", 10]},
	"inf_conservatori": {"n": "Conservatori", "k": "inf", "voti": 8},
	"inf_contadini": {"n": "Contadini", "k": "inf", "voti": 3},
	"inf_sindacato": {"n": "Sindacato", "k": "inf", "voti": 5},
	"inf_monarchici": {"n": "Monarchici", "k": "inf", "voti": 3},
	"inf_radicali": {"n": "Radicali", "k": "inf", "voti": 3},
	"inf_voto_truccato": {"n": "Voto truccato", "k": "inf", "voti": 8, "truccato": true},
	"inf_socialisti": {"n": "Socialisti", "k": "inf", "voti": 5, "bonus": ["inf_sindacato", 10]},
	"inf_studenti": {"n": "Studenti", "k": "inf", "voti": 3},
	"inf_chiesa": {"n": "La Chiesa", "k": "inf", "voti": 10},
	"inf_professori": {"n": "Professori Universitari", "k": "inf", "voti": 3, "bonus": ["inf_studenti", 6]},
	"don_1": {"n": "Donazione segreta del partito", "k": "don"},
	"don_2": {"n": "Donazione segreta del partito", "k": "don"},
	"don_3": {"n": "Donazione segreta del partito", "k": "don"},
	"don_4": {"n": "Donazione segreta del partito", "k": "don"},
	"voto_anarchici": {"n": "Anarchici", "k": "voto", "voti": 2},
	"voto_comunisti": {"n": "Comunisti", "k": "voto", "voti": 2},
	"voto_agricoltori": {"n": "Agricoltori", "k": "voto", "voti": 2},
	"voto_cimiteri": {"n": "Elettori dei cimiteri", "k": "voto", "voti": 2},
	"voto_multipli": {"n": "Voti Multipli", "k": "voto", "voti": 2},
	"voto_rifugiati": {"n": "Rifugiati politici", "k": "voto", "voti": 2},
	"voto_generali": {"n": "Generali in congedo", "k": "voto", "voti": 3},
	"voto_mercato": {"n": "Il Mercato Nero", "k": "voto", "voti": 3},
	"voto_classe_media": {"n": "La Classe Media", "k": "voto", "voti": 3},
}

# banconote degli aiuti allo sviluppo (come nel modulo: 51 da 1, 30 da 2, 15 da 3)
static func banconote() -> Array:
	var a := []
	for i in 51:
		a.append(1)
	for i in 30:
		a.append(2)
	for i in 15:
		a.append(3)
	return a

static func somma(a: Array) -> int:
	var s := 0
	for x in a:
		s += int(x)
	return s

## Offusca un testo con una chiave (uguale a vela() di web/js/rete.js): i segreti dei telefoni non restano in chiaro.
static func vela(testo: String, chiave: String) -> String:
	var b := testo.to_utf8_buffer()
	var k := (chiave if chiave != "" else "x").to_utf8_buffer()
	var o := PackedByteArray()
	o.resize(b.size())
	for i in b.size():
		o[i] = b[i] ^ k[i % k.size()] ^ ((i * 7 + 13) & 255)
	return Marshalls.raw_to_base64(o)

static func svela(velato: String, chiave: String) -> String:
	var b := Marshalls.base64_to_raw(velato)
	var k := (chiave if chiave != "" else "x").to_utf8_buffer()
	for i in b.size():
		b[i] = b[i] ^ k[i % k.size()] ^ ((i * 7 + 13) & 255)
	return b.get_string_from_utf8()

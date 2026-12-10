extends RefCounted
# Lisière — le traducteur d'Orvane V2 (scripts/orvane_v2.gd)
# Orvane V2 (le prototype, dans le dépôt Fourretout : orvane-v2/) publie ses mondes au contrat orvane-v2/1.0 (son CONTRAT.md) : une
# carte de zones, des lignées, et pour chacune des fiches (son corps en graphe, ce qu'elle mange, ce qu'elle sait faire). Lisière
# ne connaît que le monde d'Orvane v1 (ses biomes, ses taxons, sa carte de parcelles) : ce traducteur fait, d'un instantané V2,
# ce que le jeu sait jouer, sans rien inventer de ce que la V2 dit, et en disant ce qu'il choisit là où elle ne dit rien.
#  - LES LIEUX : chaque habitat de la V2 devient un biome de Lisière (HABITATS). Le sol, les plantes et le temps de ce biome
#    restent ceux de la copie de la v1 (donnees/) : la V2 ne publie ni herbier ni météo au format du kit ;
#  - LES BÊTES : chaque lignée devient un taxon (taxon) : sa masse, sa vitesse, ses sens, ce qu'elle mange, ses effectifs par
#    biome viennent de sa fiche ; son activité, de ce qu'elle sait faire (une ouïe nocturne : elle vit la nuit) ;
#  - LE DESSIN : Lisière dessine ses bêtes d'après un plan de corps (scripts/bestiaire.gd). Le graphe anatomique de la V2 (des
#    segments, des membres, leurs longueurs, leurs tissus) devient ce plan (corps) : le nombre de membres fait la forme (aucun :
#    un serpent ; deux : un bipède ; quatre : un quadrupède ; six : un hexapode), les longueurs font les proportions, les yeux, les
#    oreilles, la carapace et la couleur (le contraste : un camouflage, une couleur vive) suivent la fiche. Ce que la V2 ne dit
#    pas (le cou, la tête, le museau) prend une valeur moyenne, la même pour toutes ;
#  - LA CARTE : les zones de la V2 (une grille) sont les parcelles du monde ouvert, le nord en haut, entourées de mer ; le relief
#    suit leur altitude ;
#  - CE QUI REMONTE : les bêtes prises par le joueur deviennent des pressions V2 (un prélèvement : une part d'une lignée dans une
#    zone), gardées sur l'appareil : la V2 n'a pas encore de serveur qui les reçoive. (le contrat 1.5) Dans un monde qui tient la mémoire
#    des joueurs, tout ce que ses bêtes vivent d'eux remonte (les rencontres, les blessures, les effarouchements, les nourrissages…),
#    compté, avec le compte du joueur ; et la mémoire de chaque troupeau devient les dispositions de sa population (Orvane.dispositions).
#   var m := OrvaneV2.traduire(instantane, index_v1)    # { index, lieux : { biome : lieu }, carte, zones : [biome par zone] }

const CONTRAT := "orvane-v2/1.0"
# les habitats de la V2 et les biomes de Lisière : les cinq du contrat 1.0, puis ceux du contrat 1.1 (le continent du lot G, que lit le
# climat) ; un habitat inconnu (une version mineure à venir) devient une prairie
const HABITATS := {"plaine": "prairie", "foret": "foret", "falaise": "lande", "marais": "marais", "grotte": "grotte",
	"prairie": "prairie", "taiga": "taiga", "jungle": "jungle", "savane": "savane", "steppe": "steppe", "toundra": "toundra", "desert": "desert",
	"desert-froid": "desert-froid", "maquis": "maquis", "lande": "lande", "montagne": "montagne", "sommets": "sommets", "glacier": "banquise",
	"mangrove": "mangrove", "cote": "cote"}
const MER := "large"
# la plus petite bête qu'on montre dans ce monde (le kilogramme) : la V2 est faite de petites bêtes (ses rampeurs pèsent 40 g et
# comptent des milliards) ; le monde d'Orvane v1 n'en montre aucune sous 200 g
const MASSE_MIN := 0.03
const PRESSIONS := "user://orvane-v2-pressions.json"
# les couleurs d'une famille (la V2 n'en publie pas) : la robe, avant ce que le pigment y change
const ROBES := {"rampeur": [128, 114, 94], "brouteur": [158, 128, 92], "chasseur": [96, 86, 78]}
# les habitats d'eau de la V2 : des membres palmés y sont des nageoires (la bête nage, et se dessine en poisson)
const EAUX := ["lac", "riviere", "torrent", "delta", "banquise", "mer-froide", "recif", "plateau", "large"]
# ce que la V2 ne dit pas du corps, et que le dessin garde de la fondatrice de la v1 (à défaut : ces valeurs)
const COSMETIQUE := {"cou": 0.3, "tete": 0.4, "museau": 0.4, "queue": null, "cornes": 0.0, "crete": 0.0, "antennes": 0.0, "motif": "uni"}


static func lire(chemin: String) -> Dictionary:
	if not FileAccess.file_exists(chemin):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	if typeof(d) != TYPE_DICTIONARY or not compatible(str(d.get("contrat", ""))):
		return {}
	return d


# un traducteur écrit pour 1.0 lit 1.x (les versions mineures ne font qu'ajouter)
static func compatible(v: String) -> bool:
	return v.begins_with("orvane-v2/1.")


static func traduire(inst: Dictionary, index_v1: Dictionary) -> Dictionary:
	var zones: Array = inst.get("carte", {}).get("zones", [])
	var biome_zone := []
	for z in zones:
		biome_zone.append(str(HABITATS.get(str(z.get("habitat", "")), "prairie")))
	# les biomes de ce monde : ceux de la copie v1 (leur sol, leurs plantes, leur temps), et la mer qui l'entoure
	var biomes := []
	var vus := {}
	for b in biome_zone + [MER]:
		if vus.has(b):
			continue
		vus[b] = true
		var e: Dictionary = {}
		for x in index_v1.get("biomes", []):
			if str(x.get("id", "")) == b:
				e = x.duplicate(true)
		if e.is_empty():
			e = {"id": b, "nom": b, "milieu": "marin" if b == MER else "terrestre", "axes": {}}
		biomes.append(e)
	var mois := int(inst.get("carte", {}).get("mois", 6))
	var saison := "hiver" if mois in [11, 0, 1] else "printemps" if mois in [2, 3, 4] else "été" if mois in [5, 6, 7] else "automne"
	var monde := {"id": "orvane-v2-graine-%d" % int(inst.get("graine", 0)), "nom": nom(inst), "v2": {"contrat": str(inst.get("contrat", "")), "graine": int(inst.get("graine", 0)), "cycle": int(inst.get("cycle", 0))}}
	# (le contrat 1.5, le lot J) un monde qui tient la mémoire des joueurs : le kit compte ce que ses bêtes vivent des joueurs (les blessures,
	# les effarouchements, les nourrissages…), et ce monde les apprend
	if memoire(inst):
		monde["memoire"] = {"depuis": int(inst.get("cycle", 0))}
	var cycle := {"n": int(inst.get("cycle", 0)), "saison": {"nom": saison}}
	# les bêtes : un taxon par lignée, avec ses effectifs par biome
	var taxons := []
	var resumes := []
	for l in inst.get("lignees", []):
		var t := taxon(l, biome_zone)
		if t.is_empty():
			continue
		taxons.append(t)
		var bs := []
		for p in t["populations"]:
			bs.append(p["biome"])
		resumes.append({"id": t["id"], "nom": t["nom"], "famille": "animale", "regime": t["plan"]["regime"], "masse_kg": t["plan"]["masse_kg"], "biomes": bs})
	var index := {"orvane": str(index_v1.get("orvane", "1.0")), "monde": monde, "cycle": cycle, "biomes": biomes, "catalogue": {}, "evenements": [], "taxons": resumes}
	var lieux := {}
	for b in vus:
		if b == MER:
			continue
		var ts := []
		for t in taxons:
			for p in t["populations"]:
				if p["biome"] == b:
					var u: Dictionary = t.duplicate(true)
					u["populations"] = [p]
					ts.append(u)
		var info: Dictionary = {}
		for x in biomes:
			if str(x["id"]) == b:
				info = x
		lieux[b] = {"orvane": index["orvane"], "monde": {"id": monde["id"]}, "cycle": cycle, "biome": info, "taxons": ts}
	return {"index": index, "lieux": lieux, "carte": carte(inst, biome_zone), "zones": biome_zone, "instantane": inst, "herbiers": herbiers(inst, biome_zone)}


# (le contrat 1.2, le lot H d'Orvane V2 : l'herbier) les plantes de chaque biome de Lisière, d'après celles des zones qui y deviennent ce
# biome : leur place, pesée comme Orvane V2 pèse la production d'un port (flore.js, REGLES.poids), devient leur part du biome ; leur
# forme est celle de la v1 dont elles descendent, que Lisière sait dessiner (scripts/flore.gd) ; leur stade, celui de leur plus grande
# zone. Un monde sans herbier (1.0, 1.1) n'en donne pas : le jeu prend alors les plantes de sa copie de la v1.
const POIDS_PORT := {"arbre": 1.0, "buisson": 0.6, "herbe": 0.5, "roseau": 0.6, "lichen": 0.1, "succulente": 0.25, "champignon": 0.1}
# les formes de la v1 que Lisière ne dessine pas encore : la plus proche qu'il dessine (les hautes herbes de la savane, la grande herbe ;
# la sphaigne des tourbières, la mousse). La forme d'Orvane reste dans « v2 ».
const FORME_LISIERE := {"hautes_herbes": "grande_herbe", "sphaigne": "mousse"}
static func herbiers(inst: Dictionary, biome_zone: Array) -> Dictionary:
	var H = inst.get("herbier")
	if typeof(H) != TYPE_DICTIONARY:
		return {}
	var lignees := {}
	for lg in H.get("lignees", []):
		lignees[int(lg.get("id", 0))] = lg
	var par_biome := {}   # biome -> lignée -> { poids, place la plus grande, stade }
	var zones: Array = H.get("zones", [])
	for i in mini(zones.size(), biome_zone.size()):
		var b: String = biome_zone[i]
		var d: Dictionary = par_biome.get(b, {})
		for q in zones[i]:
			var id := int(q.get("lignee", 0))
			var lg: Dictionary = lignees.get(id, {})
			if lg.is_empty():
				continue
			var w := float(POIDS_PORT.get(str(lg.get("port", "herbe")), 0.5)) * float(q.get("place", 0.0))
			var e: Dictionary = d.get(id, {"poids": 0.0, "max": -1.0, "stade": "feuilles"})
			e["poids"] = float(e["poids"]) + w
			if float(q.get("place", 0.0)) > float(e["max"]):
				e["max"] = float(q.get("place", 0.0))
				e["stade"] = str(q.get("stade", "feuilles"))
			d[id] = e
		par_biome[b] = d
	var out := {}
	for b in par_biome:
		var d: Dictionary = par_biome[b]
		var total := 0.0
		for id in d:
			total += float(d[id]["poids"])
		if total <= 0.0:
			continue
		var plantes := {}
		for id in d:
			var lg: Dictionary = lignees[id]
			var part := float(d[id]["poids"]) / total
			if part < 0.0005:
				continue
			var stade: String = d[id]["stade"]
			var forme := str(lg.get("forme", lg.get("port", "herbe")))
			plantes["v2-plante-%d" % id] = {"nom": str(lg.get("nom", "")), "forme": str(FORME_LISIERE.get(forme, forme)), "port": str(lg.get("port", "herbe")),
				"hauteur_m": float(lg.get("hauteur_m", 1.0)), "part": snappedf(part, 0.0001), "stade": stade,
				"feuillage": snappedf(1.0 - float(lg.get("caduc", 0.0)), 0.01) if stade == "dormance" else 1.0, "caracteres": lg.get("caracteres", []),
				"v2": {"lignee": id, "forme": forme, "defense": float(lg.get("defense", 0.0))}}
		out[b] = {"plantes": plantes}
	return out


# (le continent du contrat 1.1, le lot G d'Orvane V2 : une carte qui a sa mer)
static func nom(inst: Dictionary) -> String:
	var continent: bool = not inst.get("carte", {}).get("mer", []).is_empty()
	return ("Le continent de la graine %d" if continent else "Le monde de la graine %d") % int(inst.get("graine", 0))


# --- une lignée, en taxon ---

static func taxon(l: Dictionary, biome_zone: Array) -> Dictionary:
	var fiches: Array = l.get("fiches", [])
	if fiches.is_empty():
		return {}
	var f: Dictionary = fiches[0]
	var a: Dictionary = f.get("anatomie", {})
	var reg: Dictionary = f.get("regime", {})
	var proies := float(reg.get("proies", 0.0))
	var plantes := float(reg.get("plantes", 0.0))
	var insectes := float(reg.get("insectes", 0.0))
	var regime := "carnivore" if proies >= 0.5 else "herbivore" if plantes >= 0.6 else "omnivore"
	var masse := float(a.get("masse_kg", 1.0))
	var caps := []
	for c in f.get("capacites", []):
		if c.get("replique", true) != false:
			caps.append(str(c.get("nom", "")))
	var comp: Dictionary = f.get("comportement", {})
	# l'activité : la nuit pour qui s'y guide (une ouïe nocturne, l'écho) ; sinon le jour (la V2 éprouve ses bêtes le jour et la nuit,
	# mais ne publie pas laquelle des deux elles préfèrent)
	var activite := "nocturne" if (caps.has("ouïe nocturne") or caps.has("écholocation")) else "diurne"
	var loco := ["marche", "course"]
	if float(comp.get("sauts", 0.0)) > 0.1 or caps.any(func(x): return str(x).contains("sautant")):
		loco.append("saut")
	if float(a.get("accroche_N", 0.0)) >= float(a.get("poids_N", 1.0)):
		loco.append("grimpe")
	if float(comp.get("enfoui", 0.0)) > 0.02:
		loco.append("fouissage")
	# (le 10 décembre 2026) des membres palmés, dans l'eau : des nageoires ; elle nage, et ne marche pas
	if nageoires(f):
		loco = ["nage"]
	var diete := {}
	if plantes > 0.0:
		diete["feuilles"] = snappedf(plantes * 0.6, 0.001)
		diete["graines"] = snappedf(plantes * 0.2, 0.001)
		diete["fruits"] = snappedf(plantes * 0.2, 0.001)
	if insectes > 0.0:
		diete["insectes"] = snappedf(insectes, 0.001)
	if proies > 0.0:
		diete["viande"] = snappedf(proies, 0.001)
	var gr: Dictionary = a.get("graphe", {}).get("adulte", {})
	var plan := {
		"regime": regime, "masse_kg": masse, "taille_m": float(gr.get("longueur_m", pow(masse / 1000.0, 1.0 / 3.0) * 2.0)),
		"locomotion": loco, "sociabilite": 0.3, "temperament": 0.5 if regime == "carnivore" else 0.25, "activite": activite,
		# (la vitesse du jeu, 45 + 15 × vitesse_rel pixels par seconde, d'après la vitesse de pointe de la V2, en mètres par seconde)
		"vitesse_rel": snappedf(clampf(2.0 + 2.2 * float(a.get("vitesse_max", 1.0)), 1.5, 8.0), 0.01),
		"perception": snappedf(clampf((float(a.get("yeux", 0.5)) + float(a.get("oreilles", 0.3))) / 1.2, 0.1, 1.0), 0.01),
		"corps": corps(l, f, regime), "diete": diete, "v2": {"lignee": int(l.get("id", 0)), "famille": str(l.get("famille", "")), "phrase": str(f.get("phrase", ""))},
	}
	# ses effectifs : par biome de Lisière, la somme de ses zones
	var par := {}
	var zs: Array = l.get("zones", [])
	for i in mini(zs.size(), biome_zone.size()):
		par[biome_zone[i]] = float(par.get(biome_zone[i], 0.0)) + float(zs[i])
	# (le contrat 1.5, le lot J) la mémoire de ses troupeaux : dans chaque biome, celle du troupeau que les joueurs voient le plus (les
	# dispositions de la v1, que le kit lit : Orvane.dispositions)
	var mem := {}
	var ms = l.get("memoire")
	if typeof(ms) == TYPE_ARRAY:
		for m in ms:
			var z := int(m.get("zone", -1))
			if z < 0 or z >= biome_zone.size():
				continue
			var b: String = biome_zone[z]
			if not mem.has(b) or float(m.get("exposition", 0.0)) > float(mem[b].get("exposition", 0.0)):
				mem[b] = m
	var pops := []
	for b in par:
		if float(par[b]) >= 1.0:
			var pop := {"biome": b, "effectif": int(round(float(par[b])))}
			if mem.has(b):
				var m: Dictionary = mem[b]
				pop["mefiance"] = float(m.get("mefiance", 0.0))
				pop["habituation"] = float(m.get("habituation", 0.0))
				pop["memoire"] = {"attrait": float(m.get("attrait", 0.0)), "traque": float(m.get("traque", 0.0)), "neophobie": float(m.get("neophobie", 0.5)), "agressivite": float(m.get("agressivite", 0.0))}
				if typeof(m.get("attitude")) == TYPE_STRING:
					pop["attitude"] = m["attitude"]
			pops.append(pop)
	var ep := str(l.get("epithete", f.get("epithete", "")))
	return {"id": "v2-%d" % int(l.get("id", 0)), "nom": ("%s %s" % [str(l.get("nom", "?")), ep]).strip_edges(), "eteint": null, "statut": "stable",
		"plan": plan, "populations": pops, "phenotypes": []}


# (le contrat 1.4, le lot I d'Orvane V2 : le monde part des lignées de la v1) le plan de corps de la lignée de la v1 dont elle descend
# (vide sinon) : le dessin en garde ce que la V2 ne dit pas (corps, plus bas)
static func corps_v1(l: Dictionary) -> Dictionary:
	var v1 = l.get("v1", null)
	if typeof(v1) != TYPE_DICTIONARY or typeof(v1.get("corps", null)) != TYPE_DICTIONARY:
		return {}
	return (v1["corps"] as Dictionary).duplicate()


# la membrane la plus large de ses membres (0 : aucune ; une nageoire, ou une aile de peau, à partir de 0,5)
static func membrane(f: Dictionary) -> float:
	var m := 0.0
	for x in f.get("anatomie", {}).get("graphe", {}).get("adulte", {}).get("noeuds", []):
		if str(x.get("type", "")) == "membre":
			m = maxf(m, float(x.get("tissus", {}).get("membrane", 0.0)))
	return m


static func nageoires(f: Dictionary) -> bool:
	return EAUX.has(str(f.get("habitat", ""))) and membrane(f) >= 0.5


# --- le plan de corps (ce que dessine scripts/bestiaire.gd) ---
# (le 10 décembre 2026) Le corps que la V2 a fait évoluer, lu sur son graphe anatomique ; de la lignée de la v1 dont elle descend,
# il ne garde que ce que la V2 ne dit pas (la tête, le museau, le cou, la queue, les cornes, la crête, les antennes, le motif), pour
# qu'une bête reste reconnaissable. Jusque-là, une lignée qui descendait de la v1 était dessinée comme sa fondatrice, telle quelle :
# une lignée qui avait gagné des nageoires, perdu ses pattes ou pris une carapace était dessinée comme son ancêtre (102 lignées sur
# 241 du monde en ligne n'avaient pas le nombre de membres de leur dessin). Le même calcul que celui de la vue au format v1 d'Orvane
# (v2/vuev1.js, corpsDe), qui dessine les bêtes pour l'Observatoire et les jeux branchés sur la v1.
#   - LES MEMBRES font la forme : aucun, un serpent ; deux, un bipède ; quatre, un quadrupède ; six ou plus, un hexapode (jusqu'à huit
#     pattes). Dans l'eau, des membres palmés (une membrane d'au moins 0,5) sont des nageoires : la bête nage, et se dessine en
#     serpent à nageoires (sur les flancs, et sur le dos avec six membres ou plus). Sur terre, des membres palmés qui servent en
#     l'air (au moins 10 % du temps en l'air) portent des ailes de peau, sans retirer de pattes ;
#   - LES LONGUEURS font les proportions : la longueur du corps rapportée à sa masse (un corps allongé, ou trapu), la longueur des
#     membres rapportée au corps (la hauteur des pattes) ; la queue reste celle de la v1 (sans v1 : d'après les segments) ;
#   - LES TISSUS : une carapace (au moins 0,2) sur le dos, segmentée sur un corps de quatre segments ou plus ; sinon, des plaques
#     dures (au moins 0,3) en rangée le long du dos. Les oreilles sont celles de la V2 ;
#   - LA COULEUR : celle de son régime (un brouteur, un chasseur, un mangeur d'insectes), tirée par son pigment (un contraste sous 1 :
#     un camouflage, plus terne et plus vert ; au-dessus, une couleur vive, plus chaude) ; une toxine (au moins 0,05) ou une couleur
#     vive se voient en bandes, un camouflage en taches ; sinon, le motif de la v1.
static func corps(l: Dictionary, f: Dictionary, regime: String) -> Dictionary:
	var a: Dictionary = f.get("anatomie", {})
	var gr: Dictionary = a.get("graphe", {}).get("adulte", {})
	var noeuds: Array = gr.get("noeuds", [])
	var n := 0
	var nseg := 0
	var long_m := 0.0
	var plaque := 0.0
	for x in noeuds:
		var t := str(x.get("type", ""))
		if t == "membre":
			n += 1
			long_m += float(x.get("longueur_m", 0.0))
		elif t == "segment":
			nseg += 1
		plaque = maxf(plaque, float(x.get("tissus", {}).get("plaque", 0.0)))
	var v1 := corps_v1(l)
	var base: Dictionary = COSMETIQUE.duplicate()
	for k in COSMETIQUE:
		if v1.has(k) and v1[k] != null:
			base[k] = v1[k]
	if v1.is_empty():
		base["museau"] = 0.55 if regime == "carnivore" else 0.4
	var mb := membrane(f)
	var dans_eau := EAUX.has(str(f.get("habitat", "")))
	var air := float(f.get("comportement", {}).get("air", 0.0))
	var nag := dans_eau and mb >= 0.5
	var ailes := not dans_eau and mb >= 0.5 and air >= 0.1
	# la forme, et les pattes (des nageoires ne sont pas des pattes ; des ailes de peau, tendues entre les membres, n'en retirent pas)
	var pattes := 0
	if not nag:
		pattes = 0 if n <= 1 else 2 if n <= 3 else 4 if n <= 5 else mini(8, int(round(n / 2.0)) * 2)
	var forme := "serpent" if pattes == 0 else "bipede" if pattes == 2 else "quadrupede" if pattes == 4 else "hexapode"
	# les proportions
	var L0 := float(gr.get("longueur_m", 0.0))
	var L := maxf(L0 if L0 > 0.0 else 0.1, 0.001)
	var m0 := float(a.get("masse_kg", 0.0))
	var masse := maxf(m0 if m0 > 0.0 else 1.0, 0.001)
	var lm := long_m / n if n > 0 else 0.0
	var long_ := clampf((L / pow(masse / 1000.0, 1.0 / 3.0) - 1.0) / 2.0, 0.25, 0.95)
	var haut := 0.0 if pattes == 0 else clampf(lm / L * 1.1, 0.2, 0.9)
	var segments := int(gr.get("segments", 0))
	if segments <= 0:
		segments = nseg if nseg > 0 else 2
	var queue := float(base["queue"]) if base["queue"] != null else clampf(0.3 + 0.1 * (segments - 2), 0.1, 0.7)
	# les organes : ceux de la V2 (nageoires, ailes, carapace, plaques), et les ornements de la v1 (cornes, crête, antennes)
	var organes := []
	var carapace := float(a.get("carapace", 0.0))
	if nag:
		var rap := minf(1.0, lm / (L / maxf(1.0, segments)))
		if rap <= 0.0 or is_nan(rap):
			rap = 1.0
		organes.append({"type": "nageoires", "place": "flancs", "nombre": 2, "taille": snappedf(clampf(0.3 + 0.5 * mb * rap, 0.2, 1.0), 0.01), "forme": "voiles" if mb >= 0.8 else "courtes"})
		if n >= 6:
			organes.append({"type": "nageoires", "place": "dos", "nombre": 1, "taille": snappedf(clampf(0.2 + 0.4 * mb, 0.2, 1.0), 0.01), "forme": "courtes"})
	if ailes:
		organes.append({"type": "ailes", "place": "flancs", "nombre": 2, "taille": snappedf(clampf(0.3 + air, 0.3, 1.0), 0.01), "forme": "membranes"})
	if carapace >= 0.2:
		organes.append({"type": "carapace", "place": "dos", "nombre": 1, "taille": snappedf(carapace, 0.01), "forme": "segmentee" if segments >= 4 else "bombee"})
	elif plaque >= 0.3:
		organes.append({"type": "plaques", "place": "dos", "nombre": clampi(segments * 2, 3, 9), "taille": snappedf(plaque, 0.01), "forme": "triangles"})
	for o in ["cornes", "crete", "antennes"]:
		if float(base[o]) >= 0.2:
			organes.append({"type": o, "taille": snappedf(float(base[o]), 0.01)})
	# la couleur, et le motif
	var famille := "chasseur" if regime == "carnivore" else "rampeur" if float(f.get("regime", {}).get("insectes", 0.0)) >= 0.5 else "brouteur"
	var contraste := float(a.get("contraste", 1.0))
	var robe: Array = ROBES[famille].duplicate()
	var vers: Array = [104, 114, 82] if contraste < 1.0 else [196, 118, 58]
	var k := clampf(absf(contraste - 1.0) * 2.5, 0.0, 0.8)
	for i in 3:
		robe[i] = int(round(lerpf(float(robe[i]), float(vers[i]), k)))
	var sombre := [int(round(robe[0] * 0.62)), int(round(robe[1] * 0.62)), int(round(robe[2] * 0.62))]
	var ventre := [mini(255, int(round(robe[0] * 1.32))), mini(255, int(round(robe[1] * 1.3))), mini(255, int(round(robe[2] * 1.28)))]
	var motif := "bandes" if (float(a.get("toxine", 0.0)) >= 0.05 or contraste > 1.05) else "taches" if contraste < 0.95 else str(base["motif"])
	return {
		"forme": forme, "pattes": pattes, "long": snappedf(long_, 0.01), "haut": snappedf(haut, 0.01),
		"cou": float(base["cou"]), "tete": float(base["tete"]), "museau": float(base["museau"]),
		"oreilles": snappedf(clampf(float(a.get("oreilles", 0.3)), 0.05, 1.0), 0.01), "queue": snappedf(queue, 0.01),
		"cornes": float(base["cornes"]), "crete": float(base["crete"]), "ailes": snappedf(clampf(0.3 + air, 0.3, 1.0), 0.01) if ailes else 0.0,
		"carapace": snappedf(carapace if carapace >= 0.2 else 0.0, 0.01), "antennes": float(base["antennes"]),
		"motif": motif, "organes": organes, "couleurs": {"robe": robe, "sombre": sombre, "ventre": ventre, "oeil": [36, 30, 26]},
	}


# --- la carte : les zones de la V2 en parcelles (donnees/carte.json, outils/carte.js), le nord en haut, la mer autour ---

static func carte(inst: Dictionary, biome_zone: Array) -> Dictionary:
	var c: Dictionary = inst.get("carte", {})
	var larg := int(c.get("larg", 8))
	var haut := int(c.get("haut", 5))
	var cote := 16000.0
	var parcelles := []
	# (chaque zone à sa case : la grille du contrat 1.0 était pleine ; le continent du contrat 1.1 a sa mer, ses îles : une case sans
	# zone est de la mer)
	var par_case := {}
	var zones: Array = c.get("zones", [])
	for i in zones.size():
		par_case[Vector2i(int(zones[i].get("x", 0)), int(zones[i].get("y", 0)))] = i
	# (le contrat 1.3, le lot M d'Orvane V2 : une zone de mer gelée, la banquise, devient une parcelle où l'on marche)
	var glaces := {}
	for m in c.get("mers", []):
		if str(m.get("habitat", "")) == "banquise":
			glaces[Vector2i(int(m.get("x", 0)), int(m.get("y", 0)))] = true
	var terre := func(x: int, y: int) -> bool: return par_case.has(Vector2i(x, y)) or glaces.has(Vector2i(x, y))
	var id_de := func(x: int, y: int) -> String:
		if par_case.has(Vector2i(x, y)):
			return "z%d" % int(zones[par_case[Vector2i(x, y)]].get("id", par_case[Vector2i(x, y)]))
		if glaces.has(Vector2i(x, y)):
			return "banquise~%d,%d" % [x, y]
		return "%s~%d,%d" % [MER, x, y]
	for y in range(-1, haut + 1):
		for x in range(-1, larg + 1):
			var id: String = id_de.call(x, y)
			var dedans: bool = terre.call(x, y)
			var p := {"id": id, "type": MER, "x": (x - (larg - 1) / 2.0) * cote, "y": ((haut - 1) / 2.0 - y) * cote, "voisines": []}
			if glaces.has(Vector2i(x, y)):
				p["type"] = "banquise"
			elif dedans:
				var i: int = par_case[Vector2i(x, y)]
				var z: Dictionary = zones[i]
				p["type"] = biome_zone[i]
				# (le relief : la V2 dit l'altitude de chaque zone ; une falaise de mille mètres a ses parois et ses cols)
				if p["type"] != "grotte":
					p["haut"] = snappedf(smoothstep(350.0, 1300.0, float(z.get("altitude_m", 0.0))) * 0.9, 0.001)
			else:
				p["bord"] = true
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var vx: int = x + dx
					var vy: int = y + dy
					if (dx == 0 and dy == 0) or vx < -1 or vy < -1 or vx > larg or vy > haut:
						continue
					# (deux terres qui ne se touchent que par un coin, la mer des deux côtés, ne se relient pas : la V2 ne passe
					# d'une zone qu'à ses quatre voisines, et un détroit en diagonale sépare encore une île)
					if dx != 0 and dy != 0 and dedans and terre.call(vx, vy) \
							and not terre.call(x + dx, y) and not terre.call(x, y + dy):
						continue
					p["voisines"].append(id_de.call(vx, vy))
			parcelles.append(p)
	return {"v": 1, "monde": "orvane-v2", "graine": int(inst.get("graine", 0)), "cote": cote, "parcelles": parcelles}


# --- ce qui remonte : les bêtes prises, en pressions V2 (CONTRAT.md, « Les pressions ») ---

# evenements : ce que le kit a compté (Orvane._evenements) ; rend le message V2 (pressions vide : rien à renvoyer)
# (le contrat 1.5, le lot J) un monde qui tient la mémoire des joueurs : il reçoit toutes les actions (ACTIONS_15), comptées, avec leur moyen
static func memoire(inst: Dictionary) -> bool:
	var m := RegEx.create_from_string("^orvane-v2/(\\d+)\\.(\\d+)$").search(str(inst.get("contrat", "")))
	return m != null and int(m.get_string(1)) == 1 and int(m.get_string(2)) >= 5
const ACTIONS_15 := ["rencontre", "prelevement", "capture", "liberation", "nourrissage", "blessure", "effarouchement", "pillage", "attaque", "joueur_tombe"]
const MOYENS_15 := ["melee", "distance", "piege", "feu", "lumiere", "bruit"]
# compte : le joueur, opaque (le contrat 1.5 : les plafonds de chaque compte) ; sans lui, le jeu est son seul compte
static func pressions(evenements: Array, inst: Dictionary, compte: String = "") -> Dictionary:
	var m15 := memoire(inst)
	var par := {}
	for e in evenements:
		var action := str(e.get("action", ""))
		var taxon := str(e.get("taxon", ""))
		var parcelle := str(e.get("parcelle", ""))
		if not taxon.begins_with("v2-") or not parcelle.begins_with("z"):
			continue
		if not (action in ["prelevement", "capture"]) and not (m15 and action in ACTIONS_15):
			continue
		var moyen := str(e.get("moyen", "")) if m15 and str(e.get("moyen", "")) in MOYENS_15 else ""
		var lignee := int(taxon.substr(3))
		var zone := int(parcelle.substr(1))
		var cle := "%d:%d:%s:%s" % [lignee, zone, action, moyen]
		par[cle] = {"lignee": lignee, "zone": zone, "action": action, "moyen": moyen, "n": float(par.get(cle, {}).get("n", 0.0)) + float(e.get("n", 0.0))}
	var out := []
	for k in par:
		var p: Dictionary = par[k]
		# un prélèvement, une capture : une part de ses bêtes dans la zone (comme la 1.0) ; le reste (la 1.5) : un compte
		if p["action"] in ["prelevement", "capture"]:
			var effectif := 0.0
			for l in inst.get("lignees", []):
				if int(l.get("id", -1)) == int(p["lignee"]):
					var zs: Array = l.get("zones", [])
					if int(p["zone"]) < zs.size():
						effectif = float(zs[int(p["zone"])])
			if effectif <= 0.0:
				continue
			var q := {"type": p["action"] if m15 else "prelevement", "lignee": p["lignee"], "zone": p["zone"], "part": minf(1.0, float(p["n"]) / effectif), "raison": "chasse" if p["action"] == "prelevement" else "capture"}
			if p["moyen"] != "":
				q["moyen"] = p["moyen"]
			out.append(q)
		else:
			var q2 := {"type": p["action"], "lignee": p["lignee"], "zone": p["zone"], "n": minf(10000.0, float(p["n"]))}
			if p["moyen"] != "":
				q2["moyen"] = p["moyen"]
			out.append(q2)
	var message := {"contrat": str(inst.get("contrat", CONTRAT)) if m15 else CONTRAT, "cycle": int(inst.get("cycle", 0)), "jeu": "lisiere", "pressions": out}
	if m15:
		if compte != "":
			message["compte"] = compte
		# (un message renvoyé avec le même identifiant ne compte qu'une fois)
		var c := Crypto.new()
		message["id"] = c.generate_random_bytes(16).hex_encode()
	return message


# les pressions gardées sur l'appareil (la V2 n'a pas encore de serveur qui les reçoive) : on ajoute un message
static func garder(message: Dictionary) -> int:
	if message.get("pressions", []).is_empty():
		return garde().size()
	var tout := garde()
	tout.append(message)
	var f := FileAccess.open(PRESSIONS, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"contrat": CONTRAT, "messages": tout}))
	return tout.size()


static func garde() -> Array:
	if not FileAccess.file_exists(PRESSIONS):
		return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(PRESSIONS))
	return d.get("messages", []) if typeof(d) == TYPE_DICTIONARY and typeof(d.get("messages")) == TYPE_ARRAY else []

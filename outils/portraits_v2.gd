extends SceneTree
# Lisière — LES BÊTES DE LA GRAINE 1, DESSINÉES (outils/portraits_v2.gd)
# Le portrait de chaque lignée du monde de la graine 1 d'Orvane V2, telle que Lisière la dessine d'après le plan de corps que le
# traducteur tire de son graphe (scripts/orvane_v2.gd, scripts/bestiaire.gd) ; à côté, deux bêtes du monde d'Orvane v1, pour
# l'échelle et le trait. Une image PNG par bête dans le dossier donné.
#   outils/godot.sh --headless --path . --script outils/portraits_v2.gd -- <dossier>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dossier: String = args[0] if args.size() > 0 else "user://portraits-v2"
	DirAccess.make_dir_recursive_absolute(dossier)
	var V2 := load("res://scripts/orvane_v2.gd")
	var Best := load("res://scripts/bestiaire.gd")
	var index_v1 = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/index.json"))
	var inst: Dictionary = V2.lire("res://donnees/orvane-v2/graine-1.json")
	var m: Dictionary = V2.traduire(inst, index_v1)
	var vus := {}
	var n := 0
	for b in m["lieux"]:
		for t in m["lieux"][b]["taxons"]:
			if vus.has(t["id"]):
				continue
			vus[t["id"]] = true
			var plan: Dictionary = t["plan"]
			var l: float = Best.largeur_de(float(plan["masse_kg"]), Best.est_chasseur(plan))
			var p: Dictionary = Best.portrait(t, l * 3.0)
			if p.is_empty():
				print("pas de dessin : ", t["nom"])
				continue
			var nom := "%s/v2-%s.png" % [dossier, str(t["nom"]).split(" ")[0].to_lower()]
			p["image"].save_png(nom)
			print("%s : %s, %d pattes, %s, %.3f kg, %s" % [t["nom"], plan["corps"]["forme"], int(plan["corps"]["pattes"]), plan["corps"]["motif"], float(plan["masse_kg"]), plan["activite"]])
			n += 1
	# deux bêtes du monde d'Orvane v1 (la prairie), pour comparer
	var prairie = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/biomes/prairie.json"))
	var pris := {}
	for t in prairie["taxons"]:
		var c = t.get("plan", {}).get("corps", {})
		if typeof(c) != TYPE_DICTIONARY or pris.has(str(c.get("forme", ""))) or not (str(c.get("forme", "")) in ["quadrupede", "hexapode"]):
			continue
		pris[str(c["forme"])] = true
		var plan: Dictionary = t["plan"]
		var p: Dictionary = Best.portrait(t, Best.largeur_de(float(plan["masse_kg"]), Best.est_chasseur(plan)) * 3.0)
		if not p.is_empty():
			p["image"].save_png("%s/v1-%s.png" % [dossier, str(t["nom"]).split(" ")[0].to_lower()])
			print("(v1) %s : %s, %.3f kg" % [t["nom"], c["forme"], float(plan["masse_kg"])])
	print("%d portraits dans %s" % [n, dossier])
	quit()

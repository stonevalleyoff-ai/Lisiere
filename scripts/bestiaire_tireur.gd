extends RefCounted
# Lisière — le bestiaire : une créature du tireur (scripts/bestiaire_tireur.gd)
# Les bêtes du monde test (donnees/tireur.json, outils/tireur.js) ne viennent pas d'Orvane : le tireur (dépôt Fourretout) les
# a tirées. Chacune arrive avec son squelette posé au repos, vu de côté (plan.corps.tireur : la ligne du corps du museau au bout
# de la queue et son rayon, chaque membre avec ses articulations et ses largeurs, en mètres), et sa robe (le tégument, les
# couleurs, l'ombrage du ventre, le dessin, les marques, la tête, les ornements, la queue). Ici, on la redessine à l'encre, à
# la manière du reste du bestiaire : le corps en trois morceaux (la queue, le tronc, le cou et la tête), les pattes qui portent
# données au jeu avec leurs os (il les fait marcher : scripts/bete.gd), les bras, les ailes et les nageoires posés comme le
# tireur les pose, puis la peau (poils, plumes, écailles, peau nue), le dessin de la robe, et les ornements.
# N'importe quel plan de corps passe : deux, quatre, six pattes, des bras, des ailes de peau ou de plumes, pas de membre du tout.

const Planche := preload("res://scripts/bestiaire_planche.gd")
const P := preload("res://scripts/palette.gd")
const DEG := PI / 180.0


# où sont les choses, en pixels montrés : la ligne du corps, sa surface, le repère de la tête
class Mesures:
	var u := 1.0                        # pixels par mètre
	var cx := 0.0                       # le milieu de la bête (mètres)
	var dy := 0.0                       # ce dont on la descend (mètres) : ce qui vole ou nage se tient près du sol
	var d := 1.0                        # l'épaisseur du tronc
	var rt := 1.0                       # le rayon de la tête
	var lt := 1.0                       # sa longueur
	var ang := 0.0                      # son angle (radians, vers le haut)
	var at := Vector2.RIGHT             # son axe, vers le museau
	var bt := Vector2.UP                # vers le haut du crâne
	var c0 := Vector2.ZERO              # la nuque
	var pts := PackedVector2Array()     # la ligne du corps, du museau au bout de la queue
	var ray := PackedFloat32Array()     # son rayon en chaque point
	var tgs := PackedVector2Array()     # sa direction, vers la queue
	var nor := PackedVector2Array()     # sa normale, vers le ventre
	var lon := PackedFloat32Array()     # la longueur parcourue depuis le museau
	var zone := PackedInt32Array()      # 0 la tête, 1 le cou, 2 le tronc, 3 la queue
	var i_s := 0                        # l'épaule (le premier point du tronc)
	var i_p := 0                        # le bassin (le dernier point du tronc)
	var i_q := -1                       # le premier point de la queue (-1 : pas de queue)
	var oeil := Vector2.ZERO            # l'œil

	# un point donné en mètres par le tireur
	func v(a) -> Vector2:
		return Vector2((float(a[0]) - cx) * u, -(float(a[1]) - dy) * u)

	# une direction donnée par son angle (radians, y vers le haut)
	func dir(a: float) -> Vector2:
		return Vector2(cos(a), -sin(a))

	# un point de la tête : x de 0 (la nuque) à 1 (le bout du museau), y en rayons de tête (vers le haut du crâne)
	func h(x: float, y: float) -> Vector2:
		return c0 + at * (x * lt) + bt * (y * rt)

	# un point de la surface du corps : au point i de la ligne, à la fraction t du rayon (+1 : le dos, -1 : le ventre)
	func s(i: int, t: float) -> Vector2:
		return pts[i] - nor[i] * (ray[i] * t)

	# le même, à la longueur l le long de la ligne
	func sl(l: float, t: float) -> Vector2:
		var i := 0
		while i < pts.size() - 2 and lon[i + 1] < l:
			i += 1
		var f := clampf((l - lon[i]) / maxf(lon[i + 1] - lon[i], 0.001), 0.0, 1.0)
		return pts[i].lerp(pts[i + 1], f) - nor[i].lerp(nor[i + 1], f).normalized() * (lerpf(ray[i], ray[i + 1], f) * t)

	func tl(l: float) -> Vector2:
		var i := 0
		while i < pts.size() - 2 and lon[i + 1] < l:
			i += 1
		return tgs[i]


static func dessiner(p) -> void:
	var t = p.corps.get("tireur", {})
	if typeof(t) != TYPE_DICTIONARY or not t.has("ligne") or not t.has("robe"):
		return
	var robe: Dictionary = t["robe"]
	var m := _mesurer(p, t, robe)
	var C := _couleurs(p, robe)
	var membres: Array = t.get("membres", [])
	var os: Array = t.get("os", [])
	var porte := membres.any(func(x): return (str(x["genre"]) == "patte" and bool(x.get("appui", false))) or str(x["genre"]) == "os-aile")
	# (sans rien qui la porte, elle rampe, nage ou vole : le jeu la fait onduler, il lui faut de la place)
	p.onde = not porte
	p.ombre((m.pts[m.i_s].x + m.pts[m.i_p].x) * 0.5, absf(m.pts[m.i_s].x - m.pts[m.i_p].x) * 0.5 + m.d * 0.55)
	var fin := m.pts.size() - 1
	var l_s: float = m.lon[m.i_s]
	var l_p: float = m.lon[m.i_p]
	# ce que porte la peau, sur un morceau du corps (de la longueur l0 à l1) : le dos, le ventre, le dessin, la texture
	var peau := func(l0: float, l1: float, k: float):
		_ombrage(p, m, C, robe, l0, l1)
		_motif(p, m, C, robe, l0, l1, k)
		_texture(p, m, C, robe, l0, l1)

	# --- la queue : derrière le corps, elle plie autour de sa racine (scripts/bete.gd) ---
	if m.i_q >= 0:
		p.calque("queue")
		p.pivot("queue", m.pts[m.i_p])
		var type_q := str(robe.get("queue", {}).get("type", "simple"))
		if type_q == "eventail":
			_eventail(p, m, C, robe)
		_morceau(p, m, C, m.i_p, fin, false, true, func():
			peau.call(l_p, m.lon[fin], 0.7)
			_marques_queue(p, m, C, robe, l_p, m.lon[fin]))
		_crete(p, m, C, robe, l_p, lerpf(l_p, m.lon[fin], 0.45))
		_bout_de_queue(p, m, C, type_q)

	# --- de l'autre côté du corps : les bras, les ailes, les nageoires, les pattes qui ne portent pas ---
	p.calque("corps")
	for x in membres:
		if bool(x["loin"]) and not _sur_le_cou(x, os):
			_membre(p, m, C, robe, x)

	# --- les pattes qui portent : le jeu les anime, avec leurs os ---
	for x in membres:
		if (str(x["genre"]) == "patte" and bool(x.get("appui", false))) or str(x["genre"]) == "os-aile":
			_patte(p, m, C, robe, x)

	# --- le tronc (il passe un peu sous le cou, et sur la racine de la queue) ---
	var i0 := maxi(m.i_s - 1, 0)
	var i1 := mini(m.i_p + 1, fin) if m.i_q >= 0 else fin
	_morceau(p, m, C, i0, i1, false, m.i_q < 0, func():
		peau.call(m.lon[i0], m.lon[i1], 1.0)
		_marques_tronc(p, m, C, robe, l_s, l_p)
		_attaches(p, m, C, membres))

	# --- par-dessus : ce que porte le dos, puis les membres de ce côté-ci ---
	p.calque("dessus")
	_dos(p, m, C, robe, l_s, l_p)
	for x in membres:
		if not bool(x["loin"]) and not _sur_le_cou(x, os):
			_membre(p, m, C, robe, x)

	# --- le cou et la tête : ils pivotent à l'épaule (la bête broute, flaire, regarde) ---
	p.calque("tete")
	p.pivot("tete", m.pts[m.i_s])
	_tete(p, m, C, robe, t, peau)
	if bool(p.plan.get("montrer_os", false)):
		_os(p, m, t)


# ============================================================ LES MESURES ============================================================

static func _mesurer(p, t: Dictionary, robe: Dictionary) -> Mesures:
	var m := Mesures.new()
	var b: Array = t["boite"]
	var rep: Dictionary = t["reperes"]
	var au_sol := str(t.get("milieu", "sol")) == "sol"
	var ligne: Array = t["ligne"]
	# (sans aucun membre, au sol : un corps qui rampe. Vu de côté, ce serait un trait : on le repose en ruban sinueux)
	var sinueux: bool = au_sol and (t.get("membres", []) as Array).is_empty()
	if sinueux:
		ligne = _sinueux(ligne, float(t["d"]))
		b = [1e9, 0.0, -1e9, 0.0]
		for q in ligne:
			b[0] = minf(b[0], float(q[0]) - float(q[2]))
			b[2] = maxf(b[2], float(q[0]) + float(q[2]))
			b[3] = maxf(b[3], float(q[1]) + float(q[2]))
	else:
		b = b.duplicate()
		var q_: Dictionary = robe.get("queue", {})
		if str(q_.get("type", "")) == "eventail" and not ligne.is_empty():
			# (les plumes dépassent le bout de la queue : on leur fait de la place)
			var bout: Array = ligne[ligne.size() - 1]
			b[0] = minf(float(b[0]), float(bout[0]) - float(t["d"]) * (2.1 if bool(q_.get("traine", false)) else 0.85))
	var large := maxf(float(b[2]) - float(b[0]), 0.001)
	# (ce qui vole ou nage se tient au-dessus du sol d'un dixième de sa hauteur)
	var bas := 0.0 if au_sol else float(b[1]) - 0.1 * (float(b[3]) - float(b[1]))
	var haut := maxf(float(b[3]) - bas, 0.001)
	# (la bête tient dans la largeur que lui donne sa masse ; des ailes levées peuvent monter plus haut qu'elle n'est longue)
	m.u = minf(p.L * 0.92 / large, p.L * 1.45 / haut)
	m.cx = (float(b[0]) + float(b[2])) * 0.5
	m.dy = bas
	m.d = float(t["d"]) * m.u
	m.rt = float(rep["rTete"]) * m.u
	m.lt = float(rep["tete"]) * m.u
	m.ang = float(rep["angTete"])
	m.c0 = m.v(rep["C0"])
	for q in ligne:
		m.pts.append(m.v(q))
		m.ray.append(maxf(float(q[2]) * m.u, p.e * 0.9))
		m.zone.append(int(q[3]))
	if sinueux:
		# (la tête suit le ruban : de la nuque au bout du museau)
		var nuque := maxi(m.zone.find(1), 1)
		m.c0 = m.pts[nuque]
		m.lt = maxf(m.c0.distance_to(m.pts[0]), 1.0)
		m.ang = atan2(-(m.pts[0].y - m.c0.y), m.pts[0].x - m.c0.x)
	m.at = m.dir(m.ang)
	m.bt = Vector2(-sin(m.ang), -cos(m.ang))
	m.oeil = m.h(0.5, 0.3) if sinueux else m.v(t.get("oeil", [0, 0, 0.01]))
	# (un bec : le bout du museau s'effile)
	if str(robe.get("tete", {}).get("bouche", "museau")) != "museau":
		m.ray[0] = 0.16 * m.rt
		m.ray[1] = minf(m.ray[1], 0.56 * m.rt)
	m.i_q = m.zone.find(3)
	if m.i_q < 0:
		# (sans queue : une croupe ronde, pas un tronc coupé net)
		var k := m.pts.size() - 1
		var sens := (m.pts[k] - m.pts[k - 1]).normalized()
		var r0: float = m.ray[k]
		for c in [[0.2, 0.9], [0.38, 0.68], [0.5, 0.36]]:
			m.pts.append(m.pts[k] + sens * (float(c[0]) * m.d))
			m.ray.append(float(c[1]) * r0)
			m.zone.append(2)
		m.i_p = k
	else:
		m.i_p = m.i_q - 1
		# (une queue en panache se gonfle ; un long poil l'épaissit)
		var genre := str(robe.get("queue", {}).get("type", "simple"))
		var lp := float(robe.get("couvert", {}).get("longueur", 0.0))
		var nq := m.pts.size() - m.i_q
		for i in range(m.i_q, m.pts.size()):
			var f := float(i - m.i_q + 1) / nq
			if genre == "panache":
				m.ray[i] = maxf(m.ray[i], m.d * (0.07 + 0.24 * pow(sin(PI * pow(f, 0.75)), 0.9)))
			elif str(robe.get("tegument", "")) == "poils" and lp > 0.4:
				m.ray[i] = maxf(m.ray[i], 0.05 * m.d * lp)
	m.i_s = maxi(m.zone.find(2), 1)
	var n := m.pts.size()
	var l := 0.0
	for i in n:
		if i > 0:
			l += m.pts[i].distance_to(m.pts[i - 1])
		m.lon.append(l)
		var tg := (m.pts[mini(i + 1, n - 1)] - m.pts[maxi(i - 1, 0)]).normalized()
		m.tgs.append(tg)
		m.nor.append(tg.orthogonal())
	return m


# un corps sans membre, reposé : la même ligne (ses longueurs, ses rayons), couchée au sol en méandres et vue d'un peu haut,
# comme les serpents de Lisière (scripts/bestiaire_serpent.gd) — la tête à droite, un peu levée
static func _sinueux(ligne: Array, d: float) -> Array:
	const KY := 0.55            # le sol est vu de biais : ce qui s'éloigne s'écrase
	const N := 44
	var lon := [0.0]
	for i in range(1, ligne.size()):
		lon.append(float(lon[i - 1]) + Vector2(float(ligne[i][0]), float(ligne[i][1])).distance_to(Vector2(float(ligne[i - 1][0]), float(ligne[i - 1][1]))))
	var total: float = maxf(float(lon[lon.size() - 1]), 0.001)
	# (un corps très fin ne serait qu'un trait d'encre : on l'épaissit jusqu'à ce qu'on voie sa robe)
	var r_max := 0.001
	for q in ligne:
		r_max = maxf(r_max, float(q[2]))
	var gros := clampf(0.032 * total / r_max, 1.0, 3.0)
	d *= gros
	var ampl := minf(0.075 * total, 2.4 * d)
	var onde := total / 2.3
	var o := []
	var x := 0.0
	var a0 := 0.0
	var j := 0
	for k in N + 1:
		var s := total * k / float(N)
		while j < ligne.size() - 2 and float(lon[j + 1]) < s:
			j += 1
		var f := clampf((s - float(lon[j])) / maxf(float(lon[j + 1]) - float(lon[j]), 1e-6), 0.0, 1.0)
		var r := lerpf(float(ligne[j][2]), float(ligne[j + 1][2]), f) * gros
		var u := s / total
		# (la tête ne serpente pas ; le bout de la queue, moins)
		var a := ampl * smoothstep(0.05, 0.3, u) * (1.0 - 0.45 * smoothstep(0.75, 1.0, u)) * sin(TAU * s / onde + 0.6)
		if k > 0:
			var ds := total / float(N)
			x -= sqrt(maxf(ds * ds - (a - a0) * (a - a0), 0.09 * ds * ds))
		a0 = a
		var leve := 0.9 * d * pow(1.0 - minf(u / 0.16, 1.0), 2.0)
		o.append([x, r + KY * (a + ampl) + leve, r, int(ligne[j + 1][3]) if f > 0.5 else int(ligne[j][3])])
	return o


# les couleurs de la robe, ramenées aux pigments du carnet (comme scripts/bestiaire.gd, tons)
static func _couleurs(p, robe: Dictionary) -> Dictionary:
	var k: Dictionary = robe.get("couleurs", {})
	var T: Dictionary = p.tons
	var C := T.duplicate()
	var dos: Color = T["dos"]
	var motif := _c(k.get("motif"), dos)
	C["motif"] = _acc(motif, 0.4, 0.14, 0.9)
	C["accent"] = _acc(_c(k.get("accent"), dos), 0.66, 0.3, 0.86)
	C["sombre"] = _acc(_c(k.get("sombre"), dos.darkened(0.4)), 0.3, 0.12, 0.3)
	C["clair"] = _acc(_c(k.get("clair"), T["ventre"]), 0.18, 0.8, 0.95)
	C["corne"] = _acc(_c(k.get("corne"), Color("cebc96")), 0.3, 0.24, 0.84)
	C["griffe"] = _acc(_c(k.get("griffe"), Color("78685a")), 0.3, 0.2, 0.6)
	C["nu"] = _acc(_c(k.get("nu"), Color("a58779")), 0.34, 0.4, 0.72)
	C["bec"] = _acc(_c(k.get("bec"), Color("c4b28c")), 0.6, 0.22, 0.85)
	C["tarse"] = _acc(_c(k.get("tarse"), Color("78706a")), 0.55, 0.3, 0.8)
	C["criniere"] = _acc(_c(k.get("criniere"), dos.darkened(0.3)), 0.3, 0.14, 0.86)
	C["aile"] = _acc(_c(k.get("aile"), dos), 0.34, 0.2, 0.6)
	return C


static func _c(v, defaut: Color) -> Color:
	if typeof(v) == TYPE_ARRAY and v.size() >= 3:
		return Color8(int(v[0]), int(v[1]), int(v[2]))
	return defaut


static func _acc(c: Color, sat: float, v0: float, v1: float) -> Color:
	return Color.from_hsv(c.h, minf(c.s, sat) * 0.92, clampf(c.v, v0, v1)).lerp(P.IVOIRE, 0.14)


static func _loin(c: Color) -> Color:
	return c.darkened(0.34).lerp(P.NUIT_BLEUE, 0.18)


static func _orn(robe: Dictionary, type: String) -> Dictionary:
	for o in robe.get("ornements", []):
		if str(o.get("type", "")) == type:
			return o
	return {}


static func _marque(robe: Dictionary, type: String) -> Dictionary:
	for o in robe.get("marques", []):
		if str(o.get("type", "")) == type:
			return o
	return {}


# un membre attaché au cou (les bras d'une bête dressée) : il suit la tête, pas le tronc
static func _sur_le_cou(x: Dictionary, os: Array) -> bool:
	var i := int(x.get("membre", -1))
	return str(x["genre"]) == "bras" and i >= 0 and i < os.size() and float(os[i].get("place", 0.0)) < 0.0


# ============================================================ LES FORMES ============================================================

# le contour du corps entre deux points de sa ligne : le dos de i0 à i1, puis le ventre de i1 à i0 ; un bout rond où on le demande
static func _contour(m: Mesures, i0: int, i1: int, bout0: bool, bout1: bool) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in range(i0, i1 + 1):
		o.append(m.s(i, 1.0))
	if bout1:
		o.append(m.pts[i1] + m.tgs[i1] * m.ray[i1])
	for i in range(i1, i0 - 1, -1):
		o.append(m.s(i, -1.0))
	if bout0:
		o.append(m.pts[i0] - m.tgs[i0] * m.ray[i0])
	return o


# une bande de la surface, de la longueur l0 à l1, entre deux fractions du rayon (un dos, un ventre, une selle)
static func _bande(m: Mesures, l0: float, l1: float, ta: float, tb: float) -> String:
	var k := maxi(3, int((l1 - l0) / maxf(m.d * 0.3, 2.0)))
	var o := PackedVector2Array()
	for j in k + 1:
		o.append(m.sl(lerpf(l0, l1, float(j) / k), ta))
	for j in range(k, -1, -1):
		o.append(m.sl(lerpf(l0, l1, float(j) / k), tb))
	return Planche.ferme(o, 0.6)


# un morceau du corps, du point i0 au point i1 de sa ligne : sa teinte à plat, ce que porte la peau (dedans), puis le trait le
# long du dos et sous le ventre. Un bout rond où on le demande (le museau, une croupe sans queue) ; ailleurs le morceau reste
# ouvert, sans trait en travers : le cou sort du tronc, le tronc file dans la queue. La lumière et l'ombre sont posées par la
# peau, le long du corps (_ombrage) : elles passent d'un morceau à l'autre sans couture.
static func _morceau(p, m: Mesures, C: Dictionary, i0: int, i1: int, bout0: bool, bout1: bool, dedans: Callable) -> void:
	var dos := PackedVector2Array()
	var ventre := PackedVector2Array()
	for i in range(i0, i1 + 1):
		dos.append(m.s(i, 1.0))
		ventre.append(m.s(i, -1.0))
	var lignes := []
	if bout0 and bout1:
		lignes.append(Planche.ferme(_contour(m, i0, i1, true, true), 0.8))
	elif bout0 or bout1:
		# (un seul trait, qui fait le tour du bout rond)
		var tour := PackedVector2Array()
		var a := dos if bout1 else ventre
		var b := ventre if bout1 else dos
		if bout0:
			a.reverse()
		else:
			b.reverse()
		tour.append_array(a)
		tour.append(m.pts[i1] + m.tgs[i1] * m.ray[i1] if bout1 else m.pts[i0] - m.tgs[i0] * m.ray[i0])
		tour.append_array(b)
		lignes.append(Planche.ouvert(tour, 0.8))
	else:
		lignes.append(Planche.ouvert(dos, 0.8))
		lignes.append(Planche.ouvert(ventre, 0.8))
	# (l'encre lourde, en bas à droite : comme Planche.volume, mais sans fermer la forme)
	var encre := Planche.coul(p.tons["encre"])
	for l in lignes:
		p.svg("<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"%s\" transform=\"translate(%s %s)\"/>" % [l, encre, Planche.n(p.e * 1.6), Planche.n(p.e * 0.3), Planche.n(p.e * 0.5)])
	p.volume(Planche.ferme(_contour(m, i0, i1, bout0, bout1), 0.8), C["robe"], dedans, {"plat": true, "lourd": false, "cerne": 0.0})
	for l2 in lignes:
		p.cerne(l2)


# une pointe (une corne, une épine, une griffe) : une ligne courbe qui s'effile ; l'angle part de a0 et tourne de « courbe »
static func _pointe(p, m: Mesures, base: Vector2, a0: float, long: float, r0: float, teinte: Color, courbe := 0.0, onde := 0.0, tours := 1.0, cerne := 0.75) -> PackedVector2Array:
	var ligne := PackedVector2Array()
	var q := base
	var n := 10
	for i in n + 1:
		ligne.append(q)
		var f := float(i) / n
		q += m.dir(a0 + courbe * f + onde * sin(TAU * tours * f)) * (long / n)
	p.volume(Planche.ruban(ligne, 2.0 * r0, maxf(0.5, 0.16 * r0)), teinte, Callable(), {"lourd": false, "cerne": cerne})
	return ligne


# ============================================================ LA PEAU ============================================================

# la lumière et l'ombre, le long du corps : le dos plus sombre et le ventre plus pâle (le contre-ombrage que le tireur a réglé),
# un reflet sous l'échine (la lumière vient d'en haut à gauche), l'ombre sous le ventre
static func _ombrage(p, m: Mesures, C: Dictionary, robe: Dictionary, l0: float, l1: float) -> void:
	var o: Dictionary = robe.get("ombrage", {})
	var kv := float(o.get("ventre", 0.5))
	var lim := float(o.get("limite", -0.3))
	p.aplat(_bande(m, l0 - m.d, l1 + m.d, 1.5, 0.42), C["dos"], 0.42)
	p.aplat(_bande(m, l0 - m.d, l1 + m.d, 0.86, 0.5), Planche.clair(C["robe"]), 0.42)
	if kv > 0.1:
		p.aplat(_bande(m, l0 - m.d, l1 + m.d, lim, -1.6), C["ventre"], clampf(0.3 + 0.65 * kv, 0.0, 0.9))
	p.aplat(_bande(m, l0 - m.d, l1 + m.d, -0.56, -1.6), Planche.sombre(C["robe"]), 0.5)
	p.aplat(_bande(m, l0 - m.d, l1 + m.d, -0.82, -1.6), C["encre"], 0.14)


# le dessin de la robe, posé sur la surface du corps : il suit la ligne du corps, du cou à la queue
static func _motif(p, m: Mesures, C: Dictionary, robe: Dictionary, l0: float, l1: float, k: float) -> void:
	var mo: Dictionary = robe.get("motif", {})
	var type := str(mo.get("type", "uni"))
	if type == "uni" or l1 - l0 < 1.0:
		return
	var ech := float(mo.get("echelle", 1.0)) * k
	var a := clampf(0.48 + 0.4 * float(mo.get("contraste", 0.6)), 0.3, 0.92)
	var c: Color = C["motif"]
	var d := m.d
	var r: RandomNumberGenerator = p.r
	var chemin := ""
	match type:
		"taches", "rosettes", "mouchete", "marbre", "pie":
			var pas: float = {"taches": 0.3, "rosettes": 0.42, "mouchete": 0.11, "marbre": 0.55, "pie": 0.9}[type]
			var r0: float = {"taches": 0.1, "rosettes": 0.15, "mouchete": 0.035, "marbre": 0.24, "pie": 0.42}[type]
			var nb := clampi(int((l1 - l0) / maxf(pas * d * ech, 1.0) * (3.0 if type == "mouchete" else 1.6)), 2, 60)
			var anneaux := ""
			for i in nb:
				var q := m.sl(lerpf(l0, l1, (float(i) + r.randf()) / nb), r.randf_range(-0.35, 0.95))
				var rr := maxf(0.6, r0 * d * ech * r.randf_range(0.7, 1.25))
				var forme := Planche.ferme(Planche.ellipse(q, rr * r.randf_range(0.95, 1.4), rr * 0.85, 6, r.randf() * TAU), 1.0)
				if type == "rosettes":
					anneaux += forme
				else:
					chemin += forme
			if type == "rosettes":
				# (un anneau sombre, le cœur à peine plus sombre que la robe)
				p.aplat(anneaux, c, a * 0.35)
				p.tracer(anneaux, maxf(0.7, 0.045 * d * ech), c, a)
			elif type == "marbre":
				p.aplat(chemin, c, a * 0.55)
				p.tracer(chemin, maxf(0.5, 0.02 * d), C["sombre"], 0.5)
				chemin = ""
		"rayures", "barres", "anneaux":
			var pas2: float = d * ech * float({"rayures": 0.3, "barres": 0.44, "anneaux": 0.62}[type])
			var w: float = d * ech * float({"rayures": 0.1, "barres": 0.17, "anneaux": 0.24}[type])
			var t0: float = {"rayures": -0.45, "barres": 0.12, "anneaux": -1.3}[type]
			var l := l0 + pas2 * 0.4
			while l < l1:
				var g := r.randf_range(-0.12, 0.12) * d
				var pen := 0.0 if type == "anneaux" else 0.12 * d
				chemin += Planche.poly(PackedVector2Array([m.sl(l + g, 1.3), m.sl(l + g + w, 1.3), m.sl(l + g + w * 0.6 + pen, t0), m.sl(l + g + w * 0.25 + pen, t0)]))
				l += pas2 * r.randf_range(0.85, 1.15)
		"lignes":
			for tt in [0.6, 0.08]:
				var o := PackedVector2Array()
				var nb2 := maxi(3, int((l1 - l0) / (d * 0.3)))
				for j in nb2 + 1:
					o.append(m.sl(lerpf(l0, l1, float(j) / nb2), tt))
				p.tracer(Planche.ouvert(o), maxf(0.8, 0.09 * d * ech), c, a)
		"reticule":
			var pas3: float = d * ech * 0.42
			var l2 := l0
			var rang := 0
			while l2 < l1:
				for tt2 in [0.72, 0.22, -0.28]:
					var dl := pas3 * (0.5 if rang % 2 == 1 else 0.0) * 0.4
					chemin += Planche.ferme(PackedVector2Array([m.sl(l2 + dl + pas3 * 0.08, tt2 + 0.2), m.sl(l2 + dl + pas3 * 0.9, tt2 + 0.21), m.sl(l2 + dl + pas3 * 0.86, tt2 - 0.2), m.sl(l2 + dl + pas3 * 0.1, tt2 - 0.19)]), 0.5)
				l2 += pas3
				rang += 1
		"losanges":
			var pas4: float = d * ech * 0.52
			var l3 := l0 + pas4 * 0.5
			while l3 < l1:
				chemin += Planche.poly(PackedVector2Array([m.sl(l3 - pas4 * 0.42, 0.62), m.sl(l3, 1.05), m.sl(l3 + pas4 * 0.42, 0.62), m.sl(l3, 0.18)]))
				l3 += pas4
		"selle":
			chemin = _bande(m, lerpf(l0, l1, 0.12), lerpf(l0, l1, 0.9), 1.4, 0.12)
			a *= 0.8
	if chemin != "":
		p.aplat(chemin, c, a)


# la matière de la peau : le poil couché, les plumes en tuiles, les écailles en rangs, les plis d'une peau nue
static func _texture(p, m: Mesures, C: Dictionary, robe: Dictionary, l0: float, l1: float) -> void:
	if p.L < 44.0 or l1 - l0 < 2.0:
		return
	var teg := str(robe.get("tegument", "peau"))
	var couvert: Dictionary = robe.get("couvert", {})
	var lp := float(couvert.get("longueur", 0.3))
	var d := m.d
	var w := maxf(0.45, p.e * 0.4)
	var chemin := ""
	match teg:
		"poils":
			if float(couvert.get("nu", 0.0)) > 0.35:
				return
			var pas := maxf(2.6, d * 0.13)
			var nb := maxi(2, int((l1 - l0) / pas))
			for tt in [0.72, 0.3, -0.5]:
				for j in nb:
					var l := lerpf(l0, l1, (float(j) + p.r.randf_range(0.2, 0.8)) / nb)
					var q := m.sl(l, tt + p.r.randf_range(-0.12, 0.12))
					var sens := m.tl(l).rotated(-0.75 if tt > 0.0 else -0.4)
					chemin += "M" + Planche.pt(q) + " l" + Planche.pt(sens * d * (0.07 + 0.2 * lp) * p.r.randf_range(0.7, 1.2))
			p.tracer(chemin, w, C["encre"], 0.42)
		"plumes":
			var pas2 := maxf(3.0, d * (0.17 + 0.08 * lp))
			var rang := 0
			for tt2 in [0.66, 0.26, -0.14]:
				var l2 := l0 + pas2 * (0.5 if rang % 2 == 1 else 0.0)
				while l2 < l1:
					chemin += "M%s Q%s %s" % [Planche.pt(m.sl(l2, tt2 + 0.18)), Planche.pt(m.sl(l2 + pas2 * 0.75, tt2)), Planche.pt(m.sl(l2, tt2 - 0.18))]
					l2 += pas2
				rang += 1
			p.tracer(chemin, w, C["encre"], 0.3)
		"ecailles":
			var pas3 := maxf(3.0, d * (0.24 if bool(couvert.get("grosses", false)) else 0.17))
			var rang2 := 0
			for tt3 in [0.7, 0.38, 0.06]:
				var l3 := l0 + pas3 * (0.5 if rang2 % 2 == 1 else 0.0)
				while l3 < l1:
					chemin += "M%s Q%s %s" % [Planche.pt(m.sl(l3, tt3 + 0.15)), Planche.pt(m.sl(l3 + pas3 * 0.62, tt3)), Planche.pt(m.sl(l3, tt3 - 0.15))]
					l3 += pas3
				rang2 += 1
			# (le ventre : de larges plaques en travers)
			var l4 := l0
			while l4 < l1:
				chemin += "M%s L%s" % [Planche.pt(m.sl(l4, -0.52)), Planche.pt(m.sl(l4 + pas3 * 0.15, -1.0))]
				l4 += pas3 * 1.1
			p.tracer(chemin, w, C["encre"], 0.28)
		_:
			# (une peau nue : quelques plis, plus nombreux sur une grosse bête ; un reflet si elle est humide)
			var plis := 4 if bool(couvert.get("plis", false)) else 2
			for j2 in plis:
				var l5 := lerpf(l0, l1, (float(j2) + 0.5) / plis)
				chemin += "M%s Q%s %s" % [Planche.pt(m.sl(l5, 0.5)), Planche.pt(m.sl(l5 + d * 0.12, 0.0)), Planche.pt(m.sl(l5 - d * 0.02, -0.55))]
			p.tracer(chemin, w, C["encre"], 0.3)
			if bool(couvert.get("humide", false)):
				p.tracer("M%s L%s" % [Planche.pt(m.sl(lerpf(l0, l1, 0.2), 0.66)), Planche.pt(m.sl(lerpf(l0, l1, 0.7), 0.7))], maxf(0.8, d * 0.06), P.PAPIER, 0.4)


# les marques du tronc : la raie de l'échine, le miroir de la croupe, la bande du flanc
static func _marques_tronc(p, m: Mesures, C: Dictionary, robe: Dictionary, l_s: float, l_p: float) -> void:
	var raie := _marque(robe, "raie")
	if not raie.is_empty():
		p.aplat(_bande(m, l_s - m.d, l_p + m.d, 1.3, 0.8), C["clair"] if bool(raie.get("claire", false)) else C["sombre"], 0.7)
	if not _marque(robe, "miroir").is_empty():
		p.aplat(Planche.ferme(Planche.ellipse(m.sl(l_p + m.d * 0.1, 0.2), m.d * 0.26, m.d * 0.34, 8), 1.0), C["clair"], 0.85)
	if not _marque(robe, "lisere").is_empty():
		var lim := float(robe.get("ombrage", {}).get("limite", -0.3))
		p.aplat(_bande(m, l_s, l_p, lim + 0.2, lim - 0.04), C["sombre"], 0.7)


# celles de la queue : des anneaux, le bout sombre ou clair
static func _marques_queue(p, m: Mesures, C: Dictionary, robe: Dictionary, l0: float, l1: float) -> void:
	if not _marque(robe, "anneauxQueue").is_empty():
		var pas := maxf(3.0, (l1 - l0) / 6.0)
		var l := l0 + pas * 0.6
		var chemin := ""
		while l < l1:
			chemin += Planche.poly(PackedVector2Array([m.sl(l, 1.4), m.sl(l + pas * 0.45, 1.4), m.sl(l + pas * 0.45, -1.4), m.sl(l, -1.4)]))
			l += pas
		p.aplat(chemin, C["sombre"], 0.75)
	var bout := _marque(robe, "boutQueue")
	if not bout.is_empty():
		p.aplat(_bande(m, lerpf(l0, l1, 0.78), l1 + m.d, 1.6, -1.6), C["clair"] if bool(bout.get("claire", false)) else C["sombre"], 0.88)


# ============================================================ LES MEMBRES ============================================================

# l'attache des pattes de ce côté-ci, sur le flanc : l'arc d'une cuisse, d'une épaule
static func _attaches(p, m: Mesures, C: Dictionary, membres: Array) -> void:
	if p.L < 44.0:
		return
	var chemin := ""
	for x in membres:
		if bool(x["loin"]) or str(x["genre"]) != "patte" or not bool(x.get("appui", false)):
			continue
		var o := m.v(x["pts"][0])
		var r := m.d * 0.3
		var sens := -1.0 if bool(x.get("avant", false)) else 1.0
		chemin += Planche.ouvert(PackedVector2Array([o + Vector2(-sens * r * 1.05, r * 0.5), o + Vector2(-sens * r, -r * 0.45), o + Vector2(-sens * r * 0.3, -r * 1.05), o + Vector2(sens * r * 0.6, -r * 0.85)]), 0.9)
	if chemin != "":
		p.tracer(chemin, maxf(0.6, p.e * 0.55), C["encre"], 0.45)


# une patte qui porte (ou un bras d'aile sur lequel la bête marche) : ses os, donnés au jeu, qui la fait marcher
static func _patte(p, m: Mesures, C: Dictionary, robe: Dictionary, x: Dictionary) -> void:
	var teg := str(robe.get("tegument", "peau"))
	var loin: bool = x["loin"]
	var aile := str(x["genre"]) == "os-aile"
	var src: Array = x["pts"]
	var lw: Array = x.get("larg", [])
	var pts := PackedVector2Array()
	for i in mini(src.size(), 4):
		pts.append(m.v(src[i]))
	# (le pied est posé : le dernier point touche le sol)
	pts[pts.size() - 1].y = 0.0
	# (le tireur donne la largeur de l'os habillé au plus juste ; à l'encre, la patte est en chair : la cuisse surtout)
	var chair := [1.8, 1.4, 1.25, 1.15]
	var larg := []
	for i in pts.size():
		var w := float(lw[mini(i, lw.size() - 1)]) * m.u if not lw.is_empty() else m.d * 0.2
		var seg := pts[i].distance_to(pts[mini(i + 1, pts.size() - 1)]) if i < pts.size() - 1 else pts[i].distance_to(pts[i - 1])
		w = minf(w * (1.0 if aile else float(chair[mini(i, 3)])), maxf(w, seg * 0.85))
		larg.append(maxf(w * (0.8 if i == pts.size() - 1 and i >= lw.size() else 1.0), p.e * 1.7))
	var genre := str(x.get("pied", "digitigrade"))
	var mode := str(robe.get("mode", ""))
	var pied := "coussinet"
	if aile:
		pied = "main"
	elif teg == "plumes" and genre != "plantigrade":
		pied = "doigts"
	elif genre == "onguligrade":
		pied = "sabot"
	elif mode == "grimpeur" or mode == "fouisseur":
		pied = "main"
	elif p.chasseur or teg == "ecailles":
		pied = "griffes"
	# (le bas de la patte : le tarse nu d'un oiseau, des « chaussettes », sinon la robe tirée vers le ventre)
	var haut: Color = C["robe"]
	var bas: Color = haut.lerp(C["ventre"], 0.3)
	var chaussettes := _marque(robe, "chaussettes")
	if teg == "plumes" and not aile:
		bas = C["tarse"]
	elif not chaussettes.is_empty():
		bas = C["clair"] if bool(chaussettes.get("claire", false)) else C["sombre"]
	if aile:
		haut = C["aile"].lerp(C["robe"], 0.5)
		bas = haut
	var poilu := teg == "poils"
	var n_seg := pts.size() - 1
	var opts := {"pied": pied, "pied_taille": 1.3 if pied != "sabot" else 1.15, "pied_teinte": _loin(bas) if loin else bas}
	opts["morceau"] = func(rang: int, lg: float, w0: float, w1: float, loin_: bool) -> String:
		var teinte: Color = bas if rang >= maxi(n_seg - 1, 1) and n_seg >= 3 else haut
		return p._morceau(lg, w0, w1, _loin(teinte) if loin_ else teinte, loin_, poilu and rang == 0)
	p.patte(pts, larg, loin, opts)


# ce qui ne porte pas : un bras, une aile, une nageoire, une patte repliée ; posé comme le tireur le pose
static func _membre(p, m: Mesures, C: Dictionary, robe: Dictionary, x: Dictionary) -> void:
	var genre := str(x["genre"])
	var loin: bool = x["loin"]
	var src: Array = x["pts"]
	var pts := PackedVector2Array()
	for q in src:
		pts.append(m.v(q))
	var robe_c: Color = _loin(C["robe"]) if loin else C["robe"]
	match genre:
		"bras", "patte":
			if genre == "patte" and bool(x.get("appui", false)):
				return
			var lw: Array = x.get("larg", [0.1])
			var w0 := maxf(float(lw[0]) * m.u, p.e * 1.6)
			var w1 := maxf(float(lw[lw.size() - 1]) * m.u, p.e * 1.2)
			p.volume(Planche.ruban(pts, w0, w1), robe_c, Callable(), {"lourd": not loin, "cerne": 0.85})
			# (la main : trois doigts, ou trois griffes)
			var bout := pts[pts.size() - 1]
			var sens := (bout - pts[pts.size() - 2]).normalized()
			var doigts := ""
			for a in [-0.5, 0.0, 0.5]:
				doigts += "M%s l%s" % [Planche.pt(bout), Planche.pt(sens.rotated(a) * w1 * 1.3)]
			p.tracer(doigts, maxf(0.7, w1 * 0.4), C["encre"], 0.9)
		"nageoire":
			p.volume(Planche.ferme(pts, 0.9), robe_c.lerp(C["dos"], 0.3), Callable(), {"lourd": not loin, "cerne": 0.85})
			if not loin and pts.size() > 4:
				p.tracer("M%s L%s M%s L%s" % [Planche.pt(pts[0]), Planche.pt(pts[4]), Planche.pt(pts[0].lerp(pts[1], 0.5)), Planche.pt(pts[3])], maxf(0.45, p.e * 0.4), C["encre"], 0.45)
		"aile":
			_aile(p, m, C, robe, x, pts, loin)


# une aile : levée à demi (la bête marche sur ses pattes), ou repliée le long du flanc (elle marche sur ses bras d'aile)
static func _aile(p, m: Mesures, C: Dictionary, robe: Dictionary, x: Dictionary, pts: PackedVector2Array, loin: bool) -> void:
	var peau_ := str(x.get("voilure", "plumes")) == "membrane"
	var teinte: Color = C["aile"] if not peau_ else C["aile"].lerp(C["nu"], 0.45)
	if loin:
		teinte = _loin(teinte)
	var os: Array = x.get("os", [])
	var fin_ := maxf(0.5, p.e * 0.45)
	if bool(x.get("repliee", false)):
		# (repliée : la bête marche sur son bras d'aile — _patte ; la voilure pliée pend de la main vers la hanche, comme le tireur
		# la pose. Une peau nue, plus claire que le corps, les doigts repliés dedans)
		if pts.size() < 3:
			return
		var pli: Color = C["nu"].lerp(C["aile"], 0.35) if peau_ else C["aile"]
		p.volume(Planche.ferme(pts, 0.35), _loin(pli) if loin else pli, Callable(), {"lourd": not loin, "cerne": 0.8})
		if not loin and p.L >= 44.0:
			var plis := ""
			for k in range(2, pts.size() - 1):
				plis += "M%s L%s" % [Planche.pt(pts[0].lerp(pts[1], 0.12)), Planche.pt(pts[1].lerp(pts[k], 0.85))]
			p.tracer(plis, fin_, C["encre"], 0.45)
		return
	p.volume(Planche.ferme(pts, 0.25), teinte, func():
		if peau_:
			return
		# (des plumes : les couvertures sombres près du bras, une barre claire si la robe en porte)
		if x.has("pointe") and os.size() >= 3:
			var po := m.v(os[2])
			var bord := PackedVector2Array([m.v(os[0]), m.v(os[1]), po, m.v(x["pointe"])])
			p.aplat(Planche.ruban(bord, m.d * 0.5, m.d * 0.25), C["dos"] if not loin else _loin(C["dos"]), 0.55)
			if bool(robe.get("aile", {}).get("miroir", false)):
				p.aplat(Planche.ruban(PackedVector2Array([m.v(os[1]), po]), m.d * 0.3, m.d * 0.3), C["accent"], 0.8), {"lourd": not loin, "cerne": 0.85})
	if os.size() < 3 or loin:
		return
	var poignet := m.v(os[2])
	var traits2 := ""
	if peau_:
		# (une aile de peau : les doigts en éventail depuis le poignet, la peau tendue entre eux)
		for b in x.get("bouts", []):
			traits2 += "M%s L%s" % [Planche.pt(poignet), Planche.pt(m.v(b))]
		p.tracer(traits2, maxf(0.7, p.e * 0.6), C["encre"], 0.7)
	elif x.has("pointe"):
		# (des plumes : les rémiges, du bras vers le bord de fuite)
		var pointe := m.v(x["pointe"])
		var fuite := m.dir(0.0)
		var fv: Array = x.get("fuite", [0, -1])
		fuite = Vector2(float(fv[0]), -float(fv[1])).normalized()
		var corde := float(x.get("corde", 0.2)) * m.u
		var nb := clampi(int(poignet.distance_to(pointe) / maxf(3.0, m.d * 0.16)), 3, 12)
		for k2 in nb:
			var f2 := (float(k2) + 0.5) / nb
			var a := poignet.lerp(pointe, f2)
			traits2 += "M%s l%s" % [Planche.pt(a), Planche.pt(fuite * corde * (1.0 - 0.75 * f2) * 0.9)]
		var coude := m.v(os[1])
		for k3 in 4:
			var a2 := m.v(os[0]).lerp(coude, (float(k3) + 0.5) / 4.0)
			traits2 += "M%s l%s" % [Planche.pt(a2), Planche.pt(fuite * corde * 0.78)]
			var a3 := coude.lerp(poignet, (float(k3) + 0.5) / 4.0)
			traits2 += "M%s l%s" % [Planche.pt(a3), Planche.pt(fuite * corde * 0.92)]
		p.tracer(traits2, fin_, C["encre"], 0.5)
	# (le bras de l'aile : ses os, sous la peau)
	p.tracer(Planche.ouvert(PackedVector2Array([m.v(os[0]), m.v(os[1]), poignet]), 0.3), maxf(1.0, m.d * 0.12), C["robe"].lerp(C["encre"], 0.25), 0.9)


# ============================================================ LE DOS ET LA QUEUE ============================================================

# une crête d'écailles pointues, le long du dos (et du début de la queue)
static func _crete(p, m: Mesures, C: Dictionary, robe: Dictionary, l0: float, l1: float, debut := 0.0) -> void:
	var x := _orn(robe, "crete")
	if x.is_empty() or l1 - l0 < 1.0:
		return
	var taille := float(x.get("taille", 1.0))
	var pas := maxf(2.4, 0.16 * m.d)
	var teinte: Color = C["dos"].lerp(C["accent"] if bool(robe.get("vif", false)) else C["encre"], 0.4)
	var chemin := ""
	var l := l0
	while l < l1:
		var f := clampf(debut + (1.0 - debut) * (l - l0) / (l1 - l0), 0.0, 1.0)
		var h := 0.26 * m.d * taille * (0.45 + 0.55 * sin(PI * pow(f, 0.6)))
		chemin += Planche.poly(PackedVector2Array([m.sl(l - 0.4 * pas, 0.9), m.sl(l + 0.3 * pas, 1.0) - m.nor[m.i_s] * 0.0 + (m.sl(l + 0.3 * pas, 1.0) - m.sl(l + 0.3 * pas, 0.0)).normalized() * h + m.tl(l) * 0.4 * h, m.sl(l + 0.62 * pas, 0.9)]))
		l += pas
	p.aplat(chemin, teinte)
	p.tracer(chemin, maxf(0.5, p.e * 0.5), C["encre"], 0.9)


# ce que porte le dos : une crête, des plaques dressées, une voile, des piquants, une cuirasse, un aileron
static func _dos(p, m: Mesures, C: Dictionary, robe: Dictionary, l_s: float, l_p: float) -> void:
	var d := m.d
	var l0: float = m.lon[maxi(m.i_s - 1, 0)]
	var vif := bool(robe.get("vif", false))
	var vers := func(l: float, h: float) -> Vector2:
		# (au-dessus du dos, à la hauteur h)
		return m.sl(l, 1.0) + (m.sl(l, 1.0) - m.sl(l, 0.0)).normalized() * h
	_crete(p, m, C, robe, l0, l_p, 0.0)
	var x := _orn(robe, "plaques")
	if not x.is_empty():
		var teinte: Color = C["dos"].lerp(C["accent"] if vif else C["corne"], 0.5)
		for j in 7:
			var f := (float(j) + 0.5) / 7.0
			var l := lerpf(l0, l_p, f)
			var h := 0.62 * d * float(x.get("taille", 1.0)) * (0.3 + 0.7 * sin(PI * pow(f, 0.85)))
			var w := 0.3 * h + 0.03 * d
			var tg := m.tl(l)
			p.volume(Planche.poly(PackedVector2Array([m.sl(l, 0.9) - tg * w, vers.call(l, 0.62 * h) - tg * 0.8 * w, vers.call(l, h), vers.call(l, 0.62 * h) + tg * 0.8 * w, m.sl(l, 0.9) + tg * w])), teinte, Callable(), {"lourd": false, "cerne": 0.7})
	x = _orn(robe, "voile")
	if not x.is_empty():
		var teinte2: Color = C["dos"].lerp(C["accent"] if vif else C["clair"], 0.5)
		var o := PackedVector2Array()
		var epines := ""
		for j2 in 11:
			var f2 := float(j2) / 10.0
			var l2 := lerpf(l_s - 0.1 * d, l_p, f2)
			var h2 := 0.95 * d * float(x.get("taille", 1.0)) * pow(sin(PI * f2), 0.7)
			o.append(vers.call(l2, h2))
			epines += "M%s L%s" % [Planche.pt(m.sl(l2, 0.9)), Planche.pt(vers.call(l2, h2))]
		for j3 in range(10, -1, -1):
			o.append(m.sl(lerpf(l_s - 0.1 * d, l_p, float(j3) / 10.0), 0.85))
		p.volume(Planche.ferme(o, 0.6), teinte2, func(): p.tracer(epines, maxf(0.6, p.e * 0.6), C["encre"], 0.6), {"lourd": false, "cerne": 0.8})
	x = _orn(robe, "aileron")
	if not x.is_empty():
		var a0 := lerpf(l_s, l_p, 0.28)
		var a1 := lerpf(l_s, l_p, 0.55)
		var h3 := 0.6 * d * float(x.get("taille", 1.0))
		p.volume(Planche.ferme(PackedVector2Array([m.sl(a0, 0.9), vers.call(a1 + 0.06 * d, h3), vers.call(a1 + 0.2 * d, h3 * 1.1), m.sl(a1 + 0.12 * d, 0.95), m.sl(a1, 0.85)]), 0.7), C["dos"], Callable(), {"lourd": false, "cerne": 0.85})
	x = _orn(robe, "cuirasse")
	if not x.is_empty():
		# (des plaques qui se recouvrent, du cou à la croupe : une carapace à bandes)
		var teinte3: Color = C["corne"].lerp(C["dos"], 0.45)
		p.volume(_bande(m, l0 + 0.1 * d, l_p + 0.25 * d, 1.12, -0.05), teinte3, func():
			var arcs := ""
			var pas := maxf(3.0, 0.3 * d)
			var l3 := l0 + pas
			while l3 < l_p + 0.2 * d:
				arcs += "M%s Q%s %s" % [Planche.pt(m.sl(l3, 1.2)), Planche.pt(m.sl(l3 + pas * 0.35, 0.5)), Planche.pt(m.sl(l3, -0.1))]
				l3 += pas
			p.tracer(arcs, maxf(0.7, p.e * 0.7), C["encre"], 0.75), {"lourd": false, "cerne": 0.9})
	x = _orn(robe, "piquants")
	if not x.is_empty():
		# (des piquants couchés vers l'arrière, en rangs : plus longs au milieu du dos)
		var chemin := ""
		var pas2 := maxf(2.2, 0.12 * d)
		for tt in [0.95, 0.55, 0.2]:
			var l4 := l0 + 0.2 * d
			while l4 < l_p + 0.25 * d:
				var f3 := clampf((l4 - l0) / maxf(l_p - l0, 1.0), 0.0, 1.0)
				var long := 0.42 * d * float(x.get("taille", 1.0)) * (0.5 + 0.5 * sin(PI * f3)) * (1.0 if tt > 0.9 else 0.75)
				var base := m.sl(l4, tt)
				var sens := m.tl(l4).rotated(-0.55 - 0.25 * p.r.randf())
				chemin += Planche.poly(PackedVector2Array([base - m.tl(l4) * pas2 * 0.28, base + sens * long, base + m.tl(l4) * pas2 * 0.28]))
				l4 += pas2
		p.aplat(chemin, C["clair"].lerp(C["corne"], 0.4))
		p.tracer(chemin, maxf(0.45, p.e * 0.4), C["encre"], 0.85)


# le bout de la queue : une touffe, une massue, des pointes, une nageoire
static func _bout_de_queue(p, m: Mesures, C: Dictionary, type: String) -> void:
	var k := m.pts.size() - 1
	var bout := m.pts[k]
	var sens := m.tgs[k]
	var d := m.d
	match type:
		"touffe":
			p.volume(Planche.ferme(Planche.ellipse(bout + sens * d * 0.12, d * 0.3, d * 0.15, 8, sens.angle()), 1.0), C["sombre"], Callable(), {"lourd": false, "cerne": 0.7})
		"massue":
			p.volume(Planche.ferme(Planche.ellipse(bout + sens * d * 0.1, d * 0.3, d * 0.24, 8, sens.angle()), 1.0), C["corne"], Callable(), {"lourd": false})
		"pointes":
			for a in [-1.0, -0.5, 0.5, 1.0]:
				var o := bout - sens * d * (0.1 + 0.16 * absf(a))
				var v := sens.rotated(a * 1.1) * d * 0.5
				p.volume(Planche.poly(PackedVector2Array([o - sens * d * 0.07, o + v, o + sens * d * 0.07])), C["corne"], Callable(), {"lourd": false, "cerne": 0.7, "plat": true})
		"caudale":
			var n := sens.orthogonal()
			p.volume(Planche.ferme(PackedVector2Array([bout - sens * d * 0.3, bout + sens * d * 0.35 + n * d * 0.9, bout + sens * d * 0.2, bout + sens * d * 0.35 - n * d * 0.9]), 0.6), C["dos"], Callable(), {"lourd": false, "cerne": 0.85})


# une queue en éventail : des plumes qui rayonnent du bout de la queue (une longue traîne chez certains mâles)
static func _eventail(p, m: Mesures, C: Dictionary, robe: Dictionary) -> void:
	var q: Dictionary = robe.get("queue", {})
	var traine := bool(q.get("traine", false))
	var k := m.pts.size() - 1
	var base := m.pts[maxi(k - 2, m.i_p)]
	var sens: Vector2 = m.tgs[k]
	var long := m.d * (2.3 if traine else 0.95) + m.pts[k].distance_to(base)
	var ouv := 0.24 if traine else 0.5
	var nb := 7 if traine else 5
	var teinte: Color = C["dos"].lerp(C["robe"], 0.3)
	for j in nb:
		var f := float(j) / (nb - 1) - 0.5
		var v := sens.rotated(2.0 * ouv * f)
		var n := v.orthogonal()
		var l := long * (1.0 - 0.3 * absf(2.0 * f))
		var w := 0.1 * long * (0.6 if traine else 1.0)
		p.volume(Planche.ferme(PackedVector2Array([base, base + v * l * 0.5 + n * w, base + v * l * 0.92 + n * w * 0.8, base + v * l, base + v * l * 0.92 - n * w * 0.8, base + v * l * 0.5 - n * w]), 0.8), teinte, Callable(), {"lourd": false, "cerne": 0.6})
		p.tracer("M%s L%s" % [Planche.pt(base + v * l * 0.15), Planche.pt(base + v * l * 0.95)], maxf(0.45, p.e * 0.35), C["encre"], 0.4)
		if bool(q.get("ocelles", false)):
			p.aplat(Planche.ferme(Planche.ellipse(base + v * l * 0.86, w * 0.75, w * 0.75, 8), 1.0), C["sombre"])
			p.aplat(Planche.ferme(Planche.ellipse(base + v * l * 0.86, w * 0.4, w * 0.4, 8), 1.0), C["accent"])
		else:
			p.tracer("M%s L%s" % [Planche.pt(base + v * l * 0.9 + n * w * 0.7), Planche.pt(base + v * l * 0.9 - n * w * 0.7)], maxf(0.8, 0.03 * long), C["clair"], 0.7)


# ============================================================ LA TÊTE ============================================================

static func _tete(p, m: Mesures, C: Dictionary, robe: Dictionary, t: Dictionary, peau: Callable) -> void:
	var tt: Dictionary = robe.get("tete", {})
	var rt := m.rt
	var e: float = p.e
	var bec := str(tt.get("bouche", "museau")) != "museau"
	var crochu := str(tt.get("bouche", "")) == "bec crochu"
	var membres: Array = t.get("membres", [])
	var os: Array = t.get("os", [])
	# --- derrière : la corne et l'oreille de l'autre côté, les bras d'une bête dressée, le fanon, la crinière ---
	_frontaux(p, m, C, robe, true)
	_oreille(p, m, C, tt, true)
	for x in membres:
		if bool(x["loin"]) and _sur_le_cou(x, os):
			_membre(p, m, C, robe, x)
	var fanon := _orn(robe, "fanon")
	if not fanon.is_empty():
		var teinte: Color = C["accent"] if bool(fanon.get("vif", false)) and bool(robe.get("vif", false)) else C["ventre"].lerp(C["nu"], 0.45)
		var a0: float = m.lon[1]
		var a1: float = m.lon[m.i_s]
		var o := PackedVector2Array()
		for j in 9:
			var f := float(j) / 8.0
			var l := lerpf(a0, a1, f)
			o.append(m.sl(l, -0.8) + (m.sl(l, -1.0) - m.sl(l, 0.0)).normalized() * (0.75 * rt * float(fanon.get("taille", 1.0)) + 0.1 * rt) * pow(sin(PI * f), 0.6))
		for j2 in range(8, -1, -1):
			o.append(m.sl(lerpf(a0, a1, float(j2) / 8.0), -0.7))
		p.volume(Planche.ferme(o, 0.6), teinte, Callable(), {"lourd": false, "cerne": 0.8})
	var criniere := _orn(robe, "criniere")
	if not criniere.is_empty():
		# (des mèches le long de la nuque et du garrot : dressées, ou couchées vers l'arrière)
		var dressee := str(criniere.get("forme", "")) == "dressee"
		var h := (0.3 if dressee else 0.2) * m.d * float(criniere.get("taille", 1.0))
		var a2: float = m.lon[mini(2, m.i_s)]
		var a3: float = m.lon[m.i_s] + 0.2 * m.d
		var nb := clampi(int((a3 - a2) / maxf(3.0, 0.11 * m.d)), 4, 22)
		var o2 := PackedVector2Array()
		for j3 in nb + 1:
			var l2 := lerpf(a2, a3, float(j3) / nb)
			var haut := (m.sl(l2, 1.0) - m.sl(l2, 0.0)).normalized()
			var k := 0.55 + 0.45 * sin(PI * float(j3) / nb)
			o2.append(m.sl(l2, 0.85))
			o2.append(m.sl(l2, 1.0) + haut * h * k + m.tl(l2) * h * (0.15 if dressee else 0.55))
		o2.append(m.sl(a3, 0.6))
		o2.append(m.sl(a2, 0.6))
		p.volume(Planche.poly(o2), C["criniere"], Callable(), {"lourd": false, "cerne": 0.6, "plat": true})

	# --- le cou et la tête, d'un seul tenant : pas de trait à l'épaule, le cou sort du corps ---
	_morceau(p, m, C, 0, m.i_s, true, false, func():
		peau.call(0.0, m.lon[m.i_s], 0.6)
		# (les marques de la face : le museau, le masque, la gorge)
		if not _marque(robe, "gorge").is_empty():
			p.aplat(_bande(m, m.lon[1], m.lon[m.i_s], -0.25, -1.5), C["clair"], 0.85)
		if not _marque(robe, "museau").is_empty():
			p.aplat(_bande(m, -rt, m.lon[1] + 0.1 * rt, 1.5, -1.5), C["sombre"], 0.6)
		if not _marque(robe, "masque").is_empty():
			p.aplat(Planche.ferme(PackedVector2Array([m.h(0.12, 0.7), m.h(0.5, 0.75), m.h(0.8, 0.3), m.h(0.7, -0.05), m.h(0.3, 0.05)]), 0.8), C["sombre"], 0.85))

	# --- la bouche : un bec de corne, ou un museau, sa truffe, ses crocs, ses moustaches ---
	if bec:
		var pointe := m.h(1.1, -0.42) if crochu else m.h(1.12, -0.05)
		var forme := PackedVector2Array([m.h(0.6, 0.5), m.h(0.9, 0.34), pointe, m.h(0.86, -0.3), m.h(0.6, -0.46)])
		p.volume(Planche.ferme(forme, 0.5), C["bec"], Callable(), {"lourd": false, "cerne": 0.85})
		p.tracer("M%s Q%s %s" % [Planche.pt(m.h(0.6, -0.04)), Planche.pt(m.h(0.86, 0.0)), Planche.pt(pointe)], e * 0.6, C["encre"], 0.8)
	else:
		p.tracer("M%s Q%s %s" % [Planche.pt(m.h(1.0, -0.22)), Planche.pt(m.h(0.8, -0.34)), Planche.pt(m.h(0.56, -0.3))], e * 0.65, C["encre"], 0.85)
		if bool(tt.get("truffe", false)):
			p.aplat(Planche.ferme(Planche.ellipse(m.h(0.99, 0.12), maxf(0.9, 0.2 * rt), maxf(0.8, 0.17 * rt), 8), 1.0), C["truffe"])
		else:
			p.aplat(Planche.ferme(Planche.ellipse(m.h(0.95, 0.14), maxf(0.5, 0.07 * rt), maxf(0.5, 0.05 * rt), 6), 1.0), C["encre"], 0.8)
		var crocs := int(tt.get("crocs", 0))
		if crocs > 0:
			var lc := (1.15 if crocs >= 2 else 0.36) * rt
			var b := m.h(0.9, -0.24)
			p.volume(Planche.poly(PackedVector2Array([b + m.at * 0.07 * m.lt, b - m.bt * lc - m.at * 0.01 * m.lt, b - m.at * 0.05 * m.lt])), C["os"], Callable(), {"lourd": false, "cerne": 0.6, "plat": true})
		var mous := float(tt.get("moustaches", 0.0))
		if mous > 0.2 and p.L >= 44.0:
			var bm := m.h(0.93, -0.06)
			var traits := ""
			for j5 in 4:
				var a := m.ang + (150.0 + 14.0 * j5) * DEG
				traits += "M%s l%s" % [Planche.pt(bm), Planche.pt(m.dir(a) * (0.7 + 0.9 * mous) * rt * (1.0 - 0.08 * j5))]
			p.tracer(traits, maxf(0.4, e * 0.32), C["encre"], 0.6)
	if not _marque(robe, "larmier").is_empty():
		p.tracer("M%s Q%s %s" % [Planche.pt(m.h(0.5, 0.2)), Planche.pt(m.h(0.66, -0.02)), Planche.pt(m.h(0.72, -0.3))], maxf(0.8, 0.1 * rt), C["encre"], 0.85)
	if bool(tt.get("tympan", false)):
		p.tracer(Planche.ferme(Planche.ellipse(m.h(0.16, 0.12), 0.16 * rt, 0.16 * rt, 8), 1.0), e * 0.5, C["encre"], 0.6)

	# --- l'œil : là où le tireur l'a posé ---
	var o_t: Dictionary = tt.get("oeil", {})
	p.oeil(m.oeil, float(o_t.get("taille", 0.2)) * rt, {"fente": str(o_t.get("pupille", "ronde")) == "fente"})

	# --- devant : les bras de ce côté, la corne et l'oreille, ce que porte le crâne ---
	for x2 in membres:
		if not bool(x2["loin"]) and _sur_le_cou(x2, os):
			_membre(p, m, C, robe, x2)
	_frontaux(p, m, C, robe, false)
	_oreille(p, m, C, tt, false)


# l'oreille : sa forme est celle de la lignée (pointue, ronde, longue, en feuille, immense)
static func _oreille(p, m: Mesures, C: Dictionary, tt: Dictionary, loin: bool) -> void:
	var o = tt.get("oreille")
	if typeof(o) != TYPE_DICTIONARY:
		return
	var forme := str(o.get("forme", "pointue"))
	var l := float(o.get("taille", 0.3)) * m.lt
	var dec := (m.at + m.bt * 0.3) * (0.3 * m.rt) if loin else Vector2.ZERO
	var base := m.h(0.14, 0.72) + dec
	var v := m.dir(m.ang + ({"longue": 112.0, "feuille": 138.0}.get(forme, 104.0) - (8.0 if loin else 0.0)) * DEG)
	var u := Vector2(-v.y, v.x)
	if u.dot(m.at) < 0.0:
		u = -u
	var F := func(a: float, b: float) -> Vector2:
		return base + v * (a * l) + u * (b * l)
	var pts: Array
	var dedans: Array = []
	match forme:
		"grande":
			var g := m.dir(m.ang - 150.0 * DEG)
			var hh := Vector2(-g.y, g.x)
			var o0 := m.h(0.1, 0.5) + dec
			pts = []
			for c in [[-0.1, -0.3], [0.1, -0.62], [0.6, -0.6], [1.0, -0.25], [0.95, 0.2], [0.5, 0.42], [0.05, 0.3]]:
				pts.append(o0 + g * (float(c[0]) * l * 0.9) - hh * (float(c[1]) * l * 0.9))
		"ronde":
			pts = [F.call(0, 0.34), F.call(0.45, 0.45), F.call(0.85, 0.3), F.call(0.98, 0), F.call(0.85, -0.3), F.call(0.45, -0.42), F.call(0, -0.3)]
			dedans = [F.call(0.15, 0.16), F.call(0.5, 0.25), F.call(0.78, 0.1), F.call(0.7, -0.15), F.call(0.3, -0.2)]
		"longue":
			pts = [F.call(0, 0.17), F.call(0.4, 0.22), F.call(0.8, 0.16), F.call(1.25, 0), F.call(0.8, -0.13), F.call(0.35, -0.17), F.call(0, -0.14)]
			dedans = [F.call(0.12, 0.06), F.call(0.5, 0.11), F.call(1.0, 0.02), F.call(0.6, -0.07), F.call(0.2, -0.07)]
		"feuille":
			pts = [F.call(0, 0.14), F.call(0.35, 0.3), F.call(0.75, 0.24), F.call(1.05, 0), F.call(0.7, -0.2), F.call(0.3, -0.22), F.call(0, -0.12)]
			dedans = [F.call(0.14, 0.05), F.call(0.45, 0.14), F.call(0.85, 0.03), F.call(0.5, -0.1), F.call(0.2, -0.08)]
		_:
			pts = [F.call(0, 0.3), F.call(0.5, 0.24), F.call(1.02, 0.02), F.call(0.55, -0.2), F.call(0, -0.3)]
			dedans = [F.call(0.1, 0.12), F.call(0.5, 0.1), F.call(0.82, 0.02), F.call(0.45, -0.08), F.call(0.12, -0.1)]
	var ext: Color = C["dos"].lerp(C["robe"], 0.4)
	if loin:
		ext = _loin(ext)
	p.volume(Planche.ferme(PackedVector2Array(pts), 0.9), ext, func():
		if not loin and not dedans.is_empty():
			p.aplat(Planche.ferme(PackedVector2Array(dedans), 0.9), C["ventre"].lerp(C["nu"], 0.5), 0.85)
		if not loin and bool(o.get("bout", false)) and forme != "grande":
			p.aplat(Planche.ferme(PackedVector2Array([F.call(0.7, 0.2), F.call(1.05, 0.02), F.call(0.72, -0.16)]), 0.6), C["sombre"], 0.8), {"lourd": false, "cerne": 0.8})


# ce que porte le crâne : des cornes, des bois, une corne sur le nez, des défenses, un casque, une collerette, une huppe, une barbe
static func _frontaux(p, m: Mesures, C: Dictionary, robe: Dictionary, loin: bool) -> void:
	var rt := m.rt
	var dec := (m.at + m.bt * 0.25) * (0.3 * rt) if loin else Vector2.ZERO
	var tourne := -7.0 * DEG if loin else 0.0
	var corne_c: Color = _loin(C["corne"]) if loin else C["corne"]
	var x := _orn(robe, "cornes")
	if not x.is_empty():
		var taille := float(x.get("taille", 1.0))
		var F: Array = {"droites": [104, 12, 0, 0, 1.0], "courbes": [96, 78, 0, 0, 0.95], "lyre": [100, 0, 30, 0.85, 1.05], "spirale": [112, 0, 20, 2.4, 1.25], "enroulees": [128, 300, 0, 0, 1.25],
			"avant": [128, -92, 0, 0, 0.8]}.get(str(x.get("forme", "")), [100, 20, 0, 0, 1.0])
		_pointe(p, m, m.h(0.24, 0.8) + dec, m.ang + float(F[0]) * DEG + tourne, taille * m.lt * 0.95 * float(F[4]), 0.2 * rt * sqrt(taille) * (1.5 if str(x.get("forme", "")) == "enroulees" else 1.0),
			corne_c, float(F[1]) * DEG, float(F[2]) * DEG, maxf(float(F[3]), 0.01))
	x = _orn(robe, "bois")
	if not x.is_empty():
		var taille2 := float(x.get("taille", 1.0))
		var lc := taille2 * m.lt * 1.25
		var r0 := 0.15 * rt * sqrt(taille2)
		var a0 := m.ang + 112.0 * DEG + tourne
		var merrain := _pointe(p, m, m.h(0.24, 0.8) + dec, a0, lc, r0, corne_c, -48.0 * DEG)
		var nb := clampi(int(round(2.0 + 1.6 * taille2)), 2, 5)
		for j in nb:
			var f := 0.12 + 0.76 * j / float(nb)
			_pointe(p, m, merrain[int(round(10.0 * f))], a0 - 48.0 * DEG * f - (62.0 if j > 0 else 86.0) * DEG, lc * (0.42 - 0.22 * f), 0.75 * r0, corne_c, 40.0 * DEG)
	x = _orn(robe, "nasale")
	if not x.is_empty() and not loin:
		var taille3 := float(x.get("taille", 1.0))
		_pointe(p, m, m.h(0.8, 0.55), m.ang + 72.0 * DEG, taille3 * m.lt * 0.6, 0.3 * rt, corne_c, 28.0 * DEG)
		if taille3 > 1.0:
			_pointe(p, m, m.h(0.58, 0.72), m.ang + 80.0 * DEG, taille3 * m.lt * 0.28, 0.22 * rt, corne_c, 20.0 * DEG)
	x = _orn(robe, "defenses")
	if not x.is_empty():
		_pointe(p, m, m.h(0.8, -0.42) + dec, m.ang - 52.0 * DEG + tourne, float(x.get("taille", 1.0)) * m.lt * 0.62, 0.15 * rt, (_loin(C["os"]) if loin else C["os"]), 96.0 * DEG)
	x = _orn(robe, "aigrettes")
	if not x.is_empty():
		var a: Color = C["dos"]
		p.volume(Planche.poly(PackedVector2Array([m.h(0.3, 0.8) + dec, m.h(0.16, 1.9) + dec, m.h(0.08, 0.85) + dec])), _loin(a) if loin else a, Callable(), {"lourd": false, "cerne": 0.7, "plat": true})
	if loin:
		return
	x = _orn(robe, "collerette")
	if not x.is_empty():
		var k := float(x.get("taille", 1.0))
		p.volume(Planche.ferme(PackedVector2Array([m.h(0.12, 0.7), m.h(-0.3 * k, 1.7 * k), m.h(-0.55 * k, 0.5), m.h(-0.34 * k, -0.6), m.h(0.06, -0.4)]), 0.8), C["corne"].lerp(C["dos"], 0.4), Callable(), {"lourd": false, "cerne": 0.9})
	x = _orn(robe, "casque")
	if not x.is_empty():
		var k2 := float(x.get("taille", 1.0))
		p.volume(Planche.ferme(PackedVector2Array([m.h(0.05, 0.75), m.h(0.12, 0.9 + 0.9 * k2), m.h(0.42, 0.95 + 0.6 * k2), m.h(0.7, 0.72), m.h(0.4, 0.6)]), 0.8), C["corne"], Callable(), {"lourd": false, "cerne": 0.9})
	x = _orn(robe, "huppe")
	if not x.is_empty():
		var k3 := float(x.get("taille", 1.0))
		var teinte: Color = C["accent"] if bool(robe.get("vif", false)) else C["dos"]
		for j2 in 4:
			var a2 := m.ang + (100.0 + 22.0 * j2) * DEG
			var base := m.h(0.34 - 0.06 * j2, 0.85)
			var bout := base + m.dir(a2) * (1.5 * rt * k3 * (1.0 - 0.1 * j2))
			var n := (bout - base).normalized().orthogonal() * (0.16 * rt)
			p.volume(Planche.ferme(PackedVector2Array([base - n, base.lerp(bout, 0.6) - n * 1.4, bout, base.lerp(bout, 0.6) + n * 1.4, base + n]), 0.8), teinte, Callable(), {"lourd": false, "cerne": 0.6, "plat": true})
	x = _orn(robe, "barbe")
	if not x.is_empty():
		var l := 1.5 * rt * float(x.get("taille", 1.0))
		var b0 := m.h(0.6, -0.6)
		var b1 := m.h(0.34, -0.7)
		var bas := b0.lerp(b1, 0.6) + Vector2(-0.12 * l, l)
		p.volume(Planche.ferme(PackedVector2Array([b0, b0.lerp(bas, 0.6), bas, b1.lerp(bas, 0.5), b1]), 0.8), C["dos"], func():
			p.hachures(b0, bas, 4, l * 0.4, PI * 0.5, 0.5), {"lourd": false, "cerne": 0.7})


# ============================================================ LE SQUELETTE ============================================================

# les os, par-dessus le dessin (outils/planche_betes.gd, --os) : l'échine, et chaque membre, d'une articulation à la suivante
static func _os(p, m: Mesures, t: Dictionary) -> void:
	var os_c: Color = P.PAPIER
	var ep_os := maxf(1.2, p.e * 0.9)
	var chemin := "M" + Planche.pt(m.pts[0])
	var ronds := ""
	for i in range(1, m.pts.size()):
		chemin += " L" + Planche.pt(m.pts[i])
	for x in t.get("membres", []):
		if str(x["genre"]) == "nageoire" or bool(x["loin"]):
			continue
		var src: Array = x.get("os", []) if str(x["genre"]) == "aile" else x["pts"]
		for i2 in src.size():
			var q := m.v(src[i2])
			chemin += ("M" if i2 == 0 else " L") + Planche.pt(q)
			ronds += Planche.ferme(Planche.ellipse(q, ep_os * 1.1, ep_os * 1.1, 6), 1.0)
		for b in x.get("bouts", []):
			chemin += "M%s L%s" % [Planche.pt(m.v(src[src.size() - 1])), Planche.pt(m.v(b))]
	p.tracer(chemin, ep_os * 1.9, P.ENCRE, 0.85)
	p.tracer(chemin, ep_os, os_c, 1.0)
	p.aplat(ronds, os_c)
	p.tracer(ronds, ep_os * 0.45, P.ENCRE, 0.9)

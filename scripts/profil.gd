extends RefCounted
# Lisière — LE COMPORTEMENT D'UNE LIGNÉE DU TIREUR (scripts/profil.gd)
# Dans le monde test, chaque lignée porte un profil de comportement (plan.comportement), tiré pour elle par le réseau de
# comportement de Stan (dépôt Fourretout, trois-corps/reseau-comportement.js ; ici : outils/tireur.js) : à quelles heures
# elle sort, sa vie sociale, où elle se réfugie, comment elle se nourrit, si elle tient un domaine, ce qu'elle fait acculée,
# de combien de mètres elle laisse approcher. Ce fichier en fait des conduites.
# Seulement pour les bêtes qui portent un profil : une lignée d'Orvane n'en a pas (bete.profil est vide), et se conduit
# comme avant (scripts/bete.gd). Rien ici ne décide de ce que le profil dit : on le joue tel qu'il a été tiré.
#
#   LE REFUGE (une proie que la veilleuse approche de trop près) :
#     course    elle file droit devant elle (la conduite du jeu) ;
#     couvert   elle gagne le buisson (un buisson à sa taille : couvert_mini) ou le tronc le plus proche, s'y tapit et n'en
#               bouge plus ; débusquée, elle file ;
#     terrier   elle rentre chez elle (un trou se dessine au sol) et disparaît sous terre : on ne la voit plus, on ne
#               l'atteint plus. Elle ressort quand
#               tout est calme (qui l'attend sans bouger, assez loin, la revoit) ;
#     arbre     elle monte au tronc le plus proche : la main ne l'atteint plus, un galet si ;
#     eau       elle gagne l'eau la plus proche et s'y tient ; sans eau autour : le couvert ;
#     immobile  elle se fige, aplatie, et ne part qu'au dernier moment ;
#     défense   elle fait front (l'état « front » du jeu) ;
#     envol     elle s'enlève (les pattes ramenées, son ombre au sol) et va se poser plus loin : en l'air, la main ne
#               l'atteint pas ;
#     groupe    elle donne l'alerte aux siennes (celles de sa lignée qui fuient en groupe), et elles fuient serrées.
#     Sans abri à portée (pas d'arbre, la veilleuse sur le chemin du terrier) : la course.
#   ACCULÉE (rattrapée en pleine fuite, débusquée, ou frappée) :
#     fuit      rien : elle court ;
#     menace    elle fait volte-face, gronde, puis repart ;
#     attaque   elle charge, si elle est de taille (un kilo au moins) ; plus petite, elle menace.
#   LA QUÊTE (ce qu'elle fait quand rien ne l'inquiète) :
#     broute    la tête dans l'herbe (les gestes du jeu) ; cueille : elle va aux buissons, le nez levé ; fouille, sonde,
#     creuse, charogne, pêche : le nez au sol, elle gratte.
#     Un chasseur du jour : affût (il ne bouge guère, et charge de près, sans prévenir) ; approche (la conduite du jeu) ;
#     poursuite (il charge de plus loin, plus longtemps) ; les autres ne chassent pas la veilleuse : ils chargent de près.
#   LA VIE SOCIALE : à combien on la croise (combien) ; en harde, en colonie, en meute, en famille, elle reste près des siennes.
#   LE DOMAINE : celle qui en tient un y revient après une fuite ; les autres restent où la fuite les a menées.
# Les heures où elle sort et sa distance de fuite passent par le plan (activite, perception : outils/tireur.js).
# Ce qui n'est pas joué : l'hibernation, la migration, les réserves (le profil les porte, rien ne s'en voit).

const CHARGE_MASSE := 1.0        # de taille à charger (scripts/bete.gd, FRONT_MASSE)
# le profil se joue-t-il ? La démo, dans sa variante b (scripts/demo.gd), l'éteint : les créatures du tireur se conduisent
# alors comme le jeu les conduit sans profil (de() rend {} : ni refuge, ni quête, ni réaction acculée, ni vie sociale)
static var joue := true
const FRONT_SEUIL := 0.4         # l'agressivité apprise au-delà de laquelle une proie fait front (scripts/bete.gd, FRONT_SEUIL)
const ABRI_PORTEE := 320.0       # jusqu'où elle cherche un abri
const DEBUSQUE := 30.0           # à cette distance (plus un tiers de sa largeur), la veilleuse est sur elle
const SOCIABLES := ["famille", "harde", "meute", "colonie"]
const AU_SOL := ["fouille", "sonde", "creuse", "charogne", "pêche"]
# ce qu'un chasseur du jour fait de sa portée de charge, d'après sa quête (1 : la conduite du jeu)
const PORTEES := {"affût": 0.75, "approche": 1.0, "poursuite": 1.35}
const PORTEE_AUTRE := 0.6        # … et celui qui ne chasse pas (il fouille, il mange les restes) : de près seulement
# ce que le carnet en dit (scripts/pistage.gd)
const DIT_REFUGE := {
	"course": "Inquiète, elle file droit devant elle.",
	"couvert": "Inquiète, elle gagne un buisson et s'y tapit.",
	"terrier": "Inquiète, elle rentre sous terre. Elle ressort si l'on attend sans bouger.",
	"arbre": "Inquiète, elle monte à l'arbre : la main ne l'y atteint pas.",
	"eau": "Inquiète, elle gagne l'eau ; sans eau, un couvert.",
	"immobile": "Inquiète, elle se fige, et ne part qu'au dernier moment.",
	"défense": "Inquiète, elle ne fuit pas : elle fait front.",
	"envol": "Inquiète, elle s'envole et se pose plus loin.",
	"groupe": "Inquiète, elle alerte les siennes : elles fuient serrées.",
}
const DIT_QUETE := {
	"broute": "Elle broute.", "cueille": "Elle cueille aux buissons.", "fouille": "Elle fouille le sol.", "sonde": "Elle sonde le sol.",
	"creuse": "Elle creuse.", "charogne": "Elle mange les restes des autres.", "pêche": "Elle pêche.", "nectar": "Elle boit aux fleurs.",
	"affût": "Elle chasse à l'affût : elle attend, et charge de près.", "approche": "Elle chasse à l'approche.",
	"poursuite": "Elle chasse à la course : elle charge de loin.", "chasse en vol": "Elle chasse en vol.",
}
const DIT_FACE := {"fuit": "Rattrapée, elle ne se retourne pas.", "menace": "Rattrapée, elle se retourne et gronde, puis repart.",
	"attaque": "Rattrapée ou frappée, elle charge."}
const DIT_FACE_PETITE := "Rattrapée, elle se retourne et gronde : trop petite pour charger."
const DIT_SOCIAL := {"solitaire": "On la croise seule.", "couple": "On la croise à deux.", "famille": "On la croise en famille.",
	"harde": "On la croise en harde.", "meute": "On la croise en meute.", "colonie": "On la croise en colonie."}


# le profil d'un plan ({} : la lignée n'en porte pas)
static func de(plan) -> Dictionary:
	if not joue or typeof(plan) != TYPE_DICTIONARY:
		return {}
	var c = plan.get("comportement", {})
	return c if typeof(c) == TYPE_DICTIONARY else {}


# à combien on la croise, d'après sa vie sociale (0 : pas de profil, le jeu décide). Le jeu ne pose jamais une harde
# entière : six proies au plus, trois chasseurs.
static func combien(pc: Dictionary, role: String) -> int:
	if pc.is_empty():
		return 0
	var chasse := role != "proie"
	match str(pc.get("social", "solitaire")):
		"couple":
			return 2
		"famille":
			return randi_range(2, 3 if chasse else 4)
		"harde", "colonie":
			return randi_range(2, 3) if chasse else randi_range(3, 6)
		"meute":
			return randi_range(2, 3) if chasse else randi_range(3, 5)
	return 1


# ce que le carnet dit du profil : [ce qu'on voit en l'observant, ce qui sert à l'approcher]
static func dire(pc: Dictionary, chasseur: bool, masse: float) -> Array:
	var vu: Array = []
	var utile: Array = []
	if pc.is_empty():
		return [vu, utile]
	var q := str(pc.get("quete", ""))
	if DIT_QUETE.has(q):
		vu.append(DIT_QUETE[q])
	if not chasseur:
		var r := str(pc.get("refuge", ""))
		if DIT_REFUGE.has(r):
			utile.append(DIT_REFUGE[r])
		var f := str(pc.get("face", ""))
		if f == "attaque" and masse < CHARGE_MASSE:
			utile.append(DIT_FACE_PETITE)
		elif DIT_FACE.has(f):
			utile.append(DIT_FACE[f])
	if str(pc.get("territoire", "aucun")) != "aucun":
		vu.append("Elle tient un domaine : elle y revient.")
	return [vu, utile]


# --- la proie ---

# sa conduite, cette image : vrai si le profil s'en est chargé (sinon scripts/bete.gd, _proie, continue)
static func proie(b, delta: float, dj: float) -> bool:
	var j = b.jeu.joueur
	b._accule = maxf(0.0, b._accule - delta)
	match b.etat:
		"refuge":
			return _vers_l_abri(b, delta, dj)
		"abritee":
			return _a_l_abri(b, delta, dj)
		"fige":
			return _figee(b, delta, dj)
		"envol":
			return _en_vol(b, delta, dj)
	relacher(b, delta)
	if b.etat == "attaque":
		return false
	if b.etat == "front":
		if b._duree > 100.0:
			# (elle fait front pour de bon : scripts/bete.gd)
			return false
		# (une volte-face : elle se retourne, gronde, et repart)
		if absf(j.position.x - b.position.x) > 2.0:
			b.regard = signf(j.position.x - b.position.x)
		if b._t > b._duree:
			b._fuir(j.position, randf_range(3.0, 5.0))
		return true
	var refuge := str(b.profil.get("refuge", "course"))
	if b.etat == "fuit":
		# (acculée : la veilleuse l'a rattrapée en pleine fuite)
		if dj < DEBUSQUE + b.largeur * 0.3 and b._t > 0.7 and volte_face(b):
			return true
		if refuge != "groupe":
			return false
		# (elles fuient serrées : toutes dans le même sens — celui qui éloigne la harde du danger —, et chacune tire vers
		# les siennes tant qu'elle en est à plus de quelques pas)
		var de: Vector2 = j.position if dj < 400.0 else b._fuite_de
		var but: Vector2 = b._loin_de(de)
		var allure := 1.0
		var c := _les_siennes(b, 300.0)
		if c != Vector2.INF:
			var sens: Vector2 = (c.lerp(b.position, 0.25) - de).normalized()
			var vers: Vector2 = c - b.position
			but = b.position + sens * 240.0 + (vers.limit_length(170.0) if vers.length() > 36.0 else Vector2.ZERO)
			# (celle qui mène retient sa course, que les autres la rejoignent)
			if vers.dot(sens) < -36.0:
				allure = 0.72
		b._aller(but, b.vitesse * allure, delta)
		if b._t > b._duree:
			if not revient(b):
				b.maison = b.position
			b._changer("repos", 1.0)
		return true
	# (ce que sa population a appris des joueurs passe d'abord : agressive, elle fait front — scripts/bete.gd)
	if b.agressivite >= FRONT_SEUIL:
		return false
	if dj < b._distance_fuite(j.en_mouvement):
		alerter(b, j.position, dj)
		return true
	return false


# quelque chose l'inquiète, là : elle gagne son refuge (ou file, s'il n'y en a pas à portée)
static func alerter(b, depuis: Vector2, dj: float) -> void:
	var refuge := str(b.profil.get("refuge", "course"))
	b.mange = 0.0
	match refuge:
		"terrier":
			if b._terrier == Vector2.INF:
				b._terrier = b.maison
			if _atteignable(b, b._terrier, depuis):
				_trou(b)
				_gagner(b, "terrier", b._terrier, 0.0, depuis)
				return
		"arbre":
			var a = _objet(b, ["arbre", "sapin"], depuis)
			if a != null:
				_gagner(b, "arbre", a.position + Vector2(0.0, 3.0), clampf(float(a.hauteur) * 0.45, 24.0 + b.largeur * 0.3, 120.0), depuis)
				return
		"couvert", "eau":
			if refuge == "eau":
				var e := _eau(b, depuis)
				if e != Vector2.INF:
					_gagner(b, "eau", e, 0.0, depuis)
					return
			var c = _objet(b, ["buisson"], depuis, couvert_mini(b))
			if c == null:
				c = _objet(b, ["arbre", "sapin"], depuis)
			if c != null:
				# (derrière lui, vu d'où vient le danger)
				var cote: Vector2 = (c.position - depuis).normalized()
				_gagner(b, "couvert", c.position + cote * (maxf(float(c.rayon), 6.0) + b.largeur * 0.15), 0.0, depuis)
				return
		"immobile":
			if dj > DEBUSQUE + b.largeur * 0.3 + 12.0:
				b._fuite_de = depuis
				b._suit = false
				b._changer("fige", 999.0)
				return
		"défense":
			b._changer("front", 999.0)
			b.jeu.grognement(b, true)
			return
		"envol":
			b._fuite_de = depuis
			b._suit = false
			b._abri_h = 44.0 + b.largeur * 0.7
			b._changer("envol", randf_range(3.5, 5.0))
			return
		"groupe":
			# (l'alerte : les siennes, autour, partent avec elle)
			for m in b.get_tree().get_nodes_in_group("betes"):
				if m != b and m.id == b.id and m.role == "proie" and str(m.profil.get("refuge", "")) == "groupe" and (m.etat == "repos" or m.etat == "marche") and m.position.distance_to(b.position) < 240.0:
					m.mange = 0.0
					m._fuir(depuis, randf_range(3.5, 5.0) * (1.0 + 0.6 * float(m.crainte)))
	b._fuir(depuis, randf_range(3.0, 5.0) * (1.0 + 0.6 * b.crainte))


# frappée, et en vie (scripts/bete.gd, blesser) : de taille et de celles qui attaquent, elle se retourne sur qui la frappe,
# tant qu'il lui reste de la force ; sinon elle gagne son refuge. Touchée dans son abri (un galet l'atteint dans l'arbre,
# sous le buisson), elle le quitte : il ne la protège pas
static func frappee(b, depuis: Vector2) -> void:
	if str(b.profil.get("face", "fuit")) == "attaque" and b.masse >= CHARGE_MASSE and b.pv > b.pv_max * lerpf(0.3, 0.6, b.crainte):
		b._accule = 8.0
		b._charger_de_front()
		return
	var refuge := str(b.profil.get("refuge", "course"))
	if b.etat == "abritee" or b.etat == "fige" or refuge == "défense" or refuge == "immobile":
		b._fuir(depuis, 4.0 * (1.0 + 0.6 * b.crainte))
		return
	if b.etat == "refuge" or b.etat == "envol":
		# (elle y court, elle s'enlève déjà)
		return
	alerter(b, depuis, b.position.distance_to(depuis))
	if b.etat == "fuit":
		b._duree = 4.0 * (1.0 + 0.6 * b.crainte)


# acculée : vrai si elle a fait volte-face (elle charge, ou elle menace) ; faux : elle continue de fuir
static func volte_face(b) -> bool:
	if b._accule > 0.0:
		return false
	var face := str(b.profil.get("face", "fuit"))
	if face == "attaque" and b.masse >= CHARGE_MASSE and b.pv > b.pv_max * 0.3:
		b._accule = 8.0
		b.jeu.grognement(b, true)
		b._charger_de_front()
		return true
	if face == "menace" or face == "attaque":
		b._accule = 6.0
		b._changer("front", 1.1)
		b.jeu.grognement(b, true)
		return true
	return false


# fait-elle front pour charger ? (scripts/bete.gd, l'état « front » : sans profil, toute bête de taille charge)
static func charge_de_front(b) -> bool:
	return b.profil.is_empty() or str(b.profil.get("face", "fuit")) == "attaque" or b.agressivite >= FRONT_SEUIL


# après une fuite : celle qui tient un domaine, ou qui a un terrier, y revient ; les autres restent où elles sont
static func revient(b) -> bool:
	return not b.profil.is_empty() and (str(b.profil.get("territoire", "aucun")) != "aucun" or str(b.profil.get("refuge", "")) == "terrier")


# elle n'est plus à l'abri (elle ressort, redescend, se déplie), ou n'y a jamais été : rien ne reste de la pose
static func relacher(b, delta: float) -> void:
	if b.terree <= 0.0 and b.perchee <= 0.0 and b.tapie <= 0.0:
		return
	b.terree = move_toward(b.terree, 0.0, delta * 2.5)
	b.perchee = move_toward(b.perchee, 0.0, delta * 1.8)
	b.tapie = move_toward(b.tapie, 0.0, delta * 3.0)
	_teinte(b)


static func _gagner(b, quoi: String, p: Vector2, haut: float, depuis: Vector2) -> void:
	b._abri = quoi
	b._abri_p = p
	b._abri_h = haut
	b._abri_t = 0.0
	b._fuite_de = depuis
	b._suit = false
	b._changer("refuge", clampf(b.position.distance_to(p) / maxf(b.vitesse, 1.0) * 1.6 + 1.0, 2.0, 9.0))


static func _vers_l_abri(b, delta: float, dj: float) -> bool:
	relacher(b, delta)
	b.mange = move_toward(b.mange, 0.0, delta * 3.0)
	b._aller(b._abri_p, b.vitesse, delta)
	var reste: float = b.position.distance_to(b._abri_p)
	if reste < 5.0:
		b._changer("abritee", randf_range(5.0, 9.0))
	elif b._t > b._duree or (dj < DEBUSQUE - 4.0 + b.largeur * 0.3 and reste > 40.0):
		# (elle n'y arrivera pas : coupée de son abri, ou rattrapée)
		if not volte_face(b):
			b._fuir(b.jeu.joueur.position, randf_range(3.0, 5.0))
	return true


static func _a_l_abri(b, delta: float, dj: float) -> bool:
	var j = b.jeu.joueur
	b.mange = 0.0
	match b._abri:
		"terrier":
			b.terree = move_toward(b.terree, 1.0, delta * 3.0)
		"arbre":
			b.perchee = move_toward(b.perchee, 1.0, delta * 1.6)
		_:
			b.tapie = move_toward(b.tapie, 1.0, delta * 3.0)
	_teinte(b)
	if b._abri != "terrier" and absf(j.position.x - b.position.x) > 2.0:
		b.regard = signf(j.position.x - b.position.x)
	if (b._abri == "couvert" or b._abri == "eau") and dj < DEBUSQUE + b.largeur * 0.3:
		# (débusquée : elle a tenu jusqu'au bout)
		if not volte_face(b):
			b._fuir(j.position, randf_range(3.0, 5.0))
		return true
	# (elle ressort, redescend, se relève quand tout est calme depuis un moment : la veilleuse est loin, ou ne bouge plus)
	if dj > b._distance_fuite(j.en_mouvement) * 1.1:
		b._abri_t += delta
	else:
		b._abri_t = 0.0
	if b._t > b._duree and b._abri_t > 2.0:
		b._changer("repos", randf_range(1.0, 2.5))
	return true


static func _figee(b, delta: float, dj: float) -> bool:
	var j = b.jeu.joueur
	b.mange = 0.0
	b.tapie = move_toward(b.tapie, 1.0, delta * 5.0)
	if dj < DEBUSQUE + b.largeur * 0.3:
		# (au dernier moment)
		if not volte_face(b):
			b._fuir(j.position, randf_range(3.0, 5.0))
	elif dj > b._distance_fuite(true) * 1.2 and b._t > 2.0:
		b._changer("repos", randf_range(1.0, 2.5))
	return true


static func _en_vol(b, delta: float, dj: float) -> bool:
	var j = b.jeu.joueur
	b.mange = 0.0
	b.perchee = move_toward(b.perchee, 1.0, delta * 2.2)
	# (les pattes ramenées sous elle : elle ne court pas en l'air)
	b.tapie = move_toward(b.tapie, 0.75, delta * 3.0)
	# (en l'air, ni la boue ni la neige ne la freinent : scripts/bete.gd, _aller, compte le sol)
	var sol: float = clampf(float(b.jeu.allure_sol(b.position, b.masse)), 0.2, 1.0) if b.jeu.has_method("allure_sol") else 1.0
	b._aller(b._loin_de(j.position if dj < 500.0 else b._fuite_de), b.vitesse * 2.3 / sol, delta)
	if (b._t > b._duree and dj > b._distance_fuite(true)) or b._t > b._duree * 3.0:
		# (elle se pose : relacher la ramène au sol)
		if not revient(b):
			b.maison = b.position
		b._changer("repos", randf_range(1.0, 2.0))
	return true


# sous terre, on ne la voit plus
static func _teinte(b) -> void:
	if b._mort < 0.0:
		b.modulate.a = 1.0 - smoothstep(0.15, 0.9, b.terree)


# un abri n'en est un que si le danger n'est pas sur le chemin : elle ne court pas vers ce qu'elle fuit
static func _atteignable(b, p: Vector2, depuis: Vector2) -> bool:
	var d: float = b.position.distance_to(p)
	if d > ABRI_PORTEE:
		return false
	if d < 8.0:
		return true
	var vers: Vector2 = (p - b.position) / d
	var danger: Vector2 = depuis - b.position
	return vers.dot(danger.normalized()) < 0.4 or d < 0.5 * depuis.distance_to(p)


# l'arbre, le buisson le plus proche où elle peut aller (null : aucun)
static func _objet(b, genres: Array, depuis: Vector2, haut := 0.0):
	var monde = b.jeu.monde
	if monde == null or not monde.has_method("autour"):
		return null
	var mieux = null
	var d0 := INF
	for o in monde.autour(b.position, ABRI_PORTEE):
		if not genres.has(str(o.get("genre"))) or bool(o.get("calcine")):
			continue
		# (un couvert à sa taille : une touffe de bruyère ne cache pas une bête plus haute qu'elle)
		if haut > 0.0 and float(o.get("hauteur")) < haut:
			continue
		var d: float = b.position.distance_to(o.position)
		if d < d0 and _atteignable(b, o.position, depuis):
			d0 = d
			mieux = o
	return mieux


# l'eau la plus proche où elle peut aller (Vector2.INF : aucune)
static func _eau(b, depuis: Vector2) -> Vector2:
	var climat = b.jeu.get("climat")
	if climat == null or not climat.has_method("eau"):
		return Vector2.INF
	for r in [60.0, 130.0, 210.0, 300.0]:
		for i in 10:
			var p: Vector2 = b.position + Vector2.from_angle(TAU * i / 10.0 + r) * r
			if float(climat.eau(p)) > 0.35 and _atteignable(b, p, depuis):
				return p
	return Vector2.INF


# le milieu des siennes, autour d'elle (Vector2.INF : elle est seule)
static func _les_siennes(b, rayon: float) -> Vector2:
	var s := Vector2.ZERO
	var n := 0
	for m in b.get_tree().get_nodes_in_group("betes"):
		if m != b and m.id == b.id and m.role == b.role and m.position.distance_to(b.position) < rayon:
			s += m.position
			n += 1
	return s / n if n > 0 else Vector2.INF


# l'entrée de son terrier : un trou sombre et sa terre remuée, posés une fois, au ras du sol
static func _trou(b) -> void:
	if b._trou_pose or b.jeu.monde == null:
		return
	b._trou_pose = true
	var t := Trou.new()
	t.r = clampf(b.largeur * 0.22, 6.0, 20.0)
	t.position = b._terrier + Vector2(0.0, -1.0)
	# (à plat sur le sol, avec les empreintes : sous tout ce qui se tient debout ; sans elles, trié comme le reste du lieu)
	var sol = b.jeu.get("traces")
	if sol != null and is_instance_valid(sol):
		sol.add_child(t)
	else:
		b.jeu.monde.add_child(t)


class Trou extends Node2D:
	var r := 6.0

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.42))
		# (la terre remuée, d'un côté ; le trou)
		draw_circle(Vector2(r * 0.9, r * 0.5), r * 1.25, Color(0.46, 0.38, 0.29, 0.55))
		draw_circle(Vector2.ZERO, r * 1.12, Color(0.2, 0.16, 0.13, 0.7))
		draw_circle(Vector2(0.0, -r * 0.12), r * 0.86, Color(0.05, 0.045, 0.04, 0.92))


# la hauteur d'un buisson derrière lequel elle se tapit : plus haut qu'une bruyère (7 pixels ; un buisson en fait de 16 à 21),
# et le dixième de sa longueur — une très grande bête n'a pas de buisson à sa taille (un arbre cache toujours : elle se met
# derrière son fût)
static func couvert_mini(b) -> float:
	return maxf(12.0, b.largeur * 0.1)


# --- la quête ---

# où elle va, quand rien ne presse : près des siennes si elle vit en groupe ; aux buissons si elle cueille
static func ou_aller(b, cible: Vector2) -> Vector2:
	if b.role == "proie" and str(b.profil.get("quete", "")) == "cueille" and randf() < 0.55:
		var monde = b.jeu.monde
		if monde != null and monde.has_method("autour"):
			var mieux = null
			var d0 := INF
			for o in monde.autour(b.maison, 240.0):
				var g := str(o.get("genre"))
				if (g != "buisson" and g != "arbre") or bool(o.get("calcine")):
					continue
				var d: float = b.position.distance_to(o.position) * randf_range(0.6, 1.4)
				if d < d0:
					d0 = d
					mieux = o
			if mieux != null:
				var cote := -1.0 if b.position.x < mieux.position.x else 1.0
				return mieux.position + Vector2(cote * (maxf(float(mieux.rayon), 6.0) + b.largeur * 0.3), randf_range(1.0, 5.0))
	if SOCIABLES.has(str(b.profil.get("social", ""))) and randf() < 0.6:
		var c := _les_siennes(b, 420.0)
		if c != Vector2.INF and c.distance_to(b.position) > 70.0:
			return c + Vector2.from_angle(randf() * TAU) * randf_range(25.0, 90.0)
	if str(b.profil.get("quete", "")) == "affût":
		# (à l'affût, il ne s'éloigne guère)
		return b.maison + (cible - b.maison) * 0.35
	return cible


# son geste, au repos (x : un tirage de 0 à 1) : vrai si la quête en a décidé ; sinon les gestes du jeu
static func geste(b, x: float) -> bool:
	var q := str(b.profil.get("quete", ""))
	if q == "cueille" and x < 0.42:
		b._geste = "hume"
		b._geste_t = randf_range(1.4, 2.6)
		return true
	if AU_SOL.has(q):
		if x < 0.46:
			b._geste = "flaire"
			b._geste_t = randf_range(1.6, 3.0)
			return true
		if x < 0.62 and (q == "creuse" or q == "fouille"):
			b._geste = "pietine"
			b._pietine = 1.0
			b._geste_t = randf_range(0.8, 1.3)
			return true
	return false


# --- le chasseur du jour ---

# ce que sa quête fait de sa portée de charge
static func portee(b) -> float:
	if b.profil.is_empty():
		return 1.0
	return float(PORTEES.get(str(b.profil.get("quete", "")), PORTEE_AUTRE))


# à l'affût, il charge dès qu'elle est à portée, sans prévenir ; à la course, il la suit plus longtemps
static func ardeur(b) -> float:
	return 3.0 if str(b.profil.get("quete", "")) == "affût" else 1.0


static func souffle(b) -> float:
	return 1.5 if str(b.profil.get("quete", "")) == "poursuite" else 1.0

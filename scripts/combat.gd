extends Node
class_name Combat
# Le combat et la recolte, dans l'esprit de Ryzom : on choisit une cible,
# puis on lance un geste de la barre (touches 1 a 8). Chaque case porte un
# geste compose dans l'atelier (touche G, gestes.gd) : une racine (les cinq
# ci-dessous) et des briques qui la renforcent ou la font payer autrement.
#
#   Tab                    : cibler la creature vivante la plus proche
#                            devant soi (encore Tab : la suivante)
#   clic gauche (bref)     : cibler la creature sous la souris
#   Echap                  : plus de cible
#   1 Frappe               : epee, au contact (3 m) ; coute de l'endurance
#   2 Trait de seve        : baton, a distance (30 m) ; coute de la seve
#   3 Soin                 : baton, sur soi ; coute de la seve
#   4 Prospecter           : pic, coup dans le sol : des veines sortent de
#                            terre (forage.gd) ; coute de la concentration
#   5 Apaiser              : pic, pendant une extraction : la tension de la
#                            veine redescend ; coute de la seve
#   6 a 8                  : vides au depart, pour ses propres gestes
# La recharge appartient a la racine : deux Soins sur deux cases ne se
# relancent pas plus vite qu'un seul.
#   E                      : depecer une creature morte, cueillir une fleur
#                            de seve, extraire une veine (tout cela coute
#                            de la concentration) ; pendant l'extraction,
#                            E de nouveau (ou bouger) l'arrete
# Si l'arme ou l'outil voulu est dans le sac, on le prend en main tout seul
# (le meilleur : un objet fabrique passe avant l'ordinaire).
# L'artisanat (fenetre K, interface.gd) passe aussi par ici : fabriquer
# prend un peu de temps, a genoux, et coute de la concentration.

var faune: Node3D                       # noeuds "Faune", "Flore" et "Forage" du monde
var flore: Node3D
var forage: Node3D

# Les touches des cases de la barre (l'emplacement : 1 a 8 de la rangee
# des chiffres, meme sur un AZERTY).
const TOUCHES := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8]
const NOMS_ARMES := {"epee": "une épée", "baton": "un bâton de sève", "pic": "un pic de foreur"}
const NOMS_JAUGES := {"endurance": "souffle", "seve": "sève", "concentration": "concentration"}
const PORTEE_RECOLTE := 3.5
const COUT_CUEILLETTE := 10.0
const PORTEE_FORAGE := 3.0              # distance a la veine pour l'extraire
const COUP_FORAGE := 2.0                # secondes entre deux coups de pic
const COUT_COUP := 7.0                  # concentration par coup

var joueur: CharacterBody3D
var sac: Sac
var comp: Competences                   # niveaux : ce qu'on fait rapporte de l'experience
var cible: Creature = null
signal barre_changee                    # un geste pose ou retire (interface, sauvegarde)
var barre: Array = Gestes.barre_de_depart()   # par case : un geste (gestes.gd) ou null
var recharges := {}                     # racine -> temps restant avant de pouvoir relancer
var recharges_max := {}                 # racine -> duree de la derniere recharge
var durables: Array[Dictionary] = []    # saignements et soins qui durent (1 fois par seconde)
var occupe_pour := 0.0                  # le joueur est pris par une action
var a_faire := Callable()               # effet de l'action, au bon moment de l'animation
var dans := 0.0
var clic_debut := Vector2.ZERO
var clic_temps := 0
var hasard := RandomNumberGenerator.new()
var veine = null                        # la veine en cours d'extraction (forage.gd)
var _tenu := "-"                        # l'objet dont le modele est en main
var prochain_coup := 0.0


func _ready() -> void:
	joueur = get_parent()
	sac = joueur.get_node("Sac")
	comp = joueur.get_node("Competences")
	comp.niveau_gagne.connect(_niveau)
	faune = joueur.get_parent().get_node_or_null("Faune")
	flore = joueur.get_parent().get_node_or_null("Flore")
	forage = joueur.get_parent().get_node_or_null("Forage")
	hasard.randomize()
	# Le joueur n'est pas encore pret (ses enfants le sont avant lui) : on
	# met l'arme en main juste apres.
	(func() -> void:
		_tenir_si_change()
		sac.change.connect(_tenir_si_change)
	).call_deferred()


func occupe() -> bool:
	return occupe_pour > 0.0


func _tenir_si_change() -> void:
	# Le sac change souvent (butin) : on ne refait le modele en main que si
	# l'objet tenu a change.
	if sac.en_main != _tenu:
		_tenu = sac.en_main
		joueur.modele.tenir(sac.arme(), sac.teintes())


func en_forage() -> bool:
	return veine != null


func _unhandled_input(event: InputEvent) -> void:
	# La vue aerienne suspend les commandes du joueur et de ses enfants.
	if not joueur.camera.current:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_TAB:
				_cibler_suivante()
			KEY_ESCAPE:
				_cibler(null)
			KEY_E:
				_recolter()
			_:
				var i := TOUCHES.find(event.physical_keycode)
				if i >= 0:
					lancer(i)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# Un clic bref sans le bouton droit (sinon c'est pour avancer), et
		# qui n'a pas servi a tourner la camera (joueur.gd).
		if event.pressed:
			clic_debut = event.position
			clic_temps = Time.get_ticks_msec()
		elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) \
				and not joueur.camera_tournee \
				and event.position.distance_to(clic_debut) < 6.0 \
				and Time.get_ticks_msec() - clic_temps < 350:
			_cibler_sous(event.position)


func _process(delta: float) -> void:
	# La cible depecee a disparu du monde : on la lache.
	if cible != null and not is_instance_valid(cible):
		cible = null
	_suivre_forage(delta)
	for r: String in recharges:
		recharges[r] = maxf(0.0, recharges[r] - delta)
	_suivre_durables(delta)
	if occupe_pour > 0.0:
		occupe_pour -= delta
		# L'effet tombe au milieu du geste (le coup porte, le sort part).
		if a_faire.is_valid():
			dans -= delta
			if dans <= 0.0:
				var f := a_faire
				a_faire = Callable()
				f.call()
	# Epee en main face a une cible vivante : posture de garde.
	if joueur.modele != null:
		joueur.modele.garde = cible != null and is_instance_valid(cible) and cible.vivant() \
				and sac.arme() == "epee" and cible.global_position.distance_to(joueur.global_position) < 12.0
	# La cible trop loin (100 m) ou disparue : on la lache.
	if cible != null and (not is_instance_valid(cible) or cible.global_position.distance_to(joueur.global_position) > 100.0):
		_cibler(null)


# --- Cibles ------------------------------------------------------------

func _cibler(c: Creature) -> void:
	if cible != null and is_instance_valid(cible):
		cible.cibler(false)
	cible = c
	if cible != null:
		cible.cibler(true)


func _cibler_suivante() -> void:
	# Les creatures vivantes a moins de 30 m, devant d'abord, de la plus
	# proche a la plus lointaine ; Tab passe a la suivante.
	var liste: Array = []
	for c in faune.get_children():
		if c is Creature and c.vivant():
			var v: Vector3 = c.global_position - joueur.global_position
			if v.length() < 30.0:
				var devant := v.normalized().dot(-joueur.global_basis.z) > 0.0
				liste.append([v.length() - (100.0 if devant else 0.0), c])
	if liste.is_empty():
		joueur.message.emit("Aucune créature à portée.")
		return
	liste.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var k := 0
	for i in liste.size():
		if liste[i][1] == cible:
			k = (i + 1) % liste.size()
	_cibler(liste[k][1])


func _cibler_sous(ecran: Vector2) -> void:
	var cam: Camera3D = joueur.camera
	var depart := cam.project_ray_origin(ecran)
	var requete := PhysicsRayQueryParameters3D.create(depart, depart + cam.project_ray_normal(ecran) * 120.0, 2)
	requete.collide_with_areas = true
	requete.collide_with_bodies = false
	var touche := joueur.get_world_3d().direct_space_state.intersect_ray(requete)
	if not touche.is_empty() and touche.collider.has_meta("creature"):
		_cibler(touche.collider.get_meta("creature"))


# --- Actions -----------------------------------------------------------

func poser(i: int, geste) -> void:
	# L'atelier pose un geste sur la case i (null : la vide).
	barre[i] = geste.duplicate(true) if geste != null else null
	barre_changee.emit()


func reste_recharge(i: int) -> float:
	# Pour la barre : part de la recharge qui reste (0 = pret, 1 = vient
	# d'etre lance).
	if barre[i] == null:
		return 0.0
	var r: String = barre[i]["racine"]
	var total: float = recharges_max.get(r, 0.0)
	return recharges.get(r, 0.0) / total if total > 0.0 else 0.0


func lancer(i: int) -> void:
	var geste = barre[i] if i < barre.size() else null
	if geste == null:
		joueur.message.emit("Case vide : compose un geste dans l'atelier (G).")
		return
	if joueur.monte or joueur.nage:
		joueur.message.emit("Impossible ici.")
		return
	var s := Gestes.calculer(geste, comp)
	var racine: String = s["racine"]
	if occupe() or recharges.get(racine, 0.0) > 0.0:
		return
	var refus := Gestes.valide(geste, comp.niveau(s["branche"]))
	if refus != "":
		joueur.message.emit("%s : %s." % [geste["nom"], refus])
		return
	if racine == "apaiser" and veine == null:
		joueur.message.emit("Rien à apaiser : extrais d'abord une veine (E).")
		return
	# Toute autre action interrompt l'extraction.
	if racine != "apaiser" and veine != null:
		_arreter_forage("")
	# L'arme : prise dans le sac si besoin.
	if not _prendre(s["arme"]):
		return
	if s["portee"] > 0.0:
		if cible == null or not cible.vivant():
			joueur.message.emit("Choisis d'abord une cible (Tab ou clic).")
			return
		if _distance_cible() > s["portee"]:
			joueur.message.emit("Trop loin.")
			return
	if joueur.get(s["jauge"]) < s["cout"]:
		joueur.message.emit("Pas assez de %s." % NOMS_JAUGES[s["jauge"]])
		return
	# Prix du sang : une part payee en vie, jamais jusqu'a s'evanouir.
	if s["vie"] > 0.0 and joueur.vie <= s["vie"] + 1.0:
		joueur.message.emit("Pas assez de vie pour payer le prix du sang.")
		return
	joueur.set(s["jauge"], joueur.get(s["jauge"]) - s["cout"])
	if s["vie"] > 0.0:
		joueur.vie -= s["vie"]
		_chiffre(joueur.global_position + Vector3.UP * 2.1, "-%d" % roundi(s["vie"]), Color(1.0, 0.35, 0.3))
	recharges[racine] = s["recharge"]
	recharges_max[racine] = s["recharge"]
	occupe_pour = s["duree"]
	if cible != null and s["portee"] > 0.0:
		_face_a(cible.global_position)
	# Un geste vif joue l'animation plus vite, un geste lent plus lentement.
	var naturelle: float = Gestes.RACINES[racine]["duree"]
	var lecture := clampf(naturelle / s["duree"], 0.4, 1.8)
	joueur.modele.action(s["anim"], s["duree"], lecture)
	# L'effet tombe au meme moment de l'animation qu'avant l'atelier : vers
	# 45 % du geste (55 % pour le pic de Prospecter, quand il touche le sol).
	dans = naturelle * (0.55 if racine == "prospecter" else 0.45) / lecture
	match racine:
		"frappe":
			a_faire = func() -> void:
				if cible != null and cible.vivant() and _distance_cible() < s["portee"] + 0.6:
					var force: float = sac.force() * comp.bonus("Combat") * s["puissance"]
					_frapper(cible, hasard.randf_range(12.0, 18.0) * force, force, s)
		"trait":
			var visee := cible
			var force: float = sac.force() * comp.bonus("Magie") * s["puissance"]
			a_faire = func() -> void: _trait(visee, force, s)
		"soin":
			var force: float = sac.force() * comp.bonus("Magie") * s["puissance"]
			a_faire = func() -> void: _soigner(force, s)
		"prospecter":
			a_faire = func() -> void:
				joueur.message.emit(forage.prospecter(joueur.global_position, -joueur.global_basis.z,
						comp.chance_veine() + s["flair"]))
				comp.gagner("Forage", 2.0 + 3.0 * forage.trouvees)
		"apaiser":
			a_faire = func() -> void:
				if veine != null and is_instance_valid(veine):
					veine.apaiser(s["apaise"])
					_eclair(veine.global_position + Vector3.UP * 0.8, Color(0.5, 0.85, 1.0))
					joueur.message.emit("La veine s'apaise.")
					comp.gagner("Forage", 4.0)


func _frapper(c: Creature, degats: float, force: float, s: Dictionary) -> void:
	# La frappe et ses briques : fauche (les voisines), entaille, assommer.
	var voisines := _voisines(c, s["zone"])
	_toucher(c, degats)
	for v: Creature in voisines:
		_toucher(v, degats * s["zone_part"])
	if s["saigne"] > 0.0 and c.vivant():
		_durable(c, s["saigne"] * force, 5, "Combat")
	if s["etourdit"] > 0.0 and c.vivant():
		c.etourdir(s["etourdit"])
		_chiffre(c.global_position + Vector3.UP * 3.2, "Assommé !", Color(1.0, 0.95, 0.6))


func _soigner(force: float, s: Dictionary) -> void:
	var soin := roundi(35.0 * force)
	joueur.vie = minf(100.0, joueur.vie + soin)
	_eclair(joueur.global_position + Vector3.UP, Color(0.4, 1.0, 0.5))
	var texte := "Soin : +%d vie" % soin
	if s["souffle"] > 0.0:
		joueur.endurance = minf(100.0, joueur.endurance + s["souffle"])
		texte += ", +%d endurance" % roundi(s["souffle"])
	if s["repousse"] > 0.0:
		_durable(null, s["repousse"] * force, 8, "Magie")
		texte += ", puis +%d vie/s" % roundi(s["repousse"] * force)
	joueur.message.emit(texte + ".")
	comp.gagner("Magie", 8.0)


func _voisines(c: Creature, rayon: float) -> Array:
	# Les autres betes vivantes a moins de "rayon" de c (fauche, gerbe).
	var liste: Array = []
	if rayon <= 0.0:
		return liste
	for v in faune.get_children():
		if v is Creature and v != c and v.vivant() \
				and Vector2(v.global_position.x - c.global_position.x,
						v.global_position.z - c.global_position.z).length() < rayon:
			liste.append(v)
	return liste


func _durable(c: Creature, par_seconde: float, secondes: int, branche: String) -> void:
	# Un saignement (sur une bete) ou une repousse (c null : sur soi), qui
	# tombe une fois par seconde. Le meme effet relance remplace l'ancien.
	for d: Dictionary in durables:
		if d["cible"] == c:
			durables.erase(d)
			break
	durables.append({"cible": c, "points": par_seconde, "reste": secondes, "tic": 1.0, "branche": branche})


func _suivre_durables(delta: float) -> void:
	for d: Dictionary in durables.duplicate():
		var c = d["cible"]
		if c != null and (not is_instance_valid(c) or not c.vivant()):
			durables.erase(d)
			continue
		d["tic"] -= delta
		if d["tic"] > 0.0:
			continue
		d["tic"] += 1.0
		d["reste"] -= 1
		if c == null:
			var avant: float = joueur.vie
			joueur.vie = minf(100.0, joueur.vie + d["points"])
			if joueur.vie > avant:
				_chiffre(joueur.global_position + Vector3.UP * 2.1, "+%d" % roundi(joueur.vie - avant), Color(0.5, 1.0, 0.55))
		else:
			_toucher(c, d["points"], d["branche"], Color(1.0, 0.45, 0.4))
		if d["reste"] <= 0:
			durables.erase(d)


func _niveau(branche: String, n: int) -> void:
	joueur.message.emit("%s : niveau %d !" % [branche, n])
	_eclair(joueur.global_position + Vector3.UP * 1.2, Competences.COULEURS[branche])


func _prendre(genre: String) -> bool:
	# Met en main l'arme ou l'outil voulu s'il est dans le sac.
	if sac.arme() == genre:
		return true
	var i := _arme_du_sac(genre)
	if i < 0:
		joueur.message.emit("Il te faut %s." % NOMS_ARMES[genre])
		return false
	sac.tenir(sac.cases[i]["nom"], sac.cases[i]["qualite"])
	return true


func _arme_du_sac(genre: String) -> int:
	# La case du meilleur objet de ce genre dans le sac (qualite comprise),
	# ou -1.
	var meilleure := -1
	var valeur := 0.0
	for i in Sac.CASES:
		var c = sac.cases[i]
		if c != null and Sac.OBJETS[c["nom"]].get("arme", "") == genre:
			var v: float = Sac.force_de(c["nom"], c["qualite"]) + (1.0 - Sac.calme_de(c["nom"], c["qualite"]))
			if meilleure < 0 or v > valeur:
				meilleure = i
				valeur = v
	return meilleure


func _distance_cible() -> float:
	# Distance au bord de la creature (son corps fait environ 1 m de rayon).
	var v := cible.global_position - joueur.global_position
	v.y = 0.0
	return maxf(0.0, v.length() - 1.0 * cible.scale.x)


func _face_a(p: Vector3) -> void:
	var v := p - joueur.global_position
	joueur.rotation.y = atan2(-v.x, -v.z)


func _toucher(c: Creature, degats: float, branche := "Combat", couleur := Color(1.0, 0.85, 0.4)) -> void:
	var vivait := c.vivant()
	c.blesser(degats, joueur.global_position)
	_chiffre(c.global_position + Vector3.UP * 2.6, "-%d" % roundi(degats), couleur)
	if not c.vivant():
		joueur.message.emit("%s est mort. E : dépecer." % c.nom)
	comp.gagner(branche, degats * 0.5 + (10.0 if vivait and not c.vivant() else 0.0))


func _trait(visee: Creature, force: float, s: Dictionary) -> void:
	# Une boule de seve part de la main et file vers la cible ; avec le
	# givre elle la ralentit, avec la gerbe elle eclabousse ses voisines.
	if visee == null or not is_instance_valid(visee):
		return
	var t := Trait.new()
	t.visee = visee
	t.givre = s["ralentit"] > 0.0
	t.quand_touche = func() -> void:
		if is_instance_valid(visee) and visee.vivant():
			var degats := hasard.randf_range(18.0, 24.0) * force
			var voisines := _voisines(visee, s["zone"])
			_toucher(visee, degats, "Magie")
			for v: Creature in voisines:
				_toucher(v, degats * s["zone_part"], "Magie")
			if s["ralentit"] > 0.0 and visee.vivant():
				visee.ralentir(s["ralentit"])
				_chiffre(visee.global_position + Vector3.UP * 3.2, "Givre", Color(0.6, 0.85, 1.0))
	joueur.get_parent().add_child(t)
	t.global_position = joueur.global_position + Vector3.UP * 1.4 - joueur.global_basis.z * 0.6


func _chiffre(ou: Vector3, texte: String, couleur: Color) -> void:
	# Chiffre de degats qui monte et s'efface (comme dans Ryzom).
	var l := Label3D.new()
	l.text = texte
	l.modulate = couleur
	l.font_size = 64
	l.outline_size = 12
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	joueur.get_parent().add_child(l)
	l.global_position = ou
	var anim := l.create_tween()
	anim.tween_property(l, "global_position", ou + Vector3.UP * 1.2, 1.0)
	anim.parallel().tween_property(l, "modulate:a", 0.0, 1.0)
	anim.tween_callback(l.queue_free)


func _eclair(ou: Vector3, couleur: Color) -> void:
	var lum := OmniLight3D.new()
	lum.light_color = couleur
	lum.light_energy = 3.0
	lum.omni_range = 5.0
	joueur.get_parent().add_child(lum)
	lum.global_position = ou
	var anim := lum.create_tween()
	anim.tween_property(lum, "light_energy", 0.0, 0.6)
	anim.tween_callback(lum.queue_free)


# --- Recolte -----------------------------------------------------------

func _mort_proche() -> Creature:
	for c in faune.get_children():
		if c is Creature and not c.vivant() and not c.depece \
				and c.global_position.distance_to(joueur.global_position) < PORTEE_RECOLTE + 1.0:
			return c
	return null


func aide_recolte() -> String:
	# Pour l'aide en bas de l'ecran.
	if veine != null:
		return "E : arrêter l'extraction      5 : apaiser la veine"
	if _mort_proche() != null:
		return "E : dépecer"
	if flore.fleur_proche(joueur.global_position, PORTEE_RECOLTE) >= 0:
		return "E : cueillir la fleur de sève"
	var v = veine_visee()
	if v != null and v.global_position.distance_to(joueur.global_position) < PORTEE_FORAGE:
		return "E : extraire (%s)" % v.matiere
	return ""


func veine_visee():
	# Pour l'interface : la veine qu'on extrait, sinon la plus proche
	# a quelques pas.
	if veine != null:
		return veine
	return forage.veine_proche(joueur.global_position, 6.0) if forage != null else null


func _recolter() -> void:
	if veine != null:
		_arreter_forage("Tu arrêtes l'extraction.")
		return
	if occupe() or joueur.monte or joueur.nage:
		return
	var c := _mort_proche()
	if c != null:
		_face_a(c.global_position)
		occupe_pour = 1.6
		joueur.modele.action("agenouille", 1.6)
		dans = 1.5
		a_faire = func() -> void: _ranger(c.depecer())
		return
	var i: int = flore.fleur_proche(joueur.global_position, PORTEE_RECOLTE)
	if i >= 0:
		if joueur.concentration < COUT_CUEILLETTE:
			joueur.message.emit("Pas assez de concentration.")
			return
		joueur.concentration -= COUT_CUEILLETTE
		_face_a(flore.fleurs[i]["position"])
		occupe_pour = 1.3
		joueur.modele.action("agenouille", 1.3)
		dans = 1.2
		a_faire = func() -> void: _ranger(flore.cueillir(i))
		return
	var v = forage.veine_proche(joueur.global_position, PORTEE_FORAGE) if forage != null else null
	if v != null:
		_commencer_forage(v)


func _ranger(butin: Array, suite := "") -> void:
	var lignes: Array[String] = []
	for b: Array in butin:
		# [nom, nombre] ou [nom, nombre, qualite]
		var q: int = b[2] if b.size() > 2 else Sac.QUALITE_ORDINAIRE
		if sac.ajouter(b[0], b[1], q):
			lignes.append("+%d %s" % [b[1], b[0]] + (" (q%d)" % q if b.size() > 2 else ""))
		else:
			lignes.append("Sac plein !")
	if suite != "":
		lignes.append(suite)
	joueur.message.emit("   ".join(lignes))


# --- Forage : l'extraction ---------------------------------------------
# A genoux pres de la veine, un coup de pic toutes les 2 s. Chaque coup
# coute de la concentration (qui ne remonte pas pendant ce temps : voir
# joueur.gd) et fait monter la tension de la veine.

func _commencer_forage(v) -> void:
	if not _prendre("pic"):
		return
	if joueur.concentration < COUT_COUP:
		joueur.message.emit("Pas assez de concentration.")
		return
	veine = v
	prochain_coup = COUP_FORAGE
	_face_a(v.global_position)
	joueur.modele.garder("agenouille")
	joueur.message.emit("Extraction : %s." % v.matiere)


func _suivre_forage(delta: float) -> void:
	if veine == null:
		return
	if not is_instance_valid(veine) or veine.finie:
		_arreter_forage("La veine s'est refermée.")
		return
	# Se relever, partir ou sauter : l'extraction s'arrete.
	var bouge := Vector2(joueur.velocity.x, joueur.velocity.z).length() > 0.5
	if bouge or not joueur.is_on_floor() or joueur.nage or joueur.monte \
			or veine.global_position.distance_to(joueur.global_position) > PORTEE_FORAGE + 1.5:
		_arreter_forage("Extraction interrompue.")
		return
	joueur.modele.garder("agenouille")
	prochain_coup -= delta
	if prochain_coup > 0.0:
		return
	prochain_coup = COUP_FORAGE
	if joueur.concentration < COUT_COUP:
		_arreter_forage("Plus assez de concentration.")
		return
	joueur.concentration -= COUT_COUP
	var v = veine
	var n: int = v.coup(hasard, sac.calme() * comp.calme_forage())
	if n < 0:
		comp.gagner("Forage", 2.0)
		# La veine eclate au visage du foreur.
		veine = null
		joueur.modele.action_restante = 0.0
		var degats := hasard.randf_range(15.0, 25.0)
		_chiffre(joueur.global_position + Vector3.UP * 2.2, "-%d" % roundi(degats), Color(1.0, 0.35, 0.3))
		joueur.blesser(degats, "La veine éclate ! -%d vie" % roundi(degats))
		return
	# Les morceaux gardent la qualite de la veine, au plus le plafond du foreur.
	var q: int = mini(v.qualite, comp.qualite_max("Forage"))
	if v.finie:
		veine = null
		joueur.modele.action_restante = 0.0
		_ranger([[v.matiere, n, q]], "(veine vidée)")
	else:
		_ranger([[v.matiere, n, q]], "tension %d %%" % roundi(v.tension))
	comp.gagner("Forage", 3.0 * n + (8.0 if v.finie else 0.0))


func _arreter_forage(texte: String) -> void:
	veine = null
	joueur.modele.action_restante = 0.0
	if texte != "":
		joueur.message.emit(texte)


# --- Artisanat ---------------------------------------------------------

const COUT_FABRIQUER := 20.0            # concentration
const DUREE_FABRIQUER := 3.0            # secondes, a genoux


func fabriquer(i: int) -> void:
	var plan: Dictionary = Sac.PLANS[i]
	if occupe() or joueur.monte or joueur.nage:
		joueur.message.emit("Impossible maintenant.")
		return
	if not sac.peut_fabriquer(plan):
		joueur.message.emit("Il te manque des matières.")
		return
	var cout := COUT_FABRIQUER * comp.economie("Artisanat")
	if joueur.concentration < cout:
		joueur.message.emit("Pas assez de concentration.")
		return
	if veine != null:
		_arreter_forage("")
	joueur.concentration -= cout
	occupe_pour = DUREE_FABRIQUER
	joueur.modele.action("agenouille", DUREE_FABRIQUER)
	dans = DUREE_FABRIQUER - 0.1
	a_faire = func() -> void:
		var q: int = sac.fabriquer(plan, comp.qualite_max("Artisanat"))
		if q >= 0:
			var n: int = plan["nombre"]
			joueur.message.emit("Tu as fabriqué : %s%s, qualité %d." % [plan["nom"], " ×%d" % n if n > 1 else "", q])
			_eclair(joueur.global_position + Vector3.UP * 0.6, Color(1.0, 0.85, 0.5))
			var unites := 0
			for m: Array in plan["matieres"]:
				unites += m[1]
			comp.gagner("Artisanat", 6.0 * unites)
		else:
			joueur.message.emit("Sac plein : rien n'a été fabriqué.")


# Le trait de seve : une boule lumineuse qui suit sa cible.
class Trait extends Node3D:
	var visee: Node3D
	var quand_touche: Callable
	var vie := 3.0
	var givre := false                  # boule bleue de givre plutot que verte

	func _ready() -> void:
		var boule := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.15
		s.height = 0.3
		s.material = preload("res://materiaux/seve.tres")
		boule.mesh = s
		add_child(boule)
		if givre:
			var bleu := StandardMaterial3D.new()
			bleu.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bleu.albedo_color = Color(0.55, 0.8, 1.0)
			boule.material_overlay = bleu
		var lum := OmniLight3D.new()
		lum.light_color = Color(0.5, 0.75, 1.0) if givre else Color(0.4, 1.0, 0.6)
		lum.light_energy = 1.5
		lum.omni_range = 4.0
		add_child(lum)

	func _process(delta: float) -> void:
		vie -= delta
		if vie <= 0.0 or not is_instance_valid(visee):
			queue_free()
			return
		var but := visee.global_position + Vector3.UP * 1.3
		var v := but - global_position
		if v.length() < 0.5:
			quand_touche.call()
			queue_free()
			return
		global_position += v.normalized() * minf(22.0 * delta, v.length())

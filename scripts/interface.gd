extends CanvasLayer
# L'interface du jeu, dans l'esprit de Ryzom (dessin propre a la demo) :
#   en haut a gauche  : les 4 jauges du joueur (vie, endurance, seve,
#                       concentration) ;
#   en haut a droite  : la boussole (le haut = la ou l'on regarde, le point
#                       bleu = le dragon), le nom du lieu et l'heure ;
#   en haut au centre : la cible (nom, vie) ; dessous, pres d'une veine,
#                       le forage (matiere, reste, tension, temps) ;
#   en bas            : la barre d'actions (touches 1 a 8), les touches
#                       utiles a cet instant, et les messages ;
#   touche I          : le sac (inventaire) ; clic sur un objet : le
#                       prendre en main (arme, outil) ou l'utiliser
#                       (nourriture, potion) ;
#   touche K          : l'artisanat : les plans, les matieres qu'ils
#                       demandent (en vert si on les a), Fabriquer.
#   touche M          : la carte de l'ile (carte.gd).
#   touche G          : l'atelier des gestes : composer les actions de la
#                       barre avec des briques (gestes.gd).
# Tout est construit par le code, comme une page dont le JS fabriquerait le
# DOM ; les "StyleBoxFlat" jouent le role du CSS (fond, bordure, coins
# arrondis). La seve sert a la magie et a apaiser les veines ; la
# concentration a la recolte et au forage.

@export var joueur: CharacterBody3D
@export var terrain: Node3D
@export var ciel: Node              # pour l'heure (ciel.gd)
@export var saisons: Node           # pour la saison et le temps (saisons.gd)
@export var habitants: Habitants   # villageois : dialogue, commerce, missions (habitants.gd)

const FOND := Color(0.05, 0.08, 0.07, 0.62)
const BORD := Color(0.78, 0.68, 0.42, 0.75)
const TEXTE := Color(0.93, 0.9, 0.8)
# nom, couleur de la jauge
const JAUGES := [
	["Vie", Color(0.86, 0.22, 0.2)],
	["Endurance", Color(0.95, 0.74, 0.2)],
	["Sève", Color(0.36, 0.8, 0.42)],
	["Concentration", Color(0.25, 0.52, 0.95)],
]

var barres: Array[ProgressBar] = []
var boussole: Boussole
var lieu: Label
var aide: Label
var message: Label
var reste_message := 0.0      # secondes d'affichage restantes
var cadre_cible: PanelContainer
var nom_cible: Label
var vie_cible: ProgressBar
var cadre_forage: PanelContainer
var nom_veine: Label
var tension_veine: ProgressBar
var duree_veine: ProgressBar
var actions: Array[Dictionary] = []     # {texte, recharge} par action
var fenetre_sac: PanelContainer
var en_main: Label
var cases_sac: Array[Button] = []
var fenetre_art: PanelContainer
var boutons_plans: Array[Button] = []
var plan_choisi := 0
var titre_plan: Label
var texte_plan: Label
var lignes_plan: VBoxContainer
var bouton_fabriquer: Button
var qualite_plan: Label
var cout_plan: Label
var fenetre_comp: PanelContainer
var lignes_comp: Array[Dictionary] = []   # par branche : {niveau, barre, effet}
var fenetre_pnj: PanelContainer
var titre_pnj: Label
var replique_pnj: Label
var corps_pnj: VBoxContainer
var suivi: Label                          # la mission en cours, sous le lieu
var fenetre_carte: PanelContainer
var carte: Carte
var fenetre_gestes: PanelContainer
var boutons_cases: Array[Button] = []
var boutons_racines := {}                 # racine -> bouton
var briques_atelier: VBoxContainer
var nom_geste: Label
var points_geste: Label
var resume_geste: Label
var bouton_poser: Button
var brouillon := {}                       # le geste en cours de composition
var case_atelier := 0
const NOMS_JAUGES := {"vie": "vie", "seve": "sève", "concentration": "concentration"}


func _ready() -> void:
	# Jauges
	var cadre := PanelContainer.new()
	cadre.add_theme_stylebox_override("panel", _style(FOND, 8, 10))
	cadre.position = Vector2(16, 16)
	add_child(cadre)
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", 5)
	cadre.add_child(liste)
	for j: Array in JAUGES:
		var ligne := HBoxContainer.new()
		ligne.add_theme_constant_override("separation", 8)
		var nom := _texte(j[0], 14)
		nom.custom_minimum_size.x = 104
		ligne.add_child(nom)
		var barre := ProgressBar.new()
		barre.show_percentage = false
		barre.custom_minimum_size = Vector2(190, 12)
		barre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		barre.value = 100
		barre.add_theme_stylebox_override("background", _style(Color(0, 0, 0, 0.45), 4, 0))
		barre.add_theme_stylebox_override("fill", _style(j[1], 4, 0, false))
		ligne.add_child(barre)
		liste.add_child(ligne)
		barres.append(barre)

	# Boussole et lieu, en haut a droite
	boussole = Boussole.new()
	boussole.joueur = joueur
	boussole.custom_minimum_size = Vector2(110, 110)
	boussole.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	boussole.offset_left = -126
	boussole.offset_right = -16
	boussole.offset_top = 16
	boussole.offset_bottom = 126
	add_child(boussole)
	lieu = _texte("", 15)
	lieu.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lieu.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	lieu.offset_left = -316
	lieu.offset_right = -16
	lieu.offset_top = 130
	add_child(lieu)
	suivi = _texte("", 14)
	suivi.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	suivi.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	suivi.offset_left = -416
	suivi.offset_right = -16
	suivi.offset_top = 212
	suivi.add_theme_color_override("font_color", Color(0.95, 0.85, 0.5))
	add_child(suivi)

	# Aide des touches et messages, en bas au centre
	aide = _texte("", 15)
	aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aide.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	aide.offset_left = -400
	aide.offset_right = 400
	aide.offset_top = -44
	aide.offset_bottom = -20
	add_child(aide)
	message = _texte("", 18)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	message.offset_left = -400
	message.offset_right = 400
	message.offset_top = -90
	message.offset_bottom = -60
	add_child(message)
	joueur.message.connect(_afficher)
	_creer_cible()
	_creer_forage()
	_creer_actions()
	_creer_sac()
	_creer_artisanat()
	_creer_competences()
	_creer_dialogue()
	_creer_carte()
	_creer_atelier()


func _creer_cible() -> void:
	cadre_cible = PanelContainer.new()
	cadre_cible.add_theme_stylebox_override("panel", _style(FOND, 8, 8))
	cadre_cible.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	cadre_cible.offset_left = -130
	cadre_cible.offset_right = 130
	cadre_cible.offset_top = 16
	add_child(cadre_cible)
	var liste := VBoxContainer.new()
	cadre_cible.add_child(liste)
	nom_cible = _texte("", 15)
	nom_cible.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste.add_child(nom_cible)
	vie_cible = ProgressBar.new()
	vie_cible.show_percentage = false
	vie_cible.custom_minimum_size = Vector2(240, 10)
	vie_cible.add_theme_stylebox_override("background", _style(Color(0, 0, 0, 0.45), 4, 0))
	vie_cible.add_theme_stylebox_override("fill", _style(JAUGES[0][1], 4, 0, false))
	liste.add_child(vie_cible)
	cadre_cible.visible = false


func _creer_forage() -> void:
	# Comme la cible : un petit cadre sous elle, visible pres d'une veine.
	cadre_forage = PanelContainer.new()
	cadre_forage.add_theme_stylebox_override("panel", _style(FOND, 8, 8))
	cadre_forage.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	cadre_forage.offset_left = -130
	cadre_forage.offset_right = 130
	cadre_forage.offset_top = 82
	add_child(cadre_forage)
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", 4)
	cadre_forage.add_child(liste)
	nom_veine = _texte("", 15)
	nom_veine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste.add_child(nom_veine)
	tension_veine = _barre(liste, "Tension", Color(0.95, 0.5, 0.15), 10)
	duree_veine = _barre(liste, "Temps", Color(0.75, 0.72, 0.62), 5)
	cadre_forage.visible = false


func _barre(parent: Control, titre: String, couleur: Color, hauteur: int) -> ProgressBar:
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 8)
	var nom := _texte(titre, 12)
	nom.custom_minimum_size.x = 58
	ligne.add_child(nom)
	var barre := ProgressBar.new()
	barre.show_percentage = false
	barre.custom_minimum_size = Vector2(176, hauteur)
	barre.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	barre.add_theme_stylebox_override("background", _style(Color(0, 0, 0, 0.45), 3, 0))
	barre.add_theme_stylebox_override("fill", _style(couleur, 3, 0, false))
	ligne.add_child(barre)
	parent.add_child(ligne)
	return barre


func _creer_actions() -> void:
	# La barre d'actions : une case par geste (touches 1 a 8), avec son
	# nom et une jauge de recharge. Les gestes viennent de l'atelier (G).
	var barre := HBoxContainer.new()
	barre.add_theme_constant_override("separation", 5)
	barre.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	barre.offset_left = -470
	barre.offset_right = 470
	barre.offset_top = -150
	barre.offset_bottom = -100
	barre.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(barre)
	for i in Gestes.CASES:
		var case_ := PanelContainer.new()
		case_.add_theme_stylebox_override("panel", _style(FOND, 6, 6))
		case_.custom_minimum_size = Vector2(112, 0)
		var liste := VBoxContainer.new()
		case_.add_child(liste)
		var texte := _texte("", 13)
		texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		texte.custom_minimum_size.x = 100
		texte.clip_text = true
		texte.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		liste.add_child(texte)
		var recharge := ProgressBar.new()
		recharge.show_percentage = false
		recharge.custom_minimum_size = Vector2(110, 4)
		recharge.add_theme_stylebox_override("background", _style(Color(0, 0, 0, 0.3), 2, 0))
		recharge.add_theme_stylebox_override("fill", _style(BORD, 2, 0, false))
		liste.add_child(recharge)
		barre.add_child(case_)
		actions.append({"case": case_, "recharge": recharge, "texte": texte})
	joueur.combat.barre_changee.connect(_maj_barre)
	_maj_barre()


func _maj_barre() -> void:
	# Le nom de chaque geste dans sa case (le nom entier en bulle d'aide).
	for i in actions.size():
		var g = joueur.combat.barre[i]
		actions[i]["texte"].text = "%d  %s" % [i + 1, g["nom"] if g != null else "—"]
		actions[i]["case"].tooltip_text = g["nom"] if g != null else ""
		actions[i]["texte"].modulate.a = 1.0 if g != null else 0.5


func _creer_sac() -> void:
	fenetre_sac = PanelContainer.new()
	fenetre_sac.add_theme_stylebox_override("panel", _style(Color(0.05, 0.08, 0.07, 0.85), 10, 12))
	fenetre_sac.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	fenetre_sac.offset_left = -420
	fenetre_sac.offset_right = -24
	fenetre_sac.offset_top = -200
	fenetre_sac.offset_bottom = 200
	add_child(fenetre_sac)
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", 8)
	fenetre_sac.add_child(liste)
	var titre := _texte("Sac", 18)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste.add_child(titre)
	en_main = _texte("", 14)
	liste.add_child(en_main)
	var grille := GridContainer.new()
	grille.columns = 6
	grille.add_theme_constant_override("h_separation", 6)
	grille.add_theme_constant_override("v_separation", 6)
	liste.add_child(grille)
	for i in Sac.CASES:
		var b := Button.new()
		b.custom_minimum_size = Vector2(56, 56)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(_utiliser.bind(i))
		grille.add_child(b)
		cases_sac.append(b)
	var aide_sac := _texte("Clic : prendre en main ou utiliser    I : fermer    K : artisanat    P : compétences", 12)
	aide_sac.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste.add_child(aide_sac)
	fenetre_sac.visible = false
	joueur.sac.change.connect(_remplir_sac)
	_remplir_sac()


func _remplir_sac() -> void:
	var sac: Sac = joueur.sac
	en_main.text = "En main : " + ("%s (qualité %d)" % [sac.en_main, sac.en_main_qualite] if sac.en_main != "" else "rien") \
			+ ("\nPorté : %s (qualité %d)" % [sac.porte, sac.porte_qualite] if sac.porte != "" else "") \
			+ "\nCoquilles : %d" % sac.coquilles
	for i in Sac.CASES:
		var b := cases_sac[i]
		var c = sac.cases[i]
		if c == null:
			b.text = ""
			b.tooltip_text = ""
			b.add_theme_stylebox_override("normal", _style(Color(0, 0, 0, 0.35), 6, 0))
			b.add_theme_stylebox_override("hover", _style(Color(0, 0, 0, 0.35), 6, 0))
			continue
		var infos: Dictionary = Sac.OBJETS[c["nom"]]
		var fond: Color = infos["couleur"].darkened(0.55)
		if (c["nom"] == sac.en_main and c["qualite"] == sac.en_main_qualite) \
				or (c["nom"] == sac.porte and c["qualite"] == sac.porte_qualite):
			fond = infos["couleur"].darkened(0.2)
		b.text = infos["sigle"] + ("\n×%d" % c["nombre"] if c["nombre"] > 1 else "")
		b.tooltip_text = "%s — qualité %d\n%s" % [c["nom"], c["qualite"], infos["texte"]] + _effet_qualite(c)
		b.add_theme_stylebox_override("normal", _style(fond, 6, 0))
		b.add_theme_stylebox_override("hover", _style(fond.lightened(0.2), 6, 0))
		b.add_theme_stylebox_override("pressed", _style(fond.lightened(0.35), 6, 0))


func _utiliser(i: int) -> void:
	var sac: Sac = joueur.sac
	var c = sac.cases[i]
	if c == null:
		return
	var infos: Dictionary = Sac.OBJETS[c["nom"]]
	match infos["genre"]:
		"arme", "outil":
			var tenu: bool = sac.en_main == c["nom"] and sac.en_main_qualite == c["qualite"]
			sac.tenir("" if tenu else c["nom"], c["qualite"])
		"armure":
			var portee: bool = sac.porte == c["nom"] and sac.porte_qualite == c["qualite"]
			sac.porter("" if portee else c["nom"], c["qualite"])
			_afficher(("Tu ôtes : " if portee else "Tu portes : ") + c["nom"])
		"consommable":
			var effet: Array = infos["effet"]
			var points := Sac.effet_de(c["nom"], c["qualite"])
			joueur.set(effet[0], minf(100.0, joueur.get(effet[0]) + points))
			_afficher("%s : +%d %s" % [c["nom"], points, NOMS_JAUGES[effet[0]]])
			sac.retirer(i)
		_:
			_afficher(c["nom"] + " : rien à en faire pour l'instant.")


func _effet_qualite(c: Dictionary) -> String:
	# Ce que la qualite change pour cet objet (infobulle du sac).
	var infos: Dictionary = Sac.OBJETS[c["nom"]]
	var q: int = c["qualite"]
	if infos.has("effet"):
		return "\nÀ cette qualité : +%d %s." % [Sac.effet_de(c["nom"], q), NOMS_JAUGES[infos["effet"][0]]]
	if infos.has("force"):
		return "\nÀ cette qualité : +%d %%." % roundi((Sac.force_de(c["nom"], q) - 1.0) * 100.0)
	if infos.has("protection"):
		return "\nÀ cette qualité : -%d %% de dégâts." % roundi(Sac.protection_de(c["nom"], q) * 100.0)
	if infos.has("calme"):
		return "\nÀ cette qualité : les veines chauffent %d %% moins." % roundi((1.0 - Sac.calme_de(c["nom"], q)) * 100.0)
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_I:
			fenetre_sac.visible = not fenetre_sac.visible
		elif event.physical_keycode == KEY_K:
			fenetre_art.visible = not fenetre_art.visible
			_remplir_artisanat()
		elif event.physical_keycode == KEY_P:
			fenetre_comp.visible = not fenetre_comp.visible
			_remplir_competences()
		elif event.keycode == KEY_G:
			fenetre_gestes.visible = not fenetre_gestes.visible
			if fenetre_gestes.visible:
				_choisir_case(case_atelier)
		elif event.keycode == KEY_M:
			# keycode (la lettre) et non physical_keycode (l'emplacement) :
			# sur un AZERTY, l'emplacement du M du QWERTY est la virgule.
			fenetre_carte.visible = not fenetre_carte.visible
			if fenetre_carte.visible:
				carte.preparer()
		elif event.physical_keycode == KEY_ESCAPE and (fenetre_sac.visible or fenetre_art.visible \
				or fenetre_comp.visible or fenetre_pnj.visible or fenetre_carte.visible \
				or fenetre_gestes.visible):
			fenetre_gestes.visible = false
			fenetre_sac.visible = false
			fenetre_art.visible = false
			fenetre_comp.visible = false
			fenetre_carte.visible = false
			if habitants != null:
				habitants.fermer()
			get_viewport().set_input_as_handled()


func _creer_artisanat() -> void:
	# A gauche : la liste des plans ; a droite : le plan choisi, ses
	# matieres (en vert si le sac en a assez, en rouge sinon), Fabriquer.
	fenetre_art = PanelContainer.new()
	fenetre_art.add_theme_stylebox_override("panel", _style(Color(0.05, 0.08, 0.07, 0.85), 10, 12))
	fenetre_art.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	fenetre_art.offset_left = 24
	fenetre_art.offset_right = 520
	fenetre_art.offset_top = -170
	fenetre_art.offset_bottom = 170
	add_child(fenetre_art)
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", 8)
	fenetre_art.add_child(liste)
	var titre := _texte("Artisanat", 18)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste.add_child(titre)
	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", 12)
	corps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	liste.add_child(corps)
	var plans := VBoxContainer.new()
	plans.add_theme_constant_override("separation", 4)
	corps.add_child(plans)
	for i in Sac.PLANS.size():
		var b := Button.new()
		b.text = Sac.PLANS[i]["nom"]
		b.custom_minimum_size = Vector2(180, 32)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(func() -> void:
			plan_choisi = i
			_remplir_artisanat())
		plans.add_child(b)
		boutons_plans.append(b)
	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 6)
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corps.add_child(detail)
	titre_plan = _texte("", 16)
	detail.add_child(titre_plan)
	texte_plan = _texte("", 12)
	texte_plan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte_plan.custom_minimum_size.x = 260
	detail.add_child(texte_plan)
	lignes_plan = VBoxContainer.new()
	detail.add_child(lignes_plan)
	qualite_plan = _texte("", 13)
	detail.add_child(qualite_plan)
	cout_plan = _texte("", 12)
	cout_plan.modulate.a = 0.75
	detail.add_child(cout_plan)
	bouton_fabriquer = Button.new()
	bouton_fabriquer.text = "Fabriquer"
	bouton_fabriquer.focus_mode = Control.FOCUS_NONE
	bouton_fabriquer.add_theme_font_size_override("font_size", 15)
	bouton_fabriquer.pressed.connect(func() -> void: joueur.combat.fabriquer(plan_choisi))
	detail.add_child(bouton_fabriquer)
	var aide_art := _texte("K : fermer", 12)
	aide_art.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste.add_child(aide_art)
	fenetre_art.visible = false
	joueur.sac.change.connect(_remplir_artisanat)
	joueur.competences.change.connect(_remplir_artisanat)


func _remplir_artisanat() -> void:
	if not fenetre_art.visible:
		return
	var sac: Sac = joueur.sac
	for i in boutons_plans.size():
		var possible := sac.peut_fabriquer(Sac.PLANS[i])
		boutons_plans[i].modulate = Color(1, 1, 1, 1.0 if possible else 0.55)
		var fond := Color(0.3, 0.26, 0.15, 0.9) if i == plan_choisi else Color(0, 0, 0, 0.35)
		boutons_plans[i].add_theme_stylebox_override("normal", _style(fond, 5, 0))
		boutons_plans[i].add_theme_stylebox_override("hover", _style(fond.lightened(0.15), 5, 0))
	var plan: Dictionary = Sac.PLANS[plan_choisi]
	var n: int = plan["nombre"]
	titre_plan.text = plan["nom"] + (" ×%d" % n if n > 1 else "")
	titre_plan.add_theme_color_override("font_color", Sac.OBJETS[plan["nom"]]["couleur"].lightened(0.3))
	texte_plan.text = Sac.OBJETS[plan["nom"]]["texte"]
	for l in lignes_plan.get_children():
		l.queue_free()
	for m: Array in plan["matieres"]:
		var a := sac.compte(m[0])
		var l := _texte("%d / %d   %s" % [mini(a, m[1]), m[1], m[0]], 14)
		l.add_theme_color_override("font_color", Color(0.55, 0.95, 0.5) if a >= m[1] else Color(1.0, 0.45, 0.4))
		lignes_plan.add_child(l)
	bouton_fabriquer.disabled = not sac.peut_fabriquer(plan)
	var comp: Competences = joueur.competences
	var plafond := comp.qualite_max("Artisanat")
	var q := sac.qualite_prevue(plan, plafond)
	qualite_plan.text = ("Qualité obtenue : %d" % q if q >= 0 else "Qualité : moyenne des matières") \
			+ "   (au plus %d, Artisanat niveau %d)" % [plafond, comp.niveau("Artisanat")]
	cout_plan.text = "Coûte %d de concentration, %d s à genoux." \
			% [roundi(Combat.COUT_FABRIQUER * comp.economie("Artisanat")), Combat.DUREE_FABRIQUER]


# --- Competences (touche P) ----------------------------------------------

func _creer_competences() -> void:
	# Une ligne par branche : nom et niveau, barre d'experience, ce que le
	# niveau apporte.
	fenetre_comp = PanelContainer.new()
	fenetre_comp.add_theme_stylebox_override("panel", _style(Color(0.05, 0.08, 0.07, 0.85), 10, 12))
	fenetre_comp.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	fenetre_comp.offset_left = -230
	fenetre_comp.offset_right = 230
	fenetre_comp.offset_top = -170
	fenetre_comp.offset_bottom = 170
	add_child(fenetre_comp)
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", 10)
	fenetre_comp.add_child(liste)
	var titre := _texte("Compétences", 18)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste.add_child(titre)
	for b in Competences.BRANCHES:
		var bloc := VBoxContainer.new()
		bloc.add_theme_constant_override("separation", 3)
		liste.add_child(bloc)
		var haut := HBoxContainer.new()
		bloc.add_child(haut)
		var nom := _texte(b, 15)
		nom.add_theme_color_override("font_color", Competences.COULEURS[b].lightened(0.25))
		nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		haut.add_child(nom)
		var niveau := _texte("", 15)
		haut.add_child(niveau)
		var barre := _barre(bloc, "", Competences.COULEURS[b], 8)
		var effet := _texte("", 12)
		effet.modulate.a = 0.8
		bloc.add_child(effet)
		lignes_comp.append({"niveau": niveau, "barre": barre, "effet": effet})
	var aide_comp := _texte("On progresse en faisant : chaque action rapporte à sa compétence.    P : fermer", 12)
	aide_comp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste.add_child(aide_comp)
	fenetre_comp.visible = false
	joueur.competences.change.connect(_remplir_competences)


func _remplir_competences() -> void:
	if not fenetre_comp.visible:
		return
	var comp: Competences = joueur.competences
	for i in Competences.BRANCHES.size():
		var b: String = Competences.BRANCHES[i]
		var l: Dictionary = lignes_comp[i]
		var n := comp.niveau(b)
		l["niveau"].text = "niveau %d" % n
		l["barre"].max_value = comp.seuil(n)
		l["barre"].value = comp.xp[b] if n < Competences.NIVEAU_MAX else comp.seuil(n)
		l["effet"].text = comp.texte(b)


# --- Dialogue avec un villageois (habitants.gd) ---------------------------

func _creer_dialogue() -> void:
	# Le nom, ce qu'il dit, puis selon son metier : deux listes (ce qu'il
	# vend, ce que tu peux lui vendre) ou la mission en cours.
	fenetre_pnj = PanelContainer.new()
	fenetre_pnj.add_theme_stylebox_override("panel", _style(Color(0.05, 0.08, 0.07, 0.88), 10, 14))
	fenetre_pnj.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	fenetre_pnj.offset_left = -330
	fenetre_pnj.offset_right = 330
	# Entre les jauges (en haut a gauche) et la barre d'actions (en bas).
	fenetre_pnj.offset_top = -228
	fenetre_pnj.offset_bottom = 186
	add_child(fenetre_pnj)
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", 10)
	fenetre_pnj.add_child(liste)
	titre_pnj = _texte("", 19)
	titre_pnj.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titre_pnj.add_theme_color_override("font_color", Color(0.95, 0.85, 0.5))
	liste.add_child(titre_pnj)
	replique_pnj = _texte("", 15)
	replique_pnj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	replique_pnj.custom_minimum_size.x = 620
	liste.add_child(replique_pnj)
	corps_pnj = VBoxContainer.new()
	corps_pnj.add_theme_constant_override("separation", 8)
	corps_pnj.size_flags_vertical = Control.SIZE_EXPAND_FILL
	liste.add_child(corps_pnj)
	fenetre_pnj.visible = false
	if habitants == null:
		return
	habitants.ouvre.connect(func(_k: int) -> void:
		fenetre_pnj.visible = true
		_remplir_dialogue())
	habitants.ferme.connect(func() -> void: fenetre_pnj.visible = false)
	# En differe : un clic sur un bouton de la liste la fait redessiner, et
	# on ne retire pas un bouton pendant qu'il traite son propre clic.
	habitants.change.connect(_remplir_dialogue, CONNECT_DEFERRED)
	joueur.sac.change.connect(_remplir_dialogue, CONNECT_DEFERRED)


func _creer_carte() -> void:
	# En haut au centre, entre les jauges et la boussole, au-dessus de la
	# barre d'actions.
	fenetre_carte = PanelContainer.new()
	fenetre_carte.add_theme_stylebox_override("panel", _style(Color(0.05, 0.08, 0.07, 0.9), 10, 10))
	fenetre_carte.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	fenetre_carte.offset_left = -Carte.COTE / 2.0 - 10.0
	fenetre_carte.offset_right = Carte.COTE / 2.0 + 10.0
	fenetre_carte.offset_top = 16
	fenetre_carte.offset_bottom = 16 + Carte.COTE + 20.0
	add_child(fenetre_carte)
	carte = Carte.new()
	carte.monde = joueur.get_parent()
	carte.joueur = joueur
	carte.habitants = habitants
	fenetre_carte.add_child(carte)
	fenetre_carte.visible = false


func _remplir_dialogue() -> void:
	if not fenetre_pnj.visible or habitants.parle_a < 0:
		return
	var p: Dictionary = Habitants.PNJ[habitants.parle_a]
	titre_pnj.text = "%s, %s" % [p["nom"], p["metier"]]
	for e in corps_pnj.get_children():
		corps_pnj.remove_child(e)
		e.queue_free()
	if p["metier"] == "marchand":
		_remplir_marchand(p)
	else:
		_remplir_chef()


func _remplir_marchand(p: Dictionary) -> void:
	replique_pnj.text = p["salut"]
	var sac: Sac = joueur.sac
	var bourse := _texte("Tes coquilles : %d" % sac.coquilles, 15)
	bourse.add_theme_color_override("font_color", Color(0.95, 0.85, 0.5))
	corps_pnj.add_child(bourse)
	var colonnes := HBoxContainer.new()
	colonnes.add_theme_constant_override("separation", 14)
	colonnes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	corps_pnj.add_child(colonnes)
	var achats := _colonne(colonnes, "%s vend (qualité %d)" % [p["nom"], Sac.QUALITE_ORDINAIRE])
	for k in Habitants.VENTE.size():
		var v: Array = Habitants.VENTE[k]
		var b := _bouton_ligne("%s — %d c" % [v[0], v[1]], Sac.OBJETS[v[0]]["couleur"])
		b.tooltip_text = Sac.OBJETS[v[0]]["texte"]
		b.disabled = sac.coquilles < v[1]
		b.pressed.connect(habitants.acheter.bind(k))
		achats.add_child(b)
	var ventes := _colonne(colonnes, "Tu vends (clic : un à la fois)")
	for i in Sac.CASES:
		var c = sac.cases[i]
		if c == null:
			continue
		var n: int = c["nombre"]
		var b := _bouton_ligne("%s%s q%d — %d c" % [c["nom"], " ×%d" % n if n > 1 else "", c["qualite"],
				Sac.prix_de(c["nom"], c["qualite"])], Sac.OBJETS[c["nom"]]["couleur"])
		if (c["nom"] == sac.en_main and c["qualite"] == sac.en_main_qualite) \
				or (c["nom"] == sac.porte and c["qualite"] == sac.porte_qualite):
			b.tooltip_text = "En main ou porté : le vendre te le retire."
		b.pressed.connect(habitants.vendre.bind(i))
		ventes.add_child(b)


func _remplir_chef() -> void:
	var m: Dictionary = habitants.mission()
	var a: int = joueur.sac.compte(m["objet"])
	var assez: bool = a >= m["nombre"]
	if not habitants.acceptee:
		replique_pnj.text = m["texte"]
	elif assez:
		replique_pnj.text = "Tu les as ! Donne-les-moi, le village s'en souviendra."
	else:
		replique_pnj.text = "Il m'en faut encore. Reviens quand tu les auras."
	var titre := _texte(m["titre"], 17)
	titre.add_theme_color_override("font_color", Color(0.95, 0.85, 0.5))
	corps_pnj.add_child(titre)
	var objectif := _texte("Rapporter : %d / %d  %s" % [mini(a, m["nombre"]), m["nombre"], m["objet"]], 15)
	if habitants.acceptee:
		objectif.add_theme_color_override("font_color", Color(0.55, 0.95, 0.5) if assez else Color(1.0, 0.45, 0.4))
	corps_pnj.add_child(objectif)
	corps_pnj.add_child(_texte("Récompense : %d coquilles, +%d xp %s" % [m["coquilles"], m["xp"], m["branche"]], 14))
	var bouton := Button.new()
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.add_theme_font_size_override("font_size", 15)
	bouton.custom_minimum_size = Vector2(200, 36)
	bouton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if not habitants.acceptee:
		bouton.text = "Accepter la mission"
		bouton.pressed.connect(habitants.accepter)
	else:
		bouton.text = "Rendre la mission"
		bouton.disabled = not assez
		bouton.pressed.connect(habitants.rendre)
	corps_pnj.add_child(bouton)
	if habitants.accomplies > 0:
		var faites := _texte("Missions accomplies : %d" % habitants.accomplies, 12)
		faites.modulate.a = 0.75
		corps_pnj.add_child(faites)


func _colonne(parent: Control, titre: String) -> VBoxContainer:
	# Un titre et une liste qui defile (comme un <div> en overflow: auto).
	var colonne := VBoxContainer.new()
	colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	colonne.add_theme_constant_override("separation", 6)
	parent.add_child(colonne)
	colonne.add_child(_texte(titre, 14))
	var defile := ScrollContainer.new()
	defile.custom_minimum_size = Vector2(300, 236)
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	colonne.add_child(defile)
	var lignes := VBoxContainer.new()
	lignes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lignes.add_theme_constant_override("separation", 3)
	defile.add_child(lignes)
	return lignes


func _bouton_ligne(texte: String, couleur: Color) -> Button:
	var b := Button.new()
	b.text = texte
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_stylebox_override("normal", _style(couleur.darkened(0.7), 5, 4, false))
	b.add_theme_stylebox_override("hover", _style(couleur.darkened(0.5), 5, 4, false))
	b.add_theme_stylebox_override("pressed", _style(couleur.darkened(0.35), 5, 4, false))
	b.add_theme_stylebox_override("disabled", _style(Color(0, 0, 0, 0.3), 5, 4, false))
	return b


func _style(couleur: Color, coins: int, marge: int, bordure := true) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = couleur
	s.set_corner_radius_all(coins)
	s.set_content_margin_all(marge)
	if bordure and marge > 0:
		s.border_color = BORD
		s.set_border_width_all(1)
	return s


func _texte(contenu: String, taille: int) -> Label:
	var l := Label.new()
	l.text = contenu
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", TEXTE)
	# Ombre portee : lisible sur le ciel comme sur l'herbe.
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


func _afficher(texte: String) -> void:
	message.text = texte
	reste_message = clampf(1.5 + texte.length() / 25.0, 3.0, 6.0)   # le temps de le lire


func _process(delta: float) -> void:
	barres[0].value = joueur.vie
	barres[1].value = joueur.endurance
	barres[2].value = joueur.seve
	barres[3].value = joueur.concentration
	# La cible
	var c = joueur.combat.cible
	cadre_cible.visible = c != null and is_instance_valid(c)
	if cadre_cible.visible:
		nom_cible.text = c.nom + ("" if c.vivant() else " (mort)")
		# Comme dans Ryzom : le nom d'une bete agressive est en rouge.
		nom_cible.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4) if c.agressif and c.vivant() else TEXTE)
		vie_cible.value = c.vie / c.vie_max * 100.0
	# La veine pres de soi (ou celle qu'on extrait)
	var v = joueur.combat.veine_visee()
	cadre_forage.visible = v != null and is_instance_valid(v) and not v.finie
	if cadre_forage.visible:
		nom_veine.text = "%s%s — reste %d" % [v.matiere, " (riche)" if v.riche else "", v.reste]
		tension_veine.value = v.tension
		duree_veine.value = v.duree / v.duree_totale * 100.0
		# Au-dela de 70 %, la tension clignote : il est temps d'apaiser.
		tension_veine.modulate.a = 0.45 + 0.55 * absf(sin(Time.get_ticks_msec() * 0.008)) if v.tension > 70.0 else 1.0
	# La barre d'actions : jauge de recharge, case grisee si indisponible.
	for i in actions.size():
		var reste: float = joueur.combat.reste_recharge(i)
		actions[i]["recharge"].value = 100.0 * (1.0 - reste)
		actions[i]["case"].modulate.a = 0.55 if reste > 0.0 else 1.0
	# A bout de souffle : la jauge d'endurance clignote jusqu'au quart.
	barres[1].modulate.a = 0.45 + 0.55 * absf(sin(Time.get_ticks_msec() * 0.006)) if joueur.essouffle else 1.0
	boussole.queue_redraw()
	lieu.text = _lieu(joueur.global_position) + ("\n" + ciel.texte_heure() if ciel != null else "") \
			+ ("\n" + saisons.texte() if saisons != null else "")
	suivi.text = habitants.suivi() if habitants != null else ""
	aide.text = _aide()
	reste_message -= delta
	message.modulate.a = clampf(reste_message, 0.0, 1.0)     # fondu sur la derniere seconde


func _lieu(p: Vector3) -> String:
	# Le nom du lieu, d'apres la carte de l'ile (voir terrain.gd et
	# village.gd) : un joueur se repere par les noms, pas par des
	# coordonnees.
	var plat := Vector2(p.x, p.z)
	var lagon: Vector2 = terrain.centre_lagon
	var vers_lagon := plat - lagon
	var angle := rad_to_deg(atan2(vers_lagon.y, vers_lagon.x))
	if plat.length() > terrain.rayon_ile + 15.0:
		return "Haute mer"
	if vers_lagon.length() < 50.0 and angle > -65.0 and angle < 55.0 and vers_lagon.length() > 18.0:
		return "Village des Pilotis"
	if vers_lagon.length() < terrain.rayon_bord:
		return "Lagon des Pilotis"
	if plat.length() > terrain.rayon_ile - 5.0:
		return "Grève"
	if p.z > 30.0:
		return "Collines du Sud"
	return "Plateau des Parasols"


func _aide() -> String:
	var o: Oiseau = joueur.oiseau
	if joueur.monte:
		if not joueur.vol:
			return "Espace : décoller      F : descendre"
		if joueur._sol_proche():
			return "Espace : se poser"
		return "Clic droit + souris : monter ou descendre      Maj : vite"
	if joueur.nage:
		return "Espace : remonter      C : plonger      Maj : nager vite"
	# Les villageois d'abord : pres d'eux, E sert a leur parler.
	var parole: String = habitants.aide() if habitants != null else ""
	if parole != "":
		return parole
	var recolte: String = joueur.combat.aide_recolte()
	if recolte != "":
		return recolte
	if o != null and o.est_pose() and joueur.global_position.distance_to(o.global_position) < joueur.distance_monter:
		return "F : monter sur le dragon"
	if o == null or o.etat == Oiseau.Etat.ABSENT:
		return "F : siffler le dragon"
	return ""


# --- Atelier des gestes (touche G, gestes.gd) ---------------------------
# A gauche : les 8 cases de la barre ; au milieu : la racine du geste ; a
# droite : les briques possibles pour cette racine (dorees : effets qui
# coutent des points ; bleues : credits qui en rendent). En bas : les
# points, ce que fait le geste, et Poser sur la case.

func _creer_atelier() -> void:
	fenetre_gestes = PanelContainer.new()
	fenetre_gestes.add_theme_stylebox_override("panel", _style(Color(0.05, 0.08, 0.07, 0.88), 10, 12))
	fenetre_gestes.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	fenetre_gestes.offset_left = -430
	fenetre_gestes.offset_right = 430
	fenetre_gestes.offset_top = -280
	fenetre_gestes.offset_bottom = 120
	add_child(fenetre_gestes)
	var liste := VBoxContainer.new()
	liste.add_theme_constant_override("separation", 8)
	fenetre_gestes.add_child(liste)
	var titre := _texte("Atelier des gestes", 18)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	liste.add_child(titre)
	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", 14)
	liste.add_child(corps)

	var cases := VBoxContainer.new()
	cases.add_theme_constant_override("separation", 3)
	corps.add_child(cases)
	cases.add_child(_texte("Barre", 14))
	for i in Gestes.CASES:
		var b := _bouton_ligne("", BORD)
		b.custom_minimum_size = Vector2(190, 28)
		b.clip_text = true
		b.pressed.connect(func() -> void: _choisir_case(i))
		cases.add_child(b)
		boutons_cases.append(b)

	var racines := VBoxContainer.new()
	racines.add_theme_constant_override("separation", 3)
	corps.add_child(racines)
	racines.add_child(_texte("Racine", 14))
	for r: String in Gestes.TOUTES:
		var b := _bouton_ligne(Gestes.RACINES[r]["nom"], Competences.COULEURS[Gestes.RACINES[r]["branche"]])
		b.custom_minimum_size = Vector2(150, 28)
		b.pressed.connect(func() -> void:
			brouillon = Gestes.nouveau(r)
			_remplir_atelier())
		racines.add_child(b)
		boutons_racines[r] = b
	var vider := _bouton_ligne("Vider la case", Color(0.5, 0.5, 0.5))
	vider.custom_minimum_size = Vector2(150, 28)
	vider.pressed.connect(func() -> void:
		joueur.combat.poser(case_atelier, null)
		_choisir_case(case_atelier))
	racines.add_child(vider)

	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 3)
	colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corps.add_child(colonne)
	colonne.add_child(_texte("Briques", 14))
	briques_atelier = VBoxContainer.new()
	briques_atelier.add_theme_constant_override("separation", 2)
	colonne.add_child(briques_atelier)

	# Une seule ligne pour le nom et les points (les briques choisies se
	# voient deja en clair dans la colonne) : la fenetre reste au-dessus de
	# la barre d'actions.
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 18)
	liste.add_child(ligne)
	nom_geste = _texte("", 16)
	ligne.add_child(nom_geste)
	points_geste = _texte("", 14)
	points_geste.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ligne.add_child(points_geste)
	resume_geste = _texte("", 13)
	resume_geste.modulate.a = 0.8
	liste.add_child(resume_geste)
	var bas := HBoxContainer.new()
	bas.add_theme_constant_override("separation", 12)
	liste.add_child(bas)
	bouton_poser = Button.new()
	bouton_poser.focus_mode = Control.FOCUS_NONE
	bouton_poser.add_theme_font_size_override("font_size", 15)
	bouton_poser.pressed.connect(func() -> void:
		joueur.combat.poser(case_atelier, brouillon)
		joueur.message.emit("« %s » posé sur la touche %d." % [brouillon["nom"], case_atelier + 1])
		_remplir_atelier())
	bas.add_child(bouton_poser)
	var aide_g := _texte("Capacité : 2 points, +1 tous les 4 niveaux.   La recharge appartient à la racine.   G ou Échap : fermer", 12)
	aide_g.modulate.a = 0.7
	aide_g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bas.add_child(aide_g)
	fenetre_gestes.visible = false
	joueur.competences.change.connect(_remplir_atelier)
	joueur.combat.barre_changee.connect(_remplir_atelier)
	_choisir_case(0)


func _choisir_case(i: int) -> void:
	# Le brouillon part du geste de la case (une copie : rien ne change sur
	# la barre avant "Poser").
	case_atelier = i
	var g = joueur.combat.barre[i]
	brouillon = g.duplicate(true) if g != null else Gestes.nouveau("frappe")
	_remplir_atelier()


func _basculer_brique(b: String) -> void:
	if b in brouillon["briques"]:
		brouillon["briques"].erase(b)
	else:
		brouillon["briques"].append(b)
	brouillon["nom"] = Gestes.nom_propose(brouillon)
	_remplir_atelier()


func _remplir_atelier() -> void:
	if fenetre_gestes == null or not fenetre_gestes.visible:
		return
	var comp: Competences = joueur.competences
	var barre: Array = joueur.combat.barre
	for i in boutons_cases.size():
		var g = barre[i]
		boutons_cases[i].text = "%d   %s" % [i + 1, g["nom"] if g != null else "—"]
		var fond := Color(0.3, 0.26, 0.15, 0.95) if i == case_atelier else Color(0, 0, 0, 0.35)
		boutons_cases[i].add_theme_stylebox_override("normal", _style(fond, 5, 4, false))
	var racine: String = brouillon["racine"]
	var branche: String = Gestes.RACINES[racine]["branche"]
	var niveau := comp.niveau(branche)
	for r: String in boutons_racines:
		boutons_racines[r].modulate = Color(1, 1, 1, 1.0 if r == racine else 0.6)
	for l in briques_atelier.get_children():
		l.queue_free()
	for b: String in Gestes.ORDRE:
		var d: Dictionary = Gestes.BRIQUES[b]
		if not racine in d["racines"]:
			continue
		var pris: bool = b in brouillon["briques"]
		var raison := Gestes.possible(brouillon, b, niveau)
		var effet: bool = d["points"] > 0
		var signe := "+" if effet else "-"
		var bouton := _bouton_ligne("%s%s   %s%d   %s" % ["• " if pris else "", d["nom"], signe, absi(d["points"]),
				d["texte"] if raison == "" else raison],
				Color(0.95, 0.75, 0.3) if effet else Color(0.4, 0.65, 1.0))
		bouton.custom_minimum_size = Vector2(380, 24)
		if pris:
			bouton.add_theme_stylebox_override("normal", _style((Color(0.95, 0.75, 0.3) if effet
					else Color(0.4, 0.65, 1.0)).darkened(0.35), 5, 4, false))
		bouton.disabled = raison != "" and not pris
		bouton.pressed.connect(_basculer_brique.bind(b))
		briques_atelier.add_child(bouton)
	var total := Gestes.points(brouillon)
	var capacite := Gestes.capacite(niveau)
	nom_geste.text = "Case %d : %s" % [case_atelier + 1, brouillon["nom"]]
	points_geste.text = "Points : %d / %d   (%s niveau %d)" % [total, capacite, branche, niveau]
	points_geste.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4) if total > capacite else Color(0.6, 0.95, 0.55))
	resume_geste.text = Gestes.resume(Gestes.calculer(brouillon, comp))
	var refus := Gestes.valide(brouillon, niveau)
	bouton_poser.disabled = refus != ""
	bouton_poser.text = "Poser sur la touche %d" % (case_atelier + 1) if refus == "" else "Impossible : " + refus


# La boussole : un disque dessine a la main (comme un <canvas>). Le haut
# du disque est toujours la direction du regard ; les lettres tournent.
class Boussole extends Control:
	var joueur: Node3D
	const POINTS := [["N", Vector3(0, 0, -1)], ["E", Vector3(1, 0, 0)],
			["S", Vector3(0, 0, 1)], ["O", Vector3(-1, 0, 0)]]

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 2.0
		draw_circle(c, r, Color(0.05, 0.08, 0.07, 0.62))
		draw_arc(c, r, 0.0, TAU, 64, Color(0.78, 0.68, 0.42, 0.85), 2.0, true)
		# Ce que voit le joueur, vu de dessus : on ramene chaque direction
		# du monde dans le repere de la camera (inverse de sa rotation ; le
		# pivot de la camera tourne seul au clic gauche, voir joueur.gd).
		var vers_lui: Basis = joueur.pivot.global_basis.inverse()
		for k in 8:
			var d: Vector3 = vers_lui * Vector3(sin(k * PI / 4.0), 0, -cos(k * PI / 4.0))
			var e := Vector2(d.x, d.z)
			draw_line(c + e * (r - 3.0), c + e * (r - (9.0 if k % 2 == 0 else 6.0)),
					Color(0.78, 0.68, 0.42, 0.8), 1.5, true)
		var police := get_theme_default_font()
		for p: Array in POINTS:
			var d: Vector3 = vers_lui * p[1]
			var pos := c + Vector2(d.x, d.z) * (r - 20.0)
			var taille := police.get_string_size(p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
			var couleur := Color(0.95, 0.4, 0.3) if p[0] == "N" else Color(0.93, 0.9, 0.8)
			draw_string(police, pos + Vector2(-taille.x / 2.0, police.get_ascent(16) / 2.0 - 2.0),
					p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, couleur)
		# Le dragon : un point bleu sur le bord, dans sa direction.
		var o: Node3D = joueur.oiseau
		if o != null and o.visible and not joueur.monte:
			var v := vers_lui * (o.global_position - joueur.global_position)
			var e := Vector2(v.x, v.z)
			if e.length() > 1.0:
				draw_circle(c + e.normalized() * (r - 3.0), 4.0, Color(0.4, 0.75, 1.0))
		# Repere fixe en haut : la direction du regard.
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r - 2.0),
				c + Vector2(-6, -r + 8.0), c + Vector2(6, -r + 8.0)]), Color(0.95, 0.85, 0.5))

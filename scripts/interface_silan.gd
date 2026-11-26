extends CanvasLayer
# Interface de verification jouable ; le sac et le combat restent ceux
# du prototype en attendant leur adaptation aux donnees Ryzom.
var joueur: CharacterBody3D
var jauges: Label
var aide: Label
var message: Label
var sac: PanelContainer
var contenu: VBoxContainer
var duree_message := 0.0

func _ready() -> void:
	var marge := MarginContainer.new()
	marge.position = Vector2(16,16)
	add_child(marge)
	var colonne := VBoxContainer.new()
	marge.add_child(colonne)
	jauges = Label.new()
	jauges.add_theme_font_size_override("font_size", 20)
	colonne.add_child(jauges)
	aide = Label.new()
	aide.text = "Silan — carte native, systèmes de jeu en cours de portage\nZQSD / flèches : petit trot · Verr. Maj : marche / petit trot · Maj : courir · Espace : sauter\nClic droit : regarder · I : inventaire · F : appeler / monter le dragon\nSur le dragon : Espace décoller / atterrir · F descendre au sol\n4 : prospecter (prototype) · E : extraire · 5 : apaiser · 3 : soin\nF2 : vue aérienne / personnage · R en vue aérienne : camp · F3 : performances\nF6 : reflets du décor et du zoraï · F7 : éclairage · F8 : textures d’origine / HD créatives\nF9 : sol détaillé / simplifié · F10 : masquer / afficher les animaux du village"
	colonne.add_child(aide)
	aide.text += "\nClic sur un animal / Tab : cibler · Maj + Tab : précédent · Échap : quitter"
	aide.text += "\nF5 : sauvegarder position, sac et compétences · Maj + F5 : reprendre"
	aide.text += "\nF11 : personnage zoraï / prototype · H : masquer / afficher cette aide"
	message = Label.new()
	message.add_theme_color_override("font_color", Color(1,0.85,0.3))
	colonne.add_child(message)
	joueur.message.connect(_message)
	sac = PanelContainer.new()
	sac.position = Vector2(20,240)
	sac.custom_minimum_size = Vector2(430,100)
	sac.visible = false
	add_child(sac)
	contenu = VBoxContainer.new()
	sac.add_child(contenu)
	joueur.sac.change.connect(_inventaire)
	_inventaire()

func _process(delta: float) -> void:
	var p := joueur.global_position
	jauges.text = "Vie %.0f   Endurance %.0f   Sève %.0f   Concentration %.0f\nPosition : %.0f, %.0f, %.0f" % [
			joueur.vie, joueur.endurance, joueur.seve, joueur.concentration, p.x, p.y, p.z]
	var apparence = joueur.get_node_or_null("ApparenceZorai")
	if apparence != null:
		jauges.text += "\nAvatar : " + apparence.statut
	duree_message -= delta
	if duree_message <= 0:
		message.text = ""

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_H:
			aide.visible = not aide.visible
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_I:
			sac.visible = not sac.visible
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_ESCAPE:
			sac.hide()

func _message(texte: String) -> void:
	message.text = texte
	duree_message = 6.0

func _inventaire() -> void:
	for enfant in contenu.get_children():
		contenu.remove_child(enfant)
		enfant.queue_free()
	var titre := Label.new()
	titre.text = "Inventaire du prototype — cliquer pour équiper ou utiliser"
	contenu.add_child(titre)
	var ranger := Button.new()
	ranger.name = "RangerArme"
	ranger.text = "Ranger l'arme · mains nues"
	ranger.disabled = joueur.sac.en_main.is_empty()
	ranger.pressed.connect(func(): joueur.sac.tenir(""))
	contenu.add_child(ranger)
	for i in joueur.sac.cases.size():
		var objet = joueur.sac.cases[i]
		if objet == null:
			continue
		var bouton := Button.new()
		bouton.text = "%s × %d · qualité %d%s" % [objet.nom, objet.nombre, objet.qualite,
				" (en main)" if joueur.sac.en_main == objet.nom else ""]
		bouton.pressed.connect(_utiliser.bind(i))
		contenu.add_child(bouton)

func _utiliser(i: int) -> void:
	var objet: Dictionary = joueur.sac.cases[i]
	var definition: Dictionary = Sac.OBJETS[objet.nom]
	if definition.has("arme"):
		joueur.sac.tenir(objet.nom, objet.qualite)
	elif definition.has("effet"):
		var effet: Array = definition.effet
		joueur.set(effet[0], minf(100.0, joueur.get(effet[0]) + effet[1]))
		joueur.sac.retirer(i)

extends Node3D
# Inspection d'un asset natif ; aucune population de Silan n'est inventee.
const MODELE := "res://modeles/silan/creatures/chdfa1/chdfa1.gltf"
const ANIMATIONS: Array[StringName] = [&"repos", &"marche", &"course"]
const COMPLEMENTS := preload("res://scripts/animations_yubo_silan.gd")
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
var reflets := REFLETS.new()
@export var modele := MODELE
@export var titre := "Yubo"
@export var complements_yubo := true
@export var apercu_saut_complet := false
@export_file("*.json") var fiche_inspection := ""
@export_multiline var remarque := "Inspection isolée, hors de la carte de Silan."
var animations_disponibles: Array[StringName] = ANIMATIONS.duplicate()
var complements := COMPLEMENTS.new()
var lecteur: AnimationPlayer
var indice := 0
var pause := false
var rehaussements: Dictionary = {}
var retour_saut := false
var saut_termine := false


func _ready() -> void:
	var scene := load(modele) as PackedScene
	if scene == null:
		$Aide/Texte.text = "Modèle de créature absent."
		return
	var creature := scene.instantiate()
	$IleDepart.add_child(creature)
	lecteur = creature.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if lecteur == null:
		$Aide/Texte.text = "Animations absentes du modèle."
		return
	if apercu_saut_complet:
		lecteur.animation_finished.connect(_animation_terminee)
	for nom in ANIMATIONS:
		if not lecteur.has_animation(nom):
			$Aide/Texte.text = "Animation absente : " + nom
			return
		lecteur.get_animation(nom).loop_mode = Animation.LOOP_LINEAR
	if complements_yubo and complements.charger(lecteur):
		for nom: String in complements.definitions:
			animations_disponibles.append(StringName("natif/"+nom))
	elif complements_yubo:
		push_warning(complements.erreur)
	if not fiche_inspection.is_empty():
		var fiche = JSON.parse_string(FileAccess.get_file_as_string(fiche_inspection))
		if fiche is Dictionary and fiche.get("inspection") is Dictionary:
			$IleDepart.position.y = float(fiche.inspection.rehaussement)
			rehaussements = fiche.inspection.get("rehaussements", {})
			for nom: String in fiche.get("animations", {}):
				if not animations_disponibles.has(StringName(nom)) and lecteur.has_animation(nom):
					animations_disponibles.append(StringName(nom))
				lecteur.get_animation(nom).loop_mode = Animation.LOOP_LINEAR if fiche.animations[nom].get("boucle", true) else Animation.LOOP_NONE
			if fiche.has("reflets"):
				reflets.manifeste = fiche_inspection
				reflets.configuration = fiche.reflets
				reflets.appliquer(creature, modele)
	$Vue.cadrer($IleDepart)
	afficher(0)


func afficher(numero: int) -> void:
	if lecteur == null:
		return
	indice = posmod(numero, animations_disponibles.size())
	if rehaussements.has(str(animations_disponibles[indice])):
		$IleDepart.position.y = float(rehaussements[str(animations_disponibles[indice])])
	pause = false
	retour_saut = false
	saut_termine = false
	lecteur.play(animations_disponibles[indice])
	lecteur.seek(0.0, true)
	lecteur.advance(0)
	_aide()


func _animation_terminee(nom: StringName) -> void:
	if nom != &"saut" or animations_disponibles[indice] != &"saut":
		return
	# Le clip natif s'arrete jambes repliees : l'adaptation jouable revient
	# aussi vers la pose de depart. L'inspection doit montrer les deux sens.
	if not retour_saut:
		retour_saut = true
		lecteur.play_backwards(&"saut")
	else:
		saut_termine = true
		retour_saut = false
		lecteur.play(&"saut")
		lecteur.seek(0.0, true)
		lecteur.pause()
	_aide()


func _aide() -> void:
	$Aide/Texte.text = ("%s · %d / %d\nAnimation : %s%s\n\n" % [titre, indice+1, animations_disponibles.size(),
			animations_disponibles[indice], " (pause)" if pause else ""]
			+ "1 : repos · 2 : marche · 3 : course\n"
			+ "Flèches : parcourir tous les clips natifs · Espace : pause / reprendre\n"
			+ "Clic + souris : tourner · Molette : zoom · R : recadrer\n"
			+ remarque+"\n"
			+ "Assets Ryzom : Nevrax / Winch Gate Properties — CC BY-SA 3.0")
	if not reflets.surfaces.is_empty():
		$Aide/Texte.text += "\nF6 : reflets " + ("activés" if reflets.actif else "désactivés")
	if apercu_saut_complet and animations_disponibles[indice] == &"saut":
		$Aide/Texte.text += "\nSaut adapté : aller-retour des poses natives d’entrée dans l’eau."
		if saut_termine:
			$Aide/Texte.text += "\nSaut terminé · Espace : rejouer"


func _unhandled_input(event: InputEvent) -> void:
	if lecteur == null or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1, KEY_KP_1:
			afficher(0)
		KEY_2, KEY_KP_2:
			afficher(1)
		KEY_3, KEY_KP_3:
			afficher(2)
		KEY_LEFT:
			afficher(indice-1)
		KEY_RIGHT:
			afficher(indice+1)
		KEY_SPACE:
			if saut_termine:
				afficher(indice)
				get_viewport().set_input_as_handled()
				return
			pause = not pause
			if pause:
				lecteur.pause()
			else:
				lecteur.play(&"", -1.0, -1.0 if retour_saut else 1.0)
			_aide()
		KEY_F6:
			if reflets.surfaces.is_empty():
				return
			reflets.activer(not reflets.actif)
			_aide()
		_:
			return
	get_viewport().set_input_as_handled()

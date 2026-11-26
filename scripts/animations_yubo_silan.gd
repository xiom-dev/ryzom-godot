extends RefCounted
# Bibliotheque additionnelle ; aucun changement du modele/skin de base.
const MANIFESTE := "res://donnees/silan/animations_yubo.json"
const PREFIXE := &"natif"
var erreur := ""
var definitions: Dictionary = {}


func charger(cible: AnimationPlayer) -> bool:
	if cible.has_animation_library(PREFIXE):
		return true
	if not FileAccess.file_exists(MANIFESTE):
		erreur = "Complement d'animations du Yubo absent"
		return false
	var document = JSON.parse_string(FileAccess.get_file_as_string(MANIFESTE))
	if not document is Dictionary or document.get("version") != 1:
		erreur = "Manifeste d'animations du Yubo invalide"
		return false
	var scene := load(document.scene) as PackedScene
	if scene == null:
		erreur = "Scene des animations supplementaires absente"
		return false
	var source := scene.instantiate()
	var lecteur := source.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var squelettes := source.find_children("*", "Skeleton3D", true, false)
	var destination := cible.get_node(cible.root_node)
	var cibles := destination.find_children("*", "Skeleton3D", true, false)
	if lecteur == null or squelettes.size() != 1 or cibles.size() != 1:
		source.free()
		erreur = "Squelette ou lecteur supplementaire incompatible"
		return false
	var squelette := cibles[0] as Skeleton3D
	var reference := squelettes[0] as Skeleton3D
	if squelette.get_bone_count() != reference.get_bone_count():
		source.free()
		erreur = "Nombre d'os du complement incompatible"
		return false
	for i in reference.get_bone_count():
		var os := squelette.find_bone(reference.get_bone_name(i))
		if os < 0 or not squelette.get_bone_rest(os).is_equal_approx(reference.get_bone_rest(i)):
			source.free()
			erreur = "Pose de repos du complement incompatible"
			return false
	var bibliotheque := AnimationLibrary.new()
	var chemin := str(destination.get_path_to(squelette))
	for nom: String in document.animations:
		if not lecteur.has_animation(nom):
			source.free()
			erreur = "Clip supplementaire absent : "+nom
			return false
		var clip := lecteur.get_animation(nom).duplicate() as Animation
		for piste in clip.get_track_count():
			var original := clip.track_get_path(piste)
			if original.get_subname_count() != 1 or squelette.find_bone(original.get_subname(0)) < 0:
				source.free()
				erreur = "Piste supplementaire hors squelette : "+str(original)
				return false
			clip.track_set_path(piste, NodePath(chemin+":"+str(original.get_subname(0))))
		clip.loop_mode = Animation.LOOP_LINEAR if document.animations[nom].boucle else Animation.LOOP_NONE
		bibliotheque.add_animation(nom, clip)
	definitions = document.animations
	source.free()
	if cible.add_animation_library(PREFIXE, bibliotheque) != OK:
		erreur = "Impossible d'ajouter les animations du Yubo"
		return false
	return true

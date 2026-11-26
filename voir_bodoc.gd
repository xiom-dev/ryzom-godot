extends SceneTree
# Visualisation interactive du Bodoc
# Ouvre une fenetre Godot pour valider visuellement le bodoc
# A executer avec : godot --path /home/ludo/jeu/ryzom/ryzom-godot -s res://voir_bodoc.gd

var monde: Node3D


func _initialize() -> void:
	call_deferred("_suite")


func _suite() -> void:
	# Charger la scene d'inspection du bodoc
	var scene_inspection = load("res://scenes/bodoc_silan.tscn") as PackedScene
	if scene_inspection == null:
		push_error("Scene bodoc_silan.tscn introuvable")
		quit(1)
		return
	
	monde = scene_inspection.instantiate()
	root.add_child(monde)
	
	# Attendre que la scene soit prete
	await _attendre(2.0)
	
	var vue: Camera3D = monde.get_node("Vue")
	if vue != null:
		# Positionner la camera pour une bonne vue de depart
		vue.global_position = Vector3(3, 1.5, 2)
		vue.look_at(Vector3(0, 0.75, 0))
	
	print("=== VISUALISATION INTERACTIVE DU BODOC ===")
	print("Bodoc (HB) - Pachiderme du bestiaire")
	print("Composants: Eye, Horn, Nail, Pelvis, Skin, Tooth, Meat, Skull, Hairs")
	print("")
	print("Controles:")
	print("  Souris: Tourner la camera")
	print("  W/A/S/D: Deplacer la camera")
	print("  Molette: Zoomer")
	print("  Espace: Pause/Reprendre l'animation")
	print("  1/2/3: Changer d'animation (repos/marche/course)")
	print("  Echap: Quitter")
	print("")
	print("Note: Le modele actuel est chdfa1 (placeholder).")
	print("      Le vrai modele bodoc.gltf doit etre importe dans:")
	print("      res://modeles/silan/creatures/bodoc/bodoc.gltf")
	
	# Garder la fenetre ouverte indefiniment
	await _attendre(9999.0)
	quit(0)


func _attendre(s: float) -> void:
	await create_timer(s).timeout

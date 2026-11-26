extends SceneTree


func _initialize() -> void:
	call_deferred("_suite")


func _suite() -> void:
	var monde = load("res://scenes/silan_jeu.tscn").instantiate()
	root.add_child(monde)
	await physics_frame
	await physics_frame
	await process_frame
	var controle = load("res://scripts/verification_export_silan.gd").new()
	controle.monde = monde
	monde.add_child(controle)

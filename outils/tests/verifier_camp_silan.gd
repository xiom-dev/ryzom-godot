extends SceneTree
# Petit test du chargeur, sans carte complete, ni sauvegarde de partie.
const CHARGEUR := preload("res://scripts/objets_camp_silan.gd")
class TerrainEssai extends Node3D:
	func hauteur(_x: float, _z: float) -> float:
		return 7.25

var echecs := 0
func verifier(condition: bool, texte: String) -> void:
	if not condition:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	var chemin := "res://_camp_fixture_%d.tscn" % OS.get_process_id()
	var modele := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	modele.add_child(mesh)
	mesh.owner = modele
	var packed := PackedScene.new()
	verifier(packed.pack(modele) == OK, "Creation fixture impossible")
	verifier(ResourceSaver.save(packed,chemin) == OK, "Ecriture fixture impossible")
	modele.free()
	var terrain := TerrainEssai.new()
	root.add_child(terrain)
	var chargeur := CHARGEUR.new()
	chargeur.origine_nel = Vector3(10276.9912109375,-11755.29296875,0)
	chargeur.terrain = terrain
	chargeur.catalogue = {"modeles":{"tente.shape":{"etat":"converti","scene":chemin}}}
	var position := chargeur.origine_nel + Vector3(10,-20,3)
	chargeur.placements = [
		{"id":"a","modele":"tente.shape","position_nel":[position.x,position.y,position.z],
			"echelle_nel":[2,3,4],"rotation_z_nel":PI/2,
			"source":{"fichier":"fixture.primitive"}},
		{"id":"b","modele":"tente.shape","position_nel":[position.x+20,position.y-20,0],
			"poser_sur_sol":true},
		{"id":"a","modele":"tente.shape","position_nel":[position.x,position.y,position.z]},
		{"id":"invalide","modele":"tente.shape","position_nel":[NAN,1,2]}
	]
	root.add_child(chargeur)
	await chargeur.chargement_termine
	await physics_frame
	verifier(chargeur.instances_chargees == 2,"Deux objets valides attendus")
	verifier(chargeur.problemes.size() == 2,"Doublon et coordonnee invalide doivent etre rejetes")
	var tente: Node3D = chargeur.get_node("Camp_a")
	verifier(tente.position.is_equal_approx(Vector3(10,3,20)),"Mauvais changement de repere")
	verifier((tente.transform * Vector3.RIGHT).is_equal_approx(Vector3(10,3,18)),"Mauvaise rotation / echelle")
	verifier((tente.transform * Vector3.UP).is_equal_approx(Vector3(10,7,20)),"Mauvais axe vertical")
	verifier(tente.get_meta("source_placement").fichier == "fixture.primitive","Provenance perdue")
	verifier(is_equal_approx(chargeur.get_node("Camp_b").position.y,7.25),"Pose sur relief non appliquee")
	verifier(chargeur.find_children("*","CollisionShape3D",true,false).size() == 2,"Collisions absentes")
	var requete := PhysicsRayQueryParameters3D.create(Vector3(10,15,20),Vector3(10,-5,20))
	verifier(not tente.get_world_3d().direct_space_state.intersect_ray(requete).is_empty(),"Collision physique non fonctionnelle")
	chargeur.queue_free()
	terrain.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(chemin))
	print("ESSAI CAMP : ",echecs," echecs (2 avertissements attendus pour donnees invalides)")
	quit(echecs)

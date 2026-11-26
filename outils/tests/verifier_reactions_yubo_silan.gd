extends SceneTree
var echecs := 0

class JoueurEssai:
	extends CharacterBody3D
	var nage := false
	var monte := false
	func _physics_process(_delta: float) -> void:
		velocity = Vector3.DOWN*0.1
		move_and_slide()


func verifier(ok: bool, message: String) -> void:
	if not ok:
		echecs += 1
		push_error(message)


func attendre(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func boite(p: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.position = p
	var forme := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = taille
	forme.shape = volume
	corps.add_child(forme)
	root.add_child(corps)
	return corps


func _initialize() -> void:
	call_deferred("_suite")


func _suite() -> void:
	var sol := boite(Vector3(0, -0.1, 0), Vector3(30, 0.2, 30))
	var joueur := JoueurEssai.new()
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.2
	collision.shape = capsule
	collision.position.y = 0.6
	joueur.add_child(collision)
	joueur.position = Vector3(7, 0, 0)
	root.add_child(joueur)
	var groupe = load("res://scripts/faune_essai_silan.gd").new()
	root.add_child(groupe)
	groupe.set_physics_process(false)
	groupe.observateur = joueur
	var animal = load("res://scenes/yubo_silan.tscn").instantiate()
	root.add_child(animal)
	groupe.animaux.append(animal)
	animal.arreter()
	animal._attente = 100
	await attendre(4)
	verifier(groupe._reagir_aux_approches() == 0, "Reaction hors portee")
	joueur.position = Vector3(1.6, 0, 0)
	await attendre(4)
	var mur := boite(Vector3(0.8, 0.5, 0), Vector3(0.2, 1, 2))
	await attendre(3)
	verifier(groupe._reagir_aux_approches() == 0 and animal.etat == animal.Etat.REPOS, "Reaction a travers un mur")
	mur.free()
	await attendre(3)
	joueur.monte = true
	verifier(groupe._reagir_aux_approches() == 0, "Reaction au joueur monte")
	joueur.monte = false
	joueur.nage = true
	verifier(groupe._reagir_aux_approches() == 0, "Reaction au joueur nageant")
	joueur.nage = false
	joueur.set_physics_process(false)
	verifier(groupe._reagir_aux_approches() == 0, "Reaction pendant la vue aerienne")
	joueur.set_physics_process(true)
	joueur.position.y = 3
	await attendre(3)
	verifier(groupe._reagir_aux_approches() == 0, "Reaction au joueur en l'air")
	joueur.position.y = 0
	await attendre(3)
	animal.pauser(true)
	verifier(groupe._reagir_aux_approches() == 0, "Reaction pendant la pause de l'animal")
	animal.pauser(false)
	animal.autonome = false
	verifier(groupe._reagir_aux_approches() == 0, "Reaction remplacant une commande manuelle")
	animal.autonome = true
	groupe.reactions_approche = false
	verifier(groupe._reagir_aux_approches() == 0, "Reaction malgre sa desactivation")
	groupe.reactions_approche = true
	animal.marcher_vers(Vector3(0, 0, 1))
	verifier(groupe._reagir_aux_approches() == 0 and animal.etat == animal.Etat.MARCHE, "Une marche validee est interrompue")
	animal.arreter()
	var avant: Vector3 = animal.global_position
	verifier(groupe._reagir_aux_approches() == 1, "Pas de reaction a l'approche visible")
	verifier(animal.lecteur.current_animation == "natif/aboyer", "Mauvais clip de reaction")
	verifier(animal.activite_affichee().contains("Aboiement"), "Fiche incapable de nommer l'aboiement")
	await attendre(20)
	verifier(animal.apparence.basis.z.dot(Vector3.RIGHT) > 0.9, "Le Yubo ne regarde pas le joueur")
	verifier(animal.global_position.distance_to(avant) < 0.01, "Le geste deplace le Yubo")
	verifier(groupe._reagir_aux_approches() == 0, "La reaction se relance en boucle")
	await attendre(235)
	verifier(animal.etat == animal.Etat.REPOS, "Le Yubo ne reprend pas le repos apres le geste")
	verifier(groupe._reagir_aux_approches() == 0, "La proximite maintenue repete le geste")
	animal._attente = 100
	joueur.position = Vector3(3, 0, 0)
	await attendre(3)
	verifier(groupe._reagir_aux_approches() == 0, "La distance intermediaire rearme la reaction")
	joueur.position = Vector3(1.6, 0, 0)
	await attendre(3)
	verifier(groupe._reagir_aux_approches() == 0, "La reaction se rearme avant 4 metres")
	joueur.position = Vector3(5, 0, 0)
	await attendre(3)
	groupe._reagir_aux_approches()
	joueur.position = Vector3(1.6, 0, 0)
	groupe.set_physics_process(true)
	await attendre(15)
	verifier(animal.etat == animal.Etat.ACTION and groupe._deja_salues.has(animal.get_instance_id()), "La surveillance periodique ne declenche pas la nouvelle approche")
	groupe.retirer()
	verifier(groupe._deja_salues.is_empty() and groupe.observateur == null, "Le retrait conserve l'etat de reaction")
	groupe.free()
	joueur.free()
	sol.free()
	print("ESSAI REACTIONS YUBO : approche, regard, occultation, pause, exclusions, reprise et rearmement ; %d echecs" % echecs)
	quit(echecs)

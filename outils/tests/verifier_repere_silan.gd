extends SceneTree
var echecs := 0
var chemin := "/tmp/repere-silan-test-%d.json" % Time.get_ticks_usec()

class NappeEssai:
	extends Area3D
	var polygone := PackedVector2Array([Vector2(-2, -2), Vector2(2, -2), Vector2(2, 2), Vector2(-2, 2)])


func verifier(ok: bool, message: String) -> void:
	if not ok:
		echecs += 1
		push_error(message)


func attendre(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func ecrire(texte: String) -> void:
	var fichier := FileAccess.open(chemin, FileAccess.WRITE)
	fichier.store_string(texte)
	fichier.close()


func touche(retour: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_F5
	event.physical_keycode = KEY_F5
	event.pressed = true
	event.shift_pressed = retour
	root.push_input(event)


func _initialize() -> void:
	call_deferred("_suite")


func _suite() -> void:
	Engine.set_meta("repere_silan", chemin)
	var monde = load("res://scenes/silan_jeu.tscn").instantiate()
	root.add_child(monde)
	await attendre(45)
	Engine.remove_meta("repere_silan")
	var repere = monde.get_node("RepereExploration")
	var joueur = monde.joueur
	verifier(joueur.is_on_floor(), "Personnage non pose pour le test de repere")
	verifier(not FileAccess.file_exists(chemin), "Le demarrage cree un repere automatiquement")
	verifier(not repere.reprendre(), "Un repere inexistant est repris")
	joueur.rotation.y = 0.7
	joueur.pivot.rotation.y = -0.4
	joueur.bras.rotation.x = -0.5
	joueur.bras.spring_length = 6.5
	joueur.sac.ajouter("Ambre de racine", 7, 25)
	joueur.sac.ajouter("Armure de rôdecroc", 1, 20)
	joueur.sac.porte = "Armure de rôdecroc"
	joueur.sac.porte_qualite = 20
	joueur.sac.tenir("Bâton de sève", 10)
	joueur.sac.coquilles = 123
	joueur.competences.gagner("Forage", 200)
	var inventaire_sauve: String = JSON.stringify(joueur.sac.cases)
	var competences_sauvees: String = JSON.stringify(joueur.competences.niveaux)
	var xp_sauvee: String = JSON.stringify(joueur.competences.xp)
	touche(false)
	await attendre(6)
	if not FileAccess.file_exists(chemin):
		verifier(false, "F5 ne cree pas le repere : "+repere.erreur)
		monde.free()
		quit(echecs)
		return
	var contenu := FileAccess.get_file_as_string(chemin)
	var document: Dictionary = JSON.parse_string(contenu)
	verifier(document.carte == "silan" and document.version == 2, "Format de sauvegarde incorrect")
	var destination := Vector3(document.position[0], document.position[1], document.position[2])
	var autre := Vector3.INF
	for ecart in [Vector3(2, 0, 0), Vector3(-2, 0, 0), Vector3(0, 0, 2)]:
		var p: Vector3 = destination+ecart
		p.y = monde.get_node("Terrain").hauteur(p.x, p.z)
		if p.is_finite():
			autre = repere._point_sur(p)
			if autre.is_finite():
				break
	verifier(autre.is_finite(), "Aucun second emplacement libre pour le test")
	if not autre.is_finite():
		monde.free()
		DirAccess.remove_absolute(chemin)
		quit(echecs)
		return
	joueur.global_position = autre
	joueur.velocity = Vector3.ZERO
	await attendre(15)
	joueur.rotation.y = -1.0
	joueur.pivot.rotation.y = 1.0
	joueur.bras.spring_length = 10.0
	joueur.sac.ajouter("Ambre de racine", 10, 25)
	joueur.sac.porte = ""
	joueur.sac.tenir("Épée de bois-fer", 10)
	joueur.sac.coquilles = 1
	joueur.competences.gagner("Forage", 300)
	var profil: bool = monde.sol_detail.actif
	touche(true)
	await attendre(6)
	verifier(repere.erreur.is_empty(), "Reprise refusee : "+repere.erreur)
	verifier(joueur.global_position.distance_to(destination) < 0.1, "Maj F5 ne retourne pas au repere")
	verifier(is_equal_approx(joueur.rotation.y, 0.7) and is_equal_approx(joueur.pivot.rotation.y, -0.4), "Orientation du repere non restauree")
	verifier(is_equal_approx(joueur.bras.rotation.x, -0.5) and is_equal_approx(joueur.bras.spring_length, 6.5), "Camera du repere non restauree")
	verifier(JSON.stringify(joueur.sac.cases) == inventaire_sauve, "Inventaire non restaure exactement")
	verifier(joueur.sac.en_main == "Bâton de sève" and joueur.sac.porte == "Armure de rôdecroc" and joueur.sac.coquilles == 123, "Equipement ou coquilles non restaures")
	verifier(JSON.stringify(joueur.competences.niveaux) == competences_sauvees and JSON.stringify(joueur.competences.xp) == xp_sauvee, "Competences ou XP non restaurees")
	verifier(monde.sol_detail.actif == profil, "La reprise modifie la qualite graphique")
	await attendre(12)
	# Relecture par un nouveau noeud : persistence independante de la memoire.
	var lecture = load("res://scripts/repere_silan.gd").new()
	lecture.monde = monde
	monde.add_child(lecture)
	verifier(not lecture.actif, "Un test headless peut acceder au vrai repere utilisateur")
	lecture.chemin = chemin
	lecture.actif = true
	verifier(lecture.reprendre(), "Un nouveau lecteur ne retrouve pas le repere")
	lecture.free()
	await attendre(12)
	# Documents invalides : aucun deplacement ni reecriture du fichier.
	var invalides: Array = ["{", "[]", "null"]
	for patch: Dictionary in [{"version": 3}, {"carte": "autre"}, {"position": [1]},
		{"position": ["a", 0, 0]}, {"position": [1e100, 0, 0]}, {"cap": true},
		{"distance": -1}, {"orbite": null}, {"progression": null}]:
		var mauvais := document.duplicate(true)
		mauvais.merge(patch, true)
		invalides.append(JSON.stringify(mauvais))
	for anomalie in range(8):
		var mauvais := document.duplicate(true)
		match anomalie:
			0: mauvais.progression.sac.cases[0].nombre = -1
			1: mauvais.progression.sac.cases[0].nom = "Objet inconnu"
			2: mauvais.progression.sac.coquilles = "123"
			3: mauvais.progression.sac.en_main = "Ambre de racine"
			4: mauvais.progression.sac.en_main_qualite = 999
			5: mauvais.progression.competences.niveaux.Forage = 99
			6: mauvais.progression.competences.xp.Forage = 99999
			7: mauvais.progression.sac.cases = []
		invalides.append(JSON.stringify(mauvais))
	for mauvais: String in invalides:
		ecrire(mauvais)
		var avant: Vector3 = joueur.global_position
		var progression_avant: String = JSON.stringify(repere.progression())
		verifier(not repere.reprendre() and joueur.global_position == avant, "Document invalide applique")
		verifier(JSON.stringify(repere.progression()) == progression_avant, "Progression partiellement appliquee depuis un fichier invalide")
		verifier(FileAccess.get_file_as_string(chemin) == mauvais, "Document invalide efface ou reecrit")
	ecrire(contenu)
	# Compatibilite : un ancien repere v1 restaure seulement position/camera.
	var ancien := document.duplicate(true)
	ancien.version = 1
	ancien.erase("progression")
	ecrire(JSON.stringify(ancien))
	joueur.sac.coquilles = 456
	verifier(repere.reprendre() and joueur.sac.coquilles == 456, "Ancien repere incompatible ou progression ecrasee")
	await attendre(12)
	ecrire(contenu)
	# Refuser une destination qui est devenue occupee.
	var mur := StaticBody3D.new()
	mur.position = destination+Vector3.UP*0.9
	var collision := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(1.4, 1.8, 1.4)
	collision.shape = boite
	mur.add_child(collision)
	monde.add_child(mur)
	joueur.global_position = autre
	joueur.velocity = Vector3.ZERO
	await attendre(15)
	var avant: Vector3 = joueur.global_position
	var avant_sac: String = JSON.stringify(repere.progression())
	verifier(not repere.reprendre() and repere.erreur.contains("obstacle") and joueur.global_position == avant, "Retour dans un obstacle")
	verifier(JSON.stringify(repere.progression()) == avant_sac, "Progression modifiee alors que la destination est bloquee")
	mur.free()
	var eau := NappeEssai.new()
	eau.position = destination+Vector3.UP
	monde.add_child(eau)
	monde.eaux.append(eau)
	verifier(not repere.reprendre() and repere.erreur.contains("eau"), "Retour dans une nappe d'eau")
	monde.eaux.erase(eau)
	eau.free()
	# Pas de repere sur toit, en vol/nage, pendant une action ou en vue aerienne.
	verifier(not repere._point_sur(destination+Vector3.UP*3).is_finite(), "Un toit est accepte comme sol natif")
	for champ in ["nage", "monte"]:
		joueur.set(champ, true)
		verifier(not repere.enregistrer() and not repere.reprendre(), "Repere autorise pendant "+champ)
		joueur.set(champ, false)
	joueur.combat.occupe_pour = 2
	verifier(not repere.enregistrer(), "Enregistrement pendant une action")
	joueur.combat.occupe_pour = 0
	monde.camera_libre.make_current()
	verifier(not repere.enregistrer() and not repere.reprendre(), "Repere autorise en vue aerienne")
	joueur.camera.make_current()
	verifier(FileAccess.get_file_as_string(chemin) == contenu, "Un refus d'enregistrement altere le repere precedent")
	verifier(not FileAccess.file_exists(chemin+".tmp"), "Fichier temporaire oublie")
	monde.free()
	DirAccess.remove_absolute(chemin)
	print("ESSAI SAUVEGARDE SILAN : F5, position/camera, inventaire/equipement, coquilles, competences/XP, persistance, ancien repere, documents invalides et destinations bloquees ; %d echecs" % echecs)
	quit(echecs)

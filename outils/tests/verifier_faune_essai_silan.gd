extends SceneTree
const SECURITE := preload("res://scripts/securite_faune_silan.gd")
var echecs := 0

class TerrainEssai:
	extends Node3D
	func hauteur(x: float, z: float) -> float:
		return 0.0 if absf(x) < 15 and absf(z) < 15 else NAN


func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)


func _initialize() -> void:
	call_deferred("_suite")


func attendre(images: int) -> void:
	for i in images:
		await physics_frame
		await process_frame


func boite(parent: Node3D, position: Vector3, taille: Vector3, couche: int) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.position = position
	corps.collision_layer = couche
	var forme := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = taille
	forme.shape = volume
	corps.add_child(forme)
	parent.add_child(corps)
	return corps


func verifier_village(monde: Node3D) -> void:
	verifier(is_instance_valid(monde.faune_essai), "Groupe du village absent")
	if not is_instance_valid(monde.faune_essai):
		return
	var yubos := 0
	var armas := 0
	for animal in monde.faune_essai.animaux:
		verifier(animal.problemes.is_empty() and animal.lecteur != null, "Animal sans animations : " + animal.nom_affiche)
		if animal.nom_affiche == "Yubo":
			yubos += 1
			verifier(animal.complement_disponible, "Complements du Yubo perdus")
		elif animal.nom_affiche == "Arma":
			armas += 1
			verifier(animal.modele.resource_path == "res://modeles/silan/creatures/arma/arma.gltf", "Mauvais modele de l'Arma")
			verifier(not animal.complement_disponible and not animal.jouer_action(&"aboyer"), "L'Arma utilise des gestes de Yubo")
			verifier(animal.apparence.find_child("Skeleton3D", true, false).get_bone_count() == 37, "Squelette de l'Arma incorrect")
			verifier(is_equal_approx(animal.vitesse_marche, 0.721274) and is_equal_approx(animal.vitesse_course, 2.736221), "Vitesses natives de l'Arma incorrectes")
			print("ARMA AU VILLAGE : ", animal.global_position)
	for espece in ["Bodoc", "Capryni", "Gingo", "Ragus", "Mektoub", "Izam", "Yelk", "Javing", "Rendor"]:
		var trouves: Array = monde.faune_essai.animaux.filter(func(a): return a.nom_affiche == espece)
		verifier(trouves.size() == 1, "Un seul %s attendu" % espece)
		if trouves.size() != 1:
			continue
		var animal = trouves[0]
		var nom: String = espece.to_lower()
		var manifeste: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/creatures/%s.json" % nom))
		var attendu: String = {"Bodoc": "tr_mo_bul.shape", "Capryni": "tr_mo_capryni.shape", "Gingo": "tr_mo_chorani.shape", "Ragus": "tr_mo_regus.shape", "Mektoub": "tr_mo_mektoub.shape", "Izam": "tr_mo_lightbird.shape", "Yelk": "tr_mo_vampignon.shape", "Javing": "tr_mo_c01.shape", "Rendor": "tr_mo_h04.shape"}[espece]
		verifier(manifeste.equipement.body.modele.to_lower() == attendu, "Mauvaise identite native : " + espece)
		verifier(animal.modele.resource_path == manifeste.scene, "Mauvais modele charge : " + espece)
		verifier(not animal.complement_disponible and not animal.jouer_action(&"aboyer"), "Gestes Yubo sur : " + espece)
		verifier(animal.apparence.find_child("Skeleton3D", true, false).get_bone_count() == manifeste.os, "Squelette incorrect : " + espece)
		print(espece.to_upper(), " AU VILLAGE : ", animal.global_position)
	verifier(yubos == 3 and armas == 1 and monde.faune_essai.animaux.size() == 13, "Le village doit contenir trois Yubos, un Arma, un Bodoc, un Capryni, un Gingo, un Ragus, un Mektoub, un Izam, un Yelk, un Javing et un Rendor")


func verifier_allures(nom: String) -> void:
	var animal = load("res://scenes/%s_silan_mobile.tscn" % nom).instantiate()
	animal.autonome = false
	animal.rayon_promenade = 15.0
	root.add_child(animal)
	await attendre(15)
	verifier(animal.is_on_floor() and animal.problemes.is_empty(), "Animal non pose au sol : " + nom)
	verifier(is_equal_approx(animal.get_node("Collision").shape.radius, animal.rayon_collision), "Collision incorrecte : " + nom)
	animal.marcher_vers(Vector3(0, 0, 2))
	await attendre(30)
	verifier(animal.position.z > 0.2 and animal.lecteur.current_animation == "marche", "Pas de marche effective : " + nom)
	verifier(absf(animal.vitesse_reelle-animal.vitesse_marche) < 0.01, "Vitesse native de marche perdue : " + nom)
	verifier(absf(animal.lecteur.speed_scale-animal.vitesse_reelle/animal.vitesse_marche) < 0.001, "Cadence desynchronisee : " + nom)
	await attendre(180)
	verifier(animal.position.distance_to(Vector3(0, 0, 2)) < 0.08 and animal.etat == animal.Etat.REPOS, "Destination depassee : " + nom)
	animal.marcher_vers(Vector3(0, 0, -10), true)
	await attendre(75)
	verifier(animal.lecteur.current_animation == "course" and absf(animal.vitesse_reelle-animal.vitesse_course) < 0.02, "Pas de course native effective : " + nom)
	verifier(animal.apparence.basis.z.dot(Vector3(0, 0, -1)) > 0.99, "Animal tourne a l'envers : " + nom)
	animal.free()



func _suite() -> void:
	var terrain := TerrainEssai.new()
	root.add_child(terrain)
	boite(terrain, Vector3(0, -0.1, 0), Vector3(30, 0.2, 30), 5)
	var joueur := CharacterBody3D.new()
	root.add_child(joueur)
	var groupe = load("res://scripts/faune_essai_silan.gd").new()
	root.add_child(groupe)
	await attendre(3)
	verifier(groupe.ajouter_autour(joueur, terrain, Vector3(0, 0, 1), []) == 3, "Trois Yubos d'essai doivent pouvoir apparaitre sur sol libre")
	await attendre(20)
	for animal in groupe.animaux:
		verifier(animal.is_on_floor() and animal.problemes.is_empty(), "Yubo d'essai non pose sur le sol")
		verifier(animal.origine.z >= 4.0 and animal.rayon_promenade == 3.0, "Yubo d'essai place trop pres ou hors configuration")
		verifier(animal.nom_affiche == "Yubo d'essai", "Animal temporaire presente comme population native")
	# Une scene d'inspection ajoutee par erreur ne doit jamais retirer les Yubos.
	var refuse: bool = groupe._ajouter_espece({"nom": "Inspection de test", "scene": "res://scenes/silan_creature.tscn", "empreinte": 1.0}, joueur, terrain)
	verifier(not refuse and groupe.animaux.size() == 3, "Une nouvelle scene invalide supprime les Yubos existants")
	groupe.retirer()
	verifier(groupe.animaux.is_empty() and groupe.get_child_count() == 0, "Retrait incomplet des Yubos")
	# Une nappe native couvre tous les candidats : aucun animal dans l'eau.
	var eau = load("res://scripts/eau_silan.gd").new()
	eau.position.y = 1.0
	eau.polygone = PackedVector2Array([Vector2(-15, -15), Vector2(15, -15), Vector2(15, 15), Vector2(-15, 15)])
	root.add_child(eau)
	await attendre(2)
	verifier(groupe.ajouter_autour(joueur, terrain, Vector3(0, 0, 1), [eau]) == 0, "Yubos apparus sous l'eau")
	eau.free()
	var obstacle := boite(terrain, Vector3(0, 1.5, 6), Vector3(25, 3, 20), 1)
	await attendre(3)
	verifier(groupe.ajouter_autour(joueur, terrain, Vector3(0, 0, 1), []) == 0, "Yubos apparus dans un obstacle")
	obstacle.free()
	# Le controleur refuse egalement une destination qui entre dans l'eau.
	var animal = load("res://scenes/yubo_silan.tscn").instantiate()
	animal.autonome = false
	var zones: Array[Dictionary] = [{"inverse": Transform3D.IDENTITY, "polygone": PackedVector2Array([
		Vector2(0.5, -5), Vector2(5, -5), Vector2(5, 5), Vector2(0.5, 5)])}]
	animal.eaux_interdites = zones
	root.add_child(animal)
	await attendre(10)
	animal.marcher_vers(Vector3(3, 0, 0))
	await attendre(100)
	verifier(animal.position.x < 0.4 and animal.raison_arret == "Eau", "Le Yubo entre dans l'eau")
	animal.free()
	for nom in ["arma", "bodoc", "capryni"]:
		await verifier_allures(nom)
	groupe.free()
	joueur.free()
	terrain.free()
	await attendre(2)
	# Integration sur la vraie carte, sans construire ni lancer d'export.
	var monde = load("res://scenes/silan_jeu.tscn").instantiate()
	root.add_child(monde)
	await attendre(8)
	verifier_village(monde)
	var interface: CanvasLayer
	for enfant in monde.get_children():
		if enfant.get_script() == load("res://scripts/interface_silan.gd"):
			interface = enfant
	var h := InputEventKey.new()
	h.physical_keycode = KEY_H
	h.keycode = KEY_H
	h.pressed = true
	root.push_input(h)
	verifier(not interface.aide.visible and interface.jauges.visible, "H ne masque pas uniquement l'aide")
	h.echo = true
	root.push_input(h)
	verifier(not interface.aide.visible, "H repete bascule plusieurs fois")
	h.echo = false
	h.pressed = false
	root.push_input(h)
	verifier(not interface.aide.visible, "Relacher H bascule l'aide")
	h.pressed = true
	root.push_input(h)
	verifier(interface.aide.visible and not interface.sac.visible, "H ne restaure pas l'aide ou ouvre le sac")
	var origines_village: Array[Vector3] = []
	if is_instance_valid(monde.faune_essai):
		for yubo_initial in monde.faune_essai.animaux:
			origines_village.append(yubo_initial.origine)
	monde._basculer_faune_essai()
	verifier(monde.faune_essai == null, "F10 ne masque pas les Yubos initiaux")
	var ciblage = monde.get_node("Ciblage")
	verifier(not ciblage.panneau.visible, "Fiche de cible visible sans animaux")
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab)
	verifier(ciblage.cible == null, "Tab sans population selectionne une cible")
	var performances = monde.get_node("Performances")
	verifier(not performances.panneau.visible, "Le panneau F3 est affiche par defaut")
	var echelle: float = monde.get_viewport().scaling_3d_scale
	var profil: bool = monde.sol_detail.actif
	var evenement := InputEventKey.new()
	evenement.pressed = true
	evenement.keycode = KEY_F3
	performances._unhandled_input(evenement)
	verifier(performances.panneau.visible, "F3 n'affiche pas les performances")
	await attendre(35)
	verifier(performances.texte.text.contains("Sans affichage"), "Le panneau pretend mesurer le GPU en headless")
	verifier(performances.texte.text.contains("patches HD"), "Le diagnostic du sol manque")
	performances._unhandled_input(evenement)
	verifier(not performances.panneau.visible, "F3 ne masque pas le panneau")
	verifier(monde.get_viewport().scaling_3d_scale == echelle and monde.sol_detail.actif == profil, "Le panneau modifie le rendu du jeu")
	# La recreation reste au village meme si le joueur s'est eloigne.
	var depart_joueur: Vector3 = monde.joueur.global_position
	monde.joueur.global_position += Vector3(80, 0, 0)
	monde._basculer_faune_essai()
	await attendre(8)
	monde.joueur.global_position = depart_joueur
	monde.joueur.velocity = Vector3.ZERO
	await attendre(3)
	verifier(is_instance_valid(monde.faune_essai), "Pas de point libre pour tester le Yubo au depart de Silan")
	if is_instance_valid(monde.faune_essai):
		verifier_village(monde)
		for i in monde.faune_essai.animaux.size():
			verifier(origines_village.has(monde.faune_essai.animaux[i].origine), "Un Yubo du village reapparait pres du joueur deplace")
		for yubo in monde.faune_essai.animaux:
			verifier(yubo.eaux_interdites.size() == monde.eaux.size(), "Nappes natives non transmises aux Yubos")
		root.push_input(tab)
		verifier(is_instance_valid(ciblage.cible) and ciblage.panneau.visible, "Tab ne cible pas les Yubos sur Silan")
		if is_instance_valid(ciblage.cible):
			verifier(ciblage.cible.anneau.visible, "Anneau absent sur la cible de Silan")
		for creature in monde.faune_essai.animaux:
			if creature.nom_affiche in ["Arma", "Bodoc", "Capryni", "Gingo", "Ragus", "Mektoub", "Izam", "Yelk", "Javing", "Rendor"]:
				# Places naturelles jusqu'a 88 m : plus de vue imposee depuis le depart.
				var plat := Vector3(creature.global_position.x, 0, creature.global_position.z)
				verifier(plat.distance_to(Vector3(24, 0, 48)) <= 90.0, "Animal hors de la zone du village : " + creature.nom_affiche)
				for autre in monde.faune_essai.animaux:
					if autre != creature and autre.nom_affiche != "Yubo":
						verifier(autre.global_position.distance_to(creature.global_position) >= 5.9, "Animaux trop serres : %s et %s" % [creature.nom_affiche, autre.nom_affiche])
				ciblage.selectionner(creature)
				verifier(creature.anneau.visible and ciblage.texte.text.contains(creature.nom_affiche), "Ciblage absent : " + creature.nom_affiche)
		await attendre(600)
		for yubo in monde.faune_essai.animaux:
			var ecart: Vector3 = yubo.global_position-yubo.origine
			verifier(Vector2(ecart.x, ecart.z).length() < 3.1, "Yubo sorti de son territoire sur Silan")
			verifier(not SECURITE.dans_eau(yubo.global_position, yubo.eaux_interdites), "Yubo entre dans une nappe native")
			var hauteur: float = monde.get_node("Terrain").hauteur(yubo.global_position.x, yubo.global_position.z)
			verifier(not is_nan(hauteur) and absf(yubo.global_position.y-hauteur) < 0.4, "Yubo tombe ou flotte sur Silan")
		monde._basculer_faune_essai()
		verifier(monde.faune_essai == null, "F10 ne retire pas le groupe temporaire")
		verifier(ciblage.cible == null and not ciblage.panneau.visible, "F10 conserve une cible supprimee")
		await attendre(2)
		var noeuds: int = monde.get_child_count()
		for i in 3:
			monde._basculer_faune_essai()
			await attendre(5)
			verifier(is_instance_valid(monde.faune_essai), "Une nouvelle activation echoue")
			if is_instance_valid(monde.faune_essai):
				monde._basculer_faune_essai()
			await attendre(2)
			verifier(monde.get_child_count() == noeuds, "Un groupe d'essai reste dans la scene apres retrait")
	verifier(monde.instances_affichees == 6032, "Les placements natifs ont change")
	var f2 := InputEventKey.new()
	f2.keycode = KEY_F2
	f2.physical_keycode = KEY_F2
	f2.pressed = true
	root.push_input(f2)
	verifier(monde.camera_libre.current, "F2 ne passe pas en vue aerienne")
	root.push_input(tab)
	verifier(ciblage.cible == null, "Tab selectionne en vue aerienne")
	root.push_input(f2)
	verifier(monde.joueur.camera.current, "F2 ne rend pas la camera au personnage")
	monde.free()
	print("ESSAI FAUNE : trois Yubos, Arma, Bodoc, Capryni, Gingo, Ragus, Mektoub, Izam, Yelk, Javing, Rendor, sol, eau, obstacles, H, F3, ciblage et F10 ; %d echecs" % echecs)
	quit(echecs)

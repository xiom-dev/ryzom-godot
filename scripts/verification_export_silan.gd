extends Node
# Controle facultatif du vrai jeu exporte : -- --verifier-demarrage-export.
# Les modeles officiels interdisent --path/--script ; le jeu doit demarrer
# normalement avec son PCK, puis executer ce controle sur demande explicite.
var monde: Node3D
var echecs := 0


func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)


func _ready() -> void:
	call_deferred("_suite")


func _suite() -> void:
	for i in 72:
		await get_tree().process_frame
	var sol = monde.sol_detail
	verifier(sol.problemes.is_empty(), "Erreur du sol dans l'executable : " + str(sol.problemes))
	verifier(not sol.patches_visibles.is_empty(), "Aucun patch HD au demarrage")
	var textures := {}
	var octets := 0
	for patch: Dictionary in sol.patches_visibles:
		verifier(patch.materiau_hd != null and patch.profil == int(sol.actif), "Le patch HD n'arrive jamais a se fabriquer")
		if patch.materiau_hd != null:
			textures[patch.visuel.get_instance_id()] = patch.materiau_hd.albedo_texture.get_rid()
		octets += sol._octets_patch(patch.ordres)
	verifier(octets <= sol.MAX_OCTETS_HD, "Budget de textures HD depasse dans l'executable")
	for i in 120:
		await get_tree().process_frame
	verifier(sol.problemes.is_empty(), "Erreurs repetees du sol a l'arret")
	for patch: Dictionary in sol.patches_visibles:
		if patch.materiau_hd != null and textures.has(patch.visuel.get_instance_id()):
			verifier(textures[patch.visuel.get_instance_id()] == patch.materiau_hd.albedo_texture.get_rid(), "Patch HD recree en boucle a l'arret")
	verifier(monde.joueur != null and monde.joueur.is_on_floor(), "Personnage absent ou non pose sur le sol")
	verifier(monde.get_node_or_null("Performances") != null, "Panneau F3 absent du paquet")
	verifier(monde.get_node_or_null("Ciblage") != null, "Selection des Yubos absente du paquet")
	var repere = monde.get_node_or_null("RepereExploration")
	verifier(repere != null and not repere.actif, "Le diagnostic doit desactiver l'acces au repere utilisateur")
	verifier(monde.ciblage.cible == null and not monde.ciblage.panneau.visible, "Cible imposee au demarrage du paquet")
	verifier(is_instance_valid(monde.faune_essai) and monde.faune_essai.animaux.size() == 13, "Groupe du village incomplet au demarrage")
	# Ce controle sera execute par Vibe avec les prochains paquets.
	await monde._basculer_faune_essai()
	verifier(monde.faune_essai == null, "F10 ne masque pas les Yubos initiaux")
	await monde._basculer_faune_essai()
	for i in 5:
		await get_tree().process_frame
	verifier(is_instance_valid(monde.faune_essai), "Mode F10 indisponible dans le paquet")
	if is_instance_valid(monde.faune_essai):
		for espece in ["Yubo", "Arma", "Bodoc", "Capryni"]:
			var nombre: int = monde.faune_essai.animaux.filter(func(a): return a.nom_affiche == espece).size()
			verifier(nombre == (3 if espece == "Yubo" else 1), "Nombre incorrect dans le paquet : " + espece)
		for animal in monde.faune_essai.animaux:
			if animal.nom_affiche == "Yubo":
				verifier(animal.complement_disponible, "Animations supplementaires du Yubo absentes du paquet")
			else:
				verifier(animal.problemes.is_empty() and not animal.utiliser_complements_yubo, "Animal invalide dans le paquet : " + animal.nom_affiche)
		await monde._basculer_faune_essai()
		verifier(monde.faune_essai == null, "Mode F10 non retire dans le paquet")
		verifier(monde.ciblage.cible == null, "Cible conservee apres retrait de F10 dans le paquet")
	print("ESSAI DEMARRAGE EXPORT : editeur=%s, %d patches HD, 120 images stables ; %d echecs" % [OS.has_feature("editor"), textures.size(), echecs])
	get_tree().quit(echecs)

extends SceneTree
# Copie dans un dossier temporaire par exporter_demo.py et lance avec --main-pack.
# Seuls les fichiers du paquet sont alors visibles sous res://.
var echecs := 0

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	verifier(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/silan_jeu.tscn", "Mauvaise scene de demarrage")
	var monde = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/monde.json"))
	if not monde is Dictionary:
		push_error("Manifeste de carte absent du paquet")
		quit(1)
		return
	verifier(monde.zones.size() == 236, "Carte incomplete")
	var collisions_vegetation = load("res://scripts/collisions_vegetation_silan.gd").new()
	verifier(collisions_vegetation.charger(),"Manifeste des collisions vegetales absent du paquet")
	verifier(collisions_vegetation.configuration.get("instances") == 6022,"Collisions vegetales incompletes dans le paquet")
	var test_tronc := Node3D.new()
	root.add_child(test_tronc)
	verifier(collisions_vegetation.ajouter(test_tronc,"fo_s2_arbragrelot.shape",Transform3D.IDENTITY) == 1,"Obstacle natif non charge dans le paquet")
	verifier(collisions_vegetation.corps[0].get_child(0).shape is ConcavePolygonShape3D,"Parois du tronc absentes du paquet")
	test_tronc.free()
	var nombre := 0
	for description: Dictionary in monde.modeles.values():
		if description.get("etat") != "converti":
			continue
		verifier(load(description.scene) is PackedScene, "Modele absent : " + description.scene)
		nombre += 1
	for chemin in ["res://scenes/silan_jeu.tscn", "res://scenes/joueur.tscn", "res://scenes/oiseau.tscn", "res://modeles/silan/terrain.gltf"]:
		verifier(load(chemin) is PackedScene, "Scene absente : " + chemin)
	var fiche_creature = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/creatures/chdfa1.json"))
	verifier(fiche_creature is Dictionary and fiche_creature.get("os") == 42, "Provenance de la creature absente du paquet")
	var creature = load("res://modeles/silan/creatures/chdfa1/chdfa1.gltf").instantiate()
	root.add_child(creature)
	var animations: AnimationPlayer = creature.find_child("AnimationPlayer", true, false)
	verifier(animations != null, "Animations natives absentes du paquet")
	if animations != null:
		for nom: String in ["repos", "marche", "course"]:
			verifier(animations.has_animation(nom), "Clip natif absent du paquet : " + nom)
	creature.free()
	var inspection_creature = load("res://scenes/silan_creature.tscn").instantiate()
	root.add_child(inspection_creature)
	verifier(inspection_creature.lecteur != null and inspection_creature.lecteur.is_playing(), "Inspection de la creature incorrecte dans le paquet")
	verifier(inspection_creature.animations_disponibles.size() == 8, "Complements natifs absents de l'inspection du paquet")
	verifier(inspection_creature.lecteur.get_animation("natif/mort").loop_mode == Animation.LOOP_NONE, "Mort native incorrectement bouclee dans le paquet")
	inspection_creature.free()
	var inspection_personnage = load("res://scenes/silan_personnage.tscn").instantiate()
	root.add_child(inspection_personnage)
	verifier(inspection_personnage.lecteur != null and inspection_personnage.animations_disponibles.size() == 11 and inspection_personnage.lecteur.has_animation("marche_arriere") and inspection_personnage.lecteur.has_animation("saut"), "Gabarit humanoide incomplet dans le paquet")
	for nom in ["nage_repos", "nage_avant", "nage_rapide", "nage_arriere"]:
		verifier(inspection_personnage.lecteur.has_animation(nom), "Nage native absente du paquet : "+nom)
	verifier(inspection_personnage.reflets.surfaces.size() == 9 and inspection_personnage.reflets.cubes.size() == 3, "Reflets du personnage absents du paquet")
	verifier(inspection_personnage.reflets.problemes.is_empty(), "Erreur de reflets du personnage dans le paquet")
	verifier(inspection_personnage.get_node("IleDepart").find_children("*", "MeshInstance3D", true, false).size() == 7, "Pieces du gabarit humanoide absentes du paquet")
	inspection_personnage.free()
	var labo = load("res://scenes/silan_yubo_deplacements.tscn").instantiate()
	root.add_child(labo)
	verifier(labo.yubos.size() == 3,"Groupe de Yubos absent du paquet")
	for animal in labo.yubos:
		verifier(animal.problemes.is_empty(),"Yubo du laboratoire incomplet dans le paquet")
		verifier(animal.complement_disponible,"Complements du laboratoire absents du paquet")
	labo.selectionner(1)
	verifier(labo.yubo.selectionne,"Selection du laboratoire indisponible dans le paquet")
	labo.free()
	var village = load("res://modeles/silan/ge_newbieland_starting_village.gltf").instantiate()
	root.add_child(village)
	var eclairage = load("res://scripts/eclairage_village_silan.gd").new()
	verifier(eclairage.appliquer(village) == 91, "Les 91 surfaces eclairees doivent fonctionner dans le paquet")
	verifier(eclairage.problemes.is_empty(), "Erreur de lightmaps dans le paquet")
	var reflets_village = load("res://scripts/reflets_camp_silan.gd").new("res://donnees/silan/reflets_village.json")
	verifier(reflets_village.appliquer(village,"res://modeles/silan/ge_newbieland_starting_village.gltf") == 8,"Reflets du village absents du paquet")
	for s in reflets_village.surfaces:
		var cube: Cubemap = s.materiau.get_shader_parameter("reflet")
		verifier(cube != null and cube.get_layers() == 6 and cube.get_width() == 32,"Cubemap du village absente du paquet")
	verifier(reflets_village.problemes.is_empty(),"Erreur de reflets du village dans le paquet")
	for materiau: ShaderMaterial in eclairage.materiaux.values():
		verifier(materiau.get_shader_parameter("diffuse") is Texture2D, "Texture diffuse absente")
		for i in 3:
			var texture = materiau.get_shader_parameter("lightmap_%d" % i)
			verifier(texture is Texture2D and texture.get_size() == Vector2(512,512), "Atlas absent")
	if FileAccess.file_exists("res://donnees/silan/textures_personnalisees.json"):
		var profil = load("res://scripts/textures_personnalisees_silan.gd").new()
		verifier(profil.appliquer(village, eclairage.materiaux.values()) > 0,"Profil HD absent du paquet")
		verifier(profil.problemes.is_empty(),"Textures HD absentes du paquet")
		profil.activer(false)
	if FileAccess.file_exists("res://donnees/silan/placements_camp.json"):
		var catalogue = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/catalogue_camp.json"))
		var poses = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/placements_camp.json"))
		for pose: Dictionary in poses.placements:
			verifier(load(catalogue.modeles[pose.modele].scene) is PackedScene,"Objet du camp absent du paquet")
	village.free()
	verifier(reflets_village.surfaces.is_empty(),"Reflets du village non liberes dans le paquet")
	if FileAccess.file_exists("res://donnees/silan/sol_detail.json"):
		var terrain = load("res://modeles/silan/terrain.gltf").instantiate()
		root.add_child(terrain)
		var sol = load("res://scripts/sol_detail_silan.gd").new()
		verifier(sol.appliquer(terrain) == 236,"Sol detaille absent du paquet")
		verifier(sol.configuration.get("version") == 4,"Profil du sol lointain absent du paquet")
		verifier(sol.configuration.masques.size() == 36,"Masques de transition incomplets")
		for surface in sol.surfaces:
			verifier(surface.mesh.get_active_material(surface.indice) == surface.base_personnalisee,"Sol lointain personnalise non applique dans le paquet")
		sol.actualiser(Vector3(17,2,68), 24)
		verifier(sol.patches_visibles.size() == 24,"Patches HD absents du paquet")
		for patch in sol.patches_visibles:
			verifier(patch.materiau_hd is StandardMaterial3D,"Materiau HD standard absent du paquet")
		for tuile in sol.configuration.textures:
			verifier(load(tuile.image_origine) is Texture2D,"Diffuse native absente du paquet")
			verifier(load(tuile.image_personnalisee) is Texture2D,"Diffuse personnalisee absente du paquet")
		for masque in sol.configuration.masques:
			verifier(load(masque.image) is Texture2D,"Masque de transition absent du paquet")
		verifier(sol.problemes.is_empty(),"Textures du sol absentes du paquet")
		sol.activer(false)
		for surface in sol.surfaces:
			verifier(surface.mesh.get_active_material(surface.indice) == surface.base,"Sol lointain natif non restaure dans le paquet")
		terrain.free()
	if FileAccess.file_exists("res://donnees/silan/reflets_camp.json"):
		var reflets = load("res://scripts/reflets_camp_silan.gd").new()
		var tente: Node3D = load("res://modeles/silan/ge_mission_tente_karavan.gltf").instantiate()
		root.add_child(tente)
		verifier(reflets.appliquer(tente,"res://modeles/silan/ge_mission_tente_karavan.gltf") == 1,"Reflet Karavan absent du paquet")
		for s in reflets.surfaces:
			var cube: Cubemap = s.materiau.get_shader_parameter("reflet")
			verifier(cube != null and cube.get_layers() == 6 and cube.get_width() == 64,"Cubemap du camp absente du paquet")
		verifier(reflets.problemes.is_empty(),"Erreur de reflets dans le paquet")
		tente.free()
		verifier(reflets.surfaces.is_empty(),"Materiaux de reflet non liberes")
	# Chemin externe transmis par l'exporteur : res:// appartient au PCK.
	var fichier := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	if fichier != null:
		fichier.store_string(Engine.get_license_text() + "\n\n")
		for entree: Dictionary in Engine.get_copyright_info():
			fichier.store_string(str(entree) + "\n")
		for licence: String in Engine.get_license_info():
			fichier.store_string("\n" + licence + "\n" + Engine.get_license_info()[licence] + "\n")
	else:
		verifier(false,"Impossible d'ecrire les licences Godot")
	print("ESSAI EXPORT : %d zones, %d modeles, 91 surfaces lightmaps ; %d echecs" % [monde.zones.size(),nombre,echecs])
	quit(echecs)

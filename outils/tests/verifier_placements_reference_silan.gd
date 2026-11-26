extends SceneTree
# Le placement public doit se charger sur le vrai terrain, sans remplacer les PNJ.
var echecs := 0

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	var document: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/silan/placements_camp.json"))
	verifier(document.placements.size() == 1,"Un seul placement de reference documente attendu")
	var pose: Dictionary = document.placements[0]
	verifier(pose.modele == "ge_mission_tourgarde.shape","Mauvais modele de tour")
	verifier(pose.source.sha256 == FileAccess.get_sha256("res://donnees/silan/sources_reference/botobjects_newbieland.primitive"),"Provenance XML incoherente")
	verifier(pose.source.reference.contains("6d84700b91113a7d2147e2c738f41de19b052ad7"),"Version source non fixee")
	verifier(pose.poser_sur_sol,"La strategie de hauteur doit etre explicite")
	var monde: Node3D = load("res://scenes/silan_jeu.tscn").instantiate()
	root.add_child(monde)
	var camp: Node3D = monde.get_node("ObjetsCamp")
	await camp.chargement_termine
	await physics_frame
	verifier(camp.instances_chargees == 1 and camp.problemes.is_empty(),"Tour non chargee")
	var tour: Node3D = camp.get_node("Camp_" + pose.id)
	var position_source: Array = pose.position_nel
	var x: float = position_source[0] - monde.origine.x
	var z: float = -(position_source[1] - monde.origine.y)
	var sol: float = monde.get_node("Terrain").hauteur(x,z)
	verifier(is_finite(sol),"La tour est hors du relief natif")
	verifier(tour.position.is_equal_approx(Vector3(x,sol,z)),"Position ou altitude incorrecte")
	verifier(tour.basis.is_equal_approx(Basis(Vector3.UP,float(pose.rotation_z_nel))),"Orientation source perdue")
	verifier(not tour.find_children("*","CollisionShape3D",true,false).is_empty(),"Collisions de la tour absentes")
	verifier(tour.get_meta("source_placement").sha256 == pose.source.sha256,"Provenance perdue dans la scene")
	verifier(monde.eclairage_village.surfaces.size() == 91,"Eclairage du village incomplet")
	verifier(not monde.eclairage_village.actif,"La carte doit demarrer en eclairage dynamique")
	verifier(monde.reflets_village.surfaces.size() == 8 and monde.reflets_village.actif,"Reflets du village absents dans la carte")
	for s in monde.eclairage_village.surfaces_base:
		var attendue: Material = s.base
		for r in monde.reflets_village.surfaces:
			if r.mesh == s.mesh and r.indice == s.indice:
				attendue = r.materiau
		verifier(s.mesh.get_active_material(s.indice) == attendue,"Une surface du village ne demarre pas en eclairage dynamique")
	verifier(monde.instances_affichees == 6032,"Les groupes statiques ont change")
	verifier(monde.collisions_vegetation.corps.size() == 6022 and monde.collisions_vegetation.formes.size() == 28,"Collisions natives de la vegetation incompletes")
	verifier(monde.collisions_vegetation.problemes.is_empty(),"Erreur de collision vegetale")
	var troncs_testes := 0
	for body: StaticBody3D in monde.collisions_vegetation.corps:
		if body.global_position.distance_to(monde.joueur.global_position) > 150:
			continue
		var forme: CollisionShape3D = body.get_child(0)
		var faces: PackedVector3Array = forme.shape.get_faces()
		var haut := 0.0
		for v in faces:
			haut = maxf(haut,v.y)
		var centre: Vector3 = forme.to_global(Vector3(0,haut/2,0))
		var rayon_tronc := PhysicsRayQueryParameters3D.create(centre-Vector3(100,0,0),centre,8)
		var hit := body.get_world_3d().direct_space_state.intersect_ray(rayon_tronc)
		verifier(not hit.is_empty(),"Un obstacle reel du camp n'est pas detecte")
		troncs_testes += 1
		if troncs_testes == 12:
			break
	verifier(troncs_testes == 12,"Pas assez d'obstacles du camp controles")
	verifier(monde.textures_personnalisees.actif and not monde.textures_personnalisees.liens.is_empty(),"Profil HD non active dans la carte")
	verifier(monde.sol_detail.surfaces.size() == 236 and monde.sol_detail.problemes.is_empty(),"Detail du sol absent dans la carte")
	var touche := InputEventKey.new()
	touche.keycode = KEY_F8
	touche.pressed = true
	monde._unhandled_input(touche)
	verifier(not monde.textures_personnalisees.actif,"F8 ne restaure pas les textures natives")
	verifier(not monde.sol_detail.actif,"F8 ne restaure pas les textures natives du sol")
	monde.sol_detail.actualiser(monde.joueur.global_position, 24)
	for patch in monde.sol_detail.patches_visibles:
		verifier(patch.profil == 0,"Textures natives du sol non restaurees")
	monde._unhandled_input(touche)
	verifier(monde.textures_personnalisees.actif,"F8 ne reactive pas les textures personnalisees")
	verifier(monde.sol_detail.actif,"F8 ne reactive pas les textures personnalisees du sol")
	monde.sol_detail.actualiser(monde.joueur.global_position, 24)
	for patch in monde.sol_detail.patches_visibles:
		verifier(patch.profil == 1 and patch.materiau_hd is StandardMaterial3D,"Sol HD non restaure")
	touche.keycode = KEY_F9
	monde._unhandled_input(touche)
	verifier(not monde.sol_detail.detaille,"F9 ne restaure pas le sol simplifie")
	monde._unhandled_input(touche)
	verifier(monde.sol_detail.detaille,"F9 ne reactive pas le sol detaille")
	touche.keycode = KEY_F7
	monde._unhandled_input(touche)
	verifier(monde.eclairage_village.actif,"F7 ne reactive pas les lightmaps dans la carte")
	for s in monde.eclairage_village.surfaces:
		verifier(s.mesh.get_active_material(s.indice) == s.lightmap,"Lightmap non appliquee par F7")
		verifier(s.lightmap.get_shader_parameter("diffuse") == s.original.albedo_texture,"F7 change la texture HD du village")
	monde._unhandled_input(touche)
	verifier(not monde.eclairage_village.actif,"F7 ne revient pas a l'eclairage dynamique dans la carte")
	touche.keycode = KEY_F6
	for actif in [false,true]:
		monde._unhandled_input(touche)
		verifier(monde.reflets_village.actif == actif,"F6 ne bascule pas les reflets dans la carte")
		for s in monde.reflets_village.surfaces:
			verifier(s.mesh.get_active_material(s.indice) == s.materiau,"F7/F8 ont retire un reflet")
			verifier(is_equal_approx(float(s.materiau.get_shader_parameter("intensite_reflet")),1.0 if actif else 0.0),"F6 ne modifie pas les reflets de la carte")
	var centre := Vector3.ZERO
	var premier := true
	var boite := AABB()
	for mesh: MeshInstance3D in tour.find_children("*","MeshInstance3D",true,false):
		var b: AABB = mesh.global_transform * mesh.get_aabb()
		boite = b if premier else boite.merge(b)
		premier = false
	centre = boite.get_center()
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(centre.x,boite.end.y+2,centre.z),
		Vector3(centre.x,boite.position.y-2,centre.z))
	var contact := tour.get_world_3d().direct_space_state.intersect_ray(rayon)
	verifier(not contact.is_empty() and tour.is_ancestor_of(contact.get("collider")),"Collision physique de la tour non rencontree")
	print("ESSAI PLACEMENT REFERENCE : tour ",tour.position," ; hauteur terrain ",sol," ; ",echecs," echecs")
	monde.queue_free()
	await process_frame
	quit(echecs)

extends SceneTree
const PROFIL := preload("res://scripts/textures_personnalisees_silan.gd")
const ECLAIRAGE := preload("res://scripts/eclairage_village_silan.gd")
var echecs := 0

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	var racine := Node3D.new()
	root.add_child(racine)
	var village: Node3D = load("res://modeles/silan/ge_newbieland_starting_village.gltf").instantiate()
	racine.add_child(village)
	var eclairage := ECLAIRAGE.new()
	verifier(eclairage.appliquer(village) == 91,"Lightmaps du village absentes")
	var vegetation: Node3D = load("res://modeles/silan/fo_s1_arbragrelot.gltf").instantiate()
	var lots: Array[MultiMeshInstance3D] = []
	for mesh: MeshInstance3D in vegetation.find_children("*","MeshInstance3D",true,false):
		var lot := MultiMeshInstance3D.new()
		lot.multimesh = MultiMesh.new()
		lot.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		lot.multimesh.mesh = mesh.mesh
		lot.multimesh.instance_count = 1
		racine.add_child(lot)
		lots.append(lot)
	vegetation.free()
	var profil := PROFIL.new()
	verifier(not eclairage.actif,"Le profil doit etre charge avec les lightmaps desactivees")
	verifier(profil.appliquer(racine, eclairage.materiaux.values()) > 0,"Aucun materiau personnalise branche")
	verifier(profil.problemes.is_empty(),"Textures personnalisees illisibles")
	verifier(profil.configuration.textures.size() == 181,"Profil prepare incomplet")
	var shaders := 0
	var standards := 0
	for lien in profil.liens:
		verifier(lien.personnalisee != lien.originale,"La texture native a ete ecrasee")
		verifier(lien.personnalisee.get_size().x > 0,"Texture personnalisee vide")
		if lien.shader:
			shaders += 1
			verifier(lien.materiau.get_shader_parameter("diffuse") == lien.personnalisee,"Diffuse du shader non remplacee")
			verifier(lien.materiau.get_shader_parameter("lightmap_0").get_size() == Vector2(512,512),"Lightmap modifiee")
		else:
			standards += 1
			verifier(lien.materiau.albedo_texture == lien.personnalisee,"Diffuse standard non remplacee")
	verifier(shaders > 0 and standards > 0,"Shaders et materiaux standards doivent etre traites")
	var arbre_modifie := false
	for lot in lots:
		for i in lot.multimesh.mesh.get_surface_count():
			var m: StandardMaterial3D = lot.multimesh.mesh.surface_get_material(i)
			arbre_modifie = arbre_modifie or m.albedo_texture.resource_path.contains("textures_personnalisees/")
	verifier(arbre_modifie,"Vegetation MultiMesh non personnalisee")
	verifier(profil.appliquer(racine, eclairage.materiaux.values()) == 0,"Application repetee non idempotente")
	for avec_lightmaps in [false,true]:
		for avec_hd in [false,true]:
			eclairage.activer(avec_lightmaps)
			profil.activer(avec_hd)
			for s in eclairage.surfaces:
				if not s.nom.begins_with("g_maisonbase2"):
					continue
				var materiau: Material = s.mesh.get_active_material(s.indice)
				if avec_lightmaps:
					verifier(not materiau.get_shader_parameter("alpha_test"),"F7/F8 decoupe les murs")
					verifier(materiau.get_shader_parameter("diffuse") == s.original.albedo_texture,"F7 change de texture HD/native")
				else:
					verifier(materiau.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,"Mur transparent sans lightmap")
	profil.activer(false)
	for lien in profil.liens:
		var texture: Texture2D = lien.materiau.get_shader_parameter("diffuse") if lien.shader else lien.materiau.albedo_texture
		verifier(texture == lien.originale,"F8 ne restaure pas l'original")
	profil.activer(true)
	eclairage.activer(false)
	eclairage.activer(true)
	for lien in profil.liens:
		var texture: Texture2D = lien.materiau.get_shader_parameter("diffuse") if lien.shader else lien.materiau.albedo_texture
		verifier(texture == lien.personnalisee,"F7 a perturbe le profil de textures")
	racine.free()
	for lien in profil.liens:
		var texture: Texture2D = lien.materiau.get_shader_parameter("diffuse") if lien.shader else lien.materiau.albedo_texture
		verifier(texture == lien.originale,"Le materiau partage reste modifie apres sortie de scene")
	print("ESSAI TEXTURES PERSONNALISEES : %d materiaux standards, %d shaders lightmap, MultiMesh et restauration ; %d echecs" % [standards,shaders,echecs])
	await process_frame
	quit(echecs)

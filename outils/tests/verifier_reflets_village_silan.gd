extends SceneTree
# Les huit reflets restent opaques et independants de F7 et du profil HD.
const SCENE := "res://modeles/silan/ge_newbieland_starting_village.gltf"
const REFLETS := preload("res://scripts/reflets_camp_silan.gd")
const ECLAIRAGE := preload("res://scripts/eclairage_village_silan.gd")
const PROFIL := preload("res://scripts/textures_personnalisees_silan.gd")
var echecs := 0
var pixels_verifies := {}

func verifier(ok: bool, texte: String) -> void:
	if not ok:
		echecs += 1
		push_error(texte)

func verifier_pixels(texture: Texture2D) -> void:
	var chemin := texture.resource_path
	if pixels_verifies.has(chemin):
		return
	pixels_verifies[chemin] = true
	var originale := Image.new()
	originale.load_png_from_buffer(FileAccess.get_file_as_bytes(chemin))
	originale.convert(Image.FORMAT_RGBA8)
	var importee := texture.get_image().duplicate() as Image
	if importee.is_compressed():
		importee.decompress()
	importee.clear_mipmaps()
	importee.convert(Image.FORMAT_RGBA8)
	verifier(importee.get_data() == originale.get_data(),"Couleurs ou masque de reflet modifies a l'import : " + chemin)

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	var village: Node3D = load(SCENE).instantiate()
	root.add_child(village)
	var eclairage := ECLAIRAGE.new()
	verifier(eclairage.appliquer(village) == 91,"Eclairage du village incomplet")
	var refs := REFLETS.new("res://donnees/silan/reflets_village.json")
	verifier(refs.appliquer(village,SCENE) == 8,"Huit surfaces a reflets attendues")
	verifier(refs.appliquer(village,SCENE) == 0,"Application des reflets non idempotente")
	var sources := []
	var rids := []
	var sans_alpha := RegEx.create_from_string("\\bALPHA\\s*=")
	for s in refs.surfaces:
		sources.append(s.materiau.get_shader_parameter("diffuse"))
		rids.append(s.mesh.mesh.get_rid())
		verifier(sans_alpha.search(s.materiau.shader.code) == null,"Le reflet introduit une transparence")
		verifier(s.original is StandardMaterial3D and s.original.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,"Base du materiau a reflets non opaque")
		var cull: int = s.original.cull_mode
		var mode := "cull_disabled" if cull == BaseMaterial3D.CULL_DISABLED else ("cull_front" if cull == BaseMaterial3D.CULL_FRONT else "cull_back")
		verifier(s.materiau.shader.code.contains(mode),"Le reflet change les faces visibles")
	var cube: Cubemap = refs.surfaces[0].materiau.get_shader_parameter("reflet")
	verifier(cube != null and cube.get_layers() == 6 and cube.get_width() == 32 and cube.get_height() == 32,"Cubemap native du village incomplete")
	var profil := PROFIL.new()
	profil.appliquer(village,eclairage.materiaux.values())
	var remplacements := 0
	for source: Texture2D in sources:
		if profil.configuration.textures.has(source.resource_path):
			remplacements += 1
	verifier(remplacements == 7,"Sept diffuses HD attendues pour les materiaux a reflets")
	for reflets_actifs in [false,true]:
		refs.activer(reflets_actifs)
		for lightmaps_actives in [false,true]:
			eclairage.activer(lightmaps_actives)
			for hd_actif in [false,true]:
				profil.activer(hd_actif)
				for i in refs.surfaces.size():
					var s: Dictionary = refs.surfaces[i]
					var chemin: String = sources[i].resource_path
					if hd_actif and profil.configuration.textures.has(chemin):
						chemin = profil.configuration.textures[chemin].personnalisee
					var diffuse: Texture2D = s.materiau.get_shader_parameter("diffuse")
					verifier(s.mesh.get_active_material(s.indice) == s.materiau,"F7 retire le reflet du materiau")
					verifier(diffuse.resource_path == chemin,"F8 ne change pas la diffuse du materiau a reflets")
					verifier(s.materiau.get_shader_parameter("reflet") == cube,"Cubemap perdue ou dupliquee")
					verifier(is_equal_approx(float(s.materiau.get_shader_parameter("intensite_reflet")),1.0 if reflets_actifs else 0.0),"F6 ne change pas l'intensite")
					verifier(s.mesh.mesh.get_rid() == rids[i],"Le maillage a change")
					verifier_pixels(diffuse)
				var murs := 0
				for s in eclairage.surfaces:
					verifier(s.mesh.get_active_material(s.indice) == (s.lightmap if lightmaps_actives else s.original),"F6/F8 modifient le choix d'eclairage")
					if s.nom.begins_with("g_maisonbase2"):
						murs += 1
						verifier(s.original.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,"Les murs sont redevenus transparents")
						verifier(not s.lightmap.get_shader_parameter("alpha_test"),"La lightmap decoupe les murs")
				verifier(murs == 3,"Les trois variantes de mur doivent etre controlees")
	for s in eclairage.surfaces_base:
		if s.source.resource_name in ["g_tuyau","g_gaine_tuyau"]:
			verifier(s.mesh.get_active_material(s.indice) == s.base,"Un materiau sans cubemap recoit un reflet invente")
	verifier(pixels_verifies.size() == 15,"Les huit diffuses natives et sept HD doivent etre controlees")
	verifier(refs.problemes.is_empty() and profil.problemes.is_empty() and eclairage.problemes.is_empty(),"Erreur de chargement des materiaux")
	village.free()
	verifier(refs.surfaces.is_empty(),"Les reflets ne sont pas liberes a la sortie")
	var inspection: Node3D = load("res://scenes/silan_village.tscn").instantiate()
	root.add_child(inspection)
	var ile: Node3D = inspection.get_node("IleDepart")
	verifier(ile.reflets.surfaces.size() == 8 and ile.reflets.actif and not ile.eclairage.actif and ile.profil.actif,"Mauvais etat initial dans la vue village")
	var touche := InputEventKey.new()
	touche.pressed = true
	for key in [KEY_F6,KEY_F7,KEY_F8]:
		touche.keycode = key
		ile._unhandled_input(touche)
	verifier(not ile.reflets.actif and ile.eclairage.actif and not ile.profil.actif,"F6/F7/F8 inoperants dans la vue village")
	inspection.free()
	await process_frame
	print("ESSAI REFLETS VILLAGE : 8 surfaces, cube 6 x 32, 15 diffuses/masques exacts, 8 combinaisons F6/F7/F8 et murs opaques ; ",echecs," echecs")
	quit(echecs)

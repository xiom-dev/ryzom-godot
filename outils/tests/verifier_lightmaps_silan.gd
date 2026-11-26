extends SceneTree
# Verification du vrai modele et des surcharges, sans charger toute la carte.
const ECLAIRAGE := preload("res://scripts/eclairage_village_silan.gd")
var echecs := 0

func verifier(condition: bool, texte: String) -> void:
	if not condition:
		echecs += 1
		push_error(texte)

func _initialize() -> void:
	call_deferred("_suite")

func _suite() -> void:
	for shader: Shader in [ECLAIRAGE.SHADER,ECLAIRAGE.SHADER_DOUBLE,ECLAIRAGE.SHADER_FRONT]:
		var noms := shader.get_shader_uniform_list().map(func(x): return x.name)
		verifier(noms.has("diffuse") and noms.has("seuil_alpha"),"Shader non analyse ou include absent")
		for i in 3:
			verifier(noms.has("lightmap_%d" % i) and noms.has("facteur_%d" % i),"Uniformes du shader manquants")
	var village: Node3D = load("res://modeles/silan/ge_newbieland_starting_village.gltf").instantiate()
	root.add_child(village)
	var avant: Array[Dictionary] = []
	for m in village.find_children("*","MeshInstance3D",true,false):
		for i in m.mesh.get_surface_count():
			avant.append({"mesh":m,"indice":i,"materiau":m.get_active_material(i),
				"maillage":m.mesh.get_rid()})
	var eclairage := ECLAIRAGE.new()
	verifier(not eclairage.actif,"Les lightmaps doivent etre desactivees au demarrage")
	var nombre: int = eclairage.appliquer(village)
	verifier(eclairage.problemes.is_empty(),"Problemes au chargement des lightmaps : %s" % str(eclairage.problemes))
	verifier(nombre == 91,"91 surfaces LightMap attendues, %d trouvees" % nombre)
	for s in eclairage.surfaces_base:
		verifier(s.mesh.get_active_material(s.indice) == s.base,"Le village doit demarrer avec ses bases corrigees et l'eclairage dynamique")
	eclairage.activer(true)
	var cutouts := 0
	var doubles := 0
	var cutouts_source := 0
	var doubles_source := 0
	for s in eclairage.surfaces:
		var mat: ShaderMaterial = s.mesh.get_active_material(s.indice)
		var source: StandardMaterial3D = s.original
		var params: Dictionary = eclairage.configuration.materiaux[s.nom]
		verifier(mat == s.lightmap,"Surcharge absente")
		var carte0: Texture2D = mat.get_shader_parameter("lightmap_0")
		var carte1: Texture2D = mat.get_shader_parameter("lightmap_1")
		var carte2: Texture2D = mat.get_shader_parameter("lightmap_2")
		verifier(carte0.get_size() == Vector2(512,512),"Mauvais atlas")
		verifier(carte0 != carte1 and carte1 != carte2 and carte0 != carte2,"Couches confondues")
		for i in 3:
			var rgb: Array = params.facteurs[i]
			verifier(mat.get_shader_parameter("facteur_%d" % i) == Vector3(rgb[0],rgb[1],rgb[2]),"Facteur perdu")
		if mat.get_shader_parameter("alpha_test"):
			cutouts += 1
		if mat.shader == ECLAIRAGE.SHADER_DOUBLE:
			doubles += 1
		var decoupe_source := source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		cutouts_source += int(decoupe_source)
		doubles_source += int(source.cull_mode == BaseMaterial3D.CULL_DISABLED)
		verifier(mat.get_shader_parameter("alpha_test") == decoupe_source,"F7 change les ouvertures : " + s.nom)
		verifier(is_equal_approx(mat.get_shader_parameter("seuil_alpha"),source.alpha_scissor_threshold),"Seuil alpha modifie : " + s.nom)
		verifier(is_equal_approx(mat.get_shader_parameter("facteur_alpha"),source.albedo_color.a),"Facteur alpha modifie")
		var attendu: Shader = ECLAIRAGE.SHADER_DOUBLE if source.cull_mode == BaseMaterial3D.CULL_DISABLED else ECLAIRAGE.SHADER
		if source.cull_mode == BaseMaterial3D.CULL_FRONT:
			attendu = ECLAIRAGE.SHADER_FRONT
		verifier(mat.shader == attendu,"F7 change les faces visibles : " + s.nom)
	verifier(cutouts == cutouts_source,"Decoupes du modele importe non conservees")
	verifier(doubles == doubles_source,"Faces du modele importe non conservees")
	verifier(cutouts == 1,"Seule la vraie decoupe NeL doit rester active")
	verifier(eclairage.surfaces_base.size() == 105,"Les 105 bases du village doivent etre corrigees")
	var murs := 0
	for s in eclairage.surfaces_base:
		var source: StandardMaterial3D = s.source
		var base: StandardMaterial3D = s.base
		var mode: String = eclairage.configuration.visibilite_materiaux[source.resource_name].mode_alpha
		var attendu := BaseMaterial3D.TRANSPARENCY_DISABLED
		if mode == "MASK":
			attendu = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		elif mode == "BLEND":
			attendu = BaseMaterial3D.TRANSPARENCY_ALPHA
		verifier(base.transparency == attendu,"Mode alpha NeL non respecte : " + source.resource_name)
		verifier(base.cull_mode == source.cull_mode,"Des faces de toiture ont ete retirees")
		verifier(base.albedo_texture == source.albedo_texture,"Texture de base modifiee")
		verifier(source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,"Le materiau partage a ete modifie")
		if source.resource_name.begins_with("g_maisonbase2"):
			murs += 1
			verifier(base.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,"Mur rendu transparent en mode sans lightmaps")
	verifier(murs == 3,"Les trois surfaces de murs signalees doivent etre couvertes")
	for s in eclairage.surfaces:
		if s.nom.begins_with("g_maisonbase2"):
			verifier(not s.lightmap.get_shader_parameter("alpha_test"),"Mur decoupe en mode avec lightmaps")
	var sans_lightmap := 0
	for s in avant:
		if not eclairage.configuration.materiaux.has(s.materiau.resource_name):
			sans_lightmap += 1
			verifier(s.mesh.get_active_material(s.indice) is StandardMaterial3D,"Materiau non LightMap remplace par un shader")
	verifier(sans_lightmap == 14,"14 materiaux non LightMap doivent etre preserves")
	eclairage.activer(false)
	for s in eclairage.surfaces_base:
		verifier(s.mesh.get_active_material(s.indice) == s.base,"F7 ne restaure pas la base corrigee")
	for s in avant:
		verifier(s.mesh.mesh.get_rid() == s.maillage,"Le maillage partage a ete modifie")
	verifier(eclairage.appliquer(village) == 0,"Application repetee non idempotente")
	eclairage.activer(true)
	for s in eclairage.surfaces:
		verifier(s.mesh.get_active_material(s.indice) == s.lightmap,"Reactivation impossible")
	print("ESSAI LIGHTMAPS : %d surfaces, %d sans lightmap preservees, %d alpha test, %d double face, %d echecs" % [
			nombre,sans_lightmap,cutouts,doubles,echecs])
	village.queue_free()
	await process_frame
	var inspection: Node3D = load("res://scenes/silan_village.tscn").instantiate()
	root.add_child(inspection)
	var noeud: Node3D = inspection.get_node("IleDepart")
	verifier(noeud.eclairage.surfaces.size() == 91,"Lightmaps absentes de la scene d'inspection")
	verifier(not noeud.eclairage.actif,"L'inspection doit demarrer en eclairage dynamique")
	var touche := InputEventKey.new()
	touche.keycode = KEY_F7
	touche.pressed = true
	noeud._unhandled_input(touche)
	verifier(noeud.eclairage.actif,"F7 ne reactive pas les lightmaps de la scene")
	noeud._unhandled_input(touche)
	verifier(not noeud.eclairage.actif,"F7 ne revient pas a l'eclairage dynamique de la scene")
	inspection.queue_free()
	await process_frame
	print("ESSAI scene d'inspection et F7 : ",echecs," echecs")
	quit(echecs)

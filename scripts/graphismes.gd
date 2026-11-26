extends Node
class_name Graphismes
# Niveaux de graphismes et mesure des performances : de quoi montrer, chiffres
# a l'appui, ce que Godot tient sur une machine donnee (a comparer avec le
# client NeL de Ryzom sur la meme machine).
#   F3 : panneau des performances (images par seconde, temps d'image, pire
#        image, temps du processeur et de la carte graphique, appels de
#        dessin, triangles, memoire, carte graphique) ;
#   F4 : niveau de graphismes suivant (Bas, Moyen, Haut, Ultra), garde dans
#        user://reglages.cfg ;
#   F5 : banc d'essai : le meme survol de l'ile a chaque niveau (synchro
#        ecran coupee), puis le tableau des resultats, aussi ecrit dans
#        user://banc_essai.txt. F5 pendant le banc : l'arreter.
#   F11 : plein ecran ou fenetre, garde aussi (pour mesurer a la meme
#        taille que Ryzom).
# Un niveau, c'est comme une feuille de style de rechange : les memes objets,
# rendus plus ou moins finement.

@export var joueur: CharacterBody3D
@export var environnement: WorldEnvironment
@export var soleil: DirectionalLight3D
@export var ciel: Node
@export var saisons: Node
@export var decors: Node3D
@export var flore: Node3D
@export var herbe: Node3D

const NIVEAUX := ["Bas", "Moyen", "Haut", "Ultra"]
# echelle : part de la resolution calculee en 3D (le reste agrandi par FSR) ;
# ombre_douceur : 0 ombres dures ... 4 tres douces ; vue : distance de vue (m) ;
# densite : part des buissons, plantes et algues dessines ; lod : seuil des
# niveaux de detail (plus haut = maillages simplifies plus tot) ; herbe :
# rayon du cercle d'herbe dense autour de la camera (m) et ecart entre ses
# touffes (m).
# "Haut" = le rendu de la demo avant ces reglages.
const REGLAGES := {
	"Bas": {"echelle": 0.67, "msaa": Viewport.MSAA_DISABLED, "fxaa": true, "ssao": false, "ssil": false,
			"sdfgi": false, "glow": false, "ombre_taille": 2048, "ombre_douceur": 0, "ombre_distance": 80.0,
			"ombre_4": false, "vue": 600.0, "densite": 0.5, "lod": 3.0,
			"herbe_rayon": 18.0, "herbe_pas": 0.62},
	"Moyen": {"echelle": 0.85, "msaa": Viewport.MSAA_DISABLED, "fxaa": true, "ssao": false, "ssil": false,
			"sdfgi": false, "glow": true, "ombre_taille": 4096, "ombre_douceur": 1, "ombre_distance": 140.0,
			"ombre_4": true, "vue": 1200.0, "densite": 0.75, "lod": 1.5,
			"herbe_rayon": 26.0, "herbe_pas": 0.55},
	"Haut": {"echelle": 1.0, "msaa": Viewport.MSAA_DISABLED, "fxaa": false, "ssao": true, "ssil": false,
			"sdfgi": false, "glow": true, "ombre_taille": 4096, "ombre_douceur": 2, "ombre_distance": 200.0,
			"ombre_4": true, "vue": 4000.0, "densite": 1.0, "lod": 1.0,
			"herbe_rayon": 36.0, "herbe_pas": 0.5},
	"Ultra": {"echelle": 1.0, "msaa": Viewport.MSAA_4X, "fxaa": false, "ssao": true, "ssil": true,
			"sdfgi": true, "glow": true, "ombre_taille": 8192, "ombre_douceur": 4, "ombre_distance": 250.0,
			"ombre_4": true, "vue": 4000.0, "densite": 1.0, "lod": 0.5,
			"herbe_rayon": 48.0, "herbe_pas": 0.45},
}
const FICHIER_REGLAGES := "user://reglages.cfg"
const FICHIER_BANC := "user://banc_essai.txt"
const BANC_CHAUFFE := 2.0        # secondes non mesurees au debut de chaque niveau
const BANC_MESURE := 16.0        # secondes mesurees (un tour de l'ile)

var niveau := "Haut"
var persistant := true           # lire / ecrire les fichiers (pas dans les essais)
var panneau: PanelContainer
var texte: Label
var temps_images: Array[float] = []   # dernieres images (s), pour la pire
var a_jour := 0.0
# Banc d'essai
var banc := false
var banc_niveau := 0
var banc_temps := 0.0
var banc_images: Array[float] = []
var banc_gpu := 0.0              # temps de la carte graphique cumule (ms)
var banc_cpu := 0.0              # temps du processeur pour le rendu (ms)
var banc_resultats: Array[Dictionary] = []
var banc_camera: Camera3D
var avant_banc := {}             # ce qu'on remet a la fin (niveau, synchro, camera, heure)
var resultats_texte := ""
var duree_mesure := BANC_MESURE  # raccourcie par les essais (Engine.set_meta("banc_mesure", s))


func _ready() -> void:
	# Dans les essais (script de SceneTree), ni lecture ni ecriture des
	# fichiers de Ludo, sauf Engine.set_meta("reglages", true).
	persistant = get_tree().get_script() == null or Engine.get_meta("reglages", false)
	duree_mesure = Engine.get_meta("banc_mesure", BANC_MESURE)
	var calque := CanvasLayer.new()
	calque.layer = 5
	add_child(calque)
	panneau = PanelContainer.new()
	panneau.position = Vector2(16, 140)
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.03, 0.05, 0.05, 0.72)
	fond.set_corner_radius_all(6)
	fond.set_content_margin_all(10)
	panneau.add_theme_stylebox_override("panel", fond)
	texte = Label.new()
	texte.add_theme_font_size_override("font_size", 13)
	texte.add_theme_color_override("font_color", Color(0.9, 0.95, 0.9))
	panneau.add_child(texte)
	panneau.visible = false
	calque.add_child(panneau)
	var lu := "Haut"
	if persistant:
		var cfg := ConfigFile.new()
		if cfg.load(FICHIER_REGLAGES) == OK:
			lu = str(cfg.get_value("graphismes", "niveau", "Haut"))
			if cfg.get_value("graphismes", "plein_ecran", false):
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	appliquer(lu if lu in NIVEAUX else "Haut")


func appliquer(nom: String) -> void:
	niveau = nom
	var r: Dictionary = REGLAGES[nom]
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if r["echelle"] < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = r["echelle"]
	vp.msaa_3d = r["msaa"]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if r["fxaa"] else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.mesh_lod_threshold = r["lod"]
	var env := environnement.environment
	env.ssao_enabled = r["ssao"]
	env.ssil_enabled = r["ssil"]
	env.sdfgi_enabled = r["sdfgi"]
	env.glow_enabled = r["glow"]
	RenderingServer.directional_shadow_atlas_set_size(r["ombre_taille"], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(r["ombre_douceur"])
	# Le soleil, et la lune (copie du soleil faite par ciel.gd).
	var lumieres: Array = [soleil]
	if ciel != null and ciel.get("lune") is DirectionalLight3D:
		lumieres.append(ciel.get("lune"))
	for l: DirectionalLight3D in lumieres:
		l.directional_shadow_max_distance = r["ombre_distance"]
		l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if r["ombre_4"] \
				else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if herbe != null:
		herbe.regler(r["herbe_rayon"], r["herbe_pas"])
	joueur.camera.far = r["vue"]
	if banc_camera != null:
		banc_camera.far = r["vue"]
	# Moins de buissons, plantes et algues : on n'en dessine que les premiers
	# (ils ont ete semes au hasard : ce sont des exemplaires pris partout).
	for parent: Node in [decors, flore]:
		if parent == null:
			continue
		for enfant in parent.get_children():
			if enfant is MultiMeshInstance3D and enfant.get_meta("eclaircir", false):
				var mm: MultiMesh = enfant.multimesh
				mm.visible_instance_count = -1 if r["densite"] >= 1.0 else int(mm.instance_count * r["densite"])


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_F3:
			panneau.visible = not panneau.visible
			resultats_texte = ""
			_mesurer_gpu(panneau.visible)
		KEY_F4:
			if banc:
				return
			appliquer(NIVEAUX[(NIVEAUX.find(niveau) + 1) % NIVEAUX.size()])
			_garder()
			joueur.message.emit("Graphismes : %s" % niveau)
		KEY_F5:
			if banc:
				_finir_banc(true)
			else:
				_lancer_banc()
		KEY_F11:
			var plein := not _plein_ecran()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if plein
					else DisplayServer.WINDOW_MODE_WINDOWED)
			_garder()
			joueur.message.emit("Plein écran" if plein else "Fenêtre")


func _plein_ecran() -> bool:
	return DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN


func _garder() -> void:
	if not persistant:
		return
	var cfg := ConfigFile.new()
	cfg.load(FICHIER_REGLAGES)
	cfg.set_value("graphismes", "niveau", niveau)
	cfg.set_value("graphismes", "plein_ecran", _plein_ecran())
	cfg.save(FICHIER_REGLAGES)


func _mesurer_gpu(oui: bool) -> void:
	# Le temps passe par la carte graphique n'est mesure que sur demande
	# (la mesure elle-meme coute un peu).
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), oui)


func _process(delta: float) -> void:
	temps_images.append(delta)
	if temps_images.size() > 240:
		temps_images.remove_at(0)
	if banc:
		_suivre_banc(delta)
	if not panneau.visible:
		return
	a_jour -= delta
	if a_jour > 0.0:
		return
	a_jour = 0.25
	texte.text = _tableau()


func _tableau() -> String:
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	var fps := roundi(Engine.get_frames_per_second())
	var pire := 0.0
	var depuis := 0.0
	for i in range(temps_images.size() - 1, -1, -1):
		pire = maxf(pire, temps_images[i])
		depuis += temps_images[i]
		if depuis > 2.0:
			break
	var taille := vp.get_visible_rect().size
	var lignes: Array[String] = []
	if banc:
		var reste := BANC_CHAUFFE + duree_mesure - banc_temps
		lignes.append("BANC D'ESSAI : %s (%d / %d), encore %d s   ·   F5 : arrêter" % [
				NIVEAUX[banc_niveau], banc_niveau + 1, NIVEAUX.size(), ceili(reste)])
	else:
		lignes.append("Graphismes : %s      F4 : changer    F5 : banc d'essai    F11 : plein écran    F3 : fermer" % niveau)
	lignes.append("%d images/s   ·   %.1f ms par image   ·   pire %.1f ms (2 s)" % [fps, 1000.0 / maxf(fps, 1.0), pire * 1000.0])
	lignes.append("Carte graphique %.1f ms   ·   processeur (rendu) %.1f ms   ·   jeu %.1f ms" % [
			RenderingServer.viewport_get_measured_render_time_gpu(rid),
			RenderingServer.viewport_get_measured_render_time_cpu(rid),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])
	lignes.append("Appels de dessin %d   ·   triangles %s   ·   objets %d" % [
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			_milliers(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	lignes.append("Mémoire vidéo %d Mo   ·   mémoire du jeu %d Mo" % [
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576,
			int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)])
	lignes.append("Image %d×%d, 3D calculée à %d %%   ·   synchro écran : %s" % [
			int(taille.x), int(taille.y), roundi(vp.scaling_3d_scale * 100.0), _synchro()])
	# Virgules decimales a la francaise, mais pas dans le nom de la carte.
	var t := "\n".join(lignes).replace(".", ",")
	t += "\n%s (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name()]
	if resultats_texte != "":
		t += "\n\n" + resultats_texte
	return t


func _milliers(n: int) -> String:
	return ("%.2f M" % (n / 1000000.0)) if n >= 1000000 else ("%d k" % roundi(n / 1000.0))


func _synchro() -> String:
	return "non" if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED else "oui"


# --- Banc d'essai ------------------------------------------------------------

func _lancer_banc() -> void:
	banc = true
	banc_niveau = 0
	banc_temps = 0.0
	banc_images.clear()
	banc_gpu = 0.0
	banc_cpu = 0.0
	banc_resultats.clear()
	resultats_texte = ""
	avant_banc = {"niveau": niveau, "synchro": DisplayServer.window_get_vsync_mode(),
			"heure": ciel.get("heure") if ciel != null else 11.0, "panneau": panneau.visible}
	# Synchro ecran coupee : sinon on mesure la frequence de l'ecran.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	joueur.set_physics_process(false)          # le perso attend, ou qu'il soit
	banc_camera = Camera3D.new()
	get_parent().add_child(banc_camera)
	banc_camera.global_transform = _place_banc(0.0)
	banc_camera.make_current()
	panneau.visible = true
	_mesurer_gpu(true)
	appliquer(NIVEAUX[0])
	_heure_banc()


func _heure_banc() -> void:
	# Meme lumiere pour chaque niveau : 11 h.
	if ciel != null:
		ciel.set("heure", 11.0)


func _place_banc(t: float) -> Transform3D:
	# Un tour de l'ile en BANC_MESURE secondes, a 30 m de haut, en regardant
	# vers l'interieur et un peu devant (lagon, village, collines).
	var a := t * TAU
	var centre := Vector2(0, -15)
	var p := centre + Vector2(cos(a), sin(a)) * 80.0
	var vise := centre + Vector2(cos(a + 0.6), sin(a + 0.6)) * 45.0
	var pos := Vector3(p.x, 30.0, p.y)
	return Transform3D(Basis.looking_at(Vector3(vise.x, 3.0, vise.y) - pos, Vector3.UP), pos)


func _suivre_banc(delta: float) -> void:
	banc_temps += delta
	var mesure := banc_temps - BANC_CHAUFFE
	banc_camera.global_transform = _place_banc(clampf(mesure / duree_mesure, 0.0, 1.0))
	if mesure > 0.0:
		banc_images.append(delta)
		# Ce que la carte graphique a vraiment calcule : si c'est bien moins
		# que la duree de l'image, le reste est de l'attente (affichage,
		# copie vers l'ecran...), pas du rendu.
		var rid := get_viewport().get_viewport_rid()
		banc_gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		banc_cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	if mesure < duree_mesure:
		return
	banc_resultats.append(_bilan_niveau(NIVEAUX[banc_niveau]))
	banc_niveau += 1
	if banc_niveau >= NIVEAUX.size():
		_finir_banc(false)
		return
	banc_temps = 0.0
	banc_images.clear()
	banc_gpu = 0.0
	banc_cpu = 0.0
	appliquer(NIVEAUX[banc_niveau])
	_heure_banc()


func _bilan_niveau(nom: String) -> Dictionary:
	var tri := banc_images.duplicate()
	tri.sort()
	var total := 0.0
	for d in tri:
		total += d
	var n := tri.size()
	# "1 % les plus lentes" : la duree d'image que seules 1 % des images
	# depassent (ce qui se sent comme des a-coups).
	var lent: float = tri[clampi(int(n * 0.99), 0, n - 1)] if n > 0 else 0.0
	# A-coups : images de plus de 50 ms (moins de 20 images/s), qui se voient.
	var acoups := 0
	for d in tri:
		if d > 0.05:
			acoups += 1
	return {"niveau": nom, "images": n, "moyenne": n / maxf(total, 0.001),
			"lentes": 1.0 / maxf(lent, 0.0001), "pire": (tri[n - 1] if n > 0 else 0.0) * 1000.0,
			"gpu": banc_gpu / maxi(n, 1), "cpu": banc_cpu / maxi(n, 1), "acoups": acoups}


func _finir_banc(arrete: bool) -> void:
	banc = false
	if banc_camera != null:
		banc_camera.queue_free()
		banc_camera = null
	joueur.camera.make_current()
	joueur.set_physics_process(true)
	DisplayServer.window_set_vsync_mode(avant_banc.get("synchro", DisplayServer.VSYNC_ENABLED))
	appliquer(avant_banc.get("niveau", "Haut"))
	if ciel != null:
		ciel.set("heure", avant_banc.get("heure", 11.0))
	if arrete:
		resultats_texte = "Banc d'essai arrêté."
		panneau.visible = avant_banc.get("panneau", false)
		_mesurer_gpu(panneau.visible)
		return
	var taille := get_viewport().get_visible_rect().size
	var ecran := DisplayServer.window_get_current_screen()
	var lignes: Array[String] = ["Banc d'essai : %d×%d %s (écran %d à %d Hz), %s, temps : %s" % [
			int(taille.x), int(taille.y), "plein écran" if _plein_ecran() else "fenêtre", ecran,
			roundi(DisplayServer.screen_get_refresh_rate(ecran)), RenderingServer.get_video_adapter_name(),
			saisons.get("meteo") if saisons != null else "?"]]
	for r in banc_resultats:
		lignes.append(("  %-6s %4d images/s en moyenne   ·   1 %% les plus lentes : %d images/s   ·   pire image %.1f ms" % [
				r["niveau"], roundi(r["moyenne"]), roundi(r["lentes"]), r["pire"]]).replace(".", ","))
		lignes.append(("         carte graphique %.1f ms par image   ·   processeur (rendu) %.1f ms   ·   à-coups (> 50 ms) : %d" % [
				r["gpu"], r["cpu"], r["acoups"]]).replace(".", ","))
	resultats_texte = "\n".join(lignes)
	for l in lignes:
		print("BANC ", l)
	if persistant:
		var f := FileAccess.open(FICHIER_BANC, FileAccess.READ_WRITE if FileAccess.file_exists(FICHIER_BANC) else FileAccess.WRITE)
		if f != null:
			f.seek_end()
			f.store_line(Time.get_datetime_string_from_system(false, true))
			for l in lignes:
				f.store_line(l)
			f.store_line("")
			f.close()

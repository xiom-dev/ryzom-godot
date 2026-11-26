extends CanvasLayer
# Mesures a la demande, sans modifier la qualite graphique ni lancer un banc.
var monde: Node3D
var panneau: PanelContainer
var texte: Label
var _temps := 0.0
var _pire_image := 0.0


func _ready() -> void:
	layer = 8
	panneau = PanelContainer.new()
	panneau.name = "Panneau"
	panneau.custom_minimum_size.x = 450
	panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.03, 0.04, 0.05, 0.9)
	fond.set_content_margin_all(10)
	fond.set_corner_radius_all(5)
	panneau.add_theme_stylebox_override("panel", fond)
	texte = Label.new()
	texte.custom_minimum_size.x = 420
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texte.add_theme_font_size_override("font_size", 15)
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panneau.add_child(texte)
	add_child(panneau)
	panneau.visible = false
	get_viewport().size_changed.connect(_positionner)
	_positionner()


func _positionner() -> void:
	panneau.position = Vector2(maxf(16, get_viewport().get_visible_rect().size.x-470), 16)


func mesures() -> Dictionary:
	return {"fps": Engine.get_frames_per_second(), "pire_image_ms": _pire_image*1000,
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS)*1000,
		"physique_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000,
		"appels": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		"memoire_video_mio": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.0,
		"memoire_cpu_mio": Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0,
		"carte": RenderingServer.get_video_adapter_name(),
		"pilote": RenderingServer.get_current_rendering_driver_name(),
		"sans_affichage": DisplayServer.get_name() == "headless"}


func _actualiser() -> void:
	var m := mesures()
	texte.text = ("Performances · F3 pour masquer\n"
		+ "%d FPS · pire image %.1f ms\nCPU traitement %.2f ms · physique %.2f ms\n"
		+ "%d appels de dessin · %d primitives\nMémoire vidéo %.1f Mio · CPU %.1f Mio\n") % [
		m.fps, m.pire_image_ms, m.process_ms, m.physique_ms, m.appels, m.primitives,
		m.memoire_video_mio, m.memoire_cpu_mio]
	if m.sans_affichage:
		texte.text += "Sans affichage : performances GPU non mesurées."
	else:
		texte.text += "%s (%s)\nTemps GPU non mesuré par ce panneau." % [m.carte, m.pilote]
	if is_instance_valid(monde):
		var sol = monde.sol_detail
		texte.text += "\nSol %s · profil %s · %d patches HD" % [
			"détaillé" if sol.detaille else "simplifié", "HD/créatif" if sol.actif else "origine",
			sol.patches_visibles.size()]
		if is_instance_valid(monde.joueur):
			var p: Vector3 = monde.joueur.global_position
			texte.text += "\nPosition %.1f, %.1f, %.1f" % [p.x, p.y, p.z]


func _process(delta: float) -> void:
	if not panneau.visible:
		return
	_temps += delta
	_pire_image = maxf(_pire_image, delta)
	if _temps >= 0.5:
		_actualiser()
		_temps = 0
		_pire_image = 0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		panneau.visible = not panneau.visible
		_temps = 0
		_pire_image = 0
		if panneau.visible:
			_actualiser()
			print("SILAN PERFORMANCES : ", texte.text)
		get_viewport().set_input_as_handled()

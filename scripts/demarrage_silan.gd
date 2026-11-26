extends Node
# Demarrage des exports (fonctionnalite "silan_export" uniquement) : charge le
# dernier .pck d'essai pose dans essais/ a cote de l'executable, puis ouvre la
# scene du jeu. Hors export, la scene principale reste silan_jeu.tscn et ce
# script ne tourne pas.

func _ready() -> void:
	if not OS.has_feature("silan_export"):
		_ouvrir()
		return
	var dossier := OS.get_executable_path().get_base_dir()
	var base := ""
	var f := FileAccess.open(dossier + "/base.txt", FileAccess.READ)
	if f != null:
		base = f.get_as_text().strip_edges()
		f.close()
	var essais := dossier + "/essais"
	var dernier := ""
	if DirAccess.dir_exists_absolute(essais):
		for nom in DirAccess.get_files_at(essais):
			if not nom.ends_with(".pck"):
				continue
			if nom.begins_with("essai-" + base + "-"):
				if nom > dernier:
					dernier = nom
			else:
				print("ESSAI IGNORE : %s (autre base)" % nom)
	if dernier != "":
		var chemin := essais + "/" + dernier
		if ProjectSettings.load_resource_pack(chemin, true):
			print("ESSAI CHARGE : " + dernier)
			DisplayServer.window_set_title("Silan - " + dernier)
		else:
			print("ESSAI : aucun (chargement de %s echoue)" % dernier)
	else:
		print("ESSAI : aucun")
	_ouvrir()

func _ouvrir() -> void:
	# En differe : pas de changement de scene directement dans _ready.
	call_deferred("_changer_scene")

func _changer_scene() -> void:
	get_tree().change_scene_to_file("res://scenes/silan_jeu.tscn")

extends "res://scripts/forage.gd"
# Branche la mecanique existante sur le relief importe. Les tables de
# ressources restent celles du prototype, pas les gisements officiels.
func terrain_de(p: Vector3) -> String:
	var h: float = terrain.hauteur(p.x, p.z)
	if is_nan(h) or Vector2(p.x - 38, p.z + 18).length() < 60.0:
		return ""
	return "collines" if h > 12.0 else "plateau"

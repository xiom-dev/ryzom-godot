extends RefCounted
# Volumes d'eau issus du monde, partages par le controleur et le placement
# des seuls animaux d'essai. Le polygone est dans le plan XZ de l'eau.

static func dans_eau(point: Vector3, zones: Array[Dictionary]) -> bool:
	for zone in zones:
		var local: Vector3 = zone.inverse*point
		if local.y <= 0.15 and Geometry2D.is_point_in_polygon(Vector2(local.x, local.z), zone.polygone):
			return true
	return false

extends Camera3D
# Inspection de toute la carte ; F2 donne une vue d'ensemble, R revient au camp.
var centre := Vector3(38, 5, -18)
var distance := 145.0
var cap := 0.35
var elevation := 0.5
var vitesse := 80.0

func _ready() -> void:
	_actualiser()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		cap -= event.relative.x * 0.004
		elevation = clampf(elevation + event.relative.y * 0.004, -1.4, 1.5)
		_actualiser()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(3.0, distance / 1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(4500.0, distance * 1.15)
		_actualiser()
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_R:
			centre = Vector3(38, 5, -18)
			distance = 145.0
		elif event.keycode == KEY_F2:
			centre = Vector3(-520, 0, -470)
			distance = 2500.0
			elevation = 1.1
		_actualiser()

func _process(delta: float) -> void:
	if not current:
		return
	var mouvement := Input.get_vector("gauche", "droite", "avancer", "reculer")
	if mouvement != Vector2.ZERO:
		var avant := Vector3(-sin(cap), 0, -cos(cap))
		var droite := Vector3(cos(cap), 0, -sin(cap))
		centre += (droite * mouvement.x - avant * mouvement.y) * vitesse * delta * (3.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		_actualiser()

func _actualiser() -> void:
	global_position = centre + Vector3(sin(cap)*cos(elevation), sin(elevation), cos(cap)*cos(elevation)) * distance
	look_at(centre)

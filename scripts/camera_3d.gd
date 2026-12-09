extends SpringArm3D

@export var mouse_sensitivity: float = 0.003
@export var min_pitch_deg: float = -75.0
@export var max_pitch_deg: float = 60.0
@export var invert_y: bool = false

var _pitch: float = 0.0


func _ready() -> void:
	# Cattura il mouse al centro dello schermo (premi Esc per liberarlo)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Assicura che lo SpringArm non ruoti per ereditarietà strana dal player se non voluto
	top_level = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var y_dir := 1.0 if invert_y else -1.0

		# Rotazione orizzontale (yaw) attorno all'asse Y locale dello SpringArm
		rotate_y(-event.relative.x * mouse_sensitivity)

		# Rotazione verticale (pitch) limitata sull'asse X locale
		_pitch += event.relative.y * mouse_sensitivity * y_dir
		_pitch = clamp(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		rotation.x = _pitch

	elif event.is_action_pressed("ui_cancel"):
		# Ripristina il cursore con Esc (o clicca nella finestra per ricatturarlo)
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

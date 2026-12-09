extends CanvasLayer
## Menu di pausa: Esc lo apre e lo chiude. Mette in pausa la scena
## (meteo, contatore del tempo di gioco, particelle, suoni) e libera il cursore.

@onready var _resume: Button = %Riprendi
@onready var _quit: Button = %Esci

var _mouse_before := Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_resume.pressed.connect(resume)
	_quit.pressed.connect(quit_game)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if visible:
			resume()
		else:
			pause()
		get_viewport().set_input_as_handled()


func pause() -> void:
	_mouse_before = Input.mouse_mode
	get_tree().paused = true
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume.grab_focus()


func resume() -> void:
	get_tree().paused = false
	visible = false
	Input.mouse_mode = _mouse_before


func quit_game() -> void:
	# avvisa i nodi (es. il contatore del tempo di gioco) come quando si chiude la finestra
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()

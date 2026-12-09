## Ventana emergente de ayuda (Nivel 1: "usa WASD para moverte").
## Se cierra sola cuando el jugador ya se movió un rato, y no vuelve a salir
## (la bandera se guarda en GameState). Se crea toda por código: solo hay que
## arrastrar un nodo con este script a la sala.
##
## Para volver a verla durante las pruebas: borra el archivo de guardado
## (user://partida.json) o cambia "flag".
class_name TutorialPopup
extends CanvasLayer

@export var text: String = "Muévete con  W  A  S  D\nInteractúa con  E"
@export var flag: String = "tutorial_wasd_visto"  ## "" = se muestra siempre
@export var seconds_moving: float = 1.0           ## Cuánto debe moverse el jugador para cerrarla

const MOVE_ACTIONS := ["move_up", "move_down", "move_left", "move_right"]

var _panel := PanelContainer.new()
var _moved := 0.0
var _closing := false


func _ready() -> void:
	layer = 3
	if flag != "" and GameState.has_flag(flag):
		queue_free()
		return

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	margin.add_child(label)
	_panel.add_child(margin)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	_panel.position.y += 90  # Debajo del HUD


func _process(delta: float) -> void:
	if _closing:
		return
	for action in MOVE_ACTIONS:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			_moved += delta
			break
	if _moved >= seconds_moving:
		_close()


func _close() -> void:
	_closing = true
	if flag != "":
		GameState.set_flag(flag)
	var tween := create_tween()
	tween.tween_property(_panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(queue_free)

## El ÚLTIMO LADRILLO (final del juego). El hijo de Cantuña lo puso a cambio de ser inmortal;
## quitarlo libera el alma de su padre y cierra el paso de los demonios.
##
## Solo se puede quitar después de vencer al diablo mayor (bandera JEFE_DERROTADO, que pone
## el nodo Persistent del jefe con flag_on_done = "jefe_derrotado").
##
## Al quitarlo: bloquea los controles, muestra el mensaje, emite "removed" (conéctalo a tu
## cinemática) y, si hay ending_scene, cambia a esa escena tras ending_delay segundos.
class_name LastBrick
extends WorldObject

## Se emite al retirar el ladrillo: punto de inicio de la cinemática final.
signal removed

## Bandera necesaria para poder quitarlo (vacío = siempre se puede).
@export var required_flag: String = GameState.JEFE_DERROTADO
@export_file("*.tscn") var ending_scene: String = ""  ## Cinemática / créditos (opcional)
@export var ending_delay: float = 2.5

@export_group("Textos")
@export var prompt: String = "Quitar el último ladrillo"
@export var locked_message: String = "El ladrillo no se mueve. El poder del diablo mayor aún lo sostiene."
@export var remove_message: String = "Retiras el último ladrillo... El alma de Cantuña es libre."


func _ready() -> void:
	super()
	interactable.prompt = prompt
	if GameState.has_flag(GameState.LADRILLO_RETIRADO):
		queue_free()


func _default_color() -> Color:
	return Color(0.65, 0.3, 0.2)  # Ladrillo


func _on_interacted(player: Node) -> void:
	if required_flag != "" and not GameState.has_flag(required_flag):
		GameEvents.bus().message.emit(locked_message)
		return

	GameState.set_flag(GameState.LADRILLO_RETIRADO)
	interactable.enabled = false
	var hero := player as Player
	if hero != null:
		hero.controls_enabled = false
	GameEvents.bus().message.emit(remove_message)
	GameEvents.bus().objective_changed.emit("")
	removed.emit()

	# El ladrillo sale de la pared hacia el jugador y se desvanece.
	var tween := create_tween()
	tween.tween_property(self, "position", position + Vector2(0, 8), 0.6)
	tween.tween_property(self, "modulate:a", 0.0, 0.6)
	await tween.finished
	set_solid(false)
	await get_tree().create_timer(ending_delay).timeout

	if ending_scene != "":
		GameState.change_room(ending_scene)
	elif is_instance_valid(hero):
		hero.controls_enabled = true

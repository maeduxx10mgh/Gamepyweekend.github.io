## Puerta entre salas: ida, RETORNO y ATAJOS.
##
## Cómo se conectan dos salas (ejemplo sala central <-> ala izquierda):
##   En sala_central.tscn:  Door  door_id = "central_izq"   target_scene = ala_izquierda.tscn  target_door_id = "izq_entrada"
##   En ala_izquierda.tscn: Door  door_id = "izq_entrada"   target_scene = sala_central.tscn   target_door_id = "central_izq"
## Al cruzar, el jugador aparece junto a la puerta de destino (en spawn_offset).
##
## Atajo (Nivel 3 -> Nivel 2, "regresar sin hacer el laberinto otra vez"):
##   Lado del Nivel 3:  shortcut_flag = "atajo_laberinto"  opens_shortcut = true
##   Lado del Nivel 2:  shortcut_flag = "atajo_laberinto"  opens_shortcut = false
## El lado del Nivel 2 está cerrado hasta que el jugador lo abre desde el Nivel 3.
## Queda abierto para siempre (GameState).
##
## Si target_scene está vacío, la puerta lleva a otra puerta de la MISMA sala (target_door_id).
class_name Door
extends WorldObject

@export_file("*.tscn") var target_scene: String = ""  ## Sala a la que lleva
@export var door_id: String = ""         ## Nombre de ESTA puerta (único en su sala)
@export var target_door_id: String = ""  ## Puerta de la otra sala donde aparece el jugador
@export var spawn_offset: Vector2 = Vector2(0, 32)  ## Dónde aparece el jugador al LLEGAR por aquí
@export var prompt_text: String = "Entrar"

@export_group("Bloqueo")
## Objeto necesario para pasar (vacío = ninguno).
@export var required_item: String = ""  ## "cerbatana", "dardo_fuego" o "agua_bendita"
## Bandera de GameState necesaria para pasar (vacío = ninguna). Ej: "jefe_derrotado".
@export var required_flag: String = ""
@export var locked_message: String = "La puerta está cerrada."

@export_group("Atajo")
@export var shortcut_flag: String = ""   ## Ej: "atajo_laberinto"
@export var opens_shortcut: bool = true  ## true = este lado abre el atajo; false = espera a que lo abran
@export var shortcut_closed_message: String = "Está cerrada desde el otro lado."
@export var shortcut_opened_message: String = "Abriste un atajo hacia el laberinto."


func _ready() -> void:
	super()
	add_to_group("doors")
	interactable.prompt = prompt_text
	if GameState.take_pending_door(door_id):
		_place_player.call_deferred()  # Al final del fotograma: el jugador ya existe


func _default_color() -> Color:
	return Color(0.3, 0.18, 0.08)


## "" si se puede pasar; si no, el mensaje que explica por qué.
func get_lock_message() -> String:
	if required_item != "" and not Inventory.has_item(required_item):
		return locked_message
	if required_flag != "" and not GameState.has_flag(required_flag):
		return locked_message
	if shortcut_flag != "" and not opens_shortcut and not GameState.has_flag(shortcut_flag):
		return shortcut_closed_message
	return ""


func _on_interacted(_player: Node) -> void:
	var lock := get_lock_message()
	if lock != "":
		AudioManager.door_sound(target_scene, true)  # Traqueteo: está cerrada
		GameEvents.bus().message.emit(lock)
		return

	if shortcut_flag != "" and opens_shortcut and not GameState.has_flag(shortcut_flag):
		GameState.set_flag(shortcut_flag)
		GameEvents.bus().message.emit(shortcut_opened_message)

	AudioManager.door_sound(target_scene, false)  # Crujido (pesado si lleva al jefe)
	if target_scene == "":
		_go_to_door_in_this_room()
	else:
		GameState.change_room(target_scene, target_door_id)


## Coloca al jugador al lado de esta puerta, mirando hacia afuera.
func _place_player() -> void:
	var player := WorldObject.find_player(self)
	if player == null:
		return
	player.global_position = global_position + spawn_offset
	if spawn_offset != Vector2.ZERO:
		player.facing = spawn_offset.normalized()


func _go_to_door_in_this_room() -> void:
	for node in get_tree().get_nodes_in_group("doors"):
		if node is Door and node != self and node.door_id == target_door_id:
			node._place_player()
			return
	push_warning("Door '%s': no hay ninguna puerta con door_id = '%s' en esta sala." % [name, target_door_id])

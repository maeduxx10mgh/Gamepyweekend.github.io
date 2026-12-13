## Zona de interacción reutilizable.
## Se agrega como HIJO de cualquier cosa con la que el Player pueda interactuar:
## mesa, cáliz, linterna, tablones, puerta maldita, diablito dormido, etc.
## El objeto en sí (con su sprite y su colisión sólida) es el PADRE; esta zona
## solo marca "aquí se puede pulsar E".
##
## Nodo: Area2D + CollisionShape2D (hazla un poco más grande que el objeto).
class_name Interactable
extends Area2D

## Se emite cuando la interacción tuvo éxito. Conéctala para lo específico
## (iniciar combate, abrir diálogo, encender luz, etc.).
signal interacted(player: Node)
## Se emite cuando falta el objeto requerido.
## (Además, el mensaje sale en pantalla solo: ver GameEvents.bus().message)
signal blocked(player: Node, message: String)

const LAYER_INTERACTABLE := 3  # Capa de físicas 3 = "Interactable"

@export var prompt: String = "Interactuar"  ## Texto que ve el jugador: "[E] <prompt>"
@export var enabled: bool = true            ## false = el Player lo ignora
@export var one_shot: bool = false          ## true = se desactiva tras usarse una vez

@export_group("Objetos")
@export var required_item: String = ""      ## Ej: "dardo_fuego" para quemar madera
@export var locked_message: String = "Te falta algo para hacer esto."
@export var give_item: String = ""          ## Ej: "cerbatana" al recogerla

@export_group("Efectos")
@export var node_to_free: Node              ## Se elimina al interactuar (tablones, maldición...)


func _ready() -> void:
	add_to_group("interactables")
	# Esta zona solo necesita SER detectada, no detectar a nadie.
	collision_layer = 0
	set_collision_layer_value(LAYER_INTERACTABLE, true)
	collision_mask = 0
	monitoring = false

	# Avisa si escribiste mal el id de un objeto en el Inspector.
	_check_item_id(required_item, "required_item")
	_check_item_id(give_item, "give_item")


## Lo llama el Player al pulsar E. Devuelve true si la interacción funcionó.
func interact(player: Node) -> bool:
	if not enabled:
		return false

	# ¿Hace falta un objeto que el jugador aún no tiene?
	if required_item != "" and not Inventory.has_item(required_item):
		blocked.emit(player, locked_message)
		AudioManager.play_sfx("bloqueado")
		GameEvents.bus().message.emit(locked_message)  # El HUD lo muestra en pantalla
		return false

	if give_item != "":
		Inventory.add_item(give_item)

	AudioManager.interact_sound(give_item, get_parent())  # Objeto recogido / interacción
	interacted.emit(player)

	if is_instance_valid(node_to_free):
		node_to_free.queue_free()
	if one_shot:
		enabled = false
	return true


## Si el id no existe en Inventory.INFO, casi seguro es un error de tipeo
## (y el objeto "nunca se consigue" o "nunca abre" sin ningún error visible).
func _check_item_id(id: String, property: String) -> void:
	if id != "" and not Inventory.is_known(id):
		push_warning("Interactable '%s': %s = '%s' no existe en Inventory.INFO" % [name, property, id])

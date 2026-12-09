## Madera / tablones que se queman con el DARDO DE FUEGO (tecla E).
##
## Casos del documento de diseño:
##   - Sala central: madera que bloquea el ala derecha (configuración por defecto).
##   - Nivel 3: al tomar el fuego del cáliz, la salida se bloquea con madera
##       -> appear_with_item = "dardo_fuego" (aparece en cuanto consigues el fuego).
##   - Nivel 5: tablones que tapan la pila de agua bendita, rodeada de 3 diablitos
##       -> guardians = los 3 diablitos, covers = el Pickup de agua bendita.
##
## Una vez quemada, queda quemada para siempre (se guarda en GameState).
## Nodo: Node2D con este script. El resto (colisión, zona de E) se crea solo.
class_name BurnableWood
extends WorldObject

## Se emite al quemarse.
signal burned

## Diablitos que hay que derrotar antes de poder quemarla (Nivel 5).
@export var guardians: Array[Enemy] = []
## Objeto que está DEBAJO: no se ve ni se puede usar hasta quemar la madera (Nivel 5).
@export var covers: Node
## Si no está vacío, la madera aparece solo cuando el jugador consigue este objeto (Nivel 3).
@export var appear_with_item: String = ""  ## "cerbatana", "dardo_fuego" o "agua_bendita"

@export_group("Textos")
@export var prompt: String = "Quemar madera"
@export var locked_message: String = "La madera bloquea el paso. Necesitas fuego para quemarla."
@export var guardians_message: String = "Los diablitos protegen los tablones. ¡Derrótalos primero!"
@export var burn_message: String = "¡El dardo de fuego quema la madera!"
@export var appear_message: String = "¡La salida se bloqueó con madera!"


func _ready() -> void:
	super()
	interactable.prompt = prompt
	interactable.required_item = Inventory.DARDO_FUEGO  # Sin fuego: muestra locked_message
	interactable.locked_message = locked_message

	if GameState.has_flag(GameState.key_for(self)):
		queue_free()  # Ya se quemó en otra visita
		return

	_set_covered(true)
	if appear_with_item != "" and not Inventory.has_item(appear_with_item):
		_set_present(false)
		GameEvents.bus().item_added.connect(_on_item_added)


func _default_color() -> Color:
	return Color(0.45, 0.28, 0.12)  # Marrón madera


func _on_interacted(_player: Node) -> void:
	for guardian in guardians:
		if is_instance_valid(guardian) and not guardian.is_defeated():
			GameEvents.bus().message.emit(guardians_message)
			return

	GameState.set_flag(GameState.key_for(self))
	GameEvents.bus().message.emit(burn_message)
	_set_covered(false)
	burned.emit()
	vanish(Color(1.0, 0.45, 0.1), 0.8)  # Se pone naranja (fuego) y se consume


## Nivel 3: aparece cuando el jugador consigue el objeto (el fuego del cáliz).
func _on_item_added(id: String) -> void:
	if id != appear_with_item:
		return
	GameEvents.bus().item_added.disconnect(_on_item_added)
	_set_present(true)
	GameEvents.bus().message.emit(appear_message)


## Muestra u oculta la madera por completo (sprite, colisión y zona de E).
func _set_present(on: bool) -> void:
	visible = on
	set_solid(on)
	interactable.enabled = on


## Esconde (o libera) lo que está debajo de los tablones.
func _set_covered(on: bool) -> void:
	if not is_instance_valid(covers):
		return
	if covers is CanvasItem:
		covers.visible = not on
	var nodes: Array[Node] = [covers]
	nodes.append_array(covers.find_children("*", "Area2D", true, false))
	for node in nodes:
		if node is Interactable:
			node.enabled = not on

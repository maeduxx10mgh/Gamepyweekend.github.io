## Diablito OBLIGATORIO del Nivel 3: está fuera de la pantalla y, cuando el jugador baja
## la escalera con el fuego del cáliz, entra caminando y empieza el combate.
##
## USO: pon un diablito FUERA de la pantalla, cambia el script de su raíz por este y
## asigna en trigger_point un Marker2D al pie de la escalera.
## PARA QUE SEA OBLIGATORIO: en la BurnableWood de la salida (appear_with_item = "dardo_fuego")
## agrega este diablito a "guardians": la madera no se quema hasta derrotarlo.
##
## Después de llegar se comporta como un AmbushDevil.
class_name ArrivingDevil
extends AmbushDevil

@export var trigger_point: Node2D  ## Al acercarse el jugador aquí, aparece el diablito
@export var trigger_radius: float = 48.0
@export var appear_with_item: String = Inventory.DARDO_FUEGO
@export var arrive_seconds: float = 1.2
@export var stop_distance: float = 40.0  ## A qué distancia del jugador se detiene

var _arrived := false
var _arriving := false


func _ready() -> void:
	super()
	if trigger_point == null:
		push_warning("ArrivingDevil '%s': falta asignar trigger_point." % name)
	_set_present(false)


func _physics_process(delta: float) -> void:
	if _arrived:
		super(delta)
		return
	if _arriving or trigger_point == null:
		return
	var player := WorldObject.find_player(self)
	if player == null or not player.controls_enabled:
		return
	if not Inventory.has_item(Inventory.CERBATANA) or not Inventory.has_item(appear_with_item):
		return
	if player.global_position.distance_to(trigger_point.global_position) <= trigger_radius:
		_arrive(player)


func _arrive(player: Player) -> void:
	_arriving = true
	player.controls_enabled = false  # Mira cómo llega
	visible = true
	GameEvents.bus().message.emit(alert_message)

	var from_player := player.global_position.direction_to(global_position)
	var tween := create_tween()
	tween.tween_property(self, "global_position", player.global_position + from_player * stop_distance, arrive_seconds)
	await tween.finished

	_set_present(true)
	_arrived = true
	_armed = false  # Este primer combate lo empezamos aquí
	player.controls_enabled = true
	_on_interacted(player)


## Fuera de escena: invisible, sin colisión y sin zona de E.
func _set_present(on: bool) -> void:
	visible = on
	set_collision_layer_value(Player.LAYER_WORLD, on)
	var interactable := get_node_or_null("Interactable") as Interactable
	if interactable != null:
		interactable.enabled = on

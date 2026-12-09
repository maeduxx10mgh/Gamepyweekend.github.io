## Diablito que ataca SOLO cuando el jugador entra en su zona de detección (Nivel 2).
## El combate en sí es el de siempre (enemy.gd + combat_manager.gd).
##
## Casos del documento de diseño:
##   - Los TRES diablitos del laberinto: zona redonda (detection_radius).
##       El Player puede rodearlos sin entrar en la zona, o pelear.
##   - El diablito OBLIGATORIO del final: zona rectangular (zone_size) que tape
##       todo el ancho del pasillo, para que no se pueda esquivar.
##
## USO: en la sala, pon un diablito (DiablitoRojo.tscn, devil.tscn...) y cambia el script
## de su nodo raíz por este. Con un hijo Persistent no reaparece una vez derrotado.
##
## Si el jugador pierde, vuelve al último punto fuera de la zona (así no puede pasar de largo).
## Sin cerbatana no ataca (el jugador no tendría cómo defenderse).
class_name AmbushDevil
extends Enemy

@export var detection_radius: float = 64.0  ## Zona redonda, en px
## Si no es (0, 0), la zona es un rectángulo de este tamaño (y se ignora detection_radius).
@export var zone_size: Vector2 = Vector2.ZERO
@export var alert_message: String = "¡Un diablito te descubrió!"

var _player: Player = null
var _armed: bool = true  # false = ya atacó; se rearma cuando el jugador sale de la zona
var _safe_position := Vector2.ZERO
var _has_safe_position := false


func _physics_process(_delta: float) -> void:
	if is_defeated():
		return
	if not is_instance_valid(_player):
		_player = WorldObject.find_player(self)
		if _player == null:
			return

	if not _is_in_zone(_player.global_position):
		_armed = true
		_safe_position = _player.global_position
		_has_safe_position = true
		return

	# controls_enabled = false significa que ya está en combate, cayendo, en un diálogo...
	if _armed and _player.controls_enabled and Inventory.has_item(Inventory.CERBATANA):
		_armed = false
		GameEvents.bus().message.emit(alert_message)
		_on_interacted(_player)  # Lo mismo que pulsar E: empieza el combate


## El jugador perdió: el diablito se recupera y el jugador retrocede fuera de la zona.
func reset() -> void:
	super()
	if is_instance_valid(_player) and _has_safe_position:
		_player.global_position = _safe_position


func _is_in_zone(point: Vector2) -> bool:
	if zone_size != Vector2.ZERO:
		return Rect2(global_position - zone_size / 2.0, zone_size).has_point(point)
	return global_position.distance_to(point) <= detection_radius

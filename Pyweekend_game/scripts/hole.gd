## Hueco en el suelo (Nivel 4). Si el jugador lo pisa, cae y vuelve a aparecer
## en respawn_point (o donde empezó en esta sala si no hay ninguno).
##
## Nodo: Area2D con este script. Si no tiene CollisionShape2D, crea una de tamaño size.
## Si no tiene sprite, dibuja un rectángulo negro (en la sala oscura casi no se ve: esa es la idea).
class_name Hole
extends Area2D

@export var size: Vector2 = Vector2(32, 32)
@export var respawn_point: Node2D  ## Un Marker2D en un lugar seguro. Vacío = inicio de la sala
@export var fall_message: String = "¡Caíste en un hueco! Vuelves a la entrada de la sala."
@export var fall_seconds: float = 0.5

var _start_position := Vector2.ZERO
var _has_start := false


func _ready() -> void:
	if find_children("*", "CollisionShape2D", false, false).is_empty():
		add_child(WorldObject._rect_shape(size))
	# Solo detecta al jugador; nadie lo detecta a él.
	collision_layer = 0
	collision_mask = 0
	set_collision_mask_value(Player.LAYER_PLAYER, true)
	monitorable = false
	body_entered.connect(_on_body_entered)
	queue_redraw()

	# Un fotograma después, el jugador ya está en su sitio (las puertas lo mueven al cargar).
	await get_tree().process_frame
	var player := WorldObject.find_player(self)
	if player != null:
		_start_position = player.global_position
		_has_start = true


func _draw() -> void:
	for child in get_children():
		if child is Sprite2D or child is AnimatedSprite2D or child is Polygon2D:
			return
	draw_rect(Rect2(-size / 2.0, size), Color(0.02, 0.02, 0.02))


func _on_body_entered(body: Node2D) -> void:
	var player := body as Player
	if player == null or player.has_meta("falling"):
		return
	player.set_meta("falling", true)
	player.controls_enabled = false
	GameEvents.bus().message.emit(fall_message)

	# Cae: se encoge y se desvanece hacia el centro del hueco.
	var tween := create_tween().set_parallel()
	tween.tween_property(player, "global_position", global_position, fall_seconds)
	tween.tween_property(player, "scale", Vector2(0.2, 0.2), fall_seconds)
	tween.tween_property(player, "modulate:a", 0.0, fall_seconds)
	await tween.finished

	if is_instance_valid(respawn_point):
		player.global_position = respawn_point.global_position
	elif _has_start:
		player.global_position = _start_position
	player.scale = Vector2.ONE
	player.modulate.a = 1.0
	player.controls_enabled = true
	player.remove_meta("falling")

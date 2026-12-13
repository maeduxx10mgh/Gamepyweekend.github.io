## Jugador (hijo de Cantuña) - vista top-down 2D.
## Hace 3 cosas: moverse (WASD + diagonales), chocar con lo sólido e interactuar (E).
##
## Nodos requeridos (ya listos en scenes/player.tscn):
##   Player (CharacterBody2D)
##   ├─ CollisionShape2D            -> colisión del cuerpo (pequeña, a la altura de los pies)
##   ├─ InteractionArea (Area2D)    -> "mano" que detecta Interactables delante del jugador
##   │   └─ CollisionShape2D
##   ├─ PromptLabel (Label)         -> muestra "[E] Recoger cerbatana"
##   └─ AnimatedSprite2D (opcional) -> animaciones "Quieto_<Dir>" y "Correr_<Dir>"
##                                     con <Dir> = Abajo | Arriba | Der | Izq
class_name Player
extends CharacterBody2D

## Para HUDs propios: texto de interacción actual ("" = no hay nada cerca).
signal prompt_changed(text: String)

@export var speed: float = 140.0          ## Velocidad en px/seg
@export var interact_reach: float = 20.0  ## Qué tan lejos "alcanza" la mano (px)

# Capas de físicas 
const LAYER_WORLD := 1         # Paredes, mesas, madera, diablitos... todo lo SÓLIDO
const LAYER_PLAYER := 2        # El propio jugador
const LAYER_INTERACTABLE := 3  # Zonas Interactable

# Acciones de input (TODAS las teclas del juego viven aquí).
# Se crean solas si no existen en Project Settings.
const ACTIONS := {
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"interact": [KEY_E],
	# Combate por turnos (las usa combat_manager.gd)
	"combat_dart": [KEY_1, KEY_KP_1],    # Lanzar dardo
	"combat_poncho": [KEY_2, KEY_KP_2],  # Cubrirse con el poncho
	"combat_fire": [KEY_3, KEY_KP_3],    # Dardo de fuego (si está desbloqueado)
	"combat_water": [KEY_4, KEY_KP_4],   # Agua bendita (si la tiene)
}

## Ponlo en false durante combates, diálogos, ventanas de tutorial o cinemáticas.
var controls_enabled: bool = true
## Última dirección en la que miró el jugador (útil para animaciones).
var facing: Vector2 = Vector2.DOWN

var _target: Interactable = null  # Interactable más cercano al alcance (o null)

@onready var _interaction_area: Area2D = $InteractionArea
@onready var _prompt_label: Label = $PromptLabel
@onready var _sprite := get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D  # opcional


func _ready() -> void:
	_setup_input_actions()
	_setup_physics()
	_prompt_label.hide()


func _physics_process(_delta: float) -> void:
	# --- Movimiento ---
	# get_vector() ya normaliza: en diagonal NO se mueve más rápido.
	var direction := Vector2.ZERO
	if controls_enabled:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if direction != Vector2.ZERO:
		facing = direction
		# La "mano" se coloca delante. Se actualiza aunque una pared bloquee el paso,
		# así puedes "mirar" hacia una mesa pegada a ti.
		_interaction_area.position = facing * interact_reach

	velocity = direction * speed
	move_and_slide()  # Choca y se desliza por las paredes
	AudioManager.footstep(self)  # Pasos: solo si se movió de verdad y tiene el control

	_update_animation(direction != Vector2.ZERO)
	_update_target()


func _unhandled_input(event: InputEvent) -> void:
	if controls_enabled and event.is_action_pressed("interact") and is_instance_valid(_target):
		get_viewport().set_input_as_handled()
		_target.interact(self)


## Elige la animación según hacia dónde mira y si se mueve: "Correr_Der", "Quieto_Abajo"...
## Si la escena no tiene AnimatedSprite2D (ej: el placeholder) no hace nada.
func _update_animation(is_moving: bool) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return

	var dir: String
	if absf(facing.x) >= absf(facing.y):  # En diagonal gana el lado (se ve mejor el perfil)
		dir = "Der" if facing.x > 0.0 else "Izq"
	else:
		dir = "Abajo" if facing.y > 0.0 else "Arriba"

	var anim := StringName(("Correr_" if is_moving else "Quieto_") + dir)
	if not _sprite.sprite_frames.has_animation(anim):
		return  # Nombre mal escrito en el SpriteFrames: no rompemos el juego
	if _sprite.animation != anim or not _sprite.is_playing():
		_sprite.play(anim)


## Elige el Interactable más cercano a la "mano" y actualiza el texto de ayuda.
func _update_target() -> void:
	var best: Interactable = null
	var best_dist := INF

	if controls_enabled:
		for area in _interaction_area.get_overlapping_areas():
			var candidate := area as Interactable
			if candidate == null or not candidate.enabled or candidate.is_queued_for_deletion():
				continue
			var dist := _interaction_area.global_position.distance_squared_to(candidate.global_position)
			if dist < best_dist:
				best = candidate
				best_dist = dist

	if best == _target:
		return  # Sin cambios, no hacemos nada

	_target = best
	var text := "" if best == null else "[E] " + best.prompt
	_prompt_label.text = text
	_prompt_label.visible = text != ""
	prompt_changed.emit(text)


## Configura capas/máscaras por código para evitar errores de configuración en el editor.
func _setup_physics() -> void:
	motion_mode = MOTION_MODE_FLOATING  # Modo top-down (sin gravedad ni "suelo")

	# El cuerpo está en la capa Player y choca SOLO con lo sólido (capa World).
	collision_layer = 0
	set_collision_layer_value(LAYER_PLAYER, true)
	collision_mask = 0
	set_collision_mask_value(LAYER_WORLD, true)

	# La mano solo detecta Interactables y nadie la detecta a ella.
	_interaction_area.collision_layer = 0
	_interaction_area.collision_mask = 0
	_interaction_area.set_collision_mask_value(LAYER_INTERACTABLE, true)
	_interaction_area.monitorable = false


## Crea las teclas por código solo si no las definiste en Project Settings > Input Map.
func _setup_input_actions() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key  # Física: WASD funciona igual en cualquier teclado
			InputMap.action_add_event(action, ev)

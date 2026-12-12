## Misión que se muestra arriba a la izquierda al entrar en una sala, con PISTAS solo
## cuando el jugador se atasca.
##
## USO: agrega uno o varios Node con este script a la sala. Se muestra el PRIMERO
## (en el orden del árbol de escena) que todavía no está cumplido. Así una sala puede
## dar una misión distinta según cómo va la partida. Ej. en la sala central:
##   1) "Explora el ala izquierda"          hide_when_item = "dardo_fuego"
##   2) "Quema la madera del ala derecha"   hide_when_flag = "<clave de la madera>"
##   3) "Rompe la maldición de la puerta"   hide_when_flag = "maldicion_rota"
## Se actualiza al cargar la sala, cada vez que el jugador consigue un objeto y cuando cambia una bandera.
##
## PISTAS (ayudan, pero no resuelven: que sean sugerencias, no instrucciones):
##   - hints:        si el jugador pasa hint_delay segundos (2 min) sin avanzar, sale la
##                   siguiente. Solo cuenta el tiempo en que puede caminar (no los combates).
##   - combat_hints: cada LOSSES_FOR_HINT combates perdidos, sale la siguiente. Si la
##                   misión no tiene, se usan DEFAULT_COMBAT_HINTS.
##   - El aro animado (assets/tiles/Aros indicadores.png) señala hint_target SOLO con la
##     última pista de exploración: es el último recurso.
## Al cumplir la misión todo vuelve a cero.
class_name RoomObjective
extends Node

const RING_TEXTURE := "res://assets/tiles/Aros indicadores.png"
const RING_FRAMES := 5      # Los 5 aros de la primera fila (de grande a pequeño)
const LOSSES_FOR_HINT := 2  # Combates perdidos antes de cada pista de combate

const DEFAULT_COMBAT_HINTS: Array[String] = [
	"Cuando un diablito toma aire antes de golpear, el poncho de tu padre vale más que cualquier dardo.",
	"No todos los turnos son para atacar: uno bien cubierto también acerca la victoria.",
]

@export_multiline var text: String = ""   ## Texto de la misión ("" = ocultar la misión)
@export var hide_when_item: String = ""    ## Cumplida cuando el jugador tiene este objeto
@export var hide_when_flag: String = ""    ## Cumplida cuando existe esta bandera de GameState

@export_group("Pistas")
@export var hints: Array[String] = []         ## Pistas de exploración, de la más vaga a la más clara
@export var combat_hints: Array[String] = []  ## Pistas al perder combates (vacío = las de por defecto)
@export var hint_delay: float = 120.0         ## Segundos sin avanzar antes de cada pista de exploración
@export var hint_target: Node2D               ## Lo que señala el aro con la última pista. Vacío = sin aro

# Solo los usa el PRIMER RoomObjective de la sala (el "líder"), que controla a los demás.
var _active: RoomObjective = null
var _stuck_seconds := 0.0
var _hints_shown := 0
var _losses := 0
var _combat_hints_shown := 0
var _current_hint := ""
var _ring: AnimatedSprite2D = null


func _ready() -> void:
	add_to_group("room_objectives")
	GameEvents.bus().item_added.connect(_on_progress)
	GameEvents.bus().flag_changed.connect(_on_progress)  # Misiones con hide_when_flag
	_refresh.call_deferred()  # Al final del fotograma: el HUD ya está escuchando
	_connect_combat.call_deferred()


func is_done() -> bool:
	if hide_when_item != "" and Inventory.has_item(hide_when_item):
		return true
	if hide_when_flag != "" and GameState.has_flag(hide_when_flag):
		return true
	return false


func _on_progress(_id: String) -> void:
	_refresh.call_deferred()  # Después de que los demás scripts reaccionen al mismo evento


func _is_leader() -> bool:
	if not is_inside_tree():
		return false
	var all := get_tree().get_nodes_in_group("room_objectives")
	return not all.is_empty() and all[0] == self


## Solo el primer RoomObjective de la sala decide qué se muestra (evita que se pisen).
func _refresh() -> void:
	if not _is_leader():
		return
	var next: RoomObjective = null
	for node in get_tree().get_nodes_in_group("room_objectives"):
		if node is RoomObjective and not node.is_done():
			next = node
			break
	if next != _active:  # Misión nueva (o la primera): las pistas empiezan de cero
		_active = next
		_stuck_seconds = 0.0
		_hints_shown = 0
		_losses = 0
		_combat_hints_shown = 0
		_current_hint = ""
		_hide_ring()
	_show_objective()


func _show_objective() -> void:
	if _active == null:
		GameEvents.bus().objective_changed.emit("")
		return
	var shown := _active.text
	if _current_hint != "":
		var hint := "Pista: " + _current_hint
		shown = hint if shown == "" else shown + "\n" + hint
	GameEvents.bus().objective_changed.emit(shown)


func _give_hint(hint: String) -> void:
	_current_hint = hint
	GameEvents.bus().message.emit(hint)
	_show_objective()


# ---------------------------------------------------------------------------
# DISPARADORES: tiempo atascado y combates perdidos
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _active == null or _hints_shown >= _active.hints.size() or not _is_leader():
		return
	var player := WorldObject.find_player(self)
	if player == null or not player.controls_enabled:
		return  # En combate, cayendo, leyendo... no cuenta como "atascado"
	_stuck_seconds += delta
	if _stuck_seconds < _active.hint_delay * (_hints_shown + 1):
		return
	_hints_shown += 1
	_give_hint(_active.hints[_hints_shown - 1])
	if _hints_shown == _active.hints.size():
		_show_ring(_active.hint_target)  # Último recurso


func _connect_combat() -> void:
	if not is_inside_tree():
		return
	var manager := get_tree().get_first_node_in_group("combat_manager")
	if manager != null and manager.has_signal("combat_lost"):
		manager.combat_lost.connect(_on_combat_lost)


## Cada derrota (también cada "Rejugar" del combate animado). Huir no cuenta.
func _on_combat_lost() -> void:
	if not _is_leader() or _active == null:
		return
	_losses += 1
	if _losses % LOSSES_FOR_HINT != 0:
		return
	var list: Array[String] = _active.combat_hints if not _active.combat_hints.is_empty() else DEFAULT_COMBAT_HINTS
	if _combat_hints_shown >= list.size():
		_give_hint(list[list.size() - 1])  # Ya salieron todas: repite la última
		return
	_combat_hints_shown += 1
	_give_hint(list[_combat_hints_shown - 1])


# ---------------------------------------------------------------------------
# ARO INDICADOR
# ---------------------------------------------------------------------------

func _show_ring(target: Node2D) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	if not is_instance_valid(_ring):  # Puede haberse borrado junto con su objetivo (madera quemada)
		_ring = _make_ring()
	if _ring.get_parent() != target:
		if _ring.get_parent() != null:
			_ring.get_parent().remove_child(_ring)
		target.add_child(_ring)
	_ring.visible = true
	_ring.play("pulso")


func _hide_ring() -> void:
	if is_instance_valid(_ring):
		_ring.visible = false


func _exit_tree() -> void:
	if is_instance_valid(_ring) and _ring.get_parent() != null and _ring.get_parent() != self:
		_ring.queue_free()  # Vive dentro del objetivo señalado: lo limpiamos al salir


## Aro que se encoge en bucle (5 cuadros de 32x32). Lleva su propia luz para verse en salas oscuras.
func _make_ring() -> AnimatedSprite2D:
	var frames := SpriteFrames.new()
	frames.add_animation("pulso")
	frames.set_animation_speed("pulso", 8.0)
	frames.set_animation_loop("pulso", true)
	var sheet: Texture2D = load(RING_TEXTURE)
	for i in RING_FRAMES:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(i * 32, 0, 32, 32)
		frames.add_frame("pulso", atlas)
	var ring := AnimatedSprite2D.new()
	ring.name = "AroPista"
	ring.sprite_frames = frames
	ring.scale = Vector2(1.5, 1.5)
	ring.z_index = 20
	var glow := PointLight2D.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color.WHITE)
	gradient.set_color(1, Color(1, 1, 1, 0))
	var light_texture := GradientTexture2D.new()
	light_texture.gradient = gradient
	light_texture.fill = GradientTexture2D.FILL_RADIAL
	light_texture.fill_from = Vector2(0.5, 0.5)
	light_texture.fill_to = Vector2(1.0, 0.5)
	glow.texture = light_texture
	glow.texture_scale = 0.6
	glow.energy = 0.7
	glow.color = Color(1.0, 0.9, 0.4)
	ring.add_child(glow)
	return ring

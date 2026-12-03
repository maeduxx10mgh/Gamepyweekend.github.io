## Combate por turnos (versión base).
##
## REGLAS (según el documento de diseño):
##   - Cada turno el jugador elige UNA acción:
##       [1] Dardo normal     -> necesita la cerbatana. Quita 1 golpe al enemigo.
##       [2] Poncho           -> bloquea por completo el siguiente ataque del enemigo.
##       [3] Dardo de fuego   -> solo aparece cuando el jugador lo desbloquea (cáliz).
##   - Después ataca el enemigo (si no te cubriste con el poncho, pierdes vida).
##   - Ganas cuando el enemigo se queda sin golpes; pierdes si te quedas sin vida.
##
## USO: arrastra scenes/combat_manager.tscn a cada nivel. Los Enemy lo encuentran solos.
## Los números (vida, retraso) son valores de PRUEBA: ajústalos en el Inspector.
class_name CombatManager
extends CanvasLayer

## El combate empezó contra este enemigo.
signal combat_started(enemy: Enemy)
## Empieza un turno del jugador (turn = 1, 2, 3...). Útil para tutoriales.
signal turn_started(turn: int)
## El combate terminó. won = true si ganó el jugador.
signal combat_finished(won: bool)

## Estados del combate. Un "enum" es una lista de nombres que Godot guarda como números:
## así escribimos State.PLAYER_TURN en vez de un 1 que nadie entiende.
enum State { IDLE, PLAYER_TURN, ENEMY_TURN }

const DART_DAMAGE := 1       # Golpes que quita el dardo normal
const FIRE_DART_DAMAGE := 1  # Golpes que quita el dardo de fuego (más adelante: x2 contra el jefe azul)

@export var player_max_hp: int = 3       ## Vida del jugador en cada combate
@export var turn_delay: float = 0.8      ## Segundos de pausa entre acciones (para poder leer)
## Texto de ayuda por turno: el elemento 0 se muestra en el turno 1, etc.
## Úsalo en el tutorial del Nivel 1. Vacío = solo dice "Tu turno."
@export var turn_hints: Array[String] = []

var state: State = State.IDLE

var _enemy: Enemy = null
var _player: Player = null
var _player_hp: int = 0
var _turn: int = 0
var _blocking: bool = false  # true = el jugador se cubre con el poncho en este turno

# "%Nombre" = nodo con nombre único en la escena (se puede mover de sitio sin romper el script).
@onready var _panel: Control = %Panel
@onready var _status_label: Label = %StatusLabel
@onready var _log_label: Label = %LogLabel
@onready var _options_label: Label = %OptionsLabel


func _ready() -> void:
	add_to_group("combat_manager")  # Así los Enemy nos encuentran sin referencias manuales
	_panel.hide()


# ---------------------------------------------------------------------------
# INICIO Y FIN
# ---------------------------------------------------------------------------

## Lo llama el Enemy cuando el jugador interactúa con él.
func start_combat(enemy: Enemy, player: Player) -> void:
	if state != State.IDLE or enemy == null or player == null:
		return  # Ya hay un combate en curso (o faltan datos)

	_enemy = enemy
	_player = player
	_player_hp = player_max_hp
	_turn = 0
	_player.controls_enabled = false  # El jugador no camina mientras combate
	_panel.show()
	combat_started.emit(enemy)
	_start_player_turn()


## Cierra el combate. Usa "await" para pausar unos segundos (y que se alcance a leer
## el resultado) sin congelar el juego.
func _end_combat(won: bool) -> void:
	state = State.ENEMY_TURN  # Sigue bloqueando teclas durante la pausa final
	if won:
		_say("¡Derrotaste a %s!" % _enemy.enemy_name)
	else:
		_say("%s te derrotó... ¡Inténtalo de nuevo!" % _enemy.enemy_name)
	await _wait()

	var enemy := _enemy
	_enemy = null
	if is_instance_valid(enemy):
		if won:
			enemy.defeat()
		else:
			enemy.reset()

	_panel.hide()
	if is_instance_valid(_player):
		_player.controls_enabled = true
	state = State.IDLE
	combat_finished.emit(won)


# ---------------------------------------------------------------------------
# TURNO DEL JUGADOR
# ---------------------------------------------------------------------------

func _start_player_turn() -> void:
	state = State.PLAYER_TURN
	_turn += 1
	_blocking = false
	_say(turn_hints[_turn - 1] if _turn <= turn_hints.size() else "Tu turno.")
	_refresh_ui()
	turn_started.emit(_turn)


## _unhandled_input recibe las teclas que nadie más usó. Solo nos interesan
## durante el turno del jugador (en el turno enemigo se ignoran).
func _unhandled_input(event: InputEvent) -> void:
	if state != State.PLAYER_TURN:
		return

	if event.is_action_pressed("combat_dart"):
		_throw_dart("Dardo", Inventory.CERBATANA, DART_DAMAGE)
	elif event.is_action_pressed("combat_poncho"):
		_use_poncho()
	elif event.is_action_pressed("combat_fire"):
		_throw_dart("Dardo de fuego", Inventory.DARDO_FUEGO, FIRE_DART_DAMAGE)


## Lanza un dardo. required_item es lo que hace falta tener para poder usarlo.
func _throw_dart(weapon: String, required_item: String, damage: int) -> void:
	if not Inventory.has_item(required_item):
		_say("Aún no tienes: %s." % Inventory.get_display_name(required_item))
		return  # No gasta el turno

	state = State.ENEMY_TURN  # Bloquea más teclas mientras se resuelve el turno
	_enemy.take_hit(damage)
	_say("Lanzas un %s. ¡Impacto!" % weapon.to_lower())
	_refresh_ui()
	await _wait()

	if _enemy.is_defeated():
		_end_combat(true)
	else:
		_enemy_turn()


## El poncho gasta el turno, pero anula el siguiente ataque.
func _use_poncho() -> void:
	state = State.ENEMY_TURN
	_blocking = true
	_say("Te cubres con el poncho.")
	_refresh_ui()
	await _wait()
	_enemy_turn()


# ---------------------------------------------------------------------------
# TURNO DEL ENEMIGO
# ---------------------------------------------------------------------------

func _enemy_turn() -> void:
	if _blocking:
		_say("¡El poncho bloquea el ataque de %s!" % _enemy.enemy_name)
	else:
		_player_hp = maxi(_player_hp - _enemy.attack_damage, 0)
		_say("%s te ataca (-%d de vida)." % [_enemy.enemy_name, _enemy.attack_damage])
	_blocking = false
	_refresh_ui()
	await _wait()

	if _player_hp <= 0:
		_end_combat(false)
	else:
		_start_player_turn()


# ---------------------------------------------------------------------------
# PANTALLA
# ---------------------------------------------------------------------------

## Pausa sin congelar el juego. "await" detiene SOLO esta función hasta que el
## temporizador termine; el resto del juego sigue funcionando.
func _wait() -> void:
	await get_tree().create_timer(turn_delay).timeout


func _say(text: String) -> void:
	_log_label.text = text


## Redibuja la vida de ambos y las opciones disponibles.
func _refresh_ui() -> void:
	if _enemy == null:
		return
	_status_label.text = "%s  Vida %d/%d        Tú  Vida %d/%d" % [
		_enemy.enemy_name, _enemy.hits_left(), _enemy.hits_to_defeat, _player_hp, player_max_hp]
	_options_label.text = _options_text() if state == State.PLAYER_TURN else ""


## Arma el texto "[1] Dardo   [2] Poncho   [3] Dardo de fuego" según lo desbloqueado.
## Así el dardo de fuego APARECE en el menú en cuanto el jugador lo consigue.
func _options_text() -> String:
	var options := PackedStringArray()
	if Inventory.has_item(Inventory.CERBATANA):
		options.append("[1] Dardo")
	options.append("[2] Poncho")
	if Inventory.has_item(Inventory.DARDO_FUEGO):
		options.append("[3] Dardo de fuego")
	return "   ".join(options)

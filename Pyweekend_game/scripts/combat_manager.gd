## Combate por turnos (versión base).
##
## REGLAS (según el documento de diseño):
##   - Cada turno el jugador elige UNA acción:
##       [1] Dardo normal     -> necesita la cerbatana. Quita 1 golpe al enemigo.
##       [2] Poncho           -> bloquea por completo el siguiente ataque del enemigo.
##       [3] Dardo de fuego   -> solo aparece cuando el jugador lo desbloquea (cáliz).
##       [4] Agua bendita     -> solo aparece cuando el jugador tiene la botella (no se gasta).
##   - Algunos enemigos reciben DOBLE daño del arma correcta (ver color_devil.gd).
##   - Después ataca el enemigo (si no te cubriste con el poncho, pierdes vida).
##   - Ganas cuando el enemigo se queda sin golpes; pierdes si te quedas sin vida.
##
## DOS MODOS (se elige solo):
##   - ANIMADO: pantalla completa de scripts/combat/combat_ui.gd (reglas en turn_combat.gd,
##     vida en PlayerStats). Se usa si existen las imágenes que necesita (ver UI_ASSETS).
##   - CLÁSICO: el panel de texto de abajo, por golpes. Es el de reserva si faltan imágenes.
## Los dos terminan igual: enemy.defeat() / enemy.reset() y las señales combat_started/combat_finished.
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
## El jugador cayó derrotado (también cada vez que pulsa "Rejugar"). Huir no cuenta.
## Lo usa room_objective.gd para dar pistas tras varias derrotas.
signal combat_lost

## Estados del combate. Un "enum" es una lista de nombres que Godot guarda como números:
## así escribimos State.PLAYER_TURN en vez de un 1 que nadie entiende.
enum State { IDLE, PLAYER_TURN, ENEMY_TURN }

## Imágenes sin las que el combate animado no se ve bien. Si falta alguna, se usa el modo clásico.
const UI_ASSETS := [
	"env/battle_bg.png", "fx/dart.png", "fx/dart_fire.png", "fx/flask.png", "fx/holy_splash.png",
	"fx/impact.png", "fx/scare.png", "fx/flame.png", "fx/shield.png",
]
const UI_ASSETS_DIR := "res://assets/sprites/"
const UI_FONT := "res://assets/fonts/pixelcraft.ttf"

const DART_DAMAGE := 1       # Golpes que quita el dardo normal
const FIRE_DART_DAMAGE := 1  # Golpes que quita el dardo de fuego 
const WATER_DAMAGE := 1      # Golpes que quita el agua bendita

@export var player_max_hp: int = 3       ## Vida del jugador en cada combate
## true = usa el combate animado cuando están todas sus imágenes. false = siempre el clásico.
@export var animated_combat: bool = true
@export var player_stats_hp: int = 30    ## Vida del jugador en el combate animado
## Ayuda por turno del combate ANIMADO (igual que turn_hints, pero sin teclas 1-4).
@export var animated_hints: Array[String] = []
@export var turn_delay: float = 0.8      ## Segundos de pausa entre acciones (para poder leer)
## Texto de ayuda por turno: el elemento 0 se muestra en el turno 1, etc.
## Úsalo en el tutorial del Nivel 1. Vacío = solo dice "Tu turno."
@export var turn_hints: Array[String] = []

var state: State = State.IDLE

var _enemy: Enemy = null
var _player: Player = null
var _player_hp: int = 0
var _max_hp: int = 0  # player_max_hp, o la que pida el enemigo
var _turn: int = 0
var _blocking: bool = false  # true = el jugador se cubre con el poncho en este turno
var _enemy_attacks: int = 0  # Ataques del enemigo en este combate (para saber cuándo toca golpe fuerte)

# "%Nombre" = nodo con nombre único en la escena (se puede mover de sitio sin romper el script).
@onready var _panel: Control = %Panel
@onready var _status_label: Label = %StatusLabel
@onready var _log_label: Label = %LogLabel
@onready var _options_label: Label = %OptionsLabel


func _ready() -> void:
	add_to_group("combat_manager")  # Así los Enemy nos encuentran sin referencias manuales
	TurnCombat.item_checker = Inventory.has_item  # Las acciones del combate animado dependen del inventario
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
	if animated_combat and _animated_assets_ready():
		_start_animated(enemy, player)
		return
	_max_hp = enemy.player_hp if enemy.player_hp > 0 else player_max_hp
	_player_hp = _max_hp
	_turn = 0
	_enemy_attacks = 0
	_player.controls_enabled = false  # El jugador no camina mientras combate
	_panel.show()
	combat_started.emit(enemy)
	_start_player_turn()


## Cierra el combate. Usa "await" para pausar unos segundos (y que se alcance a leer
## el resultado) sin congelar el juego.
func _end_combat(won: bool) -> void:
	state = State.ENEMY_TURN  # Sigue bloqueando teclas durante la pausa final
	AudioManager.combat_result(TurnCombat.Result.VICTORY if won else TurnCombat.Result.DEFEAT)
	if won:
		_say("¡Derrotaste a %s!" % _enemy.enemy_name)
	else:
		_say("%s te derrotó... ¡Inténtalo de nuevo!" % _enemy.enemy_name)
		combat_lost.emit()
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


## ¿Están todas las imágenes del combate animado?
func _animated_assets_ready() -> bool:
	if not ResourceLoader.exists(UI_FONT):
		return false
	for file: String in UI_ASSETS:
		if not ResourceLoader.exists(UI_ASSETS_DIR + file):
			return false
	if not ResourceLoader.exists(UI_ASSETS_DIR + "ui/heart.png"):
		return false
	for action in ["golpe", "cerbatana", "dardo_fuego", "agua_bendita", "defender", "huir", "continuar", "salir", "rejugar"]:
		for state in ["normal", "hover", "pressed", "disabled"]:
			if not ResourceLoader.exists(UI_ASSETS_DIR + "ui/btn_%s_%s.png" % [action, state]):
				return false
	return true


## Combate animado: CombatUI hace todo y devuelve un resultado (TurnCombat.Result).
func _start_animated(enemy: Enemy, player: Player) -> void:
	state = State.ENEMY_TURN  # Bloquea el modo clásico y avisa a los que preguntan "¿hay combate?"
	_player.controls_enabled = false
	_panel.hide()
	combat_started.emit(enemy)

	# DEFEAT llega cuando el jugador pulsa "Rejugar": el mismo combate vuelve a empezar.
	# RETREAT = "Salir" tras perder. FLED = huyó.
	var result: int = TurnCombat.Result.DEFEAT
	while result == TurnCombat.Result.DEFEAT:
		PlayerStats.reset(player_stats_hp)  # player_hp del Enemy es de golpes (modo clásico), no de PV
		var ui := CombatUI.new()
		ui.setup(enemy.combat_data(), animated_hints)
		add_child(ui)
		result = await ui.finished
		if result == TurnCombat.Result.DEFEAT or result == TurnCombat.Result.RETREAT:
			combat_lost.emit()
		if result == TurnCombat.Result.DEFEAT and is_instance_valid(enemy):
			_restart_enemy(enemy)
		elif not is_instance_valid(enemy):
			break

	# VICTORY = ganó. DEFEAT / RETREAT / FLED = el enemigo se recupera.
	var won := result == TurnCombat.Result.VICTORY
	_enemy = null
	if is_instance_valid(enemy):
		if won:
			enemy.defeat()
		else:
			enemy.reset()
	if is_instance_valid(player):
		player.controls_enabled = true
	state = State.IDLE
	combat_finished.emit(won)


## Antes de "Rejugar": el enemigo vuelve a su estado inicial (golpes y color del jefe),
## sin el retroceso del jugador que hace AmbushDevil.reset() (sigue el combate).
func _restart_enemy(enemy: Enemy) -> void:
	enemy.hits_taken = 0
	if enemy is BossDevil:
		(enemy as BossDevil)._set_color(ColorDevil.DevilColor.GRIS)


# ---------------------------------------------------------------------------
# TURNO DEL JUGADOR
# ---------------------------------------------------------------------------

func _start_player_turn() -> void:
	state = State.PLAYER_TURN
	_turn += 1
	_blocking = false
	var text: String = turn_hints[_turn - 1] if _turn <= turn_hints.size() else "Tu turno."
	if _next_is_heavy():
		text += "\n¡%s prepara un GOLPE FUERTE! Cúbrete con el poncho [2]." % _enemy.enemy_name
	_say(text)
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
	elif event.is_action_pressed("combat_water"):
		_throw_dart("Agua bendita", Inventory.AGUA_BENDITA, WATER_DAMAGE)


## Ataca con un arma. required_item es lo que hace falta tener para poder usarlo.
func _throw_dart(weapon: String, required_item: String, damage: int) -> void:
	if not Inventory.has_item(required_item):
		_say("Aún no tienes: %s." % Inventory.get_display_name(required_item))
		return  # No gasta el turno

	state = State.ENEMY_TURN  # Bloquea más teclas mientras se resuelve el turno
	# Se calcula ANTES de take_hit: el jefe cambia de color al recibir el golpe.
	var dealt := _enemy.damage_from(required_item, damage)
	_enemy.take_hit(dealt)
	AudioManager.classic_attack(required_item, dealt > damage)
	_say("Usas: %s. %s" % [weapon.to_lower(), "¡Golpe doble!" if dealt > damage else "¡Impacto!"])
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
	AudioManager.play_sfx("defender")
	_say("Te cubres con el poncho.")
	_refresh_ui()
	await _wait()
	_enemy_turn()


# ---------------------------------------------------------------------------
# TURNO DEL ENEMIGO
# ---------------------------------------------------------------------------

func _enemy_turn() -> void:
	var heavy := _next_is_heavy()
	_enemy_attacks += 1
	AudioManager.combat_hit("player", heavy, _blocking)
	if _blocking:
		if heavy:
			_say("¡El poncho detiene el golpe fuerte de %s!" % _enemy.enemy_name)
		else:
			_say("¡El poncho bloquea el ataque de %s!" % _enemy.enemy_name)
	else:
		var damage: int = _enemy.heavy_damage if heavy else _enemy.attack_damage
		_player_hp = maxi(_player_hp - damage, 0)
		if heavy:
			_say("¡%s te da un GOLPE FUERTE! (-%d de vida)" % [_enemy.enemy_name, damage])
		else:
			_say("%s te ataca (-%d de vida)." % [_enemy.enemy_name, damage])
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

## ¿El PRÓXIMO ataque del enemigo es un golpe fuerte? (Se avisa al empezar el turno del jugador.)
func _next_is_heavy() -> bool:
	return _enemy != null and _enemy.heavy_every > 0 and (_enemy_attacks + 1) % _enemy.heavy_every == 0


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
		_enemy.combat_name(), _enemy.hits_left(), _enemy.hits_to_defeat, _player_hp, _max_hp]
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
	if Inventory.has_item(Inventory.AGUA_BENDITA):
		options.append("[4] Agua bendita")
	return "   ".join(options)

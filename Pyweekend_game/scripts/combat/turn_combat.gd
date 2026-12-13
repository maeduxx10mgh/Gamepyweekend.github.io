## Reglas del combate por turnos (clase TurnCombat; el nodo CombatManager del juego la usa). NO dibuja nada: solo calcula y avisa por señales.
## La interfaz (combat_ui.gd) escucha las señales y maneja los tiempos.
##
## Flujo:  start() -> [turno del jugador] perform_player_action(id)
##                 -> [turno del enemigo] run_enemy_turn() -> ...hasta que alguien caiga o huyas.
##
## Los objetos del Inventory desbloquean acciones (nada se gasta, así no rompe los puzzles):
##   cerbatana             -> "Cerbatana"
##   cerbatana + dardo_fuego -> "Dardo de fuego" (recarga 3 turnos)
##   agua_bendita          -> "Agua bendita" (2 usos por combate)
class_name TurnCombat
extends RefCounted

signal log_message(text: String)
signal hit(target: String, amount: int)  ## target = "player" | "enemy" (para efectos visuales)
signal changed()                         ## Algo cambió (vida, estados, recargas): refrescar UI
signal state_changed(new_state: int)
signal finished(result: int)             ## Valor de Result

enum State { PLAYER_TURN, ENEMY_TURN, ENDED }
enum Result { VICTORY, DEFEAT, FLED, RETREAT }  ## RETREAT = saliste tras perder (lo emite la UI)

## Función que recibe el id de un objeto (String) y devuelve true si el jugador lo tiene.
## Si no se asigna, TODAS las acciones están desbloqueadas.
## En este juego se asigna en combat_manager.gd:  TurnCombat.item_checker = Inventory.has_item
static var item_checker: Callable = Callable()

const GUARD_MULT := 0.4     ## Con guardia recibes el 40% del daño
const FEAR_MULT := 0.7      ## Con miedo haces el 70% de tu daño
const FLEE_CHANCE := 0.55
const BURN_DAMAGE := 3
const BURN_TURNS := 3
const FEAR_TURNS := 3       ## Dura 2 turnos tuyos (se descuenta al acabar la ronda en que se aplica)

const ACTION_ORDER := ["golpe", "cerbatana", "dardo_fuego", "agua_bendita", "defender", "huir"]

## kind (opcional): "attack" (por defecto) | "guard" | "flee"
## uses: -1 = ilimitado. cooldown: turnos de recarga tras usarla.
const ACTIONS := {
	"golpe": {
		"name": "Golpe",
		"desc": "Un puñetazo torpe. Siempre disponible.",
		"items": [], "min": 3, "max": 5,
		"element": EnemyData.Element.FISICO, "cooldown": 0, "uses": -1,
	},
	"cerbatana": {
		"name": "Cerbatana",
		"desc": "Un dardo certero desde lejos. Daño físico.",
		"items": ["cerbatana"], "min": 5, "max": 8,
		"element": EnemyData.Element.FISICO, "cooldown": 0, "uses": -1,
	},
	"dardo_fuego": {
		"name": "Dardo de fuego",
		"desc": "Dardo encendido con el fuego del cáliz. Quema al enemigo 3 turnos. Recarga: 3 turnos.",
		"items": ["cerbatana", "dardo_fuego"], "min": 9, "max": 12,
		"element": EnemyData.Element.FUEGO, "cooldown": 3, "uses": -1, "burn": true,
	},
	"agua_bendita": {
		"name": "Agua bendita",
		"desc": "Daño sagrado: los demonios la odian. Disipa tu miedo. 2 usos por combate. Púlsalo 2 veces seguidas para un ataque doble (gasta los 2 usos).",
		"items": ["agua_bendita"], "min": 10, "max": 14,
		"element": EnemyData.Element.SAGRADO, "cooldown": 0, "uses": 2, "cleanse": true, "double": true,
	},
	"defender": {
		"name": "Guardia",
		"desc": "Te cubres con el poncho de tu padre: el próximo golpe te hace un 60% menos de daño.",
		"items": [], "kind": "guard",
	},
	"huir": {
		"name": "Huir",
		"desc": "55% de probabilidad de escapar. Si falla, pierdes el turno.",
		"items": [], "kind": "flee",
	},
}

## Intenciones del enemigo: se anuncian ANTES de que actúe, para poder reaccionar.
const INTENTS := {
	"ataque": {"id": "ataque", "text": "Va a arañarte."},
	"susto": {"id": "susto", "text": "Va a asustarte (reduce tu daño)."},
	"cargar": {"id": "cargar", "text": "Se prepara para embestir..."},
	"embestida": {"id": "embestida", "text": "¡Va a embestir! Daño alto: defiéndete."},
}

var enemy: EnemyData
var enemy_hp: int
var enemy_burn_turns: int = 0
var intent: Dictionary = {}
var player_fear_turns: int = 0
var player_guarding: bool = false
var state: State = State.PLAYER_TURN
var turn: int = 1

var _cooldowns: Dictionary = {}
var _uses_left: Dictionary = {}


func _init(enemy_data: EnemyData) -> void:
	enemy = enemy_data
	enemy_hp = enemy.max_hp
	for id: String in ACTION_ORDER:
		_cooldowns[id] = 0
		_uses_left[id] = ACTIONS[id].get("uses", -1)


## Conecta las señales ANTES de llamar a esto.
func start() -> void:
	intent = _choose_intent()
	log_message.emit("¡%s te corta el paso!" % enemy.display_name)
	_set_state(State.PLAYER_TURN)
	changed.emit()


# ---------------------------------------------------------------- Consultas (UI)

## ¿El jugador tiene los objetos que esta acción necesita?
func is_unlocked(id: String) -> bool:
	for item in ACTIONS[id]["items"]:
		if item_checker.is_valid() and not item_checker.call(item):
			return false
	return true


func can_use(id: String) -> bool:
	return state == State.PLAYER_TURN and is_unlocked(id) \
		and _cooldowns[id] == 0 and _uses_left[id] != 0


func get_label(id: String) -> String:
	var text: String = ACTIONS[id]["name"]
	if _cooldowns[id] > 0:
		text += "  (recarga: %d)" % _cooldowns[id]
	elif _uses_left[id] >= 0:
		text += "  (x%d)" % _uses_left[id]
	return text


## Texto corto para la esquina del botón: "en 3" (turnos de recarga) o "x2" (usos que quedan).
func get_badge(id: String) -> String:
	if _cooldowns[id] > 0:
		return "en %d" % _cooldowns[id]
	if _uses_left[id] >= 0:
		return "x%d" % _uses_left[id]
	return ""


func get_description(id: String) -> String:
	return ACTIONS[id]["desc"]


# ---------------------------------------------------------------- Turno del jugador

## ¿Esta acción admite "ataque doble" ahora mismo? (hay que tener al menos 2 usos)
func can_double(id: String) -> bool:
	return ACTIONS[id].get("double", false) and can_use(id) and (_uses_left[id] < 0 or _uses_left[id] >= 2)


## times = 1 -> ataque normal; times = 2 -> ataque doble (golpea dos veces y gasta 2 usos).
func perform_player_action(id: String, times: int = 1) -> void:
	if not can_use(id):
		return
	if times > 1 and not can_double(id):
		times = 1

	var action: Dictionary = ACTIONS[id]
	var kind: String = action.get("kind", "attack")

	# Gastar usos / activar recarga
	var uses: int = _uses_left[id]
	if uses > 0:
		_uses_left[id] = uses - times
	var cooldown: int = action.get("cooldown", 0)
	if cooldown > 0:
		_cooldowns[id] = cooldown

	match kind:
		"guard":
			player_guarding = true
			log_message.emit("Te cubres con el poncho y esperas el golpe.")
		"flee":
			if randf() < FLEE_CHANCE:
				log_message.emit("¡Logras escapar!")
				_end(Result.FLED)
				return
			log_message.emit("¡No logras escapar!")
		_:
			if times > 1:
				log_message.emit("¡Ataque doble!")
			for i in times:
				_player_attack(id, action)
				if enemy_hp <= 0:
					break
			if enemy_hp <= 0:
				_end(Result.VICTORY)
				return

	_set_state(State.ENEMY_TURN)
	changed.emit()


func _player_attack(id: String, action: Dictionary) -> void:
	var element: int = action["element"]
	var elem_mult: float = enemy.get_multiplier(element)
	var weak: bool = enemy.weakness_action != "" and id == enemy.weakness_action
	var mult: float = elem_mult * (EnemyData.WEAKNESS_MULT if weak else 1.0)
	if player_fear_turns > 0:
		mult *= FEAR_MULT

	var base: int = randi_range(action["min"], action["max"])
	var dmg: int = maxi(1, roundi(base * mult))
	enemy_hp = maxi(0, enemy_hp - dmg)
	if enemy.on_hit.is_valid():
		enemy.on_hit.call(enemy)  # Antes de avisar a la UI: así el color nuevo ya está listo
	hit.emit("enemy", dmg)
	if weak or elem_mult > 1.0: AudioManager.play_sfx("critico", 0.0, 0.0, 0.08)  # punto débil / muy efectivo

	var text := "Usas %s: %d de daño." % [action["name"], dmg]
	if weak:
		text += " ¡Su punto débil!"
	elif elem_mult > 1.0:
		text += " ¡Es muy efectivo!"
	elif elem_mult < 1.0:
		text += " Casi no le hace nada."
	log_message.emit(text)

	if action.get("burn", false):
		enemy_burn_turns = BURN_TURNS
		log_message.emit("%s empieza a arder." % enemy.display_name)
	if action.get("cleanse", false) and player_fear_turns > 0:
		player_fear_turns = 0
		log_message.emit("El agua bendita disipa tu miedo.")
	changed.emit()


# ---------------------------------------------------------------- Turno del enemigo

## Turno completo de golpe (sin animaciones). La UI usa las dos fases por separado.
func run_enemy_turn() -> void:
	if enemy_burn_phase():
		enemy_action_phase()


## FASE 1: quemadura. Devuelve true si el combate sigue (false = el enemigo murió quemado).
func enemy_burn_phase() -> bool:
	if state != State.ENEMY_TURN:
		return false
	if enemy_burn_turns > 0:
		enemy_burn_turns -= 1
		enemy_hp = maxi(0, enemy_hp - BURN_DAMAGE)
		hit.emit("enemy", BURN_DAMAGE)
		log_message.emit("%s se quema: %d de daño." % [enemy.display_name, BURN_DAMAGE])
		changed.emit()
		if enemy_hp <= 0:
			_end(Result.VICTORY)
			return false
	return true


## FASE 2: el enemigo ejecuta lo que anunció y termina la ronda.
func enemy_action_phase() -> void:
	if state != State.ENEMY_TURN:
		return
	_execute_intent()
	if PlayerStats.is_dead():
		_end(Result.DEFEAT)
		return

	# Fin de ronda: se apagan guardia/miedo y avanzan las recargas
	player_guarding = false
	if player_fear_turns > 0:
		player_fear_turns -= 1
	for id: String in ACTION_ORDER:
		if _cooldowns[id] > 0:
			_cooldowns[id] -= 1
	turn += 1
	intent = _choose_intent()
	_set_state(State.PLAYER_TURN)
	changed.emit()


func _execute_intent() -> void:
	var id: String = intent["id"]
	var enemy_name := enemy.display_name
	match id:
		"ataque":
			_hit_player(randi_range(enemy.attack_min, enemy.attack_max), "%s te araña." % enemy_name)
		"susto":
			player_fear_turns = FEAR_TURNS
			log_message.emit("%s te hace una mueca horrible. ¡Sientes miedo!" % enemy_name)
		"cargar":
			log_message.emit("%s toma impulso..." % enemy_name)
		"embestida":
			_hit_player(randi_range(enemy.charge_min, enemy.charge_max), "¡%s te embiste!" % enemy_name)


func _hit_player(dmg: int, text: String) -> void:
	if player_guarding:
		dmg = maxi(1, roundi(dmg * GUARD_MULT))
		text += " Tu guardia amortigua el golpe."
	PlayerStats.hp = maxi(0, PlayerStats.hp - dmg)
	hit.emit("player", dmg)
	log_message.emit("%s (-%d)" % [text, dmg])
	changed.emit()


func _choose_intent() -> Dictionary:
	# Tras cargar, SIEMPRE embiste (así el jugador puede prepararse).
	if not intent.is_empty() and intent["id"] == "cargar":
		return INTENTS["embestida"]
	var roll := randf()
	if roll < 0.55:
		return INTENTS["ataque"]
	if roll < 0.8:
		return INTENTS["susto"] if player_fear_turns <= 0 else INTENTS["ataque"]
	return INTENTS["cargar"]


# ---------------------------------------------------------------- Utilidades

func _set_state(new_state: State) -> void:
	state = new_state
	state_changed.emit(new_state)


func _end(result: Result) -> void:
	match result:
		Result.VICTORY:
			log_message.emit("¡Has vencido a %s!" % enemy.display_name)
		Result.DEFEAT:
			log_message.emit("Tus fuerzas se agotan... todo se oscurece.")
		Result.FLED:
			pass
	_set_state(State.ENDED)
	changed.emit()
	finished.emit(result)

## Sonido del juego: música, pasos y efectos del combate.
##
## Todos los sonidos son originales y se generan con tools/audio/generate_audio.py.
## Buses (default_bus_layout.tres): Master -> Music (-8 dB) y SFX (-1 dB).
##
## Igual que GameEvents/Inventory: se usa con funciones "static" (AudioManager.algo()).
## Los reproductores viven en un nodo Autoload "AudioManagerNode" (este mismo script,
## ver project.godot). Si ese nodo no existe (p. ej. con --script), todo es silencio, sin errores.
##
## Uso desde cualquier script (una línea):
##   AudioManager.play_sfx("golpe")                 # efecto (nombres en SFX)
##   AudioManager.play_music("explorar")            # cambia de música con fundido
##   AudioManager.stop_music(1.0)                   # apaga la música con fundido (segundos)
##   AudioManager.footstep(self)                    # lo llama player.gd cada frame de física
##
## La música del combate cambia SOLA: este nodo escucha combat_started / combat_finished
## de cada CombatManager que entra en el árbol. No hay que tocar los niveles.
##
## Web: sin hilos; nada suena hasta que el jugador mueve al personaje (pulsar tecla),
## así el navegador no bloquea el audio. Los archivos se precargan una sola vez.
class_name AudioManager
extends Node

const MUSIC := {
	"explorar": preload("res://assets/audio/music/explorar.ogg"),
	"combate": preload("res://assets/audio/music/combate.ogg"),
	"jefe": preload("res://assets/audio/music/jefe.ogg"),
	"intro": preload("res://assets/audio/music/intro.ogg"),
	"final": preload("res://assets/audio/music/final.ogg"),   # Final: el alma de Cantuña queda libre
}

const SFX := {
	"golpe": preload("res://assets/audio/sfx/golpe.wav"),
	"cerbatana": preload("res://assets/audio/sfx/cerbatana.wav"),
	"dardo_fuego": preload("res://assets/audio/sfx/dardo_fuego.wav"),
	"lanzar": preload("res://assets/audio/sfx/lanzar.wav"),
	"agua_bendita": preload("res://assets/audio/sfx/agua_bendita.wav"),
	"defender": preload("res://assets/audio/sfx/defender.wav"),
	"bloqueo": preload("res://assets/audio/sfx/bloqueo.wav"),
	"diablito_herido": preload("res://assets/audio/sfx/diablito_herido.wav"),
	"jefe_herido": preload("res://assets/audio/sfx/jefe_herido.wav"),
	"jugador_herido": preload("res://assets/audio/sfx/jugador_herido.wav"),
	"critico": preload("res://assets/audio/sfx/critico.wav"),
	"quemadura": preload("res://assets/audio/sfx/quemadura.wav"),
	"zarpazo": preload("res://assets/audio/sfx/zarpazo.wav"),
	"carga": preload("res://assets/audio/sfx/carga.wav"),
	"susto": preload("res://assets/audio/sfx/susto.wav"),
	"huir": preload("res://assets/audio/sfx/huir.wav"),
	"huir_falla": preload("res://assets/audio/sfx/huir_falla.wav"),
	"cambio_jefe": preload("res://assets/audio/sfx/cambio_jefe.wav"),
	"victoria": preload("res://assets/audio/sfx/victoria.wav"),
	"derrota": preload("res://assets/audio/sfx/derrota.wav"),
	# Objetos, puertas y sala del jefe
	"recoger_cerbatana": preload("res://assets/audio/sfx/recoger_cerbatana.wav"),
	"recoger_agua_bendita": preload("res://assets/audio/sfx/recoger_agua_bendita.wav"),
	"recoger_dardo_fuego": preload("res://assets/audio/sfx/recoger_dardo_fuego.wav"),
	"recoger": preload("res://assets/audio/sfx/recoger.wav"),
	"interactuar": preload("res://assets/audio/sfx/interactuar.wav"),
	"bloqueado": preload("res://assets/audio/sfx/bloqueado.wav"),
	"puerta": preload("res://assets/audio/sfx/puerta.wav"),
	"puerta_cerrada": preload("res://assets/audio/sfx/puerta_cerrada.wav"),
	"puerta_jefe": preload("res://assets/audio/sfx/puerta_jefe.wav"),
	"entrada_jefe": preload("res://assets/audio/sfx/entrada_jefe.wav"),
}

const STEPS := [
	preload("res://assets/audio/steps/step_stone_1.wav"),
	preload("res://assets/audio/steps/step_stone_2.wav"),
	preload("res://assets/audio/steps/step_stone_3.wav"),
	preload("res://assets/audio/steps/step_stone_4.wav"),
]

## Volumen extra por efecto (dB) para equilibrarlos entre sí.
const SFX_GAIN := {"lanzar": -4.0, "zarpazo": -2.0, "critico": -3.0, "susto": -2.0,
		"interactuar": -6.0, "bloqueado": -3.0, "puerta": -3.0}

## Sala del jefe: al entrar suena "entrada_jefe" y después entra la música "jefe".
const BOSS_ROOM := "res://scenes/nivel7_jefe.tscn"
const BOSS_STING_SECONDS := 3.5   ## Cuándo empieza a entrar la música tras el remate de entrada
const HOLD := "_espera"           ## Marca de "silencio a propósito" (no arranca la exploración)

const MUSIC_BUS := &"Music"
const SFX_BUS := &"SFX"
const POOL_SIZE := 8           ## Efectos que pueden sonar a la vez
const STEP_DISTANCE := 34.0    ## Píxeles recorridos entre un paso y el siguiente
const STEP_VOLUME_DB := -5.0
const SILENT_DB := -40.0

## false = la música de exploración NO arranca sola al caminar (p. ej. durante una cinemática).
static var auto_explore_music: bool = true
## true = la cinemática de entrada del jefe (scripts/cinematics/boss_entrance.gd) retiene la
## música "jefe": no entra sola tras el remate; la arranca la cinemática (o al saltarla).
static var boss_music_held: bool = false

static var _node: AudioManager = null   # El nodo Autoload (dueño de los reproductores)
static var _music_name: String = ""
static var _step_distance: float = 0.0
static var _last_step: int = -1
static var _in_combat: bool = false
static var _boss_fight: bool = false
static var _combat_track: String = "combate"

var _pool: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _music_players: Array[AudioStreamPlayer] = []
var _music_current: AudioStreamPlayer = null
var _music_tweens: Dictionary = {}   # AudioStreamPlayer -> Tween


func _enter_tree() -> void:
	_node = self


func _exit_tree() -> void:
	# Soltar los streams al cerrar el juego (evita "resources still in use").
	for player in _music_players + _pool:
		player.stop()
		player.stream = null
	_music_tweens.clear()
	if _node == self:
		_node = null


## Cerrar la ventana: primero se callan los reproductores y se espera 0,1 s (el AudioServer
## suelta los streams parados unos fotogramas después, no al instante); luego se cierra.
## Si se cierra con un stream sonando, Godot avisa "resources still in use" al salir.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not get_tree().auto_accept_quit:
		for player in _music_players + _pool:
			player.stop()
		await get_tree().create_timer(0.1, true, false, true).timeout
		get_tree().quit()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # Suena también si el juego está en pausa
	get_tree().auto_accept_quit = false   # Al cerrar: _notification calla el audio y luego cierra
	_ensure_buses()
	for i in POOL_SIZE:
		_pool.append(_make_player(SFX_BUS))
	for i in 2:   # Dos reproductores de música para poder hacer fundido cruzado
		_music_players.append(_make_player(MUSIC_BUS))
	for stream: AudioStream in MUSIC.values():
		if "loop" in stream:
			stream.loop = true   # Por si el .import no lo tiene marcado
	get_tree().node_added.connect(_on_node_added)
	get_tree().scene_changed.connect(_on_scene_changed)
	for node in get_tree().root.find_children("*", "", true, false):
		_on_node_added(node)   # La escena inicial entró al árbol antes que este Autoload


# ---------------------------------------------------------------------------
# EFECTOS
# ---------------------------------------------------------------------------

## Reproduce un efecto. pitch_jitter = variación aleatoria de tono (0.05 = ±5 %).
## delay = segundos de espera antes de sonar (sin bloquear nada).
static func play_sfx(sfx_name: String, pitch_jitter: float = 0.05, volume_db: float = 0.0, delay: float = 0.0) -> void:
	if not is_instance_valid(_node):
		return
	if not SFX.has(sfx_name):
		push_warning("AudioManager: no existe el efecto '%s'." % sfx_name)
		return
	if delay > 0.0:
		_node.get_tree().create_timer(delay).timeout.connect(
			func() -> void: play_sfx(sfx_name, pitch_jitter, volume_db))
		return
	_node._play(SFX[sfx_name], 1.0 + randf_range(-pitch_jitter, pitch_jitter),
			volume_db + SFX_GAIN.get(sfx_name, 0.0))


## Un paso sobre piedra (variante al azar, sin repetir la anterior, tono 0.9-1.1).
static func play_step() -> void:
	if not is_instance_valid(_node):
		return
	var index := randi() % STEPS.size()
	if index == _last_step:
		index = (index + 1) % STEPS.size()
	_last_step = index
	_node._play(STEPS[index], randf_range(0.9, 1.1), STEP_VOLUME_DB)


## Lo llama el jugador en cada frame de física: suena un paso cada STEP_DISTANCE px
## recorridos de verdad (si choca con una pared, no suena). Nada si no tiene el control.
static func footstep(player: CharacterBody2D) -> void:
	if not is_instance_valid(_node):
		return
	var moved := player.get_real_velocity().length() * player.get_physics_process_delta_time()
	if not player.get("controls_enabled") or moved < 0.05:
		_step_distance = STEP_DISTANCE * 0.6   # Al volver a caminar, el 1.er paso llega rápido
		return
	if _music_name == "" and auto_explore_music and not _in_combat:
		play_music("explorar", 2.0)   # Primera vez que camina: ya hubo una tecla, el navegador deja sonar
	_step_distance += moved
	if _step_distance >= STEP_DISTANCE:
		_step_distance = 0.0
		play_step()


# ---------------------------------------------------------------------------
# OBJETOS Y PUERTAS (una línea en interactable.gd y door.gd)
# ---------------------------------------------------------------------------

## Interacción con éxito. item = objeto entregado ("" = ninguno); owner_node = el padre del Interactable.
## Objetos: sonido propio (o "recoger"). Puertas y diablitos suenan por su cuenta. El resto: "interactuar".
static func interact_sound(item: String, owner_node: Node) -> void:
	if item != "":
		play_sfx("recoger_" + item if SFX.has("recoger_" + item) else "recoger", 0.0)
	elif owner_node is Door or owner_node is Enemy:
		return
	elif owner_node is BurnableWood:
		play_sfx("quemadura")
	else:
		play_sfx("interactuar", 0.08)


## Puerta usada. locked = no se pudo abrir. La que lleva a la sala del jefe suena pesada.
static func door_sound(target_scene: String, locked: bool) -> void:
	if locked:
		play_sfx("puerta_cerrada")
	elif target_scene == BOSS_ROOM:
		play_sfx("puerta_jefe", 0.0)
	else:
		play_sfx("puerta", 0.06)


# ---------------------------------------------------------------------------
# COMBATE (atajos de una línea para combat_ui.gd y combat_manager.gd)
# ---------------------------------------------------------------------------

## Alguien recibe un golpe. target = "enemy" | "player". guarding = el poncho lo amortigua.
static func combat_hit(target: String, heavy: bool, guarding: bool) -> void:
	if target == "enemy":
		play_sfx("jefe_herido" if _boss_fight else "diablito_herido", 0.08)
	elif guarding:
		play_sfx("bloqueo")
	else:
		play_sfx("jugador_herido", 0.05, 1.5 if heavy else 0.0)
		if heavy:
			play_sfx("golpe", 0.0, -3.0)   # La embestida suena más pesada


## Combate clásico: arma usada (id de Inventory) + quejido del enemigo (+ campanita si fue crítico).
static func classic_attack(weapon_id: String, critical: bool) -> void:
	play_sfx(weapon_id if SFX.has(weapon_id) else "golpe")
	play_sfx("jefe_herido" if _boss_fight else "diablito_herido", 0.08, 0.0, 0.1)
	if critical:
		play_sfx("critico", 0.0, 0.0, 0.12)


## Fin de un combate (valor de TurnCombat.Result): para la música y toca el remate.
static func combat_result(result: int) -> void:
	match result:
		TurnCombat.Result.VICTORY:
			stop_music(0.3)
			play_sfx("victoria", 0.0)
		TurnCombat.Result.DEFEAT:
			stop_music(0.3)
			play_sfx("derrota", 0.0)
		_:
			stop_music(1.0)


# ---------------------------------------------------------------------------
# MÚSICA
# ---------------------------------------------------------------------------

## Cambia de pista con fundido cruzado (fade = segundos). Si ya suena esa pista, no la reinicia.
## Pistas: "explorar", "combate", "jefe", "intro", "final".
static func play_music(track: String, fade: float = 1.0) -> void:
	if not is_instance_valid(_node):
		return
	if not MUSIC.has(track):
		push_warning("AudioManager: no existe la música '%s'." % track)
		return
	if track == _music_name and _node._music_current != null and _node._music_current.playing:
		return
	_node._switch_music(MUSIC[track], fade)
	_music_name = track


## Apaga la música con fundido (fade = segundos; 0 = de golpe).
static func stop_music(fade: float = 1.0) -> void:
	_music_name = ""
	if is_instance_valid(_node) and _node._music_current != null:
		_node._fade(_node._music_current, SILENT_DB, fade, true)
		_node._music_current = null


## Nombre de la pista que suena ("" = ninguna).
static func current_music() -> String:
	return _music_name


# ---------------------------------------------------------------------------
# INTERNO (nodo)
# ---------------------------------------------------------------------------

func _make_player(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


func _play(stream: AudioStream, pitch: float, volume_db: float) -> void:
	var player: AudioStreamPlayer = null
	for i in POOL_SIZE:   # Busca uno libre; si todos suenan, corta el más antiguo
		var candidate := _pool[(_next_player + i) % POOL_SIZE]
		if not candidate.playing:
			player = candidate
			break
	if player == null:
		player = _pool[_next_player]
	_next_player = (_pool.find(player) + 1) % POOL_SIZE
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_db = volume_db
	player.play()


func _switch_music(stream: AudioStream, fade: float) -> void:
	var old := _music_current
	var new_player: AudioStreamPlayer = _music_players[1] if old == _music_players[0] else _music_players[0]
	new_player.stream = stream
	new_player.volume_db = SILENT_DB if fade > 0.0 else 0.0
	new_player.play()
	_fade(new_player, 0.0, fade, false)
	if old != null and old.playing:
		_fade(old, SILENT_DB, fade, true)
	_music_current = new_player


func _fade(player: AudioStreamPlayer, to_db: float, seconds: float, stop_at_end: bool) -> void:
	var previous: Tween = _music_tweens.get(player)
	if previous != null and previous.is_valid():
		previous.kill()
	if seconds <= 0.0:
		player.volume_db = to_db
		if stop_at_end:
			player.stop()
		return
	var tween := create_tween()
	tween.tween_property(player, "volume_db", to_db, seconds)
	if stop_at_end:
		tween.tween_callback(player.stop)
	_music_tweens[player] = tween


## Si falta default_bus_layout.tres, crea los buses aquí (mismos volúmenes).
func _ensure_buses() -> void:
	for bus: Array in [[MUSIC_BUS, -8.0], [SFX_BUS, -1.0]]:
		if AudioServer.get_bus_index(bus[0]) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus[0])
			AudioServer.set_bus_volume_db(index, bus[1])
			AudioServer.set_bus_send(index, &"Master")


## Engancha la música del combate a cada CombatManager / CombatUI que aparezca.
func _on_node_added(node: Node) -> void:
	if node is CombatManager:
		var manager := node as CombatManager
		if not manager.combat_started.is_connected(_on_combat_started):
			manager.combat_started.connect(_on_combat_started)
			manager.combat_finished.connect(_on_combat_finished)
	elif node is CombatUI and _in_combat:
		play_music(_combat_track, 0.4)   # "Rejugar" crea otra CombatUI: vuelve la música


func _on_combat_started(enemy: Enemy) -> void:
	_in_combat = true
	_boss_fight = enemy is BossDevil
	_combat_track = "jefe" if _boss_fight else "combate"
	play_music(_combat_track, 0.5)


func _on_combat_finished(_won: bool) -> void:
	_in_combat = false
	_boss_fight = false
	# Si pierdes o huyes del jefe sigues en su sala: vuelve su música, no la de exploración.
	play_music("jefe" if _boss_room_pending() else "explorar", 1.5)


## ¿Estamos en la sala del jefe y aún no está derrotado?
func _boss_room_pending() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path == BOSS_ROOM \
			and not GameState.has_flag(GameState.JEFE_DERROTADO)


## Al entrar en la sala del jefe: se apaga la música, suena el remate y entra "jefe".
func _on_scene_changed() -> void:
	if not _boss_room_pending() or _in_combat:
		return
	stop_music(1.2)
	_music_name = HOLD   # Así los pasos no arrancan la exploración durante el remate
	play_sfx("entrada_jefe", 0.0, 0.0, 0.3)
	get_tree().create_timer(BOSS_STING_SECONDS).timeout.connect(_after_boss_sting)


func _after_boss_sting() -> void:
	if boss_music_held:
		return   # La cinemática del jefe la arranca en su momento
	if _music_name == HOLD and _boss_room_pending():
		play_music("jefe", 3.0)
	elif _music_name == HOLD:
		_music_name = ""

## CINEMÁTICA FINAL (fin del juego, Nivel 7). Se cuenta DESDE DENTRO del mundo, como la
## intro y la entrada del jefe: el hijo de Cantuña saca el último ladrillo, la iglesia
## tiembla, el paso de los demonios se cierra (los diablitos y el diablo mayor vuelven a
## su suelo), la jaula se rompe y el alma de Cantuña queda libre. Padre e hijo se
## despiden, el alma sube, amanece en la iglesia. "FIN", créditos y "Gracias por jugar".
## Historia del "Concepto de Lore 1" (pág. 1 y pág. 3: "cinemática de Cantuña recuperando
## su alma, y la iglesia dejando de estar maldita por el diablo").
##
## Se instancia en scenes/nivel7_jefe.tscn (nodo "CinematicaFinal") y escucha la señal
## "removed" del último ladrillo (LastBrick, nodo UltimoLadrillo). Mientras espera no
## dibuja ni procesa nada (el escenario se construye al empezar).
##   - Al quitar el ladrillo: empieza al instante.
##   - Si la sala carga con el ladrillo ya quitado pero sin la bandera FLAG (el jugador
##     cerró el juego a mitad del final): vuelve a empezar el final.
##   - Si la sala carga con FLAG (ya vio el final): solo "Gracias por jugar".
## Mientras dura: juego en pausa (pistas, combate quietos), controles del jugador fuera
## y toda tecla/clic se queda aquí.
##
## Controles: cualquier tecla / clic = completa la frase o pasa a la siguiente.
##            Esc = salta la historia (va a "FIN") o los créditos (va a "Gracias por jugar").
##            En "Gracias por jugar": cualquier tecla = nueva partida (vuelve la intro).
## Sin tocar nada: ~60 s hasta "Gracias por jugar", que espera una tecla.
##
## Guardado: al llegar a "FIN" guarda la bandera FLAG ("juego_terminado"). Al volver a
## empezar: GameState.new_game() (borra el guardado) y carga la escena principal del
## proyecto (Nivel 1), así la intro vuelve a salir. intro.gd llama a
## handle_save_after_ending() por si el juego se cerró en los créditos.
##
## Música (AudioManager): apaga la música al empezar; cuando el alma queda libre suena
## la pista "final" si existe en AudioManager.MUSIC, si no "intro". Se apaga con
## fundido en "Gracias por jugar".
##
## Ligera y apta para Web: sprites que ya existen, Tweens, sin vídeo, shaders ni hilos.
## Para verla: abre esta escena sola (F6).
extends CanvasLayer

## Se emite al final de todo (justo antes de volver a empezar).
signal finished
## Empieza la frase "index" (índice del paso). speaker = "padre", "diablo" o "hijo".
signal line_started(index: int, speaker: String)
## La jaula se rompe: el alma de Cantuña es libre (aquí entra la música del final).
signal soul_freed
## Sale el cartel "FIN" (la bandera FLAG ya está guardada).
signal fin_shown
## Empiezan los créditos.
signal credits_started
## Sale "Gracias por jugar".
signal thanks_shown

const FLAG := "juego_terminado"  ## Bandera de GameState: el final ya se vio
const BOSS_ROOM := "res://scenes/nivel7_jefe.tscn"
const NEW_GAME_SCENE := "res://scenes/nivel1_entrada.tscn"  ## Si no hay escena principal
const MUSIC_FINAL := "final"     ## Pista del final (pedida a designer-sounds)
const MUSIC_FALLBACK := "intro"  ## Mientras no exista "final"
const PAL := preload("res://scripts/cinematics/cinematic_palette.gd")

const FONT := preload("res://assets/fonts/pixelcraft.ttf")
const TEX_CHURCH := preload("res://assets/sprites/env/battle_bg.png")
const TEX_HERO_IDLE := preload("res://assets/sprites/player/IDLE PONCHO1.png")
const TEX_BOSS := preload("res://assets/sprites/enemys/Jefe.png")
const TEX_RED := preload("res://assets/sprites/enemys/DiablitoRojo.png")
const TEX_BLUE := preload("res://assets/sprites/enemys/DiablitoAzul.png")
const TEX_GREEN := preload("res://assets/sprites/enemys/DiablitoVerde.png")
const TEX_FLAME := preload("res://assets/sprites/fx/flame.png")
const TEX_IMPACT := preload("res://assets/sprites/fx/impact.png")
const TEX_SCARE := preload("res://assets/sprites/fx/scare.png")
const TEX_HOLY := preload("res://assets/sprites/fx/holy_splash.png")
const TEX_SHIELD := preload("res://assets/sprites/fx/shield.png")
const TEX_TILES := preload("res://assets/tiles/Tiles Iglesia2.png")  # Farol y jaula de la sala

const PADRE := "padre"
const DIABLO := "diablo"
const HIJO := "hijo"
## Guion paso a paso. "beat" = lo que pasa en escena. Con "text": alguien habla
## (hold = segundos que se queda la frase completa). Sin "text": escena muda de "time" s.
## La pantalla no admite Á É Í Ó Ú Ñ mayúsculas ni comillas.
const STEPS: Array[Dictionary] = [
	{"beat": "brick", "time": 4.6},
	{"beat": "rift", "who": DIABLO, "text": "¡No...! ¡El ladrillo!", "hold": 1.0},
	{"beat": "pull", "who": DIABLO, "text": "Sin él no hay paso... ¡la puerta se cierra!", "hold": 0.8},
	{"beat": "close", "time": 2.6},
	{"beat": "cage", "time": 3.2},
	{"beat": "reunite", "who": PADRE, "text": "Hijo... lo lograste. Por fin soy libre.", "hold": 1.6},
	{"beat": "son", "who": HIJO, "text": "Perdóname, padre. Yo te encerré aquí.", "hold": 1.6},
	{"beat": "forgive", "who": PADRE, "text": "Ya te perdoné, hijo. Lo quitaste con tus propias manos.", "hold": 1.8},
	{"beat": "poncho", "who": PADRE, "text": "Estoy orgulloso de ti. Guarda mi poncho... que te siga abrigando.", "hold": 2.0},
	{"beat": "farewell", "who": PADRE, "text": "Esta iglesia ya no es del diablo. Adiós, hijo mío.", "hold": 2.2},
	{"beat": "ascend", "time": 4.2},
	{"beat": "dawn", "time": 5.5},
]
const FIN_TEXT := "FIN"
const FIN_HOLD := 3.0
## Créditos: solo el equipo (historial de git) y el documento de lore del equipo.
const CREDITS: Array[Dictionary] = [
	{"head": "Creado por el equipo Mogul", "body": "Matías Ortiz\nLuis Mejia\nJose Espina"},
	{"head": "Historia", "body": "Basada en la leyenda ecuatoriana de Cantuña,\nel constructor del atrio de San Francisco de Quito\n\nHecho con Godot Engine"},
]
const CARD_HOLD := 3.2
const THANKS_TEXT := "Gracias por jugar"
const THANKS_PROMPT := "Pulsa una tecla para volver a empezar"
const HINT_STORY := "Esc: saltar     tecla o clic: seguir"
const HINT_CREDITS := "Esc: saltar créditos"
const INPUT_GUARD := 0.5   # s sin aceptar teclas al empezar (la E del ladrillo)
const THANKS_GUARD := 1.2  # s antes de aceptar la tecla de "volver a empezar"

const CHARS_PER_SECOND := 30.0
const PAUSE_COMMA := 0.2
const PAUSE_STOP := 0.35
const PAUSE_DOTS := 0.5
const TEXT_WIDTH := 560.0
const TEXT_HEIGHT := 84.0
const BAR_HEIGHT := 56.0

# --- Escenario (0,0 = centro de la pantalla con zoom 1; battle_bg x2 = 1280x720) ---
const HERO_SCALE := 3.0
const HERO_POS := Vector2(0, -30)
const BRICK_RECT := Rect2(-24, -182, 48, 24)  # El último ladrillo en el muro (sobre el hijo)
const CAGE_POS := Vector2(110, -180)          # Jaula a la derecha del ladrillo (como en la sala)
const SOUL_SCALE := 3.0
const RIFT_POS := Vector2(320, 204)  # Aro rojo pintado en battle_bg: el paso de los demonios
const RIFT_PATCH := Rect2(72, 244, 176, 76)  # Suelo sin aro (lado espejo de battle_bg)
const BOSS_SCALE := 5.0
const BOSS_X := 320.0
const BOSS_FLOOR_Y := 222.0
const BOSS_CELL := 64.0
const PEEK_ROWS := 18.0
const BOSS_FRAMES: Array[Vector2] = [Vector2(0, 0), Vector2(64, 0), Vector2(0, 64), Vector2(64, 64)]
const EYE_PIXELS: Array[Vector2] = [Vector2(27, 9), Vector2(28, 9), Vector2(29, 9), Vector2(30, 9),
		Vector2(27, 10), Vector2(30, 10), Vector2(27, 11), Vector2(30, 11), Vector2(28, 12), Vector2(29, 12)]
const EYE_GAP := 6.0
const DEVIL_POS: Array[Vector2] = [Vector2(170, 172), Vector2(470, 172), Vector2(410, 262)]
const LAMP_ON := Rect2(64, 96, 32, 32)
const LAMP_OFF := Rect2(64, 128, 32, 32)
const CHAIN := Rect2(64, 64, 32, 32)
const CAGE := Rect2(33, 65, 30, 30)
const LIGHTS: Array[Dictionary] = [
	{"x": -260.0, "lamp": true}, {"x": 260.0, "lamp": true},
	{"x": -448.0, "lamp": false}, {"x": 448.0, "lamp": false},
	{"x": -560.0, "lamp": true}, {"x": 560.0, "lamp": true},
]

## Mostrarla al cargar la sala aunque no se haya quitado el ladrillo (solo para pruebas).
@export var always_play: bool = false
## El último ladrillo de la sala (si no se encuentra, se busca un LastBrick en la escena).
@export var brick_path: NodePath = ^"../UltimoLadrillo"

enum State { IDLE, SCENE, TYPING, HOLDING, BUSY, FIN, CREDITS, THANKS, DONE }
var _state := State.IDLE
var _standalone := false
var _paused_by_me := false
var _built := false
var _player: Player = null
var _step := -1
var _card := -1
var _fast := false
var _music_started := false
var _input_after := 0  # Time.get_ticks_msec() desde el que se aceptan teclas

var _main: Tween = null
var _typing: Tween = null
var _beat: Tween = null
var _jitter: Tween = null
var _camera: Tween = null
var _shaking: Tween = null
var _punching: Tween = null
var _boss_anim: Tween = null
var _hint_pulse: Tween = null
var _dim: Tween = null       # Oscurecer para los créditos
var _hold: Timer = null
var _rng := RandomNumberGenerator.new()

var _cam_center := Vector2.ZERO
var _cam_zoom := 1.0
var _say_at := Vector2.ZERO  # Desde dónde habla quien habla en este paso
var _boss_rows := 0.0
var _boss_frame := 0

var _root: Control
var _back: ColorRect
var _stage: Control
var _shaker: Node2D
var _cam: Node2D
var _room: Node2D
var _patch: Sprite2D
var _lights: Array[Dictionary] = []  # {"flame", "glow", "lamp"}
var _hole: ColorRect
var _brick: ColorRect
var _dust: Array[AnimatedSprite2D] = []
var _rift_glow: Sprite2D
var _rift_ring: AnimatedSprite2D
var _boss: Sprite2D
var _eyes: Node2D
var _devils: Array[AnimatedSprite2D] = []
var _cage: Node2D
var _cage_glow: Sprite2D
var _soul: AnimatedSprite2D
var _soul_glow: Sprite2D
var _burst: AnimatedSprite2D
var _sparks: Array[AnimatedSprite2D] = []
var _column: Sprite2D
var _hero_glow: Sprite2D
var _hero: AnimatedSprite2D
var _shield: Sprite2D
var _dawn: Array[Sprite2D] = []
var _flash: ColorRect
var _text: Label
var _text_base := Vector2.ZERO
var _bars: Array[ColorRect] = []
var _fin: Label
var _credits_bg: ColorRect
var _head: Label
var _body: Label
var _thanks: Label
var _thanks_prompt: Label
var _thanks_hero: AnimatedSprite2D
var _thanks_glow: Sprite2D
var _hint: Label
var _fade: ColorRect
var _glow_tex: GradientTexture2D
var _additive: CanvasItemMaterial


func _ready() -> void:
	layer = 10  # Encima del HUD (1), del combate (2) y del tutorial (3)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_standalone = get_parent() == get_tree().root
	_rng.randomize()
	if _standalone or always_play:
		play.call_deferred()
		return
	if GameState.has_flag(FLAG):
		_show_thanks_only.call_deferred()  # Ya vio el final: solo la despedida
		return
	if GameState.has_flag(GameState.LADRILLO_RETIRADO):
		play.call_deferred()  # Cerró el juego a mitad del final: se repite
		return
	var brick := _find_brick()
	if brick == null:
		push_warning("CinematicaFinal: no hay LastBrick en la sala; el final no se puede disparar.")
		return
	brick.removed.connect(play, CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	if _paused_by_me:  # Por si la sala cambia a mitad
		get_tree().paused = false
		_paused_by_me = false


## Partida guardada DESPUÉS del final (la llama intro.gd al cargar el Nivel 1).
## - Vio el final (FLAG): nueva partida desde cero y se recarga la sala (sale la intro).
## - Quitó el ladrillo pero cerró a mitad del final: vuelve a la sala del jefe a verlo.
## Devuelve true si se encargó (la intro no debe mostrarse ahora).
static func handle_save_after_ending() -> bool:
	if GameState.has_flag(FLAG):
		GameState.new_game()
		var tree := Engine.get_main_loop() as SceneTree
		tree.reload_current_scene.call_deferred()
		return true
	if GameState.has_flag(GameState.LADRILLO_RETIRADO):
		GameState.change_room(BOSS_ROOM)
		return true
	return false


func _find_brick() -> LastBrick:
	var brick := get_node_or_null(brick_path) as LastBrick
	if brick != null:
		return brick
	var scene := get_tree().current_scene
	return _search_brick(scene if scene != null else get_parent())


func _search_brick(node: Node) -> LastBrick:
	if node is LastBrick:
		return node
	for child in node.get_children():
		var found := _search_brick(child)
		if found != null:
			return found
	return null


## Empieza el final (lo llama la señal "removed" del último ladrillo).
func play() -> void:
	if _state != State.IDLE or not is_inside_tree():
		return
	_begin()
	_open()


func _begin() -> void:
	_build()
	get_tree().paused = true  # Pistas, combate, ladrillo: todo quieto
	_paused_by_me = true
	_grab_player()
	_input_after = Time.get_ticks_msec() + int(INPUT_GUARD * 1000.0)
	AudioManager.stop_music(1.5)


func _grab_player() -> void:
	if _standalone:
		return
	_player = WorldObject.find_player(self)
	if _player != null:
		_player.controls_enabled = false


func _start_music(fade: float) -> void:
	if _music_started:
		return
	_music_started = true
	AudioManager.play_music(MUSIC_FINAL if AudioManager.MUSIC.has(MUSIC_FINAL) else MUSIC_FALLBACK, fade)


func _mark_finished() -> void:
	if not _standalone and not GameState.has_flag(FLAG):
		GameState.set_flag(FLAG)


# ---------------------------------------------------------------------------
# ENTRADA: seguir (cualquier tecla / clic) o saltar (Esc)
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _state == State.IDLE or _state == State.DONE:
		return
	if not (event is InputEventMouseMotion):
		get_viewport().set_input_as_handled()  # Nada llega a la sala
	var key := event as InputEventKey
	var mouse := event as InputEventMouseButton
	var pressed := (key != null and key.pressed and not key.echo) or (mouse != null and mouse.pressed)
	if not pressed or Time.get_ticks_msec() < _input_after:
		return
	if key != null and key.keycode == KEY_ESCAPE:
		skip()
	else:
		advance()


## Esc: la historia salta a "FIN"; los créditos saltan a "Gracias por jugar".
func skip() -> void:
	match _state:
		State.SCENE, State.TYPING, State.HOLDING:
			_skip_story()
		State.BUSY, State.FIN, State.CREDITS:
			_show_thanks()
		State.THANKS:
			_restart_game()


## Primera pulsación: termina la frase. Segunda: pasa a la siguiente.
func advance() -> void:
	match _state:
		State.SCENE:
			_hold.stop()
			_next_step()
		State.TYPING:
			_fast_forward(_typing)
			_text.visible_characters = -1
			if _state == State.TYPING:
				_on_typed()
		State.HOLDING:
			_hold.stop()
			_next_step()
		State.FIN:
			_go_credits()
		State.CREDITS:
			_next_card()
		State.THANKS:
			_restart_game()


func _kill(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()


func _kill_story() -> void:
	for tween: Tween in [_main, _typing, _beat, _jitter, _camera, _shaking, _punching]:
		_kill(tween)
	if _hold != null:
		_hold.stop()


## Lleva un Tween a su final al instante (callbacks incluidos), sin sonidos repetidos.
func _fast_forward(tween: Tween) -> void:
	if tween != null and tween.is_valid() and tween.is_running():
		_fast = true
		tween.custom_step(60.0)
		_fast = false
	_kill(tween)


func _sfx(id: String, volume_db: float = 0.0, jitter: float = 0.0) -> void:
	if not _fast:
		AudioManager.play_sfx(id, jitter, volume_db)


# ---------------------------------------------------------------------------
# FLUJO: pasos -> FIN -> créditos -> Gracias por jugar -> nueva partida
# ---------------------------------------------------------------------------

func _open() -> void:
	_main = create_tween().set_parallel(true)
	_main.tween_property(_fade, "color:a", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
	for bar in _bars:
		_main.tween_property(bar, "custom_minimum_size:y", BAR_HEIGHT, 0.9).set_trans(Tween.TRANS_SINE)
	_main.tween_property(_hint, "modulate:a", 1.0, 0.6).set_delay(0.6)
	_next_step()


func _next_step() -> void:
	if _state == State.DONE or _state == State.BUSY or _state == State.FIN \
			or _state == State.CREDITS or _state == State.THANKS:
		return
	_step += 1
	if _step >= STEPS.size():
		_show_fin()
		return
	var data: Dictionary = STEPS[_step]
	_kill(_jitter)
	_play_beat(String(data["beat"]))  # Primero la escena: fija la cámara y _say_at
	if not data.has("text"):
		_state = State.SCENE
		_text.modulate.a = 0.0
		_hold.start(float(data["time"]))
		return
	var who: String = data["who"]
	_text.text = data["text"]
	_text.visible_characters = 0
	_text.modulate.a = 1.0
	var color: Color = PAL.VOICE_FATHER
	if who == DIABLO:
		color = PAL.VOICE_DEVIL
	elif who == HIJO:
		color = PAL.VOICE_SON
	_text.add_theme_color_override("font_color", color)
	_place_text(_say_at)
	if who == DIABLO:
		_shake_text()
		_pulse(PAL.DEVIL_RED, 0.2)
	line_started.emit(_step, who)
	_type(data["text"])


func _type(line: String) -> void:
	_state = State.TYPING
	_typing = create_tween()
	var shown := 0
	var i := 0
	while i < line.length():
		var pause := 0.0
		var c := line[i]
		if line.substr(i, 3) == "...":
			i += 2
			pause = PAUSE_DOTS
		elif c == ",":
			pause = PAUSE_COMMA
		elif c in [".", "?", "!", ":"]:
			pause = PAUSE_STOP
		i += 1
		if pause > 0.0 or i >= line.length():
			_typing.tween_property(_text, "visible_characters", i, (i - shown) / CHARS_PER_SECOND).from(shown)
			shown = i
			if pause > 0.0 and i < line.length():
				_typing.tween_interval(pause)
	_typing.tween_callback(_on_typed)


func _on_typed() -> void:
	if _state != State.TYPING:
		return
	_state = State.HOLDING
	_hold.start(float(STEPS[_step]["hold"]))


func _on_hold_timeout() -> void:
	if _state == State.HOLDING or _state == State.SCENE:
		_next_step()


## Esc en la historia: fundido a negro, la iglesia ya amanecida y "FIN".
func _skip_story() -> void:
	_kill_story()
	_state = State.BUSY
	_start_music(1.2)
	_main = create_tween()
	_main.tween_property(_fade, "color:a", 1.0, 0.35)
	_main.tween_callback(_apply_dawn)
	_main.tween_property(_fade, "color:a", 0.0, 0.8)
	_main.tween_callback(_show_fin)


## "FIN" sobre la iglesia en paz. Aquí se guarda que el juego terminó.
func _show_fin() -> void:
	if _state == State.FIN or _state == State.CREDITS or _state == State.THANKS or _state == State.DONE:
		return
	_fast_forward(_beat)    # Adelantó durante el amanecer: termina la escena,
	_fast_forward(_camera)  # sin congelar la cámara a medio camino
	_kill_story()
	_state = State.FIN
	_start_music(1.5)
	_mark_finished()
	fin_shown.emit()
	_text.modulate.a = 0.0
	_fin.pivot_offset = _fin.size * 0.5
	_main = create_tween().set_parallel(true)
	_main.tween_property(_fin, "modulate:a", 1.0, 1.4).set_trans(Tween.TRANS_SINE)
	_main.tween_property(_fin, "scale", Vector2.ONE, 2.2).from(Vector2(1.15, 1.15)).set_trans(Tween.TRANS_SINE)
	_main.chain().tween_interval(FIN_HOLD - 1.4)
	_main.chain().tween_callback(_go_credits)


func _go_credits() -> void:
	if _state != State.FIN:
		return
	_kill(_main)
	_state = State.CREDITS
	credits_started.emit()
	_hint.text = HINT_CREDITS
	_card = -1
	_kill(_dim)
	_dim = create_tween().set_parallel(true)
	_dim.tween_property(_credits_bg, "color:a", 0.85, 1.0)
	_dim.tween_property(_fin, "modulate:a", 0.0, 0.8)
	_next_card()


func _next_card() -> void:
	if _state != State.CREDITS:
		return
	_kill(_main)
	_card += 1
	if _card >= CREDITS.size():
		_show_thanks()
		return
	_head.text = CREDITS[_card]["head"]
	_body.text = CREDITS[_card]["body"]
	_head.modulate.a = 0.0
	_body.modulate.a = 0.0
	_main = create_tween()
	_main.tween_interval(0.3 if _card == 0 else 0.1)
	_main.tween_property(_head, "modulate:a", 1.0, 0.7)
	_main.parallel().tween_property(_body, "modulate:a", 1.0, 0.7).set_delay(0.3)
	_main.tween_interval(CARD_HOLD)
	_main.tween_property(_head, "modulate:a", 0.0, 0.5)
	_main.parallel().tween_property(_body, "modulate:a", 0.0, 0.5)
	_main.tween_callback(_next_card)


## Cierre tranquilo: "Gracias por jugar", el hijo en la luz, la música se apaga.
func _show_thanks() -> void:
	if _state == State.THANKS or _state == State.DONE:
		return
	_kill_story()
	_kill(_dim)
	_state = State.THANKS
	_start_music(1.0)
	_mark_finished()
	_input_after = Time.get_ticks_msec() + int(THANKS_GUARD * 1000.0)
	thanks_shown.emit()
	_text.modulate.a = 0.0
	_fade.color.a = 0.0
	_head.modulate.a = 0.0
	_body.modulate.a = 0.0
	_hint.modulate.a = 0.0
	AudioManager.stop_music(4.0)
	_thanks_hero.play(&"idle_down")
	_main = create_tween().set_parallel(true)
	_main.tween_property(_credits_bg, "color:a", 1.0, 0.8)
	_main.tween_property(_fin, "modulate:a", 0.0, 0.5)
	for bar in _bars:
		_main.tween_property(bar, "custom_minimum_size:y", 0.0, 0.8)
	_main.tween_property(_thanks, "modulate:a", 1.0, 1.2).set_delay(0.5)
	_main.tween_property(_thanks_hero, "modulate:a", 1.0, 1.2).set_delay(0.9)
	_main.tween_property(_thanks_glow, "modulate:a", 0.35, 1.6).set_delay(0.9)
	_main.tween_property(_thanks_prompt, "modulate:a", 0.8, 0.8).set_delay(THANKS_GUARD + 0.4)
	_main.chain().tween_callback(_pulse_prompt)


func _pulse_prompt() -> void:
	_kill(_hint_pulse)
	_hint_pulse = create_tween().set_loops()
	_hint_pulse.tween_property(_thanks_prompt, "modulate:a", 0.35, 1.2).set_trans(Tween.TRANS_SINE)
	_hint_pulse.tween_property(_thanks_prompt, "modulate:a", 0.8, 1.2).set_trans(Tween.TRANS_SINE)


## La sala cargó con el final ya visto: directamente la despedida.
func _show_thanks_only() -> void:
	if _state != State.IDLE or not is_inside_tree():
		return
	_begin()
	_apply_dawn()
	_fade.color.a = 0.0
	_show_thanks()


func _restart_game() -> void:
	if _state == State.DONE:
		return
	_state = State.DONE
	_kill_story()
	_kill(_hint_pulse)
	_main = create_tween()
	_main.tween_property(_fade, "color:a", 1.0, 0.6)
	_main.tween_callback(_do_restart)


## Nueva partida: borra el guardado y carga la escena principal (Nivel 1 -> sale la intro).
## Sin GameState.change_room: ese guarda la partida y entonces la intro no saldría.
func _do_restart() -> void:
	finished.emit()
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	if _standalone:
		print("CinematicaFinal: fin (abierta sola, no se borra la partida).")
		queue_free()
		return
	GameState.new_game()
	var scene := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if scene == "" or not ResourceLoader.exists(scene):
		scene = NEW_GAME_SCENE
	get_tree().change_scene_to_file.call_deferred(scene)


# ---------------------------------------------------------------------------
# ESCENAS DE CADA PASO
# ---------------------------------------------------------------------------

func _play_beat(beat: String) -> void:
	_fast_forward(_beat)  # Si se adelantó, la escena anterior termina de golpe
	var b := create_tween().set_parallel(true)
	b.tween_interval(0.05)  # Nunca vacío
	_beat = b
	match beat:
		"brick":  # De espaldas, bajo el muro: el ladrillo sale, la iglesia tiembla.
			_set_cam(Vector2(55, -115), 1.7)
			_look(&"idle_up")
			b.tween_property(_brick, "position:x", BRICK_RECT.position.x + 1.0, 0.05).set_delay(0.6)
			b.tween_property(_brick, "position:x", BRICK_RECT.position.x - 1.0, 0.05).set_delay(0.7)
			b.tween_property(_brick, "position:x", BRICK_RECT.position.x + 1.0, 0.05).set_delay(0.8)
			b.tween_property(_brick, "position:x", BRICK_RECT.position.x, 0.05).set_delay(0.9)
			b.tween_callback(_sfx.bind("recoger", 0.0, 0.0)).set_delay(1.3)
			b.tween_property(_brick, "position:y", BRICK_RECT.position.y + 14.0, 0.45).set_delay(1.3) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			b.tween_property(_brick, "scale", Vector2(1.15, 1.15), 0.45).set_delay(1.3)
			b.tween_property(_brick, "modulate:a", 0.0, 0.4).set_delay(1.85)
			b.tween_callback(_tremble).set_delay(2.1)
			b.tween_callback(_move_cam.bind(Vector2(150, -30), 1.0, 2.3)).set_delay(2.4)
			b.tween_property(_rift_glow, "modulate:a", 0.55, 1.2).set_delay(3.0)
			b.tween_property(_room, "modulate", PAL.CHURCH_DIM.lerp(PAL.DEVIL_RED, 0.3), 1.2).set_delay(3.0)
			b.tween_callback(_look.bind(&"idle_right")).set_delay(3.3)
		"rift":  # El diablo mayor asoma por su aro; los diablitos se encogen de miedo.
			_move_cam(Vector2(310, 130), 1.4, 1.2)
			_say_at = Vector2(BOSS_X, BOSS_FLOOR_Y - PEEK_ROWS * BOSS_SCALE - 10.0)
			_sfx("susto", -2.0)
			_boss.visible = true
			_start_boss_anim()
			b.tween_method(_set_boss_rows, 0.0, PEEK_ROWS, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			b.tween_property(_eyes, "modulate:a", 1.0, 0.4).set_delay(0.3)
			for i in _devils.size():
				b.tween_property(_devils[i], "modulate:a", 1.0, 0.4).set_delay(0.2 + i * 0.15)
		"pull":  # La puerta se cierra: el aro tira de los diablitos uno a uno.
			_move_cam(Vector2(320, 160), 1.6, 3.0)
			_say_at = Vector2(BOSS_X, BOSS_FLOOR_Y - PEEK_ROWS * BOSS_SCALE - 10.0)
			_rumble(2.0, 6.0, 2.6)
			_sfx("carga", -3.0)
			b.tween_property(_rift_glow, "modulate:a", 0.8, 0.6)
			b.tween_property(_rift_glow, "scale", _rift_glow.scale * 1.15, 0.6)
			for i in _devils.size():
				b.tween_callback(_pull_devil.bind(i)).set_delay(0.5 + i * 0.6)
			b.tween_method(_set_boss_rows, PEEK_ROWS, 9.0, 2.4).set_delay(0.4)
		"close":  # El diablo mayor se hunde, el aro se cierra de golpe y las luces se apagan.
			_sfx("jefe_herido", -2.0)
			b.tween_method(_set_boss_rows, _boss_rows, 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			b.tween_callback(_snap_shut).set_delay(0.4)
			b.tween_callback(_move_cam.bind(Vector2(70, -90), 1.25, 1.8)).set_delay(0.9)
			for i in _lights.size():
				b.tween_callback(_put_out.bind(i)).set_delay(0.7 + i * 0.12)
			b.tween_property(_room, "modulate", PAL.CHURCH_DARK, 1.2).set_delay(0.7)
			b.tween_property(_hero, "modulate", PAL.CHURCH_DARK.lightened(0.2), 1.2).set_delay(0.7)
			b.tween_callback(_look.bind(&"idle_up")).set_delay(1.4)
		"cage":  # En la oscuridad solo queda la jaula: brilla dorada, tiembla y se rompe.
			_move_cam(Vector2(60, -110), 1.6, 1.6)
			b.tween_property(_cage_glow, "modulate", Color(PAL.VOICE_FATHER, 0.55), 0.8)
			b.tween_property(_soul, "scale", Vector2.ONE * (SOUL_SCALE + 1.0), 0.8)
			for k in 6:
				b.tween_property(_cage, "rotation", 0.05 if k % 2 == 0 else -0.05, 0.06).set_delay(0.5 + k * 0.08)
			b.tween_callback(_break_cage).set_delay(1.1)
		"reunite":  # El alma baja junto a su hijo; su luz lo alcanza.
			_move_cam(Vector2(45, -60), 1.8, 2.0)
			_say_at = Vector2(90, -110)
			_look(&"idle_right")
			b.tween_property(_soul, "position", Vector2(90, -70), 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			b.tween_property(_soul, "scale", Vector2.ONE * SOUL_SCALE, 2.0)
			b.tween_property(_hero_glow, "modulate:a", 0.35, 1.6).set_delay(0.6)
			b.tween_property(_hero, "modulate", PAL.CHURCH_DIM, 1.6).set_delay(0.6)
		"son":  # El hijo habla por fin. La cámara se acerca a él.
			_move_cam(Vector2(30, -50), 2.0, 2.5)
			_say_at = HERO_POS + Vector2(0, -52)
			b.tween_property(_soul_glow, "modulate:a", 0.3, 1.0)
		"forgive":  # El alma se acerca más y lo envuelve en luz.
			_move_cam(Vector2(30, -55), 2.0, 1.5)
			_say_at = Vector2(60, -100)
			_pulse(PAL.VOICE_FATHER, 0.12)
			b.tween_property(_soul, "position", Vector2(58, -58), 1.6).set_trans(Tween.TRANS_SINE)
			b.tween_property(_soul_glow, "modulate:a", 0.5, 1.2)
			b.tween_property(_hero_glow, "modulate:a", 0.55, 1.4)
			b.tween_property(_hero, "modulate", Color(0.85, 0.82, 0.8), 1.4)
		"poncho":  # El poncho brilla como cuando bloquea en combate (fx/shield.png), en dorado.
			_move_cam(Vector2(25, -60), 2.1, 2.0)
			_say_at = Vector2(50, -105)
			b.tween_callback(_sfx.bind("defender", -6.0, 0.0)).set_delay(0.6)
			b.tween_property(_shield, "modulate:a", 0.7, 0.5).set_delay(0.6)
			b.tween_property(_shield, "scale", Vector2(3, 3), 0.6).from(Vector2(2, 2)).set_delay(0.6) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			b.tween_property(_shield, "modulate:a", 0.0, 1.4).set_delay(1.6)
		"farewell":  # Empieza a subir. El farol más cercano se enciende en dorado.
			_move_cam(Vector2(40, -100), 1.6, 2.4)
			_say_at = Vector2(60, -160)
			_look(&"idle_up")
			b.tween_property(_soul, "position", Vector2(60, -120), 2.2).set_trans(Tween.TRANS_SINE)
			b.tween_callback(_relight.bind(1)).set_delay(1.2)
		"ascend":  # El alma sube y se va por encima del muro, dejando una columna de luz.
			_move_cam(Vector2(40, -220), 1.15, 3.6)
			_sfx("critico", -6.0)
			b.tween_property(_column, "modulate:a", 0.35, 1.0)
			b.tween_property(_column, "modulate:a", 0.0, 1.6).set_delay(2.4)
			b.tween_property(_soul, "position", Vector2(60, -720), 3.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
			b.tween_property(_soul_glow, "modulate:a", 0.0, 3.0).set_delay(0.6)
			for i in _sparks.size():
				var spark := _sparks[i]
				spark.position = Vector2(60 + (i - 1) * 22, -110)
				b.tween_property(spark, "modulate:a", 0.9, 0.3).set_delay(0.3 + i * 0.25)
				b.tween_property(spark, "position:y", -620.0, 3.2).set_delay(0.3 + i * 0.25).set_trans(Tween.TRANS_SINE)
				b.tween_property(spark, "modulate:a", 0.0, 1.2).set_delay(2.2 + i * 0.25)
			b.tween_property(_hero_glow, "modulate:a", 0.25, 2.0).set_delay(1.0)
		"dawn":  # Amanece: la iglesia recupera su luz, los faroles se encienden en dorado.
			_move_cam(Vector2(0, -30), 0.72, 5.2)
			b.tween_property(_room, "modulate", PAL.CHURCH_LIT, 4.0).set_trans(Tween.TRANS_SINE)
			b.tween_property(_hero, "modulate", Color.WHITE, 3.0)
			for i in _lights.size():
				if i != 1:
					b.tween_callback(_relight.bind(i)).set_delay(0.4 + i * 0.35)
			for i in _dawn.size():
				var target: float = _dawn[i].get_meta("alpha")
				b.tween_property(_dawn[i], "modulate:a", target, 3.0).set_delay(0.5 + i * 0.3)
			b.tween_callback(_look.bind(&"idle_down")).set_delay(2.6)  # Te mira: terminó
	_beat = b


## El ladrillo salió: la iglesia tiembla, cae polvo y las luces titilan.
func _tremble() -> void:
	_sfx("golpe", -1.0)
	_sfx("carga", -4.0)
	_rumble(4.0, 10.0, 2.2)
	_punch(1.04)
	for dust in _dust:
		dust.visible = true
		dust.stop()
		dust.play(&"loop")
	for i in _lights.size():
		var t := create_tween()
		t.tween_property(_lights[i]["glow"], "modulate:a", 0.15, 0.08).set_delay(0.1 * i)
		t.tween_property(_lights[i]["glow"], "modulate:a", 0.4, 0.15)


## El aro se traga a un diablito: gira, se encoge y desaparece en el centro.
func _pull_devil(i: int) -> void:
	var devil := _devils[i]
	_sfx("huir", -4.0, 0.1)
	var t := create_tween().set_parallel(true)
	t.tween_property(devil, "position", RIFT_POS, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(devil, "rotation", TAU * 1.5, 0.7).set_ease(Tween.EASE_IN)
	t.tween_property(devil, "scale", Vector2.ZERO, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(devil, "modulate", Color(PAL.DEVIL_RED, 0.0), 0.7)


## Golpe final: destello rojo, el aro implota y el suelo queda limpio.
func _snap_shut() -> void:
	_sfx("cambio_jefe")
	_sfx("critico", -3.0)
	_shake(14.0, 0.8)
	_punch(1.08)
	_pulse(PAL.DEVIL_RED, 0.5)
	_boss.visible = false
	for devil in _devils:
		devil.visible = false
	_rift_ring.visible = true
	_rift_ring.stop()
	_rift_ring.play(&"loop")
	var t := create_tween().set_parallel(true)
	t.tween_property(_rift_ring, "scale", Vector2(1.0, 0.4), 0.45).from(Vector2(9.0, 3.4)).set_ease(Tween.EASE_IN)
	t.tween_property(_rift_ring, "modulate:a", 0.0, 0.45).from(1.0)
	t.tween_property(_rift_glow, "scale", Vector2(0.2, 0.08), 0.4).set_ease(Tween.EASE_IN)
	t.tween_property(_rift_glow, "modulate:a", 0.0, 0.5)
	t.tween_property(_patch, "modulate:a", 1.0, 0.5).set_delay(0.1)


## La jaula se rompe en luz dorada: el alma de Cantuña es libre. Entra la música del final.
func _break_cage() -> void:
	_sfx("agua_bendita")
	_sfx("critico", -4.0)
	_shake(6.0, 0.4)
	_pulse(PAL.VOICE_FATHER, 0.45)
	soul_freed.emit()
	_start_music(2.5)
	_burst.visible = true
	_burst.stop()
	_burst.play(&"loop")
	var t := create_tween().set_parallel(true)
	t.tween_property(_cage, "position:y", _cage.position.y + 60.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(_cage, "rotation", 0.5, 0.6)
	t.tween_property(_cage, "modulate:a", 0.0, 0.6)
	t.tween_property(_soul, "scale", Vector2.ONE * (SOUL_SCALE + 2.0), 0.3).set_trans(Tween.TRANS_BACK)
	t.tween_property(_soul_glow, "modulate:a", 0.6, 0.3)
	t.tween_property(_hero, "modulate", PAL.CHURCH_DIM.darkened(0.3), 0.6)


## Apaga la luz "i" (titila y se apaga).
func _put_out(i: int) -> void:
	var light: Dictionary = _lights[i]
	var flame: CanvasItem = light["flame"]
	var t := create_tween()
	t.tween_property(flame, "modulate:a", 0.25, 0.05)
	t.tween_property(flame, "modulate:a", 0.8, 0.05)
	t.tween_property(flame, "modulate:a", 0.0, 0.1)
	t.parallel().tween_property(light["glow"], "modulate:a", 0.0, 0.2)
	if light["lamp"] != null:
		t.tween_callback(_lamp_off.bind(light["lamp"]))
	_sfx("quemadura", -12.0, 0.1)


func _lamp_off(lamp: Sprite2D) -> void:
	lamp.region_rect = LAMP_OFF
	lamp.modulate = Color(PAL.CHURCH_DARK.lightened(0.1), 1.0)


## Enciende la luz "i" en dorado (la luz del alma / del amanecer).
func _relight(i: int) -> void:
	var light: Dictionary = _lights[i]
	var lamp: Sprite2D = light["lamp"]
	if lamp != null:
		lamp.region_rect = LAMP_ON
	var flame: CanvasItem = light["flame"]
	var glow: Sprite2D = light["glow"]
	glow.modulate = Color(PAL.VOICE_FATHER, glow.modulate.a)
	var t := create_tween().set_parallel(true)
	t.tween_property(flame, "modulate", Color(PAL.VOICE_FATHER, 1.0), 0.5)
	t.tween_property(glow, "modulate:a", 0.45, 0.8)
	_sfx("quemadura", -10.0, 0.1)


## Estado final de la historia de golpe (al saltar con Esc o en "Gracias por jugar").
func _apply_dawn() -> void:
	_fast_forward(_beat)
	_kill(_camera)
	_kill(_shaking)
	_kill(_punching)
	_kill(_boss_anim)
	_shaker.position = Vector2.ZERO
	_shaker.scale = Vector2.ONE
	_text.modulate.a = 0.0
	for node: CanvasItem in [_brick, _boss, _cage, _soul, _soul_glow, _column, _shield, _burst, _rift_ring] + _devils + _sparks + _dust:
		node.visible = false
	_rift_glow.modulate.a = 0.0
	_patch.modulate.a = 1.0
	_cage_glow.modulate.a = 0.0
	_room.modulate = PAL.CHURCH_LIT
	_hero.modulate = Color.WHITE
	_hero_glow.modulate.a = 0.25
	for light: Dictionary in _lights:
		if light["lamp"] != null:
			(light["lamp"] as Sprite2D).region_rect = LAMP_ON
		(light["flame"] as CanvasItem).modulate = Color(PAL.VOICE_FATHER, 1.0)
		(light["glow"] as CanvasItem).modulate = Color(PAL.VOICE_FATHER, 0.45)
	for sprite in _dawn:
		sprite.modulate.a = sprite.get_meta("alpha")
	for bar in _bars:
		bar.custom_minimum_size.y = BAR_HEIGHT
	_look(&"idle_down")
	_set_cam(Vector2(0, -30), 0.72)


func _look(anim: StringName) -> void:
	_hero.play(anim)


# ---------------------------------------------------------------------------
# EFECTOS (los mismos que boss_entrance.gd)
# ---------------------------------------------------------------------------

func _start_boss_anim() -> void:
	_kill(_boss_anim)
	_boss_anim = create_tween().set_loops()
	for i in BOSS_FRAMES.size():
		_boss_anim.tween_callback(_set_boss_frame.bind(i))
		_boss_anim.tween_interval(0.25)


func _set_boss_frame(i: int) -> void:
	_boss_frame = i
	_update_boss()


func _set_boss_rows(rows: float) -> void:
	_boss_rows = rows
	_update_boss()


func _update_boss() -> void:
	var rows := floorf(_boss_rows)
	_boss.region_rect = Rect2(BOSS_FRAMES[_boss_frame], Vector2(BOSS_CELL, rows))
	_boss.position.y = BOSS_FLOOR_Y - rows * BOSS_SCALE


func _shake(strength: float, time: float) -> void:
	_rumble(strength, 0.0, time)


func _rumble(from: float, to: float, time: float) -> void:
	if _fast:
		return
	_kill(_shaking)
	_shaking = create_tween()
	var steps := maxi(1, int(time / 0.04))
	for i in steps:
		var k := lerpf(from, to, float(i) / steps)
		var offset := Vector2(_rng.randf_range(-k, k), _rng.randf_range(-k, k)).round()
		_shaking.tween_property(_shaker, "position", offset, 0.04)
	_shaking.tween_property(_shaker, "position", Vector2.ZERO, 0.05)


func _punch(amount: float) -> void:
	if _fast:
		return
	_kill(_punching)
	_punching = create_tween()
	_punching.tween_property(_shaker, "scale", Vector2.ONE * amount, 0.06)
	_punching.tween_property(_shaker, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_SINE)


func _pulse(color: Color, alpha: float) -> void:
	if _fast:
		return
	var t := create_tween()
	t.tween_property(_flash, "color", Color(color, alpha), 0.1)
	t.tween_property(_flash, "color", Color(color, 0.0), 0.7)


func _move_cam(center: Vector2, zoom: float, time: float, trans: Tween.TransitionType = Tween.TRANS_SINE) -> void:
	_cam_center = center
	_cam_zoom = zoom
	_kill(_camera)
	_camera = create_tween().set_parallel(true)
	_camera.tween_property(_cam, "scale", Vector2.ONE * zoom, time).set_trans(trans).set_ease(Tween.EASE_IN_OUT)
	_camera.tween_property(_cam, "position", -center * zoom, time).set_trans(trans).set_ease(Tween.EASE_IN_OUT)


func _set_cam(center: Vector2, zoom: float) -> void:
	_cam_center = center
	_cam_zoom = zoom
	_cam.scale = Vector2.ONE * zoom
	_cam.position = -center * zoom


## El texto aparece junto a quien habla (donde va a estar con la cámara de este paso).
func _place_text(anchor: Vector2) -> void:
	var point := _stage.global_position + (anchor - _cam_center) * _cam_zoom
	var view := _root.size
	var x := clampf(point.x - TEXT_WIDTH * 0.5, 16.0, maxf(16.0, view.x - TEXT_WIDTH - 16.0))
	var y := clampf(point.y - TEXT_HEIGHT, BAR_HEIGHT + 8.0, maxf(BAR_HEIGHT + 8.0, view.y - TEXT_HEIGHT - BAR_HEIGHT - 8.0))
	_text_base = Vector2(x, y)
	_text.position = _text_base


func _shake_text() -> void:
	_jitter = create_tween().set_loops()
	_jitter.tween_property(_text, "position", _text_base + Vector2(1, 0), 0.06)
	_jitter.tween_property(_text, "position", _text_base + Vector2(-1, 1), 0.06)
	_jitter.tween_property(_text, "position", _text_base, 0.06)
	_jitter.tween_interval(0.25)


## Vida de fondo: el hijo respira, el alma y las luces titilan.
func _start_ambience() -> void:
	var breath := create_tween().set_loops()
	breath.tween_property(_hero, "offset:y", -0.5, 0.9).set_trans(Tween.TRANS_SINE)
	breath.tween_property(_hero, "offset:y", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
	var soul := create_tween().set_loops()
	soul.tween_property(_soul, "self_modulate:a", 0.65, 1.0).set_trans(Tween.TRANS_SINE)
	soul.tween_property(_soul, "self_modulate:a", 1.0, 1.0).set_trans(Tween.TRANS_SINE)
	var bob := create_tween().set_loops()
	bob.tween_property(_soul, "offset:y", -1.5, 1.3).set_trans(Tween.TRANS_SINE)
	bob.tween_property(_soul, "offset:y", 0.0, 1.3).set_trans(Tween.TRANS_SINE)
	for i in _lights.size():
		var flicker := create_tween().set_loops()
		var glow_sprite: Sprite2D = _lights[i]["glow"]
		flicker.tween_property(glow_sprite, "self_modulate:a", 0.75, 0.2 + i * 0.03)
		flicker.tween_property(glow_sprite, "self_modulate:a", 1.0, 0.25 + i * 0.02)


# ---------------------------------------------------------------------------
# ESCENARIO (todo con arte que ya existe en el proyecto)
# ---------------------------------------------------------------------------

func _build() -> void:
	if _built:
		return
	_built = true
	_hold = Timer.new()
	_hold.one_shot = true
	_hold.timeout.connect(_on_hold_timeout)
	add_child(_hold)

	_glow_tex = GradientTexture2D.new()  # Halo de luz (se genera aquí: no es un archivo)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	_glow_tex.gradient = gradient
	_glow_tex.width = 64
	_glow_tex.height = 64
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)
	_additive = CanvasItemMaterial.new()
	_additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_back = _full_rect(PAL.BLACK)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stage)
	_shaker = Node2D.new()
	_stage.add_child(_shaker)
	_cam = Node2D.new()
	_shaker.add_child(_cam)

	# La sala del jefe: fondo del combate (+ copias en espejo para el plano general).
	_room = Node2D.new()
	_room.modulate = PAL.CHURCH_DIM
	_cam.add_child(_room)
	var church := Sprite2D.new()
	church.texture = TEX_CHURCH
	church.scale = Vector2(2, 2)
	_room.add_child(church)
	for side: float in [-1.0, 1.0]:
		var mirror := Sprite2D.new()
		mirror.texture = TEX_CHURCH
		mirror.scale = Vector2(2, 2)
		mirror.flip_h = true
		mirror.position.x = side * 1280.0
		_room.add_child(mirror)
	# Suelo limpio (el lado espejo del mismo dibujo) que tapa el aro rojo cuando se cierra.
	_patch = Sprite2D.new()
	_patch.texture = TEX_CHURCH
	_patch.region_enabled = true
	_patch.region_rect = RIFT_PATCH
	_patch.flip_h = true
	_patch.scale = Vector2(2, 2)
	_patch.position = RIFT_POS
	_patch.modulate.a = 0.0
	_room.add_child(_patch)

	# Luz del amanecer: halos dorados desde lo alto y rayos inclinados (se encienden al final).
	for data: Array in [[Vector2(0, -420), Vector2(28, 12), 0.0, 0.3],
			[Vector2(-300, -160), Vector2(2.2, 16), 0.35, 0.14],
			[Vector2(-60, -160), Vector2(1.6, 16), 0.35, 0.1],
			[Vector2(220, -160), Vector2(2.0, 16), 0.35, 0.12]]:
		var ray := _glow(data[0], Color(PAL.VOICE_FATHER, 0.0), 32.0)
		ray.scale = data[1]
		ray.rotation = data[2]
		ray.set_meta("alpha", data[3])
		_dawn.append(ray)

	# Luces de la sala: faroles colgados y llamas sobre las antorchas pintadas (encendidas).
	for data: Dictionary in LIGHTS:
		var x: float = data["x"]
		var light := {}
		if data["lamp"]:
			_room.add_child(_region_sprite(TEX_TILES, CHAIN, Vector2(x, -312), 3))
			light["glow"] = _glow(Vector2(x, -212), Color(PAL.FIRE, 0.4), 150.0)
			var lamp := _region_sprite(TEX_TILES, LAMP_ON, Vector2(x, -216), 3)
			_cam.add_child(lamp)
			light["lamp"] = lamp
			light["flame"] = lamp
		else:
			light["glow"] = _glow(Vector2(x, -250), Color(PAL.FIRE, 0.4), 190.0)
			var flame := _anim_sprite(TEX_FLAME, Vector2(16, 24), _row_frames(0.0, 16.0), 8.0, 2)
			flame.position = Vector2(x, -258)
			light["flame"] = flame
			light["lamp"] = null
		_lights.append(light)

	# El último ladrillo (mismo color que LastBrick) y el hueco oscuro que deja.
	_hole = ColorRect.new()
	_hole.color = PAL.BLACK
	_hole.position = BRICK_RECT.position
	_hole.size = BRICK_RECT.size
	_hole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room.add_child(_hole)
	_brick = ColorRect.new()
	_brick.color = PAL.BRICK
	_brick.position = BRICK_RECT.position
	_brick.size = BRICK_RECT.size
	_brick.pivot_offset = BRICK_RECT.size * 0.5
	_brick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_room.add_child(_brick)
	var mortar := ColorRect.new()
	mortar.color = PAL.STONE_DARK
	mortar.position = Vector2(0, BRICK_RECT.size.y - 4.0)
	mortar.size = Vector2(BRICK_RECT.size.x, 4)
	mortar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brick.add_child(mortar)
	# Polvo que cae del muro al temblar (fx/impact.png en gris).
	for pos: Vector2 in [BRICK_RECT.get_center(), Vector2(-180, -250), Vector2(240, -280)]:
		var dust := _anim_sprite(TEX_IMPACT, Vector2(32, 32), _row_frames(0.0, 32.0), 10.0, 3, false)
		dust.position = pos
		dust.modulate = Color(PAL.DEVIL_GRAY, 0.7)
		dust.visible = false
		dust.animation_finished.connect(dust.hide)
		_dust.append(dust)

	# El paso de los demonios: el aro rojo del suelo brilla; el diablo mayor asoma por él.
	_rift_glow = _glow(RIFT_POS, Color(PAL.DEVIL_RED, 0.0), 32.0)
	_rift_glow.scale = Vector2(5.4, 2.1)
	_rift_ring = _anim_sprite(TEX_SCARE, Vector2(48, 48), _row_frames(0.0, 48.0), 12.0, 4, false)
	_rift_ring.position = RIFT_POS
	_rift_ring.modulate = PAL.DEVIL_RED
	_rift_ring.visible = false
	_boss = Sprite2D.new()
	_boss.texture = TEX_BOSS
	_boss.centered = false
	_boss.region_enabled = true
	_boss.scale = Vector2(BOSS_SCALE, BOSS_SCALE)
	_boss.position.x = BOSS_X - BOSS_CELL * 0.5 * BOSS_SCALE
	_boss.self_modulate = PAL.BOSS_TINT_GRAY.darkened(0.45)  # Vencido: gris apagado
	_boss.visible = false
	_cam.add_child(_boss)
	_set_boss_rows(0.0)
	_eyes = Node2D.new()
	_eyes.position = Vector2(32, 11)
	_eyes.modulate.a = 0.0
	_boss.add_child(_eyes)
	_glow(Vector2.ZERO, Color(PAL.BOSS_EYE, 0.6), 9.0, _eyes)
	for gap: float in [0.0, EYE_GAP]:
		for pixel in EYE_PIXELS:
			var rect := ColorRect.new()
			rect.color = PAL.BOSS_EYE
			rect.size = Vector2.ONE
			rect.position = pixel + Vector2(gap, 0) - _eyes.position
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_eyes.add_child(rect)
	# Diablitos rojo, azul y verde junto al aro (los arrastra de vuelta).
	var textures: Array[Texture2D] = [TEX_RED, TEX_BLUE, TEX_GREEN]
	for i in 3:
		var devil := _anim_sprite(textures[i], Vector2(32, 32), _row_frames(0.0, 32.0), 5.0, 3)
		devil.position = DEVIL_POS[i]
		devil.modulate.a = 0.0
		_devils.append(devil)

	# Jaula con el alma de Cantuña (JaulaAlma en la sala). Los barrotes, delante del alma.
	_cage_glow = _glow(CAGE_POS, Color(PAL.SOUL_LIGHT, 0.35), 110.0)
	_soul_glow = _glow(Vector2.ZERO, Color(PAL.VOICE_FATHER, 0.25), 90.0)
	_soul = _anim_sprite(TEX_FLAME, Vector2(16, 24), _row_frames(0.0, 16.0), 6.0, int(SOUL_SCALE))
	_soul.position = CAGE_POS + Vector2(0, 2)
	_soul.modulate = PAL.VOICE_FATHER
	_soul_glow.reparent(_soul, false)
	_soul_glow.scale /= SOUL_SCALE
	_soul_glow.show_behind_parent = true
	_cage = Node2D.new()
	_cage.position = CAGE_POS
	_cam.add_child(_cage)
	_cage.add_child(_region_sprite(TEX_TILES, CHAIN, Vector2(0, -90), 3))
	_cage.add_child(_region_sprite(TEX_TILES, CAGE, Vector2.ZERO, 3))
	_burst = _anim_sprite(TEX_HOLY, Vector2(32, 32), _row_frames(0.0, 32.0), 10.0, 5, false)
	_burst.position = CAGE_POS
	_burst.modulate = PAL.VOICE_FATHER
	_burst.visible = false
	_burst.animation_finished.connect(_burst.hide)
	_column = _glow(Vector2(60, -420), Color(PAL.VOICE_FATHER, 0.0), 32.0)
	_column.scale = Vector2(2.2, 14)
	for i in 3:
		var spark := _anim_sprite(TEX_FLAME, Vector2(16, 24), _row_frames(0.0, 16.0), 9.0, 1)
		spark.modulate = Color(PAL.VOICE_FATHER, 0.0)
		_sparks.append(spark)

	# El hijo de Cantuña con el poncho y el brillo dorado del poncho (fx/shield.png).
	_hero_glow = _glow(HERO_POS, Color(PAL.VOICE_FATHER, 0.0), 120.0)
	_hero = AnimatedSprite2D.new()
	_hero.sprite_frames = _hero_frames()
	_hero.scale = Vector2(HERO_SCALE, HERO_SCALE)
	_hero.position = HERO_POS
	_hero.modulate = PAL.CHURCH_DIM
	_cam.add_child(_hero)
	_hero.play(&"idle_up")
	_shield = Sprite2D.new()
	_shield.texture = TEX_SHIELD
	_shield.position = HERO_POS
	_shield.scale = Vector2(3, 3)
	_shield.modulate = Color(PAL.VOICE_FATHER, 0.0)
	_shield.material = _additive
	_cam.add_child(_shield)

	_flash = _full_rect(Color(PAL.DEVIL_RED, 0.0))

	# Voz junto a quien habla (estilo del HUD: pixelcraft, contorno negro).
	_text = _label(24)
	_text.size = Vector2(TEXT_WIDTH, TEXT_HEIGHT)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.visible_characters = 0

	# "FIN" sobre la iglesia en paz.
	_fin = _label(96)
	_fin.text = FIN_TEXT
	_fin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fin.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fin.add_theme_color_override("font_color", PAL.VOICE_FATHER)
	_fin.add_theme_constant_override("outline_size", 10)
	_set_box(_fin, 0.0, 0.4, 1.0, 0.4, Vector2(0, -70), Vector2(0, 70))
	_fin.modulate.a = 0.0

	# Franjas de cine arriba y abajo.
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0, 1)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		bar.grow_vertical = Control.GROW_DIRECTION_END if top else Control.GROW_DIRECTION_BEGIN
		bar.custom_minimum_size = Vector2(0, 0)
		_root.add_child(bar)
		_bars.append(bar)

	# Créditos y despedida.
	_credits_bg = _full_rect(Color(PAL.BLACK, 0.0))
	_head = _label(32)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_head.add_theme_color_override("font_color", PAL.VOICE_FATHER)
	_set_box(_head, 0.0, 0.5, 1.0, 0.5, Vector2(0, -110), Vector2(0, -60))
	_head.modulate.a = 0.0
	_body = _label(24)
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_theme_constant_override("line_spacing", 10)
	_set_box(_body, 0.0, 0.5, 1.0, 0.5, Vector2(0, -36), Vector2(0, 160))
	_body.modulate.a = 0.0
	_thanks = _label(48)
	_thanks.text = THANKS_TEXT
	_thanks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_thanks.add_theme_color_override("font_color", PAL.VOICE_FATHER)
	_thanks.add_theme_constant_override("outline_size", 6)
	_set_box(_thanks, 0.0, 0.5, 1.0, 0.5, Vector2(0, -150), Vector2(0, -80))
	_thanks.modulate.a = 0.0
	var center := Control.new()  # Punto fijo en el centro de la pantalla para el hijo
	center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	_thanks_glow = Sprite2D.new()
	_thanks_glow.texture = _glow_tex
	_thanks_glow.material = _additive
	_thanks_glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_thanks_glow.scale = Vector2.ONE * (220.0 / 64.0)
	_thanks_glow.position = Vector2(0, 20)
	_thanks_glow.modulate = Color(PAL.VOICE_FATHER, 0.0)
	center.add_child(_thanks_glow)
	_thanks_hero = AnimatedSprite2D.new()
	_thanks_hero.sprite_frames = _hero.sprite_frames
	_thanks_hero.scale = Vector2(4, 4)
	_thanks_hero.position = Vector2(0, 20)
	_thanks_hero.modulate.a = 0.0
	center.add_child(_thanks_hero)
	_thanks_prompt = _label(18)
	_thanks_prompt.text = THANKS_PROMPT
	_thanks_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_thanks_prompt.add_theme_color_override("font_color", PAL.TEXT_DIM)
	_set_box(_thanks_prompt, 0.0, 0.5, 1.0, 0.5, Vector2(0, 110), Vector2(0, 140))
	_thanks_prompt.modulate.a = 0.0

	_fade = _full_rect(Color(PAL.BLACK, 1.0))

	_hint = _label(14)
	_hint.text = HINT_STORY
	_hint.add_theme_color_override("font_color", PAL.TEXT_DIM)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -440.0
	_hint.offset_top = -36.0
	_hint.offset_right = -16.0
	_hint.offset_bottom = -12.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.modulate.a = 0.0

	_start_ambience()


func _hero_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	_add_anim(frames, &"idle_down", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(0.0, 32.0), 5.0)
	_add_anim(frames, &"idle_up", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(32.0, 32.0), 5.0)
	_add_anim(frames, &"idle_left", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(64.0, 32.0), 5.0)
	_add_anim(frames, &"idle_right", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(96.0, 32.0), 5.0)
	return frames


func _set_box(control: Control, left: float, top: float, right: float, bottom: float, from: Vector2, to: Vector2) -> void:
	control.anchor_left = left
	control.anchor_top = top
	control.anchor_right = right
	control.anchor_bottom = bottom
	control.offset_left = from.x
	control.offset_top = from.y
	control.offset_right = to.x
	control.offset_bottom = to.y


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", PAL.TEXT)
	label.add_theme_color_override("font_outline_color", PAL.TEXT_OUTLINE)
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(label)
	return label


func _full_rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(rect)
	return rect


## Halo de luz suave (suma luz, como las PointLight2D de la sala, pero sin luces 2D).
func _glow(pos: Vector2, color: Color, radius: float, parent: Node = null) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = _glow_tex
	sprite.material = _additive
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.scale = Vector2.ONE * (radius * 2.0 / 64.0)
	sprite.position = pos
	sprite.modulate = color
	(parent if parent != null else _cam).add_child(sprite)
	return sprite


func _region_sprite(tex: Texture2D, region: Rect2, pos: Vector2, sprite_scale: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.region_enabled = true
	sprite.region_rect = region
	sprite.position = pos
	sprite.scale = Vector2(sprite_scale, sprite_scale)
	return sprite


func _row_frames(y: float, step: float) -> Array:
	return [Vector2(0, y), Vector2(step, y), Vector2(step * 2.0, y), Vector2(step * 3.0, y)]


func _anim_sprite(tex: Texture2D, cell: Vector2, origins: Array, fps: float, sprite_scale: int, loop: bool = true) -> AnimatedSprite2D:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	_add_anim(frames, &"loop", tex, cell, origins, fps, loop)
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.scale = Vector2(sprite_scale, sprite_scale)
	_cam.add_child(sprite)
	if loop:
		sprite.play(&"loop")
	return sprite


func _add_anim(frames: SpriteFrames, anim: StringName, tex: Texture2D, cell: Vector2, origins: Array, fps: float, loop: bool = true) -> void:
	frames.add_animation(anim)
	frames.set_animation_speed(anim, fps)
	frames.set_animation_loop(anim, loop)
	for origin: Vector2 in origins:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(origin, cell)
		frames.add_frame(anim, atlas)

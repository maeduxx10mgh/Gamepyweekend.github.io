## CINEMÁTICA DE ENTRADA DEL JEFE FINAL (Nivel 7). Se cuenta DESDE DENTRO del mundo, como
## la intro: el hijo de Cantuña entra en la sala, las antorchas se apagan una a una, el
## diablo mayor sale del suelo, enseña sus tres colores (gris, rojo, azul) y se burla; el
## alma de Cantuña le da valor a su hijo. Cartel "DIABLO MAYOR" y destello: a jugar.
## Historia del "Concepto de Lore 1" (pág. 1 y 3).
##
## Se instancia en scenes/nivel7_jefe.tscn (nodo "CinematicaJefe"). Al cargar la sala:
##   - Se muestra si el jefe NO está derrotado y aún no se vio (bandera FLAG). Morir,
##     "Rejugar" o volver a entrar no la repiten (la bandera se guarda en la partida).
##   - Si no toca, se borra sola sin mostrar nada.
## Mientras dura: juego en pausa (pistas, diablo, combate quietos), controles del jugador
## desactivados y toda tecla/clic se queda aquí: el combate no puede empezar.
##
## Controles: cualquier tecla / clic = completa la frase o pasa a la siguiente.
##            Esc = salta toda la cinemática. Sin tocar nada dura ~27 s.
##
## Música (AudioManager): al entrar en la sala, AudioManager apaga la música y toca el
## remate "entrada_jefe"; esta cinemática pone AudioManager.boss_music_held = true para
## que la música "jefe" NO entre sola a los 3,5 s: la arranca aquí cuando el diablo
## termina de salir del suelo (o al saltar / terminar, si no llegó a sonar).
##
## Ligera y apta para Web: sprites que ya existen, Tweens, sin vídeo, shaders ni hilos.
## Para verla otra vez: borra user://partida.json, o abre esta escena sola (F6).
extends CanvasLayer

## Se emite al terminar la cinemática o al saltarla.
signal finished
## Empieza la frase "index". speaker = "padre" o "diablo".
signal line_started(index: int, speaker: String)
## El diablo mayor terminó de salir del suelo (aquí entra la música "jefe").
signal boss_revealed
## Sale el cartel "DIABLO MAYOR".
signal title_shown

const FLAG := "cinematica_jefe_vista"  ## Bandera de GameState: ya se vio
const MUSIC_BOSS := "jefe"             ## Pista de AudioManager desde la aparición del jefe
const PAL := preload("res://scripts/cinematics/cinematic_palette.gd")

const FONT := preload("res://assets/fonts/pixelcraft.ttf")
const TEX_CHURCH := preload("res://assets/sprites/env/battle_bg.png")
const TEX_HERO_IDLE := preload("res://assets/sprites/player/IDLE PONCHO1.png")
const TEX_HERO_RUN := preload("res://assets/sprites/player/RUN PONCHO3.png")
const TEX_BOSS := preload("res://assets/sprites/enemys/Jefe.png")
const TEX_FLAME := preload("res://assets/sprites/fx/flame.png")
const TEX_SCARE := preload("res://assets/sprites/fx/scare.png")
const TEX_IMPACT := preload("res://assets/sprites/fx/impact.png")
const TEX_TILES := preload("res://assets/tiles/Tiles Iglesia2.png")  # Farol y jaula de la sala

const PADRE := "padre"
const DIABLO := "diablo"
## Guion: quién habla, qué dice y cuánto se queda la frase completa.
## "cues" = palabras que disparan algo en escena al escribirse (los colores del jefe).
## La pantalla no admite Á É Í Ó Ú Ñ mayúsculas.
const LINES: Array[Dictionary] = [
	{"who": DIABLO, "text": "Je, je... hijo de Cantuña. Por fin subiste.", "hold": 1.0},
	{"who": DIABLO, "text": "Tú pusiste el último ladrillo. Tú nos abriste la puerta.", "hold": 1.1},
	{"who": DIABLO, "text": "Gris... rojo... azul... ¿Con qué piensas herirme?", "hold": 0.9,
			"cues": ["Gris", "rojo", "azul"]},
	{"who": DIABLO, "text": "Tu padre se queda conmigo. Y tú también.", "hold": 1.0},
	{"who": PADRE, "text": "Hijo... no le temas. Estoy contigo.", "hold": 1.3},
	{"who": PADRE, "text": "Mi poncho te cubre. Véncelo... y libérame.", "hold": 1.3},
]
const TITLE_TEXT := "DIABLO MAYOR"
const SUBTITLE_TEXT := "Guardián del alma de Cantuña"
const TITLE_HOLD := 2.2
const HINT_TEXT := "Esc: saltar     tecla o clic: seguir"

const CHARS_PER_SECOND := 30.0
const PAUSE_COMMA := 0.2
const PAUSE_STOP := 0.35
const PAUSE_DOTS := 0.5
const TEXT_WIDTH := 560.0
const TEXT_HEIGHT := 84.0
const BAR_HEIGHT := 56.0  # Franjas negras de cine (arriba y abajo)

# --- Escenario (coordenadas del escenario: 0,0 = centro de la pantalla con zoom 1) ---
const HERO_SCALE := 3.0
const HERO_POS := Vector2(-300, 185)
const BOSS_SCALE := 6.0
const BOSS_X := 320.0         # Centro del aro rojo pintado en battle_bg (donde pelea el jefe)
const BOSS_FLOOR_Y := 240.0   # Línea del suelo por la que sale
const BOSS_CELL := 64.0
const BOSS_FRAMES: Array[Vector2] = [Vector2(0, 0), Vector2(64, 0), Vector2(0, 64), Vector2(64, 64)]
const PEEK_ROWS := 15.0       # Filas del jefe que asoman del suelo (cuernos y ojos)
## Píxeles de un ojo en Jefe.png (cuadro 1, ojo izquierdo); el derecho está 6 px a la derecha.
const EYE_PIXELS: Array[Vector2] = [Vector2(27, 9), Vector2(28, 9), Vector2(29, 9), Vector2(30, 9),
		Vector2(27, 10), Vector2(30, 10), Vector2(27, 11), Vector2(30, 11), Vector2(28, 12), Vector2(29, 12)]
const EYE_GAP := 6.0
const CAGE_POS := Vector2(20, -150)
const LAMP_ON := Rect2(64, 96, 32, 32)    # Farol encendido (Tiles Iglesia2, como Antorcha* en la sala)
const LAMP_OFF := Rect2(64, 128, 32, 32)  # Farol apagado
const CHAIN := Rect2(64, 64, 32, 32)      # Cadena del farol
const CAGE := Rect2(33, 65, 30, 30)       # Jaula del alma (JaulaAlma en la sala)
## Luces que se apagan, en orden: farol / antorcha pintada, de fuera hacia dentro.
const LIGHTS: Array[Dictionary] = [
	{"x": -560.0, "lamp": true}, {"x": 560.0, "lamp": true},
	{"x": -448.0, "lamp": false}, {"x": 448.0, "lamp": false},
	{"x": -200.0, "lamp": true}, {"x": 200.0, "lamp": true},
]
const FATHER_LIGHT := 4  # El farol que el alma del padre vuelve a encender (el del hijo)
const ANCHOR_DEVIL := Vector2(320, -170)
const ANCHOR_EYES := Vector2(320, 120)
const ANCHOR_FATHER := Vector2(-260, -110)  # Junto a la jaula, del lado del hijo (no tapa al diablo)

## Mostrarla aunque ya se haya visto o el jefe esté derrotado (solo para pruebas).
@export var always_play: bool = false

enum State { OPENING, TYPING, HOLDING, TITLE, OUTRO, DONE }
var _state := State.OPENING
var _standalone := false
var _paused_by_me := false
var _held_music := false  # Pusimos AudioManager.boss_music_held = true
var _player: Player = null
var _line := -1
var _fast := false  # Adelantando (tecla): sin sonidos ni temblores repetidos

var _main: Tween = null     # Apertura / cartel / final
var _typing: Tween = null   # Máquina de escribir
var _beat: Tween = null     # Lo que pasa en escena con cada frase
var _jitter: Tween = null   # Temblor del texto del diablo
var _camera: Tween = null   # Movimiento de cámara
var _shaking: Tween = null  # Temblor de pantalla
var _punching: Tween = null # Golpe de zoom
var _boss_anim: Tween = null
var _hold: Timer = null
var _rng := RandomNumberGenerator.new()

var _cam_center := Vector2.ZERO  # A dónde mira (o va a mirar) la cámara
var _cam_zoom := 1.0
var _boss_rows := 0.0
var _boss_frame := 0
var _boss_color := 0  # 0 gris, 1 rojo, 2 azul (como el combate)

var _root: Control
var _back: ColorRect
var _stage: Control
var _shaker: Node2D
var _cam: Node2D
var _room: Node2D     # Lo que se oscurece (iglesia, cadenas)
var _church: Sprite2D
var _lights: Array[Dictionary] = []  # {"flame", "glow", "lamp", "ember"}
var _cage: Node2D
var _cage_glow: Sprite2D
var _soul: AnimatedSprite2D
var _aura: Sprite2D
var _boss: Sprite2D
var _eyes: Node2D
var _base_flames: Array[AnimatedSprite2D] = []
var _ring: AnimatedSprite2D
var _hero_glow: Sprite2D
var _hero: AnimatedSprite2D
var _flash: ColorRect
var _bars: Array[ColorRect] = []
var _text: Label
var _text_base := Vector2.ZERO
var _band: ColorRect
var _title: Label
var _subtitle: Label
var _stripe: Control
var _hint: Label
var _fade: ColorRect
var _glow_tex: GradientTexture2D
var _additive: CanvasItemMaterial


func _ready() -> void:
	layer = 10  # Encima del HUD (1), del combate (2) y del tutorial (3)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_standalone = get_parent() == get_tree().root
	if not _should_play():
		queue_free()
		return
	# La música "jefe" la arranca esta cinemática (no el temporizador de AudioManager).
	AudioManager.boss_music_held = true
	_held_music = true
	_rng.randomize()
	_build()
	_hold = Timer.new()
	_hold.one_shot = true
	_hold.timeout.connect(_on_hold_timeout)
	add_child(_hold)
	get_tree().paused = true
	_paused_by_me = true
	_grab_player.call_deferred()
	_start_ambience()
	_open()


func _exit_tree() -> void:
	if _paused_by_me:  # Por si la sala cambia a mitad
		get_tree().paused = false
		_paused_by_me = false
	if _held_music:
		_release_music(1.0)


func _should_play() -> bool:
	if always_play or _standalone:
		return true
	return not GameState.has_flag(GameState.JEFE_DERROTADO) and not GameState.has_flag(FLAG)


func _grab_player() -> void:
	if _state == State.DONE or _standalone or not is_inside_tree():
		return
	_player = WorldObject.find_player(self)
	if _player != null:
		_player.controls_enabled = false


## Suelta la música del jefe: AudioManager vuelve a mandar y suena "jefe".
func _release_music(fade: float) -> void:
	_held_music = false
	AudioManager.boss_music_held = false
	AudioManager.play_music(MUSIC_BOSS, fade)  # Si ya suena, no la reinicia


# ---------------------------------------------------------------------------
# ENTRADA: seguir (cualquier tecla / clic) o saltar (Esc)
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _state == State.DONE:
		return
	if not (event is InputEventMouseMotion):
		get_viewport().set_input_as_handled()  # Nada llega a la sala (ni la E del combate)
	var key := event as InputEventKey
	var mouse := event as InputEventMouseButton
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_ESCAPE:
			skip()
		else:
			advance()
	elif mouse != null and mouse.pressed:
		advance()


## Salta toda la cinemática (lo mismo que Esc).
func skip() -> void:
	_finish(0.4)


## Primera pulsación: termina la frase. Segunda: pasa a la siguiente.
func advance() -> void:
	match _state:
		State.OPENING:
			_fast_forward(_main)  # Su último paso llama a _next_line
			if _state == State.OPENING:
				_next_line()
		State.TYPING:
			_fast_forward(_typing)  # Dispara los colores pendientes y llama a _on_typed
			_text.visible_characters = -1
			if _state == State.TYPING:
				_on_typed()
		State.HOLDING:
			_hold.stop()
			_next_line()
		State.TITLE:
			_hold.stop()
			_outro()


func _finish(fade_time: float) -> void:
	if _state == State.DONE:
		return
	_state = State.DONE
	for tween: Tween in [_main, _typing, _beat, _jitter, _camera, _shaking, _punching]:
		_kill(tween)
	if _hold != null:
		_hold.stop()
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	if not _standalone:
		GameState.set_flag(FLAG)  # Guarda: no se repite al morir, volver o cargar
	if is_instance_valid(_player):
		_player.controls_enabled = true
	_release_music(1.0)
	finished.emit()
	if fade_time <= 0.0:
		queue_free()
		return
	var out := create_tween()
	out.tween_property(_root, "modulate:a", 0.0, fade_time)
	out.tween_callback(queue_free)


func _kill(tween: Tween) -> void:
	if tween != null and tween.is_valid():
		tween.kill()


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
# FLUJO: apertura -> frases -> cartel -> destello
# ---------------------------------------------------------------------------

## Apertura (~4 s, sobre el remate "entrada_jefe"): la cámara se acerca al hijo, las
## luces se apagan una a una con un temblor que crece y dos ojos se abren en el suelo.
func _open() -> void:
	_state = State.OPENING
	_set_cam(Vector2(-40, -60), 0.9)  # Plano general: se ven todas las luces
	_main = create_tween().set_parallel(true)
	_main.tween_property(_fade, "color:a", 0.0, 0.8).set_trans(Tween.TRANS_SINE)
	for bar in _bars:
		_main.tween_property(bar, "custom_minimum_size:y", BAR_HEIGHT, 0.8).set_trans(Tween.TRANS_SINE)
	_main.tween_callback(_entrance_sting).set_delay(0.25)
	_main.tween_callback(_move_cam.bind(Vector2(-80, -40), 1.0, 3.0)).set_delay(0.3)  # Se acerca despacio
	for i in LIGHTS.size():
		_main.tween_callback(_put_out.bind(i)).set_delay(0.9 + i * 0.42)
	_main.tween_callback(_look.bind(&"idle_left")).set_delay(1.4)
	_main.tween_callback(_look.bind(&"idle_right")).set_delay(2.2)
	# A oscuras: la cámara se echa encima del hijo, solo en la penumbra.
	_main.tween_callback(_move_cam.bind(HERO_POS + Vector2(20, -20), 1.8, 1.3)).set_delay(3.2)
	_main.tween_callback(_look.bind(&"idle_up")).set_delay(3.5)
	_main.tween_callback(_open_eyes).set_delay(4.4)
	_main.chain().tween_interval(0.5)
	_main.chain().tween_callback(_next_line)


## Si se abrió sin pasar por la puerta (F6 o la sala como escena principal), AudioManager
## no tocó el remate de entrada: lo toca la cinemática.
func _entrance_sting() -> void:
	if AudioManager.current_music() != AudioManager.HOLD:
		AudioManager.stop_music(0.8)
		_sfx("entrada_jefe")


func _next_line() -> void:
	if _state == State.DONE or _state == State.OUTRO or _state == State.TITLE:
		return
	_line += 1
	if _line >= LINES.size():
		_show_title()
		return
	var data: Dictionary = LINES[_line]
	var who: String = data["who"]
	_kill(_jitter)
	_play_beat(_line)  # Primero la escena: fija a dónde va la cámara
	_text.text = data["text"]
	_text.visible_characters = 0
	_text.modulate.a = 1.0
	_text.add_theme_color_override("font_color", PAL.VOICE_FATHER if who == PADRE else PAL.VOICE_DEVIL)
	var anchor := ANCHOR_FATHER if who == PADRE else (ANCHOR_EYES if _line == 0 else ANCHOR_DEVIL)
	_place_text(anchor)
	if who == DIABLO:
		_shake_text()
		_pulse(PAL.DEVIL_RED, 0.2)
	line_started.emit(_line, who)
	_type(data["text"], data.get("cues", []))


## Máquina de escribir con respiros en comas, puntos y "...". Las palabras de "cues"
## disparan _cue(palabra) justo al terminar de escribirse.
func _type(line: String, cues: Array) -> void:
	_state = State.TYPING
	_typing = create_tween()
	var cue_at := {}
	for word: String in cues:
		var at := line.find(word)
		if at >= 0:
			cue_at[at + word.length()] = word
	var shown := 0
	var i := 0
	while i < line.length():
		if cue_at.has(i):
			if i > shown:
				_typing.tween_property(_text, "visible_characters", i, (i - shown) / CHARS_PER_SECOND).from(shown)
				shown = i
			_typing.tween_callback(_cue.bind(cue_at[i]))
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
	_hold.start(float(LINES[_line]["hold"]))


func _on_hold_timeout() -> void:
	if _state == State.HOLDING:
		_next_line()
	elif _state == State.TITLE:
		_outro()


func _cue(word: String) -> void:
	match word:
		"Gris":
			_set_boss_color(0, true)
		"rojo":
			_set_boss_color(1, true)
		"azul":
			_set_boss_color(2, true)


## Clímax: rugido, la cámara se abre de golpe y cae el cartel "DIABLO MAYOR".
func _show_title() -> void:
	_state = State.TITLE
	_fast_forward(_beat)
	_kill(_jitter)
	title_shown.emit()
	_sfx("susto")
	_sfx("golpe", -2.0)
	_shake(14.0, 0.9)
	_punch(1.08)
	_pulse(PAL.DEVIL_RED, 0.45)
	_move_cam(Vector2(40, 30), 0.82, 0.45, Tween.TRANS_EXPO)
	_title.pivot_offset = _title.size * 0.5
	_stripe.pivot_offset = _stripe.size * 0.5
	_main = create_tween().set_parallel(true)
	_main.tween_property(_text, "modulate:a", 0.0, 0.2)
	_main.tween_property(_aura, "modulate", Color(PAL.DEVIL_RED, 0.7), 0.15)
	_main.tween_property(_aura, "modulate", Color(PAL.DEVIL_GRAY, 0.45), 0.8).set_delay(0.3)
	for flame in _base_flames:
		_main.tween_property(flame, "scale", Vector2(4, 6), 0.15)
		_main.tween_property(flame, "scale", Vector2(4, 4), 0.6).set_delay(0.3)
	_main.tween_property(_band, "modulate:a", 1.0, 0.2).set_delay(0.1)
	_main.tween_property(_title, "modulate:a", 1.0, 0.12).set_delay(0.2)
	_main.tween_property(_title, "scale", Vector2.ONE, 0.3).from(Vector2(2.2, 2.2)).set_delay(0.2) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_main.tween_callback(_title_hit).set_delay(0.45)
	_main.tween_property(_stripe, "scale:x", 1.0, 0.35).from(0.0).set_delay(0.5).set_trans(Tween.TRANS_SINE)
	_main.tween_property(_subtitle, "modulate:a", 1.0, 0.5).set_delay(0.7)
	_main.chain().tween_callback(_hold.start.bind(TITLE_HOLD))


func _title_hit() -> void:
	_sfx("critico")
	_shake(6.0, 0.3)


## Destello que tapa el escenario y deja ver la sala real: el jugador ya está en su sitio.
func _outro() -> void:
	if _state == State.OUTRO or _state == State.DONE:
		return
	_state = State.OUTRO
	_sfx("golpe", -1.0)
	_main = create_tween()
	_main.tween_property(_flash, "color", Color(PAL.TEXT, 1.0), 0.1)
	_main.tween_callback(_reveal_room)
	_main.tween_interval(0.1)
	_main.tween_property(_flash, "color:a", 0.0, 0.7).set_trans(Tween.TRANS_SINE)
	for bar in _bars:
		_main.parallel().tween_property(bar, "custom_minimum_size:y", 0.0, 0.7).set_trans(Tween.TRANS_SINE)
	_main.tween_callback(_finish.bind(0.0))


## Bajo el destello: se esconde el escenario y la sala queda a la vista.
func _reveal_room() -> void:
	for node: CanvasItem in [_back, _stage, _text, _band, _title, _subtitle, _stripe, _hint]:
		node.visible = false


# ---------------------------------------------------------------------------
# ESCENAS DE CADA FRASE
# ---------------------------------------------------------------------------

func _play_beat(index: int) -> void:
	_fast_forward(_beat)  # Si se adelantó, la escena anterior termina de golpe
	var b := create_tween().set_parallel(true)
	b.tween_interval(0.05)  # Nunca vacío (Godot avisa de un Tween sin pasos)
	_beat = b
	match index:
		0:  # Ojos en el suelo. El hijo se gira hacia ellos; los ojos parpadean.
			_look(&"idle_right")
			b.tween_property(_eyes, "scale:y", 0.2, 0.08).set_delay(1.2)
			b.tween_property(_eyes, "scale:y", 1.0, 0.1).set_delay(1.3)
		1:  # EL DIABLO SALE DEL SUELO. La cámara se abre y muestra su tamaño.
			_move_cam(Vector2(40, 30), 0.82, 2.9)
			_sfx("carga")
			_rumble(3.0, 9.0, 2.4)
			b.tween_callback(_start_boss_anim)
			b.tween_method(_set_boss_rows, PEEK_ROWS, BOSS_CELL, 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			b.tween_property(_boss, "self_modulate", PAL.BOSS_TINT_GRAY, 1.6).set_delay(0.4)
			b.tween_property(_aura, "modulate", Color(PAL.DEVIL_GRAY, 0.45), 1.6).set_delay(0.4)
			b.tween_property(_room, "modulate", PAL.CHURCH_DARK.lerp(PAL.CHURCH_DIM, 0.35), 1.6).set_delay(0.4)
			b.tween_property(_eyes, "modulate:a", 0.0, 0.4).set_delay(2.0)
			for i in _base_flames.size():
				var flame := _base_flames[i]
				var delay := 0.05 + absf(i - 2.0) * 0.12
				b.tween_property(flame, "modulate:a", 1.0, 0.2).set_delay(delay)
				b.tween_property(flame, "scale", Vector2(4, 4), 0.5).from(Vector2(4, 0)).set_delay(delay) \
						.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			# Retrocede un paso ante el tamaño del diablo.
			b.tween_property(_hero, "position:x", HERO_POS.x - 18.0, 0.5).set_delay(0.8).set_trans(Tween.TRANS_SINE)
			b.tween_callback(_risen).set_delay(2.4)
		2:  # Gris, rojo, azul: lo disparan las palabras (ver _cue). La cámara se acerca un poco.
			_move_cam(Vector2(120, 10), 0.9, 3.5)
		3:  # Vuelve al gris del combate. En su luz aparece la jaula con el alma del padre.
			_set_boss_color(0, false)
			_move_cam(Vector2(150, -30), 1.0, 2.2)
			b.tween_property(_cage, "modulate:a", 1.0, 1.0).set_delay(0.3)
			b.tween_property(_cage_glow, "modulate:a", 0.35, 1.0).set_delay(0.3)
			b.tween_property(_boss, "position:x", _boss.position.x - 24.0, 1.4).set_trans(Tween.TRANS_SINE)
		4:  # EL PADRE: una llama dorada en la jaula; su luz vuelve a encender el farol del hijo.
			_look(&"idle_up")
			_pulse(PAL.VOICE_FATHER, 0.25)
			_sfx("critico", -6.0)
			_move_cam(Vector2(-140, 10), 1.0, 1.3)
			b.tween_property(_soul, "modulate:a", 1.0, 0.5)
			b.tween_property(_soul, "scale", Vector2(3, 3), 0.5).from(Vector2(1, 1)).set_trans(Tween.TRANS_BACK)
			b.tween_property(_cage_glow, "modulate", Color(PAL.VOICE_FATHER, 0.5), 0.8)
			b.tween_property(_hero_glow, "modulate:a", 0.45, 1.2).set_delay(0.3)
			b.tween_property(_aura, "modulate:a", 0.25, 1.2)
			b.tween_callback(_relight.bind(FATHER_LIGHT)).set_delay(0.6)
		5:  # El hijo se levanta: da un paso al frente, ya iluminado, mirando al diablo.
			_move_cam(HERO_POS + Vector2(110, -40), 1.4, 3.2)
			b.tween_callback(_look.bind(&"run_right"))
			b.tween_property(_hero, "position:x", HERO_POS.x + 30.0, 0.6)
			b.tween_property(_hero, "modulate", Color(1, 1, 1, 1), 1.0)
			b.tween_callback(_look.bind(&"idle_right")).set_delay(0.6)
	_beat = b


## Terminó de salir: golpe, temblor y entra la música del jefe.
func _risen() -> void:
	_sfx("golpe", -2.0)
	_shake(10.0, 0.6)
	_punch(1.05)
	boss_revealed.emit()
	if _held_music:
		_release_music(1.5)


func _look(anim: StringName) -> void:
	_hero.play(anim)


# ---------------------------------------------------------------------------
# EFECTOS
# ---------------------------------------------------------------------------

## Apaga la luz "i": titila, se apaga con una chispa gris y la sala se oscurece un paso.
func _put_out(i: int) -> void:
	var light: Dictionary = _lights[i]
	var flame: CanvasItem = light["flame"]
	var t := create_tween()
	t.tween_property(flame, "modulate:a", 0.25, 0.06)
	t.tween_property(flame, "modulate:a", 0.9, 0.07)
	t.tween_property(flame, "modulate:a", 0.0, 0.12)
	t.parallel().tween_property(light["glow"], "modulate:a", 0.0, 0.25)
	t.tween_callback(_after_put_out.bind(i))
	var dark := PAL.CHURCH_DIM.lerp(PAL.CHURCH_DARK, float(i + 1) / LIGHTS.size())
	create_tween().tween_property(_room, "modulate", dark, 0.35)
	_hero.modulate = _hero.modulate.lerp(PAL.CHURCH_DARK.lightened(0.15), 0.25)
	_sfx("quemadura", -9.0, 0.08)
	_rumble(1.0 + i * 0.8, 2.0 + i * 0.8, 0.45)


func _after_put_out(i: int) -> void:
	var light: Dictionary = _lights[i]
	var lamp: Sprite2D = light["lamp"]
	if lamp != null:  # El farol queda apagado, en la penumbra
		lamp.region_rect = LAMP_OFF
		lamp.modulate = PAL.CHURCH_DARK.lightened(0.1)
	var ember: AnimatedSprite2D = light["ember"]
	ember.visible = true
	ember.play(&"loop")


## El alma del padre vuelve a encender una luz, en dorado.
func _relight(i: int) -> void:
	var light: Dictionary = _lights[i]
	var lamp: Sprite2D = light["lamp"]
	if lamp != null:
		lamp.region_rect = LAMP_ON
	var flame: CanvasItem = light["flame"]
	var glow: Sprite2D = light["glow"]
	glow.modulate = Color(PAL.VOICE_FATHER, 0.0)
	var t := create_tween().set_parallel(true)
	t.tween_property(flame, "modulate", Color(PAL.VOICE_FATHER, 1.0), 0.4)
	t.tween_property(glow, "modulate:a", 0.45, 0.6)
	_sfx("quemadura", -6.0)


## Los ojos se abren en el suelo (el diablo asoma los cuernos) y la cámara gira hacia ellos.
func _open_eyes() -> void:
	_sfx("susto")
	_shake(5.0, 0.4)
	_set_boss_rows(PEEK_ROWS)
	_boss.visible = true
	var t := create_tween()
	t.tween_property(_eyes, "modulate:a", 1.0, 0.35)
	_move_cam(Vector2(BOSS_X - 60, BOSS_FLOOR_Y - 60), 1.5, 1.0, Tween.TRANS_CUBIC)


## Cambia el color del jefe (0 gris, 1 rojo, 2 azul). loud = destello, onda, sonido y temblor.
func _set_boss_color(c: int, loud: bool) -> void:
	_boss_color = c
	var aura: Color = [PAL.DEVIL_GRAY, PAL.DEVIL_RED, PAL.DEVIL_BLUE][c]
	var tint: Color = [PAL.BOSS_TINT_GRAY, Color.WHITE, PAL.BOSS_TINT_BLUE][c]
	var time := 0.25 if loud else 1.0
	var t := create_tween().set_parallel(true)
	t.tween_property(_boss, "self_modulate", tint, time)
	t.tween_property(_aura, "modulate", Color(aura, 0.55 if loud else 0.45), time)
	t.tween_property(_room, "modulate", PAL.CHURCH_DARK.lerp(aura, 0.25), time)
	for flame in _base_flames:
		t.tween_property(flame, "modulate", Color(Color.WHITE.lerp(aura, 0.6), 1.0), time)
	if not loud:
		return
	_sfx("cambio_jefe")
	_pulse(aura, 0.35)
	_shake(7.0, 0.35)
	_punch(1.04)
	_ring.modulate = Color(aura, 1.0)
	_ring.visible = true
	_ring.stop()
	_ring.play(&"loop")
	var r := create_tween()
	r.tween_property(_ring, "scale", Vector2(14, 14), 0.4).from(Vector2(4, 4)).set_ease(Tween.EASE_OUT)
	r.parallel().tween_property(_ring, "modulate:a", 0.0, 0.4).set_delay(0.1)


func _start_boss_anim() -> void:
	_kill(_boss_anim)
	_boss_anim = create_tween().set_loops()
	for i in BOSS_FRAMES.size():
		_boss_anim.tween_callback(_set_boss_frame.bind(i))
		_boss_anim.tween_interval(0.25)  # 4 fps, como Jefe.tscn


func _set_boss_frame(i: int) -> void:
	_boss_frame = i
	_update_boss()


## Cuántas filas del jefe han salido del suelo (0 = nada, 64 = entero).
func _set_boss_rows(rows: float) -> void:
	_boss_rows = rows
	_update_boss()


func _update_boss() -> void:
	var rows := floorf(_boss_rows)  # Filas enteras: pixel art nítido
	_boss.region_rect = Rect2(BOSS_FRAMES[_boss_frame], Vector2(BOSS_CELL, rows))
	_boss.position.y = BOSS_FLOOR_Y - rows * BOSS_SCALE


## Temblor que se apaga (strength en px de pantalla).
func _shake(strength: float, time: float) -> void:
	_rumble(strength, 0.0, time)


## Temblor que va de "from" a "to" px.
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


## Golpe de zoom hacia el centro de la pantalla.
func _punch(amount: float) -> void:
	if _fast:
		return
	_kill(_punching)
	_punching = create_tween()
	_punching.tween_property(_shaker, "scale", Vector2.ONE * amount, 0.06)
	_punching.tween_property(_shaker, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_SINE)


## Destello de color en toda la pantalla.
func _pulse(color: Color, alpha: float) -> void:
	if _fast:
		return
	var t := create_tween()
	t.tween_property(_flash, "color", Color(color, alpha), 0.1)
	t.tween_property(_flash, "color", Color(color, 0.0), 0.7)


## Mueve la cámara para centrar "center" con ese zoom.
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


## El texto aparece junto a quien habla (donde va a estar con la cámara de esta frase).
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


## Vida de fondo: el hijo respira, las llamas y el alma titilan.
func _start_ambience() -> void:
	var breath := create_tween().set_loops()
	breath.tween_property(_hero, "offset:y", -0.5, 0.9).set_trans(Tween.TRANS_SINE)
	breath.tween_property(_hero, "offset:y", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
	var glow := create_tween().set_loops()
	glow.tween_property(_soul, "self_modulate:a", 0.6, 1.0).set_trans(Tween.TRANS_SINE)
	glow.tween_property(_soul, "self_modulate:a", 1.0, 1.0).set_trans(Tween.TRANS_SINE)
	for i in _lights.size():
		var flicker := create_tween().set_loops()
		var glow_sprite: Sprite2D = _lights[i]["glow"]
		flicker.tween_property(glow_sprite, "self_modulate:a", 0.75, 0.2 + i * 0.03)
		flicker.tween_property(glow_sprite, "self_modulate:a", 1.0, 0.25 + i * 0.02)


# ---------------------------------------------------------------------------
# ESCENARIO (todo con arte que ya existe en el proyecto)
# ---------------------------------------------------------------------------

func _build() -> void:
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

	_stage = Control.new()  # Centrado en la pantalla, sea cual sea su tamaño
	_stage.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stage)
	_shaker = Node2D.new()  # Temblor y golpes de zoom
	_stage.add_child(_shaker)
	_cam = Node2D.new()     # "Cámara": se mueve y hace zoom con todo lo de dentro
	_shaker.add_child(_cam)

	# La sala que se oscurece: el fondo del combate (el jefe pelea sobre su aro rojo).
	_room = Node2D.new()
	_room.modulate = PAL.CHURCH_DIM
	_cam.add_child(_room)
	_church = Sprite2D.new()
	_church.texture = TEX_CHURCH
	_church.scale = Vector2(2, 2)
	_room.add_child(_church)
	for side: float in [-1.0, 1.0]:  # Copias en espejo a los lados: sin bordes vacíos al alejarse
		var mirror := Sprite2D.new()
		mirror.texture = TEX_CHURCH
		mirror.scale = Vector2(2, 2)
		mirror.flip_h = true
		mirror.position.x = side * 1280.0
		_room.add_child(mirror)

	# Luces: faroles colgados (arte de la sala) y llamas vivas sobre las antorchas pintadas.
	for data: Dictionary in LIGHTS:
		var x: float = data["x"]
		var light := {}
		if data["lamp"]:
			var chain := _region_sprite(TEX_TILES, CHAIN, Vector2(x, -312), 3)
			_room.add_child(chain)
			light["glow"] = _glow(Vector2(x, -212), Color(PAL.FIRE, 0.4), 150.0)
			var lamp := _region_sprite(TEX_TILES, LAMP_ON, Vector2(x, -216), 3)
			_cam.add_child(lamp)
			light["lamp"] = lamp
			light["flame"] = lamp
		else:
			light["glow"] = _glow(Vector2(x, -250), Color(PAL.FIRE, 0.4), 190.0)
			light["flame"] = _anim_sprite(TEX_FLAME, Vector2(16, 24), _row_frames(0.0, 16.0), 8.0, 2)
			(light["flame"] as Node2D).position = Vector2(x, -258)
			light["lamp"] = null
		var ember := _anim_sprite(TEX_IMPACT, Vector2(32, 32), _row_frames(0.0, 32.0), 14.0, 2, false)
		ember.position = Vector2(x, -232 if data["lamp"] else -262)
		ember.modulate = Color(PAL.DEVIL_GRAY, 0.8)
		ember.visible = false
		ember.animation_finished.connect(ember.hide)
		light["ember"] = ember
		_lights.append(light)

	# Jaula con el alma de Cantuña (JaulaAlma en la sala). Aparece cuando el diablo la nombra.
	_cage = Node2D.new()
	_cage.position = CAGE_POS
	_cage.modulate.a = 0.0
	_cam.add_child(_cage)
	_cage_glow = _glow(Vector2.ZERO, Color(PAL.SOUL_LIGHT, 1.0), 110.0, _cage)
	_cage_glow.modulate.a = 0.0
	_cage.add_child(_region_sprite(TEX_TILES, CHAIN, Vector2(0, -90), 3))
	_cage.add_child(_region_sprite(TEX_TILES, CAGE, Vector2.ZERO, 3))
	_soul = _anim_sprite(TEX_FLAME, Vector2(16, 24), _row_frames(0.0, 16.0), 6.0, 3)
	_soul.reparent(_cage)
	_soul.position = Vector2(0, 2)
	_soul.modulate = Color(PAL.VOICE_FATHER, 0.0)

	# Aura y diablo mayor (sale del suelo por filas; los ojos brillan en la oscuridad).
	_aura = _glow(Vector2(BOSS_X, 40), Color(PAL.DEVIL_GRAY, 0.0), 330.0)
	_boss = Sprite2D.new()
	_boss.texture = TEX_BOSS
	_boss.centered = false
	_boss.region_enabled = true
	_boss.scale = Vector2(BOSS_SCALE, BOSS_SCALE)
	_boss.position.x = BOSS_X - BOSS_CELL * 0.5 * BOSS_SCALE
	_boss.self_modulate = PAL.BLACK  # Silueta hasta que el fuego lo ilumina
	_boss.visible = false
	_cam.add_child(_boss)
	_set_boss_rows(0.0)
	_eyes = Node2D.new()
	_eyes.position = Vector2(32, 11)  # Centro de los ojos (escala de la hoja)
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

	# Fuego que brota alrededor de su base (tapa el borde por donde sale).
	for dx: float in [-190.0, -110.0, 0.0, 110.0, 190.0]:
		var flame := _anim_sprite(TEX_FLAME, Vector2(16, 24), _row_frames(0.0, 16.0), 9.0, 4)
		flame.offset = Vector2(0, -12)  # Crece hacia arriba desde el suelo
		flame.position = Vector2(BOSS_X + dx, BOSS_FLOOR_Y + 10.0 - absf(dx) * 0.1)
		flame.modulate.a = 0.0
		_base_flames.append(flame)

	# Onda de choque de cada color (fx/scare.png, teñida).
	_ring = _anim_sprite(TEX_SCARE, Vector2(48, 48), _row_frames(0.0, 48.0), 12.0, 4, false)
	_ring.position = Vector2(BOSS_X, 40)
	_ring.visible = false

	# El hijo de Cantuña con el poncho (animaciones del jugador).
	_hero_glow = _glow(HERO_POS, Color(PAL.VOICE_FATHER, 0.0), 120.0)
	_hero = AnimatedSprite2D.new()
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	_add_anim(frames, &"idle_down", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(0.0, 32.0), 5.0)
	_add_anim(frames, &"idle_up", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(32.0, 32.0), 5.0)
	_add_anim(frames, &"idle_left", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(64.0, 32.0), 5.0)
	_add_anim(frames, &"idle_right", TEX_HERO_IDLE, Vector2(32, 32), _row_frames(96.0, 32.0), 5.0)
	_add_anim(frames, &"run_right", TEX_HERO_RUN, Vector2(32, 32), _row_frames(96.0, 32.0), 10.0)
	_hero.sprite_frames = frames
	_hero.scale = Vector2(HERO_SCALE, HERO_SCALE)
	_hero.position = HERO_POS
	_hero.modulate = PAL.CHURCH_DIM
	_cam.add_child(_hero)
	_hero.play(&"idle_up")  # Acaba de entrar: de espaldas, mirando la sala

	_flash = _full_rect(Color(PAL.DEVIL_RED, 0.0))

	# Voz junto a quien habla (estilo del HUD: pixelcraft, contorno negro).
	_text = _label(24)
	_text.size = Vector2(TEXT_WIDTH, TEXT_HEIGHT)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.visible_characters = 0

	# Cartel del jefe: franja oscura, nombre, subtítulo y los tres colores.
	_band = _full_rect(Color(PAL.BLACK, 0.75))
	_band.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	_set_box(_band, 0.0, 0.62, 1.0, 0.62, Vector2(0, -78), Vector2(0, 66))
	_band.modulate.a = 0.0
	_title = _label(64)
	_title.text = TITLE_TEXT
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_constant_override("outline_size", 8)
	_set_box(_title, 0.0, 0.62, 1.0, 0.62, Vector2(0, -78), Vector2(0, -4))
	_title.modulate.a = 0.0
	_stripe = HBoxContainer.new()
	_stripe.add_theme_constant_override("separation", 0)
	_stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stripe)
	_set_box(_stripe, 0.5, 0.62, 0.5, 0.62, Vector2(-180, 2), Vector2(180, 8))
	for color: Color in [PAL.DEVIL_GRAY, PAL.DEVIL_RED, PAL.DEVIL_BLUE]:
		var part := ColorRect.new()
		part.color = color
		part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stripe.add_child(part)
	_stripe.scale.x = 0.0
	_subtitle = _label(22)
	_subtitle.text = SUBTITLE_TEXT
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_color_override("font_color", PAL.TEXT_DIM)
	_set_box(_subtitle, 0.0, 0.62, 1.0, 0.62, Vector2(0, 16), Vector2(0, 50))
	_subtitle.modulate.a = 0.0

	# Franjas de cine arriba y abajo (crecen al empezar).
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0, 1)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		bar.grow_vertical = Control.GROW_DIRECTION_END if top else Control.GROW_DIRECTION_BEGIN
		bar.custom_minimum_size = Vector2(0, 0)
		_root.add_child(bar)
		_bars.append(bar)

	_fade = _full_rect(Color(PAL.BLACK, 1.0))

	_hint = _label(14)
	_hint.text = HINT_TEXT
	_hint.add_theme_color_override("font_color", PAL.TEXT_DIM)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -440.0
	_hint.offset_top = -36.0
	_hint.offset_right = -16.0
	_hint.offset_bottom = -12.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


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
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # Halo suave (no es pixel art)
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


## 4 cuadros seguidos de una fila de la hoja de sprites.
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

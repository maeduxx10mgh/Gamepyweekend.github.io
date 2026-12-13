## Progreso de la partida (persistencia): banderas de historia, objetos y sala actual.
##
## Igual que Inventory: es "static" y NO necesita Autoload. Los datos sobreviven al
## cambiar de sala y además se guardan solos en user://partida.json cada vez que:
##   - cambia una bandera (madera quemada, linterna encendida, maldición rota...)
##   - el jugador consigue un objeto
##   - el jugador cruza una puerta
##
## Uso:  GameState.set_flag(GameState.MALDICION_ROTA)
##       GameState.has_flag(GameState.JEFE_DERROTADO)
##       GameState.continue_game()   -> para un botón "Continuar" del menú
##       GameState.new_game()        -> para "Nueva partida" (borra el guardado)
class_name GameState
extends RefCounted

const SAVE_PATH := "user://partida.json"
const SAVE_VERSION := 1

# --- Banderas de la historia ---------------------------------------------------
# Igual que en Inventory: usa SIEMPRE las constantes, no el texto.
const MALDICION_ROTA := "maldicion_rota"        # Puerta superior purificada (agua bendita)
const ATAJO_LABERINTO := "atajo_laberinto"      # Atajo Nivel 3 -> Nivel 2 abierto
const JEFE_DERROTADO := "jefe_derrotado"        # Diablo mayor vencido (Nivel 7)
const LADRILLO_RETIRADO := "ladrillo_retirado"  # Final del juego

static var _flags: Dictionary = {}
static var _room: String = ""          # Sala guardada (para "Continuar")
static var _door: String = ""          # Puerta por la que se entró a esa sala
static var _pending_door: String = ""  # Puerta donde aparecer al cargar la próxima sala
static var _loaded := false


# ---------------------------------------------------------------------------
# BANDERAS
# ---------------------------------------------------------------------------

## Marca algo como hecho y guarda la partida.
static func set_flag(flag: String, value: bool = true) -> void:
	_ensure_loaded()
	if _flags.get(flag, false) == value:
		return
	if value:
		_flags[flag] = true
	else:
		_flags.erase(flag)
	save()
	GameEvents.bus().flag_changed.emit(flag)


static func has_flag(flag: String) -> bool:
	_ensure_loaded()
	return _flags.get(flag, false)


## Nombre único de un objeto colocado en una sala, para recordar SU estado.
## Ej: "res://scenes/ala_derecha.tscn::Linterna2"
static func key_for(node: Node) -> String:
	var root := node
	while root.owner != null:  # Sube hasta la raíz de la sala
		root = root.owner
	if root.scene_file_path == "" and node.is_inside_tree() and node.get_tree().current_scene != null:
		root = node.get_tree().current_scene  # Nodo creado por código
	return "%s::%s" % [root.scene_file_path, root.get_path_to(node)]


# ---------------------------------------------------------------------------
# CAMBIO DE SALA (puertas, atajos)
# ---------------------------------------------------------------------------

## Carga otra sala. door_id = la puerta de esa sala donde aparece el jugador.
static func change_room(scene_path: String, door_id: String = "") -> void:
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		push_warning("GameState: la sala '%s' no existe." % scene_path)
		GameEvents.bus().message.emit("Esta puerta aún no lleva a ninguna parte.")
		return
	_ensure_loaded()
	_pending_door = door_id
	_room = scene_path
	_door = door_id
	save()
	var tree := Engine.get_main_loop() as SceneTree
	tree.change_scene_to_file.call_deferred(scene_path)


## Lo usa Door al cargar: ¿el jugador debe aparecer en ESTA puerta? (solo una vez)
static func take_pending_door(door_id: String) -> bool:
	if door_id == "" or _pending_door != door_id:
		return false
	_pending_door = ""
	return true


# ---------------------------------------------------------------------------
# GUARDAR / CARGAR
# ---------------------------------------------------------------------------

static func save() -> void:
	_ensure_loaded()
	var room := _room
	var tree := Engine.get_main_loop() as SceneTree
	if room == "" and tree != null and tree.current_scene != null:
		room = tree.current_scene.scene_file_path
		_room = room  # Para que "Continuar" funcione también en esta misma sesión
	var data := {
		"version": SAVE_VERSION,
		"flags": _flags,
		"items": Inventory.get_items(),
		"room": room,
		"door": _door,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("GameState: no se pudo guardar (%s)." % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data, "\t"))


static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## Botón "Continuar": carga el guardado y lleva al jugador a la sala donde estaba.
## Devuelve false si no hay partida guardada.
static func continue_game() -> bool:
	_ensure_loaded()
	if _room == "":
		return false
	change_room(_room, _door)
	return true


## ¿Hay una sala guardada a la que volver? (para mostrar "Continuar" en el menú)
static func continue_available() -> bool:
	_ensure_loaded()
	return _room != ""


## Botón "Nueva partida": borra todo el progreso y el archivo de guardado.
static func new_game() -> void:
	_loaded = true
	_flags.clear()
	_room = ""
	_door = ""
	_pending_door = ""
	Inventory.reset()
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


## La primera vez que alguien usa GameState: lee el guardado y empieza a autoguardar.
## SUMA lo guardado a lo que ya hay (nunca borra objetos recogidos en esta sesión).
static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_read_save_file()
	GameEvents.bus().item_added.connect(func(_id: String) -> void: save())


static func _read_save_file() -> void:
	if not has_save():
		return
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	var data = JSON.parse_string(text)
	if not data is Dictionary:
		push_warning("GameState: %s está dañado; se ignora." % SAVE_PATH)
		return
	var flags = data.get("flags", {})
	if flags is Dictionary:
		for flag in flags:
			if flags[flag]:
				_flags[str(flag)] = true
	var items = data.get("items", [])
	if items is Array:
		Inventory.restore(items)
	_room = str(data.get("room", ""))
	_door = str(data.get("door", ""))

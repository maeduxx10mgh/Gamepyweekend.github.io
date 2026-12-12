## HUD (pantalla fija): misión arriba a la izquierda, inventario con iconos arriba a la derecha
## y mensajes cortos ("Recogiste la cerbatana...") abajo al centro.
##
## No necesita que nadie lo llame: escucha a GameEvents.bus() (ver game_events.gd).
## USO: arrastra scenes/hud.tscn a cada nivel.
extends CanvasLayer

const TOAST_SECONDS := 3.0  # Cuánto tiempo se ve cada mensaje
const FONT_PATH := "res://assets/fonts/pixelcraft.ttf"
## El poncho siempre está (es la acción GUARDIA del combate): se muestra fijo en el inventario.
const PONCHO_ICON := "res://assets/sprites/fx/shield.png"
const ICON_SIZE := 40.0       # Lado de cada casilla del inventario (px de pantalla)
const ICON_FPS := 6.0         # Velocidad de los iconos animados (dardo de fuego)

@onready var _objective_label: Label = %ObjectiveLabel
@onready var _items_label: Label = %ItemsLabel
@onready var _toast_label: Label = %ToastLabel

# Temporizador de los mensajes. Se crea por código (no hace falta ponerlo en la escena).
var _toast_timer := Timer.new()

# Inventario con iconos (se arma por código, ver _build_inventory).
var _font: Font = null
var _inventory_box: VBoxContainer
var _rows: Dictionary = {}          # id del objeto -> fila (HBoxContainer)
var _animated: Array[Dictionary] = []  # {"atlas": AtlasTexture, "frames": int, "w": float}
var _anim_time := 0.0


func _ready() -> void:
	_toast_timer.one_shot = true  # Suena una vez y se detiene
	_toast_timer.timeout.connect(_toast_label.hide)  # Al terminar, oculta el mensaje
	add_child(_toast_timer)

	# Nos suscribimos a los eventos del juego.
	var bus := GameEvents.bus()
	bus.item_added.connect(_on_item_added)
	bus.inventory_cleared.connect(_refresh_items)
	bus.message.connect(show_toast)
	bus.objective_changed.connect(set_objective)

	if ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH)
		for label: Label in [_objective_label, _toast_label]:
			label.add_theme_font_override("font", _font)
			label.add_theme_font_size_override("font_size", 20)
	_build_inventory()
	# Los mensajes van abajo al centro: arriba a la derecha está el inventario.
	_toast_label.anchor_top = 1.0
	_toast_label.anchor_bottom = 1.0
	_toast_label.offset_top = -64.0
	_toast_label.offset_bottom = -20.0
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_toast_label.hide()
	set_objective("")
	_refresh_items()


func _process(delta: float) -> void:
	# Anima los iconos de varios cuadros (el dardo de fuego parpadea).
	if _animated.is_empty():
		return
	_anim_time += delta
	var frame := int(_anim_time * ICON_FPS)
	for anim: Dictionary in _animated:
		var atlas: AtlasTexture = anim["atlas"]
		atlas.region.position.x = (frame % int(anim["frames"])) * float(anim["w"])


## Muestra un mensaje unos segundos. Si llega otro antes, lo reemplaza y reinicia el tiempo.
func show_toast(text: String) -> void:
	if text == "":
		return
	_toast_label.text = text
	_toast_label.show()
	_toast_timer.start(TOAST_SECONDS)


## Cambia la misión visible. Texto vacío = ocultar.
func set_objective(text: String) -> void:
	_objective_label.text = "" if text == "" else "Misión: " + text


## Se consiguió un objeto: actualiza la lista y avisa con un mensaje.
func _on_item_added(id: String) -> void:
	_refresh_items()
	show_toast(Inventory.get_message(id))
	# El objeto nuevo "salta" para que se note dónde quedó.
	var row: Control = _rows.get(id)
	if row != null:
		row.pivot_offset = Vector2(ICON_SIZE / 2.0, ICON_SIZE / 2.0)
		row.scale = Vector2(1.4, 1.4)
		create_tween().tween_property(row, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK)


# ---------------------------------------------------------------------------
# INVENTARIO CON ICONOS (arriba a la derecha)
# ---------------------------------------------------------------------------

## Panel del inventario. El ItemsLabel de la escena se mantiene oculto (por compatibilidad).
func _build_inventory() -> void:
	_items_label.hide()
	var panel := PanelContainer.new()
	panel.name = "Inventario"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.05, 0.04, 0.75)
	style.border_color = Color(0.55, 0.4, 0.22)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -12.0
	panel.offset_right = -12.0
	panel.offset_top = 8.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	_inventory_box = VBoxContainer.new()
	_inventory_box.add_theme_constant_override("separation", 4)
	panel.add_child(_inventory_box)
	var title := _make_text("Inventario", 20, Color(0.95, 0.85, 0.6))
	_inventory_box.add_child(title)
	_inventory_box.add_child(_make_row(load(PONCHO_ICON), "Poncho de tu padre"))


## Una fila: casilla con el icono + nombre.
func _make_row(icon: Texture2D, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var slot := PanelContainer.new()
	var slot_style := StyleBoxFlat.new()
	slot_style.bg_color = Color(0.2, 0.14, 0.1, 0.9)
	slot_style.border_color = Color(0.4, 0.3, 0.18)
	slot_style.set_border_width_all(2)
	slot_style.set_content_margin_all(4)
	slot.add_theme_stylebox_override("panel", slot_style)
	slot.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	var rect := TextureRect.new()
	rect.texture = icon
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST  # Pixel art nítido
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(ICON_SIZE - 8.0, ICON_SIZE - 8.0)
	slot.add_child(rect)
	row.add_child(slot)
	var label := _make_text(text, 20)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	return row


func _make_text(text: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	if _font != null:
		label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	return label


## Icono de un objeto (de Inventory.INFO). Si tiene varios cuadros, se anima en _process.
func _item_icon(id: String) -> Texture2D:
	var info: Dictionary = Inventory.INFO.get(id, {})
	var path: String = info.get("icon", "")
	if path == "" or not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path)
	var frames: int = info.get("icon_frames", 1)
	if frames <= 1:
		return tex
	var atlas := AtlasTexture.new()
	atlas.atlas = tex
	var w := tex.get_width() / float(frames)
	atlas.region = Rect2(0, 0, w, tex.get_height())
	_animated.append({"atlas": atlas, "frames": frames, "w": w})
	return atlas


## Agrega las filas de los objetos que aún no se muestran (en orden de obtención).
func _refresh_items() -> void:
	var items := Inventory.get_items()
	for id: String in _rows.keys():
		if not items.has(id):  # El inventario se vació (partida nueva)
			_rows[id].queue_free()
			_rows.erase(id)
	for id: String in items:
		if _rows.has(id):
			continue
		var row := _make_row(_item_icon(id), Inventory.get_display_name(id))
		_inventory_box.add_child(row)
		_rows[id] = row

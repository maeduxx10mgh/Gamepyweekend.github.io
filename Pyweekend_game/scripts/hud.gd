## HUD (pantalla fija): misión arriba a la izquierda, inventario arriba a la derecha
## y mensajes cortos ("Recogiste la cerbatana...") arriba al centro.
##
## No necesita que nadie lo llame: escucha a GameEvents.bus() (ver game_events.gd).
## USO: arrastra scenes/hud.tscn a cada nivel.
extends CanvasLayer

const TOAST_SECONDS := 3.0  # Cuánto tiempo se ve cada mensaje

@onready var _objective_label: Label = %ObjectiveLabel
@onready var _items_label: Label = %ItemsLabel
@onready var _toast_label: Label = %ToastLabel

# Temporizador de los mensajes. Se crea por código (no hace falta ponerlo en la escena).
var _toast_timer := Timer.new()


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

	_toast_label.hide()
	set_objective("")
	_refresh_items()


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


## Redibuja la lista de objetos del inventario.
func _refresh_items() -> void:
	var items := Inventory.get_items()
	if items.is_empty():
		_items_label.text = "Inventario: vacío"
		return
	var lines := PackedStringArray(["Inventario:"])
	for id in items:
		lines.append("- " + Inventory.get_display_name(id))
	_items_label.text = "\n".join(lines)

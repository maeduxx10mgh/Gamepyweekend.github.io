## Inventario global del jugador (NO necesita Autoload).
## Al ser "static", los datos sobreviven al cambiar de escena.
##
## Uso:  Inventory.add_item(Inventory.CERBATANA)
##       Inventory.has_item(Inventory.DARDO_FUEGO)
##
## Cada vez que cambia, avisa por GameEvents.bus() (el HUD se actualiza solo).
class_name Inventory
extends RefCounted

# --- IDs de los objetos -------------------------------------------------------
# En el código usa SIEMPRE estas constantes (Inventory.CERBATANA) y no el texto
# "cerbatana": si te equivocas al escribir una constante, Godot te marca el error
# al instante; si te equivocas en un texto, falla en silencio.
const CERBATANA := "cerbatana"
const DARDO_FUEGO := "dardo_fuego"
const AGUA_BENDITA := "agua_bendita"

# --- Datos de cada objeto -----------------------------------------------------
# "name"    -> cómo se muestra en el inventario
# "message" -> mensaje al conseguirlo
# "icon"    -> imagen en el inventario del HUD ("icon_frames" = cuadros en horizontal; se animan)
# PARA AGREGAR UN OBJETO NUEVO: 1) crea su constante arriba, 2) agrégalo aquí,
# 3) si usas Pickup, agrégalo también a la lista @export_enum de pickup.gd.
const INFO := {
	CERBATANA: {
		"name": "Cerbatana",
		"message": "Recogiste la cerbatana. En combate: botón Cerbatana.",
		"icon": "res://assets/sprites/fx/dart.png",
	},
	DARDO_FUEGO: {
		"name": "Dardo de fuego",
		"message": "¡Dardos de fuego desbloqueados! En combate: botón Dardo de fuego. También queman la madera.",
		"icon": "res://assets/sprites/fx/dart_fire.png",
		"icon_frames": 2,
	},
	AGUA_BENDITA: {
		"name": "Agua bendita",
		"message": "Obtuviste la botella de agua bendita. En combate: botón Agua bendita.",
		"icon": "res://assets/sprites/fx/flask.png",
	},
}

# Lista de lo que tiene el jugador (en orden de obtención).
static var _items: Array[String] = []


## Agrega un objeto. Devuelve true si era NUEVO y false si ya lo tenía.
static func add_item(id: String) -> bool:
	if not is_known(id):
		# No frenamos el juego, pero avisamos fuerte: casi seguro es un error de tipeo.
		push_warning("Inventory: el objeto '%s' no existe en Inventory.INFO" % id)
	if _items.has(id):
		return false
	_items.append(id)
	GameEvents.bus().item_added.emit(id)  # Avisa al HUD y a quien escuche
	return true


## ¿Tiene el jugador este objeto?
static func has_item(id: String) -> bool:
	return _items.has(id)


## Copia de la lista de objetos (copia = nadie puede modificar el inventario por accidente).
static func get_items() -> Array[String]:
	return _items.duplicate()


## ¿Está este id registrado en INFO? Sirve para detectar errores de tipeo.
static func is_known(id: String) -> bool:
	return INFO.has(id)


## Nombre para mostrar ("Dardo de fuego"). Si el id no existe devuelve el mismo id.
static func get_display_name(id: String) -> String:
	if INFO.has(id):
		return INFO[id]["name"]
	return id


## Mensaje que se muestra al conseguirlo. Vacío si el id no existe.
static func get_message(id: String) -> String:
	if INFO.has(id):
		return INFO[id]["message"]
	return ""


## Vacía el inventario. Llamar al empezar una partida NUEVA (Game Over, menú principal).
static func reset() -> void:
	_items.clear()
	GameEvents.bus().inventory_cleared.emit()


## Recupera los objetos de una partida guardada (lo usa GameState), sin mostrar
## "Recogiste..." por cada uno. inventory_cleared hace que el HUD redibuje la lista.
static func restore(ids: Array) -> void:
	for id in ids:
		if id is String and not _items.has(id):
			_items.append(id)
	GameEvents.bus().inventory_cleared.emit()

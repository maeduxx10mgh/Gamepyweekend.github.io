## Recuerda que algo ya pasó en una sala, para que NO vuelva a aparecer al regresar:
## diablitos derrotados, objetos recogidos, el jefe...
##
## USO: agrega un Node con este script como HIJO del objeto (por ejemplo de un Enemy).
##   - Enemy:  no hay que tocar nada (escucha la señal "defeated").
##   - Pickup: no hay que tocar nada (si ya tienes el objeto, el Pickup no aparece).
##   - Jefe:   flag_on_done = "jefe_derrotado" (lo necesita LastBrick).
class_name Persistent
extends Node

@export var signal_name: String = "defeated"  ## Señal del padre que significa "ya está hecho"
@export var flag_on_done: String = ""          ## Bandera extra al cumplirse (ej: "jefe_derrotado")

var _key := ""


func _ready() -> void:
	var target := get_parent()
	_key = GameState.key_for(target)

	# Un Pickup ya recogido (la cerbatana, el agua bendita...) no vuelve a aparecer.
	if target is Pickup:
		if target.remove_on_pickup and Inventory.has_item(target.item_id):
			target.queue_free()
		return

	if GameState.has_flag(_key):
		target.queue_free()  # Ya fue derrotado en otra visita
		return

	if not target.has_signal(signal_name):
		push_warning("Persistent: '%s' no tiene la señal '%s'." % [target.name, signal_name])
		return
	# unbind() descarta los argumentos que traiga la señal: aquí no los necesitamos.
	var arg_count := _signal_arg_count(target, signal_name)
	target.connect(signal_name, _on_done.unbind(arg_count) if arg_count > 0 else _on_done)


func _on_done() -> void:
	GameState.set_flag(_key)
	if flag_on_done != "":
		GameState.set_flag(flag_on_done)


static func _signal_arg_count(object: Object, signal_id: String) -> int:
	for info in object.get_signal_list():
		if info["name"] == signal_id:
			return info["args"].size()
	return 0

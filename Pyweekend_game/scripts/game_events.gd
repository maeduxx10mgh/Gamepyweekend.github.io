## Canal global de eventos (un "bus de eventos").
##
## EL PROBLEMA: el inventario, el HUD, el combate y los objetos necesitan avisarse
## cosas entre sí, pero no queremos que cada script dependa de todos los demás.
##
## LA SOLUCIÓN: un "tablón de anuncios" común. Quien tiene algo que contar lo EMITE
## aquí, y quien quiere enterarse se CONECTA aquí, sin conocerse entre sí.
##
##   Emitir:    GameEvents.bus().message.emit("Hola")
##   Escuchar:  GameEvents.bus().message.connect(mi_funcion)
##
## Funciona sin Autoload (no hay que configurar nada en Project Settings).
## Puedes conectar una función normal o una lambda: las dos son seguras.
class_name GameEvents
extends RefCounted


## El Bus es un Node (aunque no se vea ni dibuje nada) para que Godot lo cierre en orden
## al terminar el juego. (Probamos guardarlo como objeto "static" y el juego fallaba al
## cerrar cuando alguien conectaba una lambda: por eso es un Node colgado de la raíz.)
## (@warning_ignore evita el aviso amarillo "señal nunca emitida": se emite desde otros scripts.)
class Bus extends Node:
	## Se consiguió un objeto nuevo. id = "cerbatana", "dardo_fuego"...
	@warning_ignore("unused_signal")
	signal item_added(id: String)

	## Se vació el inventario (nueva partida).
	@warning_ignore("unused_signal")
	signal inventory_cleared

	## Texto corto para mostrar en pantalla (el HUD lo enseña unos segundos).
	@warning_ignore("unused_signal")
	signal message(text: String)

	## Cambia la misión que se muestra arriba a la izquierda ("" = ocultarla).
	@warning_ignore("unused_signal")
	signal objective_changed(text: String)

	## Cambió una bandera de GameState (madera quemada, maldición rota, jefe derrotado...).
	@warning_ignore("unused_signal")
	signal flag_changed(flag: String)


# Guarda el único Bus del juego. "static" = existe una sola vez y sobrevive al cambiar de escena.
static var _bus: Bus = null


## Devuelve el Bus del juego. La primera vez que se pide, lo crea y lo cuelga de la raíz.
static func bus() -> Bus:
	if not is_instance_valid(_bus):
		_bus = Bus.new()
		_bus.name = "GameEventsBus"
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.root != null:
			# call_deferred = "hazlo al final de este fotograma": la raíz puede estar
			# ocupada cargando la escena y no deja agregar nodos justo en ese momento.
			tree.root.add_child.call_deferred(_bus)
	return _bus

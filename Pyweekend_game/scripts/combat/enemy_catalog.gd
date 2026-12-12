## Enemigos del juego para el combate: los diablitos (rojo, azul, verde) y el Jefe Final.
## Cada uno usa la hoja de sprites del equipo (assets/sprites/enemys/*.png).
##
## Uso:  var combate := CombatUI.new()
##       combate.setup(EnemyCatalog.create("azul"))
class_name EnemyCatalog
extends RefCounted

const SHEETS := "res://assets/sprites/enemys/"


## "rojo", "azul", "verde" o "jefe".
static func create(id: String) -> EnemyData:
	match id:
		"azul":
			return azul()
		"verde":
			return verde()
		"jefe":
			return jefe()
		_:
			return rojo()


## Estándar: débil al agua bendita.
static func rojo() -> EnemyData:
	return _devil("DiablitoRojo.png", "Diablito Rojo")


## Aguanta más y los dardos normales le hacen poco. Su punto débil (ColorDevil) es el dardo de fuego.
static func azul() -> EnemyData:
	var e := _devil("DiablitoAzul.png", "Diablito Azul")
	e.max_hp = 45
	e.attack_min = 3
	e.attack_max = 6
	e.physical_multiplier = 0.75
	e.holy_multiplier = 1.5
	return e


## Menos vida pero pega más fuerte. Su punto débil (ColorDevil) es la cerbatana.
static func verde() -> EnemyData:
	var e := _devil("DiablitoVerde.png", "Diablito Verde")
	e.max_hp = 35
	e.attack_min = 5
	e.attack_max = 8
	e.holy_multiplier = 1.5
	return e


## Jefe de 64x64: mucha vida, golpes y embestidas fuertes.
static func jefe() -> EnemyData:
	var e := EnemyData.new()
	e.display_name = "Jefe Final"
	e.sprite_sheet = load(SHEETS + "Jefe.png")
	e.frame_size = Vector2i(64, 64)
	e.idle_cells = _list([Vector2i(0, 0), Vector2i(1, 0)])
	e.windup_cells = _list([Vector2i(0, 1)])   # cuadros con los ojos naranjas
	e.strike_cells = _list([Vector2i(1, 1)])
	e.hurt_cells = _list([Vector2i(1, 0)])
	e.idle_fps = 2.5
	e.sprite_scale = 0.6
	e.max_hp = 120
	e.attack_min = 7
	e.attack_max = 11
	e.charge_min = 16
	e.charge_max = 22
	e.physical_multiplier = 0.8
	e.holy_multiplier = 1.5
	return e


static func _devil(sheet: String, display_name: String) -> EnemyData:
	var e := EnemyData.new()
	e.display_name = display_name
	e.sprite_sheet = load(SHEETS + sheet)
	e.frame_size = Vector2i(32, 32)
	e.idle_cells = _row(1)    # fila 1 = mirando a la izquierda (hacia el jugador)
	e.death_cells = _row(3)   # fila 3 = animación de muerte
	return e


static func _row(row: int, count: int = 4) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for col in count:
		cells.append(Vector2i(col, row))
	return cells


static func _list(cells: Array) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell: Vector2i in cells:
		result.append(cell)
	return result
